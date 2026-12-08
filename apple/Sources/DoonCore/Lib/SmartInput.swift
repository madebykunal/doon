import Foundation

public struct SmartResult: Equatable, Sendable {
    public let title: String
    public let date: DateStr?
    public let time: String?
    public let rule: RepeatRule?
    /// Matched phrases as half-open UTF-16 ranges into the input.
    public let spans: [Range<Int>]

    public var found: Bool { date != nil || time != nil || rule != nil }

    public func summary(today: DateStr) -> String {
        var parts: [String] = []
        if let date {
            if date == today { parts.append("Today") }
            else if date == Dates.addDays(today, 1) { parts.append("Tomorrow") }
            else { parts.append(Dates.format(date, Dates.year(date) == Dates.year(today) ? "EEE d MMM" : "EEE d MMM yyyy")) }
        }
        if let time { parts.append(time) }
        if let rule {
            var d = Recurrence.describe(rule)
            if d.hasPrefix("Repeats ") { d.removeFirst(8) }
            parts.append(d.capitalizedFirst())
        }
        return parts.joined(separator: " · ")
    }
}

/// Natural-language parsing of new to-dos ("Gym every mon at 7am"), matching the Kotlin `SmartInput`.
public enum SmartInput {
    private final class Found {
        var date: DateStr?
        var time: String?
        var rule: RepeatRule?
    }

    private typealias Matcher = (RxMatch, DateStr, Found) -> Bool

    private static let b = "(?<![\\p{L}\\p{N}])"
    private static let e = "(?![\\p{L}\\p{N}])"
    private static let wd = "(mon(?:day)?|tue(?:s|sday)?|wed(?:s|nesday)?|thu(?:r|rs|rsday)?|fri(?:day)?|sat(?:urday)?|sun(?:day)?)"
    private static let wdList = "\(wd)(?:\\s*(?:,|and|&|,\\s*and)\\s*\(wd))*"
    private static let month = "(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"
    private static let ord = "(?:st|nd|rd|th)"

    private static let weekdays = ["sun": 0, "mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6]
    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    private static let ambiguousShort: Set<String> = ["sat", "sun", "wed", "mon", "mar", "may"]
    private static let numbers = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7]
    private static let each = Rx("^each")

    private static func weekday(_ word: String) -> Int { weekdays[String(word.lowercased().prefix(3))]! }

    private static func upcoming(_ today: DateStr, _ weekday: Int, includeToday: Bool) -> DateStr {
        let diff = (weekday - Dates.weekdayOf(today) + 7) % 7
        return Dates.addDays(today, diff == 0 && !includeToday ? 7 : diff)
    }

    private static func safeDate(_ year: Int, _ month: Int, _ day: Int) -> DateStr? {
        (1...12).contains(month) && day >= 1 && day <= Dates.daysInMonth(year, month) ? Dates.makeDate(year, month, day) : nil
    }

    private static func futureDate(_ today: DateStr, _ month: Int, _ day: Int) -> DateStr? {
        let year = Dates.year(today)
        guard let d = safeDate(year, month, day) else { return nil }
        return d < today ? safeDate(year + 1, month, day) : d
    }

    private static func setTime(_ f: Found, _ hour: Int, _ minute: Int) -> Bool {
        if f.time != nil || !(0...23).contains(hour) || !(0...59).contains(minute) { return false }
        f.time = "\(pad2(hour)):\(pad2(minute))"
        return true
    }

    private static func setDate(_ f: Found, _ date: DateStr?) -> Bool {
        guard f.date == nil, let date else { return false }
        f.date = date
        return true
    }

    private static func hour12(_ hour: Int, _ meridiem: String?) -> Int {
        guard let m = meridiem?.lowercased().replacingOccurrences(of: ".", with: "") else { return hour }
        if m.hasPrefix("p") { return hour == 12 ? 12 : hour + 12 }
        return hour == 12 ? 0 : hour
    }

