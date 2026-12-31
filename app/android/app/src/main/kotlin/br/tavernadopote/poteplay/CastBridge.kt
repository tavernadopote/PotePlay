package br.tavernadopote.poteplay

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.mediarouter.media.MediaRouteSelector
import androidx.mediarouter.media.MediaRouter
import com.google.android.gms.cast.CastMediaControlIntent
import com.google.android.gms.cast.MediaError
import com.google.android.gms.cast.MediaInfo
import com.google.android.gms.cast.MediaLoadRequestData
import com.google.android.gms.cast.MediaMetadata
import com.google.android.gms.cast.MediaQueueItem
import com.google.android.gms.cast.MediaStatus
import com.google.android.gms.cast.MediaTrack
import com.google.android.gms.cast.framework.CastContext
import com.google.android.gms.cast.framework.CastOptions
import com.google.android.gms.cast.framework.CastSession
import com.google.android.gms.cast.framework.OptionsProvider
import com.google.android.gms.cast.framework.SessionManagerListener
import com.google.android.gms.cast.framework.media.RemoteMediaClient
import com.google.android.gms.common.images.WebImage
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Chromecast com o Default Media Receiver do Google
 * (CC1AD845): sem registro, sem validação, sem taxa.
 * Receiver com marca própria exigiria Cast Developer
 * Console (US$ 5 uma vez) — depois, se valer.
 */
class PotePlayCastOptionsProvider : OptionsProvider {
    override fun getCastOptions(context: Context): CastOptions =
        CastOptions.Builder()
            .setReceiverApplicationId(
                CastMediaControlIntent.DEFAULT_MEDIA_RECEIVER_APPLICATION_ID
            )
            .build()

    override fun getAdditionalSessionProviders(
        context: Context
    ): List<com.google.android.gms.cast.framework.SessionProvider>? = null
}

/**
 * Sender Cast sem MediaRouteButton: descoberta pelo
 * MediaRouter e lista própria no Dart (diálogo do app).
 * Assim não precisa FragmentActivity/AppCompat e o visual
 * segue o do PotePlay. O celular é o controle; a TV busca
 * a URL da fonte direto (header/cookie da extensão não vai).
 */
class CastBridge(private val context: Context, messenger: BinaryMessenger) {
    private var eventSink: EventChannel.EventSink? = null
    private var castContext: CastContext? = null
    private var pendingLoad: Map<*, *>? = null
    private var pendingResult: MethodChannel.Result? = null
    private var discovering = false
    private var lastError: String? = null
    private var lastLoadArgs: Map<*, *>? = null
    private var loadGeneration = 0
    private var loadInFlight = false
    private val handler = Handler(Looper.getMainLooper())
    private var tickerRunning = false
    private val ticker = object : Runnable {
        override fun run() {
            // approximateStreamPosition só anda se alguém ler:
            // sem relógio, a posição no celular ficava congelada
            // no 0:00 mesmo com a TV tocando.
            emitState()
            if (session()?.isConnected == true || pendingLoad != null || loadInFlight) {
                handler.postDelayed(this, 1000)
            } else {
                tickerRunning = false
            }
        }
    }

    private val router: MediaRouter by lazy { MediaRouter.getInstance(context) }
    private val selector: MediaRouteSelector = MediaRouteSelector.Builder()
        .addControlCategory(
            CastMediaControlIntent.categoryForCast(
                CastMediaControlIntent.DEFAULT_MEDIA_RECEIVER_APPLICATION_ID
            )
        )
        .build()

    private val routeCallback = object : MediaRouter.Callback() {
        override fun onRouteAdded(router: MediaRouter, route: MediaRouter.RouteInfo) =
            emitState()
        override fun onRouteRemoved(router: MediaRouter, route: MediaRouter.RouteInfo) =
            emitState()
        override fun onRouteChanged(router: MediaRouter, route: MediaRouter.RouteInfo) =
            emitState()
        override fun onRouteSelected(
            router: MediaRouter,
            route: MediaRouter.RouteInfo,
            reason: Int
        ) = emitState()
        override fun onRouteUnselected(
            router: MediaRouter,
            route: MediaRouter.RouteInfo,
            reason: Int
        ) = emitState()
    }

