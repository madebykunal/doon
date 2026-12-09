import AppKit
import DoonCore
import SwiftUI
import UserNotifications

let DOON_VERSION = Bundle.main.object(forInfoDictionaryKey: "DoonVersion") as? String ?? "dev"
let TABS = ["Today", "Lists", "Soon", "Habits"]
let SIDEBAR_WIDTH: CGFloat = 232

@MainActor
enum Boot {
    static var failed = false

    static func start() {
        Fonts.register()
        Prefs.shared.load()
        do {
            try Db.open()
        } catch {
            failed = true
            return
        }
        ListRepo.seedDefaults()
        if Prefs.shared.rollover { _ = TodoRepo.rollover(Dates.today()) }
        Reminders.reschedule = { MacReminders.shared.reschedule() }
        Account.shared.initialize()
        Account.shared.setForeground(true)
        Appearance.shared.start()
    }

    static func eraseDeleted() {
        let before = Db.now() - Snack.undoWindowMs * 2
        TodoRepo.eraseDeletedText(before)
        HabitRepo.eraseDeleted(before)
    }

    static func dayChanged() {
        Ui.shared.refreshToday()
        if Prefs.shared.rollover { _ = TodoRepo.rollover(Dates.today()) }
        Reminders.reschedule()
    }
}

/// Follows the system light or dark setting and applies the chosen theme to the windows.
@MainActor
final class Appearance {
    static let shared = Appearance()

    func start() {
        Theme.shared.systemDark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { _ in
            DispatchQueue.main.async { Appearance.shared.update() }
        }
    }

    func update() {
        Theme.shared.systemDark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        apply()
    }

    func apply() {
        guard let app = NSApp else { return }
        let colors = Theme.shared.colors
        app.appearance = NSAppearance(named: colors.dark ? .darkAqua : .aqua)
        for window in app.windows { window.backgroundColor = NSColor(colors.bg) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        if Bundle.main.bundleIdentifier != nil { UNUserNotificationCenter.current().delegate = self }
        MainActor.assumeIsolated {
            Appearance.shared.apply()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                guard !Boot.failed else { return }
                Boot.eraseDeleted()
                Reminders.reschedule()
                Live.listen { tables in
                    if tables.contains(T.todos) || tables.contains(T.countdowns) { Reminders.reschedule() }
                }
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidBecomeActive(_ notification: Notification) {
        MainActor.assumeIsolated {
            guard !Boot.failed else { return }
            if Ui.shared.refreshToday() { Boot.dayChanged() }
            Account.shared.requestSync(pull: true)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            guard !Boot.failed else { return .terminateNow }
            Editor.shared.commitAll()
            Boot.eraseDeleted()
            Account.shared.flushThen {
                Db.checkpoint()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
    }
}

@main
struct DoonMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        MainActor.assumeIsolated { Boot.start() }
    }

    var body: some Scene {
        Window("Doon", id: "main") {
            Group {
                if Boot.failed { OpenFailed() } else { Root() }
            }
            .frame(minWidth: 940, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add") { pressPlus() }.keyboardShortcut("n")
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { openSettings() }.keyboardShortcut(",")
            }
            CommandMenu("Go") {
                Button("Today") {
                    Nav.shared.open(0)
                    Ui.shared.selectedDate = Ui.shared.today
                }
                .keyboardShortcut("t")
                Divider()
                ForEach(Array(TABS.enumerated()), id: \.offset) { i, name in
                    Button(name) { Nav.shared.open(i) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
                Divider()
                Button("Previous day") { if Nav.shared.tab == 0 { Ui.shared.selectedDate = Dates.addDays(Ui.shared.selectedDate, -1) } }
                    .keyboardShortcut("[")
                Button("Next day") { if Nav.shared.tab == 0 { Ui.shared.selectedDate = Dates.addDays(Ui.shared.selectedDate, 1) } }
                    .keyboardShortcut("]")
            }
        }
    }
}

@MainActor
func pressPlus() {
    let nav = Nav.shared
    if case .listDetail(let id)? = nav.stacks[nav.tab].last {
        Editor.shared.openComposer(.inList(id), .bottom)
        return
    }
    switch nav.tab {
    case 0: Editor.shared.openComposer(.day(Ui.shared.selectedDate), .bottom)
    case 1:
        Dialogs.shared.show("Create", nil, [
            DialogAction("New list", "primary") { nav.openSheet(.listEditor(listId: nil, groupId: nil, mode: "list")) },
            DialogAction("New folder") { nav.openSheet(.listEditor(listId: nil, groupId: nil, mode: "group")) },
            DialogAction("Cancel", "cancel"),
        ])
    case 2: nav.openSheet(.countdownEditor(nil))
    default: nav.openSheet(.habitEditor(nil))
    }
}

@MainActor
func openSettings() {
    if Nav.shared.overlay.isEmpty { Nav.shared.push(.settings) }
}

private struct OpenFailed: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Txt("DOON CAN'T OPEN ITS DATA", Ty.display)
            Txt("Nothing was deleted. Your data is still in the data folder. Quit Doon and try again, or keep a copy of the folder before reinstalling.", Ty.secondary, c.inkMuted)
            Txt("SHOW DATA FOLDER", Ty.nav, c.onAccent)
                .padding(.horizontal, Space.xl)
                .frame(minHeight: 48)
                .background(c.accent)
                .tap(label: "Show data folder") { NSWorkspace.shared.open(Db.dataDir()) }
        }
        .padding(64)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(c.bg)
    }
}

struct Root: View {
    @St private var shown = false
    @St private var stripHeight: CGFloat = 0

    var body: some View {
        let nav = Nav.shared
        let prefs = Prefs.shared
        let settings = !nav.overlay.isEmpty
        let bottomStrip = !prefs.weekStripTop && !prefs.weekStripHidden
        let lift = !settings && nav.tab == 0 && bottomStrip ? stripHeight : 0
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                Sidebar()
                ZStack(alignment: .bottomTrailing) {
                    ZStack {
                        if settings {
                            DesktopSettings().transition(.asymmetric(insertion: .offset(y: -60).combined(with: .opacity), removal: .opacity))
                        } else {
                            Content(stripHeight: $stripHeight).transition(.opacity)
                        }
                    }
                    .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.3), value: settings)
                    if !settings && Editor.shared.composer == nil {
                        AddButton().padding(.bottom, lift)
                    }
                    SnackbarHost(bottom: 32 + lift)
                    QuickAdd()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            DragGhost()
            if !prefs.onboarded { Welcome() }
            ZStack {
                SheetHost { SheetContent(entry: $0) }
                DialogHost()
            }
            .padding(.leading, prefs.onboarded ? SIDEBAR_WIDTH : 0)
        }
        .background(c.bg)
        .ignoresSafeArea()
        .opacity(shown ? 1 : 0)
        .preferredColorScheme(Theme.shared.scheme)
        .onAppear { withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.26)) { shown = true } }
        .onChange(of: Theme.shared.colors.bgHex) { _, _ in Appearance.shared.apply() }
        .onExitCommand { if Nav.shared.canGoBack() { Nav.shared.back() } }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Dates.secondsUntilNextMidnight() + 0.05))
                Boot.dayChanged()
            }
        }
    }
}

