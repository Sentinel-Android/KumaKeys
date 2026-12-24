import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Keep direct Gradle builds and Flutter CLI builds on the same source version.
val controllerVersion = Regex("""(?m)^version:\s*([0-9.]+)\+([0-9]+)\s*$""")
    .find(rootProject.file("../pubspec.yaml").readText())
    ?: error("pubspec.yaml must declare version: name+code")

// Keep release credentials out of source control. See SIGNING.md.
val releaseProperties = Properties().apply {
    val local = rootProject.file("key.properties")
    if (local.isFile) local.inputStream().use { load(it) }
}
fun signingValue(property: String, variable: String): String? =
    (System.getenv(variable) ?: releaseProperties.getProperty(property))?.takeIf { it.isNotBlank() }

val releaseStorePath = signingValue("storeFile", "ANDROID_SIGNING_STORE_FILE")
val releaseStorePassword = signingValue("storePassword", "ANDROID_SIGNING_STORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "ANDROID_SIGNING_KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "ANDROID_SIGNING_KEY_PASSWORD")
val signingReady = listOf(releaseStorePath, releaseStorePassword, releaseKeyAlias, releaseKeyPassword)
    .all { it != null }

if (!signingReady) {
    tasks.matching { it.name == "preReleaseBuild" }.configureEach {
        doFirst {
            throw GradleException(
                "Release signing is incomplete. Configure android/key.properties or " +
                    "ANDROID_SIGNING_* variables as described in SIGNING.md."
            )
        }
    }
}

android {
    namespace = "dev.aditusan.devicecontroller"
    compileSdk = 36
    buildToolsVersion = "36.0.0"
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.aditusan.devicecontroller"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 28
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = controllerVersion.groupValues[2].toInt()
        versionName = controllerVersion.groupValues[1]
    }

    signingConfigs {
        if (signingReady) {
            create("privateRelease") {
                storeFile = rootProject.file(releaseStorePath!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.findByName("privateRelease")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies { testImplementation("junit:junit:4.13.2") }
