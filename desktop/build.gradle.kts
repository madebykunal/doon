import org.jetbrains.compose.desktop.application.dsl.TargetFormat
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

val sqlite: Configuration by configurations.creating

dependencies {
    implementation(compose.runtime)
    implementation(compose.foundation)
    implementation(compose.ui)
    implementation(compose.desktop.currentOs) {
        exclude(group = "org.jetbrains.compose.material")
        exclude(group = "org.jetbrains.compose.material3")
    }
    implementation("org.json:json:20250517")
    sqlite("org.xerial:sqlite-jdbc:3.54.1.0") { isTransitive = false }
    implementation(files(layout.buildDirectory.file("slim/sqlite-jdbc.jar")).builtBy("slimSqlite"))
}

abstract class Archives @Inject constructor(val ops: ArchiveOperations)

tasks.register<Jar>("slimSqlite") {
    val archives = project.objects.newInstance(Archives::class.java).ops
    val jars: FileCollection = sqlite
    val keep = "org/sqlite/native/$sqliteNatives/**"
    archiveFileName.set("sqlite-jdbc.jar")
    destinationDirectory.set(layout.buildDirectory.dir("slim"))
    from(jars.elements.map { files -> files.map { archives.zipTree(it) } }) {
        exclude("org/sqlite/native/**")
        exclude("META-INF/*.SF", "META-INF/*.RSA", "META-INF/*.DSA")
    }
    from(jars.elements.map { files -> files.map { archives.zipTree(it) } }) {
        include(keep)
    }
    duplicatesStrategy = DuplicatesStrategy.EXCLUDE
}

kotlin {
    compilerOptions { jvmTarget.set(JvmTarget.JVM_17) }
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

sourceSets {
    main {
        kotlin.srcDir("../app/src/main/java")
        kotlin.include(
            "android/**",
            "androidx/**",
            "com/madebykunal/doon/DesktopR.kt",
            "com/madebykunal/doon/desktop/**",
            "com/madebykunal/doon/lib/**",
            "com/madebykunal/doon/data/DesktopDb.kt",
            "com/madebykunal/doon/data/Models.kt",
            "com/madebykunal/doon/data/TodoRepo.kt",
            "com/madebykunal/doon/data/SeriesRepo.kt",
            "com/madebykunal/doon/data/OtherRepos.kt",
            "com/madebykunal/doon/notify/DesktopReminders.kt",
            "com/madebykunal/doon/state/AppState.kt",
            "com/madebykunal/doon/state/Prefs.kt",
            "com/madebykunal/doon/state/TodoActions.kt",
            "com/madebykunal/doon/ui/theme/**",
            "com/madebykunal/doon/ui/components/**",
            "com/madebykunal/doon/ui/countdowns/**",
            "com/madebykunal/doon/ui/habits/**",
            "com/madebykunal/doon/ui/lists/**",
            "com/madebykunal/doon/ui/sheets/**",
            "com/madebykunal/doon/ui/today/**",
            "com/madebykunal/doon/ui/todos/ItemList.kt",
            "com/madebykunal/doon/ui/todos/TodoRow.kt",
            "com/madebykunal/doon/ui/todos/QuickAdd.kt",
        )
        resources.srcDir("../app/src/main/res")
        resources.include("font/**")
    }
}

val doonVersion = providers.gradleProperty("doon.version").get()

compose.desktop {
    application {
        mainClass = "com.madebykunal.doon.desktop.MainKt"
        jvmArgs += "-Ddoon.version=$doonVersion"
        nativeDistributions {
            targetFormats(TargetFormat.Dmg, TargetFormat.Exe)
            packageName = "Doon"
            packageVersion = "1.0.0"
            description = "Day-based to-dos, countdowns and habits"
            vendor = "Kunal Singh"
            modules("java.instrument", "java.prefs", "java.sql", "jdk.unsupported")
            includeAllModules = false
            macOS {
                bundleID = "com.madebykunal.doon"
                dockName = "Doon"
                appCategory = "public.app-category.productivity"
                iconFile.set(project.file("icons/Doon.icns"))
            }
            windows {
                menuGroup = "Doon"
                dirChooser = true
                perUserInstall = true
                upgradeUuid = "6f3a2c1e-8d4b-4c2a-9a51-3d7e0b9c4f12"
                iconFile.set(project.file("icons/Doon.ico"))
            }
        }
        buildTypes.release.proguard {
            isEnabled.set(true)
            obfuscate.set(false)
            configurationFiles.from(project.file("rules.pro"))
        }
    }
}

tasks.register<Copy>("macRelease") {
    val name = "Doon-${providers.gradleProperty("doon.version").get()}.dmg"
    dependsOn("packageReleaseDmg")
    from(layout.buildDirectory.dir("compose/binaries/main-release/dmg")) {
        include("*.dmg")
        rename { name }
    }
    into(layout.buildDirectory.dir("release"))
}