    // Matchers run in order and each claims its text, so more specific patterns must come first.
    nonisolated(unsafe) private static let matchers: [(Rx, Matcher)] = [
        (Rx("\(b)(?:every|each)\\s+(?:other\\s+)?(?:\\d{1,3}\\s+)?(?:week\\s*days?|week\\s*ends?|days?|weeks?|months?|years?|\(wdList)|\\d{1,2}\(ord))(?:\\s+on\\s+(?:the\\s+)?\\d{1,2}\(ord))?\(e)"), { m, _, f in
            guard let rule = ParseRepeat.ruleOnly(each.replace(m.value, with: "every")), f.rule == nil else { return false }
            f.rule = rule
            return true
        }),
        (Rx("\(b)(daily|weekly|monthly|yearly)\(e)"), { m, _, f in
            guard f.rule == nil, let rule = ParseRepeat.ruleOnly(m[1]) else { return false }
            f.rule = rule
            return true
        }),
        (Rx("\(b)(?:the\\s+)?day\\s+after\\s+(?:tomorrow|tmrw?)\(e)"), { _, t, f in setDate(f, Dates.addDays(t, 2)) }),
        (Rx("\(b)(today|tonight|tomorrow|tmrw|tmr)\(e)"), { m, t, f in
            let word = m[1].lowercased()
            let ok = setDate(f, word == "today" || word == "tonight" ? t : Dates.addDays(t, 1))
            if ok && word == "tonight" { _ = setTime(f, 20, 0) }
            return ok
        }),
        (Rx("\(b)in\\s+(\\d{1,3}|a|an|one|two|three|four|five|six|seven)\\s+(day|week|month)s?\(e)"), { m, t, f in
            let n = Int(m[1]) ?? numbers[m[1].lowercased()]!
            switch m[2].lowercased() {
            case "day": return setDate(f, Dates.addDays(t, n))
            case "week": return setDate(f, Dates.addDays(t, n * 7))
            default: return setDate(f, Dates.addMonths(t, n))
            }
        }),
        (Rx("\(b)(?:on\\s+)?(?:the\\s+)?(\\d{1,2})\(ord)?(?:\\s+of)?\\s+\(month)(?:\\s+(\\d{4}))?\(e)"), { m, t, f in
            let month = months.firstIndex(of: String(m[2].lowercased().prefix(3)))! + 1
            let day = Int(m[1])!
            return setDate(f, Int(m[3]).map { safeDate($0, month, day) } ?? futureDate(t, month, day))
        }),
        (Rx("\(b)(?:on\\s+)?\(month)\\s+(\\d{1,2})\(ord)?(?:,?\\s+(\\d{4}))?\(e)"), { m, t, f in
            let month = months.firstIndex(of: String(m[1].lowercased().prefix(3)))! + 1
            let day = Int(m[2])!
            return setDate(f, Int(m[3]).map { safeDate($0, month, day) } ?? futureDate(t, month, day))
        }),
        (Rx("\(b)(?:on\\s+)?(\\d{1,2})/(\\d{1,2})(?:/(\\d{2,4}))?\(e)"), { m, t, f in
            let day = Int(m[1])!
            let month = Int(m[2])!
            let year = Int(m[3]).map { $0 < 100 ? $0 + 2000 : $0 }
            return setDate(f, year.map { safeDate($0, month, day) } ?? futureDate(t, month, day))
        }),
        (Rx("\(b)on\\s+(?:the\\s+)?(\\d{1,2})\(ord)\(e)"), { m, t, f in
            let day = Int(m[1])!
            var date: DateStr?
            if let thisMonth = safeDate(Dates.year(t), Dates.month(t), day), thisMonth >= t {
                date = thisMonth
            } else {
                let next = Dates.addMonths(Dates.makeDate(Dates.year(t), Dates.month(t), 1), 1)
                date = safeDate(Dates.year(next), Dates.month(next), day)
            }
            return setDate(f, date)
        }),
        (Rx("\(b)(?:(on|this|next|by|coming)\\s+)?\(wd)\(e)"), { m, t, f in
            let prefix = m[1].lowercased()
            let word = m[2].lowercased()
            if prefix.isEmpty && ambiguousShort.contains(word) { return false }
            let day = weekday(word)
            let date = prefix == "next" ? Dates.addDays(Dates.startOfWeek(t, 1), 7 + (day + 6) % 7) : upcoming(t, day, includeToday: true)
            return setDate(f, date)
        }),
        (Rx("\(b)(?:at\\s+|@\\s*|by\\s+)?(\\d{1,2})[:.](\\d{2})\\s*(am|pm|a\\.m\\.|p\\.m\\.)?\(e)"), { m, _, f in
            let raw = String(m.value.drop(while: { $0.isWhitespace }))
            let lower = raw.lowercased()
            let explicit = lower.hasPrefix("at") || raw.hasPrefix("@") || lower.hasPrefix("by") || raw.contains(":") || !m[3].isEmpty
            if !explicit { return false }
            return setTime(f, hour12(Int(m[1])!, m[3].isEmpty ? nil : m[3]), Int(m[2])!)
        }),
        (Rx("\(b)(?:at\\s+|@\\s*|by\\s+)?(\\d{1,2})\\s*(am|pm|a\\.m\\.|p\\.m\\.)"), { m, _, f in
            let hour = Int(m[1])!
            if !(1...12).contains(hour) { return false }
            return setTime(f, hour12(hour, m[2]), 0)
        }),
        (Rx("\(b)at\\s+(\\d{1,2})\(e)"), { m, _, f in
            let hour = Int(m[1])!
            return setTime(f, (1...7).contains(hour) ? hour + 12 : hour, 0)
        }),
        (Rx("\(b)(?:in\\s+the\\s+|this\\s+)?(morning|noon|midday|afternoon|evening|night)\(e)"), { m, _, f in
            switch m[1].lowercased() {
            case "morning": setTime(f, 9, 0)
            case "noon", "midday": setTime(f, 12, 0)
            case "afternoon": setTime(f, 15, 0)
            case "evening": setTime(f, 18, 0)
            default: setTime(f, 21, 0)
            }
        }),
    ]

