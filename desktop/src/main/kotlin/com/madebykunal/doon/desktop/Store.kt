package com.madebykunal.doon.desktop

import androidx.compose.runtime.MutableIntState
import androidx.compose.runtime.mutableIntStateOf
import com.madebykunal.doon.lib.DateStr
import com.madebykunal.doon.lib.FractionalIndex
import java.io.File
import java.sql.Connection
import java.sql.DriverManager
import java.sql.PreparedStatement
import java.sql.ResultSet
import java.util.UUID
import java.util.prefs.Preferences

private val SCHEMA_V1 = listOf(
    """CREATE TABLE `countdowns` (`id` text PRIMARY KEY NOT NULL, `title` text NOT NULL, `emoji` text NOT NULL, `color` text NOT NULL, `kind` text NOT NULL, `target_date` text NOT NULL, `target_time` text, `birth_year` integer, `show_in_widget` integer DEFAULT 1 NOT NULL, `widget_position` text NOT NULL, `show_on_calendar` integer DEFAULT 0 NOT NULL, `notify` text NOT NULL, `notification_ids` text NOT NULL, `archived_at` integer, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer)""",
    """CREATE TABLE `list_groups` (`id` text PRIMARY KEY NOT NULL, `name` text NOT NULL, `position` text NOT NULL, `collapsed` integer DEFAULT 0 NOT NULL, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer)""",
    """CREATE TABLE `lists` (`id` text PRIMARY KEY NOT NULL, `name` text NOT NULL, `emoji` text, `group_id` text NOT NULL, `position` text NOT NULL, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer, FOREIGN KEY (`group_id`) REFERENCES `list_groups`(`id`) ON UPDATE no action ON DELETE no action)""",
    "CREATE INDEX `lists_group_position` ON `lists` (`group_id`,`position`)",
    """CREATE TABLE `series` (`id` text PRIMARY KEY NOT NULL, `text` text NOT NULL, `rule` text NOT NULL, `start_date` text NOT NULL, `end_date` text, `highlight` text, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer)""",
    """CREATE TABLE `series_exceptions` (`series_id` text NOT NULL, `date` text NOT NULL, `kind` text NOT NULL, PRIMARY KEY(`series_id`, `date`))""",
    """CREATE TABLE `todos` (`id` text PRIMARY KEY NOT NULL, `text` text NOT NULL, `is_heading` integer DEFAULT 0 NOT NULL, `list_id` text, `date` text, `position` text NOT NULL, `highlight` text, `completed_at` integer, `series_id` text, `series_date` text, `rollover_count` integer DEFAULT 0 NOT NULL, `remind_at` integer, `notification_id` text, `collapsed` integer DEFAULT 0 NOT NULL, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer, FOREIGN KEY (`list_id`) REFERENCES `lists`(`id`) ON UPDATE no action ON DELETE no action, CONSTRAINT "todos_one_home" CHECK(("todos"."date" IS NULL) <> ("todos"."list_id" IS NULL)))""",
    "CREATE INDEX `todos_date_position` ON `todos` (`date`,`position`)",
    "CREATE INDEX `todos_list_position` ON `todos` (`list_id`,`position`)",
    "CREATE UNIQUE INDEX `todos_series_instance` ON `todos` (`series_id`,`series_date`)",
)

private val SCHEMA_V2 = listOf(
    """CREATE TABLE `habit_logs` (`habit_id` text NOT NULL, `date` text NOT NULL, `count` integer NOT NULL, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, PRIMARY KEY(`habit_id`, `date`))""",
    """CREATE TABLE `habits` (`id` text PRIMARY KEY NOT NULL, `title` text NOT NULL, `emoji` text NOT NULL, `kind` text NOT NULL, `target` integer DEFAULT 1 NOT NULL, `days` integer DEFAULT 127 NOT NULL, `start_date` text NOT NULL, `position` text NOT NULL, `archived_at` integer, `created_at` integer NOT NULL, `updated_at` integer NOT NULL, `deleted_at` integer)""",
)

private val SCHEMA_V3 = listOf(
    "ALTER TABLE `series` ADD `description` text",
    "ALTER TABLE `todos` ADD `description` text",
)

private val SCHEMA_V4 = listOf(
    "UPDATE `todos` SET `is_heading` = 0, `collapsed` = 0 WHERE `is_heading` = 1",
)

private val SCHEMA_V5 = listOf(
    "ALTER TABLE `habits` ADD `cue` text",
)

private val SCHEMA = SCHEMA_V1 + SCHEMA_V2 + SCHEMA_V3 + SCHEMA_V4 + SCHEMA_V5
private const val VERSION = 5
private const val UNDO_MS = 6_000L

object Live {
    private val versions = HashMap<String, MutableIntState>()
    private fun state(table: String) = versions.getOrPut(table) { mutableIntStateOf(0) }
    fun version(table: String): Int = state(table).intValue
    fun changed(table: String) { state(table).intValue++ }
}

object Db {
    private lateinit var conn: Connection

