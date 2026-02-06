import SwiftUI
import SwiftData

struct PlanDayView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var day: Date = DateUtils.startOfDay(Date())
    enum PlanRange: String, CaseIterable, Identifiable {
        case day = "Day"
        case week = "Week"
        case month = "Month"
        var id: String { rawValue }
    }

    @State private var range: PlanRange = .day

    @State private var newTaskTitle: String = ""
    @State private var showingAddTask = false

    @Query(sort: [SortDescriptor(\TaskItem.createdAt, order: .reverse)])
    private var tasks: [TaskItem]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header

                Divider()

                Group {
                    switch range {
                    case .day:
                        GeometryReader { geo in
                            let totalH = geo.size.height
                            let timelineH = max(320, totalH * 0.62)
                            let todoH = max(180, totalH - timelineH - 1)

                            VStack(spacing: 0) {
                                TimelineView(day: day, editable: true, showOutcomeColors: false)
                                    .frame(height: timelineH, alignment: .top)
                                    .clipped()

                                Divider()

                                taskInbox
                                    .frame(height: todoH, alignment: .topLeading)
                            }
                        }

                    case .week:
                        GeometryReader { geo in
                            let totalH = geo.size.height
                            let timelineH = max(320, totalH * 0.62)
                            let todoH = max(180, totalH - timelineH - 1)

                            VStack(spacing: 0) {
                                ThreeDayWeekTimeline(
                                    selectedDay: day,
                                    onTapDay: { picked in
                                        day = DateUtils.startOfDay(picked)
                                        range = .day
                                    }
                                )
                                .frame(height: timelineH, alignment: .top)
                                .clipped()

                                Divider()

                                taskInbox
                                    .frame(height: todoH, alignment: .topLeading)
                            }
                        }

                    case .month:
                        MonthCalendarView(
                            selectedDay: $day,
                            tasks: tasks,
                            onSelectDay: { picked in
                                day = DateUtils.startOfDay(picked)
                                range = .week
                            }
                        )
                    }
                }
            }
            .navigationTitle("Plan Day")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if range != .month {
                        Button {
                            showingAddTask = true
                        } label: {
                            Image(systemName: "plus")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingAddTask) {
                AddTaskSheet(plannedDay: day)
            }
        }
    }

    private var inboxTasks: [TaskItem] {
        if range == .month { return [] }
        let d = DateUtils.startOfDay(day)
        return tasks
            .filter { !$0.isComplete }
            .filter { ($0.plannedDay == nil) || (DateUtils.startOfDay($0.plannedDay!) == d) }
    }

    private var header: some View {
        HStack {
            Button {
                step(-1)
            } label: {
                Image(systemName: "chevron.left")
            }

            Spacer()

            Menu {
                Picker("View", selection: $range) {
                    ForEach(PlanRange.allCases) { r in
                        Text(r.rawValue).tag(r)
                    }
                }

                Divider()

                Button("Today") {
                    day = DateUtils.startOfDay(Date())
                }
            } label: {
                VStack(spacing: 4) {
                    Text(day.formatted(date: .abbreviated, time: .omitted))
                        .font(.headline)
                    if range != .day {
                        Text(range.rawValue)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }

            Spacer()

            Button {
                step(1)
            } label: {
                Image(systemName: "chevron.right")
            }
        }
        .padding()
    }

    private func step(_ direction: Int) {
        switch range {
        case .day:
            day = DateUtils.addDays(day, direction)
        case .week:
            day = DateUtils.addDays(day, 7 * direction)
        case .month:
            let cal = Calendar.current
            day = cal.date(byAdding: .month, value: direction, to: day) ?? day
        }
    }

    private var rangePicker: some View {
        weekStrip
            .padding(.horizontal)
            .padding(.vertical, 10)
    }

    private var weekStrip: some View {
        let start = DateUtils.weekStart(for: day)
        let days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(days, id: \.self) { d in
                    let isSelected = DateUtils.startOfDay(d) == DateUtils.startOfDay(day)
                    Button {
                        day = DateUtils.startOfDay(d)
                        range = .day
                    } label: {
                        VStack(spacing: 4) {
                            Text(d.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(d.formatted(.dateTime.day()))
                                .font(.headline)
                        }
                        .frame(width: 56, height: 56)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.10))
                        )
                    }
                }
            }
        }
    }

    private var taskInbox: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("To-Do List")
                .font(.headline)

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(inboxTasks, id: \.id) { t in
                        TaskRow(task: t)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.vertical, 10)
    }
}

