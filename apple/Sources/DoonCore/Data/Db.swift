import Foundation
import Observation
import SQLite3

public enum T {
    public static let todos = "todos"
    public static let lists = "lists"
    public static let groups = "list_groups"
    public static let series = "series"
    public static let countdowns = "countdowns"
    public static let habits = "habits"
    public static let habitLogs = "habit_logs"
}

/// Change counters per table. Views read `Live.shared.version(table)` so they re-query after a write.
@MainActor @Observable
public final class Live {
    public static let shared = Live()
    private var versions: [String: Int] = [:]
    @ObservationIgnored private var listeners: [(Set<String>) -> Void] = []

    public func version(_ table: String) -> Int { versions[table, default: 0] }

    public static func changed(_ tables: String...) { changed(Set(tables)) }

    public static func changed(_ tables: Set<String>) {
        for t in tables { shared.versions[t, default: 0] += 1 }
        for l in shared.listeners { l(tables) }
    }

    public static func listen(_ listener: @escaping (Set<String>) -> Void) { shared.listeners.append(listener) }
}

/// A database value bound to or read from SQLite.
public enum SqlValue: Equatable, Sendable {
    case null
    case int(Int64)
    case real(Double)
    case text(String)
}

public protocol SqlConvertible { var sql: SqlValue { get } }
extension String: SqlConvertible { public var sql: SqlValue { .text(self) } }
extension Int: SqlConvertible { public var sql: SqlValue { .int(Int64(self)) } }
extension Int64: SqlConvertible { public var sql: SqlValue { .int(self) } }
extension Double: SqlConvertible { public var sql: SqlValue { .real(self) } }
extension Bool: SqlConvertible { public var sql: SqlValue { .int(self ? 1 : 0) } }
extension SqlValue: SqlConvertible { public var sql: SqlValue { self } }
extension Optional: SqlConvertible where Wrapped: SqlConvertible { public var sql: SqlValue { self?.sql ?? .null } }

public struct Row {
    let columns: [String: Int]
    let values: [SqlValue]

    public subscript(_ i: Int) -> SqlValue { values[i] }

    public func value(_ name: String) -> SqlValue { columns[name].map { values[$0] } ?? .null }
    public func has(_ name: String) -> Bool { columns[name] != nil }
    public func isNull(_ i: Int) -> Bool { values[i] == .null }

    public func strOrNull(_ name: String) -> String? { Row.string(value(name)) }
    public func str(_ name: String) -> String { strOrNull(name) ?? "" }
    public func longOrNull(_ name: String) -> Int64? { Row.long(value(name)) }
    public func long(_ name: String) -> Int64 { longOrNull(name) ?? 0 }
    public func intOrNull(_ name: String) -> Int? { longOrNull(name).map { Int($0) } }
    public func int(_ name: String) -> Int { Int(long(name)) }
    public func bool(_ name: String) -> Bool { long(name) != 0 }

    public func string(_ i: Int) -> String? { Row.string(values[i]) }
    public func long(_ i: Int) -> Int64? { Row.long(values[i]) }
    public func int(_ i: Int) -> Int { Int(Row.long(values[i]) ?? 0) }

    static func string(_ v: SqlValue) -> String? {
        switch v {
        case .null: nil
        case .text(let s): s
        case .int(let i): String(i)
        case .real(let d): String(d)
        }
    }

    static func long(_ v: SqlValue) -> Int64? {
        switch v {
        case .null: nil
        case .int(let i): i
        case .real(let d): Int64(d)
        case .text(let s): Int64(s)
        }
    }
}

public typealias Values = [(String, SqlValue)]

