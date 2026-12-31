import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'ram_brain.dart';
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

/// A Activity nativa separada foi rejeitada pelo Leandro em
/// 23/12/2026: parecia outro player/player da TV. Com o motor
/// interno, a reprodução fica sempre na tela do próprio app
/// (PlatformView Media3 + HUD do PotePlay); erro fica nessa
/// tela, com trocar de fonte. Player externo só existe quando
/// a pessoa escolhe MPV/VLC/aparelho nas Configurações.
bool chooseUseNativeTvPlayer({
  required bool usingMedia3,
  required bool tv,
  required bool embedded,
}) => false;

/// Buffer da TV fraca no modelo SmartTube (23/12/2026): janela
/// folgada de até 30 s em vez dos 10–15 s apertados da contenção
/// — buffer curto rebufferizava e descartava frame. O piso de
/// 15 s é o que carrega sem olhar bytes; dos 15 aos 30 s o teto
/// em bytes manda, pra fonte de bitrate alto não estourar a RAM.
/// Arranque 2,5 s e retomada 5 s são os valores medidos do
/// padrão médio do SmartTube.
const weakTvBufferMinMs = 15000;
const weakTvBufferMaxMs = 30000;
const weakTvBufferStartMs = 2500;
const weakTvBufferResumeMs = 5000;

/// Teto em bytes do buffer da TV fraca: RAM total/18 (o maior
/// nível do SmartTube; ≈51 MiB na TCL de 917 MB), preso entre
/// 24 e 64 MiB pra aparelho fora da curva não ficar sem buffer
/// nem guardar demais. RAM desconhecida (0) cai no meio-termo.
/// Argumentos de buffer do RamPlan pra PlatformView do
/// próprio app: janela E teto em bytes
/// vêm do cérebro de RAM — antes só a janela ia, o nativo
/// recalculava os bytes e o diagnóstico do plano mentia.
Map<String, int> ramPlanBufferArgs() {
  final plan = ramBrain.plan;
  return {
    'bufferMinMs': plan?.bufferMinMs ?? weakTvBufferMinMs,
    'bufferMaxMs': plan?.bufferMaxMs ?? weakTvBufferMaxMs,
    'bufferTargetBytes': plan?.bufferTargetBytes ?? 0,
    // TrackSelector segue o mesmo plano da fila de fontes:
    // apertado segura variante adaptativa em 720p, folga 1080p.
    'preferredMaxHeight': plan?.preferredMaxHeight ?? 1080,
  };
}

int weakTvBufferTargetBytes(int totalMemoryBytes) {
  if (totalMemoryBytes <= 0) return 32 * 1024 * 1024;
  return (totalMemoryBytes ~/ 18).clamp(24 * 1024 * 1024, 64 * 1024 * 1024);
}

/// Ajustes finos do player da TV, nomeados e preparados pra
/// subcategoria Avançado das configurações (Leandro,
/// 23/12/2026, modelo SmartTube: ter o ajuste não obriga usar).
/// Todos desligados por padrão — o padrão é o caminho simples —
/// e já ligados no comportamento, pra quando a auditoria das
/// configurações expuser a subcategoria eles funcionarem de
/// verdade, sem opção decorativa. Perfil infantil nunca acessa.
class TvPlayerAdvancedTweaks {
  const TvPlayerAdvancedTweaks({
    this.allowLibmpvFallback = false,
    this.forceHardwareAudio = false,
  });

  /// Permitir cair pra reserva libmpv na TV quando o Media3
  /// falhar. Desligado: erro degrada trocando fonte/qualidade.
  final bool allowLibmpvFallback;

  /// Forçar decoder de áudio de hardware também no AAC/MP3,
  /// contra a exceção provada na TCL. Desligado: AAC/MP3 em
  /// software primeiro, resto hardware.
  final bool forceHardwareAudio;
}

/// Valores de fábrica: tudo desligado, padrão simples.
/// Os vigentes vêm das configurações do perfil
/// ([currentTvPlayerAdvancedTweaks]).
const tvPlayerAdvancedTweaks = TvPlayerAdvancedTweaks();

/// Ajustes vigentes do perfil ativo: só valem com
/// configurações avançadas ligadas e fora do perfil
/// infantil (a trava mora em AppSettings).
TvPlayerAdvancedTweaks currentTvPlayerAdvancedTweaks() =>
    TvPlayerAdvancedTweaks(
      allowLibmpvFallback: appSettings.effectiveTvAllowLibmpvFallback,
      forceHardwareAudio: appSettings.effectiveTvForceHardwareAudio,
    );

