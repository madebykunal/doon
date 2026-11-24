package android.database

import java.sql.ResultSet

class Cursor(private val rs: ResultSet) {
    private val columns: Map<String, Int> by lazy {
        val meta = rs.metaData
        (1..meta.columnCount).associate { meta.getColumnLabel(it) to it - 1 }
    }

    fun getColumnIndex(name: String): Int = columns[name] ?: -1
    fun getColumnIndexOrThrow(name: String): Int = columns[name] ?: throw IllegalArgumentException("column '$name' does not exist")
    fun isNull(index: Int): Boolean = rs.getObject(index + 1) == null
    fun getString(index: Int): String = rs.getString(index + 1)
    fun getInt(index: Int): Int = rs.getInt(index + 1)
    fun getLong(index: Int): Long = rs.getLong(index + 1)
    fun getDouble(index: Int): Double = rs.getDouble(index + 1)
}
