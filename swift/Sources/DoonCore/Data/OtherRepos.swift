import Foundation

@MainActor
public enum ListRepo {
    public static func groups() -> [ListGroup] { Db.rows("SELECT * FROM list_groups WHERE deleted_at IS NULL ORDER BY position").map(ListGroup.init) }

    public static func lists() -> [TodoList] { Db.rows("SELECT * FROM lists WHERE deleted_at IS NULL ORDER BY position").map(TodoList.init) }

    public static func get(_ id: String) -> TodoList? { Db.first("SELECT * FROM lists WHERE id = ?", [id]).map(TodoList.init) }

    public static func counts() -> [String: Int] {
        var out: [String: Int] = [:]
        for r in Db.rows("SELECT list_id, count(*) FROM todos WHERE list_id IS NOT NULL AND completed_at IS NULL AND is_heading = 0 AND deleted_at IS NULL GROUP BY list_id") {
            out[r.string(0) ?? ""] = r.int(1)
        }
        return out
    }

    private static func lastGroupPosition() -> String? { Db.first("SELECT position FROM list_groups WHERE deleted_at IS NULL ORDER BY position DESC")?.string(0) }

    private static func lastListPosition(_ groupId: String) -> String? {
        Db.first("SELECT position FROM lists WHERE group_id = ? AND deleted_at IS NULL ORDER BY position DESC", [groupId])?.string(0)
    }

    @discardableResult
    public static func createGroup(_ name: String) -> String {
        let id = Db.uuid()
        let now = Db.now()
        Db.insert("list_groups", values(("id", id), ("name", name), ("position", (try? FractionalIndex.between(lastGroupPosition(), nil)) ?? "a0"), ("created_at", now), ("updated_at", now)))
        Live.changed(T.groups)
        return id
    }

    public static func updateGroup(_ id: String, _ patch: (String, SqlConvertible)...) {
        Db.update("list_groups", values(patch) + values(("updated_at", Db.now())), where: "id = ?", [id])
        Live.changed(T.groups)
    }

    public static func deleteGroup(_ id: String) {
        let listIds = Db.rows("SELECT id FROM lists WHERE group_id = ? AND deleted_at IS NULL", [id]).compactMap { $0.string(0) }
        Db.tx {
            let now = Db.now()
            let gone = values(("deleted_at", now), ("updated_at", now))
            Db.update("list_groups", gone, where: "id = ?", [id])
            if !listIds.isEmpty {
                let ph = Db.placeholders(listIds.count)
                Db.update("lists", gone, where: "id IN (\(ph))", listIds)
                Db.update("todos", gone, where: "list_id IN (\(ph))", listIds)
            }
        }
        Live.changed(T.groups, T.lists, T.todos)
    }

    @discardableResult
    public static func createList(_ name: String, _ groupId: String, emoji: String? = nil) -> String {
        let id = Db.uuid()
        let now = Db.now()
        Db.insert("lists", values(
            ("id", id), ("name", name), ("emoji", emoji), ("group_id", groupId),
            ("position", (try? FractionalIndex.between(lastListPosition(groupId), nil)) ?? "a0"), ("created_at", now), ("updated_at", now)
        ))
        Live.changed(T.lists)
        return id
    }

    public static func updateList(_ id: String, _ patch: (String, SqlConvertible)...) {
        Db.update("lists", values(patch) + values(("updated_at", Db.now())), where: "id = ?", [id])
        Live.changed(T.lists)
    }

    public static func reorderGroup(_ id: String, _ before: String?, _ after: String?) {
        guard let key = try? FractionalIndex.between(before, after) else { return }
        updateGroup(id, ("position", key))
    }

    public static func reorderList(_ id: String, _ before: String?, _ after: String?) {
        guard let key = try? FractionalIndex.between(before, after) else { return }
        updateList(id, ("position", key))
    }

    public static func deleteList(_ id: String) {
        Db.tx {
            let now = Db.now()
            let gone = values(("deleted_at", now), ("updated_at", now))
            Db.update("lists", gone, where: "id = ?", [id])
            Db.update("todos", gone, where: "list_id = ?", [id])
        }
        Live.changed(T.lists, T.todos)
    }

    public static func seedDefaults() {
        if Db.first("SELECT id FROM list_groups") != nil { return }
        Db.tx {
            createList("Brain dump", createGroup("My lists"), emoji: "🧠")
            let planning = createGroup("Planning")
            for name in ["This week", "Next week", "This month", "Next month", "Someday soon"] { createList(name, planning) }
        }
    }
}

@MainActor
public enum CountdownRepo {
    public static func all() -> [Countdown] { Db.rows("SELECT * FROM countdowns WHERE deleted_at IS NULL").map(Countdown.init) }

    public static func get(_ id: String) -> Countdown? { Db.first("SELECT * FROM countdowns WHERE id = ?", [id]).map(Countdown.init) }

