import Foundation

public enum Where: Equatable, Sendable {
    case top
    case bottom
    case after(String)
}

@MainActor
public enum TodoRepo {
    private static let live = "deleted_at IS NULL"
    private static let open = "completed_at IS NULL AND is_heading = 0 AND deleted_at IS NULL"

    private static func inHome(_ home: Home) -> (String, String) {
        switch home {
        case .day(let d): ("date = ?", d)
        case .inList(let l): ("list_id = ?", l)
        }
    }

    private static func homeValues(_ home: Home) -> Values {
        switch home {
        case .day(let d): values(("date", d), ("list_id", SqlValue.null))
        case .inList(let l): values(("date", SqlValue.null), ("list_id", l))
        }
    }

    public static func items(_ home: Home) -> [Todo] {
        let (w, arg) = inHome(home)
        return Db.rows("SELECT * FROM todos WHERE \(w) AND \(live) ORDER BY position, id", [arg]).map(Todo.init)
    }

    public static func openDates(_ from: DateStr, _ to: DateStr) -> Set<String> {
        Set(Db.rows("SELECT DISTINCT date FROM todos WHERE date BETWEEN ? AND ? AND \(open)", [from, to]).compactMap { $0.string(0) })
    }

    public static func get(_ id: String) -> Todo? { Db.first("SELECT * FROM todos WHERE id = ?", [id]).map(Todo.init) }

    public static func pendingReminders(_ now: Int64) -> [Todo] {
        Db.rows("SELECT * FROM todos WHERE remind_at > ? AND completed_at IS NULL AND \(live)", [now]).map(Todo.init)
    }

    public static func countOpenOn(_ date: DateStr) -> Int {
        Db.first("SELECT count(*) FROM todos WHERE date = ? AND \(open)", [date])?.int(0) ?? 0
    }

    public static func upcomingReminders(after now: Int64, limit: Int) -> [(id: String, text: String, at: Int64)] {
        Db.rows(
            "SELECT id, text, remind_at FROM todos WHERE remind_at > ? AND completed_at IS NULL AND deleted_at IS NULL ORDER BY remind_at LIMIT ?",
            [now, limit]
        ).map { ($0.string(0) ?? "", $0.string(1) ?? "", $0.long(2) ?? 0) }
    }

    private static func firstPosition(_ home: Home) -> String? {
        let (w, arg) = inHome(home)
        return Db.first("SELECT position FROM todos WHERE \(w) AND \(live) ORDER BY position", [arg])?.string(0)
    }

    public static func lastPosition(_ home: Home) -> String? {
        let (w, arg) = inHome(home)
        return Db.first("SELECT position FROM todos WHERE \(w) AND \(live) ORDER BY position DESC", [arg])?.string(0)
    }

    private static func positionFor(_ home: Home, _ wh: Where) -> String {
        switch wh {
        case .top: return (try? FractionalIndex.between(nil, firstPosition(home))) ?? "a0"
        case .bottom: return (try? FractionalIndex.between(lastPosition(home), nil)) ?? "a0"
        case .after(let id):
            let list = items(home)
            let index = list.firstIndex { $0.id == id }
            let before = index.map { list[$0].position } ?? lastPosition(home)
            let after = index.flatMap { $0 + 1 < list.count ? list[$0 + 1].position : nil }
            return (try? FractionalIndex.between(before, after)) ?? ((try? FractionalIndex.between(lastPosition(home), nil)) ?? "a0")
        }
    }

    @discardableResult
    public static func create(
        _ home: Home, _ text: String, description: String? = nil, where wh: Where = .bottom, isHeading: Bool = false,
        highlight: String? = nil, seriesId: String? = nil, seriesDate: DateStr? = nil
    ) -> Todo? {
        let id = Db.uuid()
        let now = Db.now()
        let row = values(
            ("id", id), ("text", text), ("description", description), ("is_heading", isHeading), ("position", positionFor(home, wh)),
            ("highlight", highlight), ("series_id", seriesId), ("series_date", seriesDate), ("created_at", now), ("updated_at", now)
        ) + homeValues(home)
        Db.insert("todos", row)
        Live.changed(T.todos)
        return get(id)
    }

