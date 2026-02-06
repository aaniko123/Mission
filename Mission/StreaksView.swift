import SwiftUI
import SwiftData

struct StreaksView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: [SortDescriptor(\Habit.createdAt, order: .reverse)])
    private var habits: [Habit]

    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(habits, id: \.id) { h in
                    NavigationLink {
                        HabitDetailView(habit: h)
                    } label: {
                        HabitRow(habit: h)
                    }
                }
                .onDelete { indexSet in
                    for idx in indexSet {
                        modelContext.delete(habits[idx])
                    }
                }
            }
            .navigationTitle("Streaks")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showingAdd) { AddHabitSheet() }
        }
    }
}

struct HabitRow: View {
    let habit: Habit

    var body: some View {
        let stats = HabitStats.compute(habit: habit)
        VStack(alignment: .leading, spacing: 4) {
            Text(habit.name).font(.headline)
            Text("Streak: \(stats.currentStreak)  •  30d: \(stats.last30Rate)%  •  Year: \(stats.last365Rate)%")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct AddHabitSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var name: String = ""
    @State private var schedule: HabitScheduleType = .daily
    @State private var target: Int = 3

    var body: some View {
        NavigationStack {
            Form {
                Section("Habit") {
                    TextField("Name", text: $name)
                }
                Section("Schedule") {
                    Picker("Type", selection: $schedule) {
                        ForEach(HabitScheduleType.allCases, id: \.self) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    if schedule == .timesPerWeek {
                        Stepper("Target: \(target)/week", value: $target, in: 1...7)
                    }
                }
            }
            .navigationTitle("New Habit")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let h = Habit(name: name, scheduleType: schedule, timesPerWeekTarget: target)
                        modelContext.insert(h)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct HabitDetailView: View {
    @Environment(\.modelContext) private var modelContext

    @Bindable var habit: Habit
    @State private var mode: HeatmapMode = .month
    @State private var anchorDate: Date = DateUtils.startOfDay(Date())

    var body: some View {
        VStack(spacing: 12) {
            Picker("Mode", selection: $mode) {
                Text("Week").tag(HeatmapMode.week)
                Text("Month").tag(HeatmapMode.month)
                Text("Year").tag(HeatmapMode.year)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            HeatmapView(
                habit: habit,
                mode: mode,
                anchorDate: anchorDate,
                onToggleDay: { d in
                    toggleCompletion(for: d)
                }
            )

            metrics

            Text("Tap any day to toggle completion")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Mark Today Done") {
                toggleCompletion(for: Date())
            }
            .buttonStyle(.borderedProminent)
            .padding(.bottom, 12)
        }
        .navigationTitle(habit.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var metrics: some View {
        let stats = HabitStats.compute(habit: habit)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Metrics").font(.headline)
            Text("Current streak: \(stats.currentStreak)")
            Text("Last 7 days: \(stats.last7Rate)%")
            Text("Last 30 days: \(stats.last30Rate)%")
            Text("Last 365 days: \(stats.last365Rate)%")
        }
        .font(.subheadline)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
        .padding(.horizontal)
    }

    private func toggleCompletion(for date: Date) {
        let day = DateUtils.startOfDay(date)
        let today = DateUtils.startOfDay(Date())
        guard day <= today else { return }

        if let existing = habit.completions.first(where: { DateUtils.startOfDay($0.day) == day && $0.value > 0 }) {
            // Remove completion entirely so SwiftUI/SwiftData reliably refreshes the heatmap (especially the year grid)
            habit.completions.removeAll(where: { $0.id == existing.id })
            modelContext.delete(existing)
        } else {
            let c = HabitCompletion(day: day, value: 1, habit: habit)
            modelContext.insert(c)
            habit.completions.append(c)
        }
    }
}

enum HeatmapMode: String, CaseIterable {
    case week, month, year
}

struct HeatmapView: View {
    @Bindable var habit: Habit
    let mode: HeatmapMode
    let anchorDate: Date
    let onToggleDay: (Date) -> Void

    var body: some View {
        switch mode {
        case .week:
            WeekHeatmap(habit: habit, anchorDate: anchorDate, onToggleDay: onToggleDay)
        case .month:
            MonthHeatmap(habit: habit, anchorDate: anchorDate, onToggleDay: onToggleDay)
        case .year:
            YearHeatmap(habit: habit, anchorDate: anchorDate, onToggleDay: onToggleDay)
        }
    }
}

struct WeekHeatmap: View {
    @Bindable var habit: Habit
    let anchorDate: Date
    let onToggleDay: (Date) -> Void

    var body: some View {
        let start = DateUtils.weekStart(for: anchorDate)
        let days = (0..<7).map { DateUtils.addDays(start, $0) }

        HStack(spacing: 10) {
            ForEach(days, id: \.self) { d in
                HeatCell(
                    date: d,
                    isDone: HabitStats.isDone(habit: habit, day: d),
                    onTap: { onToggleDay(d) }
                )
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
        .padding(.horizontal)
    }
}

struct MonthHeatmap: View {
    @Bindable var habit: Habit
    let anchorDate: Date
    let onToggleDay: (Date) -> Void

    var body: some View {
        let cal = Calendar.current
        let startOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: anchorDate)) ?? anchorDate
        let range = cal.range(of: .day, in: .month, for: startOfMonth) ?? 1..<31
        let days: [Date] = range.compactMap { day -> Date? in
            cal.date(byAdding: .day, value: day - 1, to: startOfMonth)
        }

        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(days, id: \.self) { d in
                HeatCell(
                    date: d,
                    isDone: HabitStats.isDone(habit: habit, day: d),
                    onTap: { onToggleDay(d) }
                )
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
        .padding(.horizontal)
    }
}

struct YearHeatmap: View {
    @Bindable var habit: Habit
    let anchorDate: Date
    let onToggleDay: (Date) -> Void

    var body: some View {
        let cal = Calendar.current
        let end = DateUtils.startOfDay(anchorDate)
        let thisMonthStart = cal.date(from: cal.dateComponents([.year, .month], from: end)) ?? end

        // Show the last 12 months (current month first)
        let monthStarts: [Date] = (0..<12).compactMap { i in
            cal.date(byAdding: .month, value: -i, to: thisMonthStart)
        }

        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(monthStarts, id: \.self) { monthStart in
                    let daysInMonth = monthDays(for: monthStart)
                    let leading = leadingBlankCount(for: monthStart)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(monthStart.formatted(.dateTime.month(.abbreviated).year()))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        LazyVGrid(columns: columns, spacing: 4) {
                            // Leading blanks so day 1 aligns with weekday
                            ForEach(0..<leading, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.clear)
                                    .frame(height: 12)
                            }

                            ForEach(daysInMonth, id: \.self) { d in
                                HeatCell(
                                    date: d,
                                    isDone: HabitStats.isDone(habit: habit, day: d),
                                    compact: true,
                                    onTap: { onToggleDay(d) }
                                )
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.06)))
                }
            }
            .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: 320)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
        .padding(.horizontal)
    }

    private func monthDays(for monthStart: Date) -> [Date] {
        let cal = Calendar.current
        let range = cal.range(of: .day, in: .month, for: monthStart) ?? 1..<31
        return range.compactMap { day -> Date? in
            cal.date(byAdding: .day, value: day - 1, to: monthStart)
        }
    }

    private func leadingBlankCount(for monthStart: Date) -> Int {
        let cal = Calendar.current
        let firstWeekday = cal.firstWeekday // 1...7
        let weekday = cal.component(.weekday, from: monthStart) // 1...7
        // Convert to 0...6 offset from the calendar's firstWeekday
        return (weekday - firstWeekday + 7) % 7
    }
}

struct HeatCell: View {
    let date: Date
    let isDone: Bool
    var compact: Bool = false
    var onTap: (() -> Void)? = nil

    var body: some View {
        RoundedRectangle(cornerRadius: compact ? 4 : 8)
            .fill(isDone ? Color.green.opacity(0.6) : Color.secondary.opacity(0.12))
            .frame(height: compact ? 12 : 28)
            .overlay(
                compact ? nil :
                    Text(Calendar.current.component(.day, from: date).description)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            )
            .contentShape(RoundedRectangle(cornerRadius: compact ? 4 : 8))
            .onTapGesture {
                onTap?()
            }
    }
}

struct HabitStatsResult {
    let currentStreak: Int
    let last7Rate: Int
    let last30Rate: Int
    let last365Rate: Int
}

enum HabitStats {
    static func isDone(habit: Habit, day: Date) -> Bool {
        let d = DateUtils.startOfDay(day)
        return habit.completions.contains(where: { DateUtils.startOfDay($0.day) == d && $0.value > 0 })
    }

    static func compute(habit: Habit) -> HabitStatsResult {
        let today = DateUtils.startOfDay(Date())

        func rate(lastDays n: Int) -> Int {
            let start = DateUtils.addDays(today, -(n - 1))
            let days = (0..<n).map { DateUtils.addDays(start, $0) }
            let doneCount = days.filter { isDone(habit: habit, day: $0) }.count
            return Int((Double(doneCount) / Double(n) * 100.0).rounded())
        }

        func streak() -> Int {
            var s = 0
            var cursor = today
            while isDone(habit: habit, day: cursor) {
                s += 1
                cursor = DateUtils.addDays(cursor, -1)
            }
            return s
        }

        return HabitStatsResult(
            currentStreak: streak(),
            last7Rate: rate(lastDays: 7),
            last30Rate: rate(lastDays: 30),
            last365Rate: rate(lastDays: 365)
        )
    }
}
