package com.madebykunal.doon

import com.madebykunal.doon.lib.ColorMath
import com.madebykunal.doon.lib.CountdownDates
import com.madebykunal.doon.lib.CountdownMath
import com.madebykunal.doon.lib.DayLog
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.lib.FractionalIndex
import com.madebykunal.doon.lib.HabitMath
import com.madebykunal.doon.lib.InlineNode
import com.madebykunal.doon.lib.Markdown
import com.madebykunal.doon.lib.ParseRepeat
import com.madebykunal.doon.lib.Recurrence
import com.madebykunal.doon.lib.RepeatRule
import com.madebykunal.doon.lib.Schedule
import com.madebykunal.doon.lib.SmartInput
import com.madebykunal.doon.lib.Vault
import com.madebykunal.doon.lib.VaultKeys
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/**
 * Writes the outputs of the shared logic to `contract/compat.tsv`, which the Swift apps must reproduce line for line.
 * Run with `DOON_WRITE_CONTRACT=1` to regenerate it after an intended change.
 */
class ContractTest {
    @Test
    fun matchesContract() {
        val file = File("../../contract/compat.tsv")
        val lines = contractLines()
        val text = lines.joinToString("\n") + "\n"
        if (System.getenv("DOON_WRITE_CONTRACT") != null || !file.exists()) {
            file.parentFile.mkdirs()
            file.writeText(text)
            return
        }
        val expected = file.readLines()
        lines.dropLast(1).forEachIndexed { i, line -> assertEquals("contract line ${i + 1}", expected.getOrNull(i), line) }
        assertEquals(expected.size, lines.size)
        val vault = expected.last().split("\t")
        assertEquals(vault.dropLast(1), lines.last().split("\t").dropLast(1))
        assertEquals("Buy milk 🥛", Vault.open(VaultKeys(Vault.derive("pässword ✓", vault[1], 1000)).seal, vault.last()))
    }

    private fun rule(r: RepeatRule?) = if (r == null) "-" else "${r.freq},${r.interval},${r.byWeekday?.joinToString(":") ?: "-"},${r.byMonthDay ?: "-"}"

