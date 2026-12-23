package br.tavernadopote.poteplay

import android.app.Activity
import android.app.ActivityManager
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.SeekBar
import android.widget.TextView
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
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.DefaultDashChunkSource
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.exoplayer.upstream.DefaultAllocator
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.PlayerView
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * Tela de player NATIVA da TV (degrau E, 23/12/2026).
 *
 * A 0.1.13 reiniciou a TCL do Leandro antes do vídeo aparecer,
 * mesmo com o caminho simplificado (um motor, buffer folgado,
 * um limitador). Sobrou a composição híbrida do Flutter por
 * cima da SurfaceView. Aqui não há Flutter durante a
 * reprodução: Activity Android comum, ExoPlayer + SurfaceView
 * direta e controles D-pad mínimos, como o SmartTube.
 *
 * O Dart continua dono da lógica (fila de fontes, progresso,
 * marcar assistido, próximo episódio): esta tela só toca e
 * devolve o mesmo mapa de estado que a PlatformView devolvia,
 * pela ponte [NativePlayerBridge]. Celular/PC não passam por
 * aqui — seguem no caminho atual.
 */
object NativePlayerBridge {
    private var channel: MethodChannel? = null
    private var activityRef: WeakReference<NativePlayerActivity>? = null
    private val handler = Handler(Looper.getMainLooper())

    fun register(channel: MethodChannel) {
        this.channel = channel
    }

    fun attach(activity: NativePlayerActivity) {
        activityRef = WeakReference(activity)
    }

    fun detach(activity: NativePlayerActivity) {
        if (activityRef?.get() === activity) activityRef = null
    }

    private fun activity(): NativePlayerActivity? = activityRef?.get()

    /** Estado/comando da tela nativa pro Dart (thread principal). */
    fun send(method: String, args: Any?) {
        handler.post { channel?.invokeMethod(method, args) }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result, host: Activity) {
        try {
            when (call.method) {
                "open" -> {
                    val args = call.arguments as? Map<*, *>
                        ?: throw IllegalArgumentException("open sem argumentos")
                    val running = activity()
                    if (running != null && !running.isFinishing) {
                        // Troca de fonte/retry sem sair da tela
                        // nativa: recarrega no mesmo ExoPlayer,
                        // sem piscar pro Flutter no meio.
                        running.load(args)
                    } else {
                        NativePlayerActivity.pendingArgs = args
                        host.startActivity(
                            Intent(host, NativePlayerActivity::class.java)
                        )
                    }
                }
                "close" -> activity()?.finishFromDart()
                "play" -> activity()?.player?.play()
                "pause" -> activity()?.player?.pause()
                "playOrPause" -> activity()?.let {
                    if (it.player.isPlaying) it.player.pause() else it.player.play()
                }
                "stop" -> activity()?.let {
                    it.player.stop()
                    it.player.clearMediaItems()
                }
                "seek" -> activity()?.player?.seekTo(
                    (call.arguments as? Number)?.toLong() ?: 0L
                )
                "setRate" -> activity()?.let {
                    it.player.playbackParameters = PlaybackParameters(
                        (call.arguments as? Number)?.toFloat() ?: 1f
                    )
                }
                "setVolume" -> activity()?.let {
                    it.player.volume =
                        (((call.arguments as? Number)?.toFloat() ?: 100f) / 100f)
                            .coerceIn(0f, 1f)
                }
                "setAudioTrack" ->
                    activity()?.setTrack(C.TRACK_TYPE_AUDIO, call.arguments as? String)
                "setSubtitleTrack" ->
                    activity()?.setTrack(C.TRACK_TYPE_TEXT, call.arguments as? String)
                "setVideoTrack" ->
                    activity()?.setTrack(C.TRACK_TYPE_VIDEO, call.arguments as? String)
                "addSubtitle" -> {
                    val args = call.arguments as? Map<*, *>
                        ?: throw IllegalArgumentException("addSubtitle sem argumentos")
                    activity()?.addSubtitle(args)
                }
                "setResizeMode" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    activity()?.setResizeMode(
                        args["mode"] as? String ?: "fit",
                        (args["zoom"] as? Number)?.toFloat() ?: 1f
                    )
                }
                "setSubtitleStyle" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    activity()?.setSubtitleStyle(args)
                }
                "resumePrompt" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                    activity()?.showResumePrompt(
                        (args["positionMs"] as? Number)?.toLong() ?: 0L
                    )
                }
                "setSkip" -> {
                    val args = call.arguments as? Map<*, *>
                    activity()?.setSkip(
                        (args?.get("endMs") as? Number)?.toLong(),
                        args?.get("label") as? String
                    )
                }
                "notice" -> activity()?.showNotice(call.arguments as? String)
                else -> {
                    result.notImplemented()
                    return
                }
            }
            result.success(null)
        } catch (e: Exception) {
            result.error("native_player_error", e.message, null)
        }
    }
}

