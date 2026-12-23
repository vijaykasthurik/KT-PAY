import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasKeystoreProperties = keystorePropertiesFile.exists()
if (hasKeystoreProperties) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.ktpay.kt_pay"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.ktpay.kt_pay"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasKeystoreProperties) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            if (hasKeystoreProperties) {
                signingConfig = signingConfigs.getByName("release")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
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

// Fail release builds if lib/config.dart is missing or contains placeholders/invalid values.
val validateKtPayConfig by tasks.registering {
    group = "verification"
    description = "Validates lib/config.dart before building a release APK or AAB."
    doLast {
        val configFile = rootProject.file("../lib/config.dart")
        if (!configFile.exists()) {
            throw GradleException("Missing lib/config.dart. Release build aborted.")
        }
        val content = configFile.readText()
        fun extractConst(name: String): String {
            val regex = Regex("""static\s+const\s+String\s+$name\s*=\s*'([^']*)';""")
            return regex.find(content)?.groupValues?.get(1)?.trim() ?: ""
        }
        val upiId = extractConst("upiId")
        val payeeName = extractConst("payeeName")
        val backendUrl = extractConst("backendUrl")
        val appKey = extractConst("appKey")

        val badMarkers = listOf("PENDING", "REPLACE", "EXAMPLE", "TODO")
        fun isBad(v: String): Boolean = v.isEmpty() || badMarkers.any { v.uppercase().contains(it) }

        if (isBad(upiId) || !upiId.contains("@")) {
            throw GradleException("Invalid or placeholder upiId in lib/config.dart.")
        }
        if (isBad(payeeName)) {
            throw GradleException("Invalid or placeholder payeeName in lib/config.dart.")
        }
        if (isBad(backendUrl) ||
            !backendUrl.startsWith("https://script.google.com/macros/s/") ||
            !backendUrl.endsWith("/exec")
        ) {
            throw GradleException("Invalid or placeholder backendUrl in lib/config.dart.")
        }
        if (isBad(appKey) || !Regex("^[0-9a-fA-F]{64}$").matches(appKey)) {
            throw GradleException("Invalid or placeholder appKey in lib/config.dart (must be 64 hex chars).")
        }
        if (!hasKeystoreProperties) {
            throw GradleException("Missing android/key.properties for signed release build.")
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(validateKtPayConfig)
}
