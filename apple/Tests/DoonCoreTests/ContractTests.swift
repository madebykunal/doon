import Foundation
import Testing
@testable import DoonCore

/// Reproduces `contract/compat.tsv`, written by the Kotlin `ContractTest`, line for line.
struct ContractTests {
    static let file = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("contract/compat.tsv")

    @Test func matchesKotlin() throws {
        let expected = try String(contentsOf: Self.file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).map(String.init).filter { !$0.isEmpty }
        let lines = try contractLines(vaultLine: expected.last!)
        for (i, line) in lines.enumerated() {
            #expect(line == (i < expected.count ? expected[i] : "<missing>"), "contract line \(i + 1)")
        }
        #expect(lines.count == expected.count)
    }

    @Test func vaultOpensKotlinCiphertext() throws {
        let expected = try String(contentsOf: Self.file, encoding: .utf8).split(separator: "\n").last!.split(separator: "\t").map(String.init)
        let keys = VaultKeys(master: Vault.derive(password: "pässword ✓", salt: expected[1], iterations: 1000))
        #expect(Vault.open(keys.seal, expected[6]) == "Buy milk 🥛")
    }

    private func rule(_ r: RepeatRule?) -> String {
        guard let r else { return "-" }
        return "\(r.freq),\(r.interval),\(r.byWeekday.map { $0.map(String.init).joined(separator: ":") } ?? "-"),\(r.byMonthDay.map(String.init) ?? "-")"
    }

    private func node(_ n: InlineNode) -> String {
        switch n {
        case .text(let t): "T(\(t))"
        case .code(let t): "C(\(t))"
        case .link(let label, let url): "L(\(label),\(url))"
        case .styled(let style, let children):
            "S(\(style == .bold ? "bold" : style == .italic ? "italic" : "strike"),[\(children.map(node).joined())])"
        }
    }

    private func state(_ d: DayState) -> String {
        switch d {
        case .done: "Do"
        case .partial: "Pa"
        case .missed: "Mi"
        case .off: "Of"
        case .open: "Op"
        case .clean: "Cl"
        case .slip: "Sl"
        case .none: "No"
        }
    }

    private func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

    private func opt(_ v: String?) -> String { v ?? "-" }
    private func opt(_ v: Int?) -> String { v.map(String.init) ?? "-" }