/// Na TV o Media3 é o caminho único (modelo SmartTube, um motor
/// só): se ele falhar, NÃO cai pra reserva libmpv — na TV fraca
/// ela é `mediacodec-copy`, copia cada frame pra RAM e foi onde
/// a 0.1.12 congelou e reiniciou a TCL ao sair. Erro na TV
/// degrada trocando de fonte/qualidade, preservando a posição.
/// Fora da TV (celular com Media3 forçado) a reserva continua.
/// Só o ajuste avançado [TvPlayerAdvancedTweaks.allowLibmpvFallback]
/// (desligado por padrão) reabre a reserva na TV.
bool media3FallbackToLibmpvAllowed({
  required bool tv,
  TvPlayerAdvancedTweaks tweaks = tvPlayerAdvancedTweaks,
}) => !tv || tweaks.allowLibmpvFallback;

/// Motivo honesto da reserva recusada na TV, pro diagnóstico e
/// pra tela de erro: diz o que falhou e qual é a saída.
String media3TvFallbackRefusedReason(Object error) =>
    'Media3 falhou na TV e a reserva libmpv foi recusada de '
    'propósito: nela o vídeo copia frame por CPU '
    '(mediacodec-copy) e congela/reinicia a TV fraca. '
    'A saída é trocar de fonte ou de qualidade, na mesma '
    'posição. Erro: $error';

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
    this.playWhenReady = false,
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
    this.videoDecoderRoute,
    this.videoDecoderInitMs,
    this.firstFrameRendered = false,
    this.timeToFirstFrameMs,
    this.hasVideoTrack = false,
    this.hasSelectedVideoTrack = false,
    this.surfaceReport,
    this.selectedVideoReport,
    this.audioDecoderName,
    this.audioDecoderInitMs,
    this.ffmpegRescued = false,
    this.audioPolicy,
    this.audioCodecs,
    this.bufferBytes,
    this.bufferTargetBytes,
    this.bufferMinMs,
    this.bufferMaxMs,
    this.totalMemoryMb,
    this.availableMemoryMb,
    this.lowMemory = false,
    this.heapUsedMb,
    this.heapMaxMb,
    this.pssMb,
    this.droppedFrames,
    this.nativeActivity = false,
  });

  final bool playing;

  /// Intenção de tocar: bufferizando, playing=false mas
  /// playWhenReady=true. Vigia de travamento usa isto,
  /// não playing, senão VOD carregando pra sempre nunca
  /// desce pra próxima fonte.
  final bool playWhenReady;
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
  final String? videoDecoderRoute;
  final int? videoDecoderInitMs;

  /// Frame de verdade na tela (onRenderedFirstFrame), não só
  /// decoder engajado: áudio tocando + isto falso por 10 s =
  /// vídeo preto, falha de fonte/superfície nomeada.
  final bool firstFrameRendered;

  /// Tempo em ms desde `open()` até o primeiro frame renderizado.
  final int? timeToFirstFrameMs;

  /// Presença real de faixa de vídeo no arquivo, vinda do
  /// nativo. Não usar `tracks.video.isNotEmpty`: a lista da
  /// UI sempre tem o item sintético "auto", então rádio
  /// parecia ter vídeo e faixa deselecionada parecia normal.
  final bool hasVideoTrack;
  final bool hasSelectedVideoTrack;
  final String? surfaceReport;
  final String? selectedVideoReport;
  final String? audioDecoderName;
  final int? audioDecoderInitMs;
  final bool ffmpegRescued;

  /// Política de áudio que o nativo aplicou (ex.: software
  /// primeiro só pra AAC/MP3 na TV, hardware no resto) — o
  /// diagnóstico mostra o porquê junto do decoder que engajou.
  final String? audioPolicy;
  final String? audioCodecs;
  final int? bufferBytes;

  /// Teto em bytes configurado no LoadControl e RAM total do
  /// aparelho: prova no diagnóstico se o buffer folgado
  /// (RAM/18) entrou de verdade nesta TV.
  final int? bufferTargetBytes;

  /// Janela de buffer que o nativo realmente aplicou
  /// (prova contra o RamPlan no diagnóstico).
  final int? bufferMinMs;
  final int? bufferMaxMs;
  final int? totalMemoryMb;
  final int? availableMemoryMb;
  final bool lowMemory;
  final int? heapUsedMb;
  final int? heapMaxMb;
  final int? pssMb;
  final int? droppedFrames;

  /// True quando quem tocou foi a tela nativa da TV (Activity
  /// sem Flutter durante a reprodução, degrau E); false na
  /// PlatformView com composição híbrida. Vai pro diagnóstico
  /// pra prova na TCL dizer qual caminho engajou.
  final bool nativeActivity;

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
      playWhenReady: map['playWhenReady'] == true,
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
      decoderName: map['decoderName'] as String? ?? previous?.decoderName,
      videoDecoderRoute:
          map['videoDecoderRoute'] as String? ?? previous?.videoDecoderRoute,
      videoDecoderInitMs:
          (map['videoDecoderInitMs'] as num?)?.toInt() ??
          previous?.videoDecoderInitMs,
      firstFrameRendered: map['firstFrameRendered'] == true,
      timeToFirstFrameMs:
          (map['timeToFirstFrameMs'] as num?)?.toInt() ??
          previous?.timeToFirstFrameMs,
      hasVideoTrack: map['hasVideoTrack'] == true,
      hasSelectedVideoTrack: map['hasSelectedVideoTrack'] == true,
      surfaceReport: map['surfaceReport'] as String? ?? previous?.surfaceReport,
      selectedVideoReport:
          map['selectedVideoReport'] as String? ??
          previous?.selectedVideoReport,
      audioDecoderName:
          map['audioDecoderName'] as String? ?? previous?.audioDecoderName,
      audioDecoderInitMs:
          (map['audioDecoderInitMs'] as num?)?.toInt() ??
          previous?.audioDecoderInitMs,
      ffmpegRescued: map['ffmpegRescued'] == true || previous?.ffmpegRescued == true,
      audioPolicy: map['audioPolicy'] as String? ?? previous?.audioPolicy,
      audioCodecs: map['audioCodecs'] as String? ?? previous?.audioCodecs,
      bufferBytes:
          (map['bufferBytes'] as num?)?.toInt() ?? previous?.bufferBytes,
      bufferTargetBytes:
          (map['bufferTargetBytes'] as num?)?.toInt() ??
          previous?.bufferTargetBytes,
      bufferMinMs:
          (map['bufferMinMs'] as num?)?.toInt() ?? previous?.bufferMinMs,
      bufferMaxMs:
          (map['bufferMaxMs'] as num?)?.toInt() ?? previous?.bufferMaxMs,
      totalMemoryMb:
          (map['totalMemoryMb'] as num?)?.toInt() ?? previous?.totalMemoryMb,
      availableMemoryMb:
          (map['availableMemoryMb'] as num?)?.toInt() ??
          previous?.availableMemoryMb,
      lowMemory: map['lowMemory'] == true,
      heapUsedMb: (map['heapUsedMb'] as num?)?.toInt() ?? previous?.heapUsedMb,
      heapMaxMb: (map['heapMaxMb'] as num?)?.toInt() ?? previous?.heapMaxMb,
      pssMb: (map['pssMb'] as num?)?.toInt() ?? previous?.pssMb,
      droppedFrames:
          (map['droppedFrames'] as num?)?.toInt() ?? previous?.droppedFrames,
      nativeActivity: map['nativeActivity'] == true,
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

