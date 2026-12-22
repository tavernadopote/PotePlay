import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'settings.dart';

/// Motor interno realmente usado numa abertura do player.
enum InternalPlayerEngine { media3, libmpv }

/// Escolha pura do motor interno (0.1.9).
///
/// Automático: Media3 no Android TV — o frame vai do MediaCodec
/// direto pra Surface nativa, sem copiar pra RAM nem passar pela
/// textura do Flutter (o caminho que congestionava a TCL e cujo
/// zero-copy crashou). Fora da TV o libmpv segue padrão provado.
/// Áudio separado (trailer) continua no libmpv, que junta os dois
/// arquivos; forçar Media3 no Android também vale no celular.
InternalPlayerEngine chooseInternalPlayerEngine({
  required InternalPlayerEngineMode mode,
  required bool android,
  required bool tv,
  bool hasSeparateAudio = false,
}) {
  if (!android || hasSeparateAudio) return InternalPlayerEngine.libmpv;
  return switch (mode) {
    InternalPlayerEngineMode.media3 => InternalPlayerEngine.media3,
    InternalPlayerEngineMode.libmpv => InternalPlayerEngine.libmpv,
    InternalPlayerEngineMode.auto =>
      tv ? InternalPlayerEngine.media3 : InternalPlayerEngine.libmpv,
  };
}

/// Erro do Media3 traduzido pra ponte: código do ExoPlayer +
/// mensagem. Quem decide fallback é o PlayerPage.
class Media3PlaybackException implements Exception {
  const Media3PlaybackException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'Media3 $code: $message';
}

/// Estado vindo do ExoPlayer nativo (evento da PlatformView).
class Media3PlayerState {
  const Media3PlayerState({
    this.playing = false,
    this.buffering = true,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.volume = 100,
    this.videoWidth,
    this.videoHeight,
    this.tracks = const Tracks(),
    this.selected = const Track(),
    this.completed = false,
    this.error,
    this.decoderName,
    this.audioDecoderName,
    this.bufferBytes,
    this.availableMemoryMb,
    this.lowMemory = false,
    this.heapUsedMb,
    this.droppedFrames,
  });

  final bool playing;
  final bool buffering;
  final Duration position;
  final Duration duration;
  final Duration buffered;
  final double volume;
  final int? videoWidth;
  final int? videoHeight;
  final Tracks tracks;
  final Track selected;
  final bool completed;
  final Media3PlaybackException? error;

  /// Diagnóstico nativo (0.1.11, TV reiniciando): decoder real,
  /// bytes alocados no buffer, RAM livre/lowMemory do sistema,
  /// heap Java usado e frames descartados pelo decoder.
  final String? decoderName;
  final String? audioDecoderName;
  final int? bufferBytes;
  final int? availableMemoryMb;
  final bool lowMemory;
  final int? heapUsedMb;
  final int? droppedFrames;

  static Duration _dur(Object? v) =>
      Duration(milliseconds: (v as num?)?.toInt() ?? 0);

