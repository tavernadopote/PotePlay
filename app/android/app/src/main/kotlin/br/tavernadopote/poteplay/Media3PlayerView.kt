package br.tavernadopote.poteplay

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
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.DefaultDashChunkSource
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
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
            live = params["live"] == true
        )
    }
}

@OptIn(UnstableApi::class)
private class Media3PlayerPlatformView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    private val weakTv: Boolean,
    private val live: Boolean
) : PlatformView, MethodChannel.MethodCallHandler, EventChannel.StreamHandler,
    Player.Listener {

    private val handler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var disposed = false
    private var lastError: PlaybackException? = null
    private var currentArgs: Map<*, *>? = null
    private val externalSubtitles = mutableListOf<Map<String, String>>()

    private val trackSelector = DefaultTrackSelector(context)
    private val player: ExoPlayer
    private val playerView: PlayerView

    private val ticker = object : Runnable {
        override fun run() {
            if (disposed) return
            sendState()
            handler.postDelayed(this, 250)
        }
    }

    init {
        val loadControl = if (weakTv) {
            // Teto em bytes manda (prioritizeTime=false): fonte de
            // bitrate alto não estoura a RAM de ~1 GB da TCL.
            DefaultLoadControl.Builder()
                .setBufferDurationsMs(
                    if (live) 12_000 else 15_000,
                    if (live) 20_000 else 30_000,
                    1_500,
                    3_000
                )
                .setTargetBufferBytes(if (live) 24 * 1024 * 1024 else 32 * 1024 * 1024)
                .setPrioritizeTimeOverSizeThresholds(false)
                .setBackBuffer(5_000, true)
                .build()
        } else {
            DefaultLoadControl.Builder()
                .setBufferDurationsMs(15_000, 50_000, 2_500, 5_000)
                .setTargetBufferBytes(64 * 1024 * 1024)
                .setPrioritizeTimeOverSizeThresholds(false)
                .setBackBuffer(10_000, true)
                .build()
        }
        player = ExoPlayer.Builder(context)
            .setTrackSelector(trackSelector)
            .setLoadControl(loadControl)
            .setRenderersFactory(
                DefaultRenderersFactory(context)
                    .setExtensionRendererMode(
                        DefaultRenderersFactory.EXTENSION_RENDERER_MODE_OFF
                    )
                    .setEnableDecoderFallback(true)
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
        handler.removeCallbacks(ticker)
        player.removeListener(this)
        playerView.player = null
        player.release()
        eventSink = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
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
        val maxWidth: Int
        val maxHeight: Int
        when {
            quality == "alta" -> { maxWidth = Int.MAX_VALUE; maxHeight = Int.MAX_VALUE }
            quality == "leve" -> { maxWidth = 1280; maxHeight = 720 }
            weakTv -> { maxWidth = 1920; maxHeight = 1080 }
            else -> { maxWidth = Int.MAX_VALUE; maxHeight = Int.MAX_VALUE }
        }
        trackSelector.parameters = trackSelector.parameters.buildUpon()
            .clearOverrides()
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            .setMaxVideoSize(maxWidth, maxHeight)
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
    override fun onTracksChanged(tracks: Tracks) = sendState()
    override fun onVideoSizeChanged(videoSize: VideoSize) = sendState()
    override fun onPlayerError(error: PlaybackException) {
        lastError = error
        sendState()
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
                "videoTracks" to trackMaps(C.TRACK_TYPE_VIDEO),
                "audioTracks" to trackMaps(C.TRACK_TYPE_AUDIO),
                "subtitleTracks" to trackMaps(C.TRACK_TYPE_TEXT),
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
