package br.tavernadopote.poteplay

import android.app.ActivityManager
import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.media.AudioManager
import android.media.MediaCodecList
import android.view.Display
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import android.os.Build
import android.os.StatFs
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var deeplinkChannel: MethodChannel? = null
    private var castBridge: CastBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Media3/ExoPlayer em SurfaceView nativa (motor padrão da
        // TV fraca): PlatformView com composição híbrida no Dart.
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "poteplay/media3-player",
            Media3PlayerViewFactory(flutterEngine.dartExecutor.binaryMessenger)
        )
        // Sem ponte pra Activity de player separada: o player
        // interno fica na tela do próprio PotePlay (decisão do
        // Leandro; a tela separada parecia player da TV).
        // Chromecast: celular envia pra TV (Default Media
        // Receiver, sem registro). Preguiçoso por dentro:
        // CastContext só nasce quando o Dart pergunta.
        castBridge = CastBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poteplay/auth")
        channel?.setMethodCallHandler { call, result ->
            if (call.method == "openUrl") {
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
                    result.success(null)
                } catch (e: Exception) {
                    result.error("no_browser", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
        // Ponte pra TV aberta: o Android não deixa app de terceiro usar
        // o sintonizador embutido, então abrimos o app de TV do sistema.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poteplay/tv")
            .setMethodCallHandler { call, result ->
                if (call.method == "openTvApp") {
                    result.success(openSystemTvApp())
                } else {
                    result.notImplemented()
                }
            }
        // Player do aparelho: intent ACTION_VIEW de vídeo com
        // título, posição inicial e headers (extras no formato que
        // MX Player e afins entendem). Abre em janela própria.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poteplay/player")
            .setMethodCallHandler { call, result ->
                if (call.method == "openExternal") {
                    result.success(openExternalPlayer(call.arguments as? Map<*, *>))
                } else {
                    result.notImplemented()
                }
            }
        // Cache em disco: pasta de cache do app + espaço livre
        // (o limite é percentual do livre, com teto e reserva).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poteplay/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "cacheDir" -> result.success(cacheDir.absolutePath)
                    // Downloads offline moram fora do cache (o sistema
                    // pode limpar o cache; download é do usuário).
                    "filesDir" -> result.success(filesDir.absolutePath)
                    "freeBytes" -> result.success(
                        StatFs(cacheDir.absolutePath).availableBytes
                    )
                    else -> result.notImplemented()
                }
            }
        // Aparelho: ABI real (update checker baixa armeabi-v7a
        // na TV TCL e arm64-v8a no celular), é TV? (layout
        // automático vira TV) e volume do sistema pareado com
        // o player (celular/TV: um volume só).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poteplay/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    "isTv" -> result.success(isTvDevice())
                    "deviceInfo" -> result.success(deviceInfo())
                    "memoryInfo" -> result.success(memoryInfo())
                    "mediaCapabilities" -> result.success(mediaCapabilities())
                    "systemVolume" -> result.success(systemVolumePercent())
                    "setSystemVolume" -> {
                        val percent = (call.arguments as? Number)?.toDouble() ?: 100.0
                        setSystemVolumePercent(percent)
                        result.success(systemVolumePercent())
                    }
                    "installApk" -> result.success(
                        installApk(call.arguments as? String)
                    )
                    else -> result.notImplemented()
                }
            }
        deeplinkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "poteplay/deeplink"
        )
        deeplinkChannel?.setMethodCallHandler { call, result ->
            if (call.method == "initialLink") {
                result.success(intent?.data?.toString())
            } else result.notImplemented()
        }
        // App aberto pelo retorno do login (processo novo).
        // Link stremio:// é lido pelo Dart via initialLink.
        intent?.data
            ?.takeIf { it.scheme != "stremio" && it.host != "transfer" }
            ?.let { channel?.invokeMethod("onCallback", it.toString()) }
    }

    // App já aberto recebe link novo: roteia pelo esquema —
    // stremio:// instala extensão, poteplay://auth é o
    // retorno do login Simkl. Um não pode cair no outro
    // (stremio no canal de login cancelaria um login em
    // andamento; auth no deeplink tentaria instalar).
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.data?.let { uri ->
            if (uri.scheme == "stremio" || uri.host == "transfer") {
                deeplinkChannel?.invokeMethod("onLink", uri.toString())
            } else {
                channel?.invokeMethod("onCallback", uri.toString())
            }
        }
    }

    // Atualização: abre o instalador do sistema sobre o APK
    // baixado (instala por cima). Sem permissão de instalar,
    // manda pra tela de Ajustes do app e avisa o Dart.
    private fun installApk(path: String?): String? {
        if (path.isNullOrEmpty()) return null
        val file = File(path)
        if (!file.exists()) return null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            return try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName")
                    )
                )
                "permission"
            } catch (_: Exception) {
                null
            }
        }
        return try {
            val uri = FileProvider.getUriForFile(
                this, "$packageName.fileprovider", file
            )
            startActivity(
                Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(
                        uri, "application/vnd.android.package-archive"
                    )
                    addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_ACTIVITY_NEW_TASK
                    )
                }
            )
            "installer"
        } catch (_: Exception) {
            null
        }
    }

    private fun isTvDevice(): Boolean {
        val uiMode = getSystemService(Context.UI_MODE_SERVICE) as? UiModeManager
        if (uiMode?.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION) {
            return true
        }
        return packageManager.hasSystemFeature("android.software.leanback") ||
            packageManager.hasSystemFeature("android.hardware.type.television")
    }

    // Resumo pro relatório de erro opt-in: modelo, Android,
    // ABI, RAM total e TV ou não. Sem serial/ID/nome do dono.
    private fun deviceInfo(): String {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val mem = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(mem)
        val ramMb = if (mem.totalMem > 0) mem.totalMem / (1024 * 1024) else 0
        val abi = Build.SUPPORTED_ABIS.firstOrNull() ?: "?"
        val kind = if (isTvDevice()) "TV" else "celular/tablet"
        return "${Build.MANUFACTURER} ${Build.MODEL} ($kind) · " +
            "Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT}) · " +
            "$abi · RAM ${ramMb} MB"
    }

    // RAM real pra gerenciar (não capar tudo): total/livre/
    // lowMemory decidem o quanto apertar em cada momento.
    private fun memoryInfo(): Map<String, Any> {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val mem = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(mem)
        return mapOf(
            "totalMb" to (mem.totalMem / (1024 * 1024)).toInt(),
            "availableMb" to (mem.availMem / (1024 * 1024)).toInt(),
            "lowMemory" to mem.lowMemory,
            "lowRamDevice" to (am?.isLowRamDevice ?: false)
        )
    }

    // Capacidade real de mídia do aparelho (Leandro, 25/12/2026):
    // resolução/codecs/HDR que o decoder aguenta de verdade, pra
    // opção acima do aparelho nascer desativada e fonte
    // automática não tentar tecnologia sem suporte. Leitura
    // única na abertura, sem instanciar decoder nenhum.
    private fun mediaCapabilities(): Map<String, Any> {
        val video = mutableMapOf<String, Int>()
        val audio = mutableSetOf<String>()
        try {
            val list = MediaCodecList(MediaCodecList.REGULAR_CODECS)
            for (info in list.codecInfos) {
                if (info.isEncoder) continue
                for (mime in info.supportedTypes) {
                    val lower = mime.lowercase()
                    when {
                        lower.startsWith("video/") -> {
                            val caps = try {
                                info.getCapabilitiesForType(mime).videoCapabilities
                            } catch (_: Exception) { null }
                            val h = caps?.supportedHeights?.upper ?: 0
                            if (h > (video[lower] ?: 0)) video[lower] = h
                        }
                        lower.startsWith("audio/") -> audio.add(lower)
                    }
                }
            }
        } catch (_: Exception) {
        }
        val hdr = mutableListOf<String>()
        try {
            @Suppress("DEPRECATION")
            val display = windowManager.defaultDisplay
            val types = display?.hdrCapabilities?.supportedHdrTypes
                ?: IntArray(0)
            for (t in types) {
                hdr.add(
                    when (t) {
                        Display.HdrCapabilities.HDR_TYPE_DOLBY_VISION -> "dolbyVision"
                        Display.HdrCapabilities.HDR_TYPE_HDR10 -> "hdr10"
                        Display.HdrCapabilities.HDR_TYPE_HLG -> "hlg"
                        Display.HdrCapabilities.HDR_TYPE_HDR10_PLUS -> "hdr10Plus"
                        else -> "hdr$t"
                    }
                )
            }
        } catch (_: Exception) {
        }
        return mapOf(
            "videoCodecs" to video,
            "audioCodecs" to audio.toList(),
            "hdrTypes" to hdr
        )
    }

    private fun audioManager(): AudioManager? =
        getSystemService(Context.AUDIO_SERVICE) as? AudioManager

    private fun systemVolumePercent(): Double {
        val am = audioManager() ?: return 100.0
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) return 100.0
        return am.getStreamVolume(AudioManager.STREAM_MUSIC) * 100.0 / max
    }

    private fun setSystemVolumePercent(percent: Double) {
        val am = audioManager() ?: return
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) return
        val index = Math.round(percent.coerceIn(0.0, 100.0) / 100.0 * max).toInt()
        try {
            am.setStreamVolume(AudioManager.STREAM_MUSIC, index, 0)
        } catch (_: Exception) {
            // Alguns aparelhos bloqueiam; volume do app segue.
        }
    }

    private fun openExternalPlayer(args: Map<*, *>?): Boolean {
        val url = args?.get("url") as? String ?: return false
        return try {
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(Uri.parse(url), "video/*")
                (args["title"] as? String)?.let { putExtra("title", it) }
                (args["positionMs"] as? Number)?.let {
                    if (it.toLong() > 0) putExtra("position", it.toInt())
                }
                (args["headers"] as? Map<*, *>)?.let { headers ->
                    val flat = ArrayList<String>()
                    for ((k, v) in headers) {
                        flat.add(k.toString())
                        flat.add(v.toString())
                    }
                    putExtra("headers", flat.toTypedArray())
                }
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, "Abrir com"))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun openSystemTvApp(): Boolean {
        // Pacotes conhecidos de TV ao vivo (Google TV, TCL, Sony, Philips...).
        val packages = listOf(
            "com.google.android.tv",
            "com.tcl.tv",
            "com.tcl.ui_mediaCenter",
            "com.sony.dtv.tvx",
            "org.droidtv.playtv",
            "com.mediatek.wwtv.tvcenter",
            "com.android.tv",
        )
        for (pkg in packages) {
            val intent = packageManager.getLaunchIntentForPackage(pkg)
            if (intent != null) {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                return true
            }
        }
        // Último recurso: intent de assistir TV do framework.
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse("tv://"))
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }
}