/// Saída da tela nativa da TV: ação que o usuário fez lá
/// (exit = voltar, sources = botão Fontes, error = motor
/// falhou e a tela saiu da frente) e posição final, pra o
/// PlayerPage salvar progresso e decidir o resto.
class NativePlayerExit {
  const NativePlayerExit({
    required this.action,
    required this.position,
    required this.duration,
  });

  final String action;
  final Duration position;
  final Duration duration;
}

/// Escolha manual de faixa feita no menu da tela nativa, pra
/// lembrar por série igual ao painel do Flutter.
class NativeTrackChoice {
  const NativeTrackChoice({
    required this.isAudio,
    this.language,
    this.label,
    this.off = false,
  });

  final bool isAudio;
  final String? language;
  final String? label;
  final bool off;
}

/// Ponte Dart ↔ ExoPlayer nativo. Dois transportes, mesmo
/// contrato de estado/comandos:
///
/// - PlatformView (celular com Media3 forçado): canais por id;
///   comandos antes da view nascer esperam ela.
/// - Tela nativa da TV (degrau E, 23/12/2026): Activity
///   Android sem Flutter durante a reprodução, canal único
///   `poteplay/native-player`. A 0.1.13 reiniciou a TCL antes
///   do vídeo aparecer com a composição híbrida por cima.
class Media3PlayerController {
  MethodChannel? _methods;
  StreamSubscription<dynamic>? _events;
  final Completer<void> _ready = Completer<void>();
  final _states = StreamController<Media3PlayerState>.broadcast();
  final _nativeExits = StreamController<NativePlayerExit>.broadcast();
  final _nativeTrackChoices = StreamController<NativeTrackChoice>.broadcast();
  Completer<bool>? _resumeChoice;
  Media3PlayerState _state = const Media3PlayerState();
  bool _disposed = false;
  bool _nativeActivity = false;
  int? _viewId;
  int _platformViewCreations = 0;
  Map<String, Object?>? _lastOpenArgs;

