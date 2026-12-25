package br.tavernadopote.poteplay

import android.app.ActivityManager
import android.content.Context
import android.graphics.Color
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.View
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.decoder.ffmpeg.FfmpegLibrary
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.DefaultAllocator
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.DefaultDashChunkSource
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.rtsp.RtspMediaSource
import androidx.media3.exoplayer.smoothstreaming.SsMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.PlayerView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import io.flutter.plugin.common.StandardMessageCodec

/**
 * Media3/ExoPlayer em SurfaceView nativa (0.1.9).
 *
 * Na TV fraca o libmpv via textura do Flutter congestionava
 * (mediacodec-copy copia cada frame pra RAM) e o zero-copy
 * derrubou o app. Aqui o MediaCodec entrega o frame direto pra
 * Surface; o Flutter só desenha os controles por cima.
 */
@OptIn(UnstableApi::class)
class Media3PlayerViewFactory(
    private val messenger: BinaryMessenger
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *> ?: emptyMap<Any, Any>()
        return Media3PlayerPlatformView(
            context,
            messenger,
            viewId,
            weakTv = params["weakTv"] == true,
            live = params["live"] == true,
            bufferMinMs = (params["bufferMinMs"] as? Number)?.toInt() ?: 15_000,
            bufferMaxMs = (params["bufferMaxMs"] as? Number)?.toInt() ?: 30_000,
            bufferStartMs = (params["bufferStartMs"] as? Number)?.toInt() ?: 2_500,
            bufferResumeMs = (params["bufferResumeMs"] as? Number)?.toInt() ?: 5_000,
            bufferTargetBytesPlan = (params["bufferTargetBytes"] as? Number)?.toInt() ?: 0,
            forceHardwareAudio = params["forceHardwareAudio"] == true
        )
    }
}

