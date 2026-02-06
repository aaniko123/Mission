import Foundation
import SwiftData

enum BlockOutcome: String, Codable, CaseIterable {
    case planned
    case done
    case missed
    case changed
}

enum NoteSection: String, Codable, CaseIterable {
    case notes
    case reflect
    case build
}

enum HabitScheduleType: String, Codable, CaseIterable {
    case daily
    case weekdays
    case timesPerWeek
}

@Model
final class TaskItem {
    var id: UUID
    var title: String
    var detail: String
    var createdAt: Date
    var estimateMinutes: Int
    var isComplete: Bool

    // NEW: day this task is planned for (normalized start-of-day)
    var plannedDay: Date?

    var project: Project?

    init(title: String,
         detail: String = "",
         estimateMinutes: Int = 30,
         isComplete: Bool = false,
         plannedDay: Date? = nil,
         project: Project? = nil) {
        self.id = UUID()
        self.title = title
        self.detail = detail
        self.createdAt = Date()
        self.estimateMinutes = estimateMinutes
        self.isComplete = isComplete
        self.plannedDay = plannedDay
        self.project = project
    }
}

@Model
final class Project {
    var id: UUID
    var name: String
    var createdAt: Date

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.project)
    var tasks: [TaskItem] = []

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.createdAt = Date()
    }
}

@Model
final class TimeBlock {
    var id: UUID
    var day: Date        // normalized to start-of-day
    var startMin: Int    // 0...1439
    var endMin: Int      // 1...1440
    var outcomeRaw: String
    var actualText: String

    // Relationships
    var plannedTask: TaskItem?

    init(day: Date,
         startMin: Int,
         endMin: Int,
         plannedTask: TaskItem? = nil,
         outcome: BlockOutcome = .planned,
         actualText: String = "") {
        self.id = UUID()
        self.day = day
        self.startMin = startMin
        self.endMin = endMin
        self.plannedTask = plannedTask
        self.outcomeRaw = outcome.rawValue
        self.actualText = actualText
    }

    var outcome: BlockOutcome {
        get { BlockOutcome(rawValue: outcomeRaw) ?? .planned }
        set { outcomeRaw = newValue.rawValue }
    }
}

@Model
final class BrainstormEntry {
    var id: UUID
    var sectionRaw: String
    var text: String

    // Store images as a single blob; expose `[Data]` via a computed property.
    // (SwiftData can persist `Data`, but `[Data]` as a stored property can trigger macro/type inference issues.)
    @Attribute(.externalStorage)
    var imageBlob: Data? = nil

    var imageDatas: [Data] {
        get {
            guard let imageBlob else { return [] }
            return (try? JSONDecoder().decode([Data].self, from: imageBlob)) ?? []
        }
        set {
            imageBlob = try? JSONEncoder().encode(newValue)
        }
    }

    var createdAt: Date

    init(section: NoteSection,
         text: String = "",
         imageDatas: [Data] = [],
         createdAt: Date = Date()) {
        self.id = UUID()
        self.sectionRaw = section.rawValue
        self.text = text
        self.createdAt = createdAt
        // Set the stored blob after all stored properties are initialized.
        self.imageBlob = try? JSONEncoder().encode(imageDatas)
    }

    var section: NoteSection {
        get { NoteSection(rawValue: sectionRaw) ?? .notes }
        set { sectionRaw = newValue.rawValue }
    }
}

@Model
final class Habit {
    var id: UUID
    var name: String
    var createdAt: Date

    var scheduleTypeRaw: String
    var timesPerWeekTarget: Int // used only when scheduleType == timesPerWeek

    @Relationship(deleteRule: .cascade, inverse: \HabitCompletion.habit)
    var completions: [HabitCompletion] = []

    init(name: String,
         scheduleType: HabitScheduleType = .daily,
         timesPerWeekTarget: Int = 3) {
        self.id = UUID()
        self.name = name
        self.createdAt = Date()
        self.scheduleTypeRaw = scheduleType.rawValue
        self.timesPerWeekTarget = timesPerWeekTarget
    }

    var scheduleType: HabitScheduleType {
        get { HabitScheduleType(rawValue: scheduleTypeRaw) ?? .daily }
        set { scheduleTypeRaw = newValue.rawValue }
    }
}

@Model
final class HabitCompletion {
    var id: UUID
    var day: Date // normalized start-of-day
    var value: Int // 0/1 for boolean habits; can extend to counts

    var habit: Habit?

    init(day: Date, value: Int = 1, habit: Habit? = nil) {
        self.id = UUID()
        self.day = day
        self.value = value
        self.habit = habit
    }
}
