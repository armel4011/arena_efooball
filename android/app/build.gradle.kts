import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // PHASE 10 — Firebase Messaging.
    id("com.google.gms.google-services")
}

// Charge `android/key.properties` quand il existe. C'est là que vivent
// les credentials de signature release (jamais commités). Absent : build
// release refusé, sauf en CI (voir plus bas).
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) {
        load(FileInputStream(f))
    }
}
val hasReleaseKey = keystoreProperties.getProperty("storeFile")?.isNotBlank() == true

// Un APK release signé avec la clé de debug ne peut PAS mettre à jour un APK
// signé avec la vraie clé (Android refuse) : hors CI, on l'interdit. La CI
// (variable CI posée par GitHub Actions) garde le repli pour vérifier que
// le build passe, sans rien publier.
val allowDebugSignedRelease = System.getenv("CI") != null
if (!hasReleaseKey && !allowDebugSignedRelease) {
    gradle.taskGraph.whenReady {
        if (allTasks.any { it.name.contains("Release") }) {
            throw GradleException(
                "Build release sans android/key.properties : il serait signé " +
                    "avec la clé de debug. Ajoute la vraie clé (voir README).",
            )
        }
    }
}

android {
    namespace = "com.arena.arena"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Required by flutter_local_notifications (PHASE 10) — backports
        // java.time and other Java 8+ APIs to the Android minSdk.
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.arena.arena"
        minSdk = flutter.minSdkVersion
        // targetSdk ÉPINGLÉ à 35 (au lieu de flutter.targetSdkVersion = 36).
        // À targetSdk 36, Android exige l'appop `project_media` (consentement de
        // capture) AVANT de pouvoir démarrer un foreground service de type
        // `mediaProjection`. Or flutter_webrtc 1.2.1 démarre la MediaProjection
        // À L'INTÉRIEUR de getDisplayMedia (juste après le consentement, même
        // appel natif), donc le FGS mediaProjection DOIT tourner AVANT — ce qui,
        // à targetSdk 36, lève une SecurityException et crashe l'app (capture
        // anti-triche LiveKit). flutter_webrtc n'offre aucun hook entre
        // consentement et démarrage de projection. Tant que ce conflit n'est pas
        // résolu en amont, on cible 35 (comportement Android 15 : FGS autorisé
        // avant consentement). Le recorder natif reste le filet de sécurité.
        // Voir mémoire anticheat_livekit_fgs_targetsdk36_crash.
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "app"

    productFlavors {
        create("user") {
            dimension = "app"
            // applicationId enregistré sur la Play Console (com.arena.app était
            // déjà pris par un autre développeur → conflit firebaseinitprovider).
            // Les authorities de providers (firebaseinitprovider, fileprovider…)
            // dérivent de l'applicationId, donc ce renommage résout le conflit.
            applicationId = "com.arena_skill.app"
            resValue("string", "app_name", "ARENA")
        }
        create("admin") {
            dimension = "app"
            applicationId = "com.arena.admin"
            resValue("string", "app_name", "ARENA Admin")
        }
    }

    signingConfigs {
        // `release` n'est défini que si key.properties est présent ET
        // contient un storeFile. Évite de planter le build sur une
        // machine de dev qui n'a pas (encore) le keystore.
        if (hasReleaseKey) {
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
            // R8 : minification du code + shrink des ressources sur release.
            // Réduit la taille de l'APK et complique le reverse-engineering.
            // Les classes natives à réflexion/JNI (Agora, Firebase, Sentry,
            // notifications, callkit) sont préservées via `proguard-rules.pro`.
            // ⚠️ Un keep manquant ne fait PAS échouer le build R8 mais crashe
            // au runtime — tester un APK release réel avant publication Store.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )

            // Vraie signature release si key.properties dispo ; repli debug
            // seulement en CI (voir allowDebugSignedRelease plus haut).
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    // agora_rtc_engine et agora_rtm embarquent tous les deux la lib
    // native commune `libaosl.so` (Agora Object Shared Library). Sans
    // déduplication, `mergeNativeLibs` plante avec
    // "2 files found with path 'lib/arm64-v8a/libaosl.so'".
    // pickFirsts dit à AGP de retenir la première occurrence (les deux
    // sont des copies identiques de la même version compatible).
    packaging {
        jniLibs {
            pickFirsts += setOf(
                "**/libaosl.so",
            )
            // Extensions Agora OPTIONNELLES non utilisées par Arena : le code
            // n'appelle que `enableAudio()` / `enableVideo()` (cf.
            // agora_*_service.dart) — aucune beauté vidéo, suppression de bruit
            // IA, audio spatial, lip-sync, segmentation/fond virtuel, détection
            // de visage, inspection de contenu, etc. Agora charge ces .so à la
            // demande ; non activées, leur absence est inoffensive. Les exclure
            // allège chaque ABI d'~38 Mo (≈ -38 Mo sur le download Play Store
            // de l'app user). NE PAS exclure libagora-ffmpeg (encodage stream).
            // ⚠️ Re-tester streaming + appels sur un build RELEASE réel après
            // toute modif de cette liste.
            excludes += setOf(
                "**/libagora_lip_sync_extension.so",
                "**/libagora_clear_vision_extension.so",
                "**/libagora_spatial_audio_extension.so",
                "**/libagora_ai_noise_suppression_extension.so",
                "**/libagora_ai_noise_suppression_ll_extension.so",
                "**/libagora_ai_echo_cancellation_extension.so",
                "**/libagora_ai_echo_cancellation_ll_extension.so",
                "**/libagora_segmentation_extension.so",
                "**/libagora_face_capture_extension.so",
                "**/libagora_face_detection_extension.so",
                "**/libagora_audio_beauty_extension.so",
                "**/libagora_content_inspect_extension.so",
                "**/libagora_video_quality_analyzer_extension.so",
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