    public static func update(_ id: String, _ patch: (String, SqlConvertible)...) { update(id, values(patch)) }

    public static func update(_ id: String, _ patch: Values) {
        Db.update("todos", patch + values(("updated_at", Db.now())), where: "id = ?", [id])
        Live.changed(T.todos)
    }

    public static func eraseDeletedText(_ deletedBefore: Int64) {
        let blank = values(("text", ""), ("description", SqlValue.null), ("updated_at", Db.now()))
        let erased = Db.tx {
            Db.update("todos", blank, where: "deleted_at < ? AND text != ''", [deletedBefore]) +
                Db.update("series", blank, where: "deleted_at < ? AND text != ''", [deletedBefore])
        }
        if erased > 0 { Db.checkpoint() }
    }

    public static func setCompleted(_ ids: [String], _ completedAt: Int64?) {
        if ids.isEmpty { return }
        Db.update("todos", values(("completed_at", completedAt), ("updated_at", Db.now())), where: "id IN (\(Db.placeholders(ids.count)))", ids)
        Live.changed(T.todos)
    }

    public static func softDelete(_ id: String) { update(id, ("deleted_at", Db.now())) }

    public static func restore(_ id: String) { update(id, ("deleted_at", SqlValue.null)) }

    public static func placementOf(_ todo: Todo) -> Placement { Placement(date: todo.date, listId: todo.listId, position: todo.position) }

    public static func restorePlacement(_ id: String, _ p: Placement) { update(id, ("date", p.date), ("list_id", p.listId), ("position", p.position)) }

    public static func move(_ id: String, _ home: Home) {
        Db.update("todos", homeValues(home) + values(("position", positionFor(home, .bottom)), ("updated_at", Db.now())), where: "id = ?", [id])
        Live.changed(T.todos)
    }

    public static func reorder(_ id: String, _ beforeKey: String?, _ afterKey: String?) {
        guard let key = try? FractionalIndex.between(beforeKey, afterKey) else { return }
        update(id, ("position", key))
    }

    @discardableResult
    public static func rollover(_ today: DateStr) -> Int {
        let moved = Db.tx { () -> Int in
            let overdue = Db.rows("SELECT * FROM todos WHERE date < ? AND series_id IS NULL AND \(open) ORDER BY date, position", [today]).map(Todo.init)
            if overdue.isEmpty { return 0 }
            guard let keys = try? FractionalIndex.nBetween(nil, firstPosition(.day(today)), overdue.count) else { return 0 }
            let now = Db.now()
            for (i, todo) in overdue.enumerated() {
                Db.update("todos", values(("date", today), ("position", keys[i]), ("rollover_count", todo.rolloverCount + 1), ("updated_at", now)), where: "id = ?", [todo.id])
            }
            return overdue.count
        }
        if moved > 0 { Live.changed(T.todos) }
        return moved
    }

    public static func moveOpenItems(_ from: DateStr, to: Home) -> [(String, Placement)] {
        let moved = Db.tx { () -> [(String, Placement)] in
            let items = Db.rows("SELECT * FROM todos WHERE date = ? AND \(open) ORDER BY position", [from]).map(Todo.init)
            if items.isEmpty { return [] }
            guard let keys = try? FractionalIndex.nBetween(lastPosition(to), nil, items.count) else { return [] }
            let now = Db.now()
            for (i, todo) in items.enumerated() {
                Db.update("todos", homeValues(to) + values(("position", keys[i]), ("updated_at", now)), where: "id = ?", [todo.id])
            }
            return items.map { ($0.id, placementOf($0)) }
        }
        if !moved.isEmpty { Live.changed(T.todos) }
        return moved
    }
}
