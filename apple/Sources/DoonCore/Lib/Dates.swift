import Foundation

/// A local calendar day as `YYYY-MM-DD`, the format stored in the database and synced.
public typealias DateStr = String

public enum Dates {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var formatters: [String: DateFormatter] = [:]

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    public static func today() -> DateStr { dateOf(Date()) }

    public static func isDateStr(_ value: String?) -> Bool {
        guard let value, value.count == 10, let parts = components(value) else { return false }
        let (y, m, d) = parts
        return m >= 1 && m <= 12 && d >= 1 && d <= daysInMonth(y, m)
    }

    private static func components(_ date: DateStr) -> (Int, Int, Int)? {
        let p = date.split(separator: "-")
        guard p.count == 3, p[0].count == 4, p[1].count == 2, p[2].count == 2,
              let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]) else { return nil }
        return (y, m, d)
    }

    public static func year(_ date: DateStr) -> Int { Int(date.prefix(4))! }
    public static func month(_ date: DateStr) -> Int { Int(date.dropFirst(5).prefix(2))! }
    public static func day(_ date: DateStr) -> Int { Int(date.dropFirst(8).prefix(2))! }

    /// Days since 1970-01-01, matching `LocalDate.toEpochDay`.
    public static func dayNumber(_ date: DateStr) -> Int {
        let (y0, m, d) = components(date)!
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    public static func fromDayNumber(_ n: Int) -> DateStr {
        let z = n + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return makeDate(yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    public static func addDays(_ date: DateStr, _ days: Int) -> DateStr { fromDayNumber(dayNumber(date) + days) }

    public static func diffDays(_ a: DateStr, _ b: DateStr) -> Int { dayNumber(b) - dayNumber(a) }

    /// Adds months, clamping the day to the target month's length like `LocalDate.plusMonths`.
    public static func addMonths(_ date: DateStr, _ months: Int) -> DateStr {
        let total = year(date) * 12 + (month(date) - 1) + months
        let y = Int((Double(total) / 12).rounded(.down))
        let m = total - y * 12 + 1
        return makeDate(y, m, min(day(date), daysInMonth(y, m)))
    }

    public static func makeDate(_ year: Int, _ month: Int, _ day: Int) -> DateStr {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public static func isLeapYear(_ year: Int) -> Bool { (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 }

    public static func daysInMonth(_ year: Int, _ month: Int) -> Int {
        switch month {
        case 2: isLeapYear(year) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    /// 0 = Sunday … 6 = Saturday.
    public static func weekdayOf(_ date: DateStr) -> Int { ((dayNumber(date) + 4) % 7 + 7) % 7 }

    public static func startOfWeek(_ date: DateStr, _ weekStartsOn: Int) -> DateStr {
        addDays(date, -((weekdayOf(date) - weekStartsOn + 7) % 7))
    }

    public static func weekDays(_ weekStart: DateStr) -> [DateStr] { (0..<7).map { addDays(weekStart, $0) } }

    public static func monthGrid(_ year: Int, _ month: Int, _ weekStartsOn: Int) -> [DateStr] {
        let first = startOfWeek(makeDate(year, month, 1), weekStartsOn)
        return (0..<42).map { addDays(first, $0) }
    }

    /// Formats with a Java-style pattern (`EEEE, d MMMM`, `HH:mm`) in English.
    public static func format(_ date: DateStr, _ pattern: String) -> String {
        formatter(pattern).string(from: toDate(date, hour: 12))
    }

    public static func formatMillis(_ ms: Int64, _ pattern: String) -> String {
        formatter(pattern).string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    public static func toDate(_ date: DateStr, hour: Int = 12, minute: Int = 0) -> Date {
        let (y, m, d) = components(date)!
        return calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour, minute: minute))!
    }

    public static func toMillis(_ date: DateStr, hour: Int = 12, minute: Int = 0) -> Int64 {
        Int64((toDate(date, hour: hour, minute: minute).timeIntervalSince1970 * 1000).rounded())
    }

    public static func dateOf(_ date: Date) -> DateStr {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return makeDate(c.year!, c.month!, c.day!)
    }

    public static func dateOfMillis(_ ms: Int64) -> DateStr { dateOf(Date(timeIntervalSince1970: Double(ms) / 1000)) }

    public static func secondsUntilNextMidnight(_ now: Date = Date()) -> TimeInterval {
        let next = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now)!)
        return next.timeIntervalSince(now)
    }

    public static func localeWeekStart() -> Int { (Calendar.current.firstWeekday - 1) % 7 }

    private static func formatter(_ pattern: String) -> DateFormatter {
        lock.lock()
        defer { lock.unlock() }
        if let f = formatters[pattern] { return f }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = .current
        f.dateFormat = pattern
        formatters[pattern] = f
        return f
    }
}

public func parseTime(_ time: String?, fallbackHour: Int = 9) -> (hour: Int, minute: Int) {
    let parts = (time ?? "").split(separator: ":").compactMap { Int($0) }
    return (parts.first ?? fallbackHour, parts.count > 1 ? parts[1] : 0)
}

public func pad2(_ n: Int) -> String { n < 10 && n >= 0 ? "0\(n)" : "\(n)" }
