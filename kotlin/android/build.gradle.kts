import java.util.Properties
import javax.inject.Inject

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

val versions = Properties().apply {
    load(providers.fileContents(rootProject.layout.projectDirectory.file("../version.properties")).asText.get().reader())
}

val keystoreFile = rootProject.file("keystore.properties")
val keystore = Properties().apply { if (keystoreFile.exists()) keystoreFile.inputStream().use(::load) }
fun keystoreSecret(name: String): String? = keystore.getProperty(name) ?: keystore.getProperty("keychainService")?.let { service ->
    providers.exec {
        commandLine("security", "find-generic-password", "-s", service, "-w")
        isIgnoreExitValue = true
    }.standardOutput.asText.get().trim().ifEmpty { null }
}

android {
    namespace = "com.madebykunal.doon"
    compileSdk {
        version = release(37) {
            minorApiLevel = 2
        }
    }

    defaultConfig {
        applicationId = "com.madebykunal.doon"
        minSdk = 26
        targetSdk = 37
        versionCode = versions.getProperty("DOON_BUILD").toInt()
        versionName = versions.getProperty("DOON_VERSION")
    }

    signingConfigs {
        if (keystoreFile.exists()) {
            create("release") {
                storeFile = file(keystore.getProperty("storeFile"))
                storePassword = keystoreSecret("storePassword")
                keyAlias = keystore.getProperty("keyAlias")
                keyPassword = keystoreSecret("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    sourceSets {
        getByName("main") {
            kotlin.directories += "../shared/src/main/kotlin"
        }
        getByName("test") {
            kotlin.directories += "../shared/src/test/kotlin"
        }
    }

    androidResources {
        localeFilters += listOf("en")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    packaging {
        resources {
            excludes += listOf("/META-INF/{AL2.0,LGPL2.1}", "DebugProbesKt.bin", "kotlin-tooling-metadata.json", "/META-INF/*.version")
        }
    }

    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }
}

abstract class FontResources : DefaultTask() {
    @get:InputDirectory abstract val fonts: DirectoryProperty
    @get:OutputDirectory abstract val output: DirectoryProperty
    @get:Inject abstract val fs: FileSystemOperations

    @TaskAction
    fun copy() {
        fs.sync {
            from(fonts)
            into(output.dir("font"))
        }
    }
}

androidComponents {
    onVariants { variant ->
        val fonts = tasks.register<FontResources>("${variant.name}FontResources") {
            fonts.set(rootProject.layout.projectDirectory.dir("../assets/fonts"))
        }
        variant.sources.res?.addGeneratedSourceDirectory(fonts, FontResources::output)
    }
}

tasks.register<Copy>("release") {
    description = "Builds releases/android/doon-v<version>.apk."
    val apk = "doon-v${versions.getProperty("DOON_VERSION")}.apk"
    dependsOn("assembleRelease")
    from(layout.buildDirectory.dir("outputs/apk/release")) {
        include("*.apk")
        rename { apk }
    }
    into(rootDir.resolve("../releases/android"))
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.11.01"))
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation(platform("io.github.jan-tennert.supabase:bom:3.9.0"))
    implementation("io.github.jan-tennert.supabase:auth-kt")
    implementation("io.github.jan-tennert.supabase:postgrest-kt")
    implementation("io.github.jan-tennert.supabase:realtime-kt")
    implementation("io.ktor:ktor-client-cio:3.6.2")
    testImplementation("junit:junit:4.13.2")
}