    private fun dataDir(): File {
        val home = System.getProperty("user.home")
        val os = System.getProperty("os.name").lowercase()
        val dir = when {
            os.contains("mac") -> File(home, "Library/Application Support/Doon")
            os.contains("win") -> File(System.getenv("APPDATA") ?: home, "Doon")
            else -> File(home, ".local/share/doon")
        }
        dir.mkdirs()
        return dir
    }

    fun open() {
        conn = DriverManager.getConnection("jdbc:sqlite:" + File(dataDir(), "doon.db").absolutePath)
        conn.createStatement().use {
            it.execute("PRAGMA foreign_keys = ON")
            it.execute("PRAGMA journal_mode = WAL")
            it.execute("PRAGMA secure_delete = ON")
        }
        val version = one("PRAGMA user_version") { it.getInt(1) } ?: 0
        if (version == 0) {
            conn.autoCommit = false
            conn.createStatement().use { st -> SCHEMA.forEach(st::execute) }
            conn.createStatement().use { it.execute("PRAGMA user_version = $VERSION") }
            conn.commit()
            conn.autoCommit = true
        }
        exec("DELETE FROM todos WHERE deleted_at IS NOT NULL AND deleted_at < ?", listOf(System.currentTimeMillis() - UNDO_MS * 2))
    }

    private fun bind(st: PreparedStatement, args: List<Any?>) {
        args.forEachIndexed { i, v ->
            when (v) {
                null -> st.setObject(i + 1, null)
                is Boolean -> st.setInt(i + 1, if (v) 1 else 0)
                else -> st.setObject(i + 1, v)
            }
        }
    }

    fun <T> query(sql: String, args: List<Any?> = emptyList(), map: (ResultSet) -> T): List<T> =
        conn.prepareStatement(sql).use { st ->
            bind(st, args)
            st.executeQuery().use { rs -> buildList { while (rs.next()) add(map(rs)) } }
        }

    fun <T> one(sql: String, args: List<Any?> = emptyList(), map: (ResultSet) -> T): T? = query(sql, args, map).firstOrNull()

    fun exec(sql: String, args: List<Any?> = emptyList()) {
        conn.prepareStatement(sql).use { st ->
            bind(st, args)
            st.executeUpdate()
        }
    }

    fun uuid(): String = UUID.randomUUID().toString()
}

data class Todo(val id: String, val text: String, val position: String, val completed: Boolean, val description: String?)

object Todos {
    private const val LIVE = "deleted_at IS NULL AND is_heading = 0"

    fun on(date: DateStr): List<Todo> = Db.query(
        "SELECT id, text, position, completed_at, description FROM todos WHERE date = ? AND $LIVE ORDER BY position, id",
        listOf(date),
    ) { Todo(it.getString(1), it.getString(2), it.getString(3), it.getObject(4) != null, it.getString(5)) }

    fun openDates(from: DateStr, to: DateStr): Set<String> =
        Db.query("SELECT DISTINCT date FROM todos WHERE date BETWEEN ? AND ? AND completed_at IS NULL AND $LIVE", listOf(from, to)) { it.getString(1) }.toHashSet()

    fun add(date: DateStr, text: String): String {
        val last = Db.one("SELECT position FROM todos WHERE date = ? AND deleted_at IS NULL ORDER BY position DESC", listOf(date)) { it.getString(1) }
        val id = Db.uuid()
        val now = System.currentTimeMillis()
        Db.exec(
            "INSERT INTO todos (id, text, date, position, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
            listOf(id, text, date, FractionalIndex.between(last, null), now, now),
        )
        Live.changed("todos")
        return id
    }

    fun setDone(id: String, done: Boolean) {
        val now = System.currentTimeMillis()
        Db.exec("UPDATE todos SET completed_at = ?, updated_at = ? WHERE id = ?", listOf(if (done) now else null, now, id))
        Live.changed("todos")
    }

    fun rename(id: String, text: String) {
        Db.exec("UPDATE todos SET text = ?, updated_at = ? WHERE id = ?", listOf(text, System.currentTimeMillis(), id))
        Live.changed("todos")
    }

    fun move(id: String, date: DateStr) {
        val last = Db.one("SELECT position FROM todos WHERE date = ? AND deleted_at IS NULL ORDER BY position DESC", listOf(date)) { it.getString(1) }
        Db.exec("UPDATE todos SET date = ?, position = ?, updated_at = ? WHERE id = ?", listOf(date, FractionalIndex.between(last, null), System.currentTimeMillis(), id))
        Live.changed("todos")
    }

    fun delete(id: String) {
        Db.exec("UPDATE todos SET deleted_at = ? WHERE id = ?", listOf(System.currentTimeMillis(), id))
        Live.changed("todos")
    }

    fun restore(id: String) {
        Db.exec("UPDATE todos SET deleted_at = NULL WHERE id = ?", listOf(id))
        Live.changed("todos")
    }

    fun erase(id: String) {
        Db.exec("DELETE FROM todos WHERE id = ? AND deleted_at IS NOT NULL", listOf(id))
    }
}

object Settings {
    private val node = Preferences.userRoot().node("com/madebykunal/doon")
    fun get(key: String, fallback: String): String = node.get(key, fallback)
    fun put(key: String, value: String) {
        node.put(key, value)
        Live.changed("prefs")
    }
}
