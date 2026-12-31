package br.tavernadopote.poteplay

import android.app.ActivityManager
import android.content.Context
import android.graphics.Color
import android.net.Uri
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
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
    private var videoDecoderRoute: String? = null
    private var videoDecoderInitMs: Long? = null
    private var audioDecoderName: String? = null
    private var audioDecoderInitMs: Long? = null
    private var openStartedAtMs: Long = 0L
    private var timeToFirstFrameMs: Long? = null
    private var lastErrorDetail: String? = null
    // Vídeo preto com áudio (TCL 0.2.7): decoder engajar não
    // prova frame na tela. Primeiro frame renderizado +
    // superfície válida + faixa selecionada separam faixa
    // deselecionada, decoder sem apresentar e Surface morta.
    private var firstFrameRendered = false
    private var surfaceCreatedCount = 0
    private var surfaceDestroyedCount = 0
    private var surfaceChangedReport = "nunca"
    private var videoSizeChangedReport = "nunca"
    private var surfaceCallback: SurfaceHolder.Callback? = null
    private var tracksDirty = true
    private var player: ExoPlayer
    private val playerView: PlayerView
    private val viewContext: Context = context
    // Resgate FFmpeg em runtime (log TCL 0.2.8): o AAC da TV
    // só tem decoder MediaCodec de software (c2.android.aac) e
    // ele falhou DEPOIS de reivindicar a faixa
    // (MediaCodecAudioRenderer ERROR_CODE_DECODING_FAILED).
    // Com EXTENSION_RENDERER_MODE_ON o FFmpeg fica atrás do
    // renderer inteiro e nunca é tentado quando o MediaCodec
    // diz que suporta mas quebra tocando. O resgate recria o
    // ExoPlayer uma vez, na mesma fonte/posição, com o FFmpeg
    // na frente só do áudio; a sessão do player lembra pra
    // próxima fonte não repetir a falha nem a recriação.
    private var playerPreferFfmpegAudio = false
    private var ffmpegAudioRescueForSession = false
    private var audioRescueReport: String? = null
    private val analyticsListener = object : AnalyticsListener {
        override fun onVideoDecoderInitialized(
            eventTime: AnalyticsListener.EventTime,
            decoderName: String,
            initializationDurationMs: Long
        ) {
            this@Media3PlayerPlatformView.decoderName = decoderName
            videoDecoderInitMs = initializationDurationMs
            videoDecoderRoute = lookupDecoderRoute(decoderName, isVideo = true)
        }

        override fun onRenderedFirstFrame(
            eventTime: AnalyticsListener.EventTime,
            output: Any,
            renderTimeMs: Long
        ) {
            firstFrameRendered = true
            if (openStartedAtMs > 0L && timeToFirstFrameMs == null) {
                timeToFirstFrameMs =
                    (SystemClock.elapsedRealtime() - openStartedAtMs)
                        .coerceAtLeast(0L)
            }
            sendState(full = true)
        }

        override fun onAudioDecoderInitialized(
            eventTime: AnalyticsListener.EventTime,
            decoderName: String,
            initializationDurationMs: Long
        ) {
            this@Media3PlayerPlatformView.audioDecoderName = decoderName
            audioDecoderInitMs = initializationDurationMs
        }
    }

    private var tickCount = 0
    private val ticker = object : Runnable {
        override fun run() {
            if (disposed) return
            tickCount++
            // Tick leve na maioria das vezes; diagnóstico
            // pesado (Surface, memória, PSS) a cada 5 ticks.
            // Pausado e sem erro, o listener já cobre mudança:
            // não acordar a thread de plataforma à toa.
            if (player.playWhenReady || player.isLoading || lastError != null) {
                sendState(full = tickCount % 5 == 0)
            }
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
                    8 * 1024 * 1024,
                    24 * 1024 * 1024
                )
            } else if (weakTv && mem.availMem > 0) {
                (mem.availMem / 4).coerceIn(
                    8L * 1024 * 1024,
                    24L * 1024 * 1024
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
        player = buildPlayer(preferFfmpegAudio = false)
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
            // Nenhum filho do PlayerView pode roubar o D-pad
            // do HUD Flutter (foco invisível na TCL).
            descendantFocusability = ViewGroup.FOCUS_BLOCK_DESCENDANTS
            this.player = this@Media3PlayerPlatformView.player
        }
        // Ciclo de vida da Surface no diagnóstico: separa
        // decoder que nunca nasceu de Surface que nunca
        // existiu/foi destruída sob o PlatformView. Só conta
        // e mede; quem liga/desliga a saída é o PlayerView.
        (playerView.videoSurfaceView as? SurfaceView)?.holder?.let { holder ->
            val callback = object : SurfaceHolder.Callback {
                override fun surfaceCreated(holder: SurfaceHolder) {
                    surfaceCreatedCount++
                    sendState()
                }

                override fun surfaceChanged(
                    holder: SurfaceHolder,
                    format: Int,
                    width: Int,
                    height: Int
                ) {
                    surfaceChangedReport = "${width}x$height"
                    sendState()
                }

                override fun surfaceDestroyed(holder: SurfaceHolder) {
                    surfaceDestroyedCount++
                    sendState()
                }
            }
            surfaceCallback = callback
            holder.addCallback(callback)
        }
        player.addListener(this)
        player.addAnalyticsListener(analyticsListener)
        MethodChannel(messenger, "poteplay/media3/$viewId")
            .setMethodCallHandler(this)
        EventChannel(messenger, "poteplay/media3/$viewId/events")
            .setStreamHandler(this)
        handler.post(ticker)
    }

    override fun getView(): View = playerView

    private fun buildPlayer(preferFfmpegAudio: Boolean): ExoPlayer {
        return ExoPlayer.Builder(viewContext)
            .setTrackSelector(trackSelector)
            .setLoadControl(loadControl)
            .setRenderersFactory(
                DefaultRenderersFactory(viewContext)
                    // ON por padrão, como na 0.2.0 que tocava
                    // liso na TCL: MediaCodec primeiro e FFmpeg
                    // do pacote só pro codec que o aparelho não
                    // tem (AC3/EAC3/DTS/TrueHD). PREFER como
                    // padrão (0.2.5c+) punha decode de áudio por
                    // software na frente de TODO áudio, disputando
                    // CPU/RAM com o vídeo. PREFER aqui só nasce
                    // no resgate: MediaCodec de áudio reivindicou
                    // a faixa e falhou tocando (AAC software da
                    // TCL, log 0.2.8) — aí o FFmpeg é a única
                    // rota que resta pra mesma fonte.
                    .setExtensionRendererMode(
                        if (preferFfmpegAudio) {
                            DefaultRenderersFactory
                                .EXTENSION_RENDERER_MODE_PREFER
                        } else {
                            DefaultRenderersFactory
                                .EXTENSION_RENDERER_MODE_ON
                        }
                    )
                    .setEnableDecoderFallback(true)
                    // Sistema inteligente de codecs: hardware
                    // do fabricante do SoC/TV primeiro (OMX.MS
                    // na TCL, OMX.MTK/c2.mtk, c2.amlogic,
                    // c2.qti, c2.exynos etc.), depois hardware
                    // de plataforma, software do fabricante e
                    // software da plataforma. Vale vídeo
                    // (AVC/HEVC/VP9/AV1) e áudio (AC3/EAC3/
                    // AAC/MP3/DTS...). Na TV fraca, vídeo por
                    // software sai da lista: sem hardware, a
                    // fonte falha nomeada e a fila desce.
                    // No modo ON o FFmpeg fica atrás do
                    // renderer MediaCodec inteiro: só entra
                    // sem decoder MediaCodec pra faixa, ou no
                    // resgate acima. forceHardwareAudio
                    // virou compatibilidade de ajuste antigo;
                    // hardware primeiro agora é a regra geral.
                    .setMediaCodecSelector(CodecPolicy.selector(weakTv))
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
        }

    override fun dispose() {
        if (disposed) return
        disposed = true
        handler.removeCallbacksAndMessages(null)
        player.removeListener(this)
        player.removeAnalyticsListener(analyticsListener)
        // Sair limpo: para, solta a mídia e a superfície antes
        // de liberar — decoder/surface pendurados na saída eram
        // suspeitos do reinício da TCL ao fechar o player.
        player.playWhenReady = false
        player.stop()
        player.clearMediaItems()
        surfaceCallback?.let { callback ->
            (playerView.videoSurfaceView as? SurfaceView)
                ?.holder?.removeCallback(callback)
        }
        surfaceCallback = null
        playerView.player = null
        player.release()
        decoderName = null
        videoDecoderRoute = null
        videoDecoderInitMs = null
        audioDecoderName = null
        audioDecoderInitMs = null
        timeToFirstFrameMs = null
        lastErrorDetail = null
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

    private fun open(
        args: Map<*, *>,
        startPositionMs: Long = 0L,
        startPlayWhenReady: Boolean = false
    ) {
        // Sessão já provou que o MediaCodec de áudio quebra:
        // nasce direto com FFmpeg na frente, sem repetir a
        // falha/recriação a cada fonte da fila.
        if (ffmpegAudioRescueForSession && !playerPreferFfmpegAudio) {
            rebuildPlayer(preferFfmpegAudio = true)
        }
        currentArgs = args
        lastError = null
        lastErrorDetail = null
        // Decoder da fonte anterior não vaza pro diagnóstico
        // desta: até engajar, o diagnóstico diz que não engajou.
        decoderName = null
        videoDecoderRoute = null
        videoDecoderInitMs = null
        audioDecoderName = null
        audioDecoderInitMs = null
        openStartedAtMs = SystemClock.elapsedRealtime()
        timeToFirstFrameMs = null
        firstFrameRendered = false
        videoSizeChangedReport = "nunca"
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
            // Preferência, nunca rejeição da única faixa.
            // Regressão pós-0.2.0 (áudio tocando, vídeo preto
            // na TCL 0.2.7, fonte BXStream): teto duro de
            // tamanho/bitrate/fps com
            // exceedVideoConstraintsIfNecessary=false
            // DESELECIONA a faixa de vídeo quando a fonte real
            // passa do declarado (ex.: rotulada 720p, arquivo
            // 1080p; ou >8 Mbps/30 fps) — sobra só o áudio,
            // sem erro nenhum. Na 0.2.0 não havia teto de
            // bitrate/fps e exceder era permitido: tamanho
            // aqui só escolhe variante adaptativa; quem barra
            // fonte pesada é a fila Dart, antes de abrir.
            // Exatamente como na 0.2.0: sem preferência de
            // bitrate/fps por cima da fonte escolhida. Mesmo
            // com exceed=true, 8 Mbps/30 fps podia rebaixar a
            // variante adaptativa (HLS/DASH) sem a fila Dart
            // saber; contenção é escolha de fonte, não um
            // segundo limitador escondido no TrackSelector.
            .setMaxVideoBitrate(Int.MAX_VALUE)
            .setMaxVideoFrameRate(Int.MAX_VALUE)
            .setExceedVideoConstraintsIfNecessary(true)
            .setPreferredAudioLanguage(args["audioLanguage"] as? String)
            .setPreferredTextLanguage(args["subtitleLanguage"] as? String)
            .build()
        val speed = (args["speed"] as? Number)?.toFloat() ?: 1f
        player.playbackParameters = PlaybackParameters(speed)
        val volume = (args["volume"] as? Number)?.toFloat() ?: 100f
        player.volume = (volume / 100f).coerceIn(0f, 1f)
        player.setMediaSource(buildMediaSource(args), startPositionMs)
        player.prepare()
        player.playWhenReady = startPlayWhenReady
    }

    private fun rebuildPlayer(preferFfmpegAudio: Boolean) {
        val old = player
        old.removeListener(this)
        old.removeAnalyticsListener(analyticsListener)
        old.playWhenReady = false
        old.stop()
        old.clearMediaItems()
        // Solta o decoder antigo ANTES de nascer o novo: na TV
        // de 917 MB dois ExoPlayer vivos disputam a RAM que o
        // resgate tenta salvar. A SurfaceView é a mesma; só o
        // dono troca.
        playerView.player = null
        old.release()
        player = buildPlayer(preferFfmpegAudio)
        playerPreferFfmpegAudio = preferFfmpegAudio
        player.addListener(this)
        player.addAnalyticsListener(analyticsListener)
        playerView.player = player
    }

    private fun isAudioDecoderFailure(error: PlaybackException): Boolean {
        if (error.errorCode != PlaybackException.ERROR_CODE_DECODING_FAILED &&
            error.errorCode != PlaybackException.ERROR_CODE_DECODER_INIT_FAILED &&
            error.errorCode !=
                PlaybackException.ERROR_CODE_DECODING_FORMAT_EXCEEDS_CAPABILITIES
        ) {
            return false
        }
        val chain = generateSequence<Throwable>(error) { it.cause }
            .joinToString(" ") {
                "${it.javaClass.name} ${it.message ?: ""}"
            }
        if (chain.contains("MediaCodecVideoRenderer")) return false
        return chain.contains("MediaCodecAudioRenderer") ||
            chain.contains("audio/mp4a-latm") ||
            chain.contains("audio/mpeg") ||
            chain.contains("audio/ac3") ||
            chain.contains("audio/eac3") ||
            chain.contains("audio/vnd.dts") ||
            chain.contains("audio/true-hd")
    }

    // True se o erro foi absorvido pelo resgate e NÃO deve
    // descer a fila de fontes: a mesma fonte reabre com
    // FFmpeg decodificando o áudio, mesma posição.
    private fun tryFfmpegAudioRescue(error: PlaybackException): Boolean {
        if (disposed || ffmpegAudioRescueForSession) return false
        val args = currentArgs ?: return false
        if (!isAudioDecoderFailure(error)) return false
        val ffmpegAvailable = try {
            FfmpegLibrary.isAvailable()
        } catch (_: Throwable) {
            false
        }
        if (!ffmpegAvailable) return false
        val position = player.currentPosition.coerceAtLeast(0)
        val wasPlaying = player.playWhenReady
        ffmpegAudioRescueForSession = true
        audioRescueReport =
            "resgate FFmpeg após falha do MediaCodec de áudio " +
                "(${error.errorCodeName}), mesma fonte/posição"
        rebuildPlayer(preferFfmpegAudio = true)
        open(args, position, wasPlaying)
        // O renderer FFmpeg não anuncia decoder pelo
        // AnalyticsListener; o diagnóstico nomeia a rota.
        audioDecoderName = "FFmpeg do pacote (resgate)"
        return true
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
        // Retry padrão do Media3 (3), como na 0.2.0. O corte
        // pra 1 na TV fraca transformava soluço de rede
        // (IO_NETWORK no log BXStream 0.2.7) em troca de fonte:
        // derrubar e recriar decoder/superfície custa muito
        // mais RAM/CPU nesta TV do que repetir a carga na
        // mesma fonte. Fonte morta ainda falha e desce a fila;
        // só não desce no primeiro soluço.
        val loadErrorPolicy = DefaultLoadErrorHandlingPolicy(3)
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
    override fun onVideoSizeChanged(videoSize: VideoSize) {
        videoSizeChangedReport =
            "${videoSize.width}x${videoSize.height}"
        sendState()
    }
    override fun onPlayerError(error: PlaybackException) {
        // Contêiner não suportado NÃO entra aqui: FFmpeg de
        // áudio não conserta extractor; quem desce a fila e
        // marca a assinatura do formato é o Dart.
        if (tryFfmpegAudioRescue(error)) {
            sendState(full = false)
            return
        }
        lastError = error
        lastErrorDetail = formatErrorCauseChain(error)
        sendState(full = true)
    }

    private fun lookupDecoderRoute(name: String, isVideo: Boolean): String {
        val mimes = if (isVideo) {
            listOf("video/avc", "video/hevc", "video/x-vnd.on2.vp9", "video/av01")
        } else {
            listOf(
                "audio/mp4a-latm",
                "audio/mpeg",
                "audio/ac3",
                "audio/eac3",
                "audio/vnd.dts",
                "audio/true-hd"
            )
        }
        for (mime in mimes) {
            val match = try {
                MediaCodecSelector.DEFAULT
                    .getDecoderInfos(mime, false, false)
                    .firstOrNull { it.name.equals(name, ignoreCase = true) }
            } catch (_: Exception) {
                null
            }
            if (match != null) return CodecPolicy.routeLabel(match)
        }
        return "rota?"
    }

    private fun formatErrorCauseChain(error: PlaybackException): String {
        val parts = generateSequence<Throwable>(error) { it.cause }
            .take(4)
            .map { t ->
                val msg = (t.message ?: "").replace(Regex("""https?://\S+"""), "<url>")
                    .take(180)
                if (msg.isEmpty()) t.javaClass.simpleName
                else "${t.javaClass.simpleName}: $msg"
            }
            .toList()
        return parts.joinToString(" <- ")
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
        fun ladder(label: String, mime: String, ffmpegFallback: Boolean): String {
            val infos = try {
                CodecPolicy.order(
                    MediaCodecSelector.DEFAULT
                        .getDecoderInfos(mime, false, false),
                    mimeType = mime,
                    weakTv = weakTv,
                    secure = false,
                    tunneling = false
                )
            } catch (_: Exception) { emptyList() }
            val route = if (infos.isEmpty()) {
                if (ffmpegFallback) {
                    "sem MediaCodec > FFmpeg do pacote"
                } else {
                    "sem decoder"
                }
            } else {
                infos.joinToString(" > ") {
                    "${it.name} (${CodecPolicy.routeLabel(it)})"
                } + if (ffmpegFallback) " > FFmpeg do pacote" else ""
            }
            return "$label: $route"
        }
        val ladders = listOf(
            ladder("AVC", "video/avc", false),
            ladder("HEVC", "video/hevc", false),
            ladder("VP9", "video/x-vnd.on2.vp9", false),
            ladder("AV1", "video/av01", false),
            ladder("AAC", "audio/mp4a-latm", true),
            ladder("AC3", "audio/ac3", true),
            ladder("EAC3", "audio/eac3", true),
            ladder("DTS", "audio/vnd.dts", true),
            ladder("TrueHD", "audio/true-hd", true)
        ).joinToString(" · ")
        val report = "$ffmpeg · escada de codecs: $ladders"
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

    private fun surfaceReport(): String {
        fun findSurface(view: View): SurfaceView? {
            if (view is SurfaceView) return view
            if (view is ViewGroup) {
                for (i in 0 until view.childCount) {
                    findSurface(view.getChildAt(i))?.let { return it }
                }
            }
            return null
        }
        val surface = findSurface(playerView)
        return if (surface == null) {
            "sem SurfaceView na PlayerView " +
                "${playerView.width}x${playerView.height}"
        } else {
            "SurfaceView ${surface.width}x${surface.height} " +
                "válida=${surface.holder.surface?.isValid == true} " +
                "anexada=${surface.isAttachedToWindow} " +
                "visível=${surface.visibility == View.VISIBLE} " +
                "criada=${surfaceCreatedCount}x " +
                "destruída=${surfaceDestroyedCount}x " +
                "mudou=$surfaceChangedReport " +
                "videoSize=$videoSizeChangedReport"
        }
    }

    private fun selectedVideoReport(): String {
        for (group in player.currentTracks.groups) {
            if (group.type != C.TRACK_TYPE_VIDEO) continue
            for (i in 0 until group.length) {
                if (!group.isTrackSelected(i)) continue
                val f = group.getTrackFormat(i)
                return "${f.codecs ?: f.sampleMimeType} " +
                    "${f.width}x${f.height} " +
                    "${if (f.bitrate > 0) "${f.bitrate / 1000000.0}Mbps" else "bitrate?"} " +
                    "${if (f.frameRate > 0) "${f.frameRate}fps" else "fps?"} " +
                    "suporte=${group.getTrackSupport(i)}"
            }
            return "nenhuma faixa de vídeo selecionada " +
                "(${group.length} no grupo)"
        }
        return "sem grupo de vídeo"
    }

    // full=false por padrão: Debug.getPss() lê /proc/<pid>/smaps
    // de forma síncrona na thread principal. Chamar full=true em
    // toda troca de estado/surface/comando engasgava a abertura
    // na TV fraca. Coleta completa só no ticker (a cada 5 s),
    // no primeiro frame e em erro.
    private fun sendState(full: Boolean = false) {
        val sink = eventSink ?: return
        if (disposed) return
        val duration = player.duration
        val videoSize = player.videoSize
        // Faixas só quando mudam: montar 3 listas de mapas a
        // cada tick alocava à toa na TV fraca.
        val includeTracks = tracksDirty
        tracksDirty = false
        val state = mutableMapOf<String, Any?>(
            "playing" to player.isPlaying,
            "playWhenReady" to player.playWhenReady,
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
            "firstFrameRendered" to firstFrameRendered,
            "timeToFirstFrameMs" to timeToFirstFrameMs,
            "hasVideoTrack" to player.currentTracks.groups.any {
                it.type == C.TRACK_TYPE_VIDEO && it.length > 0
            },
            "hasSelectedVideoTrack" to
                (selectedId(C.TRACK_TYPE_VIDEO) != null),
            "selectedVideoId" to selectedId(C.TRACK_TYPE_VIDEO),
            "selectedAudioId" to selectedId(C.TRACK_TYPE_AUDIO),
            "selectedSubtitleId" to selectedId(C.TRACK_TYPE_TEXT),
            "subtitlesOff" to
                trackSelector.parameters.disabledTrackTypes.contains(C.TRACK_TYPE_TEXT),
            "completed" to (player.playbackState == Player.STATE_ENDED),
            "errorCode" to lastError?.errorCodeName,
            "errorMessage" to (lastErrorDetail ?: lastError?.message)
        )
        if (full) {
            val am = playerView.context
                .getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            val mem = ActivityManager.MemoryInfo()
            am?.getMemoryInfo(mem)
            val runtime = Runtime.getRuntime()
            state.putAll(
                mapOf(
                    "decoderName" to decoderName,
                    "videoDecoderRoute" to videoDecoderRoute,
                    "videoDecoderInitMs" to videoDecoderInitMs,
                    "surfaceReport" to surfaceReport(),
                    "selectedVideoReport" to selectedVideoReport(),
                    "audioDecoderName" to audioDecoderName,
                    "audioDecoderInitMs" to audioDecoderInitMs,
                    "ffmpegRescued" to ffmpegAudioRescueForSession,
                    "audioPolicy" to
                        "hardware do fabricante primeiro, depois " +
                        "hardware de plataforma, software do " +
                        "fabricante e software da plataforma; " +
                        "FFmpeg só sem decoder MediaCodec; " +
                        "tunneling desligado" +
                        if (forceHardwareAudio) {
                            " (ajuste antigo de hardware ligado)"
                        } else { "" } +
                        (audioRescueReport?.let { "; $it" } ?: ""),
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
                    "heapMaxMb" to runtime.maxMemory() / (1024 * 1024),
                    "pssMb" to Debug.getPss() / 1024,
                    "droppedFrames" to
                        player.videoDecoderCounters?.droppedBufferCount
                )
            )
        }
        sink.success(state)
    }

}
