import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Chromecast (Google Cast) com o **Default Media Receiver** do
/// Google: sem registro, sem validação e sem taxa — o ID público
/// `CC1AD845` é do próprio Google. Receiver próprio/estilizado
/// (marca do PotePlay na TV) exigiria conta no Cast Developer
/// Console (US$ 5 uma vez); fica pra depois, se valer.
///
/// O celular é o controle: descobre aparelhos na rede, envia a
/// URL da fonte e o Chromecast/TV busca o vídeo direto. Por isso
/// fonte que exige header/cookie da extensão, MKV/codec exótico
/// ou legenda ASS/SRT pode ser recusada pelo receiver — o
/// servidor da casa (docs/servidor-cliente-fino.md) é quem vai
/// resolver isso com proxy/remux/legenda convertida. Aqui a
/// interface avisa antes, nunca finge que vai tocar.
const String castDefaultReceiverAppId = 'CC1AD845';

/// Legenda que o Default Media Receiver aceita: só WebVTT e
/// TTML. SRT/ASS/SBV ele recusa (precisaria converter no
/// servidor). Null = formato não aceito.
String? castSubtitleContentType(String url) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  if (path.endsWith('.vtt')) return 'text/vtt';
  if (path.endsWith('.ttml') || path.endsWith('.dfxp')) {
    return 'application/ttml+xml';
  }
  return null;
}

/// Tipo de conteúdo pro receiver. HLS/DASH pelo caminho; o resto
/// pelo contêiner. Desconhecido vira MP4 (o receiver tenta).
String castContentType(String url, {String? filename}) {
  final probe = '${filename ?? ''} ${Uri.tryParse(url)?.path ?? url}'
      .toLowerCase();
  if (probe.contains('.m3u8')) return 'application/x-mpegURL';
  if (probe.contains('.mpd')) return 'application/dash+xml';
  if (probe.contains('.mkv')) return 'video/x-matroska';
  if (probe.contains('.webm')) return 'video/webm';
  if (probe.contains('.mov')) return 'video/quicktime';
  if (probe.contains('.ts')) return 'video/mp2t';
  return 'video/mp4';
}

/// Avisos honestos antes de transmitir uma fonte. Vazio = caminho
/// limpo. Não bloqueia: quem decide é a pessoa, sabendo o risco.
List<String> castSourceWarnings({
  required String? url,
  bool notWebReady = false,
  bool hasHeaders = false,
  String? filename,
  List<String> subtitleUrls = const [],
}) {
  final warnings = <String>[];
  final uri = url == null ? null : Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    warnings.add(
      'Esta fonte não tem endereço HTTP pra TV buscar sozinha '
      '(torrent sem resolver, arquivo local ou link interno).',
    );
    return warnings;
  }
  if (hasHeaders) {
    warnings.add(
      'A fonte exige cabeçalhos (User-Agent/Referer) que o '
      'Chromecast não envia — pode ser recusada pelo servidor.',
    );
  }
  if (notWebReady) {
    warnings.add(
      'A extensão avisou que o arquivo pode precisar de conversão '
      'em player web; o Chromecast pode não tocar.',
    );
  }
  if (castContentType(url!, filename: filename) == 'video/x-matroska') {
    warnings.add(
      'MKV nem sempre toca no Chromecast (depende dos codecs '
      'dentro do arquivo).',
    );
  }
  if (subtitleUrls.isNotEmpty &&
      subtitleUrls.every((u) => castSubtitleContentType(u) == null)) {
    warnings.add(
      'As legendas desta fonte não são WebVTT/TTML, formato que o '
      'Chromecast aceita — o vídeo vai sem legenda externa.',
    );
  }
  return warnings;
}

class CastSubtitle {
  const CastSubtitle({required this.lang, required this.url, this.label});

  final String lang;
  final String url;
  final String? label;

  String? get contentType => castSubtitleContentType(url);

  Map<String, Object?> toMap() => {
    'lang': lang,
    'url': url,
    'label': label ?? lang,
    'contentType': contentType,
  };
}

/// Um item da fila do receiver (o atual e, quando a fonte do
/// próximo episódio já é conhecida, os seguintes).
class CastMediaItem {
  const CastMediaItem({
    required this.url,
    required this.title,
    this.subtitle,
    this.posterUrl,
    this.contentType,
    this.live = false,
    this.durationMs = 0,
    this.subtitles = const [],
    this.activeSubtitleIndex = -1,
  });

  final String url;
  final String title;
  final String? subtitle;
  final String? posterUrl;
  final String? contentType;
  final bool live;
  final int durationMs;

  /// Só as que o receiver aceita (WebVTT/TTML) atravessam.
  final List<CastSubtitle> subtitles;

  /// Índice em [subtitles] já ligado ao abrir (-1 = nenhuma).
  final int activeSubtitleIndex;

  List<CastSubtitle> get acceptedSubtitles => [
    for (final s in subtitles)
      if (s.contentType != null) s,
  ];

  Map<String, Object?> toMap() {
    final accepted = acceptedSubtitles;
    // O índice ativo é na lista original; traduz pro aceito.
    var active = -1;
    if (activeSubtitleIndex >= 0 && activeSubtitleIndex < subtitles.length) {
      active = accepted.indexOf(subtitles[activeSubtitleIndex]);
    }
    return {
      'url': url,
      'title': title,
      'subtitle': subtitle,
      'posterUrl': posterUrl,
      'contentType': contentType ?? castContentType(url),
      'live': live,
      'durationMs': durationMs,
      'subtitles': [for (final s in accepted) s.toMap()],
      'activeSubtitleIndex': active,
    };
  }
}

/// Uma faixa que o RECEPTOR declarou no estado da mídia
/// (MediaInfo.mediaTracks do Cast; num receptor DLNA seria a
/// faixa declarada nas ações/estado dele). Faixa que só a
/// fonte conhece, sem o receptor declarar, não vira controle:
/// prometer troca de áudio/legenda que a TV não declarou é
/// botão decorativo.
class CastTrack {
  const CastTrack({
    required this.id,
    required this.type,
    this.label,
    this.language,
  });

