import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 릴리스 서명 정보(android/key.properties, android/upload-keystore.jks)를 읽어들인다.
// 두 파일 모두 .gitignore에 등록돼 있어 저장소에는 커밋되지 않는다 - 파일이 없으면
// (예: CI에서 서명 없이 디버그 빌드만 할 때) release 빌드는 여전히 debug 키로 서명된다.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
val hasKeystoreProperties = keystorePropertiesFile.exists()
if (hasKeystoreProperties) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.halona.reallossclaim"
    // Play 정책: 신규 앱/업데이트는 API 36 이상을 대상으로 해야 한다(Flutter 기본값이 더 높으면 그 값을 쓴다).
    compileSdk = maxOf(flutter.compileSdkVersion, 36)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.halona.reallossclaim"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 24) // camera 패키지 요구(SDK 24+)
        targetSdk = maxOf(flutter.targetSdkVersion, 36)
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasKeystoreProperties) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // Play Console 이 DEX 코드 최적화(난독화 0%)를 경고해 R8 을 켠다.
            // 예전에 R8 이 광고 SDK 가 쓰는 WorkManager 의 Room 구현 클래스(WorkDatabase)를 지워 앱이 시작하자마자 종료됐으므로,
            // proguard-rules.pro 에 그 클래스를 지키는 규칙을 넣었다. 반드시 릴리스 빌드를 폰에 설치해 실행해 본 뒤 올린다.
            // 리소스 축소는 위험 대비 이득이 작아 끈 채로 둔다.
            isMinifyEnabled = true
            isShrinkResources = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // key.properties가 있으면(로컬 개발 환경) release 서명 키를 쓰고,
            // 없으면(예: 서명 파일 없이 빌드하는 CI 등) debug 키로 대체한다.
            signingConfig = if (hasKeystoreProperties) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// 스토어에 올릴 AAB/APK 를 debug 키로 잘못 서명하지 않도록, 서명 정보가 없으면 release 빌드를 막는다.
gradle.taskGraph.whenReady {
    val releaseBuild = allTasks.any { it.name == "bundleRelease" || it.name == "assembleRelease" }
    if (releaseBuild && !hasKeystoreProperties) {
        throw GradleException("android/key.properties 가 없어 release 서명을 할 수 없습니다.")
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