    private static let dangling = Rx("^(?:on|at|by|for|this|next|and|,|-|–|—)\\s+|\\s+(?:on|at|by|for|this|next|and|,|-|–|—)$")
    private static let spaces = Rx("\\s+")

    private static func isSpace(_ unit: unichar) -> Bool {
        guard let scalar = UnicodeScalar(unit) else { return false }
        return CharacterSet.whitespacesAndNewlines.contains(scalar)
    }

    public static func parse(_ text: String, today: DateStr) -> SmartResult {
        let units = Array(text.utf16)
        var taken = [Bool](repeating: false, count: units.count)
        var spans: [Range<Int>] = []
        let found = Found()
        for (regex, matcher) in matchers {
            for m in regex.all(text) {
                var lo = m.range.location
                let hi = m.range.location + m.range.length
                while lo < hi - 1 && isSpace(units[lo]) { lo += 1 }
                if (lo..<hi).contains(where: { taken[$0] }) { continue }
                if !matcher(m, today, found) { continue }
                for i in lo..<hi { taken[i] = true }
                spans.append(lo..<hi)
            }
        }
        let kept = units.enumerated().map { taken[$0.offset] ? unichar(32) : $0.element }
        var title = spaces.replace(String(utf16CodeUnits: kept, count: kept.count), with: " ").trimmed()
        while true {
            let next = dangling.replace(title).trimmed().trimming(",;:-–—").trimmed()
            if next == title { break }
            title = next
        }
        return SmartResult(title: title, date: found.date, time: found.time, rule: found.rule, spans: spans.sorted { $0.lowerBound < $1.lowerBound })
    }
}
