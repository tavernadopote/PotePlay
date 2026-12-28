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
    this.activeSubtitleIndex = -1,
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
  final int activeSubtitleIndex;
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
      activeSubtitleIndex: m['activeSubtitleIndex'] is num
          ? asInt(m['activeSubtitleIndex'])
          : -1,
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

  Future<void> play() => _call('play');
  Future<void> pause() => _call('pause');
  Future<void> stop() => _call('stop');
  Future<void> seek(int positionMs) =>
      _call('seek', {'positionMs': positionMs});
  Future<void> setVolume(double volume) =>
      _call('setVolume', {'volume': volume.clamp(0.0, 1.0)});
  Future<void> setMuted(bool muted) => _call('setMuted', {'muted': muted});

  /// Legenda externa pelo índice aceito (-1 desliga).
  Future<void> setSubtitle(int index) => _call('setSubtitle', {'index': index});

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
