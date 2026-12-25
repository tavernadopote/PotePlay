import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/app_version.dart';
import 'package:poteplay/media3_player.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/settings.dart';

void main() {
  group('escolha do motor interno 0.1.9', () {
    test('automático: Media3 na TV Android, libmpv fora dela', () {
      expect(
        chooseInternalPlayerEngine(
          mode: InternalPlayerEngineMode.auto,
          android: true,
          tv: true,
        ),
        InternalPlayerEngine.media3,
      );
      expect(
        chooseInternalPlayerEngine(
          mode: InternalPlayerEngineMode.auto,
          android: true,
          tv: false,
        ),
        InternalPlayerEngine.libmpv,
      );
      expect(
        chooseInternalPlayerEngine(
          mode: InternalPlayerEngineMode.auto,
          android: false,
          tv: true,
        ),
        InternalPlayerEngine.libmpv,
      );
    });

    test('forçado vale no Android; áudio separado fica no libmpv', () {
      expect(
        chooseInternalPlayerEngine(
          mode: InternalPlayerEngineMode.media3,
          android: true,
          tv: false,
        ),
        InternalPlayerEngine.media3,
      );
      expect(
        chooseInternalPlayerEngine(
          mode: InternalPlayerEngineMode.libmpv,
          android: true,
          tv: true,
        ),
        InternalPlayerEngine.libmpv,
      );
      expect(
        chooseInternalPlayerEngine(
          mode: InternalPlayerEngineMode.media3,
          android: true,
          tv: true,
          hasSeparateAudio: true,
        ),
        InternalPlayerEngine.libmpv,
      );
      expect(
        chooseInternalPlayerEngine(
          mode: InternalPlayerEngineMode.media3,
          android: false,
          tv: false,
        ),
        InternalPlayerEngine.libmpv,
      );
    });
  });

  test('estado nativo vira faixas e seleção dos painéis', () {
    final state = Media3PlayerState.fromMap({
      'playing': true,
      'buffering': false,
      'positionMs': 65000,
      'durationMs': 3600000,
      'bufferedMs': 90000,
      'volume': 80,
      'videoWidth': 1920,
      'videoHeight': 1080,
      'videoTracks': [
        {'id': '0:0', 'width': 1920, 'height': 1080, 'bitrate': 4000000},
        {'id': '0:1', 'width': 1280, 'height': 720, 'bitrate': 2000000},
      ],
      'audioTracks': [
        {
          'id': '1:0',
          'label': 'Português',
          'language': 'pt',
          'codec': 'audio/mp4a-latm',
          'channelCount': 2,
          'sampleRate': 48000,
        },
      ],
      'subtitleTracks': [
        {'id': '2:0', 'label': 'Português', 'language': 'pt'},
      ],
      'selectedVideoId': '0:0',
      'selectedAudioId': '1:0',
      'selectedSubtitleId': '2:0',
      'subtitlesOff': false,
      'completed': false,
    });
    expect(state.playing, isTrue);
    expect(state.position, const Duration(seconds: 65));
    expect(state.duration, const Duration(hours: 1));
    expect(state.tracks.video.map((t) => t.id), ['auto', '0:0', '0:1']);
    expect(state.tracks.audio.single.language, 'pt');
    expect(state.selected.audio.id, '1:0');
    expect(state.selected.subtitle.id, '2:0');
    expect(state.error, isNull);
  });

  test('legenda desligada e erro nativo chegam traduzidos', () {
    final state = Media3PlayerState.fromMap({
      'subtitlesOff': true,
      'errorCode': 'ERROR_CODE_DECODER_INIT_FAILED',
      'errorMessage': 'decoder failed',
    });
    expect(state.selected.subtitle.id, 'no');
    expect(state.error?.code, 'ERROR_CODE_DECODER_INIT_FAILED');
  });

  test('estado leve reaproveita faixas e traz diagnóstico nativo', () {
    final full = Media3PlayerState.fromMap({
      'tracksIncluded': true,
      'videoTracks': [
        {'id': '0:0', 'width': 1920, 'height': 1080},
      ],
      'audioTracks': [
        {'id': '1:0', 'language': 'pt'},
      ],
      'subtitleTracks': <Map<String, Object>>[],
      'selectedVideoId': '0:0',
      'selectedAudioId': '1:0',
    });
    final light = Media3PlayerState.fromMap({
      'tracksIncluded': false,
      'playing': true,
      'positionMs': 5000,
      'selectedVideoId': '0:0',
      'selectedAudioId': '1:0',
      'decoderName': 'OMX.google.h264.decoder',
      'bufferBytes': 12582912,
      'availableMemoryMb': 180,
      'lowMemory': true,
      'heapUsedMb': 96,
      'droppedFrames': 42,
    }, previous: full);
    expect(light.tracks.video.map((t) => t.id), ['auto', '0:0']);
    expect(light.selected.audio.id, '1:0');
    expect(light.decoderName, 'OMX.google.h264.decoder');
    expect(light.bufferBytes, 12582912);
    expect(light.lowMemory, isTrue);
    expect(light.droppedFrames, 42);
  });

  test('decoder morto não repete o loop entre motores', () {
    expect(
      media3DecoderInitFailed(
        'ERROR_CODE_DECODER_INIT_FAILED MediaCodecAudioRenderer',
      ),
      isTrue,
    );
    expect(media3DecoderInitFailed('ERROR_CODE_IO_NETWORK'), isFalse);
    expect(
      libmpvSurfaceFailed('ffmpeg h264_mediacodec surface native_window NULL'),
      isTrue,
    );
    expect(libmpvSurfaceFailed('osc script loaded'), isFalse);
  });

  group('simplificação SmartTube na TV fraca (23/12/2026)', () {
    test('buffer folgado: janela 30s, arranque 2,5s, retomada 5s', () {
      expect(weakTvBufferMaxMs, 30000);
      expect(weakTvBufferMinMs, lessThan(weakTvBufferMaxMs));
      expect(weakTvBufferStartMs, 2500);
      expect(weakTvBufferResumeMs, 5000);
    });

    test('teto em bytes é RAM/18 preso entre 24 e 64 MiB', () {
      // TCL do Leandro: 917 MB → ≈51 MiB.
      final tcl = weakTvBufferTargetBytes(917 * 1024 * 1024);
      expect(tcl, greaterThan(48 * 1024 * 1024));
      expect(tcl, lessThan(54 * 1024 * 1024));
      expect(weakTvBufferTargetBytes(256 * 1024 * 1024), 24 * 1024 * 1024);
      expect(weakTvBufferTargetBytes(4 * 1024 * 1024 * 1024), 64 * 1024 * 1024);
      expect(weakTvBufferTargetBytes(0), 32 * 1024 * 1024);
    });

    test('na TV não cai pra reserva libmpv; fora dela continua', () {
      expect(media3FallbackToLibmpvAllowed(tv: true), isFalse);
      expect(media3FallbackToLibmpvAllowed(tv: false), isTrue);
      // Só o ajuste avançado (desligado por padrão) reabre.
      expect(
        media3FallbackToLibmpvAllowed(
          tv: true,
          tweaks: const TvPlayerAdvancedTweaks(allowLibmpvFallback: true),
        ),
        isTrue,
      );
      expect(tvPlayerAdvancedTweaks.allowLibmpvFallback, isFalse);
      expect(tvPlayerAdvancedTweaks.forceHardwareAudio, isFalse);
    });

    test('motivo da reserva recusada é honesto e nomeia a saída', () {
      final reason = media3TvFallbackRefusedReason(
        'ERROR_CODE_DECODER_INIT_FAILED',
      );
      expect(reason, contains('mediacodec-copy'));
      expect(reason, contains('trocar de fonte ou de qualidade'));
      expect(reason, contains('ERROR_CODE_DECODER_INIT_FAILED'));
    });

    test('diagnóstico nativo traz teto de buffer, RAM e áudio', () {
      final state = Media3PlayerState.fromMap({
        'decoderName': 'OMX.MTK.VIDEO.DECODER.AVC',
        'audioDecoderName': 'c2.android.aac.decoder',
        'audioPolicy': 'software primeiro só AAC/MP3',
        'bufferBytes': 30 * 1024 * 1024,
        'bufferTargetBytes': 51 * 1024 * 1024,
        'totalMemoryMb': 917,
        'availableMemoryMb': 210,
      });
      expect(state.audioDecoderName, 'c2.android.aac.decoder');
      expect(state.audioPolicy, contains('AAC/MP3'));
      expect(state.bufferTargetBytes, 51 * 1024 * 1024);
      expect(state.totalMemoryMb, 917);
    });
  });

  test('versão constante bate com pubspec, code crescente', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    // Revisão com letra (0.2.4b): pubspec fica na base
    // numérica, quem sobe é o versionCode.
    final base = appVersion.replaceAll(RegExp(r'[a-c]$'), '');
    expect(pubspec, contains('version: $base+$appVersionCode'));
    expect(appVersionCode, greaterThan(1011));
  });

  test('motor interno entra na transferência sem segredo', () {
    final clean = AppSettings.sanitizeTransferSettings({
      'internal_player_engine': 'media3',
    });
    expect(clean['internal_player_engine'], 'media3');
    final bad = AppSettings.sanitizeTransferSettings({
      'internal_player_engine': 'vlc',
    });
    expect(bad.containsKey('internal_player_engine'), isFalse);
  });
}
