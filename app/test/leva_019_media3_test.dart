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

  test('versão atual com versionCode crescente', () {
    expect(appVersion, '0.1.11');
    expect(appVersionCode, 1110);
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
