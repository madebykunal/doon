import Foundation
import Observation

@MainActor @Observable
public final class Ui {
    public static let shared = Ui()
    public private(set) var today = Dates.today()
    public var selectedDate = Dates.today()
    public var calendarOpen = false
    public var stripOpen = false
    public var cleared = 0
    public var recenter = 0

    @discardableResult
    public func refreshToday() -> Bool {
        let now = Dates.today()
        if now == today { return false }
        let wasOnToday = selectedDate == today
        today = now
        if wasOnToday { selectedDate = now }
        return true
    }
}

public enum Route: Equatable, Hashable, Sendable {
    case listDetail(String)
    case countdownDetail(String)
    case habitDetail(String)
    case settings
    case settingsPage(String)
}

public enum SheetRoute: Equatable {
    case todoDetails(String)
    case moveTo(id: String?, fromDate: DateStr?)
    case listEditor(listId: String?, groupId: String?, mode: String?)
    case countdownEditor(String?)
    case habitEditor(String?)
    case emoji(EmojiPick)
    case reorderFolders
    case account(create: Bool = false, fromOnboarding: Bool = false)

    public static func == (a: SheetRoute, b: SheetRoute) -> Bool {
        switch (a, b) {
        case let (.todoDetails(x), .todoDetails(y)): x == y
        case let (.moveTo(a1, a2), .moveTo(b1, b2)): a1 == b1 && a2 == b2
        case let (.listEditor(a1, a2, a3), .listEditor(b1, b2, b3)): a1 == b1 && a2 == b2 && a3 == b3
        case let (.countdownEditor(x), .countdownEditor(y)): x == y
        case let (.habitEditor(x), .habitEditor(y)): x == y
        case (.emoji, .emoji), (.reorderFolders, .reorderFolders): true
        case let (.account(a1, a2), .account(b1, b2)): a1 == b1 && a2 == b2
        default: false
        }
    }
}

public struct EmojiPick {
    public let onPick: (String) -> Void
    public init(_ onPick: @escaping (String) -> Void) { self.onPick = onPick }
}

public struct SheetEntry: Identifiable, Equatable {
    public let id: Int
    public let route: SheetRoute
    public var closing = false
}

@MainActor @Observable
public final class Nav {
    public static let shared = Nav()
    public private(set) var tab = 0
    public var stacks: [[Route]] = [[], [], [], []]
    public var overlay: [Route] = []
    public var sheets: [SheetEntry] = []
    @ObservationIgnored private var sheetKeys = 0

    public func selectTab(_ index: Int) {
        if index != 0 { Ui.shared.calendarOpen = false }
        tab = index
    }

    public func push(_ route: Route) {
        switch route {
        case .settings, .settingsPage: overlay.append(route)
        default: stacks[tab].append(route)
        }
    }

    public func open(_ tabIndex: Int, _ route: Route? = nil) {
        overlay.removeAll()
        closeAllSheets()
        selectTab(tabIndex)
        stacks[tabIndex].removeAll()
        if let route { stacks[tabIndex].append(route) }
    }

    public func popScreen() {
        if !overlay.isEmpty { overlay.removeLast() } else if !stacks[tab].isEmpty { stacks[tab].removeLast() }
    }

    public func openSheet(_ route: SheetRoute) {
        Editor.shared.commitAll()
        sheetKeys += 1
        sheets.append(SheetEntry(id: sheetKeys, route: route))
    }

    public func closeSheet() {
        if let i = sheets.lastIndex(where: { !$0.closing }) { sheets[i].closing = true }
    }

    public func closeAllSheets() {
        for i in sheets.indices { sheets[i].closing = true }
    }

    public func removeSheet(_ id: Int) { sheets.removeAll { $0.id == id } }

    public var hasOpenSheet: Bool { sheets.contains { !$0.closing } }

    public func canGoBack() -> Bool {
        Dialogs.shared.current != nil || hasOpenSheet || Ui.shared.calendarOpen || Editor.shared.composer != nil || !overlay.isEmpty || !stacks[tab].isEmpty
    }

    public func back() {
        if Dialogs.shared.current != nil { Dialogs.shared.dismiss() }
        else if hasOpenSheet { closeSheet() }
        else if Ui.shared.calendarOpen { Ui.shared.calendarOpen = false }
        else if Editor.shared.composer != nil { Editor.shared.commitAll() }
        else { popScreen() }
    }
}

public struct ComposerState: Equatable {
    public let home: Home
    public let where_: Where

    public init(home: Home, where_: Where) {
        self.home = home
        self.where_ = where_
    }
}

@MainActor @Observable
public final class Editor {
    public static let shared = Editor()
    public var composer: ComposerState?
    @ObservationIgnored public var draftText = ""
    @ObservationIgnored public var draftDescription = ""
    @ObservationIgnored public var keepWords = false

    public func closeComposer(save: Bool) {
        guard let open = composer else { return }
        composer = nil
        if save { TodoActions.addFromInput(draftText, open.home, open.where_, keepWords: keepWords, note: draftDescription) }
    }

    public func commitAll() { closeComposer(save: true) }

    public func openComposer(_ home: Home, _ where_: Where) {
        commitAll()
        draftText = ""
        draftDescription = ""
        keepWords = false
        composer = ComposerState(home: home, where_: where_)
    }
}

public struct DialogAction: Identifiable {
    public let id = UUID()
    public let label: String
    public let tone: String
    public let onPress: (() -> Void)?

    public init(_ label: String, _ tone: String = "default", _ onPress: (() -> Void)? = nil) {
        self.label = label
        self.tone = tone
        self.onPress = onPress
    }
}

public struct DialogSpec: Identifiable {
    public let id = UUID()
    public let title: String
    public let message: String?
    public let actions: [DialogAction]
}

@MainActor @Observable
public final class Dialogs {
    public static let shared = Dialogs()
    public private(set) var current: DialogSpec?

    public func show(_ title: String, _ message: String? = nil, _ actions: [DialogAction]) {
        current = DialogSpec(title: title, message: message, actions: actions)
    }

    public func dismiss() { current = nil }
}

public struct SnackSpec: Identifiable {
    public let id: Int
    public let message: String
    public let onUndo: (() -> Void)?
    public let undoUntil: Int64
}

@MainActor @Observable
public final class Snack {
    public static let shared = Snack()
    public static let undoWindowMs: Int64 = 5000
    @ObservationIgnored private var nextId = 1
    public private(set) var current: SnackSpec?

    public static func show(_ message: String, _ onUndo: (() -> Void)? = nil) {
        shared.current = SnackSpec(id: shared.nextId, message: message, onUndo: onUndo, undoUntil: Db.now() + undoWindowMs)
        shared.nextId += 1
    }

    public func dismiss(_ id: Int) { if current?.id == id { current = nil } }
}

/// Platform reminder scheduling, supplied by the app (UserNotifications on Apple platforms).
@MainActor
public enum Reminders {
    public static var reschedule: () -> Void = {}

    public static func syncTodo(_ id: String) { reschedule() }
    public static func cancelTodo(_ id: String) { reschedule() }
    public static func syncCountdown(_ id: String) { reschedule() }

    public static func setTodoReminder(_ id: String, _ remindAt: Int64?) {
        TodoRepo.update(id, ("remind_at", remindAt))
        reschedule()
    }
}
