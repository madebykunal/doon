import Foundation

struct SyncTable {
    let name: String
    let live: String?
    let keys: [String]
    let text: [String]
    let ints: [String]
    var cols: [String] { text + ints }
    var keyExpr: String { keys.map { "NEW.`\($0)`" }.joined(separator: " || '|' || ") }
}

/// A JSON row as sent in sync records: column name to String, Int64 or NSNull.
public typealias JsonRow = [String: Any]

public struct Outgoing: @unchecked Sendable {
    public let table: String
    public let key: String
    public let changedAt: Int64
    public let row: JsonRow?
}

public struct Incoming: @unchecked Sendable {
    public let table: String
    public let key: String
    public let modified: Int64
    public let row: JsonRow

    public init(table: String, key: String, modified: Int64, row: JsonRow) {
        self.table = table
        self.key = key
        self.modified = modified
        self.row = row
    }
}

/// The sync outbox, triggers and applying remote rows; the same tables and record shape as the Kotlin `SyncRepo`.
public enum SyncRepo {
    static let tables: [SyncTable] = [
        SyncTable(name: "list_groups", live: T.groups, keys: ["id"], text: ["name", "position"], ints: ["collapsed", "created_at", "updated_at", "deleted_at"]),
        SyncTable(name: "lists", live: T.lists, keys: ["id"], text: ["name", "emoji", "group_id", "position"], ints: ["created_at", "updated_at", "deleted_at"]),
        SyncTable(name: "series", live: T.series, keys: ["id"], text: ["text", "rule", "start_date", "end_date", "highlight", "description"], ints: ["created_at", "updated_at", "deleted_at"]),
        SyncTable(
            name: "todos", live: T.todos, keys: ["id"],
            text: ["text", "list_id", "date", "position", "highlight", "series_id", "series_date", "description"],
            ints: ["is_heading", "completed_at", "rollover_count", "remind_at", "collapsed", "created_at", "updated_at", "deleted_at"]
        ),
        SyncTable(name: "series_exceptions", live: T.series, keys: ["series_id", "date"], text: ["kind"], ints: []),
        SyncTable(
            name: "countdowns", live: T.countdowns, keys: ["id"],
            text: ["title", "emoji", "color", "kind", "target_date", "target_time", "widget_position", "notify"],
            ints: ["birth_year", "show_in_widget", "show_on_calendar", "archived_at", "created_at", "updated_at", "deleted_at"]
        ),
        SyncTable(name: "habits", live: T.habits, keys: ["id"], text: ["title", "emoji", "kind", "start_date", "position", "cue"], ints: ["target", "days", "archived_at", "created_at", "updated_at", "deleted_at"]),
        SyncTable(name: "habit_logs", live: T.habitLogs, keys: ["habit_id", "date"], text: [], ints: ["count", "created_at", "updated_at"]),
    ]
    private static let byName = Dictionary(uniqueKeysWithValues: tables.map { ($0.name, $0) })
    private static let order = Dictionary(uniqueKeysWithValues: tables.enumerated().map { ($1.name, $0) })
    private static let insertDefaults: [String: Values] = ["countdowns": values(("notification_ids", "[]"))]
    private static let nowMs = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)"
    private static let seedGroups: Set<String> = ["My lists", "Planning"]
    private static let seedLists: Set<String> = ["Brain dump", "This week", "Next week", "This month", "Next month", "Someday soon"]

    static let schema: [String] = [
        "CREATE TABLE `sync_outbox` (`tbl` text NOT NULL, `key` text NOT NULL, `changed_at` integer NOT NULL, PRIMARY KEY(`tbl`, `key`))",
        "CREATE TABLE `sync_seen` (`tbl` text NOT NULL, `key` text NOT NULL, `modified` integer NOT NULL, PRIMARY KEY(`tbl`, `key`))",
    ] + tables.flatMap { t -> [String] in
        let record = "INSERT OR REPLACE INTO sync_outbox (tbl, key, changed_at) VALUES ('\(t.name)', \(t.keyExpr), \(nowMs));"
        return [
            "CREATE TRIGGER `sync_\(t.name)_insert` AFTER INSERT ON `\(t.name)` BEGIN \(record) END",
            "CREATE TRIGGER `sync_\(t.name)_update` AFTER UPDATE OF \((t.keys + t.cols).map { "`\($0)`" }.joined(separator: ", ")) ON `\(t.name)` BEGIN \(record) END",
        ]
    }

    private static func whereKeys(_ t: SyncTable) -> String { t.keys.map { "`\($0)` = ?" }.joined(separator: " AND ") }

    private static func keyArgs(_ key: String) -> [String] { key.components(separatedBy: "|") }

    public static func pending(_ limit: Int) -> [Outgoing] {
        Db.rows("SELECT tbl, key, changed_at FROM sync_outbox ORDER BY changed_at LIMIT \(limit)")
            .map { r -> Outgoing in
                let table = r.string(0) ?? "", key = r.string(1) ?? ""
                return Outgoing(table: table, key: key, changedAt: r.long(2) ?? 0, row: byName[table].flatMap { read($0, key) })
            }
            .enumerated()
            .sorted { (order[$0.element.table] ?? .max, $0.offset) < (order[$1.element.table] ?? .max, $1.offset) }
            .map(\.element)
    }

    private static func read(_ t: SyncTable, _ key: String) -> JsonRow? {
        let cols = t.keys + t.cols
        guard let c = Db.first("SELECT \(cols.map { "`\($0)`" }.joined(separator: ", ")) FROM `\(t.name)` WHERE \(whereKeys(t))", keyArgs(key)) else { return nil }
        var o: JsonRow = [:]
        for (i, col) in (t.keys + t.text).enumerated() { o[col] = c.string(i) ?? NSNull() }
        for (j, col) in t.ints.enumerated() {
            let i = t.keys.count + t.text.count + j
            o[col] = c.long(i).map { NSNumber(value: $0) } ?? NSNull()
        }
        return o
    }

    public static func markPushed(_ sent: [Outgoing]) {
        if sent.isEmpty { return }
        Db.tx {
            for o in sent {
                Db.exec("DELETE FROM sync_outbox WHERE tbl = ? AND key = ? AND changed_at = ?", [o.table, o.key, o.changedAt])
                if o.row != nil { Db.exec("INSERT OR REPLACE INTO sync_seen (tbl, key, modified) VALUES (?, ?, ?)", [o.table, o.key, o.changedAt]) }
            }
        }
    }

    public static func apply(_ incoming: [Incoming]) -> Set<String> {
        if incoming.isEmpty { return [] }
        var changed = Set<String>()
        Db.exec("PRAGMA foreign_keys = OFF")
        defer { Db.exec("PRAGMA foreign_keys = ON") }
        Db.tx {
            let sorted = incoming.enumerated().sorted { (order[$0.element.table] ?? .max, $0.offset) < (order[$1.element.table] ?? .max, $1.offset) }.map(\.element)
            for item in sorted {
                guard let t = byName[item.table] else { continue }
                if let seen = Db.first("SELECT modified FROM sync_seen WHERE tbl = ? AND key = ?", [t.name, item.key])?.long(0), item.modified <= seen { continue }
                if let waiting = Db.first("SELECT changed_at FROM sync_outbox WHERE tbl = ? AND key = ?", [t.name, item.key])?.long(0), waiting > item.modified { continue }
                if write(t, item.key, item.row), let live = t.live { changed.insert(live) }
                Db.exec("DELETE FROM sync_outbox WHERE tbl = ? AND key = ?", [t.name, item.key])
                Db.exec("INSERT OR REPLACE INTO sync_seen (tbl, key, modified) VALUES (?, ?, ?)", [t.name, item.key, item.modified])
            }
        }
        return changed
    }

    private static func isNull(_ v: Any?) -> Bool { v == nil || v is NSNull }

    private static func write(_ t: SyncTable, _ key: String, _ row: JsonRow) -> Bool {
        let keys = keyArgs(key)
        if keys.count != t.keys.count { return false }
        if t.name == "todos" && !settleSeriesTwin(key, row) { return false }
        let pairs: Values = t.cols.map { col in
            let v = row[col]
            if isNull(v) { return (col, .null) }
            if t.ints.contains(col) {
                if let n = v as? NSNumber { return (col, .int(n.int64Value)) }
                if let s = v as? String, let n = Int64(s) { return (col, .int(n)) }
                return (col, .null)
            }
            if let s = v as? String { return (col, .text(s)) }
            return (col, .text("\(v!)"))
        }
        if Db.update(t.name, pairs, where: whereKeys(t), keys) > 0 { return true }
        let all: Values = zip(t.keys, keys).map { ($0, .text($1)) } + pairs + (insertDefaults[t.name] ?? [])
        Db.insert(t.name, all, ignoreConflict: true)
        return true
    }

    private static func settleSeriesTwin(_ id: String, _ row: JsonRow) -> Bool {
        guard let seriesId = row["series_id"] as? String, let seriesDate = row["series_date"] as? String else { return true }
        guard let twin = Db.first("SELECT id FROM todos WHERE series_id = ? AND series_date = ? AND id != ?", [seriesId, seriesDate, id])?.string(0) else { return true }
        if twin < id { return false }
        Db.exec("DELETE FROM todos WHERE id = ?", [twin])
        Db.exec("DELETE FROM sync_outbox WHERE tbl = 'todos' AND key = ?", [twin])
        return true
    }

    public static func enqueueAll() {
        Db.tx {
            for t in tables {
                let key = t.keys.map { "`\($0)`" }.joined(separator: " || '|' || ")
                let stamp = t.ints.contains("updated_at") ? "updated_at" : "0"
                Db.exec("INSERT OR IGNORE INTO sync_outbox (tbl, key, changed_at) SELECT '\(t.name)', \(key), \(stamp) FROM `\(t.name)`")
            }
        }
    }

    @MainActor
    public static func dropUntouchedSeeds() {
        Db.tx {
            let lists = Db.rows("SELECT l.id, l.name FROM lists l WHERE l.deleted_at IS NULL AND l.created_at = l.updated_at AND NOT EXISTS (SELECT 1 FROM todos t WHERE t.list_id = l.id)")
                .filter { seedLists.contains($0.string(1) ?? "") }.compactMap { $0.string(0) }
            for id in lists {
                Db.exec("DELETE FROM lists WHERE id = ?", [id])
                Db.exec("DELETE FROM sync_outbox WHERE tbl = 'lists' AND key = ?", [id])
            }
            let groups = Db.rows("SELECT g.id, g.name FROM list_groups g WHERE g.deleted_at IS NULL AND g.created_at = g.updated_at AND NOT EXISTS (SELECT 1 FROM lists l WHERE l.group_id = g.id)")
                .filter { seedGroups.contains($0.string(1) ?? "") }.compactMap { $0.string(0) }
            for id in groups {
                Db.exec("DELETE FROM list_groups WHERE id = ?", [id])
                Db.exec("DELETE FROM sync_outbox WHERE tbl = 'list_groups' AND key = ?", [id])
            }
        }
        Live.changed(T.groups, T.lists)
    }

    public static func forgetSeen() { Db.exec("DELETE FROM sync_seen") }
}
