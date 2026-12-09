import DoonCore
import SwiftUI

let DOON_VERSION = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
let TABS = ["Today", "Lists", "Soon", "Habits"]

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
        Reminders.reschedule = { LocalAlerts.shared.reschedule() }
        Account.shared.initialize()
        Account.shared.setForeground(true)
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

@MainActor
func tabCounts() -> [Int] {
    let live = Live.shared
    let today = Ui.shared.today
    let _ = (live.version(T.todos), live.version(T.countdowns), live.version(T.habits), live.version(T.habitLogs), live.version(T.lists))
    return [TodoRepo.countOpenOn(today), ListRepo.counts().values.reduce(0, +), CountdownRepo.countUpcoming(today), HabitRepo.countDue(today)]
}

struct OpenFailed: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Txt("DOON CAN'T OPEN ITS DATA", Ty.display)
            Txt(Platform.isPhone
                ? "Nothing was deleted. Your data is still on this iPhone. Close Doon and open it again, or export a copy before reinstalling."
                : "Nothing was deleted. Your data is still in the data folder. Quit Doon and try again, or keep a copy of the folder before reinstalling.",
                Ty.secondary, c.inkMuted)
            #if os(macOS)
            action("SHOW DATA FOLDER").tap(label: "Show data folder") { Platform.open(Db.dataDir()) }
            #else
            ShareLink(item: Db.dataDir().appendingPathComponent("doon.db")) { action("EXPORT DATA") }
            #endif
        }
        .padding(Platform.isPhone ? GUTTER : 64)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(c.bg)
    }

    private func action(_ title: String) -> some View {
        Txt(title, Ty.nav, c.onAccent)
            .padding(.horizontal, Space.xl)
            .frame(minHeight: 48)
            .background(c.accent)
    }
}

struct AddButton: View {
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
        .padding(Platform.isPhone ? 32 : 64)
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