  int? get platformViewId => _viewId;
  int get platformViewCreations => _platformViewCreations;

  Stream<Media3PlayerState> get states => _states.stream;
  Stream<NativePlayerExit> get nativeExits => _nativeExits.stream;
  Stream<NativeTrackChoice> get nativeTrackChoices =>
      _nativeTrackChoices.stream;
  Media3PlayerState get state => _state;
  bool get isReady => _methods != null;
  bool get usesNativeActivity => _nativeActivity;

  /// Liga o transporte da tela nativa (TV). Chamar antes do
  /// primeiro open; depois disso attach() é ignorado.
  void useNativeActivity() {
    if (_disposed || _nativeActivity) return;
    _nativeActivity = true;
    _methods = const MethodChannel('poteplay/native-player');
    _methods!.setMethodCallHandler((call) async {
      final args = call.arguments;
      switch (call.method) {
        case 'state':
          if (args is Map) {
            _state = Media3PlayerState.fromMap(args, previous: _state);
            if (!_states.isClosed) _states.add(_state);
          }
        case 'exited':
          if (args is Map && !_nativeExits.isClosed) {
            _nativeExits.add(
              NativePlayerExit(
                action: '${args['action'] ?? 'exit'}',
                position: Duration(
                  milliseconds: (args['positionMs'] as num?)?.toInt() ?? 0,
                ),
                duration: Duration(
                  milliseconds: (args['durationMs'] as num?)?.toInt() ?? 0,
                ),
              ),
            );
          }
        case 'trackChosen':
          if (args is Map && !_nativeTrackChoices.isClosed) {
            _nativeTrackChoices.add(
              NativeTrackChoice(
                isAudio: args['type'] == 'audio',
                language: args['language'] as String?,
                label: args['label'] as String?,
                off: args['off'] == true,
              ),
            );
          }
        case 'resumeChoice':
          final keep = args is Map && args['keep'] == true;
          if (_resumeChoice != null && !_resumeChoice!.isCompleted) {
            _resumeChoice!.complete(keep);
          }
      }
      return null;
    });
    if (!_ready.isCompleted) _ready.complete();
  }

