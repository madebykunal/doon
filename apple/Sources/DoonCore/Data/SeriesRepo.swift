import CryptoKit
import Foundation

/// Same as Java's `UUID.nameUUIDFromBytes`: an MD5-based version 3 UUID, so every device names a series instance identically.
public func nameUUID(_ name: String) -> String {
    var b = Array(Insecure.MD5.hash(data: Data(name.utf8)))
    b[6] = (b[6] & 0x0f) | 0x30
    b[8] = (b[8] & 0x3f) | 0x80
    let h = b.map { String(format: "%02x", $0) }.joined()
    let c = Array(h)
    return "\(String(c[0..<8]))-\(String(c[8..<12]))-\(String(c[12..<16]))-\(String(c[16..<20]))-\(String(c[20..<32]))"
}

@MainActor
public enum SeriesRepo {
    public static func all() -> [Series] {
        Db.rows("SELECT * FROM series WHERE deleted_at IS NULL ORDER BY text").compactMap(Series.from)
    }

    public static func get(_ id: String) -> Series? { Db.first("SELECT * FROM series WHERE id = ?", [id]).flatMap(Series.from) }

    @discardableResult
    public static func create(_ text: String, _ rule: RepeatRule, _ startDate: DateStr, highlight: String? = nil, description: String? = nil) -> Series {
        let id = Db.uuid()
        let now = Db.now()
        Db.insert("series", values(
            ("id", id), ("text", text), ("description", description), ("rule", rule.toJson()), ("start_date", startDate),
            ("highlight", highlight), ("created_at", now), ("updated_at", now)
        ))
        Live.changed(T.series)
        return Series(id: id, text: text, description: description, rule: rule, startDate: startDate, endDate: nil, highlight: highlight)
    }

    public static func materialize(_ from: DateStr, _ to: DateStr) {
        let due = all().flatMap { item in Recurrence.expand(item.rule, start: item.startDate, end: item.endDate, from: from, to: to).map { (item, $0) } }
        if due.isEmpty { return }
        var ids: [String] = []
        for (item, _) in due where !ids.contains(item.id) { ids.append(item.id) }
        let ph = Db.placeholders(ids.count)
        let args: [SqlConvertible] = ids + [from, to]
        var settled = Set<String>()
        for r in Db.rows("SELECT series_id, series_date FROM todos WHERE series_id IN (\(ph)) AND series_date BETWEEN ? AND ?", args) {
            settled.insert("\(r.string(0) ?? "")|\(r.string(1) ?? "")")
        }
        for r in Db.rows("SELECT series_id, date FROM series_exceptions WHERE series_id IN (\(ph)) AND date BETWEEN ? AND ?", args) {
            settled.insert("\(r.string(0) ?? "")|\(r.string(1) ?? "")")
        }
        let missing = due.filter { !settled.contains("\($0.0.id)|\($0.1)") }
        if missing.isEmpty { return }
        Db.tx {
            for (item, date) in missing {
                let now = Db.now()
                Db.insert("todos", values(
                    ("id", nameUUID("\(item.id)|\(date)")), ("text", item.text), ("description", item.description), ("date", date),
                    ("position", (try? FractionalIndex.between(TodoRepo.lastPosition(.day(date)), nil)) ?? "a0"),
                    ("highlight", item.highlight), ("series_id", item.id), ("series_date", date), ("created_at", now), ("updated_at", now)
                ), ignoreConflict: true)
            }
        }
        Live.changed(T.todos)
    }

    private static func setException(_ seriesId: String, _ date: DateStr, _ kind: String) {
        Db.exec("INSERT OR REPLACE INTO series_exceptions (series_id, date, kind) VALUES (?, ?, ?)", [seriesId, date, kind])
    }

    public static func detachInstance(_ seriesId: String, _ date: DateStr) { setException(seriesId, date, "detached") }

    public static func skipInstance(_ todoId: String, _ seriesId: String, _ date: DateStr) {
        Db.tx {
            let now = Db.now()
            Db.update("todos", values(("deleted_at", now), ("updated_at", now)), where: "id = ?", [todoId])
            setException(seriesId, date, "skip")
        }
        Live.changed(T.todos)
    }

    private static func followingInstanceIds(_ seriesId: String, _ date: DateStr) -> [String] {
        let excepted = Set(Db.rows("SELECT date FROM series_exceptions WHERE series_id = ?", [seriesId]).compactMap { $0.string(0) })
        return Db.rows("SELECT id, series_date FROM todos WHERE series_id = ? AND series_date >= ? AND completed_at IS NULL AND deleted_at IS NULL", [seriesId, date])
            .filter { !excepted.contains($0.string(1) ?? "") }
            .compactMap { $0.string(0) }
    }

    private static func updateIds(_ ids: [String], _ patch: Values) {
        if ids.isEmpty { return }
        Db.update("todos", patch, where: "id IN (\(Db.placeholders(ids.count)))", ids)
    }

    public static func updateText(_ seriesId: String, from fromDate: DateStr, _ patch: (String, SqlConvertible)...) {
        let ids = followingInstanceIds(seriesId, fromDate)
        let change = values(patch) + values(("updated_at", Db.now()))
        Db.tx {
            Db.update("series", change, where: "id = ?", [seriesId])
            updateIds(ids, change)
        }
        Live.changed(T.series, T.todos)
    }

    public static func changeRule(_ seriesId: String, from fromDate: DateStr, _ rule: RepeatRule) {
        guard let current = get(seriesId) else { return }
        let ids = followingInstanceIds(seriesId, fromDate)
        Db.tx {
            let now = Db.now()
            Db.update("series", values(("end_date", Dates.addDays(fromDate, -1)), ("updated_at", now)), where: "id = ?", [seriesId])
            updateIds(ids, values(("deleted_at", now), ("updated_at", now)))
            Db.insert("series", values(
                ("id", Db.uuid()), ("text", current.text), ("description", current.description), ("rule", rule.toJson()),
                ("start_date", fromDate), ("end_date", current.endDate), ("highlight", current.highlight), ("created_at", now), ("updated_at", now)
            ))
        }
        Live.changed(T.series, T.todos)
    }

    public static func delete(_ seriesId: String, from fromDate: DateStr) {
        let ids = followingInstanceIds(seriesId, fromDate)
        Db.tx {
            let now = Db.now()
            Db.update("series", values(("deleted_at", now), ("updated_at", now)), where: "id = ?", [seriesId])
            updateIds(ids, values(("deleted_at", now), ("updated_at", now)))
        }
        Live.changed(T.series, T.todos)
    }
}
