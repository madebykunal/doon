plugins {
    id("com.android.application") version "9.5.3" apply false
    id("org.jetbrains.kotlin.android") version "2.4.21" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.4.21" apply false
    id("org.jetbrains.kotlin.jvm") version "2.4.21" apply false
    id("org.jetbrains.compose") version "1.12.2" apply false
}

allprojects {
    layout.buildDirectory.set(rootDir.resolve("../.build/kotlin/${if (this == rootProject) "root" else name}"))
}