    private val sessionListener = object : SessionManagerListener<CastSession> {
        override fun onSessionStarting(session: CastSession) = emitState()
        override fun onSessionStarted(session: CastSession, sessionId: String) {
            attachRemote(session)
            // Pendente sem carga = conectar sem mídia: a
            // sessão aberta já é o sucesso (reproduzir depois
            // carrega nela). Com carga, quem resolve é o load.
            if (pendingLoad == null && pendingResult != null) {
                finishPending(true)
            } else {
                flushPendingLoad()
            }
            emitState()
        }
        override fun onSessionStartFailed(session: CastSession, error: Int) {
            lastError = "Não consegui conectar no aparelho (erro $error)."
            finishPending(false)
            emitState()
        }
        override fun onSessionEnding(session: CastSession) = emitState()
        override fun onSessionEnded(session: CastSession, error: Int) {
            // Sessão caiu antes de carregar: resolve o futuro
            // do Dart em vez de pendurar a tela de conectar.
            if (pendingResult != null) {
                lastError = "A sessão com o aparelho encerrou " +
                    "antes de reproduzir (erro $error)."
                finishPending(false)
            }
            emitState()
        }
        override fun onSessionResuming(session: CastSession, sessionId: String) =
            emitState()
        override fun onSessionResumed(session: CastSession, wasSuspended: Boolean) {
            attachRemote(session)
            if (pendingLoad == null && pendingResult != null) {
                finishPending(true)
            } else {
                flushPendingLoad()
            }
            emitState()
        }
        override fun onSessionResumeFailed(session: CastSession, error: Int) {
            lastError = "A sessão anterior não voltou (erro $error)."
            finishPending(false)
            emitState()
        }
        override fun onSessionSuspended(session: CastSession, reason: Int) =
            emitState()
    }

    private val remoteCallback = object : RemoteMediaClient.Callback() {
        override fun onStatusUpdated() {
            val status = remote()?.mediaStatus
            when {
                status?.playerState == MediaStatus.PLAYER_STATE_PLAYING ||
                    status?.playerState == MediaStatus.PLAYER_STATE_BUFFERING ||
                    status?.playerState == MediaStatus.PLAYER_STATE_LOADING ||
                    status?.playerState == MediaStatus.PLAYER_STATE_PAUSED ->
                    if (status?.mediaInfo != null) lastError = null
                status?.playerState == MediaStatus.PLAYER_STATE_IDLE &&
                    status.idleReason == MediaStatus.IDLE_REASON_ERROR &&
                    lastError == null ->
                    lastError = "A TV conectou, mas não conseguiu " +
                        "carregar esta fonte. Pode ser o formato do " +
                        "arquivo, cabeçalho que a fonte exige ou o " +
                        "servidor recusando a TV — tente outra fonte " +
                        "em Fontes."
            }
            emitState()
        }
        override fun onMetadataUpdated() = emitState()
        override fun onQueueStatusUpdated() = emitState()
        override fun onMediaError(error: MediaError) {
            // Receiver recusou a fonte (codec/contêiner/header):
            // o load já tinha voltado "ok", então sem isto a
            // tela ficava em silêncio com a TV parada.
            lastError = "O aparelho recusou esta fonte " +
                "(${error.detailedErrorCode}). Pode ser o formato " +
                "do arquivo ou cabeçalho que a fonte exige — " +
                "tente outra fonte em Fontes."
            emitState()
        }
    }

