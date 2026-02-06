import Foundation

struct DateUtils {
    static let calendar = Calendar.current

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func addDays(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func weekdayIndex(_ date: Date) -> Int {
        // 1=Sunday...7=Saturday
        calendar.component(.weekday, from: date)
    }

    static func minutesSinceMidnight(_ date: Date) -> Int {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    static func timeString(fromMinutes min: Int) -> String {
        let h = min / 60
        let m = min % 60
        let hh = String(format: "%02d", h)
        let mm = String(format: "%02d", m)
        return "\(hh):\(mm)"
    }

    static func weekStart(for date: Date) -> Date {
        let cal = calendar
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return cal.date(from: comps) ?? startOfDay(date)
    }
}

struct BlockRules {
    static let snapStep = 15              // minutes
    static let minDuration = 15           // minutes
    static let dayStart = 0
    static let dayEnd = 1440

    static func snap(_ minute: Int) -> Int {
        let step = snapStep
        let rounded = Int((Double(minute) / Double(step)).rounded()) * step
        return max(dayStart, min(dayEnd, rounded))
    }

    static func clampStartEnd(start: Int, end: Int) -> (Int, Int) {
        let s = max(dayStart, min(dayEnd - minDuration, start))
        var e = max(s + minDuration, min(dayEnd, end))
        if e - s < minDuration { e = min(dayEnd, s + minDuration) }
        return (s, e)
    }

    static func overlaps(_ aS: Int, _ aE: Int, _ bS: Int, _ bE: Int) -> Bool {
        // [s,e) overlap
        return aS < bE && bS < aE
    }
}
