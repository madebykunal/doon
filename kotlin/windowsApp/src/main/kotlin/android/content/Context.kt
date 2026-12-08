package android.content

import com.madebykunal.doon.data.Db
import org.json.JSONObject
import java.io.File
import java.util.prefs.Preferences

open class Context {
    fun getSharedPreferences(name: String, mode: Int): SharedPreferences = FilePreferences.open(name)

    companion object {
        const val MODE_PRIVATE = 0
    }
}

interface SharedPreferences {
    fun getString(key: String, fallback: String?): String?
    fun getBoolean(key: String, fallback: Boolean): Boolean
    fun getInt(key: String, fallback: Int): Int
    fun edit(): Editor

    interface Editor {
        fun putString(key: String, value: String?): Editor
        fun putBoolean(key: String, value: Boolean): Editor
        fun putInt(key: String, value: Int): Editor
        fun remove(key: String): Editor
        fun apply()
    }
}

/** Settings live as `<name>.json` in Doon's data folder so deleting that folder removes everything Doon keeps on a Mac. */
private class FilePreferences(private val file: File) : SharedPreferences {
    private val values: JSONObject = runCatching { JSONObject(file.readText()) }.getOrDefault(JSONObject())

    override fun getString(key: String, fallback: String?): String? = if (values.has(key)) values.optString(key) else fallback
    override fun getBoolean(key: String, fallback: Boolean): Boolean = if (values.has(key)) values.optBoolean(key, fallback) else fallback
    override fun getInt(key: String, fallback: Int): Int = if (values.has(key)) values.optInt(key, fallback) else fallback

    override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
        private val changes = ArrayList<(JSONObject) -> Unit>()
        override fun putString(key: String, value: String?) = apply { changes.add { if (value == null) it.remove(key) else it.put(key, value) } }
        override fun putBoolean(key: String, value: Boolean) = apply { changes.add { it.put(key, value) } }
        override fun putInt(key: String, value: Int) = apply { changes.add { it.put(key, value) } }
        override fun remove(key: String) = apply { changes.add { it.remove(key) } }
        override fun apply() = synchronized(values) {
            changes.forEach { it(values) }
            save()
        }
    }

    private fun save() {
        val temp = File(file.path + ".tmp")
        temp.writeText(values.toString())
        temp.setReadable(false, false)
        temp.setReadable(true, true)
        temp.setWritable(false, false)
        temp.setWritable(true, true)
        temp.renameTo(file)
    }

    companion object {
        private val open = HashMap<String, FilePreferences>()

        fun open(name: String): FilePreferences = synchronized(open) {
            open.getOrPut(name) {
                val file = File(Db.dataDir(), "$name.json")
                FilePreferences(file).also { if (!file.exists()) it.adoptJavaPreferences(name) }
            }
        }
    }

    private fun adoptJavaPreferences(name: String) {
        val root = Preferences.userRoot()
        val path = "com/madebykunal/doon/$name"
        if (!runCatching { root.nodeExists(path) }.getOrDefault(false)) return
        val node = root.node(path)
        runCatching {
            node.keys().forEach { key ->
                val raw = node.get(key, null) ?: return@forEach
                values.put(key, raw.toIntOrNull() ?: raw.toBooleanStrictOrNull() ?: raw)
            }
            synchronized(values) { save() }
            node.removeNode()
            root.flush()
        }
    }
}