private struct Sidebar: View {
    var body: some View {
        let nav = Nav.shared
        let settings = !nav.overlay.isEmpty
        let counts = tabCounts()
        VStack(alignment: .leading, spacing: 0) {
            Txt("DOON", Ty.display.size(38, 42), c.onAccentDeep)
            Spacer().frame(height: 40)
            ForEach(Array(TABS.enumerated()), id: \.offset) { index, label in
                NavItem(label: label, selected: !settings && nav.tab == index, count: counts[index]) {
                    nav.overlay.removeAll()
                    if nav.tab == index { nav.stacks[index].removeAll() }
                    nav.selectTab(index)
                }
            }
            Spacer()
            NavItem(label: "Settings", selected: settings, count: 0) {
                if settings { nav.overlay.removeAll() } else { openSettings() }
            }
        }
        .padding(.top, 56)
        .padding(.leading, 28)
        .padding(.trailing, 20)
        .padding(.bottom, 24)
        .frame(width: SIDEBAR_WIDTH)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(c.accentDeep)
    }

    private func tabCounts() -> [Int] {
        let live = Live.shared
        let today = Ui.shared.today
        let _ = (live.version(T.todos), live.version(T.countdowns), live.version(T.habits), live.version(T.habitLogs), live.version(T.lists))
        return [TodoRepo.countOpenOn(today), ListRepo.counts().values.reduce(0, +), CountdownRepo.countUpcoming(today), HabitRepo.countDue(today)]
    }
}

private struct NavItem: View {
    let label: String
    let selected: Bool
    let count: Int
    let action: () -> Void

    var body: some View {
        let on: CGFloat = selected ? 1 : 0
        let ink = c.onAccentDeep.opacity(0.6 + 0.4 * on)
        HStack(alignment: .center, spacing: 0) {
            Rectangle().fill(c.onAccentDeep).frame(width: 14 * on, height: 3)
            Spacer().frame(width: 10 * on)
            Txt(label.uppercased(), Ty.nav.size(24, 28), ink, maxLines: 1)
            if count > 0 {
                Txt(count > 99 ? "99+" : "\(count)", Ty.micro, ink, tabular: true).padding(.leading, 3).padding(.bottom, 14)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: selected)
        .tap(pressedScale: 0.95, label: label, action: action)
    }
}

private struct Content: View {
    @Binding var stripHeight: CGFloat
    @St private var lastTab = 0
    @St private var direction = 1