struct TaskRow: View {
    @Environment(\.modelContext) private var modelContext
    let task: TaskItem

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.subheadline)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let project = task.project {
                    Text(project.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                task.isComplete.toggle()
            } label: {
                Image(systemName: task.isComplete ? "checkmark.circle.fill" : "circle")
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
        .draggable(task.id.uuidString) {
            Text(task.title).padding(8)
        }
    }
}

struct AddTaskSheet: View {
    let plannedDay: Date

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: [SortDescriptor(\Project.createdAt, order: .reverse)])
    private var projects: [Project]

    @State private var title: String = ""
    @State private var detail: String = ""
    @State private var estimate: Int = 30
    @State private var selectedProject: Project?

    var body: some View {
        NavigationStack {
            Form {
                Section("Task") {
                    TextField("Title", text: $title)
                    TextField("Details (optional)", text: $detail, axis: .vertical)
                        .lineLimit(2...4)
                    Stepper("Estimate: \(estimate) min", value: $estimate, in: 5...240, step: 5)
                }

                Section("Project (optional)") {
                    Picker("Project", selection: $selectedProject) {
                        Text("None").tag(Project?.none)
                        ForEach(projects, id: \.id) { p in
                            Text(p.name).tag(Project?.some(p))
                        }
                    }
                }
            }
            .navigationTitle("New Task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let normalized = DateUtils.startOfDay(plannedDay)
                        let task = TaskItem(
                            title: title,
                            detail: detail,
                            estimateMinutes: estimate,
                            isComplete: false,
                            plannedDay: normalized,
                            project: selectedProject
                        )
                        modelContext.insert(task)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct MonthCalendarView: View {
    @Binding var selectedDay: Date
    let tasks: [TaskItem]
    let onSelectDay: (Date) -> Void

    private var yearStart: Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year], from: selectedDay)
        return cal.date(from: comps) ?? DateUtils.startOfDay(selectedDay)
    }

    private var months: [Date] {
        let cal = Calendar.current
        // 12 months for the currently selected year (Jan..Dec)
        return (0..<12).compactMap { cal.date(byAdding: .month, value: $0, to: startOfMonth(for: yearStart)) }
    }

    private var tasksByDay: [Date: [TaskItem]] {
        // Group tasks by planned day so we can display small chips in the grid
        let normalized: [(Date, TaskItem)] = tasks.compactMap { t in
            guard let d = t.plannedDay else { return nil }
            return (DateUtils.startOfDay(d), t)
        }
        return Dictionary(grouping: normalized, by: { $0.0 }).mapValues { $0.map { $0.1 } }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(months, id: \.self) { m in
                        MonthSection(
                            monthStart: m,
                            selectedDay: $selectedDay,
                            tasksByDay: tasksByDay,
                            onSelectDay: onSelectDay
                        )
                        .id(m)
                    }
                }
                .padding(.horizontal)
                .padding(.top, 10)
                .padding(.bottom, 90) // space above tab bar
            }
            .overlay(alignment: .bottomLeading) {
                Button {
                    selectedDay = DateUtils.startOfDay(Date())
                    // Jump to current month
                    let cal = Calendar.current
                    let cur = startOfMonth(for: selectedDay)
                    withAnimation(.easeInOut) {
                        proxy.scrollTo(cur, anchor: .top)
                    }
                } label: {
                    Text("Today")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .padding(.leading, 16)
                .padding(.bottom, 18)
            }
            .onAppear {
                let cal = Calendar.current
                let cur = startOfMonth(for: selectedDay)
                // Scroll to the selected month on first display
                DispatchQueue.main.async {
                    proxy.scrollTo(cur, anchor: .top)
                }
            }
        }
    }

    private func startOfMonth(for date: Date) -> Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: date)
        return cal.date(from: comps) ?? date
    }
}

private struct MonthSection: View {
    let monthStart: Date
    @Binding var selectedDay: Date
    let tasksByDay: [Date: [TaskItem]]
    let onSelectDay: (Date) -> Void

    private var cal: Calendar { .current }

