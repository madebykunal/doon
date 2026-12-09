import AppKit
import DoonCore
import SwiftUI
import UserNotifications

let SIDEBAR_WIDTH: CGFloat = 232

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
        MainActor.assumeIsolated {
            Boot.start()
            Appearance.shared.start()
        }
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