  static Media3PlayerState fromMap(
    Map<dynamic, dynamic> map, {
    Media3PlayerState? previous,
  }) {
    // Estado leve do ticker não traz faixas (montar a lista a
    // cada 250 ms alocava à toa na TV fraca): reaproveita as
    // anteriores e resolve a seleção nelas.
    final tracksIncluded = map['tracksIncluded'] != false;
    final tracks = tracksIncluded
        ? media3TracksFromMaps(
            video: _maps(map['videoTracks']),
            audio: _maps(map['audioTracks']),
            subtitle: _maps(map['subtitleTracks']),
          )
        : (previous?.tracks ?? const Tracks());
    VideoTrack selectedVideo = VideoTrack.auto();
    AudioTrack selectedAudio = AudioTrack.auto();
    SubtitleTrack selectedSubtitle = SubtitleTrack.auto();
    for (final t in tracks.video) {
      if (t.id == map['selectedVideoId']) selectedVideo = t;
    }
    for (final t in tracks.audio) {
      if (t.id == map['selectedAudioId']) selectedAudio = t;
    }
    if (map['subtitlesOff'] == true) {
      selectedSubtitle = SubtitleTrack.no();
    } else {
      for (final t in tracks.subtitle) {
        if (t.id == map['selectedSubtitleId']) selectedSubtitle = t;
      }
    }
    final errorCode = map['errorCode'] as String?;
    return Media3PlayerState(
      playing: map['playing'] == true,
      buffering: map['buffering'] == true,
      position: _dur(map['positionMs']),
      duration: _dur(map['durationMs']),
      buffered: _dur(map['bufferedMs']),
      volume: (map['volume'] as num?)?.toDouble() ?? 100,
      videoWidth: (map['videoWidth'] as num?)?.toInt(),
      videoHeight: (map['videoHeight'] as num?)?.toInt(),
      tracks: tracks,
      selected: Track(
        video: selectedVideo,
        audio: selectedAudio,
        subtitle: selectedSubtitle,
      ),
      completed: map['completed'] == true,
      decoderName: map['decoderName'] as String?,
      audioDecoderName: map['audioDecoderName'] as String?,
      bufferBytes: (map['bufferBytes'] as num?)?.toInt(),
      availableMemoryMb: (map['availableMemoryMb'] as num?)?.toInt(),
      lowMemory: map['lowMemory'] == true,
      heapUsedMb: (map['heapUsedMb'] as num?)?.toInt(),
      droppedFrames: (map['droppedFrames'] as num?)?.toInt(),
      error: errorCode == null
          ? null
          : Media3PlaybackException(
              errorCode,
              '${map['errorMessage'] ?? 'erro de reprodução'}',
            ),
    );
  }

  static List<Map<dynamic, dynamic>> _maps(Object? v) => [
    if (v is List)
      for (final e in v)
        if (e is Map) e,
  ];
}

/// Faixas nativas viram os mesmos modelos que os painéis do
/// player já usam (áudio/legenda/qualidade), sem duplicar UI.
Tracks media3TracksFromMaps({
  required List<Map<dynamic, dynamic>> video,
  required List<Map<dynamic, dynamic>> audio,
  required List<Map<dynamic, dynamic>> subtitle,
}) {
  String? str(Map<dynamic, dynamic> m, String k) {
    final v = m[k];
    return v is String && v.isNotEmpty ? v : null;
  }

  int? integer(Map<dynamic, dynamic> m, String k) => (m[k] as num?)?.toInt();
  return Tracks(
    video: [
      VideoTrack.auto(),
      for (final m in video)
        VideoTrack(
          '${m['id']}',
          str(m, 'label'),
          str(m, 'language'),
          codec: str(m, 'codec'),
          w: integer(m, 'width'),
          h: integer(m, 'height'),
          bitrate: integer(m, 'bitrate'),
          fps: (m['frameRate'] as num?)?.toDouble(),
          isDefault: m['isDefault'] == true,
        ),
    ],
    audio: [
      for (final m in audio)
        AudioTrack(
          '${m['id']}',
          str(m, 'label'),
          str(m, 'language'),
          codec: str(m, 'codec'),
          channelscount: integer(m, 'channelCount'),
          samplerate: integer(m, 'sampleRate'),
          bitrate: integer(m, 'bitrate'),
          isDefault: m['isDefault'] == true,
        ),
    ],
    subtitle: [
      for (final m in subtitle)
        SubtitleTrack(
          '${m['id']}',
          str(m, 'label'),
          str(m, 'language'),
          codec: str(m, 'codec'),
          bitrate: integer(m, 'bitrate'),
          isDefault: m['isDefault'] == true,
        ),
    ],
  );
}

/// Ponte Dart ↔ ExoPlayer nativo. A PlatformView cria os canais
/// por id; comandos antes da view nascer esperam ela (o _open do
/// PlayerPage começa no initState, a view nasce no primeiro frame).
class Media3PlayerController {
  MethodChannel? _methods;
  StreamSubscription<dynamic>? _events;
  final Completer<void> _ready = Completer<void>();
  final _states = StreamController<Media3PlayerState>.broadcast();
  Media3PlayerState _state = const Media3PlayerState();
  bool _disposed = false;