  /// ID da faixa no receptor (é ele que volta no comando de
  /// troca — nunca o índice na nossa lista).
  final int id;

  /// audio | text | video (como o nativo traduz o tipo).
  final String type;
  final String? label;
  final String? language;

  bool get isAudio => type == 'audio';
  bool get isText => type == 'text';

  String get displayLabel {
    final name = label?.trim();
    if (name != null && name.isNotEmpty) return name;
    final lang = language?.trim();
    if (lang != null && lang.isNotEmpty) return lang;
    return isAudio ? 'Áudio' : 'Legenda';
  }

  static CastTrack? fromMap(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final type = value['type']?.toString() ?? '';
    if (id is! num || type.isEmpty) return null;
    return CastTrack(
      id: id.toInt(),
      type: type,
      label: value['label']?.toString(),
      language: value['language']?.toString(),
    );
  }
}

/// O que o receptor DECLAROU que aceita controlar. Hoje quem
/// alimenta é o Cast (supportedMediaCommands com EDIT_TRACKS
/// + faixas do MediaInfo). DLNA ainda não tem descoberta/
/// controle no app — quando tiver, as capacidades declaradas
/// dele (ações de transporte/faixas) entram neste mesmo
/// modelo; sem declaração, [editTracks] fica null e nenhum
/// controle de faixa aparece.
class CastReceiverCapabilities {
  const CastReceiverCapabilities({
    this.editTracks,
    this.tracks = const [],
    this.activeTrackIds = const [],
  });

  /// Receptor declarou que aceita trocar faixas
  /// (COMMAND_EDIT_TRACKS no Cast). Null = não declarou /
  /// estado ainda não chegou: não prometer.
  final bool? editTracks;
  final List<CastTrack> tracks;
  final List<int> activeTrackIds;

  List<CastTrack> get audioTracks => [
    for (final t in tracks)
      if (t.isAudio) t,
  ];

  List<CastTrack> get subtitleTracks => [
    for (final t in tracks)
      if (t.isText) t,
  ];

  /// Controle de legenda só com declaração + faixa de texto
  /// declarada pelo receptor.
  bool get canControlSubtitles =>
      editTracks == true && subtitleTracks.isNotEmpty;

  /// Controle de áudio só com declaração + escolha real
  /// (mais de uma faixa declarada; uma só não é escolha).
  bool get canControlAudio => editTracks == true && audioTracks.length > 1;

  int? get activeSubtitleTrackId {
    for (final t in subtitleTracks) {
      if (activeTrackIds.contains(t.id)) return t.id;
    }
    return null;
  }

  int? get activeAudioTrackId {
    for (final t in audioTracks) {
      if (activeTrackIds.contains(t.id)) return t.id;
    }
    return null;
  }

  static CastReceiverCapabilities fromMap(Map<dynamic, dynamic> m) {
    final rawTracks = m['tracks'];
    final rawActive = m['activeTrackIds'];
    return CastReceiverCapabilities(
      editTracks: m['editTracks'] is bool ? m['editTracks'] as bool : null,
      tracks: [
        if (rawTracks is List)
          for (final e in rawTracks) ?CastTrack.fromMap(e),
      ],
      activeTrackIds: [
        if (rawActive is List)
          for (final e in rawActive)
            if (e is num) e.toInt(),
      ],
    );
  }
}

/// Posição que a TROCA de fonte deve manter na TV: a do
/// receptor agora; se ele zerou (fonte recusada/erro), a
/// última posição conhecida da sessão; nunca o marcador
/// antigo por cima de uma posição atual válida (a pessoa pode
/// ter voltado o vídeo de propósito). Troca de fonte é
/// continuação: sem pergunta continuar/começar.
int castSwitchPositionMs({
  required int receiverPositionMs,
  required int lastKnownPositionMs,
}) => receiverPositionMs > 0 ? receiverPositionMs : lastKnownPositionMs;

/// Por que a TV não tocou a fonte, pra troca automática
/// decidir sem repetir o erro errado (Leandro, 01/01/2027):
/// formato/codec troca na hora pra próxima da hierarquia e
/// nunca repete a recusada; timeout/lentidão ganha 2ª e 3ª
/// tentativa na MESMA fonte antes de trocar; falha de
/// sessão/aparelho não é culpa da fonte — trocar não resolve
/// e só queimaria a lista.
enum CastFailureKind { format, timeout, session, other }

/// Classifica o erro (texto do nativo ou timeout nosso).
/// Timeout é conferido antes de formato porque a mensagem
/// de recusa do nativo cita formato/codec mesmo quando o
/// detalhe foi "sem resposta da TV".
CastFailureKind castFailureKind(String? error, {bool timedOut = false}) {
  if (timedOut) return CastFailureKind.timeout;
  final e = (error ?? '').toLowerCase();
  if (e.isEmpty) return CastFailureKind.other;
  if (e.contains('sem resposta') ||
      e.contains('não respondeu') ||
      e.contains('nao respondeu') ||
      e.contains('timeout') ||
      e.contains('timed out') ||
      e.contains('demorou')) {
    return CastFailureKind.timeout;
  }
  if (e.contains('não consegui conectar') ||
      e.contains('aparelho não encontrado') ||
      e.contains('indisponível neste aparelho') ||
      e.contains('sessão com a tv caiu') ||
      e.contains('sessão com o aparelho encerrou') ||
      e.contains('sem transmissão ativa') ||
      e.contains('conexão cancelada') ||
      e.contains('google cast indisponível')) {
    return CastFailureKind.session;
  }
  if (e.contains('formato') ||
      e.contains('codec') ||
      e.contains('recusou esta fonte') ||
      e.contains('recusou carregar') ||
      e.contains('não conseguiu carregar') ||
      e.contains('não aceitou tocar')) {
    return CastFailureKind.format;
  }
  return CastFailureKind.other;
}

/// O que fazer depois de uma falha de cast.
enum CastFallbackAction { retrySame, switchNext, giveUp }

/// Tentativas da mesma fonte em timeout/lentidão (1ª + 2ª +
/// 3ª) antes de descer a hierarquia.
const int castTimeoutMaxAttempts = 3;