  void attach(int viewId) {
    if (_disposed || _nativeActivity) return;
    final reattach = _methods != null && _viewId != viewId;
    _viewId = viewId;
    _platformViewCreations++;
    _methods = MethodChannel('poteplay/media3/$viewId');
    unawaited(_events?.cancel() ?? Future.value());
    _events = EventChannel('poteplay/media3/$viewId/events')
        .receiveBroadcastStream()
        .listen((event) {
          if (event is Map) {
            _state = Media3PlayerState.fromMap(event, previous: _state);
            if (!_states.isClosed) _states.add(_state);
          }
        }, onError: (_) {});
    if (!_ready.isCompleted) _ready.complete();
    // PlatformView recriada (formato de tela, rota) nasce
    // com ExoPlayer vazio: reabre a última fonte na
    // posição conhecida em vez de deixar vídeo preto com
    // comandos indo pro player novo sem mídia.
    final args = _lastOpenArgs;
    if (reattach && args != null) {
      final position = _state.position;
      final wasPlaying = _state.playWhenReady || _state.playing;
      unawaited(() async {
        try {
          await _methods?.invokeMethod<void>('open', args);
          if (position > Duration.zero) {
            await _methods?.invokeMethod<void>('seek', position.inMilliseconds);
          }
          if (wasPlaying) await _methods?.invokeMethod<void>('play');
        } catch (_) {}
      }());
    }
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
    int declaredSourceHeight = 0,
    required double speed,
    required double volume,
    List<Map<String, String>> subtitles = const [],
    String? audioLanguage,
    String? subtitleLanguage,
    String? title,
  }) {
    final args = <String, Object?>{
      'url': url,
      'headers': headers,
      'live': live,
      'weakTv': weakTv,
      'quality': quality,
      'declaredSourceHeight': declaredSourceHeight,
      'speed': speed,
      'volume': volume,
      'subtitles': subtitles,
      'audioLanguage': audioLanguage,
      'subtitleLanguage': subtitleLanguage,
      // Título só pra HUD da tela nativa; PlatformView ignora.
      'title': title,
      'forceHardwareAudio': currentTvPlayerAdvancedTweaks().forceHardwareAudio,
      ...ramPlanBufferArgs(),
    };
    _lastOpenArgs = args;
    return _call('open', args);
  }

  Future<void> play() => _call('play');
  Future<void> pause() => _call('pause');
  Future<void> playOrPause() => _call('playOrPause');

  /// Na tela nativa, parar também fecha a Activity: quem chama
  /// stop é caminho de erro/fallback, e a tela de erro honesta
  /// do Flutter precisa aparecer. Troca de fonte não passa por
  /// aqui (open recarrega na mesma tela).
  Future<void> stop() async {
    await _call('stop');
    if (_nativeActivity) await _call('close');
  }

  /// Fecha a tela nativa sem evento de saída (dispose do
  /// PlayerPage, troca de episódio decidida no Dart).
  Future<void> closeNative() async {
    if (_nativeActivity) await _call('close');
  }

  /// Pergunta continuar/do início na própria tela nativa
  /// (o Flutter está atrás dela). True = continuar.
  Future<bool> askResumeNative(Duration position) async {
    if (!_nativeActivity) return true;
    _resumeChoice = Completer<bool>();
    await _call('resumePrompt', {'positionMs': position.inMilliseconds});
    return _resumeChoice!.future.timeout(
      const Duration(minutes: 5),
      onTimeout: () => true,
    );
  }

  /// Botão Pular da tela nativa (segmento de abertura/
  /// encerramento ativo no modo botão). Null esconde.
  Future<void> setNativeSkip(Duration? end, String? label) async {
    if (!_nativeActivity) return;
    await _call('setSkip', {'endMs': end?.inMilliseconds, 'label': label});
  }

  /// Aviso curto na tela nativa (tentando outra fonte etc.).
  Future<void> nativeNotice(String? text) async {
    if (!_nativeActivity) return;
    await _call('notice', text);
  }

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
      await _methods?.invokeMethod<void>(_nativeActivity ? 'close' : 'dispose');
    } catch (_) {}
    _methods?.setMethodCallHandler(null);
    await _events?.cancel();
    await _states.close();
    await _nativeExits.close();
    await _nativeTrackChoices.close();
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
            creationParams: {
              'weakTv': weakTv,
              'live': live,
              // Política de buffer da TV fraca nasce aqui (uma
              // fonte só, testável); o nativo só aplica e
              // calcula o teto em bytes pela RAM do aparelho.
              // Cérebro de RAM manda na janela; sem leitura,
              // padrão SmartTube da TV fraca.
              ...ramPlanBufferArgs(),
              'bufferStartMs': weakTvBufferStartMs,
              'bufferResumeMs': weakTvBufferResumeMs,
              'forceHardwareAudio':
                  currentTvPlayerAdvancedTweaks().forceHardwareAudio,
            },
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

/// Vídeo preto com áudio: tocando, com faixa de vídeo, mas
/// nenhum frame renderizado depois de tempo suficiente pra
/// decoder+superfície apresentarem. Fonte só-áudio (rádio)
/// não é falha; buffering/pausa não conta (playing falso).
bool blackVideoFailure({
  required bool playing,
  required bool firstFrameRendered,
  required bool hasVideoTrack,
  required Duration playingFor,
  bool expectedVideo = false,
}) =>
    playing &&
    (hasVideoTrack || expectedVideo) &&
    !firstFrameRendered &&
    playingFor >= const Duration(seconds: 10);
