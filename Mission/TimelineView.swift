import SwiftUI
import SwiftData
import UIKit

enum BlockDragMode {
    case none
    case move
    case resizeTop
    case resizeBottom
    case creating
}

struct TimelineView: View {
    @Environment(\.modelContext) private var modelContext

    let day: Date
    let editable: Bool
    let showOutcomeColors: Bool

    @Query private var blocks: [TimeBlock]

    @AppStorage("timelineZoom") private var timelineZoom: Double = 1.0
    private let basePixelsPerMinute: CGFloat = 2.0
private let timeLabelWidth: CGFloat = 52
private let timelineGutter: CGFloat = 8
private let timelineLeftPadding: CGFloat = 8

    private var gridLineX: CGFloat { timelineLeftPadding + timeLabelWidth + timelineGutter }

    private var screenScale: CGFloat { UIScreen.main.scale }
    private func px(_ v: CGFloat) -> CGFloat {
        (v * screenScale).rounded() / screenScale
    }

    private func outcomeColor(_ o: BlockOutcome) -> Color {
        switch o {
        case .planned:
            return Color(red: 0.10, green: 0.45, blue: 0.85) // blue
        case .done:
            return .green
        case .missed:
            return .red
        case .changed:
            return .orange
        }
    }

    private func shouldShowOutcome(for block: TimeBlock) -> Bool {
        // Always show outcome styling once a block is marked (or has an actual note),
        // regardless of the view-level flag.
        if block.outcome != .planned { return true }
        if !block.actualText.isEmpty { return true }
        return showOutcomeColors
    }

    private func blockFillColor(_ block: TimeBlock) -> Color {
        guard shouldShowOutcome(for: block) else { return Color.accentColor.opacity(0.20) }
        return outcomeColor(block.outcome).opacity(0.30)
    }

    private func blockStrokeColor(_ block: TimeBlock) -> Color {
        guard shouldShowOutcome(for: block) else { return Color.accentColor.opacity(0.40) }
        return outcomeColor(block.outcome).opacity(0.55)
    }

    @GestureState private var magnifyBy: CGFloat = 1.0

    private var effectiveZoom: Double {
        let z = timelineZoom * Double(magnifyBy)
        return min(8.0, max(0.3, z))
    }

