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
        // App aberto pelo retorno do login (processo novo):
        // SÓ poteplay://auth vai pro canal de login. Link de
        // obra (https TMDB/Simkl/AniList/MAL/Trakt), stremio://
        // e poteplay://transfer são lidos pelo Dart via
        // initialLink — mandar obra pro login cancelaria um
        // login em andamento.
        intent?.data
            ?.takeIf { it.scheme == "poteplay" && it.host == "auth" }
            ?.let { channel?.invokeMethod("onCallback", it.toString()) }
    }

    // App já aberto recebe link novo: roteia pelo esquema —
    // poteplay://auth é o retorno do login Simkl; todo o
    // resto (stremio:// instala extensão, poteplay://transfer
    // importa, https de TMDB/Simkl/AniList/MAL/Trakt abre a
    // obra) vai pro deeplink do Dart. Um não pode cair no
    // outro (obra/stremio no canal de login cancelaria um
    // login em andamento; auth no deeplink tentaria abrir).
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.data?.let { uri ->
            if (uri.scheme == "poteplay" && uri.host == "auth") {
                channel?.invokeMethod("onCallback", uri.toString())
            } else {
                deeplinkChannel?.invokeMethod("onLink", uri.toString())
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
    // única na abertura, sem instanciar decoder nenhum. O
    // diagnóstico leva a leitura completa por decoder (nome,
    // hw/sw/vendor, perfil/nível, resolução, fps, bitrate,
    // instâncias, cor/recursos e limites de áudio), tela/HDR,
    // API/ABI/RAM: é com isso que se decide o que falta trazer
    // dentro do app em vez de presumir o aparelho.
    private fun mediaCapabilities(): Map<String, Any> {
        val video = mutableMapOf<String, Int>()
        val audio = mutableSetOf<String>()
        val decoderDetails = mutableListOf<String>()
        val decoderInventory = mutableListOf<Map<String, Any?>>()
        try {
            val list = MediaCodecList(MediaCodecList.REGULAR_CODECS)
            for (info in list.codecInfos) {
                if (info.isEncoder) continue
                for (mime in info.supportedTypes) {
                    val lower = mime.lowercase()
                    if (!lower.startsWith("video/") &&
                        !lower.startsWith("audio/")
                    ) continue
                    val caps = try {
                        info.getCapabilitiesForType(mime)
                    } catch (_: Exception) { null }
                    if (lower.startsWith("video/")) {
                        val h = caps?.videoCapabilities
                            ?.supportedHeights?.upper ?: 0
                        if (h > (video[lower] ?: 0)) video[lower] = h
                    } else {
                        audio.add(lower)
                    }
                    decoderDetails.add(decoderDetail(info, lower, caps))
                    decoderInventory.add(
                        decoderInventoryEntry(info, lower, caps)
                    )
                }
            }
        } catch (_: Exception) {
        }
        decoderDetails.sortWith(
            compareBy<String> { if (it.contains(" video/")) 0 else 1 }
                .thenBy { it }
        )
        val hdr = mutableListOf<String>()
        val displayModes = mutableListOf<String>()
        var hdrDetails = ""
        var displayWidth = 0
        var displayHeight = 0
        try {
            @Suppress("DEPRECATION")
            val display = windowManager.defaultDisplay
            // Resolução física máxima da tela (modos do display):
            // teto padrão de qualidade é a tela, não o decoder
            // mais otimista. Lado menor manda no Dart (celular
            // deitado também). Sem leitura, zero = não corta.
            val modes = display?.supportedModes
            if (modes != null) {
                for (mode in modes) {
                    displayModes.add(
                        "${mode.physicalWidth}x${mode.physicalHeight}" +
                            "@${trimNumber(mode.refreshRate)}Hz"
                    )
                    val shortSide = minOf(mode.physicalWidth, mode.physicalHeight)
                    val currentShort = minOf(displayWidth, displayHeight)
                    if (shortSide > currentShort ||
                        (shortSide == currentShort &&
                            mode.physicalWidth * mode.physicalHeight >
                            displayWidth * displayHeight)
                    ) {
                        displayWidth = mode.physicalWidth
                        displayHeight = mode.physicalHeight
                    }
                }
            }
            if (displayWidth <= 0 || displayHeight <= 0) {
                val metrics = android.util.DisplayMetrics()
                @Suppress("DEPRECATION")
                display?.getRealMetrics(metrics)
                displayWidth = metrics.widthPixels
                displayHeight = metrics.heightPixels
            }
            val hdrCaps = display?.hdrCapabilities
            val types = hdrCaps?.supportedHdrTypes ?: IntArray(0)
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
            if (hdrCaps != null) {
                hdrDetails = "tipos ${if (hdr.isEmpty()) "nenhum" else hdr.joinToString("/")}" +
                    " · luminância desejada máx ${trimNumber(hdrCaps.desiredMaxLuminance)}" +
                    " · média máx ${trimNumber(hdrCaps.desiredMaxAverageLuminance)}" +
                    " · mínima ${trimNumber(hdrCaps.desiredMinLuminance)} nits"
            }
        } catch (_: Exception) {
        }
        val mem = memoryInfo()
        return mapOf(
            "videoCodecs" to video,
            "audioCodecs" to audio.toList(),
            "hdrTypes" to hdr,
            "displayWidth" to displayWidth,
            "displayHeight" to displayHeight,
            "decoderDetails" to decoderDetails.distinct(),
            "decoderInventory" to decoderInventory.distinctBy {
                "${it["name"]}|${it["mime"]}"
            },
            "displayModes" to displayModes.distinct(),
            "hdrDetails" to hdrDetails,
            "apiLevel" to Build.VERSION.SDK_INT,
            "abis" to Build.SUPPORTED_ABIS.toList(),
            "ramTotalMb" to (mem["totalMb"] as? Int ?: 0),
            "ramAvailableMb" to (mem["availableMb"] as? Int ?: 0),
            "lowRamDevice" to (mem["lowRamDevice"] as? Boolean ?: false)
        )
    }

    private fun decoderInventoryEntry(
        info: android.media.MediaCodecInfo,
        mime: String,
        caps: android.media.MediaCodecInfo.CodecCapabilities?
    ): Map<String, Any?> {
        val lowerName = info.name.lowercase()
        val platformSoftware = lowerName.startsWith("c2.android.") ||
            lowerName.startsWith("omx.google.")
        val hardware: Boolean
        val softwareOnly: Boolean
        val vendor: Boolean
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            hardware = info.isHardwareAccelerated && !info.isSoftwareOnly
            softwareOnly = info.isSoftwareOnly || platformSoftware
            vendor = info.isVendor
        } else {
            // Antes da API 29 as flags oficiais não existem:
            // nome da plataforma denuncia software; o resto é
            // tratado como vendor provável, sem fingir certeza.
            softwareOnly = platformSoftware
            hardware = !platformSoftware
            vendor = !platformSoftware
        }
        val vc = caps?.videoCapabilities
        val ac = caps?.audioCapabilities
        fun feature(name: String): Boolean = try {
            caps?.isFeatureSupported(name) == true
        } catch (_: Exception) { false }
        val fps1080 = try {
            vc?.getSupportedFrameRatesFor(1920, 1080)?.upper?.toDouble()
        } catch (_: Exception) { null }
        val fps720 = try {
            vc?.getSupportedFrameRatesFor(1280, 720)?.upper?.toDouble()
        } catch (_: Exception) { null }
        return mapOf(
            "name" to info.name,
            "canonicalName" to if (
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
            ) info.canonicalName else info.name,
            "alias" to if (
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
            ) info.isAlias else false,
            "mime" to mime,
            "hardware" to hardware,
            "softwareOnly" to softwareOnly,
            "vendor" to vendor,
            "maxWidth" to (vc?.supportedWidths?.upper ?: 0),
            "maxHeight" to (vc?.supportedHeights?.upper ?: 0),
            "fps720" to fps720,
            "fps1080" to fps1080,
            "bitrateMax" to (vc?.bitrateRange?.upper ?: ac?.bitrateRange?.upper ?: 0),
            "profiles" to (caps?.profileLevels?.map {
                "p${it.profile}/l${it.level}"
            }?.distinct().orEmpty()),
            "adaptive" to feature(
                android.media.MediaCodecInfo.CodecCapabilities
                    .FEATURE_AdaptivePlayback
            ),
            "tunneling" to feature(
                android.media.MediaCodecInfo.CodecCapabilities
                    .FEATURE_TunneledPlayback
            ),
            "secure" to feature(
                android.media.MediaCodecInfo.CodecCapabilities
                    .FEATURE_SecurePlayback
            ),
            "maxInstances" to try {
                caps?.maxSupportedInstances ?: 0
            } catch (_: Exception) { 0 },
            "audioMaxChannels" to (ac?.maxInputChannelCount ?: 0),
            "audioSampleRateMax" to (
                ac?.supportedSampleRateRanges?.maxOfOrNull { it.upper } ?: 0
            )
        )
    }

    private fun decoderDetail(
        info: android.media.MediaCodecInfo,
        mime: String,
        caps: android.media.MediaCodecInfo.CodecCapabilities?
    ): String {
        val kind = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            listOfNotNull(
                if (info.isHardwareAccelerated) "hw" else null,
                if (info.isSoftwareOnly) "sw" else null,
                if (info.isVendor) "vendor" else null
            ).joinToString("+").ifEmpty { "hw/sw?" }
        } else {
            // Antes da API 29 não há hw/sw/vendor oficiais: o nome
            // costuma denunciar (c2.android.* = software do sistema).
            if (info.name.startsWith("c2.android.") ||
                info.name.startsWith("OMX.google.")
            ) "sw?" else "hw?"
        }
        val parts = mutableListOf("${info.name} [$kind] $mime")
        if (caps == null) {
            parts.add("capacidades ilegíveis")
            return parts.joinToString(" · ")
        }
        val profiles = caps.profileLevels
            ?.map { "p${it.profile}/l${it.level}" }
            ?.distinct()
            .orEmpty()
        if (profiles.isNotEmpty()) {
            parts.add("perfil/nível ${profiles.joinToString(",")}")
        }
        try {
            val instances = caps.maxSupportedInstances
            if (instances > 0) parts.add("instâncias $instances")
        } catch (_: Exception) {
        }
        val features = listOf(
            android.media.MediaCodecInfo.CodecCapabilities
                .FEATURE_AdaptivePlayback to "adaptive",
            android.media.MediaCodecInfo.CodecCapabilities
                .FEATURE_TunneledPlayback to "tunneling",
            android.media.MediaCodecInfo.CodecCapabilities
                .FEATURE_SecurePlayback to "secure"
        ).filter { (feature, _) ->
            try { caps.isFeatureSupported(feature) } catch (_: Exception) { false }
        }.map { it.second }
        if (features.isNotEmpty()) {
            parts.add("recursos ${features.joinToString(",")}")
        }
        val colors = caps.colorFormats?.map { colorFormatName(it) }
            ?.distinct().orEmpty()
        if (colors.isNotEmpty()) {
            parts.add("cor ${colors.joinToString(",")}")
        }
        val vc = caps.videoCapabilities
        if (vc != null) {
            val widths = vc.supportedWidths
            val heights = vc.supportedHeights
            val unreal = (heights?.upper ?: 0) > 4320
            parts.add(
                "resolução ${widths?.lower}-${widths?.upper}x" +
                    "${heights?.lower}-${heights?.upper}" +
                    if (unreal) " (declarado irreal)" else ""
            )
            vc.supportedFrameRates?.let {
                parts.add("fps ${it.lower}-${it.upper}")
            }
            // fps na resolução que importa (720p/1080p), quando o
            // decoder declara: teto genérico esconde o limite real.
            for ((w, h) in listOf(1280 to 720, 1920 to 1080)) {
                try {
                    val fps = vc.getSupportedFrameRatesFor(w, h)
                    if (fps != null) {
                        parts.add("fps@${h}p ${trimNumber(fps.lower)}-" +
                            trimNumber(fps.upper))
                    }
                } catch (_: Exception) {
                }
            }
            vc.bitrateRange?.let {
                parts.add("bitrate ${it.lower}-${it.upper} bps")
            }
            parts.add(
                "alinhamento ${vc.widthAlignment}x${vc.heightAlignment}"
            )
        }
        val ac = caps.audioCapabilities
        if (ac != null) {
            if (ac.maxInputChannelCount > 0) {
                parts.add("canais até ${ac.maxInputChannelCount}")
            }
            val rates = ac.supportedSampleRateRanges
                ?.map { "${it.lower}-${it.upper}Hz" }
                ?.distinct().orEmpty()
            if (rates.isNotEmpty()) {
                parts.add("taxas ${rates.joinToString(",")}")
            }
            ac.bitrateRange?.let {
                parts.add("bitrate ${it.lower}-${it.upper} bps")
            }
        }
        return parts.joinToString(" · ")
    }

    private fun colorFormatName(value: Int): String = when (value) {
        android.media.MediaCodecInfo.CodecCapabilities
            .COLOR_FormatYUV420Planar -> "YUV420P"
        android.media.MediaCodecInfo.CodecCapabilities
            .COLOR_FormatYUV420SemiPlanar -> "YUV420SP"
        android.media.MediaCodecInfo.CodecCapabilities
            .COLOR_FormatYUV420Flexible -> "YUV420Flex"
        android.media.MediaCodecInfo.CodecCapabilities
            .COLOR_FormatYUVP010 -> "P010(10-bit)"
        android.media.MediaCodecInfo.CodecCapabilities
            .COLOR_FormatSurface -> "Surface"
        else -> "fmt$value"
    }

    private fun trimNumber(value: Number): String =
        if (value.toDouble() == value.toInt().toDouble()) value.toInt().toString()
        else String.format(java.util.Locale.US, "%.2f", value.toDouble())
            .trimEnd('0').trimEnd('.')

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
