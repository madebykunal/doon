import java.util.Properties
import org.jetbrains.compose.desktop.application.dsl.TargetFormat
import org.jetbrains.compose.desktop.application.tasks.AbstractJPackageTask
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import javax.inject.Inject

plugins {
    id("org.jetbrains.kotlin.jvm")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.compose")
}

val os = System.getProperty("os.name").lowercase()
val sqliteNatives = when {
    os.contains("mac") -> "Mac/aarch64"
    os.contains("win") -> "Windows/x86_64"
    else -> "Linux/x86_64"
}
val jnaNatives = when {
    os.contains("mac") -> "darwin-aarch64"
    os.contains("win") -> "win32-x86-64"
    else -> "linux-x86-64"
}

val sqlite: Configuration by configurations.creating
val jna: Configuration by configurations.creating

configurations.runtimeClasspath {
    exclude(group = "io.ktor", module = "ktor-server-core")
    exclude(group = "io.ktor", module = "ktor-server-core-jvm")
    exclude(group = "io.ktor", module = "ktor-server-cio")
    exclude(group = "io.ktor", module = "ktor-server-cio-jvm")
    exclude(group = "com.typesafe", module = "config")
}

dependencies {
    implementation(compose.runtime)
    implementation(compose.foundation)
    implementation(compose.ui)
    implementation(compose.desktop.currentOs) {
        exclude(group = "org.jetbrains.compose.material")
        exclude(group = "org.jetbrains.compose.material3")
    }
    implementation("org.json:json:20260814")
    implementation(platform("io.github.jan-tennert.supabase:bom:3.9.0"))
    implementation("io.github.jan-tennert.supabase:auth-kt")
    implementation("io.github.jan-tennert.supabase:postgrest-kt")
    implementation("io.github.jan-tennert.supabase:realtime-kt")
    implementation("io.ktor:ktor-client-cio:3.6.2")
    sqlite("org.xerial:sqlite-jdbc:3.54.1.0") { isTransitive = false }
    implementation(files(layout.buildDirectory.file("slim/sqlite-jdbc.jar")).builtBy("slimSqlite"))
    jna("net.java.dev.jna:jna:5.19.1") { isTransitive = false }
    implementation(files(layout.buildDirectory.file("slim/jna.jar")).builtBy("slimJna"))
    testImplementation("junit:junit:4.13.2")
}

abstract class Archives @Inject constructor(val ops: ArchiveOperations)

fun slimJar(task: String, jarName: String, source: Configuration, natives: String, keep: String) = tasks.register<Jar>(task) {
    val archives = project.objects.newInstance(Archives::class.java).ops
    val jars: FileCollection = source
    archiveFileName.set(jarName)
    destinationDirectory.set(layout.buildDirectory.dir("slim"))
    from(jars.elements.map { files -> files.map { archives.zipTree(it) } }) {
        exclude(natives)
        exclude("META-INF/*.SF", "META-INF/*.RSA", "META-INF/*.DSA")
    }
    from(jars.elements.map { files -> files.map { archives.zipTree(it) } }) {
        include(keep)
    }
    duplicatesStrategy = DuplicatesStrategy.EXCLUDE
}

slimJar("slimSqlite", "sqlite-jdbc.jar", sqlite, "org/sqlite/native/**", "org/sqlite/native/$sqliteNatives/**")
slimJar("slimJna", "jna.jar", jna, "com/sun/jna/*/*jnidispatch*", "com/sun/jna/$jnaNatives/*jnidispatch*")

kotlin {
    compilerOptions { jvmTarget.set(JvmTarget.JVM_17) }
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

val assets: File = rootDir.resolve("../assets").normalize()

val desktopResources = tasks.register<Sync>("desktopResources") {
    from(assets.resolve("fonts")) { into("font") }
    from(assets.resolve("icons/doon-icon.png"))
    into(layout.buildDirectory.dir("generated/desktopResources"))
}

sourceSets {
    main {
        kotlin.srcDir("../shared/src/main/kotlin")
        resources.srcDir(desktopResources)
    }
}

val doonVersion = Properties().apply {
    load(providers.fileContents(rootProject.layout.projectDirectory.file("../version.properties")).asText.get().reader())
}.getProperty("DOON_VERSION")

compose.desktop {
    application {
        mainClass = "com.madebykunal.doon.desktop.MainKt"
        jvmArgs += "-Ddoon.version=$doonVersion"
        nativeDistributions {
            targetFormats(TargetFormat.Exe)
            packageName = "Doon"
            packageVersion = doonVersion
            description = "Day-based to-dos, countdowns and habits"
            vendor = "Kunal Singh"
            modules("java.instrument", "java.management", "java.prefs", "java.sql", "jdk.unsupported", "jdk.crypto.ec")
            includeAllModules = false
            windows {
                menu = true
                shortcut = true
                menuGroup = "Doon"
                dirChooser = true
                perUserInstall = true
                upgradeUuid = "6f3a2c1e-8d4b-4c2a-9a51-3d7e0b9c4f12"
                iconFile.set(assets.resolve("icons/Doon.ico"))
            }
        }
        buildTypes.release.proguard {
            version.set("7.10.0")
            isEnabled.set(true)
            obfuscate.set(false)
            optimize.set(false)
            configurationFiles.from(project.file("proguard-rules.pro"))
        }
    }
}

tasks.register<Copy>("release") {
    description = "Builds releases/windows/Doon-<version>.exe, a per-user installer that needs no administrator rights."
    val name = "Doon-$doonVersion.exe"
    from(tasks.named<AbstractJPackageTask>("packageReleaseExe").flatMap { it.destinationDir }) {
        include("*.exe")
        rename { name }
    }
    into(rootDir.resolve("../releases/windows"))
}