    private func contractLines(vaultLine: String) throws -> [String] {
        var out: [String] = []
        func add(_ parts: String...) { out.append(parts.joined(separator: "\t")) }

        var seed: Int64 = 12345
        func next(_ n: Int) -> Int {
            seed = (seed &* 1_103_515_245 &+ 12345) & 0x7fff_ffff
            return Int(seed % Int64(n))
        }
        var keys: [String] = []
        for _ in 0..<400 {
            let at = next(keys.count + 1)
            let a = at - 1 >= 0 && at - 1 < keys.count ? keys[at - 1] : nil
            let b = at < keys.count ? keys[at] : nil
            let k = try FractionalIndex.between(a, b)
            keys.insert(k, at: at)
            add("fi", opt(a), opt(b), k)
        }
        add("fin", "-", "-", try FractionalIndex.nBetween(nil, nil, 5).joined(separator: ","))
        add("fin", "a0", "a1", try FractionalIndex.nBetween("a0", "a1", 7).joined(separator: ","))
        add("fin", "-", "a0", try FractionalIndex.nBetween(nil, "a0", 4).joined(separator: ","))

        let days = ["2024-02-28", "2024-02-29", "2023-12-31", "2026-01-31", "2026-11-21", "2027-03-01", "2000-02-29", "1999-12-31"]
        for d in days {
            add(
                "date", d, Dates.addDays(d, 1), Dates.addDays(d, -400), Dates.addMonths(d, 1), Dates.addMonths(d, -13),
                "\(Dates.weekdayOf(d))", Dates.startOfWeek(d, 1), Dates.startOfWeek(d, 0), "\(Dates.dayNumber(d))", "\(Dates.diffDays("2020-01-01", d))"
            )
            for p in ["EEE d MMM", "EEE", "EEE, d MMM", "EEEE d MMMM", "EEEE, d MMMM", "EEEEE", "MMMM yyyy", "dd/MM", "d MMM yyyy"] {
                add("fmt", d, p, Dates.format(d, p))
            }
        }

        let phrases = [
            "every friday meet with Aryan", "on fri call mum", "next monday dentist", "Call Aryan at 5pm tomorrow",
            "tomorrow 9:30 standup", "Gifts on 25 dec", "Pay rent jan 3", "Book 5/12", "Taxes in 11 days", "Read tonight",
            "I sat on the sun deck", "Buy milk", "Gym every mon and thu at 7am", "Bins every 2 weeks", "Rent every 15th",
            "Water plants every other day", "Standup every weekday 9:15", "Call mum on sunday evening", "Report by fri 5pm",
            "Lunch at 1", "Flight on the 3rd at 6:45 am", "Meet in a week", "Plan party in two months", "Dentist 12/1/2027",
            "Yoga daily in the morning", "Review weekly", "Pay bills monthly", "Birthday card on 29 feb", "Ship it the day after tomorrow",
            "Café ☕ tmrw at noon", "Each monday water", "Coffee @ 8.30am", "Run 6.5 km", "Movie this saturday night",
            "Call - tomorrow", "Email Bob, every tuesday and thursday, at 10:00",
        ]
        for today in ["2026-11-21", "2026-12-31", "2027-02-27"] {
            for p in phrases {
                let r = SmartInput.parse(p, today: today)
                add("smart", today, p, r.title, opt(r.date), opt(r.time), rule(r.rule), r.spans.map { "\($0.lowerBound)-\($0.upperBound)" }.joined(separator: ","), r.summary(today: today))
            }
        }

        let repeats = [
            "Gym every mon and thu", "Rent every 15th", "Bins, every 2 weeks", "every day", "Buy milk", "Walk every other week",
            "Pay every month on the 1st", "Clean weekly", "Taxes yearly", "Read every weekend", "Swim every tues, thurs and sat",
            "Call every 3 days", "Plan every year", "Odd every 0 days", "Meet every 32nd",
        ]
        for p in repeats {
            let r = ParseRepeat.parse(p)
            add("repeat", p, opt(r?.text), rule(r?.rule), opt(r?.label))
        }

        let rules = [
            RepeatRule("daily", 1), RepeatRule("daily", 3), RepeatRule("weekly", 1), RepeatRule("weekly", 2, [1, 4]),
            RepeatRule("weekly", 1, [1, 2, 3, 4, 5]), RepeatRule("weekly", 1, [0, 6]), RepeatRule("monthly", 1),
            RepeatRule("monthly", 2, byMonthDay: 31), RepeatRule("monthly", 1, byMonthDay: 22), RepeatRule("yearly", 1), RepeatRule("yearly", 2),
        ]
        for r in rules {
            for start in ["2026-01-31", "2024-02-29", "2026-11-02"] {
                add("recur", rule(r), start, Recurrence.describe(r), Recurrence.expand(r, start: start, end: "2027-06-30", from: "2026-11-01", to: "2027-03-31").joined(separator: ","))
            }
        }

        let countdowns = [
            CountdownDates("yearly", "1990-02-29"), CountdownDates("yearly", "2026-11-21", birthYear: 1985), CountdownDates("monthly", "2026-01-31"),
            CountdownDates("until", "2026-11-22"), CountdownDates("until", "2026-12-25"), CountdownDates("until", "2025-06-01"),
            CountdownDates("since", "2026-11-21"), CountdownDates("since", "2019-03-10"), CountdownDates("since", "2027-01-01"),
            CountdownDates("until", "2031-01-01"), CountdownDates("since", "2001-01-01"),
        ]
        for c in countdowns {
            for today in ["2026-11-21", "2027-02-28", "2028-02-29"] {
                let d = CountdownMath.display(c, today)
                let g = CountdownMath.dotGrid(c, createdOn: "2026-06-01", today: today)
                add(
                    "countdown", c.kind, c.targetDate, opt(c.birthYear), today, CountdownMath.nextOccurrence(c, today), opt(CountdownMath.previousOccurrence(c, today)),
                    opt(CountdownMath.turningAge(c, today)), "\(CountdownMath.isPast(c, today))", "\(d.value)|\(d.unit)|\(d.numeric)", CountdownMath.dateLine(c, today),
                    "\(g.total)|\(g.filled)|\(g.unit)|\(g.elapsedDays)|\(g.remainingDays)", CountdownMath.titleWithAge(c, "T", today)
                )
            }
        }

        let habits = [
            Schedule("build", 1, HabitMath.everyDay, "2026-11-01"), Schedule("build", 2, HabitMath.weekdays, "2026-10-15"),
            Schedule("build", 1, 0b0101010, "2026-11-01"), Schedule("quit", 1, HabitMath.everyDay, "2026-10-01"),
        ]
        let logs = [
            DayLog("2026-11-21", 1), DayLog("2026-11-20", 2), DayLog("2026-11-19", 2), DayLog("2026-11-18", 1),
            DayLog("2026-11-16", 3), DayLog("2026-11-13", 2), DayLog("2026-11-12", 2), DayLog("2026-11-02", 1),
        ]
        for h in habits {
            for today in ["2026-11-21", "2026-11-22", "2026-11-30"] {
                let states = (0..<14).map { state(HabitMath.dayState(h, logs, Dates.addDays(today, -$0), today)) }.joined()
                add(
                    "habit", h.kind, "\(h.target)", "\(h.days)", h.startDate, today, "\(HabitMath.currentStreak(h, logs, today))", "\(HabitMath.bestStreak(h, logs, today))",
                    opt(HabitMath.recentRate(h, logs, today)), "\(HabitMath.missedLastTime(h, logs, today))", HabitMath.scheduleLine(h, 1), HabitMath.scheduleLine(h, 0),
                    states, "\(HabitMath.nextCount(h, 1))", HabitMath.streakUnit(h, 1)
                )
            }
        }

        let markdown = [
            "**Call** [doc](javascript:alert(1)) https://example.com/x.", "*Call* `mum`", "~~old~~ new", "see https://a.b/c?d=1, then",
            "[site](https://doon.app) and **bold *nested***", "plain text", "a*b", "``", "http://x.y/(z)", "**unclosed", "café **é** ✓",
        ]
        for m in markdown { add("md", m, Markdown.parseInline(m).map(node).joined(), Markdown.plainText(m)) }

        for c in ["#1E9E9A", "#3B5BDB", "#E5484D", "#F2765A", "#C62F35", "#E9A23B", "#8FD98A", "#FFFFFF", "#000000", "#777777"] {
            let hsv = ColorMath.hexToHsv(c)
            add(
                "color", c, ColorMath.readableOn(c), ColorMath.ensureContrast(c, "#FAF8F5", 3.0), ColorMath.ensureContrast(c, "#16181D", 4.5),
                ColorMath.mix(c, "#FFFFFF", 0.3), ColorMath.hsvToHex(hsv[0], hsv[1], hsv[2]), String(format: "%.4f", ColorMath.contrast(c, "#FFFFFF"))
            )
        }

        for name in ["3f2a9c1e-1111-4a2b-9c3d-000000000001|2026-11-21", "series|2027-01-01", "é|✓"] {
            add("uuid", name, nameUUID(name))
        }

        let salt = Vault.encode(Data((0..<16).map { UInt8($0) }))
        let master = Vault.derive(password: "pässword ✓", salt: salt, iterations: 1000)
        let vk = VaultKeys(master: master)
        let kotlinSealed = vaultLine.split(separator: "\t").last.map(String.init) ?? ""
        add("vault", salt, hex(master), hex(vk.seal), hex(vk.name), Vault.name(vk.name, "todos|x"), kotlinSealed)
        return out
    }
}
