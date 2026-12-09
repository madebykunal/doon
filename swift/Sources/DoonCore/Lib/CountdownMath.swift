import Foundation

public struct CountdownDates: Equatable, Sendable {
    public let kind: String
    public let targetDate: DateStr
    public let birthYear: Int?

    public init(_ kind: String, _ targetDate: DateStr, birthYear: Int? = nil) {
        self.kind = kind
        self.targetDate = targetDate
        self.birthYear = birthYear
    }
}

public struct CountdownDisplay: Equatable, Sendable {
    public let value: String
    public let unit: String
    public let numeric: Bool
}

public struct DotGrid: Equatable, Sendable {
    public let total: Int
    public let filled: Int
    public let unit: String
    public let elapsedDays: Int
    public let remainingDays: Int
}

public enum CountdownMath {
    public static let alerts: [(Int, String)] = [(0, "On the day"), (1, "1 day before"), (7, "1 week before")]

    private static func yearlyOn(_ target: DateStr, _ year: Int) -> DateStr {
        let month = Dates.month(target)
        let day = Dates.day(target)
        return Dates.makeDate(year, month, month == 2 && day == 29 && !Dates.isLeapYear(year) ? 28 : day)
    }

    private static func monthlyOn(_ target: DateStr, _ year: Int, _ month: Int) -> DateStr {
        Dates.makeDate(year, month, min(Dates.day(target), Dates.daysInMonth(year, month)))
    }

    public static func nextOccurrence(_ item: CountdownDates, _ today: DateStr) -> DateStr {
        let year = Dates.year(today)
        let month = Dates.month(today)
        switch item.kind {
        case "yearly":
            if item.targetDate > today { return item.targetDate }
            let thisYear = yearlyOn(item.targetDate, year)
            return thisYear >= today ? thisYear : yearlyOn(item.targetDate, year + 1)
        case "monthly":
            if item.targetDate > today { return item.targetDate }
            let thisMonth = monthlyOn(item.targetDate, year, month)
            if thisMonth >= today { return thisMonth }
            let next = Dates.addMonths(Dates.makeDate(year, month, 1), 1)
            return monthlyOn(item.targetDate, Dates.year(next), Dates.month(next))
        default:
            return item.targetDate
        }
    }

    public static func previousOccurrence(_ item: CountdownDates, _ today: DateStr) -> DateStr? {
        let next = nextOccurrence(item, today)
        switch item.kind {
        case "yearly":
            return yearlyOn(item.targetDate, Dates.year(next) - 1)
        case "monthly":
            let previous = Dates.addMonths(Dates.makeDate(Dates.year(next), Dates.month(next), 1), -1)
            return monthlyOn(item.targetDate, Dates.year(previous), Dates.month(previous))
        default:
            return nil
        }
    }

    public static func daysUntil(_ item: CountdownDates, _ today: DateStr) -> Int { Dates.diffDays(today, nextOccurrence(item, today)) }

    public static func turningAge(_ item: CountdownDates, _ today: DateStr) -> Int? {
        if item.kind != "yearly" { return nil }
        let began = item.birthYear ?? Dates.year(item.targetDate)
        let age = Dates.year(nextOccurrence(item, today)) - began
        return age > 0 ? age : nil
    }

    private static func ageInYears(_ item: CountdownDates, _ today: DateStr) -> Int? {
        if item.kind == "yearly" { return turningAge(item, today) }
        if item.kind != "since" || item.targetDate > today { return nil }
        let hadBirthday = Dates.month(today) > Dates.month(item.targetDate) ||
            (Dates.month(today) == Dates.month(item.targetDate) && Dates.day(today) >= Dates.day(item.targetDate))
        let years = Dates.year(today) - Dates.year(item.targetDate) - (hadBirthday ? 0 : 1)
        return years > 0 ? years : nil
    }

    public static func titleWithAge(_ item: CountdownDates, _ title: String, _ today: DateStr) -> String {
        guard let age = ageInYears(item, today) else { return title }
        return "\(title) (\(age) \(age == 1 ? "yr" : "yrs"))"
    }

    public static func isPast(_ item: CountdownDates, _ today: DateStr) -> Bool { item.kind == "until" && item.targetDate < today }

    public static func display(_ item: CountdownDates, _ today: DateStr) -> CountdownDisplay {
        if item.kind == "since" {
            let days = Dates.diffDays(item.targetDate, today)
            if days < 0 {
                let left = -days
                return CountdownDisplay(value: "\(left)", unit: left == 1 ? "day to go" : "days to go", numeric: true)
            }
            return CountdownDisplay(value: "\(days + 1)", unit: days == 0 ? "first day" : "days", numeric: true)
        }
        let days = daysUntil(item, today)
        if days == 0 { return CountdownDisplay(value: "Today 🎉", unit: "", numeric: false) }
        if days == 1 { return CountdownDisplay(value: "Tomorrow", unit: "", numeric: false) }
        if days < 0 {
            let ago = -days
            return CountdownDisplay(value: "\(ago)", unit: ago == 1 ? "day ago" : "days ago", numeric: true)
        }
        return CountdownDisplay(value: "\(days)", unit: "days left", numeric: true)
    }

    public static func dateLine(_ item: CountdownDates, _ today: DateStr) -> String {
        if item.kind == "since" { return "Since \(Dates.format(item.targetDate, "d MMM yyyy"))" }
        let next = nextOccurrence(item, today)
        return Dates.format(next, Dates.year(next) == Dates.year(today) ? "EEE, d MMM" : "EEE, d MMM yyyy")
    }

    public static func dotGrid(_ item: CountdownDates, createdOn: DateStr, today: DateStr) -> DotGrid {
        let start: DateStr
        let end: DateStr
        if item.kind == "since" {
            start = item.targetDate
            end = today > item.targetDate ? today : item.targetDate
        } else {
            end = nextOccurrence(item, today)
            let previous = previousOccurrence(item, today)
            var s = (previous != nil && previous! > createdOn) ? previous! : createdOn
            if s > end { s = end }
            start = s
        }
        let span = Dates.diffDays(start, end)
        let elapsed = min(span, max(0, Dates.diffDays(start, today)))
        let unit = span <= 400 ? "day" : span <= 2800 ? "week" : "month"
        let size = unit == "day" ? 1.0 : unit == "week" ? 7.0 : 30.4375
        let total = max(1, Int((Double(span) / size).rounded(.up)))
        return DotGrid(total: total, filled: min(total, Int((Double(elapsed) / size).rounded(.down))), unit: unit, elapsedDays: elapsed, remainingDays: span - elapsed)
    }

    public static func sort<T>(_ items: [T], _ today: DateStr, _ dates: (T) -> CountdownDates) -> [T] {
        let keyed = items.enumerated().map { (i, item) -> (Int, Int, T) in
            let d = dates(item)
            return (d.kind == "since" ? Int.max : daysUntil(d, today), i, item)
        }
        return keyed.sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }.map(\.2)
    }
}