@OptIn(UnstableApi::class)
class NativePlayerActivity : Activity(), Player.Listener {

    companion object {
        /** Argumentos do open que lançou a tela (consumidos no onCreate). */
        var pendingArgs: Map<*, *>? = null
    }

    private val handler = Handler(Looper.getMainLooper())
    private var disposed = false
    private var exitSent = false
    private var lastError: PlaybackException? = null
    private var currentArgs: Map<*, *>? = null
    private val externalSubtitles = mutableListOf<Map<String, String>>()
    private var live = false
    private var forceHardwareAudio = false
    private var skipEndMs: Long? = null

    private lateinit var trackSelector: DefaultTrackSelector
    private val allocator = DefaultAllocator(true, C.DEFAULT_BUFFER_SEGMENT_SIZE)
    private var bufferTargetBytes: Int = 0
    private var totalMemoryMb: Long? = null
    private var decoderName: String? = null
    private var audioDecoderName: String? = null
    private var tracksDirty = true

    lateinit var player: ExoPlayer
        private set
    private lateinit var playerView: PlayerView
    private lateinit var controls: LinearLayout
    private lateinit var titleView: TextView
    private lateinit var timeView: TextView
    private lateinit var seekBar: SeekBar
    private lateinit var playButton: Button
    private lateinit var skipButton: Button
    private lateinit var bufferingView: ProgressBar
    private lateinit var noticeView: TextView
    private var controlsVisible = true
    private var seekingFromBar = false

    private val ticker = object : Runnable {
        override fun run() {
            if (disposed) return
            sendState()
            updateHud()
            handler.postDelayed(this, 1_000)
        }
    }

    private val hideControls = Runnable {
        if (player.isPlaying) setControlsVisible(false)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility =
            View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
        NativePlayerBridge.attach(this)
        buildPlayer()
        buildUi()
        val args = pendingArgs
        pendingArgs = null
        if (args != null) load(args)
        handler.post(ticker)
        pokeControls()
    }

    override fun onDestroy() {
        disposed = true
        handler.removeCallbacksAndMessages(null)
        if (::player.isInitialized) {
            player.removeListener(this)
            // Sair limpo, mesma ordem da PlatformView: para,
            // solta mídia e superfície, libera.
            player.playWhenReady = false
            player.stop()
            player.clearMediaItems()
            playerView.player = null
            player.release()
        }
        NativePlayerBridge.detach(this)
        super.onDestroy()
    }