    private var pixelsPerMinute: CGFloat { basePixelsPerMinute * CGFloat(effectiveZoom) }
    private var hourRowHeight: CGFloat { 60.0 * pixelsPerMinute }
    private var contentHeight: CGFloat { 1440.0 * pixelsPerMinute }

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .updating($magnifyBy) { value, state, _ in
                state = value
            }
            .onEnded { value in
                let z = min(8.0, max(0.3, timelineZoom * Double(value)))
                timelineZoom = z
            }
    }

    private func zoomIn() {
        timelineZoom = min(8.0, timelineZoom * 1.2)
    }

    private func zoomOut() {
        timelineZoom = max(0.3, timelineZoom / 1.2)
    }

    // Interaction state
    @State private var activeId: UUID?
    @State private var dragMode: BlockDragMode = .none
    @State private var draftStart: Int = 0
    @State private var draftEnd: Int = 30
    // Live preview for moving/resizing so we don't mutate SwiftData objects every frame
    @State private var liveStart: Int = 0
    @State private var liveEnd: Int = 30

    @State private var createAnchorMin: Int = 0
    @State private var selectionBlock: TimeBlock?

    init(day: Date, editable: Bool, showOutcomeColors: Bool) {
        let normalizedDay = DateUtils.startOfDay(day)
        self.day = normalizedDay
        self.editable = editable
        self.showOutcomeColors = showOutcomeColors

        _blocks = Query(
            filter: #Predicate<TimeBlock> { b in
                b.day == normalizedDay
            },
            sort: [SortDescriptor(\TimeBlock.startMin, order: .forward)]
        )
    }

    var body: some View {
        GeometryReader { geo in
            let blockX: CGFloat = gridLineX
            let blockW: CGFloat = max(0, geo.size.width - blockX - 12)

            ZStack(alignment: .topTrailing) {
                ScrollView(.vertical, showsIndicators: true) {
                    ZStack(alignment: .topLeading) {
                        timelineBackground

                        ForEach(blocks, id: \.id) { block in
                            let isActive = (activeId == block.id) && (dragMode == .move || dragMode == .resizeTop || dragMode == .resizeBottom)
                            let s = isActive ? liveStart : block.startMin
                            let e = isActive ? liveEnd : block.endMin

                            blockView(block, startMin: s, endMin: e, isActive: isActive)
                                .offset(x: blockX, y: px(CGFloat(s) * pixelsPerMinute))
                                .frame(width: blockW,
                                       height: max(px(CGFloat(e - s) * pixelsPerMinute), 30))
                                .zIndex(isActive ? 10 : 0)
                                .onTapGesture {
                                    selectionBlock = block
                                }
                        }

                        if editable && dragMode == .creating {
                            draftBlockView
                                .offset(x: blockX, y: px(CGFloat(draftStart) * pixelsPerMinute))
                                .frame(width: blockW,
                                       height: max(px(CGFloat(draftEnd - draftStart) * pixelsPerMinute), 30))
                        }
                    }
                    .frame(height: px(contentHeight))
                    .coordinateSpace(name: "timelineCS")
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        SpatialTapGesture(coordinateSpace: .named("timelineCS"))
                            .onEnded { value in
                                let x = value.location.x
                                let minute = Int(value.location.y / pixelsPerMinute)

                                // Always deselect when tapping the time-label column.
                                if x < blockX {
                                    selectionBlock = nil
                                    return
                                }

                                // If tapping inside the block lane, only deselect if it’s not on an existing block.
                                let hit = blocks.contains { b in minute >= b.startMin && minute < b.endMin }
                                if !hit {
                                    selectionBlock = nil
                                }
                            }
                    )
                    .dropDestination(for: String.self) { items, location in
                        guard editable,
                              let first = items.first,
                              let taskId = UUID(uuidString: first)
                        else { return false }

                        // Fetch the task
                        let task: TaskItem?
                        do {
                            let capturedId = taskId
                            let fd = FetchDescriptor<TaskItem>(predicate: #Predicate { t in
                                t.id == capturedId
                            })
                            task = try modelContext.fetch(fd).first
                        } catch {
                            return false
                        }
                        guard let task else { return false }

                        // Convert drop location -> minute-of-day
                        let rawMin = Int(location.y / pixelsPerMinute)
                        let startMin = BlockRules.snap(rawMin)

                        // If dropped onto an existing block, just assign the task
                        if let existing = blocks.first(where: { startMin >= $0.startMin && startMin < $0.endMin }) {
                            existing.plannedTask = task
                            task.plannedDay = day
                            selectionBlock = nil
                            return true
                        }

                        // Otherwise create a new block sized to the task estimate
                        let dur = max(BlockRules.minDuration, BlockRules.snap(task.estimateMinutes))
                        var s = startMin
                        var e = startMin + dur
                        (s, e) = BlockRules.clampStartEnd(start: s, end: e)

                        let clamped = clampToAvoidOverlap(start: s, end: e, excluding: nil)

                        let newBlock = TimeBlock(
                            day: day,
                            startMin: clamped.0,
                            endMin: clamped.1,
                            plannedTask: task
                        )
                        modelContext.insert(newBlock)
                        task.plannedDay = day
                        selectionBlock = nil
                        return true
                    }
                    // IMPORTANT: simultaneousGesture lets ScrollView scrolling work normally.
                    .simultaneousGesture(editable ? createGesture : nil)
                }
                .scrollDisabled(activeId != nil)
                .simultaneousGesture(magnificationGesture)

                VStack(spacing: 10) {
                    Button(action: zoomIn) {
                        Image(systemName: "plus.magnifyingglass")
                            .padding(10)
                    }
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))

                    Button(action: zoomOut) {
                        Image(systemName: "minus.magnifyingglass")
                            .padding(10)
                    }
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
                .padding(8)
            }
        }
        .sheet(item: $selectionBlock) { block in
            BlockDetailSheet(block: block)
        }
    }

    private var timelineBackground: some View {
        ZStack(alignment: .topLeading) {
            // Draw grid lines at exact minute positions (pixel-aligned) so blocks that snap to 15/30/60
            // visually align with the grid at all zoom levels.
            Canvas { ctx, size in
                let totalMinutes = 24 * 60
                let step = BlockRules.snapStep

                for m in stride(from: 0, through: totalMinutes, by: step) {
                    let y = px(CGFloat(m) * pixelsPerMinute)

                    let isHour = (m % 60 == 0)
                    let isHalf = (m % 30 == 0)

                    let opacity: CGFloat = isHour ? 0.28 : (isHalf ? 0.16 : 0.08)
                    let lineWidth: CGFloat = isHour ? 1.0 : 1.0

                    var p = Path()
                    p.move(to: CGPoint(x: gridLineX, y: y))
                    p.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(p, with: .color(Color.secondary.opacity(opacity)), lineWidth: lineWidth)
                }
            }

            // Hour labels aligned to the hour line (slightly above it)
            ForEach(0..<24, id: \.self) { hour in
                let yLine = px(CGFloat(hour * 60) * pixelsPerMinute)
                let yLabel = px(max(0, yLine - 10))

                Text(String(format: "%02d:00", hour))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: timeLabelWidth, alignment: .trailing)
                    .offset(x: timelineLeftPadding, y: yLabel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }


    private func blockView(_ block: TimeBlock, startMin: Int, endMin: Int, isActive: Bool) -> some View {
        let title = block.plannedTask?.title ?? "Unassigned"

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12)
                .fill(blockFillColor(block))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(blockStrokeColor(block), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(DateUtils.timeString(fromMinutes: startMin))–\(DateUtils.timeString(fromMinutes: endMin))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    if block.outcome != .planned && shouldShowOutcome(for: block) {
                        Text(block.outcome.rawValue.capitalized)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(outcomeColor(block.outcome).opacity(0.20), in: Capsule())
                            .foregroundStyle(outcomeColor(block.outcome))
                    }
                }

                Text(title)
                    .font(.headline)
                    .lineLimit(1)

                if block.outcome != .planned && !block.actualText.isEmpty && shouldShowOutcome(for: block) {
                    Text("Actual: \(block.actualText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)
            }
            .padding(10)

            if editable {
                // Resize handles
                VStack {
                    resizeHandle(.resizeTop, block: block)
                    Spacer()
                    resizeHandle(.resizeBottom, block: block)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
            }
        }
        .highPriorityGesture(editable ? moveGesture(for: block) : nil)
        .scaleEffect(isActive ? 1.03 : 1.0)
        .shadow(color: .black.opacity(isActive ? 0.35 : 0.0), radius: isActive ? 18 : 0, x: 0, y: isActive ? 10 : 0)
        .opacity(isActive ? 0.98 : 1.0)
        .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.85), value: isActive)
        .animation(.interactiveSpring(response: 0.12, dampingFraction: 0.95), value: startMin)
    }

    private func resizeHandle(_ mode: BlockDragMode, block: TimeBlock) -> some View {
        Capsule()
            .fill(Color.secondary.opacity(0.5))
            .frame(width: 44, height: 6)
            .contentShape(Rectangle())
            .gesture(editable ? resizeGesture(for: block, mode: mode) : nil)
    }

    private var draftBlockView: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12)
                .fill(outcomeColor(.planned).opacity(0.18))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(outcomeColor(.planned).opacity(0.55), lineWidth: 1))
            VStack(alignment: .leading, spacing: 6) {
                Text("\(DateUtils.timeString(fromMinutes: draftStart))–\(DateUtils.timeString(fromMinutes: draftEnd))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("New block")
                    .font(.headline)
                Spacer(minLength: 0)
            }
            .padding(10)
        }
    }

    private var createGesture: some Gesture {
        LongPressGesture(minimumDuration: 0.35)
            .sequenced(before: DragGesture(minimumDistance: 12))
            .onChanged { value in
                guard editable else { return }
                // If we are interacting with a block (move/resize), never create.
                if activeId != nil { return }

                switch value {
                case .first(true):
                    // Do NOT set dragMode here; wait until we have a location.
                    break

                case .second(true, let drag?):
                    let y = drag.location.y
                    let minute = BlockRules.snap(Int(y / pixelsPerMinute))

                    // If the touch is over any existing block time range, do not create.
                    if blocks.contains(where: { minute >= $0.startMin && minute < $0.endMin }) {
                        dragMode = .none
                        return
                    }

                    if dragMode != .creating {
                        dragMode = .creating
                    }

                    createAnchorMin = minute
                    // Default 30 min
                    let (s, e) = BlockRules.clampStartEnd(start: minute, end: minute + 30)
                    let clamped = clampToAvoidOverlap(start: s, end: e, excluding: nil)
                    draftStart = clamped.0
                    draftEnd = clamped.1

                default:
                    break
                }
            }
            .onEnded { value in
                guard editable else { return }

                // If a block interaction is active, do not touch dragMode.
                if activeId != nil { return }

                // Only commit if we actually entered creating mode.
                guard dragMode == .creating else { return }

                if case .second(true, _) = value {
                    let (s, e) = BlockRules.clampStartEnd(start: draftStart, end: draftEnd)
                    let final = clampToAvoidOverlap(start: s, end: e, excluding: nil)
                    let newBlock = TimeBlock(day: day, startMin: final.0, endMin: final.1)
                    modelContext.insert(newBlock)
                }

                dragMode = .none
            }
    }

    private func moveGesture(for block: TimeBlock) -> some Gesture {
        LongPressGesture(minimumDuration: 0.25)
            .sequenced(before: DragGesture(minimumDistance: 2, coordinateSpace: .named("timelineCS")))
            .onChanged { value in
                guard editable else { return }

                switch value {
                case .first(true):
                    // Arm move mode but don’t change anything yet
                    if activeId != block.id {
                        activeId = block.id
                        dragMode = .move
                        draftStart = block.startMin
                        draftEnd = block.endMin
                        liveStart = block.startMin
                        liveEnd = block.endMin
                    }

                case .second(true, let drag?):
                    // Move based on absolute finger position in the timeline coordinate space.
                    let duration = draftEnd - draftStart
                    let startFingerMin = Int(drag.startLocation.y / pixelsPerMinute)
                    let fingerMin = Int(drag.location.y / pixelsPerMinute)

                    // Preserve where in the block the user grabbed.
                    let grabOffset = startFingerMin - draftStart

                    var newStart = fingerMin - grabOffset
                    var newEnd = newStart + duration
                    (newStart, newEnd) = BlockRules.clampStartEnd(start: newStart, end: newEnd)

                    liveStart = newStart
                    liveEnd = newEnd

                default:
                    break
                }
            }
            .onEnded { _ in
                defer {
                    activeId = nil
                    dragMode = .none
                }
                guard editable else { return }
                guard dragMode == .move else { return }

                let duration = max(BlockRules.minDuration, liveEnd - liveStart)

                // Snap on drop, then resolve overlaps into the nearest valid gap.
                let snappedStart = BlockRules.snap(liveStart)
                var s = snappedStart
                var e = snappedStart + duration
                (s, e) = BlockRules.clampStartEnd(start: s, end: e)

                let final = clampToAvoidOverlap(start: s, end: e, excluding: block.id)
                block.startMin = final.0
                block.endMin = final.1

                // Keep preview aligned with committed value until the view refreshes.
                liveStart = final.0
                liveEnd = final.1
                selectionBlock = nil
            }
    }

    private func resizeGesture(for block: TimeBlock, mode: BlockDragMode) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { drag in
                guard editable else { return }
                if activeId != block.id {
                    activeId = block.id
                    dragMode = mode
                    draftStart = block.startMin
                    draftEnd = block.endMin
                    liveStart = block.startMin
                    liveEnd = block.endMin
                }

                let deltaMin = Int(drag.translation.height / pixelsPerMinute)

                var newStart = block.startMin
                var newEnd = block.endMin

                if mode == .resizeTop {
                    newStart = BlockRules.snap(block.startMin + deltaMin)
                } else if mode == .resizeBottom {
                    newEnd = BlockRules.snap(block.endMin + deltaMin)
                }

                (newStart, newEnd) = BlockRules.clampStartEnd(start: newStart, end: newEnd)
                let clamped = clampToAvoidOverlap(start: newStart, end: newEnd, excluding: block.id)

                liveStart = clamped.0
                liveEnd = clamped.1
                block.startMin = liveStart
                block.endMin = liveEnd
            }
            .onEnded { _ in
                selectionBlock = nil
                activeId = nil
                dragMode = .none
            }
    }

    private func clampToAvoidOverlap(start: Int, end: Int, excluding excludedId: UUID?) -> (Int, Int) {
        var s = start
        var e = end
        let duration = e - s

        // Keep sorted
        let others = blocks
            .filter { $0.id != excludedId }
            .sorted(by: { $0.startMin < $1.startMin })

        // If overlap, clamp to nearest valid gap; MVP approach:
        // Find all gaps in day that can fit duration, choose the one closest to desired start.
        var gaps: [(Int, Int)] = []
        var cursor = BlockRules.dayStart

        for b in others {
            if cursor < b.startMin {
                gaps.append((cursor, b.startMin))
            }
            cursor = max(cursor, b.endMin)
        }
        if cursor < BlockRules.dayEnd {
            gaps.append((cursor, BlockRules.dayEnd))
        }

        // Find gap that fits
        let fitting = gaps.filter { ($0.1 - $0.0) >= duration }
        if fitting.isEmpty { return (s, e) }

        // Clamp into closest gap
        var best: (Int, Int) = fitting[0]
        var bestDist = Int.max

        for g in fitting {
            let gS = g.0
            let gE = g.1
            let clampedS = max(gS, min(gE - duration, s))
            let dist = abs(clampedS - s)
            if dist < bestDist {
                bestDist = dist
                best = g
            }
        }

        s = max(best.0, min(best.1 - duration, s))
        e = s + duration
        (s, e) = BlockRules.clampStartEnd(start: s, end: e)
        return (s, e)
    }
}

