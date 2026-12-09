import AppKit
import DoonCore
import SwiftUI

private let PAGES = [
    ("account", "Account"), ("general", "General"), ("appearance", "Appearance"), ("todos", "To-dos"),
    ("lists", "Lists"), ("soon", "Soon"), ("habits", "Habits"), ("about", "About"),
]

private let THEMES = [("system", "System"), ("light", "Light"), ("dark", "Dark"), ("black", "Pure black")]

struct DesktopSettings: View {
    @St private var page = "general"

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Txt("SETTINGS", Ty.display.size(34, 38)).padding(.horizontal, GUTTER).padding(.bottom, Space.xl)
                ForEach(PAGES, id: \.0) { id, label in
                    let on = page == id
                    HStack {
                        Txt(label.uppercased(), Ty.listName.size(24, 28), on ? c.ink : c.inkMuted, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                        if on { Icon(.chevronRight, c.accentText, 18) }
                    }
                    .padding(.horizontal, GUTTER)
                    .frame(minHeight: 52)
                    .tap(pressedColor: c.hairline, label: label) { page = id }
                }
                Spacer()
            }
            .padding(.top, 44)
            .frame(width: 300)
            .frame(maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .trailing) { Rectangle().fill(c.hairline).frame(width: 1) }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Txt((PAGES.first { $0.0 == page }?.1 ?? "").uppercased(), Ty.display).padding(.horizontal, GUTTER).padding(.bottom, Space.s)
                    switch page {
                    case "account": AccountRows()
                    case "general": General()
                    case "appearance": AppearancePage()
                    case "todos": TodosPage()
                    case "lists":
                        Label(text: "Counts")
                        SwitchOptionRow(label: "Count on lists", value: Prefs.shared.listCounts) { Prefs.shared.setListCounts($0) }
                        SwitchOptionRow(label: "Count on closed folders", value: Prefs.shared.listFolderCounts) { Prefs.shared.setListFolderCounts($0) }
                        SwitchOptionRow(label: "Big counts", value: Prefs.shared.listBigCounts) { Prefs.shared.setListBigCounts($0) }
                    case "soon": SwitchOptionRow(label: "Show past countdowns", value: Prefs.shared.soonShowPast) { Prefs.shared.setSoonShowPast($0) }
                    case "habits": SwitchOptionRow(label: "Show the last 7 days", value: Prefs.shared.habitWeekDots) { Prefs.shared.setHabitWeekDots($0) }
                    default: About()
                    }
                }
                .padding(.top, 44)
                .padding(.bottom, 120)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
                .id(page)
                .transition(.opacity)
            }
            .scrollIndicators(.never)
            .animation(.easeOut(duration: 0.16), value: page)
        }
    }
}

private struct Label: View {
    let text: String

    var body: some View {
        Txt(text.uppercased(), Ty.label, c.inkMuted).padding(.horizontal, GUTTER).padding(.top, Space.xl).padding(.bottom, Space.xs)
    }
}

private struct ChoiceRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 6) { content() }.padding(.horizontal, GUTTER).padding(.vertical, Space.s)
    }
}

private struct General: View {
    var body: some View {
        let p = Prefs.shared
        Label(text: "Calendar")
        OptionRow("Week starts on", onClick: { p.setWeekStartsOn((p.weekStart + 1) % 7) }) {
            Txt(Dates.format(Dates.addDays("2026-11-01", p.weekStart), "EEEE"), Ty.secondary, c.accentText)
        }
        Label(text: "Reminders")
        Txt(MacReminders.shared.denied
            ? "Notifications are off for Doon. Turn them on in System Settings › Notifications to get reminders and countdown alerts."
            : "Reminders and countdown alerts show as macOS notifications.", Ty.secondary, c.inkMuted)
            .padding(.horizontal, GUTTER)
            .padding(.vertical, Space.s)
        if MacReminders.shared.denied {
            OptionRow("Open notification settings", onClick: {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
            }) { Icon(.chevronRight, c.inkMuted, 20) }
        }
    }
}

private struct AppearancePage: View {
    var body: some View {
        let p = Prefs.shared
        Label(text: "Colour")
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
        Label(text: "Theme")
        ChoiceRow {
            ForEach(THEMES, id: \.0) { mode, label in Choice(label: label, selected: p.themeMode == mode) { p.setThemeMode(mode) } }
        }
        Label(text: "Font")
        ChoiceRow {
            ForEach(FONTS, id: \.0) { id, label in
                Choice(label: label, selected: (FONTS.first { $0.0 == p.font }?.0 ?? "condensed") == id, style: TypeScale.sample(id).size(18, 22)) { p.setFont(id) }
            }
        }
        Label(text: "Add button")
        ChoiceRow {
            ForEach([("circle", "Circle"), ("square", "Square"), ("block", "Block")], id: \.0) { id, label in
                Choice(label: label, selected: p.plusShape == id) { p.setPlusShape(id) }
            }
        }
        Label(text: "Week strip")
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
        Label(text: "Finished to-dos")
        SwitchOptionRow(label: "Hide finished to-dos", value: p.hideCompleted) { p.setHideCompleted($0) }
        if !p.hideCompleted { SwitchOptionRow(label: "Move finished to the bottom", value: p.sinkCompleted) { p.setSinkCompleted($0) } }
        SwitchOptionRow(label: "Celebrate a cleared day", value: p.celebration) { p.setCelebration($0) }
        Label(text: "Notes on to-dos")
        ChoiceRow {
            Choice(label: "Show the note", selected: p.todoNote == "text") { p.setTodoNote("text") }
            Choice(label: "Show a mark", selected: p.todoNote == "icon") { p.setTodoNote("icon") }
        }
        Label(text: "New day")
        SwitchOptionRow(label: "Roll over unfinished to-dos", value: p.rollover) { p.setRollover($0) }
    }
}

private struct About: View {
    var body: some View {
        Label(text: "Doon")
        OptionRow("Version") { Txt(DOON_VERSION, Ty.secondary, c.inkMuted) }
        OptionRow("Your data", detail: "Everything stays on this Mac unless you log in. Synced data is encrypted with your password first, so only your devices can read it. No tracking, no ads.")
        OptionRow("Show data folder", onClick: { NSWorkspace.shared.open(Db.dataDir()) }) { Icon(.chevronRight, c.inkMuted, 20) }
        Spacer().frame(height: Space.l)
        Label(text: "Shortcuts")
        ForEach([("⌘N", "Add"), ("⌘T", "Go to today"), ("⌘[  ⌘]", "Previous or next day"), ("⌘1 – ⌘4", "Today, Lists, Soon, Habits"), ("⌘,", "Settings"), ("Esc", "Close or go back")], id: \.1) { keys, what in
            OptionRow(what) { Txt(keys, Ty.secondaryStrong, c.inkMuted) }
        }
    }
}