    private fun buildPlayer() {
        trackSelector = DefaultTrackSelector(this)
        // Mesmo buffer folgado do modelo SmartTube já provado
        // na PlatformView: janela até 30 s, arranque 2,5 s,
        // retomada 5 s, teto RAM/18 entre 24 e 64 MiB.
        val am = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val mem = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(mem)
        totalMemoryMb =
            if (mem.totalMem > 0) mem.totalMem / (1024 * 1024) else null
        // RAM máxima otimizada (23/12, diagnóstico TCL: só
        // 98 MB livres de 917): teto pelo LIVRE real, não pelo
        // total — um quarto do livre, entre 8 e 24 MiB na TV
        // fraca. Buffer de 51 MiB com 98 livres afogava o resto.
        bufferTargetBytes = if (mem.availMem > 0) {
            (mem.availMem / 4).coerceIn(8L * 1024 * 1024, 24L * 1024 * 1024)
                .toInt()
        } else {
            16 * 1024 * 1024
        }
        val loadControl = DefaultLoadControl.Builder()
            .setAllocator(allocator)
            .setBufferDurationsMs(10_000, 20_000, 2_500, 5_000)
            .setTargetBufferBytes(bufferTargetBytes)
            .setPrioritizeTimeOverSizeThresholds(false)
            .setBackBuffer(0, false)
            .build()
        player = ExoPlayer.Builder(this)
            .setTrackSelector(trackSelector)
            .setLoadControl(loadControl)
            .setRenderersFactory(
                DefaultRenderersFactory(this)
                    .setExtensionRendererMode(
                        DefaultRenderersFactory.EXTENSION_RENDERER_MODE_OFF
                    )
                    .setEnableDecoderFallback(true)
                    // Mesma exceção provada na TCL: AAC/MP3 em
                    // software primeiro, resto hardware; forçar
                    // hardware é o ajuste avançado do Dart.
                    .setMediaCodecSelector { mimeType, secure, tunneling ->
                        if (!forceHardwareAudio &&
                            (mimeType == MimeTypes.AUDIO_AAC ||
                                mimeType == MimeTypes.AUDIO_MPEG)
                        ) {
                            MediaCodecSelector.PREFER_SOFTWARE
                                .getDecoderInfos(mimeType, secure, tunneling)
                                .filter { !it.hardwareAccelerated }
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
        player.addListener(this)
        player.addAnalyticsListener(object : AnalyticsListener {
            override fun onVideoDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializationDurationMs: Long
            ) {
                this@NativePlayerActivity.decoderName = decoderName
            }

            override fun onAudioDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializationDurationMs: Long
            ) {
                this@NativePlayerActivity.audioDecoderName = decoderName
            }
        })
    }

    private fun buildUi() {
        val root = FrameLayout(this).apply { setBackgroundColor(Color.BLACK) }
        playerView = PlayerView(this).apply {
            useController = false
            setShowBuffering(PlayerView.SHOW_BUFFERING_NEVER)
            resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
            setBackgroundColor(Color.BLACK)
            keepScreenOn = true
            isFocusable = false
            isFocusableInTouchMode = false
            this.player = this@NativePlayerActivity.player
        }
        root.addView(
            playerView,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )
        bufferingView = ProgressBar(this).apply { visibility = View.GONE }
        root.addView(
            bufferingView,
            FrameLayout.LayoutParams(96, 96, Gravity.CENTER)
        )
        noticeView = TextView(this).apply {
            setTextColor(Color.WHITE)
            textSize = 20f
            gravity = Gravity.CENTER
            setBackgroundColor(Color.argb(160, 0, 0, 0))
            setPadding(32, 16, 32, 16)
            visibility = View.GONE
        }
        root.addView(
            noticeView,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER
            )
        )

        controls = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.argb(200, 0, 0, 0))
            setPadding(48, 24, 48, 32)
        }
        titleView = TextView(this).apply {
            setTextColor(Color.WHITE)
            textSize = 22f
            maxLines = 1
        }
        controls.addView(titleView)
        seekBar = SeekBar(this).apply {
            max = 1000
            isFocusable = true
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(
                    bar: SeekBar?, progress: Int, fromUser: Boolean
                ) {
                    if (fromUser) {
                        seekingFromBar = true
                        val duration = player.duration
                        if (duration > 0) {
                            timeView.text = formatTime(
                                duration * progress / 1000
                            ) + " / " + formatTime(duration)
                        }
                    }
                }

                override fun onStartTrackingTouch(bar: SeekBar?) = pokeControls()

                override fun onStopTrackingTouch(bar: SeekBar?) {
                    val duration = player.duration
                    if (duration > 0 && bar != null) {
                        player.seekTo(duration * bar.progress / 1000)
                    }
                    seekingFromBar = false
                    pokeControls()
                }
            })
        }
        controls.addView(seekBar)
        timeView = TextView(this).apply {
            setTextColor(Color.WHITE)
            textSize = 16f
        }
        controls.addView(timeView)

        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        fun tvButton(label: String, action: () -> Unit): Button =
            Button(this).apply {
                text = label
                textSize = 18f
                isFocusable = true
                setOnClickListener {
                    action()
                    pokeControls()
                }
            }
        row.addView(tvButton("-10s") {
            player.seekTo((player.currentPosition - 10_000).coerceAtLeast(0))
        })
        playButton = tvButton("Pausar") {
            if (player.isPlaying) player.pause() else player.play()
        }
        row.addView(playButton)
        row.addView(tvButton("+10s") {
            val duration = player.duration
            val target = player.currentPosition + 10_000
            player.seekTo(if (duration > 0) minOf(target, duration) else target)
        })
        row.addView(tvButton("Áudio") { showTrackMenu(C.TRACK_TYPE_AUDIO) })
        row.addView(tvButton("Legendas") { showTrackMenu(C.TRACK_TYPE_TEXT) })
        row.addView(tvButton("Fontes") { exitToDart("sources") })
        skipButton = tvButton("Pular") {
            skipEndMs?.let { player.seekTo(it) }
            setSkip(null, null)
        }
        skipButton.visibility = View.GONE
        row.addView(skipButton)
        controls.addView(row)

        root.addView(
            controls,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM
            )
        )
        setContentView(root)
        playButton.requestFocus()
    }

    /** Carrega uma fonte (primeira abertura ou troca na mesma tela). */
    fun load(args: Map<*, *>) {
        currentArgs = args
        lastError = null
        exitSent = false
        decoderName = null
        audioDecoderName = null
        tracksDirty = true
        live = args["live"] == true
        forceHardwareAudio = args["forceHardwareAudio"] == true
        titleView.text = args["title"] as? String ?: ""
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
        // Um limitador só: tamanho máximo da variante adaptativa
        // no teto da TV (1080p; Leve 720p), sem teto de bitrate
        // nem fps por cima — igual à PlatformView.
        val quality = args["quality"] as? String ?: "auto"
        val maxWidth = if (quality == "leve") 1280 else 1920
        val maxHeight = if (quality == "leve") 720 else 1080
        trackSelector.parameters = trackSelector.parameters.buildUpon()
            .clearOverrides()
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            .setMaxVideoSize(maxWidth, maxHeight)
            .setMaxVideoBitrate(Int.MAX_VALUE)
            .setMaxVideoFrameRate(Int.MAX_VALUE)
            .setPreferredAudioLanguage(args["audioLanguage"] as? String)
            .setPreferredTextLanguage(args["subtitleLanguage"] as? String)
            .build()
        player.playbackParameters = PlaybackParameters(
            (args["speed"] as? Number)?.toFloat() ?: 1f
        )
        player.volume =
            (((args["volume"] as? Number)?.toFloat() ?: 100f) / 100f)
                .coerceIn(0f, 1f)
        player.setMediaSource(buildMediaSource(args), 0L)
        player.prepare()
        player.playWhenReady = false
        showNotice("Carregando…")
        pokeControls()
        sendState()
    }

    private fun buildMediaSource(args: Map<*, *>): MediaSource {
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
        val dataSourceFactory = DefaultHttpDataSource.Factory()
            .setUserAgent(userAgent ?: "PotePlay")
            .setDefaultRequestProperties(headerMap)
            .setConnectTimeoutMs(15_000)
            .setReadTimeoutMs(15_000)
            .setAllowCrossProtocolRedirects(true)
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
        return when {
            lower.endsWith(".m3u8") ->
                HlsMediaSource.Factory(dataSourceFactory)
                    .setAllowChunklessPreparation(true)
                    .createMediaSource(mediaItem)
            lower.endsWith(".mpd") ->
                DashMediaSource.Factory(
                    DefaultDashChunkSource.Factory(dataSourceFactory),
                    dataSourceFactory
                ).createMediaSource(mediaItem)
            else ->
                ProgressiveMediaSource.Factory(
                    dataSourceFactory,
                    DefaultExtractorsFactory()
                        .setConstantBitrateSeekingEnabled(true)
                ).createMediaSource(mediaItem)
        }
    }

    private fun subtitleMimeType(url: String): String {
        val lower = url.lowercase().substringBefore('?')
        return when {
            lower.endsWith(".vtt") -> MimeTypes.TEXT_VTT
            lower.endsWith(".ass") || lower.endsWith(".ssa") -> MimeTypes.TEXT_SSA
            lower.endsWith(".ttml") || lower.endsWith(".dfxp") ->
                MimeTypes.APPLICATION_TTML
            else -> MimeTypes.APPLICATION_SUBRIP
        }
    }

    fun addSubtitle(args: Map<*, *>) {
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
        val position = player.currentPosition
        val wasPlaying = player.playWhenReady
        player.setMediaSource(buildMediaSource(base), position)
        player.prepare()
        player.playWhenReady = wasPlaying
        if (args["select"] == true) {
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

    fun setTrack(type: Int, id: String?) {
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
        tracksDirty = true
        sendState()
    }

    fun setResizeMode(mode: String, zoom: Float) {
        playerView.resizeMode = when (mode) {
            "fill" -> AspectRatioFrameLayout.RESIZE_MODE_ZOOM
            "stretch" -> AspectRatioFrameLayout.RESIZE_MODE_FILL
            else -> AspectRatioFrameLayout.RESIZE_MODE_FIT
        }
        val z = zoom.coerceIn(1f, 2f)
        playerView.scaleX = z
        playerView.scaleY = z
    }

    fun setSubtitleStyle(args: Map<*, *>) {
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
            setFractionalTextSize((size / 55f * 0.0533f).coerceIn(0.03f, 0.10f))
        }
    }

    /** Pergunta continuar/do início aqui mesmo (Flutter está atrás). */
    fun showResumePrompt(positionMs: Long) {
        if (disposed || isFinishing) return
        AlertDialog.Builder(this)
            .setTitle("Continuar de onde parou?")
            .setMessage("Você parou em ${formatTime(positionMs)}.")
            .setPositiveButton("Continuar") { _, _ ->
                NativePlayerBridge.send(
                    "resumeChoice", mapOf("keep" to true)
                )
            }
            .setNegativeButton("Do início") { _, _ ->
                NativePlayerBridge.send(
                    "resumeChoice", mapOf("keep" to false)
                )
            }
            .setOnCancelListener {
                NativePlayerBridge.send(
                    "resumeChoice", mapOf("keep" to true)
                )
            }
            .show()
    }

    fun setSkip(endMs: Long?, label: String?) {
        skipEndMs = endMs
        skipButton.text = label ?: "Pular"
        skipButton.visibility = if (endMs != null) View.VISIBLE else View.GONE
        if (endMs != null) pokeControls()
    }

    fun showNotice(text: String?) {
        if (text.isNullOrEmpty()) {
            noticeView.visibility = View.GONE
        } else {
            noticeView.text = text
            noticeView.visibility = View.VISIBLE
        }
    }

    private fun showTrackMenu(type: Int) {
        val labels = mutableListOf<String>()
        val ids = mutableListOf<String?>()
        if (type == C.TRACK_TYPE_TEXT) {
            labels.add("Desligadas")
            ids.add("no")
        }
        labels.add("Automático")
        ids.add("auto")
        for ((groupIndex, group) in player.currentTracks.groups.withIndex()) {
            if (group.type != type) continue
            for (trackIndex in 0 until group.length) {
                if (!group.isTrackSupported(trackIndex)) continue
                val format = group.getTrackFormat(trackIndex)
                labels.add(trackLabel(format))
                ids.add("$groupIndex:$trackIndex")
            }
        }
        AlertDialog.Builder(this)
            .setTitle(
                if (type == C.TRACK_TYPE_AUDIO) "Áudio" else "Legendas"
            )
            .setItems(labels.toTypedArray()) { _, which ->
                val id = ids[which]
                setTrack(type, id)
                // Escolha manual avisa o Dart pra lembrar por série.
                var language: String? = null
                var label: String? = null
                if (id != null && id != "auto" && id != "no") {
                    val parts = id.split(":")
                    val group = player.currentTracks.groups
                        .getOrNull(parts[0].toIntOrNull() ?: -1)
                    val format = group?.getTrackFormat(
                        parts.getOrNull(1)?.toIntOrNull() ?: 0
                    )
                    language = format?.language
                    label = format?.label
                }
                NativePlayerBridge.send(
                    "trackChosen",
                    mapOf(
                        "type" to if (type == C.TRACK_TYPE_AUDIO) {
                            "audio"
                        } else {
                            "subtitle"
                        },
                        "language" to language,
                        "label" to label,
                        "off" to (id == "no")
                    )
                )
                pokeControls()
            }
            .show()
    }

    private fun trackLabel(format: Format): String {
        val parts = mutableListOf<String>()
        format.label?.takeIf { it.isNotEmpty() }?.let { parts.add(it) }
        format.language?.takeIf { it.isNotEmpty() }?.let { parts.add(it) }
        (format.codecs ?: format.sampleMimeType)?.let { parts.add(it) }
        if (format.channelCount > 0) parts.add("${format.channelCount} canais")
        return if (parts.isEmpty()) "Faixa" else parts.joinToString(" · ")
    }

    private fun setControlsVisible(visible: Boolean) {
        controlsVisible = visible
        controls.visibility = if (visible) View.VISIBLE else View.GONE
        if (visible && currentFocus == null) playButton.requestFocus()
    }

    private fun pokeControls() {
        setControlsVisible(true)
        handler.removeCallbacks(hideControls)
        handler.postDelayed(hideControls, 4_000)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_BACK -> {
                    // Voltar em camadas: primeiro esconde a
                    // interface (vídeo continua), depois sai.
                    if (controlsVisible) {
                        handler.removeCallbacks(hideControls)
                        setControlsVisible(false)
                    } else {
                        exitToDart("exit")
                    }
                    return true
                }
                KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
                KeyEvent.KEYCODE_MEDIA_PLAY,
                KeyEvent.KEYCODE_MEDIA_PAUSE -> {
                    if (player.isPlaying) player.pause() else player.play()
                    pokeControls()
                    return true
                }
                KeyEvent.KEYCODE_MEDIA_REWIND -> {
                    player.seekTo(
                        (player.currentPosition - 10_000).coerceAtLeast(0)
                    )
                    pokeControls()
                    return true
                }
                KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> {
                    player.seekTo(player.currentPosition + 10_000)
                    pokeControls()
                    return true
                }
                KeyEvent.KEYCODE_DPAD_LEFT,
                KeyEvent.KEYCODE_DPAD_RIGHT -> {
                    if (!controlsVisible || currentFocus === seekBar) {
                        // Interface escondida ou barra focada: seta
                        // busca ±10 s direto (a SeekBar sozinha só
                        // mexeria o desenho, sem buscar de verdade).
                        // Interface escondida: seta busca direto,
                        // sem precisar abrir os controles antes.
                        val delta =
                            if (event.keyCode == KeyEvent.KEYCODE_DPAD_LEFT) {
                                -10_000L
                            } else {
                                10_000L
                            }
                        player.seekTo(
                            (player.currentPosition + delta).coerceAtLeast(0)
                        )
                        pokeControls()
                        return true
                    }
                    pokeControls()
                }
                KeyEvent.KEYCODE_DPAD_CENTER,
                KeyEvent.KEYCODE_ENTER,
                KeyEvent.KEYCODE_DPAD_UP,
                KeyEvent.KEYCODE_DPAD_DOWN -> {
                    if (!controlsVisible) {
                        pokeControls()
                        return true
                    }
                    pokeControls()
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    /** Sai devolvendo ação e posição pro Dart decidir o resto. */
    private fun exitToDart(action: String) {
        if (exitSent) {
            finish()
            return
        }
        exitSent = true
        NativePlayerBridge.send(
            "exited",
            mapOf(
                "action" to action,
                "positionMs" to player.currentPosition.coerceAtLeast(0),
                "durationMs" to
                    if (player.duration == C.TIME_UNSET) 0L else player.duration,
                "errorCode" to lastError?.errorCodeName,
                "errorMessage" to lastError?.message
            )
        )
        finish()
    }

    /** Dart mandou fechar (dispose/troca de episódio): sem evento. */
    fun finishFromDart() {
        exitSent = true
        finish()
    }

    override fun onPlaybackStateChanged(playbackState: Int) {
        sendState()
        updateHud()
    }

    override fun onIsPlayingChanged(isPlaying: Boolean) {
        sendState()
        updateHud()
        if (isPlaying) pokeControls()
    }

    override fun onTracksChanged(tracks: Tracks) {
        tracksDirty = true
        sendState()
    }

    override fun onVideoSizeChanged(videoSize: VideoSize) = sendState()

    override fun onPlayerError(error: PlaybackException) {
        lastError = error
        sendState()
        // Erro degrada no Dart (outra fonte/qualidade na mesma
        // posição ou tela honesta com Trocar de fonte): a tela
        // nativa sai da frente pra decisão aparecer. Se houver
        // próxima fonte, o open recarrega aqui ou relança.
        handler.postDelayed({
            if (!disposed && !isFinishing && lastError === error) {
                exitToDart("error")
            }
        }, 300)
    }

    private fun updateHud() {
        if (disposed) return
        val duration = player.duration
        val position = player.currentPosition.coerceAtLeast(0)
        if (!seekingFromBar && duration > 0) {
            seekBar.progress = (position * 1000 / duration).toInt()
                .coerceIn(0, 1000)
        }
        timeView.text = if (duration > 0) {
            "${formatTime(position)} / ${formatTime(duration)}"
        } else {
            formatTime(position)
        }
        playButton.text = if (player.isPlaying) "Pausar" else "Assistir"
        val buffering =
            player.playbackState == Player.STATE_BUFFERING || player.isLoading
        bufferingView.visibility = if (buffering) View.VISIBLE else View.GONE
        if (player.isPlaying) showNotice(null)
    }

    private fun formatTime(ms: Long): String {
        val totalSeconds = (ms / 1000).coerceAtLeast(0)
        val h = totalSeconds / 3600
        val m = (totalSeconds % 3600) / 60
        val s = totalSeconds % 60
        return if (h > 0) {
            "%d:%02d:%02d".format(h, m, s)
        } else {
            "%d:%02d".format(m, s)
        }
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

    /** Mesmo mapa de estado da PlatformView: o Dart não muda. */
    private fun sendState() {
        if (disposed || !::player.isInitialized) return
        val duration = player.duration
        val videoSize = player.videoSize
        val includeTracks = tracksDirty
        tracksDirty = false
        val am = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val mem = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(mem)
        val runtime = Runtime.getRuntime()
        NativePlayerBridge.send(
            "state",
            mapOf(
                "nativeActivity" to true,
                "playing" to player.isPlaying,
                "buffering" to
                    (player.playbackState == Player.STATE_BUFFERING ||
                        player.isLoading),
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
                "audioPolicy" to if (!forceHardwareAudio) {
                    "software primeiro só AAC/MP3 (hardware AAC " +
                        "falhou na TCL); resto hardware"
                } else {
                    "hardware primeiro"
                },
                "bufferBytes" to allocator.totalBytesAllocated,
                "bufferTargetBytes" to bufferTargetBytes,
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
                    trackSelector.parameters.disabledTrackTypes
                        .contains(C.TRACK_TYPE_TEXT),
                "completed" to (player.playbackState == Player.STATE_ENDED),
                "errorCode" to lastError?.errorCodeName,
                "errorMessage" to lastError?.message
            )
        )
    }
}