private let SCHEMA_V1 = [
    "CREATE TABLE `countdowns` (`id` text PRIMARY KEY NOT NULL, `title` text NOT NULL, `emoji` text NOT NULL, `color` text NOT NULL, `kind` text NOT NULL, `target_date` text NOT NULL, `target_time` text, `birth_year` integer, `show_in_widget` integer DEFAULT 1 NOT NULL, `widget_position` text NOT NULL, `show_on_calendar` integer DEFAULT 0 NOT NULL, `notify` text NOT NULL, `notification_ids` text NOT NULL, `archived_at` integer, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer)",
    "CREATE TABLE `list_groups` (`id` text PRIMARY KEY NOT NULL, `name` text NOT NULL, `position` text NOT NULL, `collapsed` integer DEFAULT 0 NOT NULL, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer)",
    "CREATE TABLE `lists` (`id` text PRIMARY KEY NOT NULL, `name` text NOT NULL, `emoji` text, `group_id` text NOT NULL, `position` text NOT NULL, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer, FOREIGN KEY (`group_id`) REFERENCES `list_groups`(`id`) ON UPDATE no action ON DELETE no action)",
    "CREATE INDEX `lists_group_position` ON `lists` (`group_id`,`position`)",
    "CREATE TABLE `series` (`id` text PRIMARY KEY NOT NULL, `text` text NOT NULL, `rule` text NOT NULL, `start_date` text NOT NULL, `end_date` text, `highlight` text, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer)",
    "CREATE TABLE `series_exceptions` (`series_id` text NOT NULL, `date` text NOT NULL, `kind` text NOT NULL, PRIMARY KEY(`series_id`, `date`))",
    "CREATE TABLE `todos` (`id` text PRIMARY KEY NOT NULL, `text` text NOT NULL, `is_heading` integer DEFAULT 0 NOT NULL, `list_id` text, `date` text, `position` text NOT NULL, `highlight` text, `completed_at` integer, `series_id` text, `series_date` text, `rollover_count` integer DEFAULT 0 NOT NULL, `remind_at` integer, `notification_id` text, `collapsed` integer DEFAULT 0 NOT NULL, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer, FOREIGN KEY (`list_id`) REFERENCES `lists`(`id`) ON UPDATE no action ON DELETE no action, CONSTRAINT \"todos_one_home\" CHECK((\"todos\".\"date\" IS NULL) <> (\"todos\".\"list_id\" IS NULL)))",
    "CREATE INDEX `todos_date_position` ON `todos` (`date`,`position`)",
    "CREATE INDEX `todos_list_position` ON `todos` (`list_id`,`position`)",
    "CREATE UNIQUE INDEX `todos_series_instance` ON `todos` (`series_id`,`series_date`)",
]

private let SCHEMA_V2 = [
    "CREATE TABLE `habit_logs` (`habit_id` text NOT NULL, `date` text NOT NULL, `count` integer NOT NULL, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, PRIMARY KEY(`habit_id`, `date`))",
    "CREATE TABLE `habits` (`id` text PRIMARY KEY NOT NULL, `title` text NOT NULL, `emoji` text NOT NULL, `kind` text NOT NULL, `target` integer DEFAULT 1 NOT NULL, `days` integer DEFAULT 127 NOT NULL, `start_date` text NOT NULL, `position` text NOT NULL, `archived_at` integer, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer)",
]

private let SCHEMA_V3 = ["ALTER TABLE `series` ADD `description` text", "ALTER TABLE `todos` ADD `description` text"]
private let SCHEMA_V4 = ["UPDATE `todos` SET `is_heading` = 0, `collapsed` = 0 WHERE `is_heading` = 1"]
private let SCHEMA_V5 = ["ALTER TABLE `habits` ADD `cue` text"]

/// The same schema and migrations as the Kotlin apps (`Db.kt`, `DesktopDb.kt`). Migrations are additive only.
private let MIGRATIONS = [SCHEMA_V1, SCHEMA_V2, SCHEMA_V3, SCHEMA_V4, SCHEMA_V5, SyncRepo.schema]
private let VERSION = 6

public enum DbError: Error { case sqlite(String) }

/// The on-device SQLite database. Used only from the main actor.
public enum Db {
    nonisolated(unsafe) private static var conn: OpaquePointer?
    nonisolated(unsafe) private static var depth = 0
    nonisolated(unsafe) private static var statements: [String: OpaquePointer] = [:]
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public static func dataDir() -> URL {
        let dir: URL
        if let custom = ProcessInfo.processInfo.environment["DOON_DATA_DIR"] {
            dir = URL(fileURLWithPath: custom)
        } else {
            dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Doon")
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Opens the database and runs pending migrations. Never deletes data: a failed open or migration throws.
    public static func open(path: String? = nil) throws {
        let file = path ?? dataDir().appendingPathComponent("doon.db").path
        guard sqlite3_open_v2(file, &conn, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            throw DbError.sqlite("open")
        }
        for pragma in ["PRAGMA foreign_keys = ON", "PRAGMA journal_mode = WAL", "PRAGMA synchronous = NORMAL", "PRAGMA secure_delete = ON"] {
            _ = try? query(pragma)
        }
        let from = try one("PRAGMA user_version").map { $0.int(0) } ?? 0
        if from < VERSION {
            try tx {
                for level in from..<VERSION {
                    for sql in MIGRATIONS[level] { try execRaw(sql) }
                }
                try execRaw("PRAGMA user_version = \(VERSION)")
            }
        }
    }

    public static func close() {
        for (_, st) in statements { sqlite3_finalize(st) }
        statements.removeAll()
        sqlite3_close_v2(conn)
        conn = nil
    }

    public static func uuid() -> String { UUID().uuidString.lowercased() }

    public static func now() -> Int64 { Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)) }

    private static var message: String { conn.map { String(cString: sqlite3_errmsg($0)) } ?? "closed" }