    init {
        MethodChannel(messenger, "poteplay/cast").setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> result.success(ensureContext() != null)
                "startDiscovery" -> result.success(startDiscovery())
                "stopDiscovery" -> {
                    stopDiscovery()
                    result.success(null)
                }
                "connect" -> connectOnly(call.arguments as? Map<*, *>, result)
                "connectAndLoad" -> connectAndLoad(call.arguments as? Map<*, *>, result)
                "load" -> loadInSession(call.arguments as? Map<*, *>, result)
                "play" -> { playOrReload(); result.success(null) }
                "pause" -> { remote()?.pause(); result.success(null) }
                "stop" -> { remote()?.stop(); result.success(null) }
                "seek" -> {
                    val ms = (call.argument<Number>("positionMs"))?.toLong() ?: 0L
                    remote()?.seek(ms)
                    result.success(null)
                }
                "setVolume" -> {
                    val v = call.argument<Number>("volume")?.toDouble() ?: 1.0
                    try { session()?.setVolume(v.coerceIn(0.0, 1.0)) } catch (_: Exception) {}
                    result.success(null)
                }
                "setMuted" -> {
                    try {
                        session()?.setMute(call.argument<Boolean>("muted") ?: false)
                    } catch (_: Exception) {}
                    result.success(null)
                }
                "setSubtitle" -> {
                    setSubtitle(call.argument<Number>("index")?.toInt() ?: -1)
                    result.success(null)
                }
                "setAudioTrack" -> {
                    setAudioTrack(call.argument<Number>("index")?.toInt() ?: -1)
                    result.success(null)
                }
                "queueNext" -> { remote()?.queueNext(null); result.success(null) }
                "queuePrevious" -> { remote()?.queuePrev(null); result.success(null) }
                "disconnect" -> {
                    // Desconectar com conectar pendente resolve
                    // o futuro do Dart em vez de pendurar.
                    if (pendingResult != null) {
                        lastError = "Conexão cancelada."
                        finishPending(false)
                    }
                    lastLoadArgs = null
                    loadGeneration++
                    loadInFlight = false
                    try {
                        castContext?.sessionManager?.endCurrentSession(true)
                    } catch (_: Exception) {}
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "poteplay/cast/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    startTicker()
                    emitState()
                }
                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            }
        )
    }

    private fun ensureContext(): CastContext? {
        if (castContext != null) return castContext
        return try {
            // Sem Play Services (TV debloatada, aparelho antigo)
            // isso lança: cast some, app segue normal.
            val ctx = CastContext.getSharedInstance(context)
            ctx.sessionManager.addSessionManagerListener(
                sessionListener, CastSession::class.java
            )
            castContext = ctx
            ctx
        } catch (e: Exception) {
            lastError = "Google Cast indisponível neste aparelho."
            null
        }
    }

    private fun session(): CastSession? =
        castContext?.sessionManager?.currentCastSession

    private fun remote(): RemoteMediaClient? = session()?.remoteMediaClient

    private fun attachRemote(session: CastSession) {
        try {
            session.remoteMediaClient?.registerCallback(remoteCallback)
        } catch (_: Exception) {
        }
    }

    private fun routes(): List<MediaRouter.RouteInfo> =
        router.routes.filter {
            !it.isDefault && it.matchesSelector(selector) &&
                it.playbackType == MediaRouter.RouteInfo.PLAYBACK_TYPE_REMOTE
        }

    private fun startDiscovery(): List<Map<String, Any?>> {
        if (ensureContext() == null) return emptyList()
        if (!discovering) {
            discovering = true
            router.addCallback(
                selector, routeCallback,
                MediaRouter.CALLBACK_FLAG_REQUEST_DISCOVERY
            )
        }
        return routes().map {
            mapOf(
                "id" to it.id,
                "name" to it.name,
                "description" to it.description,
                "selected" to it.isSelected
            )
        }
    }

    private fun stopDiscovery() {
        if (!discovering) return
        discovering = false
        try { router.removeCallback(routeCallback) } catch (_: Exception) {}
    }

    private fun finishPending(ok: Boolean) {
        val result = pendingResult ?: return
        pendingResult = null
        pendingLoad = null
        // Erro viaja junto do resultado: esperar o evento de
        // estado pra ler o motivo era corrida (a tela lia o
        // erro velho/vazio e mostrava só "conectado").
        result.success(mapOf("ok" to ok, "error" to lastError))
    }

    private fun startTicker() {
        if (tickerRunning) return
        tickerRunning = true
        handler.postDelayed(ticker, 1000)
    }

    /**
     * Conecta no aparelho SEM carregar mídia (Leandro,
     * 31/12/2026): pareia primeiro; o que reproduzir depois
     * carrega na sessão aberta via connectAndLoad/load.
     * O resultado resolve quando a sessão abre (ou falha),
     * sem esperar load nenhum.
     */
    private fun connectOnly(args: Map<*, *>?, result: MethodChannel.Result) {
        if (args == null || ensureContext() == null) {
            lastError = "Google Cast indisponível neste aparelho."
            result.success(mapOf("ok" to false, "error" to lastError))
            return
        }
        lastError = null
        startTicker()
        val deviceId = args["deviceId"] as? String
        val route = routes().firstOrNull { it.id == deviceId }
        val current = session()
        if (current != null && current.isConnected &&
            (route == null || route.isSelected)
        ) {
            // Já conectado neste aparelho: nada a fazer.
            result.success(mapOf("ok" to true, "error" to null))
            emitState()
            return
        }
        if (route == null) {
            lastError = "Aparelho não encontrado na rede. " +
                "Confira se ele está ligado e no mesmo Wi-Fi."
            result.success(mapOf("ok" to false, "error" to lastError))
            emitState()
            return
        }
        // Sessão abre ao selecionar a rota; onSessionStarted
        // resolve o pendente (sem pendingLoad = conectar vazio).
        pendingLoad = null
        pendingResult = result
        router.selectRoute(route)
        emitState()
    }

    private fun connectAndLoad(args: Map<*, *>?, result: MethodChannel.Result) {
        if (args == null || ensureContext() == null) {
            lastError = "Google Cast indisponível neste aparelho."
            result.success(mapOf("ok" to false, "error" to lastError))
            return
        }
        lastError = null
        lastLoadArgs = args
        startTicker()
        val deviceId = args["deviceId"] as? String
        val current = session()
        if (current != null && current.isConnected) {
            loadQueue(args) { ok ->
                result.success(mapOf("ok" to ok, "error" to lastError))
            }
            return
        }
        val route = routes().firstOrNull { it.id == deviceId }
        if (route == null) {
            lastError = "Aparelho não encontrado na rede. " +
                "Confira se ele está ligado e no mesmo Wi-Fi."
            result.success(mapOf("ok" to false, "error" to lastError))
            emitState()
            return
        }
        // Sessão abre ao selecionar a rota; a fila carrega no
        // onSessionStarted (flushPendingLoad). O resultado só
        // resolve quando o receiver aceita/recusa o load —
        // antes resolvia "ok" no comando, e load recusado
        // virava TV parada em 0:00 sem erro nenhum.
        pendingLoad = args
        pendingResult = result
        router.selectRoute(route)
        emitState()
    }

    /**
     * Troca de fonte na sessão JÁ aberta: carrega o item novo
     * no mesmo receptor, na posição que o Dart mandar
     * (continuação de onde parou, sem pergunta e sem
     * desconectar). Recusa volta ok=false com o motivo e a
     * sessão fica de pé pra pular pra outra fonte.
     */
    private fun loadInSession(args: Map<*, *>?, result: MethodChannel.Result) {
        val current = session()
        if (args == null || current == null || !current.isConnected) {
            lastError = "Sem transmissão ativa pra trocar de fonte. " +
                "Conecte num aparelho primeiro."
            result.success(mapOf("ok" to false, "error" to lastError))
            emitState()
            return
        }
        lastError = null
        startTicker()
        loadQueue(args) { ok ->
            result.success(mapOf("ok" to ok, "error" to lastError))
        }
    }

    private fun flushPendingLoad() {
        val args = pendingLoad ?: return
        pendingLoad = null
        loadQueue(args) { ok -> finishPending(ok) }
    }

    /// Play com a TV idle/sem mídia (load recusado, fonte que
    /// caiu): recarrega a última fonte em vez de mandar um
    /// play pra um player vazio, que não faz nada.
    private fun playOrReload() {
        val remote = remote() ?: return
        val status = remote.mediaStatus
        val idle = status == null || status.mediaInfo == null ||
            status.playerState == MediaStatus.PLAYER_STATE_IDLE
        val args = lastLoadArgs
        if (idle && args != null && !loadInFlight) {
            lastError = null
            loadQueue(args) { emitState() }
            return
        }
        remote.play().setResultCallback { result ->
            if (!result.status.isSuccess) {
                val mediaError = result.mediaError
                lastError = "A TV não aceitou tocar" +
                    (mediaError?.let { " (${it.detailedErrorCode})" } ?: "") +
                    ". Tente outra fonte em Fontes."
                emitState()
            }
        }
    }

    private fun mediaInfo(
        item: Map<*, *>,
        index: Int,
        simplified: Boolean,
        contentTypeOverride: String? = null
    ): MediaInfo {
        val live = item["live"] == true
        val url = item["url"] as? String ?: ""
        val metadata = MediaMetadata(
            if (live) MediaMetadata.MEDIA_TYPE_GENERIC
            else MediaMetadata.MEDIA_TYPE_MOVIE
        )
        (item["title"] as? String)?.let {
            metadata.putString(MediaMetadata.KEY_TITLE, it)
        }
        (item["subtitle"] as? String)?.let {
            metadata.putString(MediaMetadata.KEY_SUBTITLE, it)
        }
        if (!simplified) {
            (item["posterUrl"] as? String)?.takeIf { it.isNotBlank() }?.let {
                metadata.addImage(WebImage(Uri.parse(it)))
            }
        }
        val tracks = mutableListOf<MediaTrack>()
        if (!simplified) {
            val subs = item["subtitles"] as? List<*> ?: emptyList<Any>()
            subs.forEachIndexed { subIndex, raw ->
                val sub = raw as? Map<*, *> ?: return@forEachIndexed
                val subUrl = sub["url"] as? String ?: return@forEachIndexed
                val type = sub["contentType"] as? String ?: return@forEachIndexed
                tracks.add(
                    MediaTrack.Builder(subIndex.toLong(), MediaTrack.TYPE_TEXT)
                        .setName(sub["label"] as? String ?: sub["lang"] as? String ?: "Legenda")
                        .setSubtype(MediaTrack.SUBTYPE_SUBTITLES)
                        .setContentId(subUrl)
                        .setContentType(type)
                        .setLanguage(sub["lang"] as? String ?: "")
                        .build()
                )
            }
        }
        // contentId tem teto de 1k no protocolo Cast e URL de
        // extensão assinada passa disso fácil: id curto nosso,
        // URL inteira em contentUrl (senão o load é recusado
        // em silêncio e a TV fica no ícone do Cast em 0:00).
        val builder = MediaInfo.Builder("poteplay-$index-${url.hashCode().toUInt()}")
            .setContentUrl(url)
            .setStreamType(
                if (live) MediaInfo.STREAM_TYPE_LIVE
                else MediaInfo.STREAM_TYPE_BUFFERED
            )
            .setContentType(
                contentTypeOverride ?: item["contentType"] as? String ?: "video/mp4"
            )
            .setMetadata(metadata)
            .setMediaTracks(tracks)
        // Duração desconhecida não se declara: 0 não é
        // "desconhecida", é um filme de zero segundo.
        val durationMs = (item["durationMs"] as? Number)?.toLong() ?: 0L
        if (durationMs > 0) builder.setStreamDuration(durationMs)
        return builder.build()
    }

    private fun loadFailureMessage(
        args: Map<*, *>,
        statusCode: Int?,
        statusMessage: String?,
        mediaError: MediaError?
    ): String {
        val items = (args["queue"] as? List<*>)
            ?.mapNotNull { it as? Map<*, *> } ?: emptyList()
        val first = items.firstOrNull()
        val host = (first?.get("url") as? String)
            ?.let { runCatching { Uri.parse(it).host }.getOrNull() }
        val type = first?.get("contentType") as? String
        val detail = listOfNotNull(
            mediaError?.let { "erro ${it.detailedErrorCode}" },
            mediaError?.reason?.takeIf { it.isNotBlank() },
            statusCode?.takeIf { it != 0 }?.let { "status $it" },
            statusMessage?.takeIf { it.isNotBlank() },
            type?.let { "tipo $it" },
            host?.let { "servidor $it" }
        ).joinToString(", ")
        return "A TV conectou, mas recusou carregar esta fonte" +
            (if (detail.isEmpty()) "" else " ($detail)") +
            ". Pode ser o formato/codec do arquivo, cabeçalho " +
            "que a fonte exige ou o servidor recusando a TV — " +
            "tente outra fonte em Fontes."
    }

    /// Carrega esperando a resposta do receiver. Recusa não
    /// vira sucesso: tenta de novo simplificado (sem legenda
    /// externa/capa/duração declarada — qualquer um pode
    /// derrubar o load) e, se o contêiner não é HLS/DASH/MP4,
    /// uma última vez como MP4 (receiver fareja o arquivo).
    private fun loadQueue(args: Map<*, *>, completion: (Boolean) -> Unit) {
        val generation = ++loadGeneration
        val rawQueue = args["queue"] as? List<*> ?: run {
            lastError = "Fonte sem endereço pra transmitir."
            completion(false)
            return
        }
        val items = rawQueue.mapNotNull { it as? Map<*, *> }
        if (items.isEmpty() || items.any { (it["url"] as? String).isNullOrBlank() }) {
            lastError = "Fonte sem endereço HTTP pra TV buscar sozinha."
            completion(false)
            return
        }
        lastLoadArgs = args
        loadInFlight = true
        startTicker()
        emitState()

        // (simplificado, fallback MP4) por tentativa.
        val attempts = mutableListOf(false to false, true to false)
        val types = items.map { it["contentType"] as? String ?: "video/mp4" }
        if (types.any {
                it != "video/mp4" &&
                    it != "application/x-mpegURL" &&
                    it != "application/dash+xml"
            }
        ) {
            attempts.add(true to true)
        }

        fun finish(ok: Boolean) {
            if (generation != loadGeneration) return
            loadInFlight = false
            if (ok) lastError = null
            emitState()
            completion(ok)
        }

        fun attempt(index: Int) {
            if (generation != loadGeneration) return
            val remote = remote()
            if (remote == null) {
                lastError = "A sessão com a TV caiu antes de carregar."
                finish(false)
                return
            }
            val (simplified, mp4Fallback) = attempts[index]
            val startIndex = ((args["startIndex"] as? Number)?.toInt() ?: 0)
                .coerceIn(0, items.lastIndex)
            val positionMs = ((args["positionMs"] as? Number)?.toLong() ?: 0L)
                .coerceAtLeast(0)
            fun overrideFor(item: Map<*, *>): String? {
                if (!mp4Fallback) return null
                val type = item["contentType"] as? String ?: "video/mp4"
                return if (type == "application/x-mpegURL" ||
                    type == "application/dash+xml"
                ) null else "video/mp4"
            }
            try {
                val pending = if (items.size == 1) {
                    val item = items.first()
                    val active =
                        (item["activeSubtitleIndex"] as? Number)?.toInt() ?: -1
                    val request = MediaLoadRequestData.Builder()
                        .setMediaInfo(
                            mediaInfo(item, 0, simplified, overrideFor(item))
                        )
                        .setAutoplay(true)
                        .setCurrentTime(positionMs)
                        .apply {
                            if (!simplified && active >= 0) {
                                setActiveTrackIds(longArrayOf(active.toLong()))
                            }
                        }
                        .build()
                    remote.load(request)
                } else {
                    val queueItems = items.mapIndexed { itemIndex, item ->
                        val active =
                            (item["activeSubtitleIndex"] as? Number)?.toInt() ?: -1
                        MediaQueueItem.Builder(
                            mediaInfo(
                                item, itemIndex, simplified, overrideFor(item)
                            )
                        )
                            .setAutoplay(true)
                            .apply {
                                if (!simplified && active >= 0) {
                                    setActiveTrackIds(longArrayOf(active.toLong()))
                                }
                            }
                            .build()
                    }.toTypedArray()
                    remote.queueLoad(
                        queueItems, startIndex,
                        MediaStatus.REPEAT_MODE_REPEAT_OFF, positionMs, null
                    )
                }
                var attemptFinished = false
                fun failAttempt(
                    statusCode: Int?,
                    statusMessage: String?,
                    mediaError: MediaError?
                ) {
                    if (attemptFinished || generation != loadGeneration) return
                    attemptFinished = true
                    if (index + 1 < attempts.size) {
                        handler.postDelayed({ attempt(index + 1) }, 800)
                    } else {
                        lastError = loadFailureMessage(
                            args, statusCode, statusMessage, mediaError
                        )
                        finish(false)
                    }
                }
                // Receiver que nem aceita nem recusa não segura
                // a tela pra sempre: 20 s por tentativa.
                handler.postDelayed({
                    failAttempt(null, "sem resposta da TV em 20 segundos", null)
                }, 20000)
                pending.setResultCallback { result ->
                    if (attemptFinished || generation != loadGeneration) {
                        return@setResultCallback
                    }
                    val mediaError = result.mediaError
                    if (result.status.isSuccess && mediaError == null) {
                        attemptFinished = true
                        finish(true)
                    } else {
                        // Receiver pode ainda estar assentando a
                        // sessão: failAttempt respira e tenta
                        // simplificado antes de desistir.
                        failAttempt(
                            result.status.statusCode,
                            result.status.statusMessage,
                            mediaError
                        )
                    }
                }
            } catch (e: Exception) {
                if (index + 1 < attempts.size) {
                    handler.postDelayed({ attempt(index + 1) }, 800)
                } else {
                    lastError = loadFailureMessage(args, null, e.message, null)
                    finish(false)
                }
            }
        }
        attempt(0)
    }

    /**
     * Troca uma faixa pelo ID que o receptor declarou,
     * preservando as faixas ativas dos outros tipos (trocar
     * legenda não derruba o áudio escolhido e vice-versa).
     * [trackId] negativo desliga só aquele tipo (legenda).
     * Só é chamado quando o receptor declarou EDIT_TRACKS +
     * a faixa; sem declaração a UI nem mostra o controle.
     */
    private fun setTrackOfType(type: Int, trackId: Int) {
        val remote = remote() ?: return
        try {
            val status = remote.mediaStatus ?: return
            val tracks = status.mediaInfo?.mediaTracks ?: return
            val keep = status.activeTrackIds
                ?.filter { id ->
                    tracks.firstOrNull { it.id == id }?.type != type
                }?.toMutableList() ?: mutableListOf()
            if (trackId >= 0) {
                // ID que o receptor não declarou não atravessa.
                if (tracks.none { it.id == trackId.toLong() && it.type == type }) {
                    return
                }
                keep.add(trackId.toLong())
            }
            remote.setActiveMediaTracks(keep.toLongArray())
        } catch (_: Exception) {
        }
    }

    private fun setSubtitle(trackId: Int) =
        setTrackOfType(MediaTrack.TYPE_TEXT, trackId)

    private fun setAudioTrack(trackId: Int) =
        setTrackOfType(MediaTrack.TYPE_AUDIO, trackId)

    private fun emitState() {
        val sink = eventSink ?: return
        val session = session()
        val remote = session?.remoteMediaClient
        val status = remote?.mediaStatus
        val playerState = when (status?.playerState) {
            MediaStatus.PLAYER_STATE_PLAYING -> "playing"
            MediaStatus.PLAYER_STATE_PAUSED -> "paused"
            MediaStatus.PLAYER_STATE_BUFFERING,
            MediaStatus.PLAYER_STATE_LOADING -> "buffering"
            else -> "idle"
        }
        // Capacidades DECLARADAS pelo receptor: comandos que
        // ele diz aceitar (supportedMediaCommands) + faixas
        // que ele reporta no MediaInfo. Sem status, nada é
        // declarado (editTracks null) e a UI não mostra
        // controle de áudio/legenda — nunca prometer troca
        // que a TV não declarou aceitar.
        val editTracks: Boolean? = status?.let {
            (it.supportedMediaCommands and
                MediaStatus.COMMAND_EDIT_TRACKS) != 0L
        }
        val declaredTracks = status?.mediaInfo?.mediaTracks
            ?.map { track ->
                mapOf(
                    "id" to track.id,
                    "type" to when (track.type) {
                        MediaTrack.TYPE_AUDIO -> "audio"
                        MediaTrack.TYPE_TEXT -> "text"
                        MediaTrack.TYPE_VIDEO -> "video"
                        else -> "unknown"
                    },
                    "label" to track.name,
                    "language" to track.language
                )
            } ?: emptyList()
        sink.success(
            mapOf(
                "available" to (castContext != null),
                "connected" to (session?.isConnected == true),
                "connecting" to (pendingLoad != null || loadInFlight ||
                    (session != null && session.isConnecting)),
                "deviceName" to session?.castDevice?.friendlyName,
                "playerState" to playerState,
                "positionMs" to (remote?.approximateStreamPosition ?: 0L),
                "durationMs" to (remote?.streamDuration ?: 0L).coerceAtLeast(0L),
                "volume" to (session?.volume ?: 1.0),
                "muted" to (session?.isMute == true),
                "queueLength" to (status?.queueItemCount ?: 0),
                "queueIndex" to (status?.let {
                    it.queueItems.indexOfFirst { item ->
                        item.itemId == it.currentItemId
                    }
                } ?: -1),
                "editTracks" to editTracks,
                "tracks" to declaredTracks,
                "activeTrackIds" to
                    (status?.activeTrackIds?.toList() ?: emptyList<Long>()),
                "error" to lastError
            )
        )
    }

    fun dispose() {
        handler.removeCallbacks(ticker)
        tickerRunning = false
        stopDiscovery()
        try {
            castContext?.sessionManager?.removeSessionManagerListener(
                sessionListener, CastSession::class.java
            )
        } catch (_: Exception) {
        }
    }
}