/// Decisão da troca automática: [attempt] é quantas vezes a
/// fonte atual já foi tentada (1 = primeira falha).
CastFallbackAction castFallbackAction({
  required CastFailureKind kind,
  required int attempt,
  required bool hasNext,
}) {
  switch (kind) {
    case CastFailureKind.session:
      return CastFallbackAction.giveUp;
    case CastFailureKind.timeout:
      if (attempt < castTimeoutMaxAttempts) {
        return CastFallbackAction.retrySame;
      }
      return hasNext
          ? CastFallbackAction.switchNext
          : CastFallbackAction.giveUp;
    case CastFailureKind.format:
    case CastFailureKind.other:
      // Recusa de formato/codec nunca repete a mesma fonte.
      return hasNext
          ? CastFallbackAction.switchNext
          : CastFallbackAction.giveUp;
  }
}

/// Aviso honesto da troca automática (a tela mostra isto —
/// trocar em silêncio fingiria que a primeira fonte tocou).
String castAutoSwitchNotice({
  required CastFailureKind kind,
  required String nextLabel,
}) => switch (kind) {
  CastFailureKind.timeout =>
    'A TV não respondeu nesta fonte nem na 3ª tentativa — '
        'trocando pra próxima da hierarquia: $nextLabel.',
  CastFailureKind.format =>
    'A TV recusou esta fonte (formato/codec) — trocando pra '
        'próxima da hierarquia: $nextLabel.',
  _ =>
    'A TV recusou esta fonte — trocando pra próxima da '
        'hierarquia: $nextLabel.',
};

class CastDevice {
  const CastDevice({
    required this.id,
    required this.name,
    this.description,
    this.selected = false,
  });

  final String id;
  final String name;
  final String? description;
  final bool selected;

  static CastDevice? fromMap(Object? value) {
    if (value is! Map) return null;
    final id = value['id']?.toString() ?? '';
    final name = value['name']?.toString() ?? '';
    if (id.isEmpty || name.isEmpty) return null;
    return CastDevice(
      id: id,
      name: name,
      description: value['description']?.toString(),
      selected: value['selected'] == true,
    );
  }
}

/// Estado da transmissão vindo do nativo (sessão + RemoteMediaClient).
class CastPlaybackState {
  const CastPlaybackState({
    this.available = false,
    this.connected = false,
    this.connecting = false,
    this.deviceName,
    this.playerState = 'idle',
    this.positionMs = 0,
    this.durationMs = 0,
    this.volume = 1,
    this.muted = false,
    this.queueLength = 0,
    this.queueIndex = -1,
    this.capabilities = const CastReceiverCapabilities(),
    this.error,
  });

  /// Play Services/Cast presente no aparelho (sem ele, sem botão).
  final bool available;
  final bool connected;
  final bool connecting;
  final String? deviceName;

  /// idle | buffering | playing | paused
  final String playerState;
  final int positionMs;
  final int durationMs;
  final double volume;
  final bool muted;
  final int queueLength;
  final int queueIndex;

  /// Capacidades/faixas que o receptor declarou neste estado.
  /// Sem declaração, controles de áudio/legenda não aparecem.
  final CastReceiverCapabilities capabilities;
  final String? error;

  bool get playing => playerState == 'playing';

  static CastPlaybackState fromMap(Map<dynamic, dynamic> m) {
    int asInt(Object? v) => v is num ? v.toInt() : 0;
    return CastPlaybackState(
      available: m['available'] == true,
      connected: m['connected'] == true,
      connecting: m['connecting'] == true,
      deviceName: m['deviceName']?.toString(),
      playerState: m['playerState']?.toString() ?? 'idle',
      positionMs: asInt(m['positionMs']),
      durationMs: asInt(m['durationMs']),
      volume: m['volume'] is num ? (m['volume'] as num).toDouble() : 1,
      muted: m['muted'] == true,
      queueLength: asInt(m['queueLength']),
      queueIndex: m['queueIndex'] is num ? asInt(m['queueIndex']) : -1,
      capabilities: CastReceiverCapabilities.fromMap(m),
      error: m['error']?.toString(),
    );
  }
}

/// Resultado do conectar+carregar vindo do nativo: mapa
/// {ok, error} (erro viaja junto, sem depender do evento de
/// estado chegar antes da tela ler o motivo). Bool puro é o
/// formato antigo, aceito por segurança.
({bool ok, String? error}) castConnectResult(Object? raw) {
  if (raw is Map) {
    final error = raw['error']?.toString().trim();
    return (
      ok: raw['ok'] == true,
      error: error == null || error.isEmpty ? null : error,
    );
  }
  return (ok: raw == true, error: null);
}

/// Ponte com o sender nativo Android (CastBridge.kt). Fora do
/// Android tudo é no-op/indisponível — PC não tem SDK sender
/// oficial (só navegador Chromium), então sem botão lá.
class CastService {
  CastService._();

  static final CastService instance = CastService._();

  static const _channel = MethodChannel('poteplay/cast');
  static const _events = EventChannel('poteplay/cast/events');

  Stream<CastPlaybackState>? _states;

  /// Motivo da última falha de conectar/carregar, do próprio
  /// resultado nativo (a tela mostra isto quando o estado ao
  /// vivo ainda não trouxe o erro).
  String? lastConnectError;

  bool get supportedPlatform => Platform.isAndroid;

  Stream<CastPlaybackState> get states {
    if (!supportedPlatform) {
      return Stream.value(const CastPlaybackState());
    }
    return _states ??= _events.receiveBroadcastStream().map((event) {
      if (event is Map) return CastPlaybackState.fromMap(event);
      return const CastPlaybackState();
    });
  }

