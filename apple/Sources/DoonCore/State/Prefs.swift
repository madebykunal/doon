import Foundation
import Observation

/// Settings, stored in `settings.json` with the same keys as the Kotlin apps.
@MainActor @Observable
public final class Prefs {
    public static let shared = Prefs()
    @ObservationIgnored private var store: Store?

    public private(set) var themeMode = "system"
    public private(set) var accent = "lagoon"
    public private(set) var customColor = "#3B5BDB"
    public private(set) var hideCompleted = false
    public private(set) var sinkCompleted = false
    public private(set) var rollover = true
    public private(set) var weekStartsOn: Int?
    public private(set) var celebration = true
    public private(set) var listFolderCounts = true
    public private(set) var listCounts = true
    public private(set) var soonShowPast = true
    public private(set) var habitWeekDots = true
    public private(set) var weekStripTop = false
    public let defaultCountdownAlerts = [0]
    public private(set) var font = "condensed"
    public private(set) var listBigCounts = true
    public private(set) var stripShape = "circle"
    public private(set) var weekStripHidden = false
    public private(set) var dayLine = 0
    public private(set) var todoNote = "text"
    public private(set) var onboarded = false
    public private(set) var plusShape = "circle"

    public var weekStart: Int { weekStartsOn ?? Dates.localeWeekStart() }

    public func load() {
        let s = Store("settings")
        store = s
        themeMode = s.string("themeMode") ?? themeMode
        accent = s.string("accent") ?? accent
        customColor = s.string("customColor") ?? customColor
        hideCompleted = s.bool("hideCompleted") ?? hideCompleted
        sinkCompleted = s.bool("sinkCompleted") ?? sinkCompleted
        rollover = s.bool("rollover") ?? rollover
        weekStartsOn = s.int("weekStartsOn").flatMap { $0 >= 0 ? $0 : nil }
        celebration = s.bool("celebration") ?? celebration
        weekStripTop = s.bool("weekStripTop") ?? weekStripTop
        listFolderCounts = s.bool("listFolderCounts") ?? listFolderCounts
        listCounts = s.bool("listCounts") ?? listCounts
        soonShowPast = s.bool("soonShowPast") ?? soonShowPast
        habitWeekDots = s.bool("habitWeekDots") ?? habitWeekDots
        font = s.string("font") ?? font
        listBigCounts = s.bool("listBigCounts") ?? listBigCounts
        onboarded = s.bool("onboarded") ?? onboarded
        dayLine = s.int("dayLine") ?? dayLine
        todoNote = s.string("todoNote") ?? todoNote
        stripShape = s.string("stripShape") ?? stripShape
        weekStripHidden = s.bool("weekStripHidden") ?? weekStripHidden
        plusShape = s.string("plusShape") ?? plusShape
    }

    private func save(_ key: String, _ value: Any) { store?.set(key, value) }

    public func setThemeMode(_ v: String) { themeMode = v; save("themeMode", v) }
    public func setAccent(_ v: String) { accent = v; save("accent", v) }
    public func setCustomColor(_ v: String) { customColor = v; save("customColor", v) }
    public func setHideCompleted(_ v: Bool) { hideCompleted = v; save("hideCompleted", v) }
    public func setSinkCompleted(_ v: Bool) { sinkCompleted = v; save("sinkCompleted", v) }
    public func setRollover(_ v: Bool) { rollover = v; save("rollover", v) }
    public func setWeekStartsOn(_ v: Int) { weekStartsOn = v; save("weekStartsOn", v) }
    public func setCelebration(_ v: Bool) { celebration = v; save("celebration", v) }
    public func setListFolderCounts(_ v: Bool) { listFolderCounts = v; save("listFolderCounts", v) }
    public func setListCounts(_ v: Bool) { listCounts = v; save("listCounts", v) }
    public func setSoonShowPast(_ v: Bool) { soonShowPast = v; save("soonShowPast", v) }
    public func setHabitWeekDots(_ v: Bool) { habitWeekDots = v; save("habitWeekDots", v) }
    public func setWeekStripTop(_ v: Bool) { weekStripTop = v; save("weekStripTop", v) }
    public func setFont(_ v: String) { font = v; save("font", v) }
    public func setListBigCounts(_ v: Bool) { listBigCounts = v; save("listBigCounts", v) }
    public func setStripShape(_ v: String) { stripShape = v; save("stripShape", v) }
    public func setWeekStripHidden(_ v: Bool) { weekStripHidden = v; save("weekStripHidden", v) }
    public func setDayLine(_ v: Int) { dayLine = v; save("dayLine", v) }
    public func setTodoNote(_ v: String) { todoNote = v; save("todoNote", v) }
    public func setPlusShape(_ v: String) { plusShape = v; save("plusShape", v) }
    public func setOnboarded(_ v: Bool) { onboarded = v; save("onboarded", v) }
}
