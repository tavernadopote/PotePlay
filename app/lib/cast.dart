import 'dart:async';
import 'dart:io' show Platform;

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
