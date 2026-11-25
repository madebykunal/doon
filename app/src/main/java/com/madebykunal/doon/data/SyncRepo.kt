package com.madebykunal.doon.data

import org.json.JSONObject

class SyncTable(val name: String, val live: String?, val keys: List<String>, val text: List<String>, val ints: List<String>) {
    val cols = text + ints
    val keyExpr = keys.joinToString(" || '|' || ") { "NEW.`$it`" }
}

class Outgoing(val table: String, val key: String, val changedAt: Long, val row: JSONObject?)

class Incoming(val table: String, val key: String, val modified: Long, val row: JSONObject)

object SyncRepo {
    private val TABLES = listOf(
        SyncTable("list_groups", T.GROUPS, listOf("id"), listOf("name", "position"), listOf("collapsed", "created_at", "updated_at", "deleted_at")),
        SyncTable("lists", T.LISTS, listOf("id"), listOf("name", "emoji", "group_id", "position"), listOf("created_at", "updated_at", "deleted_at")),
        SyncTable(
            "series", T.SERIES, listOf("id"),
            listOf("text", "rule", "start_date", "end_date", "highlight", "description"),
            listOf("created_at", "updated_at", "deleted_at"),
        ),
        SyncTable(
            "todos", T.TODOS, listOf("id"),
            listOf("text", "list_id", "date", "position", "highlight", "series_id", "series_date", "description"),
            listOf("is_heading", "completed_at", "rollover_count", "remind_at", "collapsed", "created_at", "updated_at", "deleted_at"),
        ),
        SyncTable("series_exceptions", T.SERIES, listOf("series_id", "date"), listOf("kind"), emptyList()),
        SyncTable(
            "countdowns", T.COUNTDOWNS, listOf("id"),
            listOf("title", "emoji", "color", "kind", "target_date", "target_time", "widget_position", "notify"),
            listOf("birth_year", "show_in_widget", "show_on_calendar", "archived_at", "created_at", "updated_at", "deleted_at"),
        ),
        SyncTable(
            "habits", T.HABITS, listOf("id"),
            listOf("title", "emoji", "kind", "start_date", "position", "cue"),
            listOf("target", "days", "archived_at", "created_at", "updated_at", "deleted_at"),
        ),
        SyncTable("habit_logs", T.HABIT_LOGS, listOf("habit_id", "date"), emptyList(), listOf("count", "created_at", "updated_at")),
    )
    private val BY_NAME = TABLES.associateBy { it.name }
    private val ORDER = TABLES.mapIndexed { i, t -> t.name to i }.toMap()
    private val INSERT_DEFAULTS = mapOf("countdowns" to listOf("notification_ids" to "[]"))
    private const val NOW_MS = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)"
    private val SEED_GROUPS = setOf("My lists", "Planning")
    private val SEED_LISTS = setOf("Brain dump", "This week", "Next week", "This month", "Next month", "Someday soon")

    val SCHEMA: List<String> = listOf(
        "CREATE TABLE `sync_outbox` (`tbl` text NOT NULL, `key` text NOT NULL, `changed_at` integer NOT NULL, PRIMARY KEY(`tbl`, `key`))",
        "CREATE TABLE `sync_seen` (`tbl` text NOT NULL, `key` text NOT NULL, `modified` integer NOT NULL, PRIMARY KEY(`tbl`, `key`))",
    ) + TABLES.flatMap { t ->
        val record = "INSERT OR REPLACE INTO sync_outbox (tbl, key, changed_at) VALUES ('${t.name}', ${t.keyExpr}, $NOW_MS);"
        listOf(
            "CREATE TRIGGER `sync_${t.name}_insert` AFTER INSERT ON `${t.name}` BEGIN $record END",
            "CREATE TRIGGER `sync_${t.name}_update` AFTER UPDATE OF ${(t.keys + t.cols).joinToString(", ") { "`$it`" }} ON `${t.name}` BEGIN $record END",
        )
    }

    private fun where(t: SyncTable) = t.keys.joinToString(" AND ") { "`$it` = ?" }

    private fun keyArgs(key: String) = key.split("|")

    fun pending(limit: Int): List<Outgoing> {
        val rows = Db.query("SELECT tbl, key, changed_at FROM sync_outbox ORDER BY changed_at LIMIT $limit") {
            Triple(it.getString(0), it.getString(1), it.getLong(2))
        }
        return rows.map { (table, key, changedAt) -> Outgoing(table, key, changedAt, BY_NAME[table]?.let { read(it, key) }) }
            .sortedBy { ORDER[it.table] ?: Int.MAX_VALUE }
    }

    private fun read(t: SyncTable, key: String): JSONObject? =
        Db.one("SELECT ${(t.keys + t.cols).joinToString(", ") { "`$it`" }} FROM `${t.name}` WHERE ${where(t)}", keyArgs(key)) { c ->
            JSONObject().apply {
                (t.keys + t.text).forEachIndexed { i, col -> put(col, if (c.isNull(i)) JSONObject.NULL else c.getString(i)) }
                t.ints.forEachIndexed { j, col ->
                    val i = t.keys.size + t.text.size + j
                    put(col, if (c.isNull(i)) JSONObject.NULL else c.getLong(i))
                }
            }
        }

    fun markPushed(sent: List<Outgoing>) {
        if (sent.isEmpty()) return
        Db.tx {
            sent.forEach { o ->
                Db.exec("DELETE FROM sync_outbox WHERE tbl = ? AND key = ? AND changed_at = ?", listOf(o.table, o.key, o.changedAt))
                if (o.row != null) Db.exec("INSERT OR REPLACE INTO sync_seen (tbl, key, modified) VALUES (?, ?, ?)", listOf(o.table, o.key, o.changedAt))
            }
        }
    }

    fun apply(incoming: List<Incoming>): Set<String> {
        if (incoming.isEmpty()) return emptySet()
        val changed = HashSet<String>()
        Db.exec("PRAGMA foreign_keys = OFF")
        try {
            Db.tx {
                for (item in incoming.sortedBy { ORDER[it.table] ?: Int.MAX_VALUE }) {
                    val t = BY_NAME[item.table] ?: continue
                    val seen = Db.one("SELECT modified FROM sync_seen WHERE tbl = ? AND key = ?", listOf(t.name, item.key)) { it.getLong(0) }
                    if (seen != null && item.modified <= seen) continue
                    val waiting = Db.one("SELECT changed_at FROM sync_outbox WHERE tbl = ? AND key = ?", listOf(t.name, item.key)) { it.getLong(0) }
                    if (waiting != null && waiting > item.modified) continue
                    if (runCatching { write(t, item.key, item.row) }.getOrDefault(false)) t.live?.let(changed::add)
                    Db.exec("DELETE FROM sync_outbox WHERE tbl = ? AND key = ?", listOf(t.name, item.key))
                    Db.exec("INSERT OR REPLACE INTO sync_seen (tbl, key, modified) VALUES (?, ?, ?)", listOf(t.name, item.key, item.modified))
                }
            }
        } finally {
            Db.exec("PRAGMA foreign_keys = ON")
        }
        return changed
    }

    private fun write(t: SyncTable, key: String, row: JSONObject): Boolean {
        val keys = keyArgs(key)
        if (keys.size != t.keys.size) return false
        if (t.name == "todos" && !settleSeriesTwin(key, row)) return false
        val pairs = t.cols.map { col ->
            col to when {
                !row.has(col) || row.isNull(col) -> null
                col in t.ints -> row.getLong(col)
                else -> row.getString(col)
            }
        }
        if (Db.update(t.name, values(*pairs.toTypedArray()), where(t), keys) > 0) return true
        val all = t.keys.zip(keys) + pairs + INSERT_DEFAULTS[t.name].orEmpty()
        Db.insert(t.name, values(*all.toTypedArray()), ignoreConflict = true)
        return true
    }

    private fun settleSeriesTwin(id: String, row: JSONObject): Boolean {
        if (row.isNull("series_id") || row.isNull("series_date")) return true
        val twin = Db.one(
            "SELECT id FROM todos WHERE series_id = ? AND series_date = ? AND id != ?",
            listOf(row.getString("series_id"), row.getString("series_date"), id),
        ) { it.getString(0) } ?: return true
        if (twin < id) return false
        Db.exec("DELETE FROM todos WHERE id = ?", listOf(twin))
        Db.exec("DELETE FROM sync_outbox WHERE tbl = 'todos' AND key = ?", listOf(twin))
        return true
    }

    fun enqueueAll() {
        Db.tx {
            TABLES.forEach { t ->
                val key = t.keys.joinToString(" || '|' || ") { "`$it`" }
                val stamp = if ("updated_at" in t.ints) "updated_at" else "0"
                Db.exec("INSERT OR IGNORE INTO sync_outbox (tbl, key, changed_at) SELECT '${t.name}', $key, $stamp FROM `${t.name}`")
            }
        }
    }

    fun dropUntouchedSeeds() {
        Db.tx {
            val lists = Db.query(
                "SELECT l.id, l.name FROM lists l WHERE l.deleted_at IS NULL AND l.created_at = l.updated_at AND NOT EXISTS (SELECT 1 FROM todos t WHERE t.list_id = l.id)",
            ) { it.getString(0) to it.getString(1) }.filter { it.second in SEED_LISTS }.map { it.first }
            lists.forEach { id ->
                Db.exec("DELETE FROM lists WHERE id = ?", listOf(id))
                Db.exec("DELETE FROM sync_outbox WHERE tbl = 'lists' AND key = ?", listOf(id))
            }
            val groups = Db.query(
                "SELECT g.id, g.name FROM list_groups g WHERE g.deleted_at IS NULL AND g.created_at = g.updated_at AND NOT EXISTS (SELECT 1 FROM lists l WHERE l.group_id = g.id)",
            ) { it.getString(0) to it.getString(1) }.filter { it.second in SEED_GROUPS }.map { it.first }
            groups.forEach { id ->
                Db.exec("DELETE FROM list_groups WHERE id = ?", listOf(id))
                Db.exec("DELETE FROM sync_outbox WHERE tbl = 'list_groups' AND key = ?", listOf(id))
            }
        }
        Live.changed(T.GROUPS, T.LISTS)
    }

    fun forgetSeen() {
        Db.exec("DELETE FROM sync_seen")
    }
}
