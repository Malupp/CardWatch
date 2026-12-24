plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.cardwatch.app"
    // flutter_local_notifications richiede almeno la 37.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Richiesto da flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.cardwatch.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        manifestPlaceholders["appLabel"] = "CardWatch"

        // La CI crea un'app di prova che convive con quella installata.
        if (System.getenv("CARDWATCH_PREVIEW") == "true") {
            applicationIdSuffix = ".preview"
            manifestPlaceholders["appLabel"] = "CardWatch Prova"
        }
    }

    // Impostata dalla CI: la chiave non e' nel repository.
    val releaseKeystore = System.getenv("CARDWATCH_KEYSTORE_PATH")
    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = System.getenv("CARDWATCH_KEY_PASSWORD")
                keyAlias = "cardwatch"
                keyPassword = System.getenv("CARDWATCH_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // R8 toglie parti che ML Kit cerca per nome: la scansione
            // funzionava in debug e falliva nella versione pubblicata.
            isMinifyEnabled = false
            isShrinkResources = false
            // Senza chiave resta quella di debug, per `flutter run --release`.
            signingConfig =
                signingConfigs.getByName(if (releaseKeystore == null) "debug" else "release")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
