import DoonCore
import SwiftUI
import UIKit
import UserNotifications

final class PhoneDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@MainActor
enum Lifecycle {
    private static var started = false

    static func changed(to phase: ScenePhase) {
        guard !Boot.failed else { return }
        switch phase {
        case .active: becameActive()
        case .background: enteredBackground()
        default: break
        }
    }

    private static func becameActive() {
        if !started {
            started = true
            Boot.eraseDeleted()
            Live.listen { tables in
                if tables.contains(T.todos) || tables.contains(T.countdowns) { Reminders.reschedule() }
            }
        }
        if Ui.shared.refreshToday() { Boot.dayChanged() }
        Account.shared.setForeground(true)
        Reminders.reschedule()
    }

    private static func enteredBackground() {
        Editor.shared.commitAll()
        Boot.eraseDeleted()
        Account.shared.setForeground(false)
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        task = app.beginBackgroundTask { app.endBackgroundTask(task) }
        Account.shared.flushThen {
            Db.checkpoint()
            app.endBackgroundTask(task)
        }
    }
}

@main
struct DoonPhoneApp: App {
    @UIApplicationDelegateAdaptor(PhoneDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    init() {
        MainActor.assumeIsolated { Boot.start() }
    }

    var body: some Scene {
        WindowGroup {
            if Boot.failed { OpenFailed() } else { PhoneRoot() }
        }
        .onChange(of: phase) { _, now in Lifecycle.changed(to: now) }
    }
}

struct PhoneRoot: View {
    @Environment(\.colorScheme) private var system
    @St private var shown = false

    var body: some View {
        let nav = Nav.shared
        let prefs = Prefs.shared
        let overlay = nav.overlay.last
        ZStack {
            c.bg.ignoresSafeArea()
            Group {
                switch overlay {
                case .settings?: PhoneSettings().transition(.move(edge: .top).combined(with: .opacity))
                case .settingsPage(let id)?: PhoneSettingsPage(id: id).transition(.move(edge: .trailing).combined(with: .opacity))
                default: PhoneShell().transition(.opacity)
                }
            }
            .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.28), value: overlay)
            DragGhost()
            QuickAdd()
            if !prefs.onboarded { Welcome().ignoresSafeArea() }
            SheetHost { SheetContent(entry: $0) }
            DialogHost()
        }
        .opacity(shown ? 1 : 0)
        .preferredColorScheme(prefs.themeMode == "system" ? nil : Theme.shared.scheme)
        .onChange(of: system, initial: true) { _, scheme in Theme.shared.systemDark = scheme == .dark }
        .onAppear { withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.26)) { shown = true } }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Dates.secondsUntilNextMidnight() + 0.05))
                Boot.dayChanged()
            }
        }
    }
}

private struct PhoneShell: View {
    var body: some View {
        let nav = Nav.shared
        let prefs = Prefs.shared
        let composing = Editor.shared.composer != nil
        let onToday = nav.tab == 0 && nav.stacks[0].isEmpty
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                PhoneTabs()
                if !composing { AddButton() }
                SnackbarHost(bottom: 96)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if onToday && !prefs.weekStripTop && !prefs.weekStripHidden {
                WeekStripBar().transition(.move(edge: .bottom).combined(with: .opacity))
            }
            Dock()
        }
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.24), value: onToday)
    }
}

private struct PhoneTabs: View {
    @St private var lastTab = 0
    @St private var direction = 1

    var body: some View {
        let nav = Nav.shared
        let tab = nav.tab
        let route = nav.stacks[tab].last
        ZStack {
            Group {
                switch route {
                case .listDetail(let id)?: ListDetailScreen(id: id)
                case .countdownDetail(let id)?: CountdownDetailScreen(id: id)
                case .habitDetail(let id)?: HabitDetailScreen(id: id)
                default:
                    switch tab {
                    case 0: TodayScreen()
                    case 1: ListsScreen()
                    case 2: CountdownsScreen()
                    default: HabitsScreen()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .id("\(tab):\(String(describing: route))")
            .transition(.asymmetric(
                insertion: .offset(x: CGFloat(direction) * 40).combined(with: .opacity),
                removal: .opacity
            ))
        }
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.24), value: tab)
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.24), value: route)
        .onChange(of: tab) { old, new in direction = new > old ? 1 : -1 }
        .onChange(of: nav.stacks[tab].count) { old, new in direction = new >= old ? 1 : -1 }
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { v in
                    if v.startLocation.x < 32, v.translation.width > 80, !nav.stacks[tab].isEmpty { nav.popScreen() }
                }
        )
    }
}

private struct Dock: View {
    var body: some View {
        let nav = Nav.shared
        let counts = tabCounts()
        GeometryReader { geo in
            let cell = geo.size.width / CGFloat(TABS.count)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(c.accent)
                    .frame(width: cell - 12)
                    .padding(.vertical, 14)
                    .offset(x: cell * CGFloat(nav.tab) + 6)
                    .animation(.spring(response: 0.32, dampingFraction: 0.72), value: nav.tab)
                HStack(spacing: 0) {
                    ForEach(Array(TABS.enumerated()), id: \.offset) { index, label in
                        let on = nav.tab == index
                        let ink = on ? c.onAccent : c.inkMuted
                        HStack(alignment: .center, spacing: 2) {
                            Txt(label.uppercased(), Ty.nav, ink, maxLines: 1)
                            if counts[index] > 0 {
                                Txt(counts[index] > 99 ? "99+" : "\(counts[index])", Ty.micro, ink, tabular: true).padding(.bottom, 12)
                            }
                        }
                        .frame(width: cell)
                        .frame(maxHeight: .infinity)
                        .tap(pressedScale: 0.9, label: label) {
                            Platform.feedback(.alignment)
                            if nav.tab == index { nav.stacks[index].removeAll() }
                            nav.selectTab(index)
                        }
                    }
                }
            }
        }
        .frame(height: 76)
        .background(c.bg)
        .overlay(alignment: .top) { Rectangle().fill(c.hairline).frame(height: 1) }
    }
}
