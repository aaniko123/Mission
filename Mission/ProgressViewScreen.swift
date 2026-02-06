import SwiftUI
import SwiftData

struct ProgressViewScreen: View {
    @Environment(\.modelContext) private var modelContext

    private let day: Date
    @Query private var blocks: [TimeBlock]

    @State private var selectionBlock: TimeBlock?

    init(day: Date = Date()) {
        let normalizedDay = DateUtils.startOfDay(day)
        self.day = normalizedDay

        _blocks = Query(
            filter: #Predicate<TimeBlock> { b in
                b.day == normalizedDay
            },
            sort: [SortDescriptor(\TimeBlock.startMin, order: .forward)]
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if blocks.isEmpty {
                    ContentUnavailableView(
                        "No planned blocks",
                        systemImage: "clock",
                        description: Text("Create time blocks in Plan Day to see progress here.")
                    )
                } else {
                    List {
                        Section {
                            ForEach(blocks, id: \.id) { block in
                                progressRow(block)
                                    .contentShape(Rectangle())
                                    .onTapGesture { selectionBlock = block }
                                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                        Button {
                                            block.outcome = .done
                                            selectionBlock = block
                                        } label: {
                                            Label("Done", systemImage: "checkmark.circle.fill")
                                        }
                                        .tint(.green)

                                        Button {
                                            block.outcome = .planned
                                            block.actualText = ""
                                        } label: {
                                            Label("Planned", systemImage: "calendar")
                                        }
                                        .tint(.gray)
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button {
                                            block.outcome = .missed
                                            selectionBlock = block
                                        } label: {
                                            Label("Missed", systemImage: "xmark.circle.fill")
                                        }
                                        .tint(.red)

                                        Button {
                                            block.outcome = .changed
                                            selectionBlock = block
                                        } label: {
                                            Label("Changed", systemImage: "arrow.triangle.2.circlepath")
                                        }
                                        .tint(.orange)
                                    }
                            }
                        } header: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Progress")
                                    .font(.title2.bold())
                                Text(DateUtils.mediumDateString(day))
                                    .foregroundStyle(.secondary)
                            }
                            .textCase(nil)
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Progress")
            .navigationBarTitleDisplayMode(.large)
        }
        .sheet(item: $selectionBlock) { block in
            BlockDetailSheet(block: block)
        }
    }

    @ViewBuilder
    private func progressRow(_ block: TimeBlock) -> some View {
        let title = block.plannedTask?.title ?? "Unassigned"

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(DateUtils.timeString(fromMinutes: block.startMin))–\(DateUtils.timeString(fromMinutes: block.endMin))")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Text(block.outcome.rawValue.capitalized)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(outcomeColor(block.outcome).opacity(0.18), in: Capsule())
                    .foregroundStyle(outcomeColor(block.outcome))
            }

            Text(title)
                .font(.headline)
                .lineLimit(1)

            if !block.actualText.isEmpty && block.outcome != .planned {
                Text("Actual: \(block.actualText)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 6)
    }

    private func outcomeColor(_ o: BlockOutcome) -> Color {
        switch o {
        case .planned: return .secondary
        case .done: return .green
        case .missed: return .red
        case .changed: return .orange
        }
    }
}

private extension DateUtils {
    static func mediumDateString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: date)
    }
}
