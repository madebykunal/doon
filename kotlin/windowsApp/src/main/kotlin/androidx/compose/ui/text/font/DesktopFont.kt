package androidx.compose.ui.text.font

private val cache = HashMap<String, ByteArray>()

fun Font(resource: String, weight: FontWeight): Font {
    val bytes = cache.getOrPut(resource) {
        FontWeight::class.java.classLoader.getResourceAsStream(resource)?.use { it.readBytes() }
            ?: Thread.currentThread().contextClassLoader.getResourceAsStream(resource)!!.use { it.readBytes() }
    }
    return androidx.compose.ui.text.platform.Font(resource, bytes, weight)
}