    private fun node(n: InlineNode): String = when (n) {
        is InlineNode.Text -> "T(${n.text})"
        is InlineNode.Code -> "C(${n.text})"
        is InlineNode.Link -> "L(${n.label},${n.url})"
        is InlineNode.Styled -> "S(${n.style.name.lowercase()},[${n.children.joinToString("") { node(it) }}])"
    }

    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it) }

    private fun contractLines(): List<String> {
        val out = mutableListOf<String>()
        fun add(vararg parts: Any?) = out.add(parts.joinToString("\t") { it?.toString() ?: "-" })

        var seed = 12345L
        fun next(n: Int): Int {
            seed = (seed * 1103515245 + 12345) and 0x7fffffff
            return (seed % n).toInt()
        }
        val keys = mutableListOf<String>()
        repeat(400) {
            val at = next(keys.size + 1)
            val a = keys.getOrNull(at - 1)
            val b = keys.getOrNull(at)
            val k = FractionalIndex.between(a, b)
            keys.add(at, k)
            add("fi", a, b, k)
        }
        add("fin", "-", "-", FractionalIndex.nBetween(null, null, 5).joinToString(","))
        add("fin", "a0", "a1", FractionalIndex.nBetween("a0", "a1", 7).joinToString(","))
        add("fin", "-", "a0", FractionalIndex.nBetween(null, "a0", 4).joinToString(","))

        val days = listOf("2024-02-28", "2024-02-29", "2023-12-31", "2026-01-31", "2026-11-21", "2027-03-01", "2000-02-29", "1999-12-31")
        for (d in days) {
            add(
                "date", d, Dates.addDays(d, 1), Dates.addDays(d, -400), Dates.addMonths(d, 1), Dates.addMonths(d, -13),
                Dates.weekdayOf(d), Dates.startOfWeek(d, 1), Dates.startOfWeek(d, 0), Dates.dayNumber(d), Dates.diffDays("2020-01-01", d),
            )
            for (p in listOf("EEE d MMM", "EEE", "EEE, d MMM", "EEEE d MMMM", "EEEE, d MMMM", "EEEEE", "MMMM yyyy", "dd/MM", "d MMM yyyy")) {
                add("fmt", d, p, Dates.format(d, p))
            }
        }

        val phrases = listOf(
            "every friday meet with Aryan", "on fri call mum", "next monday dentist", "Call Aryan at 5pm tomorrow",
            "tomorrow 9:30 standup", "Gifts on 25 dec", "Pay rent jan 3", "Book 5/12", "Taxes in 11 days", "Read tonight",
            "I sat on the sun deck", "Buy milk", "Gym every mon and thu at 7am", "Bins every 2 weeks", "Rent every 15th",
            "Water plants every other day", "Standup every weekday 9:15", "Call mum on sunday evening", "Report by fri 5pm",
            "Lunch at 1", "Flight on the 3rd at 6:45 am", "Meet in a week", "Plan party in two months", "Dentist 12/1/2027",
            "Yoga daily in the morning", "Review weekly", "Pay bills monthly", "Birthday card on 29 feb", "Ship it the day after tomorrow",
            "Café ☕ tmrw at noon", "Each monday water", "Coffee @ 8.30am", "Run 6.5 km", "Movie this saturday night",
            "Call - tomorrow", "Email Bob, every tuesday and thursday, at 10:00",
        )
        for (today in listOf("2026-11-21", "2026-12-31", "2027-02-27")) {
            for (p in phrases) {
                val r = SmartInput.parse(p, today)
                add("smart", today, p, r.title, r.date, r.time, rule(r.rule), r.spans.joinToString(",") { "${it.first}-${it.last + 1}" }, r.summary(today))
            }
        }

        val repeats = listOf(
            "Gym every mon and thu", "Rent every 15th", "Bins, every 2 weeks", "every day", "Buy milk", "Walk every other week",
            "Pay every month on the 1st", "Clean weekly", "Taxes yearly", "Read every weekend", "Swim every tues, thurs and sat",
            "Call every 3 days", "Plan every year", "Odd every 0 days", "Meet every 32nd",
        )
        for (p in repeats) {
            val r = ParseRepeat.parse(p)
            add("repeat", p, r?.text, rule(r?.rule), r?.label)
        }

        val rules = listOf(
            RepeatRule("daily", 1), RepeatRule("daily", 3), RepeatRule("weekly", 1), RepeatRule("weekly", 2, listOf(1, 4)),
            RepeatRule("weekly", 1, listOf(1, 2, 3, 4, 5)), RepeatRule("weekly", 1, listOf(0, 6)), RepeatRule("monthly", 1),
            RepeatRule("monthly", 2, byMonthDay = 31), RepeatRule("monthly", 1, byMonthDay = 22), RepeatRule("yearly", 1), RepeatRule("yearly", 2),
        )
        for (r in rules) {
            for (start in listOf("2026-01-31", "2024-02-29", "2026-11-02")) {
                add("recur", rule(r), start, Recurrence.describe(r), Recurrence.expand(r, start, "2027-06-30", "2026-11-01", "2027-03-31").joinToString(","))
            }
        }

        val countdowns = listOf(
            CountdownDates("yearly", "1990-02-29"), CountdownDates("yearly", "2026-11-21", 1985), CountdownDates("monthly", "2026-01-31"),
            CountdownDates("until", "2026-11-22"), CountdownDates("until", "2026-12-25"), CountdownDates("until", "2025-06-01"),
            CountdownDates("since", "2026-11-21"), CountdownDates("since", "2019-03-10"), CountdownDates("since", "2027-01-01"),
            CountdownDates("until", "2031-01-01"), CountdownDates("since", "2001-01-01"),
        )
        for (c in countdowns) {
            for (today in listOf("2026-11-21", "2027-02-28", "2028-02-29")) {
                val d = CountdownMath.display(c, today)
                val g = CountdownMath.dotGrid(c, "2026-06-01", today)
                add(
                    "countdown", c.kind, c.targetDate, c.birthYear, today, CountdownMath.nextOccurrence(c, today), CountdownMath.previousOccurrence(c, today),
                    CountdownMath.turningAge(c, today), CountdownMath.isPast(c, today), "${d.value}|${d.unit}|${d.numeric}", CountdownMath.dateLine(c, today),
                    "${g.total}|${g.filled}|${g.unit}|${g.elapsedDays}|${g.remainingDays}", CountdownMath.titleWithAge(c, "T", today),
                )
            }
        }

        val habits = listOf(
            Schedule("build", 1, HabitMath.EVERY_DAY, "2026-11-01"), Schedule("build", 2, HabitMath.WEEKDAYS, "2026-10-15"),
            Schedule("build", 1, 0b0101010, "2026-11-01"), Schedule("quit", 1, HabitMath.EVERY_DAY, "2026-10-01"),
        )
        val logs = listOf(
            DayLog("2026-11-21", 1), DayLog("2026-11-20", 2), DayLog("2026-11-19", 2), DayLog("2026-11-18", 1),
            DayLog("2026-11-16", 3), DayLog("2026-11-13", 2), DayLog("2026-11-12", 2), DayLog("2026-11-02", 1),
        )
        for (h in habits) {
            for (today in listOf("2026-11-21", "2026-11-22", "2026-11-30")) {
                val states = (0 until 14).joinToString("") { HabitMath.dayState(h, logs, Dates.addDays(today, -it), today).name.take(2) }
                add(
                    "habit", h.kind, h.target, h.days, h.startDate, today, HabitMath.currentStreak(h, logs, today), HabitMath.bestStreak(h, logs, today),
                    HabitMath.recentRate(h, logs, today), HabitMath.missedLastTime(h, logs, today), HabitMath.scheduleLine(h, 1), HabitMath.scheduleLine(h, 0),
                    states, HabitMath.nextCount(h, 1), HabitMath.streakUnit(h, 1),
                )
            }
        }

        val markdown = listOf(
            "**Call** [doc](javascript:alert(1)) https://example.com/x.", "*Call* `mum`", "~~old~~ new", "see https://a.b/c?d=1, then",
            "[site](https://doon.app) and **bold *nested***", "plain text", "a*b", "``", "http://x.y/(z)", "**unclosed", "café **é** ✓",
        )
        for (m in markdown) add("md", m, Markdown.parseInline(m).joinToString("") { node(it) }, Markdown.plainText(m))

        for (c in listOf("#1E9E9A", "#3B5BDB", "#E5484D", "#F2765A", "#C62F35", "#E9A23B", "#8FD98A", "#FFFFFF", "#000000", "#777777")) {
            val hsv = ColorMath.hexToHsv(c)
            add(
                "color", c, ColorMath.readableOn(c), ColorMath.ensureContrast(c, "#FAF8F5", 3.0), ColorMath.ensureContrast(c, "#16181D", 4.5),
                ColorMath.mix(c, "#FFFFFF", 0.3), ColorMath.hsvToHex(hsv[0], hsv[1], hsv[2]), "%.4f".format(ColorMath.contrast(c, "#FFFFFF")),
            )
        }

        for (name in listOf("3f2a9c1e-1111-4a2b-9c3d-000000000001|2026-11-21", "series|2027-01-01", "é|✓")) {
            add("uuid", name, java.util.UUID.nameUUIDFromBytes(name.toByteArray()).toString())
        }

        val salt = Vault.encode(ByteArray(16) { it.toByte() })
        val master = Vault.derive("pässword ✓", salt, 1000)
        val vk = VaultKeys(master)
        add("vault", salt, hex(master), hex(vk.seal), hex(vk.name), Vault.name(vk.name, "todos|x"), Vault.seal(vk.seal, "Buy milk 🥛"))
        return out
    }
}
