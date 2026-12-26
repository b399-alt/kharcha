import java.io.File

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigning = mapOf(
    "KHARCHA_RELEASE_STORE_FILE" to providers.environmentVariable("KHARCHA_RELEASE_STORE_FILE").orNull,
    "KHARCHA_RELEASE_STORE_PASSWORD" to providers.environmentVariable("KHARCHA_RELEASE_STORE_PASSWORD").orNull,
    "KHARCHA_RELEASE_KEY_ALIAS" to providers.environmentVariable("KHARCHA_RELEASE_KEY_ALIAS").orNull,
    "KHARCHA_RELEASE_KEY_PASSWORD" to providers.environmentVariable("KHARCHA_RELEASE_KEY_PASSWORD").orNull,
).mapValues { (_, value) -> value?.takeIf(String::isNotBlank) }
val releaseSigningConfigured = releaseSigning.values.all { it != null }
val releaseBuildRequested = gradle.startParameter.taskNames.any {
    it.contains("release", ignoreCase = true)
}
val applicationIdProvider =
    providers.environmentVariable("KHARCHA_APPLICATION_ID").orNull
        ?.takeIf(String::isNotBlank)
val defaultApplicationId = "com.shubham.np.kharcha2"
val configuredApplicationId = applicationIdProvider ?: defaultApplicationId

if (releaseBuildRequested) {
    if (applicationIdProvider == null) {
        throw GradleException(
            "Release builds require KHARCHA_APPLICATION_ID to be set explicitly.",
        )
    }
    if (!configuredApplicationId.matches(Regex("[A-Za-z][A-Za-z0-9_]*(?:\\.[A-Za-z][A-Za-z0-9_]*){2,}"))) {
        throw GradleException(
            "KHARCHA_APPLICATION_ID must be a valid reverse-DNS Android application ID.",
        )
    }
    val missing = releaseSigning.filterValues { it == null }.keys
    if (missing.isNotEmpty()) {
        throw GradleException(
            "Release builds require protected signing configuration via: ${missing.joinToString()}.",
        )
    }
    val keystore = File(releaseSigning.getValue("KHARCHA_RELEASE_STORE_FILE")!!)
    val repositoryRoot = rootProject.projectDir.parentFile.canonicalFile.toPath()
    if (!keystore.isAbsolute ||
        keystore.canonicalFile.toPath().startsWith(repositoryRoot)) {
        throw GradleException(
            "The release keystore must be stored outside the repository at an absolute path.",
        )
    }
    if (!keystore.isFile) {
        throw GradleException("KHARCHA_RELEASE_STORE_FILE does not point to an existing keystore.")
    }
}

android {
    namespace = defaultApplicationId
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = configuredApplicationId
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningConfigured) {
            create("release") {
                storeFile = File(
                    releaseSigning.getValue("KHARCHA_RELEASE_STORE_FILE")!!,
                )
                storePassword = releaseSigning.getValue("KHARCHA_RELEASE_STORE_PASSWORD")
                keyAlias = releaseSigning.getValue("KHARCHA_RELEASE_KEY_ALIAS")
                keyPassword = releaseSigning.getValue("KHARCHA_RELEASE_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            if (releaseSigningConfigured) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