    var body: some View {
        let tab = Nav.shared.tab
        ZStack {
            Group {
                if tab == 0 { TodayPane(stripHeight: $stripHeight) } else { TwoPane(tab: tab) }
            }
            .id(tab)
            .transition(.asymmetric(
                insertion: .offset(y: CGFloat(direction) * 50).combined(with: .opacity),
                removal: .offset(y: CGFloat(-direction) * 50).combined(with: .opacity)
            ))
        }
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.26), value: tab)
        .onChange(of: tab) { old, new in direction = new > old ? 1 : -1 }
    }
}

private struct TodayPane: View {
    @Binding var stripHeight: CGFloat

    var body: some View {
        let p = Prefs.shared
        VStack(spacing: 0) {
            TodayScreen()
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if !p.weekStripTop && !p.weekStripHidden {
                WeekStripBar().onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { stripHeight = $0 }
            }
        }
    }
}

private struct TwoPane: View {
    let tab: Int

    var body: some View {
        let route = Nav.shared.stacks[tab].last
        HStack(spacing: 0) {
            Group {
                switch tab {
                case 1: ListsScreen()
                case 2: CountdownsScreen()
                default: HabitsScreen()
                }
            }
            .frame(width: 420)
            .frame(maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .trailing) { Rectangle().fill(c.hairline).frame(width: 1) }
            ZStack {
                Group {
                    switch route {
                    case .listDetail(let id)?: ListDetailScreen(id: id)
                    case .countdownDetail(let id)?: CountdownDetailScreen(id: id)
                    case .habitDetail(let id)?: HabitDetailScreen(id: id)
                    default: EmptyState(title: tab == 1 ? "Pick a list" : tab == 2 ? "Pick a countdown" : "Pick a habit", text: "It opens here.")
                    }
                }
                .frame(maxWidth: 820, maxHeight: .infinity, alignment: .top)
                .id(route)
                .transition(.asymmetric(insertion: .offset(x: 40).combined(with: .opacity), removal: .opacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.24), value: route)
        }
    }
}

private struct AddButton: View {
    @St private var spin: Double = -90
    @St private var scale: CGFloat = 0.6

    var body: some View {
        let shape = Prefs.shared.plusShape
        ZStack {
            switch shape {
            case "square":
                Rectangle().fill(c.accent).shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            case "block":
                ZStack {
                    Rectangle().fill(c.accentDeep).offset(x: 6, y: 6)
                    Rectangle().fill(c.accent)
                }
            default:
                Circle().fill(c.accent).shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            }
            PlusMark().stroke(c.onAccent, lineWidth: 2.75).frame(width: 22, height: 22).rotationEffect(.degrees(spin))
        }
        .frame(width: 60, height: 60)
        .scaleEffect(scale)
        .tap(pressedScale: 0.88, label: "Add") {
            scale = 0.82
            withAnimation(.spring(response: 0.3, dampingFraction: 0.35)) { scale = 1 }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { spin = (spin / 90).rounded() * 90 + 90 }
            pressPlus()
        }
        .padding(28)
        .onAppear { entrance() }
        .onChange(of: Nav.shared.tab) { _, _ in entrance() }
    }

    private func entrance() {
        scale = 0.6
        spin = -90
        withAnimation(.spring(response: 0.3, dampingFraction: 0.42)) { scale = 1 }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { spin = 0 }
    }
}

private struct PlusMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.move(to: CGPoint(x: rect.midX, y: 0))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }
}

struct Welcome: View {
    @St private var parts: [Bool] = [false, false, false]
    @St private var leaving = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Txt("DOON", Ty.display.size(96, 98), c.onAccentDeep).rise(parts[0])
            Txt("Make every day count.", Ty.body.size(22, 28), c.onAccentDeep.opacity(0.85)).rise(parts[1])
            VStack(spacing: Space.s) {
                Txt("BEGIN", Ty.nav.size(22, 26), c.accentDeep)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color.white)
                    .tap(pressedScale: 0.96, label: "Begin") {
                        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.32)) { leaving = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { Prefs.shared.setOnboarded(true) }
                    }
                Txt("LOG IN", Ty.nav.size(20, 24), .white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .border(Color.white.opacity(0.7), 1.5)
                    .tap(pressedScale: 0.96, label: "Log in") { Nav.shared.openSheet(.account(fromOnboarding: true)) }
            }
            .padding(.top, 48)
            .rise(parts[2])
        }
        .frame(maxWidth: 420)
        .padding(64)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(c.accentDeep)
        .contentShape(Rectangle())
        .onTapGesture {}
        .opacity(leaving ? 0 : 1)
        .onAppear {
            for i in 0..<3 {
                withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.52).delay(0.11 * Double(i))) { parts[i] = true }
            }
        }
    }
}

private extension View {
    func rise(_ on: Bool) -> some View { opacity(on ? 1 : 0).offset(y: on ? 0 : 28) }
}
