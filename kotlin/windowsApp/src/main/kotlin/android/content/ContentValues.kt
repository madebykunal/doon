package android.content

class ContentValues {
    val entries = LinkedHashMap<String, Any?>()

    fun put(key: String, value: String?) { entries[key] = value }
    fun put(key: String, value: Int?) { entries[key] = value }
    fun put(key: String, value: Long?) { entries[key] = value }
    fun put(key: String, value: Double?) { entries[key] = value }
    fun put(key: String, value: Boolean?) { entries[key] = value?.let { if (it) 1 else 0 } }
    fun putNull(key: String) { entries[key] = null }
}
