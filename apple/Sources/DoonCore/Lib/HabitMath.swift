import Foundation

public struct DayLog: Equatable, Sendable {
    public let date: DateStr
    public let count: Int

    public init(_ date: DateStr, _ count: Int) {
        self.date = date
        self.count = count
    }
}

public struct Schedule: Equatable, Sendable {
    public let kind: String
    public let target: Int
    public let days: Int
    public let startDate: DateStr

    public init(_ kind: String, _ target: Int, _ days: Int, _ startDate: DateStr) {
        self.kind = kind
        self.target = target
        self.days = days
        self.startDate = startDate
    }
}

public enum DayState: Sendable { case done, partial, missed, off, open, clean, slip, none }

public enum HabitMath {
    public static let everyDay = 0b1111111
    public static let weekdays = 0b0111110

    public static func isScheduled(_ days: Int, _ date: DateStr) -> Bool { days & (1 << Dates.weekdayOf(date)) != 0 }

    public static func countOn(_ logs: [DayLog], _ date: DateStr) -> Int { logs.first { $0.date == date }?.count ?? 0 }

    private static func doneDates(_ habit: Schedule, _ logs: [DayLog]) -> Set<DateStr> {
        Set(logs.filter { $0.count >= habit.target }.map(\.date))
    }

    /// Logs are newest first, as the repository returns them.
    private static func lastSlip(_ habit: Schedule, _ logs: [DayLog], _ onOrBefore: DateStr) -> DateStr? {
        logs.first { $0.date <= onOrBefore && $0.date >= habit.startDate }?.date
    }

    public static func currentStreak(_ habit: Schedule, _ logs: [DayLog], _ today: DateStr) -> Int {
        if habit.kind == "quit" { return max(0, Dates.diffDays(lastSlip(habit, logs, today) ?? habit.startDate, today)) }
        let done = doneDates(habit, logs)
        var streak = 0
        var date = done.contains(today) ? today : Dates.addDays(today, -1)
        while date >= habit.startDate {
            if isScheduled(habit.days, date) {
                if !done.contains(date) { break }
                streak += 1
            }
            date = Dates.addDays(date, -1)
        }
        return streak
    }

    public static func bestStreak(_ habit: Schedule, _ logs: [DayLog], _ today: DateStr) -> Int {
        if habit.kind == "quit" {
            let slips = logs.map(\.date).filter { $0 >= habit.startDate && $0 <= today }.sorted()
            var best = 0
            var from = habit.startDate
            for slip in slips + [today] {
                best = max(best, Dates.diffDays(from, slip))
                from = slip
            }
            return best
        }
        let done = doneDates(habit, logs)
        var best = 0
        var run = 0
        var date = habit.startDate
        while date <= today {
            if isScheduled(habit.days, date) {
                if done.contains(date) {
                    run += 1
                    best = max(best, run)
                } else if date != today {
                    run = 0
                }
            }
            date = Dates.addDays(date, 1)
        }
        return best
    }

    public static func dayState(_ habit: Schedule, _ logs: [DayLog], _ date: DateStr, _ today: DateStr) -> DayState {
        if date > today || date < habit.startDate { return .none }
        let count = countOn(logs, date)
        if habit.kind == "quit" { return count > 0 ? .slip : .clean }
        if count >= habit.target { return .done }
        if !isScheduled(habit.days, date) { return .off }
        if count > 0 { return .partial }
        return date == today ? .open : .missed
    }

    public static func streakUnit(_ habit: Schedule, _ streak: Int) -> String {
        habit.kind == "quit" ? (streak == 1 ? "day free" : "days free") : (streak == 1 ? "day in a row" : "days in a row")
    }

    public static func recentRate(_ habit: Schedule, _ logs: [DayLog], _ today: DateStr, window: Int = 30) -> Int? {
        let done = doneDates(habit, logs)
        var scheduled = 0
        var hit = 0
        for i in 0..<window {
            let date = Dates.addDays(today, -i)
            if date < habit.startDate { break }
            if !isScheduled(habit.days, date) { continue }
            if date == today && !done.contains(date) { continue }
            scheduled += 1
            if done.contains(date) { hit += 1 }
        }
        return scheduled == 0 ? nil : hit * 100 / scheduled
    }

    public static func missedLastTime(_ habit: Schedule, _ logs: [DayLog], _ today: DateStr) -> Bool {
        let done = doneDates(habit, logs)
        var date = Dates.addDays(today, -1)
        for _ in 0..<7 {
            if date < habit.startDate { return false }
            if isScheduled(habit.days, date) { return !done.contains(date) }
            date = Dates.addDays(date, -1)
        }
        return false
    }

    public static func scheduleLine(_ habit: Schedule, _ weekStartsOn: Int) -> String {
        if habit.kind == "quit" { return "Stopped on \(Dates.format(habit.startDate, "d MMM yyyy"))" }
        let times = habit.target == 1 ? "" : "\(habit.target) times a day, "
        if habit.days == weekdays { return (times + "on weekdays").capitalizedFirst() }
        let line: String
        if habit.days == everyDay {
            line = "\(times)every day"
        } else {
            let names = (0..<7).map { (weekStartsOn + $0) % 7 }
                .filter { habit.days & (1 << $0) != 0 }
                .map { Dates.format(Dates.addDays("2026-11-01", $0), "EEE") }
            line = times + names.joined(separator: ", ")
        }
        return line.capitalizedFirst()
    }

    public static func nextCount(_ habit: Schedule, _ current: Int) -> Int {
        if habit.kind == "quit" { return current > 0 ? 0 : 1 }
        return current >= habit.target ? 0 : current + 1
    }
}