    private var days: [Date] {
        // Build a full grid (leading/trailing days) to fill whole weeks.
        let monthRange = cal.range(of: .day, in: .month, for: monthStart) ?? 1..<2
        let first = monthStart
        let firstWeekday = cal.component(.weekday, from: first) // 1..7
        let leading = (firstWeekday - cal.firstWeekday + 7) % 7

        let last = cal.date(byAdding: .day, value: (monthRange.count - 1), to: first) ?? first
        let lastWeekday = cal.component(.weekday, from: last)
        let trailing = (7 - ((lastWeekday - cal.firstWeekday + 7) % 7) - 1 + 7) % 7

        let start = cal.date(byAdding: .day, value: -leading, to: first) ?? first
        let total = monthRange.count + leading + trailing
        return (0..<total).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(monthStart.formatted(.dateTime.month(.wide)))
                .font(.largeTitle.weight(.bold))

            // Weekday symbols row
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(shortWeekdaySymbols(), id: \.self) { s in
                    Text(s)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }

            // Day grid
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 10) {
                ForEach(days, id: \.self) { d in
                    let inMonth = cal.isDate(d, equalTo: monthStart, toGranularity: .month)
                    let isSelected = DateUtils.startOfDay(d) == DateUtils.startOfDay(selectedDay)
                    let isToday = DateUtils.startOfDay(d) == DateUtils.startOfDay(Date())
                    let key = DateUtils.startOfDay(d)
                    let dayTasks = tasksByDay[key] ?? []

                    Button {
                        selectedDay = DateUtils.startOfDay(d)
                        onSelectDay(selectedDay)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(d.formatted(.dateTime.day()))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(inMonth ? .primary : .secondary)
                                    .padding(.leading, 6)
                                    .padding(.top, 6)

                                Spacer(minLength: 0)

                                if isToday {
                                    Circle()
                                        .fill(Color.accentColor)
                                        .frame(width: 6, height: 6)
                                        .padding(.trailing, 6)
                                        .padding(.top, 8)
                                }
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                // Show up to 2 task chips like the Calendar app.
                                ForEach(dayTasks.prefix(2), id: \.id) { t in
                                    Text(t.title)
                                        .font(.caption2)
                                        .lineLimit(1)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(Color.secondary.opacity(0.12), in: Capsule())
                                }

                                if dayTasks.count > 2 {
                                    Text("+\(dayTasks.count - 2)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 6)
                                }
                            }
                            .padding(.horizontal, 4)
                            .padding(.bottom, 6)

                            Spacer(minLength: 0)
                        }
                        .frame(height: 84)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isSelected ? Color.accentColor.opacity(0.20) : Color.secondary.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                    .contentShape(Rectangle())
                    .opacity(inMonth ? 1.0 : 0.55)
                }
            }
        }
    }

    private func shortWeekdaySymbols() -> [String] {
        let symbols = cal.shortStandaloneWeekdaySymbols
        let idx = max(0, min(symbols.count - 1, cal.firstWeekday - 1))
        return Array(symbols[idx...] + symbols[..<idx])
    }
}

private struct ThreeDayWeekTimeline: View {
    let selectedDay: Date
    let onTapDay: (Date) -> Void

    private var cal: Calendar { .current }

    private var weekDays: [Date] {
        let start = DateUtils.weekStart(for: selectedDay)
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        GeometryReader { geo in
            let padding: CGFloat = 16
            let spacing: CGFloat = 12
            let columnW = max(110, (geo.size.width - (padding * 2) - (spacing * 2)) / 3)

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: spacing) {
                        ForEach(weekDays, id: \.self) { d in
                            let isSelected = DateUtils.startOfDay(d) == DateUtils.startOfDay(selectedDay)

                            VStack(spacing: 10) {
                                Button {
                                    onTapDay(d)
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(d.formatted(.dateTime.weekday(.abbreviated)))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(d.formatted(.dateTime.day()))
                                            .font(.headline)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.10))
                                    )
                                }
                                .buttonStyle(.plain)

                                TimelineView(day: DateUtils.startOfDay(d), editable: true, showOutcomeColors: false)
                                    .frame(maxWidth: .infinity)
                            }
                            .frame(width: columnW)
                            .id(DateUtils.startOfDay(d))
                        }
                    }
                    .padding(.horizontal, padding)
                    .padding(.top, 10)
                    .padding(.bottom, 20)
                }
                .onAppear {
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(DateUtils.startOfDay(selectedDay), anchor: .center)
                        }
                    }
                }
                .onChange(of: selectedDay) { _, newValue in
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(DateUtils.startOfDay(newValue), anchor: .center)
                        }
                    }
                }
            }
        }
    }
}