    @discardableResult
    public static func create(_ title: String, emoji: String, kind: String, targetDate: DateStr, targetTime: String?, showInWidget: Bool, notify: [Int]) -> String {
        let id = Db.uuid()
        let now = Db.now()
        Db.insert("countdowns", values(
            ("id", id), ("title", title), ("emoji", emoji), ("color", "accent"), ("kind", kind), ("target_date", targetDate),
            ("target_time", targetTime), ("show_in_widget", showInWidget), ("widget_position", "a0"), ("show_on_calendar", false),
            ("notify", jsonArray(notify)), ("notification_ids", "[]"), ("created_at", now), ("updated_at", now)
        ))
        Live.changed(T.countdowns)
        return id
    }

    public static func update(_ id: String, _ patch: (String, SqlConvertible)...) { update(id, values(patch)) }

    public static func update(_ id: String, _ patch: Values) {
        Db.update("countdowns", patch + values(("updated_at", Db.now())), where: "id = ?", [id])
        Live.changed(T.countdowns)
    }

    public static func softDelete(_ id: String) { update(id, ("deleted_at", Db.now())) }

    public static func restore(_ id: String) { update(id, ("deleted_at", SqlValue.null)) }

    public static func countUpcoming(_ today: DateStr) -> Int {
        Db.first("SELECT count(*) FROM countdowns WHERE deleted_at IS NULL AND archived_at IS NULL AND NOT (kind = 'until' AND target_date < ?)", [today])?.int(0) ?? 0
    }
}

@MainActor
public enum HabitRepo {
    public static func all() -> [Habit] { Db.rows("SELECT * FROM habits WHERE deleted_at IS NULL ORDER BY position, id").map(Habit.init) }

    public static func get(_ id: String) -> Habit? { Db.first("SELECT * FROM habits WHERE id = ?", [id]).map(Habit.init) }

    public static func logs(_ habitId: String) -> [DayLog] {
        Db.rows("SELECT date, count FROM habit_logs WHERE habit_id = ? AND count > 0 ORDER BY date DESC", [habitId]).map { DayLog($0.string(0) ?? "", $0.int(1)) }
    }

    public static func create(_ title: String, kind: String, target: Int, days: Int, startDate: DateStr, cue: String?) {
        let last = Db.first("SELECT position FROM habits WHERE deleted_at IS NULL ORDER BY position DESC")?.string(0)
        let now = Db.now()
        Db.insert("habits", values(
            ("id", Db.uuid()), ("title", title), ("emoji", ""), ("kind", kind), ("target", target), ("days", days), ("cue", cue),
            ("start_date", startDate), ("position", (try? FractionalIndex.between(last, nil)) ?? "a0"), ("created_at", now), ("updated_at", now)
        ))
        Live.changed(T.habits)
    }

    public static func update(_ id: String, _ patch: (String, SqlConvertible)...) {
        Db.update("habits", values(patch) + values(("updated_at", Db.now())), where: "id = ?", [id])
        Live.changed(T.habits)
    }

    public static func softDelete(_ id: String) { update(id, ("deleted_at", Db.now())) }

    public static func restore(_ id: String) { update(id, ("deleted_at", SqlValue.null)) }

    public static func setCount(_ habitId: String, _ date: DateStr, _ count: Int) {
        let now = Db.now()
        let changed = Db.update("habit_logs", values(("count", count), ("updated_at", now)), where: "habit_id = ? AND date = ?", [habitId, date])
        if changed == 0 { Db.insert("habit_logs", values(("habit_id", habitId), ("date", date), ("count", count), ("created_at", now), ("updated_at", now))) }
        Live.changed(T.habitLogs)
    }

    public static func countDue(_ today: DateStr) -> Int {
        Db.first(
            "SELECT count(*) FROM habits h WHERE h.deleted_at IS NULL AND h.archived_at IS NULL AND h.kind = 'build' AND (h.days & ?) != 0 " +
                "AND NOT EXISTS (SELECT 1 FROM habit_logs l WHERE l.habit_id = h.id AND l.date = ? AND l.count >= h.target)",
            [1 << Dates.weekdayOf(today), today]
        )?.int(0) ?? 0
    }

    public static func eraseDeleted(_ deletedBefore: Int64) {
        let gone = Db.rows("SELECT id FROM habits WHERE deleted_at < ? AND title != ''", [deletedBefore]).compactMap { $0.string(0) }
        if gone.isEmpty { return }
        let ph = Db.placeholders(gone.count)
        Db.tx {
            Db.update("habits", values(("title", ""), ("emoji", ""), ("cue", SqlValue.null), ("updated_at", Db.now())), where: "id IN (\(ph))", gone)
            Db.exec("DELETE FROM habit_logs WHERE habit_id IN (\(ph))", gone)
        }
        Db.checkpoint()
    }
}