struct BlockDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query private var tasks: [TaskItem]

    let block: TimeBlock

    @State private var outcome: BlockOutcome = .planned
    @State private var actual: String = ""
    @State private var selectedTask: TaskItem?

    init(block: TimeBlock) {
        self.block = block
        _tasks = Query(sort: [SortDescriptor(\TaskItem.createdAt, order: .reverse)])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Time") {
                    Text("\(DateUtils.timeString(fromMinutes: block.startMin))–\(DateUtils.timeString(fromMinutes: block.endMin))")
                }

                Section("Planned task") {
                    Picker("Task", selection: $selectedTask) {
                        Text("Unassigned").tag(TaskItem?.none)
                        ForEach(tasks, id: \.id) { t in
                            Text(t.title).tag(TaskItem?.some(t))
                        }
                    }
                }

                Section("Outcome") {
                    Picker("Outcome", selection: $outcome) {
                        ForEach(BlockOutcome.allCases, id: \.self) { o in
                            Text(o.rawValue.capitalized).tag(o)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("What I did instead (optional)") {
                    TextField("Describe actual activity…", text: $actual, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    Button(role: .destructive) {
                        modelContext.delete(block)
                        dismiss()
                    } label: {
                        Text("Delete block")
                    }
                }
            }
            .navigationTitle("Block")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        block.plannedTask = selectedTask
                        block.outcome = outcome
                        block.actualText = actual
                        dismiss()
                    }
                }
            }
            .onAppear {
                selectedTask = block.plannedTask
                outcome = block.outcome
                actual = block.actualText
            }
        }
    }
}
