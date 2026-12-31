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
      'editTracks': true,
      'tracks': [
        {'id': 10, 'type': 'audio', 'label': 'Português', 'language': 'pt'},
        {'id': 11, 'type': 'audio', 'label': 'English', 'language': 'en'},
        {'id': 20, 'type': 'text', 'label': 'pt', 'language': 'pt'},
        {'id': 30, 'type': 'video'},
      ],
      'activeTrackIds': [11, 20],
    });
    expect(state.playing, isTrue);
    expect(state.deviceName, 'TV da sala');
    expect(state.queueLength, 3);
    // Capacidades declaradas: faixas pelo ID do receptor.
    expect(state.capabilities.canControlAudio, isTrue);
    expect(state.capabilities.canControlSubtitles, isTrue);
    expect(state.capabilities.activeAudioTrackId, 11);
    expect(state.capabilities.activeSubtitleTrackId, 20);
    final device = CastDevice.fromMap({
      'id': 'abc',
      'name': 'TV da sala',
      'selected': true,
    });
    expect(device?.selected, isTrue);
    expect(CastDevice.fromMap({'id': '', 'name': 'x'}), isNull);
  });

  test('sem declaração do receptor, sem controle de faixa', () {
    const tracks = [
      CastTrack(id: 1, type: 'audio', label: 'PT'),
      CastTrack(id: 2, type: 'audio', label: 'EN'),
      CastTrack(id: 3, type: 'text', label: 'pt'),
    ];
    // Não declarou (null) ou declarou que não aceita: nada.
    for (final edit in <bool?>[null, false]) {
      final caps = CastReceiverCapabilities(editTracks: edit, tracks: tracks);
      expect(caps.canControlAudio, isFalse);
      expect(caps.canControlSubtitles, isFalse);
    }
    // Declarou, mas uma faixa de áudio só não é escolha.
    const single = CastReceiverCapabilities(
      editTracks: true,
      tracks: [
        CastTrack(id: 1, type: 'audio', label: 'PT'),
        CastTrack(id: 3, type: 'text', label: 'pt'),
      ],
    );
    expect(single.canControlAudio, isFalse);
    expect(single.canControlSubtitles, isTrue);
    // Declarou sem faixa de texto: legenda não aparece.
    const noText = CastReceiverCapabilities(
      editTracks: true,
      tracks: [
        CastTrack(id: 1, type: 'audio'),
        CastTrack(id: 2, type: 'audio'),
      ],
    );
    expect(noText.canControlSubtitles, isFalse);
  });

  test('conectar sem mídia pareia e reproduzir depois carrega', () async {
    String? connectedTo;
    final session = CastSession.forTesting(
      connectOnly: ({required deviceId}) async {
        connectedTo = deviceId;
        return true;
      },
      connectAndLoad: ({
        required deviceId,
        required queue,
        startIndex = 0,
        positionMs = 0,
      }) async => true,
    );
    final ok = await session.connectToDevice(deviceId: 'tv-sala');
    expect(ok, isTrue);
    expect(connectedTo, 'tv-sala');
    // Sessão abre sem item: conectado sem mídia, sem capa.
    session.debugHandleState(
      const CastPlaybackState(
        available: true,
        connected: true,
        deviceName: 'TV da sala',
        playerState: 'idle',
      ),
    );
    expect(session.connected, isTrue);
    expect(session.connectedWithoutMedia, isTrue);
    expect(session.currentItem, isNull);
    expect(session.visible, isFalse);
    // Reproduzir depois carrega na sessão aberta e registra.
    final loaded = await session.connect(
      deviceId: '',
      item: const CastMediaItem(
        url: 'https://cdn.exemplo.com/filme.mp4',
        title: 'Filme',
      ),
    );
    expect(loaded, isTrue);
    expect(session.currentItem?.title, 'Filme');
    expect(session.connectedWithoutMedia, isFalse);
  });

  test('conectar sem mídia falhando não inventa conexão', () async {
    final session = CastSession.forTesting(
      connectOnly: ({required deviceId}) async => false,
    );
    expect(await session.connectToDevice(deviceId: 'tv'), isFalse);
    expect(session.connected, isFalse);
    expect(session.connectedWithoutMedia, isFalse);
    expect(session.currentItem, isNull);
  });

  test('troca de fonte mantém posição do receptor ou âncora', () {
    expect(
      castSwitchPositionMs(
        receiverPositionMs: 600000,
        lastKnownPositionMs: 590000,
      ),
      600000,
    );
    // Fonte errou e receptor zerou: continua da última conhecida.
    expect(
      castSwitchPositionMs(receiverPositionMs: 0, lastKnownPositionMs: 590000),
      590000,
    );
    // Pessoa voltou o vídeo: posição atual menor vence a âncora.
    expect(
      castSwitchPositionMs(
        receiverPositionMs: 120000,
        lastKnownPositionMs: 590000,
      ),
      120000,
    );
  });
}
