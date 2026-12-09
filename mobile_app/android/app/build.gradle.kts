import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val keystoreLoadError: String? =
    if (keystorePropertiesFile.exists()) {
        try {
            keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
            null
        } catch (e: Exception) {
            "Failed to read android/key.properties (${e.message ?: e.javaClass.simpleName}). " +
                "Check file permissions and escape backslashes (for example use forward slashes on Windows)."
        }
    } else {
        null
    }

val requiredKeystoreKeys = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val missingKeystoreKeys = requiredKeystoreKeys.filter {
    keystoreProperties.getProperty(it).isNullOrBlank()
}
val resolvedStoreFile =
    if (keystoreLoadError == null) {
        keystoreProperties.getProperty("storeFile")?.trim()?.takeIf { it.isNotEmpty() }?.let {
            rootProject.file(it)
        }
    } else {
        null
    }

val releaseSigningError: String? =
    when {
        !keystorePropertiesFile.exists() ->
            "Missing android/key.properties. Android release builds require a release keystore. " +
                "See docs/GETTING_STARTED.md for setup instructions."
        keystoreLoadError != null -> keystoreLoadError
        missingKeystoreKeys.isNotEmpty() ->
            "android/key.properties is missing required keys: ${missingKeystoreKeys.joinToString(", ")}. " +
                "See docs/GETTING_STARTED.md for setup instructions."
        resolvedStoreFile == null || !resolvedStoreFile.isFile ->
            "Release keystore file not found at ${resolvedStoreFile?.path ?: "<unset>"}. " +
                "Check storeFile in android/key.properties."
        else -> null
    }

android {
    namespace = "ch.campusmotion.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "ch.campusmotion.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningError == null) {
            create("release") {
                storeFile = resolvedStoreFile
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")?.trim()
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (releaseSigningError == null) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

val appProjectPath = project.path
gradle.taskGraph.whenReady {
    val isReleaseBuild = allTasks.any { task ->
        task.path.startsWith("$appProjectPath:") && task.name.contains("Release")
    }
    if (isReleaseBuild) {
        releaseSigningError?.let { throw GradleException(it) }
    }
}

flutter {
    source = "../.."
}