    static func execRaw(_ sql: String) throws {
        guard sqlite3_exec(conn, sql, nil, nil, nil) == SQLITE_OK else { throw DbError.sqlite(message) }
    }

    @discardableResult
    public static func tx<R>(_ block: () throws -> R) rethrows -> R {
        if depth > 0 { return try block() }
        try? execRaw("BEGIN IMMEDIATE")
        depth += 1
        do {
            let result = try block()
            depth -= 1
            try? execRaw("COMMIT")
            return result
        } catch {
            depth -= 1
            try? execRaw("ROLLBACK")
            throw error
        }
    }

    private static func prepare(_ sql: String) throws -> OpaquePointer {
        if let st = statements[sql] {
            sqlite3_reset(st)
            sqlite3_clear_bindings(st)
            return st
        }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(conn, sql, -1, &st, nil) == SQLITE_OK, let st else { throw DbError.sqlite(message) }
        statements[sql] = st
        return st
    }

    private static func bind(_ st: OpaquePointer, _ args: [SqlConvertible]) {
        for (i, a) in args.enumerated() {
            let idx = Int32(i + 1)
            switch a.sql {
            case .null: sqlite3_bind_null(st, idx)
            case .int(let v): sqlite3_bind_int64(st, idx, v)
            case .real(let v): sqlite3_bind_double(st, idx, v)
            case .text(let v): sqlite3_bind_text(st, idx, v, -1, transient)
            }
        }
    }

    private static func read(_ st: OpaquePointer, _ i: Int32) -> SqlValue {
        switch sqlite3_column_type(st, i) {
        case SQLITE_NULL: .null
        case SQLITE_INTEGER: .int(sqlite3_column_int64(st, i))
        case SQLITE_FLOAT: .real(sqlite3_column_double(st, i))
        default: .text(String(cString: sqlite3_column_text(st, i)))
        }
    }

    @discardableResult
    public static func query(_ sql: String, _ args: [SqlConvertible] = []) throws -> [Row] {
        let st = try prepare(sql)
        defer { sqlite3_reset(st) }
        bind(st, args)
        let n = sqlite3_column_count(st)
        var columns: [String: Int] = [:]
        for i in 0..<n where columns[String(cString: sqlite3_column_name(st, i))] == nil {
            columns[String(cString: sqlite3_column_name(st, i))] = Int(i)
        }
        var rows: [Row] = []
        while true {
            let rc = sqlite3_step(st)
            if rc == SQLITE_ROW {
                rows.append(Row(columns: columns, values: (0..<n).map { read(st, $0) }))
            } else if rc == SQLITE_DONE {
                break
            } else {
                throw DbError.sqlite(message)
            }
        }
        return rows
    }

    public static func rows(_ sql: String, _ args: [SqlConvertible] = []) -> [Row] { (try? query(sql, args)) ?? [] }

    public static func one(_ sql: String, _ args: [SqlConvertible] = []) throws -> Row? {
        try query(sql.hasPrefix("PRAGMA") ? sql : sql + " LIMIT 1", args).first
    }

    public static func first(_ sql: String, _ args: [SqlConvertible] = []) -> Row? { (try? one(sql, args)) ?? nil }

    @discardableResult
    public static func exec(_ sql: String, _ args: [SqlConvertible] = []) -> Int {
        guard (try? query(sql, args)) != nil else { return 0 }
        return Int(sqlite3_changes(conn))
    }

    @discardableResult
    public static func update(_ table: String, _ values: Values, where clause: String, _ args: [SqlConvertible]) -> Int {
        let sql = "UPDATE `\(table)` SET " + values.map { "`\($0.0)` = ?" }.joined(separator: ", ") + " WHERE \(clause)"
        return exec(sql, values.map(\.1) + args)
    }

    @discardableResult
    public static func insert(_ table: String, _ values: Values, ignoreConflict: Bool = false) -> Int {
        let verb = ignoreConflict ? "INSERT OR IGNORE" : "INSERT"
        let sql = "\(verb) INTO `\(table)` (" + values.map { "`\($0.0)`" }.joined(separator: ", ") + ") VALUES (" + values.map { _ in "?" }.joined(separator: ", ") + ")"
        return exec(sql, values.map(\.1))
    }

    public static func checkpoint() { _ = try? query("PRAGMA wal_checkpoint(TRUNCATE)") }

    public static func placeholders(_ n: Int) -> String { Array(repeating: "?", count: n).joined(separator: ",") }

    public static func likeArg(_ term: String) -> String {
        "%" + term.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_") + "%"
    }
}

public func values(_ pairs: (String, SqlConvertible)...) -> Values { pairs.map { ($0.0, $0.1.sql) } }
public func values(_ pairs: [(String, SqlConvertible)]) -> Values { pairs.map { ($0.0, $0.1.sql) } }
