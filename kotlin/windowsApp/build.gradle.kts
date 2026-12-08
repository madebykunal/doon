import java.util.Properties
import org.jetbrains.compose.desktop.application.dsl.TargetFormat
import org.jetbrains.compose.desktop.application.tasks.AbstractJPackageTask
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import java.util.concurrent.TimeUnit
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
}.getProperty("doon.version")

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
            modules("java.instrument", "java.management", "java.prefs", "java.sql", "jdk.unsupported", "jdk.crypto.ec")
            includeAllModules = false
            macOS {
                bundleID = "com.madebykunal.doon"
                dockName = "Doon"
                appCategory = "public.app-category.productivity"
                iconFile.set(assets.resolve("icons/Doon.icns"))
            }
            windows {
                packageVersion = doonVersion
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
            configurationFiles.from(project.file("rules.pro"))
        }
    }
}

tasks.register("macRelease") {
    description = "Builds windowsApp/build/release/Doon-<version>.dmg with Doon's icon on the volume and the file."
    dependsOn("packageReleaseDmg")
    val version = doonVersion
    val built = layout.buildDirectory.dir("compose/binaries/main-release/dmg")
    val out = layout.buildDirectory.file("release/Doon-$version.dmg")
    val icon = assets.resolve("icons/Doon.icns")
    val work = layout.buildDirectory.dir("tmp/dmg")
    doLast {
        fun sh(vararg cmd: String) = check(ProcessBuilder(*cmd).inheritIO().start().waitFor() == 0) { cmd.joinToString(" ") }
        val source = built.get().asFile.listFiles { f -> f.extension == "dmg" }!!.single()
        val dir = work.get().asFile.apply { deleteRecursively(); mkdirs() }
        val rw = File(dir, "rw.dmg")
        val mount = File(dir, "mnt").apply { mkdirs() }
        val target = out.get().asFile.apply { parentFile.deleteRecursively(); parentFile.mkdirs() }
        sh("hdiutil", "convert", source.path, "-quiet", "-format", "UDRW", "-o", rw.path)
        sh("hdiutil", "attach", rw.path, "-quiet", "-nobrowse", "-noautoopen", "-mountpoint", mount.path)
        try {
            icon.copyTo(File(mount, ".VolumeIcon.icns"), overwrite = true)
            sh("SetFile", "-a", "C", mount.path)
        } finally {
            sh("hdiutil", "detach", mount.path, "-quiet")
        }
        sh("hdiutil", "convert", rw.path, "-quiet", "-format", "UDZO", "-imagekey", "zlib-level=9", "-o", target.path)
        sh(
            "osascript", "-l", "JavaScript", "-e",
            "ObjC.import('AppKit'); $.NSWorkspace.sharedWorkspace.setIconForFileOptions($.NSImage.alloc.initWithContentsOfFile('${icon.path}'), '${target.path}', 0)",
        )
        dir.deleteRecursively()
        source.delete()
    }
}

tasks.register<Copy>("windowsRelease") {
    description = "Builds windowsApp/build/release/Doon-<version>.exe, a per-user installer that needs no administrator rights."
    val name = "Doon-$doonVersion.exe"
    from(tasks.named<AbstractJPackageTask>("packageReleaseExe").flatMap { it.destinationDir }) {
        include("*.exe")
        rename { name }
    }
    into(layout.buildDirectory.dir("release"))
}

tasks.register("trainMacApp") {
    dependsOn("createReleaseDistributable")
    val contents = layout.buildDirectory.dir("compose/binaries/main-release/app/Doon.app/Contents")
    doLast {
        val dir = contents.get().asFile
        val cfg = File(dir, "app/Doon.cfg")
        val launcher = File(dir, "MacOS/Doon")
        val base = cfg.readLines().filterNot { line -> listOf("Xshare", "SharedArchiveFile", "DumpLoadedClassList", "SharedClassListFile").any { line.contains(it) } }
        fun options(vararg extra: String) {
            val out = ArrayList<String>()
            base.forEach { line ->
                out.add(line)
                if (line == "[JavaOptions]") extra.forEach { out.add("java-options=$it") }
            }
            cfg.writeText(out.joinToString("\n") + "\n")
        }
        fun launch(train: Boolean) {
            val pb = ProcessBuilder(launcher.absolutePath).redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.DISCARD)
            if (train) pb.environment()["DOON_TRAIN"] = "1"
            val p = pb.start()
            if (!p.waitFor(90, TimeUnit.SECONDS)) p.destroyForcibly()
        }
        val list = File(dir, "app/doon.classlist")
        val archive = File(dir, "app/doon.jsa")
        list.delete()
        archive.delete()
        options("-XX:DumpLoadedClassList=\$APPDIR/doon.classlist")
        launch(train = true)
        if (list.exists()) {
            options("-Xshare:dump", "-XX:SharedClassListFile=\$APPDIR/doon.classlist", "-XX:SharedArchiveFile=\$APPDIR/doon.jsa")
            launch(train = false)
            list.delete()
        }
        if (archive.exists()) options("-XX:SharedArchiveFile=\$APPDIR/doon.jsa", "-Xshare:auto") else options()
    }
}

tasks.matching { it.name == "packageReleaseDmg" }.configureEach { dependsOn("trainMacApp") }
