package com.madebykunal.doon.data

import android.content.ContentValues
import android.database.Cursor
import androidx.compose.runtime.MutableIntState
import androidx.compose.runtime.mutableIntStateOf
import java.io.File
import java.sql.Connection
import java.sql.DriverManager
import java.sql.PreparedStatement
import java.util.UUID

object T {
    const val TODOS = "todos"
    const val LISTS = "lists"
    const val GROUPS = "list_groups"
    const val SERIES = "series"
    const val COUNTDOWNS = "countdowns"
    const val HABITS = "habits"
    const val HABIT_LOGS = "habit_logs"
}

object Live {
    private val versions = HashMap<String, MutableIntState>()
    private val listeners = mutableListOf<(Set<String>) -> Unit>()

    private fun state(table: String) = versions.getOrPut(table) { mutableIntStateOf(0) }

    fun version(table: String): Int = state(table).intValue

    fun changed(vararg tables: String) {
        tables.forEach { state(it).intValue++ }
        val set = tables.toSet()
        listeners.forEach { it(set) }
    }

    fun listen(listener: (Set<String>) -> Unit) {
        listeners.add(listener)
    }
}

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

private val MIGRATIONS = listOf(SCHEMA_V1, SCHEMA_V2, SCHEMA_V3, SCHEMA_V4, SCHEMA_V5, SyncRepo.SCHEMA)
private const val VERSION = 6

object Db {
    private lateinit var conn: Connection
    private var depth = 0

    fun dataDir(): File {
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
            it.execute("PRAGMA synchronous = NORMAL")
            it.execute("PRAGMA secure_delete = ON")
        }
        val from = one("PRAGMA user_version") { it.getInt(0) } ?: 0
        if (from < VERSION) tx {
            for (level in from until VERSION) MIGRATIONS[level].forEach { sql -> conn.createStatement().use { it.execute(sql) } }
            conn.createStatement().use { it.execute("PRAGMA user_version = $VERSION") }
        }
    }

    val db: Db get() = this

    fun delete(table: String, where: String, args: Array<String>): Int =
        conn.prepareStatement("DELETE FROM `$table` WHERE $where").use { st ->
            bind(st, args.toList())
            st.executeUpdate()
        }

    fun uuid(): String = UUID.randomUUID().toString()

    fun <T> tx(block: () -> T): T {
        if (depth > 0) return block()
        conn.autoCommit = false
        depth++
        try {
            val result = block()
            conn.commit()
            return result
        } catch (e: Throwable) {
            conn.rollback()
            throw e
        } finally {
            depth--
            conn.autoCommit = true
        }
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

    fun <T> query(sql: String, args: List<Any?> = emptyList(), map: (Cursor) -> T): List<T> =
        conn.prepareStatement(sql).use { st ->
            bind(st, args)
            st.executeQuery().use { rs ->
                val c = Cursor(rs)
                buildList { while (rs.next()) add(map(c)) }
            }
        }

    fun <T> one(sql: String, args: List<Any?> = emptyList(), map: (Cursor) -> T): T? =
        query(if (sql.startsWith("PRAGMA")) sql else "$sql LIMIT 1", args, map).firstOrNull()

    fun exec(sql: String, args: List<Any?> = emptyList()) {
        conn.prepareStatement(sql).use { st ->
            bind(st, args)
            st.execute()
        }
    }

    fun update(table: String, values: ContentValues, where: String, args: List<String>): Int {
        val keys = values.entries.keys.toList()
        val sql = "UPDATE `$table` SET " + keys.joinToString(", ") { "`$it` = ?" } + " WHERE $where"
        return conn.prepareStatement(sql).use { st ->
            bind(st, keys.map { values.entries[it] } + args)
            st.executeUpdate()
        }
    }

    fun insert(table: String, values: ContentValues, ignoreConflict: Boolean = false): Long {
        val keys = values.entries.keys.toList()
        val verb = if (ignoreConflict) "INSERT OR IGNORE" else "INSERT"
        val sql = "$verb INTO `$table` (" + keys.joinToString(", ") { "`$it`" } + ") VALUES (" + keys.joinToString(", ") { "?" } + ")"
        return conn.prepareStatement(sql).use { st ->
            bind(st, keys.map { values.entries[it] })
            st.executeUpdate().toLong()
        }
    }

    fun checkpoint() {
        conn.createStatement().use { it.execute("PRAGMA wal_checkpoint(TRUNCATE)") }
    }

    fun placeholders(n: Int): String = List(n) { "?" }.joinToString(",")

    fun likeArg(term: String): String = "%" + term.replace(Regex("[\\\\%_]")) { "\\" + it.value } + "%"
}

fun Cursor.str(name: String): String = getString(getColumnIndexOrThrow(name))
fun Cursor.strOrNull(name: String): String? = getColumnIndexOrThrow(name).let { if (isNull(it)) null else getString(it) }
fun Cursor.long(name: String): Long = getLong(getColumnIndexOrThrow(name))
fun Cursor.longOrNull(name: String): Long? = getColumnIndexOrThrow(name).let { if (isNull(it)) null else getLong(it) }
fun Cursor.int(name: String): Int = getInt(getColumnIndexOrThrow(name))
fun Cursor.intOrNull(name: String): Int? = getColumnIndexOrThrow(name).let { if (isNull(it)) null else getInt(it) }
fun Cursor.bool(name: String): Boolean = getInt(getColumnIndexOrThrow(name)) != 0
fun Cursor.optStr(name: String): String? = getColumnIndex(name).let { if (it < 0 || isNull(it)) null else getString(it) }

fun values(vararg pairs: Pair<String, Any?>): ContentValues = ContentValues().apply {
    pairs.forEach { (k, v) ->
        when (v) {
            null -> putNull(k)
            is String -> put(k, v)
            is Int -> put(k, v)
            is Long -> put(k, v)
            is Boolean -> put(k, if (v) 1 else 0)
            is Double -> put(k, v)
            else -> put(k, v.toString())
        }
    }
}
