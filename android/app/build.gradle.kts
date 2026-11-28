import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// A separate, synthetic-data benchmark package never opens production app data.
// Opt in only from the profiling command; normal run/release defaults stay intact.
val nexaBenchmark = providers.gradleProperty("nexaBenchmark").orNull == "true"
// Opt in for an in-place, optimized build on a development device.
val localRelease = providers.gradleProperty("scribefoldLocalRelease").orNull == "true"

// Keep local-only builds runnable without Firebase credentials.
if (!nexaBenchmark && file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

val releaseKey = rootProject.file("key.properties")
val signingProperties = Properties().apply {
    if (releaseKey.isFile) releaseKey.inputStream().use { load(it) }
}

android {
    signingConfigs {
        if (releaseKey.isFile) {
            create("upload") {
                storeFile = rootProject.file(requireNotNull(signingProperties.getProperty("storeFile")))
                storePassword = requireNotNull(signingProperties.getProperty("storePassword"))
                keyAlias = requireNotNull(signingProperties.getProperty("keyAlias"))
                keyPassword = requireNotNull(signingProperties.getProperty("keyPassword"))
            }
        }
    }
    namespace = "com.scribefold.notes"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = if (nexaBenchmark) "com.scribefold.notes.benchmark" else "com.scribefold.notes"
        manifestPlaceholders["nexaAppLabel"] = if (nexaBenchmark) "Scribefold Bench" else "Scribefold"
        manifestPlaceholders["nexaMainActivity"] = if (nexaBenchmark) "com.scribefold.notes.BenchmarkActivity" else "com.scribefold.notes.MainActivity"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("upload")
                ?: if (localRelease) signingConfigs.getByName("debug") else null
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

dependencies {
    implementation("androidx.activity:activity:1.10.1")
    implementation("androidx.biometric:biometric:1.1.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.17")
    // The plugin hides its implementation dependency from app compilation.
    // Test the exact SDK serializer used on phones; this adds no release code.
    testImplementation("com.google.firebase:firebase-firestore:27.1.0")
}
