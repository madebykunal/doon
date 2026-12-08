import Foundation

/// A repeat rule, stored and synced as JSON: `{"freq","interval","by_weekday","by_month_day"}`.
public struct RepeatRule: Equatable, Hashable, Sendable {
    public var freq: String
    public var interval: Int
    public var byWeekday: [Int]?
    public var byMonthDay: Int?

    public init(_ freq: String, _ interval: Int, _ byWeekday: [Int]? = nil, byMonthDay: Int? = nil) {
        self.freq = freq
        self.interval = interval
        self.byWeekday = byWeekday
        self.byMonthDay = byMonthDay
    }

    public func toJson() -> String {
        var parts = ["\"freq\":\"\(freq)\"", "\"interval\":\(interval)"]
        if let byWeekday { parts.append("\"by_weekday\":[\(byWeekday.map(String.init).joined(separator: ","))]") }
        if let byMonthDay { parts.append("\"by_month_day\":\(byMonthDay)") }
        return "{" + parts.joined(separator: ",") + "}"
    }

    public static func fromJson(_ json: String) -> RepeatRule? {
        guard let data = json.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let freq = o["freq"] as? String else { return nil }
        return RepeatRule(
            freq,
            (o["interval"] as? NSNumber)?.intValue ?? 1,
            (o["by_weekday"] as? [NSNumber])?.map(\.intValue),
            byMonthDay: (o["by_month_day"] as? NSNumber)?.intValue
        )
    }
}

public enum Recurrence {
    private static let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    public static func occursOn(_ rule: RepeatRule, start: DateStr, date: DateStr) -> Bool {
        if date < start { return false }
        let interval = max(1, rule.interval)
        switch rule.freq {
        case "daily":
            return (Dates.dayNumber(date) - Dates.dayNumber(start)) % interval == 0
        case "weekly":
            let weekdays = (rule.byWeekday?.isEmpty == false ? rule.byWeekday! : [Dates.weekdayOf(start)])
            if !weekdays.contains(Dates.weekdayOf(date)) { return false }
            let weeks = (Dates.dayNumber(Dates.startOfWeek(date, 0)) - Dates.dayNumber(Dates.startOfWeek(start, 0))) / 7
            return weeks % interval == 0
        case "monthly":
            let months = (Dates.year(date) - Dates.year(start)) * 12 + (Dates.month(date) - Dates.month(start))
            if months % interval != 0 { return false }
            let wanted = rule.byMonthDay ?? Dates.day(start)
            return Dates.day(date) == min(wanted, Dates.daysInMonth(Dates.year(date), Dates.month(date)))
        case "yearly":
            if Dates.month(start) != Dates.month(date) || (Dates.year(date) - Dates.year(start)) % interval != 0 { return false }
            return Dates.day(date) == min(Dates.day(start), Dates.daysInMonth(Dates.year(date), Dates.month(date)))
        default:
            return false
        }
    }

    public static func expand(_ rule: RepeatRule, start: DateStr, end: DateStr?, from: DateStr, to: DateStr) -> [DateStr] {
        let first = from > start ? from : start
        let last = (end != nil && end! < to) ? end! : to
        var dates: [DateStr] = []
        var d = first
        while d <= last {
            if occursOn(rule, start: start, date: d) { dates.append(d) }
            d = Dates.addDays(d, 1)
        }
        return dates
    }

    static func ordinal(_ n: Int) -> String {
        let teen = n % 100
        if (11...13).contains(teen) { return "\(n)th" }
        let suffixes = ["th", "st", "nd", "rd"]
        return "\(n)" + (n % 10 < suffixes.count ? suffixes[n % 10] : "th")
    }

    private static func listDays(_ days: [Int]) -> String {
        let names = days.sorted().map { dayNames[$0] }
        if names.count == 1 { return names[0] }
        return names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    public static func describe(_ rule: RepeatRule) -> String {
        let n = max(1, rule.interval)
        switch rule.freq {
        case "daily":
            return n == 1 ? "Repeats daily" : n == 2 ? "Repeats every other day" : "Repeats every \(n) days"
        case "weekly":
            let days = rule.byWeekday ?? []
            let sorted = days.sorted().map(String.init).joined(separator: ",")
            if n == 1 && sorted == "1,2,3,4,5" { return "Repeats every weekday" }
            if n == 1 && sorted == "0,6" { return "Repeats every weekend" }
            let on = days.isEmpty ? "" : " on \(listDays(days))"
            return n == 1 ? "Repeats weekly\(on)" : n == 2 ? "Repeats every other week\(on)" : "Repeats every \(n) weeks\(on)"
        case "monthly":
            let on = rule.byMonthDay.map { " on the \(ordinal($0))" } ?? ""
            return n == 1 ? "Repeats monthly\(on)" : "Repeats every \(n) months\(on)"
        default:
            return n == 1 ? "Repeats yearly" : "Repeats every \(n) years"
        }
    }
}
