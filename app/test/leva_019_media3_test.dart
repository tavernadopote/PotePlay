import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/app_version.dart';
import 'package:poteplay/media3_player.dart';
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

  test('versão atual com versionCode crescente', () {
    expect(appVersion, '0.1.10');
    expect(appVersionCode, 1100);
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
