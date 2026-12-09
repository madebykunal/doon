import Foundation

public struct ParsedRepeat: Equatable, Sendable {
    public let text: String
    public let rule: RepeatRule
    public let label: String
}

public enum ParseRepeat {
    private static let weekdayWords: [String: Int] = [
        "sun": 0, "sunday": 0,
        "mon": 1, "monday": 1,
        "tue": 2, "tues": 2, "tuesday": 2,
        "wed": 3, "weds": 3, "wednesday": 3,
        "thu": 4, "thur": 4, "thurs": 4, "thursday": 4,
        "fri": 5, "friday": 5,
        "sat": 6, "saturday": 6,
    ]

    private static let day = "(?:sun(?:day)?|mon(?:day)?|tue(?:s|sday)?|wed(?:s|nesday)?|thu(?:r|rs|rsday)?|fri(?:day)?|sat(?:urday)?)s?"
    private static let dayList = "\(day)(?:\\s*(?:,|and|&|,\\s*and)\\s*\(day))*"
    private static let ord = "(\\d{1,2})(?:st|nd|rd|th)"
    private static let trailing = Rx("[,;:–—-]+$", ignoreCase: false)
    private static let word = Rx("[a-z]+", ignoreCase: false)

    private static func every(_ body: String) -> Rx { Rx("(?:^|\\s)every\\s+\(body)\\s*$") }
    private static func plain(_ body: String) -> Rx { Rx("(?:^|\\s)\(body)\\s*$") }

    private static func daysFrom(_ phrase: String) -> [Int] {
        var out: [Int] = []
        for w in word.all(phrase.lowercased()).map(\.value) where w != "and" {
            let base = w.hasSuffix("s") ? String(w.dropLast()) : w
            if let d = weekdayWords[w] ?? weekdayWords[base], !out.contains(d) { out.append(d) }
        }
        return out
    }

    private static func monthDay(_ raw: String) -> RepeatRule? {
        guard let d = Int(raw), (1...31).contains(d) else { return nil }
        return RepeatRule("monthly", 1, byMonthDay: d)
    }

    nonisolated(unsafe) private static let matchers: [(Rx, (RxMatch) -> RepeatRule?)] = [
        (every("other\\s+day"), { _ in RepeatRule("daily", 2) }),
        (every("other\\s+week"), { _ in RepeatRule("weekly", 2) }),
        (every("day"), { _ in RepeatRule("daily", 1) }),
        (plain("daily"), { _ in RepeatRule("daily", 1) }),
        (every("week\\s*days?"), { _ in RepeatRule("weekly", 1, [1, 2, 3, 4, 5]) }),
        (every("week\\s*ends?"), { _ in RepeatRule("weekly", 1, [0, 6]) }),
        (every("week"), { _ in RepeatRule("weekly", 1) }),
        (plain("weekly"), { _ in RepeatRule("weekly", 1) }),
        (every("(\\d{1,3})\\s+(day|week|month|year)s?"), { m in
            let interval = Int(m[1])!
            if interval < 1 { return nil }
            let freq = switch m[2].lowercased() {
            case "day": "daily"
            case "week": "weekly"
            case "month": "monthly"
            default: "yearly"
            }
            return RepeatRule(freq, interval)
        }),
        (every("month\\s+on\\s+(?:the\\s+)?\(ord)"), { m in monthDay(m[1]) }),
        (every("month"), { _ in RepeatRule("monthly", 1) }),
        (plain("monthly"), { _ in RepeatRule("monthly", 1) }),
        (every("year"), { _ in RepeatRule("yearly", 1) }),
        (plain("yearly"), { _ in RepeatRule("yearly", 1) }),
        (every(ord), { m in monthDay(m[1]) }),
        (every("(\(dayList))"), { m in
            let days = daysFrom(m[1])
            return days.isEmpty ? nil : RepeatRule("weekly", 1, days)
        }),
    ]

    public static func parse(_ input: String) -> ParsedRepeat? {
        var source = input
        while let last = source.last, last.isWhitespace { source.removeLast() }
        for (pattern, build) in matchers {
            guard let match = pattern.first(source), let rule = build(match) else { continue }
            let text = trailing.replace(source.utf16Slice(0, match.range.location).trimmed()).trimmed()
            if text.isEmpty { return nil }
            return ParsedRepeat(text: text, rule: rule, label: Recurrence.describe(rule))
        }
        return nil
    }

    public static func ruleOnly(_ phrase: String) -> RepeatRule? { parse("x \(phrase)")?.rule }
}
