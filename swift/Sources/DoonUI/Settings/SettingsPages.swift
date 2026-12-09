import DoonCore
import SwiftUI
#if os(iOS)
import UIKit
private let NOTIFICATION_SETTINGS_URL = UIApplication.openNotificationSettingsURLString
#else
private let NOTIFICATION_SETTINGS_URL = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
#endif

let SETTINGS_PAGES = [
    ("account", "Account"), ("general", "General"), ("appearance", "Appearance"), ("todos", "To-dos"),
    ("lists", "Lists"), ("soon", "Soon"), ("habits", "Habits"), ("about", "About"),
]

private let THEMES = [("system", "System"), ("light", "Light"), ("dark", "Dark"), ("black", "Pure black")]

struct SettingsPage: View {
    let id: String

    var body: some View {
        let p = Prefs.shared
        switch id {
        case "account": AccountRows()
        case "general": General()
        case "appearance": AppearancePage()
        case "todos": TodosPage()
        case "lists":
            SettingsLabel(text: "Counts")
            SwitchOptionRow(label: "Count on lists", value: p.listCounts) { p.setListCounts($0) }
            SwitchOptionRow(label: "Count on closed folders", value: p.listFolderCounts) { p.setListFolderCounts($0) }
            SwitchOptionRow(label: "Big counts", value: p.listBigCounts) { p.setListBigCounts($0) }
        case "soon": SwitchOptionRow(label: "Show past countdowns", value: p.soonShowPast) { p.setSoonShowPast($0) }
        case "habits": SwitchOptionRow(label: "Show the last 7 days", value: p.habitWeekDots) { p.setHabitWeekDots($0) }
        default: About()
        }
    }
}

struct SettingsLabel: View {
    let text: String

    var body: some View {
        Txt(text.uppercased(), Ty.label, c.inkMuted).padding(.horizontal, GUTTER).padding(.top, Space.xl).padding(.bottom, Space.xs)
    }
}

struct ChoiceRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 6) { content() }.padding(.horizontal, GUTTER).padding(.vertical, Space.s)
    }
}

private struct General: View {
    var body: some View {
        let p = Prefs.shared
        SettingsLabel(text: "Calendar")
        OptionRow("Week starts on", onClick: { p.setWeekStartsOn((p.weekStart + 1) % 7) }) {
            Txt(Dates.format(Dates.addDays("2026-11-01", p.weekStart), "EEEE"), Ty.secondary, c.accentText)
        }
        SettingsLabel(text: "Reminders")
        Txt(LocalAlerts.shared.denied
            ? "Notifications are off for Doon. Turn them on in Settings › Notifications to get reminders and countdown alerts."
            : "Reminders and countdown alerts show as notifications.", Ty.secondary, c.inkMuted)
            .padding(.horizontal, GUTTER)
            .padding(.vertical, Space.s)
        if LocalAlerts.shared.denied {
            OptionRow("Open notification settings", onClick: {
                if let url = URL(string: NOTIFICATION_SETTINGS_URL) { Platform.open(url) }
            }) { Icon(.chevronRight, c.inkMuted, 20) }
        }
    }
}

private struct AppearancePage: View {
    var body: some View {
        let p = Prefs.shared
        SettingsLabel(text: "Colour")
        HStack(spacing: Space.m) {
            ForEach(Accents.presets, id: \.0) { id, name, value in
                let selected = (Accents.renamed[p.accent] ?? p.accent) == id
                let (fill, on) = c.accentFor(value)
                ZStack {
                    Circle().fill(fill)
                    if selected { Icon(.check, on, 16, stroke: 3) }
                }
                .padding(selected ? 4 : 0)
                .overlay { if selected { Circle().strokeBorder(c.ink, lineWidth: 2) } }
                .frame(width: 40, height: 40)
                .tap(pressedScale: 0.9, label: name) { p.setAccent(id) }
            }
        }
        .padding(.horizontal, GUTTER)
        .padding(.vertical, Space.s)
        SettingsLabel(text: "Theme")
        ChoiceRow {
            ForEach(THEMES, id: \.0) { mode, label in Choice(label: label, selected: p.themeMode == mode) { p.setThemeMode(mode) } }
        }
        SettingsLabel(text: "Font")
        ChoiceRow {
            ForEach(FONTS, id: \.0) { id, label in
                Choice(label: label, selected: (FONTS.first { $0.0 == p.font }?.0 ?? "condensed") == id, style: TypeScale.sample(id).size(18, 22)) { p.setFont(id) }
            }
        }
        SettingsLabel(text: "Add button")
        ChoiceRow {
            ForEach([("circle", "Circle"), ("square", "Square"), ("block", "Block")], id: \.0) { id, label in
                Choice(label: label, selected: p.plusShape == id) { p.setPlusShape(id) }
            }
        }
        SettingsLabel(text: "Week strip")
        let place = p.weekStripHidden ? "hidden" : p.weekStripTop ? "top" : "bottom"
        ChoiceRow {
            ForEach([("bottom", "Bottom"), ("top", "Top"), ("hidden", "Hidden")], id: \.0) { id, label in
                Choice(label: label, selected: place == id) {
                    p.setWeekStripHidden(id == "hidden")
                    if id != "hidden" { p.setWeekStripTop(id == "top") }
                }
            }
        }
        ChoiceRow {
            ForEach([("circle", "Round days"), ("square", "Square days")], id: \.0) { id, label in
                Choice(label: label, selected: p.stripShape == id) { p.setStripShape(id) }
            }
        }
    }
}

private struct TodosPage: View {
    var body: some View {
        let p = Prefs.shared
        SettingsLabel(text: "Finished to-dos")
        SwitchOptionRow(label: "Hide finished to-dos", value: p.hideCompleted) { p.setHideCompleted($0) }
        if !p.hideCompleted { SwitchOptionRow(label: "Move finished to the bottom", value: p.sinkCompleted) { p.setSinkCompleted($0) } }
        SwitchOptionRow(label: "Celebrate a cleared day", value: p.celebration) { p.setCelebration($0) }
        SettingsLabel(text: "Notes on to-dos")
        ChoiceRow {
            Choice(label: "Show the note", selected: p.todoNote == "text") { p.setTodoNote("text") }
            Choice(label: "Show a mark", selected: p.todoNote == "icon") { p.setTodoNote("icon") }
        }
        SettingsLabel(text: "New day")
        SwitchOptionRow(label: "Roll over unfinished to-dos", value: p.rollover) { p.setRollover($0) }
    }
}

private struct About: View {
    var body: some View {
        SettingsLabel(text: "Doon")
        OptionRow("Version") { Txt(DOON_VERSION, Ty.secondary, c.inkMuted) }
        OptionRow("Your data", detail: "Everything stays on this \(Platform.isPhone ? "iPhone" : "Mac") unless you log in. Synced data is encrypted with your password first, so only your devices can read it. No tracking, no ads.")
        #if os(macOS)
        OptionRow("Show data folder", onClick: { Platform.open(Db.dataDir()) }) { Icon(.chevronRight, c.inkMuted, 20) }
        Spacer().frame(height: Space.l)
        SettingsLabel(text: "Shortcuts")
        ForEach([("⌘N", "Add"), ("⌘T", "Go to today"), ("⌘[  ⌘]", "Previous or next day"), ("⌘1 – ⌘4", "Today, Lists, Soon, Habits"), ("⌘,", "Settings"), ("Esc", "Close or go back")], id: \.1) { keys, what in
            OptionRow(what) { Txt(keys, Ty.secondaryStrong, c.inkMuted) }
        }
        #endif
    }
}