@OptIn(UnstableApi::class)
private class Media3PlayerPlatformView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    private val weakTv: Boolean,
    private val live: Boolean,
    private val bufferMinMs: Int,
    private val bufferMaxMs: Int,
    private val bufferStartMs: Int,
    private val bufferResumeMs: Int,
    private val bufferTargetBytesPlan: Int,
    private val forceHardwareAudio: Boolean
) : PlatformView, MethodChannel.MethodCallHandler, EventChannel.StreamHandler,
    Player.Listener {

    private val appContext = context.applicationContext
    private val handler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var disposed = false
    private var lastError: PlaybackException? = null
    private var currentArgs: Map<*, *>? = null
    private val externalSubtitles = mutableListOf<Map<String, String>>()

    private val trackSelector = DefaultTrackSelector(context).apply {
        // Tunneling desligado explícito: decoder+AudioTrack
        // acoplados na TV fraca são caminho de falha de init
        // sem benefício aqui (nunca foi ligado; agora é dito).
        setParameters(
            parameters.buildUpon().setTunnelingEnabled(false).build()
        )
    }
    private val loadControl: DefaultLoadControl
    private val allocator = DefaultAllocator(true, C.DEFAULT_BUFFER_SEGMENT_SIZE)

    // Diagnóstico: teto de buffer realmente configurado e RAM
    // total, pra provar na TV se a política entrou.
    private var bufferTargetBytes: Int = 0
    private var totalMemoryMb: Long? = null
    private var decoderName: String? = null
    private var audioDecoderName: String? = null
    private var tracksDirty = true
    private val player: ExoPlayer
    private val playerView: PlayerView

    private val ticker = object : Runnable {
        override fun run() {
            if (disposed) return
            sendState()
            // TV fraca: 1 estado/s basta pro HUD; 4/s disputava
            // a thread de plataforma com a composição híbrida.
            handler.postDelayed(this, if (weakTv) 1_000 else 250)
        }
    }

    init {
        loadControl = if (weakTv) {
            // Modelo SmartTube (23/12/2026): buffer FOLGADO em
            // vez de estrangulado. A contenção anterior (janela
            // 10–15 s + teto de 12 MiB priorizando tamanho)
            // rebufferizava e descartava frame na TCL. Agora:
            // janela de até 30 s, arranque 2,5 s, retomada 5 s
            // (padrão médio do SmartTube) e teto em bytes de
            // RAM/18 preso entre 24 e 64 MiB (≈51 MiB na TCL de
            // 917 MB). Piso de 15 s carrega sem olhar bytes;
            // dos 15 aos 30 s o teto em bytes manda, pra fonte
            // de bitrate alto não estourar a RAM. Sem back
            // buffer retido: buscar pra trás recarrega, RAM
            // livre vale mais nesta TV. Vale VOD e live (live
            // só carrega o que já existe no servidor).
            val am = context
                .getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            val mem = ActivityManager.MemoryInfo()
            am?.getMemoryInfo(mem)
            totalMemoryMb =
                if (mem.totalMem > 0) mem.totalMem / (1024 * 1024) else null
            // TV fraca: teto pelo livre real (diagnóstico TCL
            // 98 MB livres; 51 MiB de buffer afogava o resto).
            // Teto do RamPlan (Dart) manda; recálculo local
            // só sem plano (0), senão diagnóstico divergia.
            bufferTargetBytes = if (bufferTargetBytesPlan > 0) {
                bufferTargetBytesPlan.coerceIn(
                    6 * 1024 * 1024,
                    12 * 1024 * 1024
                )
            } else if (weakTv && mem.availMem > 0) {
                (mem.availMem / 4).coerceIn(
                    8L * 1024 * 1024,
                    16L * 1024 * 1024
                ).toInt()
            } else if (mem.totalMem > 0) {
                (mem.totalMem / 18).coerceIn(
                    24L * 1024 * 1024,
                    64L * 1024 * 1024
                ).toInt()
            } else {
                32 * 1024 * 1024
            }
            DefaultLoadControl.Builder()
                .setAllocator(allocator)
                .setBufferDurationsMs(
                    bufferMinMs,
                    bufferMaxMs,
                    bufferStartMs,
                    bufferResumeMs
                )
                .setTargetBufferBytes(bufferTargetBytes)
                .setPrioritizeTimeOverSizeThresholds(false)
                .setBackBuffer(0, false)
                .build()
        } else {
            bufferTargetBytes = 64 * 1024 * 1024
            DefaultLoadControl.Builder()
                .setAllocator(allocator)
                .setBufferDurationsMs(15_000, 50_000, 2_500, 5_000)
                .setTargetBufferBytes(bufferTargetBytes)
                .setPrioritizeTimeOverSizeThresholds(false)
                .setBackBuffer(10_000, true)
                .build()
        }
        player = ExoPlayer.Builder(context)
            .setTrackSelector(trackSelector)
            .setLoadControl(loadControl)
            .setRenderersFactory(
                DefaultRenderersFactory(context)
                    // TV fraca: PREFER, não ON. ON põe o
                    // renderer FFmpeg ATRÁS do MediaCodec — e
                    // falha de init do MediaCodecAudioRenderer
                    // (AAC na TCL, DECODER_INIT_FAILED repetido
                    // 25/12/2026) é erro de reprodução, sem
                    // queda pro renderer seguinte: o software
                    // presente nunca era tentado. PREFER põe o
                    // FFmpeg na frente do áudio (AAC/MP3/AC3/
                    // DTS por software, barato) e o MediaCodec
                    // vira reserva. Fora da TV fraca, ON.
                    .setExtensionRendererMode(
                        if (weakTv) {
                            DefaultRenderersFactory
                                .EXTENSION_RENDERER_MODE_PREFER
                        } else {
                            DefaultRenderersFactory
                                .EXTENSION_RENDERER_MODE_ON
                        }
                    )
                    .setEnableDecoderFallback(true)
                    // Áudio: hardware primeiro é a regra (modelo
                    // SmartTube), com UMA exceção provada na TCL:
                    // o decoder AAC de hardware falhou ao iniciar
                    // (ERROR_CODE_DECODER_INIT_FAILED, mp4a.40.2
                    // 48 kHz, foto 22/12/2026). Sem reserva libmpv
                    // na TV, repetir hardware primeiro no AAC
                    // arrisca não tocar nada; AAC/MP3 em software
                    // é barato e o decoder que engajou vai pro
                    // diagnóstico. Software PRIMEIRO, nunca só
                    // software: filtrar o hardware fora deixava a
                    // lista sem reserva e, com RAM crítica
                    // (99–152 MB livres, log 25/12/2026), o
                    // decoder de software falhando ao iniciar
                    // repetia DECODER_INIT_FAILED fonte após
                    // fonte. Com a lista completa ordenada, o
                    // fallback de decoder tenta o hardware em
                    // seguida. AC3/DTS e vídeo seguem hardware
                    // (DEFAULT). Forçar hardware de volta é ajuste
                    // fino nomeado pra subcategoria Avançado
                    // (forceHardwareAudio, desligado por padrão).
                    .setMediaCodecSelector { mimeType, secure, tunneling ->
                        if (weakTv && !forceHardwareAudio &&
                            (mimeType == MimeTypes.AUDIO_AAC ||
                                mimeType == MimeTypes.AUDIO_MPEG)
                        ) {
                            // Ordena software na frente e mantém
                            // o hardware atrás como reserva do
                            // fallback — nunca lista só-software.
                            MediaCodecSelector.PREFER_SOFTWARE
                                .getDecoderInfos(mimeType, secure, tunneling)
                        } else {
                            MediaCodecSelector.DEFAULT
                                .getDecoderInfos(mimeType, secure, tunneling)
                        }
                    }
            )
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                    .build(),
                true
            )
            .setHandleAudioBecomingNoisy(true)
            .build()
        playerView = PlayerView(context).apply {
            useController = false
            setShowBuffering(PlayerView.SHOW_BUFFERING_NEVER)
            // SurfaceView de verdade: frame fora da composição da UI.
            // É o padrão do PlayerView (surface_type só muda via XML;
            // não existe setSurfaceType programático no Media3).
            resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
            setBackgroundColor(Color.BLACK)
            keepScreenOn = true
            isFocusable = false
            isFocusableInTouchMode = false
            this.player = this@Media3PlayerPlatformView.player
        }
        player.addListener(this)
        player.addAnalyticsListener(object : AnalyticsListener {
            override fun onVideoDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializationDurationMs: Long
            ) {
                this@Media3PlayerPlatformView.decoderName = decoderName
            }

            override fun onAudioDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializationDurationMs: Long
            ) {
                this@Media3PlayerPlatformView.audioDecoderName = decoderName
            }
        })
        MethodChannel(messenger, "poteplay/media3/$viewId")
            .setMethodCallHandler(this)
        EventChannel(messenger, "poteplay/media3/$viewId/events")
            .setStreamHandler(this)
        handler.post(ticker)
    }

    override fun getView(): View = playerView

    override fun dispose() {
        if (disposed) return
        disposed = true
        handler.removeCallbacksAndMessages(null)
        player.removeListener(this)
        // Sair limpo: para, solta a mídia e a superfície antes
        // de liberar — decoder/surface pendurados na saída eram
        // suspeitos do reinício da TCL ao fechar o player.
        player.playWhenReady = false
        player.stop()
        player.clearMediaItems()
        playerView.player = null
        player.release()
        decoderName = null
        audioDecoderName = null
        eventSink = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        tracksDirty = true
        sendState()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "open" -> {
                    val args = call.arguments as? Map<*, *>
                        ?: throw IllegalArgumentException("open sem argumentos")
                    open(args)
                }
                "play" -> player.play()
                "pause" -> player.pause()
                "playOrPause" -> if (player.isPlaying) player.pause() else player.play()
                "stop" -> {
                    player.stop()
                    player.clearMediaItems()
                }
                "seek" -> player.seekTo((call.arguments as? Number)?.toLong() ?: 0L)
                "setRate" -> {
                    val speed = (call.arguments as? Number)?.toFloat() ?: 1f
                    player.playbackParameters = PlaybackParameters(speed)
                }
                "setVolume" -> {
                    val percent = (call.arguments as? Number)?.toFloat() ?: 100f
                    player.volume = (percent / 100f).coerceIn(0f, 1f)
                }
                "setAudioTrack" -> setTrack(C.TRACK_TYPE_AUDIO, call.arguments as? String)
                "setSubtitleTrack" -> setTrack(C.TRACK_TYPE_TEXT, call.arguments as? String)
                "setVideoTrack" -> setTrack(C.TRACK_TYPE_VIDEO, call.arguments as? String)
                "addSubtitle" -> {
                    val args = call.arguments as? Map<*, *>
                        ?: throw IllegalArgumentException("addSubtitle sem argumentos")
                    addSubtitle(args)
                }
                "setResizeMode" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    setResizeMode(
                        args["mode"] as? String ?: "fit",
                        (args["zoom"] as? Number)?.toFloat() ?: 1f
                    )
                }
                "setSubtitleStyle" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    setSubtitleStyle(args)
                }
                "dispose" -> dispose()
                else -> {
                    result.notImplemented()
                    return
                }
            }
            sendState()
            result.success(null)
        } catch (e: Exception) {
            result.error("media3_error", e.message, null)
        }
    }

    private fun open(args: Map<*, *>) {
        currentArgs = args
        lastError = null
        // Decoder da fonte anterior não vaza pro diagnóstico
        // desta: até engajar, o diagnóstico diz que não engajou.
        decoderName = null
        audioDecoderName = null
        tracksDirty = true
        externalSubtitles.clear()
        val subs = args["subtitles"] as? List<*> ?: emptyList<Any>()
        for (sub in subs) {
            val map = sub as? Map<*, *> ?: continue
            externalSubtitles.add(
                mapOf(
                    "url" to (map["url"] as? String ?: ""),
                    "title" to (map["title"] as? String ?: ""),
                    "language" to (map["language"] as? String ?: "")
                )
            )
        }
        val quality = args["quality"] as? String ?: "auto"
        // Um limitador só (modelo SmartTube, 23/12/2026): a
        // resolução escolhida na fonte. A fila automática da TV
        // já corta fonte acima de 1080p (capSourcesForWeakTv) e
        // aqui o TrackSelector só segura o TAMANHO da variante
        // adaptativa (HLS/DASH) no mesmo teto — sem teto de
        // bitrate nem de fps decidindo a mesma coisa por cima e
        // rejeitando a faixa boa. "Leve" é 720p; na TV nem
        // "alta" libera 4K (decoder da TCL não aguenta).
        val preferredMaxHeight =
            (args["preferredMaxHeight"] as? Number)?.toInt() ?: 0
        val declaredSourceHeight =
            (args["declaredSourceHeight"] as? Number)?.toInt() ?: 0
        val maxWidth: Int
        val maxHeight: Int
        when {
            // Manual 1080p confirmado na TV fraca: o teto
            // adaptativo acompanha a fonte escolhida, mas
            // bitrate/fps abaixo continuam duros. Automático
            // nunca chega aqui acima de 720p (fila Dart).
            weakTv && declaredSourceHeight in 721..1080 -> {
                maxWidth = 1920; maxHeight = 1080
            }
            quality == "leve" || preferredMaxHeight in 1..720 -> {
                maxWidth = 1280; maxHeight = 720
            }
            weakTv || preferredMaxHeight in 721..1080 -> {
                maxWidth = 1920; maxHeight = 1080
            }
            else -> {
                maxWidth = Int.MAX_VALUE; maxHeight = Int.MAX_VALUE
            }
        }
        trackSelector.parameters = trackSelector.parameters.buildUpon()
            .clearOverrides()
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            .setMaxVideoSize(maxWidth, maxHeight)
            // TV fraca: teto de bitrate/fps na variante
            // adaptativa (reinício da TCL em anime
            // 25/12/2026) — 1080p de bitrate alto/60fps
            // estoura decoder e RAM mesmo "cabendo" no
            // tamanho. Fonte progressiva única segue a
            // escolha da fila automática (720p/AVC).
            .setMaxVideoBitrate(
                if (weakTv) 8_000_000 else Int.MAX_VALUE
            )
            .setMaxVideoFrameRate(if (weakTv) 30 else Int.MAX_VALUE)
            // Limite duro na TV fraca: sem isto o Media3 pode
            // exceder tamanho/bitrate/fps "se necessário" e a
            // variante pesada entra mesmo com teto declarado —
            // erro/troca de fonte é melhor que reiniciar a TV.
            .setExceedVideoConstraintsIfNecessary(!weakTv)
            .setPreferredAudioLanguage(args["audioLanguage"] as? String)
            .setPreferredTextLanguage(args["subtitleLanguage"] as? String)
            .build()
        val speed = (args["speed"] as? Number)?.toFloat() ?: 1f
        player.playbackParameters = PlaybackParameters(speed)
        val volume = (args["volume"] as? Number)?.toFloat() ?: 100f
        player.volume = (volume / 100f).coerceIn(0f, 1f)
        player.setMediaSource(buildMediaSource(args), 0L)
        player.prepare()
        player.playWhenReady = false
    }

    private fun buildMediaSource(args: Map<*, *>): androidx.media3.exoplayer.source.MediaSource {
        val url = args["url"] as? String
            ?: throw IllegalArgumentException("open sem url")
        val headers = (args["headers"] as? Map<*, *>) ?: emptyMap<Any, Any>()
        val headerMap = mutableMapOf<String, String>()
        var userAgent: String? = null
        for ((key, value) in headers) {
            val name = key.toString()
            if (name.equals("User-Agent", ignoreCase = true)) {
                userAgent = value.toString()
            } else {
                headerMap[name] = value.toString()
            }
        }
        val httpFactory = DefaultHttpDataSource.Factory()
            .setUserAgent(userAgent ?: "PotePlay")
            .setDefaultRequestProperties(headerMap)
            .setConnectTimeoutMs(15_000)
            .setReadTimeoutMs(15_000)
            .setAllowCrossProtocolRedirects(true)
        // DefaultDataSource roteia http/https pro factory acima
        // e file/content/asset pro leitor interno do Media3:
        // mídia local também não depende de player do aparelho.
        val dataSourceFactory = DefaultDataSource.Factory(
            appContext,
            httpFactory
        )
        val mediaItem = MediaItem.Builder()
            .setUri(Uri.parse(url))
            .setSubtitleConfigurations(
                externalSubtitles.filter { it["url"]!!.isNotEmpty() }.map { sub ->
                    MediaItem.SubtitleConfiguration.Builder(Uri.parse(sub["url"]))
                        .setMimeType(subtitleMimeType(sub["url"]!!))
                        .setLanguage(sub["language"]!!.ifEmpty { null })
                        .setLabel(sub["title"]!!.ifEmpty { null })
                        .setSelectionFlags(0)
                        .build()
                }
            )
            .apply {
                if (live) {
                    setLiveConfiguration(
                        MediaItem.LiveConfiguration.Builder()
                            .setTargetOffsetMs(10_000)
                            .build()
                    )
                }
            }
            .build()
        val lower = url.lowercase().substringBefore('?')
        // TV fraca: 1 retry de carga e desce pra próxima fonte —
        // insistir na fonte morta segurava a tela congelada
        // (análise 25/12/2026). A política mora na fábrica de
        // MediaSource nesta versão do Media3, não no Builder do
        // ExoPlayer (CI 143). Tunneling segue desligado (padrão;
        // nunca foi ligado aqui).
        val loadErrorPolicy =
            DefaultLoadErrorHandlingPolicy(if (weakTv) 1 else 3)
        return when {
            lower.startsWith("rtsp://") || lower.startsWith("rtsps://") ->
                RtspMediaSource.Factory()
                    .setTimeoutMs(15_000)
                    .createMediaSource(mediaItem)
            lower.endsWith(".ism") || lower.endsWith(".isml") ||
                lower.contains(".ism/") || lower.contains(".isml/") ->
                SsMediaSource.Factory(dataSourceFactory)
                    .setLoadErrorHandlingPolicy(loadErrorPolicy)
                    .createMediaSource(mediaItem)
            lower.endsWith(".m3u8") ->
                HlsMediaSource.Factory(dataSourceFactory)
                    .setAllowChunklessPreparation(true)
                    .setLoadErrorHandlingPolicy(loadErrorPolicy)
                    .createMediaSource(mediaItem)
            lower.endsWith(".mpd") ->
                DashMediaSource.Factory(
                    DefaultDashChunkSource.Factory(dataSourceFactory),
                    dataSourceFactory
                ).setLoadErrorHandlingPolicy(loadErrorPolicy)
                    .createMediaSource(mediaItem)
            else ->
                ProgressiveMediaSource.Factory(
                    dataSourceFactory,
                    DefaultExtractorsFactory()
                        .setConstantBitrateSeekingEnabled(true)
                ).setLoadErrorHandlingPolicy(loadErrorPolicy)
                    .createMediaSource(mediaItem)
        }
    }

    private fun subtitleMimeType(url: String): String {
        val lower = url.lowercase().substringBefore('?')
        return when {
            lower.endsWith(".vtt") -> MimeTypes.TEXT_VTT
            lower.endsWith(".ass") || lower.endsWith(".ssa") -> MimeTypes.TEXT_SSA
            lower.endsWith(".ttml") || lower.endsWith(".dfxp") -> MimeTypes.APPLICATION_TTML
            else -> MimeTypes.APPLICATION_SUBRIP
        }
    }

    private fun addSubtitle(args: Map<*, *>) {
        val base = currentArgs ?: return
        val url = args["url"] as? String ?: return
        if (externalSubtitles.none { it["url"] == url }) {
            externalSubtitles.add(
                mapOf(
                    "url" to url,
                    "title" to (args["title"] as? String ?: ""),
                    "language" to (args["language"] as? String ?: "")
                )
            )
        }
        // Legenda externa entra remontando o item na mesma posição;
        // o ExoPlayer não adiciona faixa solta depois do prepare.
        val position = player.currentPosition
        val wasPlaying = player.playWhenReady
        player.setMediaSource(buildMediaSource(base), position)
        player.prepare()
        player.playWhenReady = wasPlaying
        if (args["select"] == true) {
            // A faixa nova aparece no próximo onTracksChanged; o
            // Dart reaplica a preferência pelo título/idioma.
            handler.postDelayed({
                selectSubtitleByLabel(args["title"] as? String)
            }, 600)
        }
    }

    private fun selectSubtitleByLabel(label: String?) {
        if (label.isNullOrEmpty() || disposed) return
        for ((groupIndex, group) in player.currentTracks.groups.withIndex()) {
            if (group.type != C.TRACK_TYPE_TEXT) continue
            for (trackIndex in 0 until group.length) {
                if (group.getTrackFormat(trackIndex).label == label) {
                    setTrack(C.TRACK_TYPE_TEXT, "$groupIndex:$trackIndex")
                    return
                }
            }
        }
    }

    private fun setTrack(type: Int, id: String?) {
        val builder = trackSelector.parameters.buildUpon()
        if (id == null || id == "auto") {
            builder.clearOverridesOfType(type)
            builder.setTrackTypeDisabled(type, false)
        } else if (id == "no") {
            builder.clearOverridesOfType(type)
            builder.setTrackTypeDisabled(type, true)
        } else {
            val parts = id.split(":")
            val groupIndex = parts.getOrNull(0)?.toIntOrNull() ?: return
            val trackIndex = parts.getOrNull(1)?.toIntOrNull() ?: return
            val group = player.currentTracks.groups.getOrNull(groupIndex) ?: return
            if (group.type != type || trackIndex !in 0 until group.length) return
            builder.clearOverridesOfType(type)
            builder.setTrackTypeDisabled(type, false)
            builder.addOverride(
                TrackSelectionOverride(group.mediaTrackGroup, listOf(trackIndex))
            )
        }
        trackSelector.parameters = builder.build()
    }

    private fun setResizeMode(mode: String, zoom: Float) {
        playerView.resizeMode = when (mode) {
            "fill" -> AspectRatioFrameLayout.RESIZE_MODE_ZOOM
            "stretch" -> AspectRatioFrameLayout.RESIZE_MODE_FILL
            else -> AspectRatioFrameLayout.RESIZE_MODE_FIT
        }
        val z = zoom.coerceIn(1f, 2f)
        playerView.scaleX = z
        playerView.scaleY = z
    }

    private fun setSubtitleStyle(args: Map<*, *>) {
        val size = (args["size"] as? Number)?.toFloat() ?: 55f
        val color = try {
            Color.parseColor(args["color"] as? String ?: "#FFFFFF")
        } catch (_: Exception) {
            Color.WHITE
        }
        val background = args["background"] == true
        playerView.subtitleView?.apply {
            setStyle(
                CaptionStyleCompat(
                    color,
                    if (background) Color.argb(176, 0, 0, 0) else Color.TRANSPARENT,
                    Color.TRANSPARENT,
                    if (background) CaptionStyleCompat.EDGE_TYPE_NONE
                    else CaptionStyleCompat.EDGE_TYPE_OUTLINE,
                    Color.BLACK,
                    null
                )
            )
            // sub-font-size do mpv ~55 = padrão; fração da altura.
            setFractionalTextSize((size / 55f * 0.0533f).coerceIn(0.03f, 0.10f))
        }
    }

    override fun onPlaybackStateChanged(playbackState: Int) = sendState()
    override fun onIsPlayingChanged(isPlaying: Boolean) = sendState()
    override fun onTracksChanged(tracks: Tracks) {
        tracksDirty = true
        sendState()
    }
    override fun onVideoSizeChanged(videoSize: VideoSize) = sendState()
    override fun onPlayerError(error: PlaybackException) {
        lastError = error
        sendState()
    }

    // Diagnóstico autossuficiente: FFmpeg do pacote presente?
    // Decoders AAC do aparelho, em ordem de tentativa, com
    // software/hardware — prova se o fallback interno existe
    // nesta ABI (armeabi-v7a da TCL) ou é só promessa.
    private var audioCodecsCache: String? = null
    private fun audioCodecsReport(): String {
        audioCodecsCache?.let { return it }
        // Referência direta (não reflexão): a classe entra
        // no dex por uso real e o diagnóstico separa classe
        // presente de .so que não carregou nesta ABI.
        val ffmpeg = try {
            if (FfmpegLibrary.isAvailable()) {
                "FFmpeg do pacote disponível" +
                    (FfmpegLibrary.getVersion()?.let { " ($it)" } ?: "")
            } else {
                "FFmpeg do pacote INDISPONÍVEL nesta ABI " +
                    "(classe presente, libffmpegJNI não carregou)"
            }
        } catch (e: Throwable) {
            "FFmpeg do pacote erro ao carregar: " +
                e.javaClass.simpleName
        }
        val aac = try {
            MediaCodecSelector.PREFER_SOFTWARE.getDecoderInfos(
                MimeTypes.AUDIO_AAC, false, false
            ).joinToString(" > ") {
                it.name + if (it.hardwareAccelerated) " (hw)" else " (sw)"
            }.ifEmpty { "nenhum" }
        } catch (_: Exception) { "?" }
        val report = "$ffmpeg · AAC do aparelho: $aac"
        audioCodecsCache = report
        return report
    }

    private fun trackMaps(type: Int): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        for ((groupIndex, group) in player.currentTracks.groups.withIndex()) {
            if (group.type != type) continue
            for (trackIndex in 0 until group.length) {
                if (!group.isTrackSupported(trackIndex)) continue
                val format: Format = group.getTrackFormat(trackIndex)
                out.add(
                    mapOf(
                        "id" to "$groupIndex:$trackIndex",
                        "label" to format.label,
                        "language" to format.language,
                        "codec" to (format.codecs ?: format.sampleMimeType),
                        "width" to format.width.takeIf { it > 0 },
                        "height" to format.height.takeIf { it > 0 },
                        "bitrate" to format.bitrate.takeIf { it > 0 },
                        "frameRate" to format.frameRate.takeIf { it > 0 },
                        "channelCount" to format.channelCount.takeIf { it > 0 },
                        "sampleRate" to format.sampleRate.takeIf { it > 0 },
                        "isDefault" to
                            (format.selectionFlags and C.SELECTION_FLAG_DEFAULT != 0)
                    )
                )
            }
        }
        return out
    }

    private fun selectedId(type: Int): String? {
        for ((groupIndex, group) in player.currentTracks.groups.withIndex()) {
            if (group.type != type) continue
            for (trackIndex in 0 until group.length) {
                if (group.isTrackSelected(trackIndex)) {
                    return "$groupIndex:$trackIndex"
                }
            }
        }
        return null
    }

    private fun sendState() {
        val sink = eventSink ?: return
        if (disposed) return
        val duration = player.duration
        val videoSize = player.videoSize
        // Faixas só quando mudam: montar 3 listas de mapas a
        // cada tick alocava à toa na TV fraca.
        val includeTracks = tracksDirty
        tracksDirty = false
        val am = playerView.context
            .getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val mem = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(mem)
        val runtime = Runtime.getRuntime()
        sink.success(
            mapOf(
                "playing" to player.isPlaying,
                "buffering" to
                    (player.playbackState == Player.STATE_BUFFERING || player.isLoading),
                "positionMs" to player.currentPosition.coerceAtLeast(0),
                "durationMs" to if (duration == C.TIME_UNSET) 0L else duration,
                "bufferedMs" to player.bufferedPosition.coerceAtLeast(0),
                "volume" to (player.volume * 100f).toDouble(),
                "videoWidth" to videoSize.width.takeIf { it > 0 },
                "videoHeight" to videoSize.height.takeIf { it > 0 },
                "tracksIncluded" to includeTracks,
                "videoTracks" to
                    if (includeTracks) trackMaps(C.TRACK_TYPE_VIDEO)
                    else emptyList(),
                "audioTracks" to
                    if (includeTracks) trackMaps(C.TRACK_TYPE_AUDIO)
                    else emptyList(),
                "subtitleTracks" to
                    if (includeTracks) trackMaps(C.TRACK_TYPE_TEXT)
                    else emptyList(),
                "decoderName" to decoderName,
                "audioDecoderName" to audioDecoderName,
                "audioPolicy" to if (weakTv && !forceHardwareAudio) {
                    "FFmpeg primeiro no áudio (PREFER), MediaCodec " +
                        "reserva; tunneling desligado"
                } else {
                    "hardware primeiro"
                },
                "audioCodecs" to audioCodecsReport(),
                "bufferBytes" to allocator.totalBytesAllocated,
                "bufferTargetBytes" to bufferTargetBytes,
                "bufferMinMs" to bufferMinMs,
                "bufferMaxMs" to bufferMaxMs,
                "totalMemoryMb" to totalMemoryMb,
                "availableMemoryMb" to
                    if (mem.availMem > 0) mem.availMem / (1024 * 1024) else null,
                "lowMemory" to mem.lowMemory,
                "heapUsedMb" to
                    (runtime.totalMemory() - runtime.freeMemory()) / (1024 * 1024),
                "droppedFrames" to
                    player.videoDecoderCounters?.droppedBufferCount,
                "selectedVideoId" to selectedId(C.TRACK_TYPE_VIDEO),
                "selectedAudioId" to selectedId(C.TRACK_TYPE_AUDIO),
                "selectedSubtitleId" to selectedId(C.TRACK_TYPE_TEXT),
                "subtitlesOff" to
                    trackSelector.parameters.disabledTrackTypes.contains(C.TRACK_TYPE_TEXT),
                "completed" to (player.playbackState == Player.STATE_ENDED),
                "errorCode" to lastError?.errorCodeName,
                "errorMessage" to lastError?.message
            )
        )
    }
}