  Stream<Media3PlayerState> get states => _states.stream;
  Media3PlayerState get state => _state;
  bool get isReady => _methods != null;

  void attach(int viewId) {
    if (_disposed) return;
    _methods = MethodChannel('poteplay/media3/$viewId');
    _events = EventChannel('poteplay/media3/$viewId/events')
        .receiveBroadcastStream()
        .listen((event) {
          if (event is Map) {
            _state = Media3PlayerState.fromMap(event, previous: _state);
            if (!_states.isClosed) _states.add(_state);
          }
        }, onError: (_) {});
    if (!_ready.isCompleted) _ready.complete();
  }

  Future<void> _call(String method, [Object? args]) async {
    if (_disposed) return;
    await _ready.future.timeout(const Duration(seconds: 10));
    await _methods?.invokeMethod<void>(method, args);
  }

  Future<void> open({
    required String url,
    required Map<String, String> headers,
    required bool live,
    required bool weakTv,
    required String quality,
    required double speed,
    required double volume,
    List<Map<String, String>> subtitles = const [],
    String? audioLanguage,
    String? subtitleLanguage,
  }) => _call('open', {
    'url': url,
    'headers': headers,
    'live': live,
    'weakTv': weakTv,
    'quality': quality,
    'speed': speed,
    'volume': volume,
    'subtitles': subtitles,
    'audioLanguage': audioLanguage,
    'subtitleLanguage': subtitleLanguage,
  });

  Future<void> play() => _call('play');
  Future<void> pause() => _call('pause');
  Future<void> playOrPause() => _call('playOrPause');
  Future<void> stop() => _call('stop');
  Future<void> seek(Duration position) =>
      _call('seek', position.inMilliseconds);
  Future<void> setRate(double speed) => _call('setRate', speed);
  Future<void> setVolume(double volume) => _call('setVolume', volume);
  Future<void> setAudioTrack(String id) => _call('setAudioTrack', id);
  Future<void> setSubtitleTrack(String id) => _call('setSubtitleTrack', id);
  Future<void> setVideoTrack(String id) => _call('setVideoTrack', id);
  Future<void> addSubtitle({
    required String url,
    required String title,
    required String language,
    bool select = false,
  }) => _call('addSubtitle', {
    'url': url,
    'title': title,
    'language': language,
    'select': select,
  });
  Future<void> setResizeMode(String mode, double zoom) =>
      _call('setResizeMode', {'mode': mode, 'zoom': zoom});
  Future<void> setSubtitleStyle({
    required double size,
    required String color,
    required bool background,
  }) => _call('setSubtitleStyle', {
    'size': size,
    'color': color,
    'background': background,
  });

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _methods?.invokeMethod<void>('dispose');
    } catch (_) {}
    await _events?.cancel();
    await _states.close();
  }
}

/// SurfaceView nativa do Media3 via PlatformView com composição
/// híbrida: o frame nunca vira textura do Flutter. AndroidView
/// comum (texture layer) recriaria o problema da TCL.
class Media3PlayerView extends StatelessWidget {
  const Media3PlayerView({
    super.key,
    required this.controller,
    required this.weakTv,
    required this.live,
  });

  final Media3PlayerController controller;
  final bool weakTv;
  final bool live;

  @override
  Widget build(BuildContext context) {
    const viewType = 'poteplay/media3-player';
    return PlatformViewLink(
      viewType: viewType,
      surfaceFactory: (context, platformController) => AndroidViewSurface(
        controller: platformController as AndroidViewController,
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
      ),
      onCreatePlatformView: (params) {
        return PlatformViewsService.initSurfaceAndroidView(
            id: params.id,
            viewType: viewType,
            layoutDirection: TextDirection.ltr,
            creationParams: {'weakTv': weakTv, 'live': live},
            creationParamsCodec: const StandardMessageCodec(),
            onFocus: () => params.onFocusChanged(true),
          )
          ..addOnPlatformViewCreatedListener((id) {
            params.onPlatformViewCreated(id);
            controller.attach(id);
          })
          ..create();
      },
    );
  }
}