  Future<bool> available() async {
    if (!supportedPlatform) return false;
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<List<CastDevice>> startDiscovery() async {
    if (!supportedPlatform) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('startDiscovery');
      return [for (final e in raw ?? const []) ?CastDevice.fromMap(e)];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  Future<void> stopDiscovery() => _call('stopDiscovery');

  /// Conecta no aparelho e já carrega a fila na posição atual.
  /// False = sessão não abriu OU o receiver recusou o load
  /// (antes o load recusado voltava "ok" e a TV ficava parada
  /// em 0:00 sem erro); o motivo fica em [lastConnectError].
  Future<bool> connectAndLoad({
    required String deviceId,
    required List<CastMediaItem> queue,
    int startIndex = 0,
    int positionMs = 0,
  }) async {
    if (!supportedPlatform || queue.isEmpty) return false;
    lastConnectError = null;
    try {
      final raw = await _channel.invokeMethod<Object?>('connectAndLoad', {
        'deviceId': deviceId,
        'queue': [for (final item in queue) item.toMap()],
        'startIndex': startIndex,
        'positionMs': positionMs,
      });
      final result = castConnectResult(raw);
      lastConnectError = result.error;
      return result.ok;
    } on PlatformException catch (e) {
      lastConnectError = e.message;
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Conecta no aparelho SEM carregar mídia (Leandro,
  /// 31/12/2026): pareia primeiro, e o que a pessoa
  /// reproduzir depois (filme, episódio, canal) já vai pra
  /// TV porque a sessão está aberta. False = sessão não
  /// abriu; o motivo fica em [lastConnectError].
  Future<bool> connectOnly({required String deviceId}) async {
    if (!supportedPlatform) return false;
    lastConnectError = null;
    try {
      final raw = await _channel.invokeMethod<Object?>('connect', {
        'deviceId': deviceId,
      });
      final result = castConnectResult(raw);
      lastConnectError = result.error;
      return result.ok;
    } on PlatformException catch (e) {
      lastConnectError = e.message;
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Troca a fonte SEM encerrar a sessão: carrega o item novo
  /// no receptor já conectado, na posição dada (continuação —
  /// quem chama decide a posição, sem pergunta). False =
  /// receptor recusou/sem sessão; o motivo fica em
  /// [lastConnectError] e a sessão NÃO é desconectada, pra
  /// pessoa pular pra outra fonte em Fontes.
  Future<bool> loadSource({
    required CastMediaItem item,
    int positionMs = 0,
  }) async {
    if (!supportedPlatform || item.url.isEmpty) return false;
    lastConnectError = null;
    try {
      final raw = await _channel.invokeMethod<Object?>('load', {
        'queue': [item.toMap()],
        'startIndex': 0,
        'positionMs': positionMs,
      });
      final result = castConnectResult(raw);
      lastConnectError = result.error;
      return result.ok;
    } on PlatformException catch (e) {
      lastConnectError = e.message;
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> play() => _call('play');
  Future<void> pause() => _call('pause');
  Future<void> stop() => _call('stop');
  Future<void> seek(int positionMs) =>
      _call('seek', {'positionMs': positionMs});
  Future<void> setVolume(double volume) =>
      _call('setVolume', {'volume': volume.clamp(0.0, 1.0)});
  Future<void> setMuted(bool muted) => _call('setMuted', {'muted': muted});

  /// Legenda pelo ID de faixa que o receptor declarou
  /// (-1 desliga só a legenda, mantém o áudio ativo).
  Future<void> setSubtitle(int trackId) =>
      _call('setSubtitle', {'index': trackId});

  /// Áudio pelo ID de faixa que o receptor declarou
  /// (mantém a legenda ativa).
  Future<void> setAudioTrack(int trackId) =>
      _call('setAudioTrack', {'index': trackId});

  Future<void> queueNext() => _call('queueNext');
  Future<void> queuePrevious() => _call('queuePrevious');

  /// Encerra a sessão (a TV volta pra tela inicial do Cast).
  Future<void> disconnect() => _call('disconnect');

  Future<void> _call(String method, [Map<String, Object?>? args]) async {
    if (!supportedPlatform) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } on PlatformException {
      // Controle de cast falhar nunca derruba o player local.
    } on MissingPluginException {
      // Build sem a ponte (outra plataforma): silêncio.
    }
  }
}

/// Resolve o próximo item (ex.: próximo episódio) quando a
/// fila local acaba. Quem chama sabe montar título/fonte;
/// a sessão só pede, enfileira e toca. Null = não há próximo
/// (fim da temporada, sem fonte HTTP, pessoa cancelou).
typedef CastNextResolver = Future<CastMediaItem?> Function(
  CastMediaItem current,
);

/// Adicionar mídia manualmente: quem chama abre a escolha
/// (catálogo, Fontes, busca) e devolve o item escolhido.
/// Null = pessoa desistiu; nada entra na fila.
typedef CastManualAddCallback = Future<CastMediaItem?> Function();

/// Progresso do item que está na TV (a cada ~5 s e uma vez
/// final ao terminar/desconectar). O item viaja junto porque
/// a fila avança sozinha: salvar progresso sem saber de qual
/// episódio é gravaria a posição do próximo no anterior.
typedef CastProgressCallback = void Function(
  CastMediaItem item,
  Duration position,
  Duration duration,
);

/// Item atual mudou (avanço da fila, troca de fonte, registro
/// ou encerramento com null).
typedef CastItemChangedCallback = void Function(CastMediaItem? item);

/// Conectar+carregar fila no receiver (assinatura do
/// CastService.connectAndLoad; pública pra injeção em teste).
typedef CastConnectFunction = Future<bool> Function({
  required String deviceId,
  required List<CastMediaItem> queue,
  int startIndex,
  int positionMs,
});

/// Conectar sem mídia (assinatura do
/// CastService.connectOnly; pública pra injeção em teste).
typedef CastConnectOnlyFunction = Future<bool> Function({
  required String deviceId,
});

/// Carregar item avulso na sessão aberta (assinatura
/// simplificada do CastService.loadSource; idem).
typedef CastLoadFunction = Future<bool> Function(
  CastMediaItem item,
  int positionMs,
);

/// Sessão global de transmissão: o que está na TV, a fila
/// (atual + próximos já resolvidos), o estado do receptor e
/// os callbacks de quem montou a transmissão — num lugar só,
/// pra barra minimizada, botão de conectar e tela de controle
/// lerem o mesmo estado sem cada um assinar o nativo.
///
/// Quem conecta registra: [connect] faz conectar+registrar
/// num passo; quem já conectou pelo [CastService] chama
/// [register]/[registerQueue] logo depois do sucesso. A tela
/// direta (cast_ui.dart) já registra ao conectar.
///
/// Fila × receptor: ao conectar, a fila inteira (atual +
/// próximos resolvidos) vai pro receiver, que avança sozinho
/// entre eles — a sessão sincroniza o item atual pelo
/// `queueIndex` do estado. Item enfileirado DEPOIS de
/// conectar ([enqueue]/[addManualMedia]) não tem como entrar
/// na fila nativa (a ponte não expõe queueAppend): fica na
/// fila local e a sessão carrega ele quando o atual termina
/// (ou no [playNext] manual). Sem próximo resolvido, o fim
/// do item pede o próximo ao [CastNextResolver] registrado.
///
/// Segurança de sessão velha: se a conexão cai (ou outra
/// transmissão começa por fora, ex.: diálogo do player), a
/// fila registrada vira "velha" ([isStale]): barra some,
/// progresso e avanço automático param — nunca carregar o
/// próximo episódio de uma sessão que já acabou por cima de
/// outra transmissão. Registrar/conectar de novo reativa.
class CastSession extends ChangeNotifier {
  CastSession._() : this._internal();

  /// Só pra teste: injeta estado/comandos sem ponte nativa.
  /// Sem [states], alimente com [debugHandleState].
  @visibleForTesting
  CastSession.forTesting({
    Stream<CastPlaybackState>? states,
    CastConnectFunction? connectAndLoad,
    CastConnectOnlyFunction? connectOnly,
    CastLoadFunction? loadItem,
    Future<void> Function()? queueNext,
    Future<void> Function()? queuePrevious,
    Future<void> Function()? play,
    Future<void> Function()? pause,
    Future<void> Function()? disconnect,
  }) : this._internal(
         states: states,
         connectAndLoad: connectAndLoad,
         connectOnly: connectOnly,
         loadItem: loadItem,
         queueNext: queueNext,
         queuePrevious: queuePrevious,
         play: play,
         pause: pause,
         disconnect: disconnect,
       );

  CastSession._internal({
    Stream<CastPlaybackState>? states,
    CastConnectFunction? connectAndLoad,
    CastConnectOnlyFunction? connectOnly,
    CastLoadFunction? loadItem,
    Future<void> Function()? queueNext,
    Future<void> Function()? queuePrevious,
    Future<void> Function()? play,
    Future<void> Function()? pause,
    Future<void> Function()? disconnect,
  }) : _statesOverride = states,
       _connectFn =
           connectAndLoad ??
           (({
             required deviceId,
             required queue,
             startIndex = 0,
             positionMs = 0,
           }) => CastService.instance.connectAndLoad(
             deviceId: deviceId,
             queue: queue,
             startIndex: startIndex,
             positionMs: positionMs,
           )),
       _connectOnlyFn =
           connectOnly ??
           (({required deviceId}) =>
               CastService.instance.connectOnly(deviceId: deviceId)),
       _loadFn =
           loadItem ??
           ((item, positionMs) => CastService.instance.loadSource(
             item: item,
             positionMs: positionMs,
           )),
       _queueNextFn = queueNext ?? CastService.instance.queueNext,
       _queuePreviousFn = queuePrevious ?? CastService.instance.queuePrevious,
       _playFn = play ?? CastService.instance.play,
       _pauseFn = pause ?? CastService.instance.pause,
       _disconnectFn = disconnect ?? CastService.instance.disconnect;

  static final CastSession instance = CastSession._();

  final Stream<CastPlaybackState>? _statesOverride;
  final CastConnectFunction _connectFn;
  final CastConnectOnlyFunction _connectOnlyFn;
  final CastLoadFunction _loadFn;
  final Future<void> Function() _queueNextFn;
  final Future<void> Function() _queuePreviousFn;
  final Future<void> Function() _playFn;
  final Future<void> Function() _pauseFn;
  final Future<void> Function() _disconnectFn;

  StreamSubscription<CastPlaybackState>? _stateSub;
  CastPlaybackState _state = const CastPlaybackState();
  List<CastMediaItem> _queue = const [];
  int _currentIndex = -1;

  /// Mapeamento fila local × fila do receiver: o item nativo
  /// `i` é o local `_nativeBaseIndex + i`, e o receiver tem
  /// `_nativeQueueLength` itens. Enfileirar depois de
  /// conectar não muda os dois — é assim que a sessão sabe
  /// se o próximo já está na TV (queueNext nativo) ou só
  /// aqui (carregar na mão quando o atual terminar).
  int _nativeBaseIndex = 0;
  int _nativeQueueLength = 0;

  CastNextResolver? _resolveNext;
  CastManualAddCallback? _onAddManualMedia;
  CastProgressCallback? _onProgress;
  CastItemChangedCallback? _onItemChanged;

  /// Fila de uma conexão que já acabou/foi substituída por
  /// fora: guardada pra leitura, mas sem barra, sem progresso
  /// e sem avanço automático até registrar de novo.
  bool _stale = false;

  /// Registro/conexão esperando o evento de conectado: a
  /// próxima conexão que abrir é desta sessão (não vira
  /// velha). Registrar desconectado reivindica a próxima
  /// conexão — por isso o registro é ao conectar, não antes.
  bool _awaitingConnection = false;

  /// Geração do conectar: tentativa que volta depois de
  /// outra já ter começado (timeout da tela + 2ª tentativa/
  /// troca de fonte) não registra a fila velha por cima.
  int _connectGeneration = 0;
  bool _advancing = false;
  bool _resolvingNext = false;
  int _finishedIndex = -1;
  int _lastPositionMs = 0;
  int _lastDurationMs = 0;
  int _lastProgressMs = -100000;
  String? _lastError;

  /// Estado bruto do receptor (sessão + player + fila nativa).
  CastPlaybackState get state => _state;
  bool get connected => _state.connected;
  bool get connecting => _state.connecting;
  bool get playing => _state.playing;
  bool get buffering => connected && _state.playerState == 'buffering';
  String? get deviceName => _state.deviceName;
  int get positionMs => _state.positionMs;
  int get durationMs => _state.durationMs;
  String? get lastError => _state.error ?? _lastError;
  bool get isStale => _stale;

  /// Fila inteira (atual + próximos), só leitura.
  List<CastMediaItem> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  CastMediaItem? get currentItem =>
      _currentIndex >= 0 && _currentIndex < _queue.length
      ? _queue[_currentIndex]
      : null;

  /// Próximos já resolvidos, depois do atual.
  List<CastMediaItem> get upcoming => _currentIndex < 0
      ? const []
      : List.unmodifiable(_queue.skip(_currentIndex + 1));

  /// Tem pra onde avançar: próximo resolvido ou resolver
  /// registrado (que pode ainda devolver null no fim).
  bool get hasNext => upcoming.isNotEmpty || _resolveNext != null;
  bool get canPlayNext => connected && !_stale && hasNext;
  bool get canPlayPrevious => connected && !_stale && _currentIndex > 0;
  bool get hasManualAdd => _onAddManualMedia != null;

  /// Botão da dock mostra a capa: item registrado, sessão viva
  /// e receptor conectado/conectando.
  bool get visible =>
      currentItem != null && !_stale && (connected || connecting);

  /// Conectado na TV sem mídia ainda (pareou primeiro): o
  /// próximo filme/episódio/canal reproduzido vai direto pra
  /// ela. Botão mostra conectado, sem capa.
  bool get connectedWithoutMedia => connected && currentItem == null;

  /// Começa a ouvir o estado nativo (uma vez). Registro e
  /// conexão já chamam; quem monta botão/barra NÃO chama —
  /// ouvir liga o ticker de 1 s da ponte, e antes da primeira
  /// transmissão o botão desconectado já é a verdade. Quem
  /// quiser refletir transmissão aberta antes do app (reabriu
  /// o app com a TV tocando) chama isto uma vez na abertura,
  /// sabendo do ticker.
  void ensureListening() {
    if (_stateSub != null) return;
    final stream =
        _statesOverride ??
        (CastService.instance.supportedPlatform
            ? CastService.instance.states
            : null);
    if (stream == null) return;
    _stateSub = stream.listen(_onState);
  }

  /// Registra a transmissão que acabou de conectar: item
  /// atual + próximos já resolvidos. Callbacks substituem os
  /// da transmissão anterior (null limpa — callback de outro
  /// título nunca vaza pra esta sessão).
  void register({
    required CastMediaItem item,
    List<CastMediaItem> upcoming = const [],
    CastNextResolver? resolveNext,
    CastManualAddCallback? onAddManualMedia,
    CastProgressCallback? onProgress,
    CastItemChangedCallback? onItemChanged,
  }) {
    registerQueue(
      queue: [item, ...upcoming],
      resolveNext: resolveNext,
      onAddManualMedia: onAddManualMedia,
      onProgress: onProgress,
      onItemChanged: onItemChanged,
    );
  }

  /// Igual ao [register], com a fila já montada e o atual em
  /// [startIndex]. [nativeQueueLength] é quantos itens a
  /// partir do atual foram de fato carregados no receiver;
  /// sem passar, presume a fila inteira a partir do atual
  /// (o que [connect]/connectAndLoad com a fila fazem).
  void registerQueue({
    required List<CastMediaItem> queue,
    int startIndex = 0,
    int? nativeQueueLength,
    CastNextResolver? resolveNext,
    CastManualAddCallback? onAddManualMedia,
    CastProgressCallback? onProgress,
    CastItemChangedCallback? onItemChanged,
  }) {
    if (queue.isEmpty) {
      clear();
      return;
    }
    ensureListening();
    _queue = List.of(queue);
    _currentIndex = startIndex.clamp(0, queue.length - 1);
    _nativeBaseIndex = _currentIndex;
    _nativeQueueLength = (nativeQueueLength ?? queue.length - _currentIndex)
        .clamp(0, queue.length - _currentIndex);
    _resolveNext = resolveNext;
    _onAddManualMedia = onAddManualMedia;
    _onProgress = onProgress;
    _onItemChanged = onItemChanged;
    _stale = false;
    _awaitingConnection = !_state.connected;
    _finishedIndex = -1;
    _lastError = null;
    _resetProgressTracking();
    notifyListeners();
    _onItemChanged?.call(currentItem);
  }

  /// Conecta no aparelho já carregando atual + próximos
  /// resolvidos no receiver e registra a sessão no sucesso.
  /// Falha não registra (sessão anterior, se houver, fica
  /// como estava; o motivo fica em [lastError] e no
  /// CastService.lastConnectError).
  Future<bool> connect({
    required String deviceId,
    required CastMediaItem item,
    List<CastMediaItem> upcoming = const [],
    int positionMs = 0,
    CastNextResolver? resolveNext,
    CastManualAddCallback? onAddManualMedia,
    CastProgressCallback? onProgress,
    CastItemChangedCallback? onItemChanged,
  }) async {
    ensureListening();
    final wasStale = _stale;
    final generation = ++_connectGeneration;
    // A conexão que abrir agora é desta chamada: o evento de
    // conectado pode chegar antes do resultado do load.
    _awaitingConnection = true;
    _stale = false;
    final queue = [item, ...upcoming];
    final ok = await _connectFn(
      deviceId: deviceId,
      queue: queue,
      startIndex: 0,
      positionMs: positionMs,
    );
    if (generation != _connectGeneration) return false;
    if (!ok) {
      _awaitingConnection = false;
      _stale = wasStale && _queue.isNotEmpty;
      _lastError = CastService.instance.lastConnectError;
      notifyListeners();
      return false;
    }
    registerQueue(
      queue: queue,
      resolveNext: resolveNext,
      onAddManualMedia: onAddManualMedia,
      onProgress: onProgress,
      onItemChanged: onItemChanged,
    );
    return true;
  }

  /// Conecta no aparelho SEM mídia (Leandro, 31/12/2026):
  /// pareia primeiro e reproduzir depois já joga pra TV —
  /// quem reproduz lê [connected] e carrega na sessão aberta.
  /// Fila de transmissão anterior não sobrevive: conectar
  /// vazio é destino novo, progresso final sai antes.
  /// Falha não mexe na sessão anterior.
  Future<bool> connectToDevice({required String deviceId}) async {
    ensureListening();
    final wasStale = _stale;
    final generation = ++_connectGeneration;
    _awaitingConnection = true;
    _stale = false;
    final ok = await _connectOnlyFn(deviceId: deviceId);
    if (generation != _connectGeneration) return false;
    if (!ok) {
      _awaitingConnection = false;
      _stale = wasStale && _queue.isNotEmpty;
      _lastError = CastService.instance.lastConnectError;
      notifyListeners();
      return false;
    }
    if (_queue.isNotEmpty) {
      _emitFinalProgress();
      _clear(disconnected: false);
      // _clear zera o aguardando: a conexão que abriu é
      // desta chamada e o estado conectado pode ainda não
      // ter chegado — sem isto a fila (vazia) não vira velha
      // de qualquer jeito, mas o registro da conexão fica.
      _awaitingConnection = !_state.connected;
    }
    _lastError = null;
    notifyListeners();
    return true;
  }

  /// Enfileira mídia manualmente (depois do último). Se já
  /// conectado, o item fica só na fila local — a ponte não
  /// expõe acrescentar na fila do receiver — e toca quando
  /// os itens que já estão na TV acabarem, ou no [playNext]
  /// manual. Com [playIfIdle] e o receiver parado no fim do
  /// item anterior, já começa a tocar este.
  Future<bool> enqueue(CastMediaItem item, {bool playIfIdle = false}) async {
    if (item.url.isEmpty) return false;
    ensureListening();
    _queue = [..._queue, item];
    if (_currentIndex < 0) _currentIndex = 0;
    notifyListeners();
    if (playIfIdle &&
        connected &&
        !_stale &&
        _state.playerState == 'idle' &&
        _currentIndex == _queue.length - 2) {
      return playNext();
    }
    return true;
  }

  /// Pede mídia ao callback de adicionar manual registrado,
  /// enfileira a escolha e, se a TV estiver parada no fim do
  /// atual, já toca. Sem callback ou escolha cancelada,
  /// devolve false sem mexer na fila.
  Future<bool> addManualMedia() async {
    final picker = _onAddManualMedia;
    if (picker == null) return false;
    final item = await picker();
    if (item == null) return false;
    return enqueue(item, playIfIdle: true);
  }

  /// Resolve e enfileira o próximo (sem tocar), pra fila já
  /// mostrar o que vem. True se já havia próximo resolvido
  /// ou o resolver devolveu um item.
  Future<bool> resolveUpcoming() async {
    if (_currentIndex + 1 < _queue.length) return true;
    final resolver = _resolveNext;
    final current = currentItem;
    if (resolver == null || current == null || _resolvingNext || _stale) {
      return false;
    }
    _resolvingNext = true;
    try {
      final item = await resolver(current);
      if (item == null || item.url.isEmpty) return false;
      _queue = [..._queue, item];
      notifyListeners();
      return true;
    } catch (_) {
      // Resolver é código de quem chama (rede, extensão):
      // falhar aqui é "sem próximo", nunca derrubar a sessão.
      return false;
    } finally {
      _resolvingNext = false;
    }
  }

  bool get _hasNativeNext =>
      connected &&
      _currentIndex >= _nativeBaseIndex &&
      (_currentIndex - _nativeBaseIndex) + 1 < _nativeQueueLength;

  bool get _hasNativePrevious => connected && _currentIndex > _nativeBaseIndex;

  /// Avança pro próximo: queueNext nativo quando o próximo
  /// já está na fila do receiver; senão carrega o item local
  /// (enfileirado depois de conectar ou resolvido agora pelo
  /// resolver) na sessão aberta. Também é o caminho do
  /// avanço automático quando o atual termina.
  Future<bool> playNext() async {
    if (_stale || _advancing || _currentIndex < 0 || !connected) {
      return false;
    }
    if (_currentIndex + 1 >= _queue.length && !await resolveUpcoming()) {
      return false;
    }
    final nextIndex = _currentIndex + 1;
    if (_hasNativeNext) {
      _advancing = true;
      try {
        await _queueNextFn();
        _setCurrentIndex(nextIndex);
        return true;
      } finally {
        _advancing = false;
      }
    }
    return _loadAt(nextIndex);
  }

  /// Volta pro anterior da fila (nativo se ele ainda está no
  /// receiver, senão carrega o item local do começo).
  Future<bool> playPrevious() async {
    if (_stale || _advancing || _currentIndex <= 0 || !connected) {
      return false;
    }
    final previousIndex = _currentIndex - 1;
    if (_hasNativePrevious) {
      _advancing = true;
      try {
        await _queuePreviousFn();
        _setCurrentIndex(previousIndex);
        return true;
      } finally {
        _advancing = false;
      }
    }
    return _loadAt(previousIndex);
  }

  Future<bool> _loadAt(int index) async {
    if (!connected || index < 0 || index >= _queue.length) return false;
    _advancing = true;
    try {
      final ok = await _loadFn(_queue[index], 0);
      if (!ok) {
        _lastError = CastService.instance.lastConnectError;
        notifyListeners();
        return false;
      }
      // Load avulso substitui a fila do receiver por este
      // item; os seguintes voltam a ser só locais.
      _nativeBaseIndex = index;
      _nativeQueueLength = 1;
      _setCurrentIndex(index);
      return true;
    } finally {
      _advancing = false;
    }
  }

  /// Troca o item atual no lugar (troca de fonte do mesmo
  /// título): fila e próximos ficam, e o receiver passa a
  /// ter só este item — os próximos tocam pelo avanço local.
  /// Também reivindica a sessão (reativa fila velha), porque
  /// quem chama acabou de carregar este item na TV.
  void replaceCurrent(CastMediaItem item) {
    ensureListening();
    if (_currentIndex < 0 || _queue.isEmpty) {
      _queue = [item];
      _currentIndex = 0;
    } else {
      _queue = [..._queue]..[_currentIndex] = item;
    }
    _nativeBaseIndex = _currentIndex;
    _nativeQueueLength = 1;
    _stale = false;
    _awaitingConnection = !_state.connected;
    _finishedIndex = -1;
    _resetProgressTracking();
    notifyListeners();
    _onItemChanged?.call(item);
  }

  /// Carrega [item] na sessão já conectada e o torna o atual
  /// (mesma troca sem desconectar da tela de Fontes).
  Future<bool> loadItem(CastMediaItem item, {int positionMs = 0}) async {
    if (!connected || item.url.isEmpty) return false;
    final ok = await _loadFn(item, positionMs);
    if (!ok) {
      _lastError = CastService.instance.lastConnectError;
      notifyListeners();
      return false;
    }
    replaceCurrent(item);
    return true;
  }

  Future<void> play() => _playFn();
  Future<void> pause() => _pauseFn();
  Future<void> playPause() => playing ? _pauseFn() : _playFn();

  /// Encerra a transmissão e limpa a sessão (fila, item e
  /// callbacks). O progresso final sai antes, pelo callback
  /// registrado — fechar a tela de controle não encerra;
  /// isto aqui é o "Encerrar transmissão".
  Future<void> disconnect() async {
    _emitFinalProgress();
    await _disconnectFn();
    _clear(disconnected: true);
  }

  /// Limpa fila/item/callbacks sem falar com o receiver (pra
  /// quem encerrou por fora, ex.: CastService.disconnect
  /// direto). O estado conectado continua vindo do nativo.
  void clear() => _clear(disconnected: false);

  void _clear({required bool disconnected}) {
    final hadItem = currentItem != null;
    final itemChanged = _onItemChanged;
    _queue = const [];
    _currentIndex = -1;
    _nativeBaseIndex = 0;
    _nativeQueueLength = 0;
    _resolveNext = null;
    _onAddManualMedia = null;
    _onProgress = null;
    _onItemChanged = null;
    _stale = false;
    _awaitingConnection = false;
    _finishedIndex = -1;
    _resetProgressTracking();
    if (disconnected) {
      _state = CastPlaybackState(available: _state.available);
    }
    notifyListeners();
    if (hadItem) itemChanged?.call(null);
  }

  void _setCurrentIndex(int index) {
    _currentIndex = index;
    _finishedIndex = -1;
    _resetProgressTracking();
    notifyListeners();
    _onItemChanged?.call(currentItem);
  }

  void _resetProgressTracking() {
    _lastPositionMs = 0;
    _lastDurationMs = 0;
    _lastProgressMs = -100000;
  }

  void _emitFinalProgress() {
    final item = currentItem;
    if (_stale || item == null || _lastPositionMs <= 0) return;
    _onProgress?.call(
      item,
      Duration(milliseconds: _lastPositionMs),
      Duration(milliseconds: _lastDurationMs),
    );
    _lastProgressMs = _lastPositionMs;
  }

  /// Alimenta a sessão com um estado (teste sem nativo).
  @visibleForTesting
  void debugHandleState(CastPlaybackState state) => _onState(state);

  void _onState(CastPlaybackState state) {
    final previous = _state;
    _state = state;
    if (state.connected && !previous.connected) {
      if (_awaitingConnection) {
        _awaitingConnection = false;
        _stale = false;
      } else if (_queue.isNotEmpty) {
        // Conexão que não foi registrada aqui (outra tela,
        // outro título): a fila guardada não é desta TV agora.
        _stale = true;
      }
    }
    if (!state.connected && previous.connected) {
      _emitFinalProgress();
      if (_queue.isNotEmpty) _stale = true;
      _awaitingConnection = false;
    }
    if (state.connected && !_stale && currentItem != null) {
      if (state.queueLength > 0) _nativeQueueLength = state.queueLength;
      // Receiver avançou sozinho na fila nativa (fim do item
      // ou próximo pelo controle da TV): sincroniza o atual.
      // Só pra frente — evento atrasado depois de um playNext
      // nosso não pode puxar o índice de volta.
      final queueIndex = state.queueIndex;
      if (queueIndex >= 0 && _nativeQueueLength > 1) {
        final local = _nativeBaseIndex + queueIndex;
        if (local > _currentIndex && local < _queue.length) {
          _emitFinalProgress();
          _setCurrentIndex(local);
        }
      }
      if (state.positionMs > 0) {
        _lastPositionMs = state.positionMs;
        if (state.durationMs > 0) _lastDurationMs = state.durationMs;
        if ((state.positionMs - _lastProgressMs).abs() >= 5000) {
          _lastProgressMs = state.positionMs;
          _onProgress?.call(
            currentItem!,
            Duration(milliseconds: state.positionMs),
            Duration(milliseconds: state.durationMs),
          );
        }
      }
      // Fim do item: tocando/carregando -> idle, sem erro e
      // perto do fim. Com próximo já no receiver ele avança
      // sozinho (sincroniza acima) — aqui só entra o próximo
      // local/resolvido. Erro também vira idle, mas traz
      // erro e posição longe do fim: não avança por cima de
      // fonte recusada. Ao vivo não "termina" assim.
      final wasActive =
          previous.playerState == 'playing' ||
          previous.playerState == 'buffering';
      final error = state.error?.trim();
      if (wasActive &&
          state.playerState == 'idle' &&
          (error == null || error.isEmpty) &&
          !(currentItem?.live ?? false) &&
          !_hasNativeNext &&
          _finishedIndex != _currentIndex &&
          _nearEnd(previous)) {
        _finishedIndex = _currentIndex;
        _emitFinalProgress();
        unawaited(playNext());
      }
    }
    notifyListeners();
  }

  bool _nearEnd(CastPlaybackState previous) {
    final durationMs = previous.durationMs > 0
        ? previous.durationMs
        : _lastDurationMs;
    final positionMs = previous.positionMs > _lastPositionMs
        ? previous.positionMs
        : _lastPositionMs;
    if (durationMs <= 0) return positionMs > 0;
    return positionMs >= durationMs - 15000;
  }
}
