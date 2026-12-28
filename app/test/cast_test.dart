import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/cast.dart';

void main() {
  test('receiver padrão do Google, sem registro', () {
    expect(castDefaultReceiverAppId, 'CC1AD845');
  });

  test('legenda só WebVTT/TTML atravessa pro receiver', () {
    expect(castSubtitleContentType('https://x.com/a.vtt?token=1'), 'text/vtt');
    expect(
      castSubtitleContentType('https://x.com/a.ttml'),
      'application/ttml+xml',
    );
    expect(castSubtitleContentType('https://x.com/a.srt'), isNull);
    expect(castSubtitleContentType('https://x.com/a.ass'), isNull);
  });

  test('tipo de conteúdo por contêiner', () {
    expect(castContentType('https://x.com/live.m3u8'), 'application/x-mpegURL');
    expect(castContentType('https://x.com/v.mpd'), 'application/dash+xml');
    expect(castContentType('https://x.com/v.mkv'), 'video/x-matroska');
    expect(castContentType('https://x.com/stream?id=1'), 'video/mp4');
    expect(
      castContentType('https://x.com/stream', filename: 'ep.mkv'),
      'video/x-matroska',
    );
  });

  test('avisos honestos da fonte', () {
    expect(castSourceWarnings(url: 'https://x.com/v.mp4'), isEmpty);
    expect(castSourceWarnings(url: null), hasLength(1));
    expect(
      castSourceWarnings(url: 'https://x.com/v.mp4', hasHeaders: true),
      hasLength(1),
    );
    expect(
      castSourceWarnings(
        url: 'https://x.com/v.mkv',
        subtitleUrls: const ['https://x.com/a.srt'],
      ),
      hasLength(2),
    );
  });

  test('item da fila traduz legenda ativa pra lista aceita', () {
    const item = CastMediaItem(
      url: 'https://x.com/v.mp4',
      title: 'Filme',
      subtitles: [
        CastSubtitle(lang: 'pt', url: 'https://x.com/a.srt'),
        CastSubtitle(lang: 'pt', url: 'https://x.com/a.vtt'),
      ],
      activeSubtitleIndex: 1,
    );
    final map = item.toMap();
    expect((map['subtitles'] as List).length, 1);
    expect(map['activeSubtitleIndex'], 0);
    expect(map['contentType'], 'video/mp4');
  });

  test('resultado de conectar carrega o erro junto', () {
    final failed = castConnectResult({
      'ok': false,
      'error': 'A TV recusou carregar esta fonte (erro 905).',
    });
    expect(failed.ok, isFalse);
    expect(failed.error, contains('905'));
    expect(castConnectResult({'ok': true, 'error': null}).ok, isTrue);
    expect(castConnectResult({'ok': false, 'error': '  '}).error, isNull);
    // Formato antigo (bool puro) continua aceito.
    expect(castConnectResult(true).ok, isTrue);
    expect(castConnectResult(false).error, isNull);
    expect(castConnectResult(null).ok, isFalse);
  });

  test('estado e aparelho do nativo', () {
    final state = CastPlaybackState.fromMap({
      'available': true,
      'connected': true,
      'deviceName': 'TV da sala',
      'playerState': 'playing',
      'positionMs': 61000,
      'durationMs': 3600000,
      'volume': 0.5,
      'queueLength': 3,
      'queueIndex': 1,
      'activeSubtitleIndex': 0,
    });
    expect(state.playing, isTrue);
    expect(state.deviceName, 'TV da sala');
    expect(state.queueLength, 3);
    final device = CastDevice.fromMap({
      'id': 'abc',
      'name': 'TV da sala',
      'selected': true,
    });
    expect(device?.selected, isTrue);
    expect(CastDevice.fromMap({'id': '', 'name': 'x'}), isNull);
  });
}
