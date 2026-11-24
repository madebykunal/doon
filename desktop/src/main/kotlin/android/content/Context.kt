package android.content

import java.util.prefs.Preferences

open class Context {
    fun getSharedPreferences(name: String, mode: Int): SharedPreferences = DesktopPreferences(Preferences.userRoot().node("com/madebykunal/doon/$name"))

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

private class DesktopPreferences(private val node: Preferences) : SharedPreferences {
    override fun getString(key: String, fallback: String?): String? = node.get(key, fallback)
    override fun getBoolean(key: String, fallback: Boolean): Boolean = node.getBoolean(key, fallback)
    override fun getInt(key: String, fallback: Int): Int = node.getInt(key, fallback)
    override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
        override fun putString(key: String, value: String?) = apply { if (value == null) node.remove(key) else node.put(key, value) }
        override fun putBoolean(key: String, value: Boolean) = apply { node.putBoolean(key, value) }
        override fun putInt(key: String, value: Int) = apply { node.putInt(key, value) }
        override fun remove(key: String) = apply { node.remove(key) }
        override fun apply() { runCatching { node.flush() } }
    }
}
