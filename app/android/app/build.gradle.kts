import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Assinatura release consistente: CI usa secrets do GitHub
// (variáveis abaixo); build local pode usar android/key.properties
// (nunca versionado). Sem isso, cada máquina gera uma chave debug
// diferente e o Android recusa atualizar por cima (conflito de
// assinatura), obrigando desinstalar.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
fun signingValue(envName: String, propertyName: String): String? =
    System.getenv(envName)?.takeIf { it.isNotBlank() }
        ?: keystoreProperties.getProperty(propertyName)?.takeIf { it.isNotBlank() }

val releaseStorePath = signingValue("ANDROID_KEYSTORE_PATH", "storeFile")
val releaseStorePassword = signingValue("ANDROID_KEYSTORE_PASSWORD", "storePassword")
val releaseKeyAlias = signingValue("ANDROID_KEY_ALIAS", "keyAlias")
val releaseKeyPassword = signingValue("ANDROID_KEY_PASSWORD", "keyPassword")
val hasReleaseSigning = listOf(
    releaseStorePath, releaseStorePassword, releaseKeyAlias, releaseKeyPassword
).all { it != null }
val requireReleaseSigning =
    System.getenv("REQUIRE_RELEASE_SIGNING") == "true" ||
        keystoreProperties.getProperty("requireReleaseSigning") == "true"
if (requireReleaseSigning && !hasReleaseSigning) {
    throw GradleException(
        "Assinatura release obrigatória, mas faltam ANDROID_KEYSTORE_PATH, " +
            "ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS ou ANDROID_KEY_PASSWORD. " +
            "Configure os secrets do GitHub (docs/assinatura-android.md)."
    )
}

android {
    namespace = "br.tavernadopote.poteplay"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "br.tavernadopote.poteplay"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Sem ndk.abiFilters aqui: ele conflita com os splits de ABI
        // que o Flutter liga no --split-per-abi (Actions). Os splits
        // já geram APKs armeabi-v7a (TV TCL do Leandro, nunca perder),
        // arm64-v8a e x86_64, um por arquitetura.
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStorePath!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    packaging {
        jniLibs {
            // TCL Android 11/armeabi-v7a (log 0.2.6): o
            // FFmpeg do pacote constava indisponível e o
            // áudio caía no MediaCodec que já falhara.
            // Extrair as .so na instalação tira a dependência
            // de mmap/alinhamento direto do APK nesta TV
            // antiga; custo é só espaço de instalação.
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            // Com secrets: sempre a MESMA chave (atualiza por cima).
            // Sem secrets e sem exigência: debug só pra teste local/CI
            // provisório — esse APK pode conflitar com outro debug.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

// O mediarouter 1.9.0-beta01 (transitivo) exige compileSdk 37;
// o Flutter atual compila contra 36 e o checkReleaseAarMetadata
// derruba o build. Declarar 1.8.1 nao basta: o Gradle resolve
// pra versao maior do transitivo. Forcar a ultima estavel
// compativel com compileSdk 36 ate o Flutter subir o padrao.
configurations.configureEach {
    resolutionStrategy {
        force("androidx.mediarouter:mediarouter:1.8.1")
    }
}

dependencies {
    // Media3/ExoPlayer: motor padrão do Android TV (SurfaceView
    // nativa, sem frame pela textura do Flutter). Mesma versão
    // em todos os módulos.
    val media3Version = "1.11.2"
    implementation("androidx.media3:media3-exoplayer:$media3Version")
    implementation("androidx.media3:media3-exoplayer-hls:$media3Version")
    implementation("androidx.media3:media3-exoplayer-dash:$media3Version")
    // Auditoria autossuficiente 25/12/2026: SmoothStreaming e
    // RTSP também dentro do pacote (módulos Java pequenos, sem
    // lib nativa nem custo residente) — canal/fonte nesses
    // protocolos não depende de player do aparelho.
    implementation(
        "androidx.media3:media3-exoplayer-smoothstreaming:$media3Version"
    )
    implementation("androidx.media3:media3-exoplayer-rtsp:$media3Version")
    implementation("androidx.media3:media3-ui:$media3Version")
    // Extensao FFmpeg de audio do Media3 (modelo Just Player):
    // AC3/EAC3/DTS/TrueHD por software quando a TV nao tem
    // decoder de hardware. Artefato Jellyfin GPL-3.0 (compativel
    // com o GPL-3.0 do PotePlay), construido contra Media3 1.9.0
    // e compativel em binario com 1.11.x; Google nao publica
    // esse modulo. So audio: na TV fraca entra PRIMEIRO
    // (EXTENSION_RENDERER_MODE_PREFER, AAC/MP3/AC3/EAC3/DTS/
    // TrueHD/ALAC/FLAC/MLP/PCM por software do pacote), fora
    // dela depois do hardware (ON). Nao pesa residente: a lib
    // nativa so carrega quando uma faixa precisa dela.
    implementation("org.jellyfin.media3:media3-ffmpeg-decoder:1.9.0+1")
    // Chromecast sender (Default Media Receiver do Google:
    // sem registro/validação/taxa). Descoberta pelo
    // MediaRouter, lista própria no Dart — sem AppCompat.
    implementation("com.google.android.gms:play-services-cast-framework:22.1.0")
    // 1.8.1: ultima estavel compativel com compileSdk 36
    // (forcada na resolucao acima contra o transitivo beta).
    implementation("androidx.mediarouter:mediarouter:1.8.1")
    // Pré-requisito oficial do Cast SDK (recursos/temas do
    // framework): sem ele explícito e atual, o link de
    // recursos do APK quebra com as versões velhas que vêm
    // transitivas (appcompat 1.0/1.1).
    implementation("androidx.appcompat:appcompat:1.8.0")
}
