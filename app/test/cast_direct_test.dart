import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/cast_ui.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/settings.dart' show ResumeAskMode;

void main() {
  group('transmitir direto do episódio (item 9)', () {
    test('fonte resolvida vira item do Cast sem player', () {
      const source = StreamSource(
        addonId: 'x',
        addonName: 'Extensão X',
        url: 'https://cdn.exemplo.com/ep1.mkv',
        filename: 'ep1.mkv',
        externalSubtitles: [
          ExternalSubtitle(lang: 'pt', url: 'https://cdn.exemplo.com/a.srt'),
          ExternalSubtitle(lang: 'pt', url: 'https://cdn.exemplo.com/a.vtt'),
          ExternalSubtitle(lang: 'pt', url: 'https://cdn.exemplo.com/a.vtt'),
        ],
      );
      final item = castItemForSource(
        source: source,
        title: 'Série — T1:E1',
        subtitle: 'Extensão X · 1080p',
        posterUrl: 'https://img.exemplo.com/p.jpg',
      );
      expect(item.url, 'https://cdn.exemplo.com/ep1.mkv');
      expect(item.contentType, 'video/x-matroska');
      // Duplicada cai; SRT fica na lista mas não atravessa.
      expect(item.subtitles, hasLength(2));
      expect(item.acceptedSubtitles, hasLength(1));
      expect(item.acceptedSubtitles.single.contentType, 'text/vtt');
    });

    test('avisos honestos antes de conectar', () {
      const clean = StreamSource(
        addonId: 'x',
        addonName: 'X',
        url: 'https://cdn.exemplo.com/v.mp4',
      );
      expect(castWarningsForSource(clean), isEmpty);

      const risky = StreamSource(
        addonId: 'x',
        addonName: 'X',
        url: 'https://cdn.exemplo.com/v.mkv',
        httpHeaders: {'Referer': 'https://exemplo.com'},
        notWebReady: true,
        externalSubtitles: [
          ExternalSubtitle(lang: 'pt', url: 'https://cdn.exemplo.com/a.ass'),
        ],
      );
      final warnings = castWarningsForSource(risky);
      expect(warnings, hasLength(4));
      expect(warnings.join(' '), contains('cabeçalhos'));
      expect(warnings.join(' '), contains('MKV'));
      expect(warnings.join(' '), contains('sem legenda externa'));
    });

    test('fonte sem HTTP avisa que o receiver não busca', () {
      const p2p = StreamSource(
        addonId: 'x',
        addonName: 'X',
        infoHash: '0123456789abcdef0123456789abcdef01234567',
      );
      final warnings = castWarningsForSource(p2p);
      expect(warnings, hasLength(1));
      expect(warnings.single, contains('não tem endereço HTTP'));
    });

    test('relógio dos controles', () {
      expect(castClockLabel(0), '0:00');
      expect(castClockLabel(61000), '1:01');
      expect(castClockLabel(3723000), '1:02:03');
      expect(castClockLabel(-500), '0:00');
    });

    test('reabrir controle não recarrega a mídia', () {
      // Bug 31/12/2026: reabrir pela dock reiniciava do zero.
      expect(
        castReopenSkipsLoad(reopenExisting: true, connected: true),
        isTrue,
      );
      expect(
        castReopenSkipsLoad(reopenExisting: true, connected: false),
        isFalse,
      );
      expect(
        castReopenSkipsLoad(reopenExisting: false, connected: true),
        isFalse,
      );
    });

    test('checklist do receptor só depois de procurar um tempo', () {
      expect(
        castShowDiscoveryChecklist(
          deviceCount: 0,
          searchingFor: const Duration(seconds: 5),
        ),
        isFalse,
      );
      expect(
        castShowDiscoveryChecklist(
          deviceCount: 0,
          searchingFor: const Duration(seconds: 12),
        ),
        isTrue,
      );
      expect(
        castShowDiscoveryChecklist(
          deviceCount: 1,
          searchingFor: const Duration(minutes: 1),
        ),
        isFalse,
      );
    });

    test('falha ao conectar nomeia o pré-requisito do receptor', () {
      final generic = castConnectFailureMessage(
        nativeError: null,
        deviceName: 'TV da sala',
      );
      expect(generic, contains('TV da sala'));
      expect(generic, contains('mesmo Wi-Fi'));
      expect(generic, contains('Google Play Services'));
      // Erro do nativo, quando existe, é o que aparece.
      expect(
        castConnectFailureMessage(
          nativeError: 'Aparelho não encontrado na rede.',
          deviceName: 'TV da sala',
        ),
        'Aparelho não encontrado na rede.',
      );
    });
    test('pergunta continuar só na abertura, com marcador e modo', () {
      expect(
        castResumePromptNeeded(markerMs: 23 * 60000, mode: ResumeAskMode.ask),
        isTrue,
      );
      // Marcador curto não é progresso real.
      expect(
        castResumePromptNeeded(markerMs: 10000, mode: ResumeAskMode.ask),
        isFalse,
      );
      expect(
        castResumePromptNeeded(
          markerMs: 23 * 60000,
          mode: ResumeAskMode.alwaysResume,
        ),
        isFalse,
      );
      expect(
        castInitialPositionMs(
          markerMs: 23 * 60000,
          mode: ResumeAskMode.alwaysRestart,
        ),
        0,
      );
      expect(
        castInitialPositionMs(
          markerMs: 23 * 60000,
          mode: ResumeAskMode.alwaysResume,
        ),
        23 * 60000,
      );
    });

    Widget remote(CastRemoteControls controls) => MaterialApp(
      theme: ThemeData(
        brightness: Brightness.dark,
        extensions: const [PoteGeometry(GeometryPreset.redondo)],
      ),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: controls),
      ),
    );

    testWidgets('controle remoto alinhado sem vazar pro volume', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        remote(
          const CastRemoteControls(
            state: CastPlaybackState(
              connected: true,
              deviceName: 'Android TV',
              playerState: 'buffering',
              volume: 0.4,
            ),
          ),
        ),
      );

      final replay = tester.getRect(
        find.byKey(const ValueKey('cast-replay-10')),
      );
      final play = tester.getRect(
        find.byKey(const ValueKey('cast-play-pause')),
      );
      final forward = tester.getRect(
        find.byKey(const ValueKey('cast-forward-10')),
      );
      final volume = tester.getRect(
        find.byKey(const ValueKey('cast-volume-slider')),
      );
      expect(replay.size, const Size.square(56));
      expect(play.size, const Size.square(72));
      expect(forward.size, const Size.square(56));
      expect(replay.center.dy, play.center.dy);
      expect(forward.center.dy, play.center.dy);
      expect(volume.top, greaterThanOrEqualTo(play.bottom));
      // Sem duração da TV: linha do tempo presente, desligada e
      // nomeada; carregando mostra spinner, não um play falso.
      final seek = tester.widget<Slider>(
        find.byKey(const ValueKey('cast-seek-slider')),
      );
      expect(seek.onChanged, isNull);
      expect(find.text('A TV ainda não informou a duração.'), findsOneWidget);
      expect(find.text('--:--'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
    });

    testWidgets('transporte chama seek e play/pausa', (tester) async {
      final seeks = <int>[];
      var toggles = 0;
      await tester.pumpWidget(
        remote(
          CastRemoteControls(
            state: const CastPlaybackState(
              connected: true,
              playerState: 'playing',
              positionMs: 60000,
              durationMs: 120000,
              volume: 0.75,
            ),
            onSeek: seeks.add,
            onPlayPause: () => toggles++,
          ),
        ),
      );
      expect(find.text('1:00'), findsOneWidget);
      expect(find.text('-1:00'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cast-replay-10')));
      await tester.tap(find.byKey(const ValueKey('cast-forward-10')));
      await tester.tap(find.byKey(const ValueKey('cast-play-pause')));
      expect(seeks, [50000, 70000]);
      expect(toggles, 1);
    });
    testWidgets('Fontes no controle e faixas só com declaração', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var sourcesTaps = 0;
      final audioPicks = <int>[];
      final subtitlePicks = <int>[];
      const declared = CastPlaybackState(
        connected: true,
        playerState: 'playing',
        positionMs: 600000,
        durationMs: 3600000,
        capabilities: CastReceiverCapabilities(
          editTracks: true,
          tracks: [
            CastTrack(id: 10, type: 'audio', label: 'Português'),
            CastTrack(id: 11, type: 'audio', label: 'English'),
            CastTrack(id: 20, type: 'text', label: 'pt'),
          ],
          activeTrackIds: [10, 20],
        ),
      );
      await tester.pumpWidget(
        remote(
          CastRemoteControls(
            state: declared,
            onSources: () => sourcesTaps++,
            onAudioTrack: audioPicks.add,
            onSubtitle: subtitlePicks.add,
          ),
        ),
      );
      // Botão Fontes igual ao player (list_alt + Fontes).
      expect(find.byKey(const ValueKey('cast-sources')), findsOneWidget);
      expect(find.text('Fontes'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cast-sources')));
      expect(sourcesTaps, 1);
      expect(find.text('Áudio'), findsOneWidget);
      expect(find.text('Legenda'), findsOneWidget);
      await tester.tap(find.text('English'));
      await tester.tap(find.text('Sem legenda'));
      // IDs declarados pelo receptor, não índices da lista.
      expect(audioPicks, [11]);
      expect(subtitlePicks, [-1]);

      // Sem declaração: faixas somem, Fontes continua.
      await tester.pumpWidget(
        remote(
          CastRemoteControls(
            state: const CastPlaybackState(
              connected: true,
              playerState: 'playing',
              positionMs: 600000,
              durationMs: 3600000,
              capabilities: CastReceiverCapabilities(
                tracks: [
                  CastTrack(id: 10, type: 'audio', label: 'Português'),
                  CastTrack(id: 11, type: 'audio', label: 'English'),
                  CastTrack(id: 20, type: 'text', label: 'pt'),
                ],
              ),
            ),
            onSources: () {},
          ),
        ),
      );
      expect(find.text('Áudio'), findsNothing);
      expect(find.text('Legenda'), findsNothing);
      expect(find.text('Fontes'), findsOneWidget);
    });

    testWidgets('primeira abertura pergunta continuar ou começar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget page(ResumeAskMode mode) => MaterialApp(
        theme: ThemeData(
          brightness: Brightness.dark,
          extensions: const [PoteGeometry(GeometryPreset.redondo)],
        ),
        home: CastDirectPage(
          key: ValueKey(mode),
          item: const CastMediaItem(
            url: 'https://cdn.exemplo.com/ep1.mp4',
            title: 'Série — T1:E1',
          ),
          warnings: const [],
          startPositionMs: 23 * 60000,
          resumeAskMode: mode,
        ),
      );
      await tester.pumpWidget(page(ResumeAskMode.ask));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Continuar de onde parou?'), findsOneWidget);
      expect(find.text('Continuar em 23:00'), findsOneWidget);
      await tester.tap(find.text('Começar do início'));
      await tester.pumpAndSettle();
      expect(find.text('Continuar de onde parou?'), findsNothing);
      expect(find.text('Continua de 23:00'), findsNothing);

      // Modo continuar automaticamente: sem pergunta.
      await tester.pumpWidget(page(ResumeAskMode.alwaysResume));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Continuar de onde parou?'), findsNothing);
      expect(find.text('Continua de 23:00'), findsOneWidget);
    });

    testWidgets('página de transmitir monta na altura do celular', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: Brightness.dark,
            extensions: const [PoteGeometry(GeometryPreset.redondo)],
          ),
          home: const CastDirectPage(
            item: CastMediaItem(
              url: 'https://cdn.exemplo.com/ep1.mp4',
              title: 'Nosso Destino — T1:E3',
              subtitle: 'FenixFlix · 1080p',
            ),
            warnings: [],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Transmitir pra TV'), findsOneWidget);
      expect(find.text('Nosso Destino — T1:E3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets('botão da dock: ícone parado, capa transmitindo', (
      tester,
    ) async {
      final session = CastSession.forTesting();
      var taps = 0;
      Widget app() => MaterialApp(
        home: Scaffold(
          body: Center(
            child: CastDockButton(
              session: session,
              size: 60,
              onTap: () => taps++,
            ),
          ),
        ),
      );
      await tester.pumpWidget(app());
      expect(find.byIcon(Icons.cast), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      session.register(
        item: const CastMediaItem(
          url: 'https://cdn.exemplo.com/ep1.mp4',
          title: 'Nosso Destino — T1:E9',
          posterUrl: 'https://img.exemplo.com/capa.jpg',
        ),
      );
      session.debugHandleState(
        const CastPlaybackState(
          available: true,
          connected: true,
          deviceName: 'Android TV',
          playerState: 'playing',
          positionMs: 60000,
          durationMs: 3600000,
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.pause), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cast-dock-button')));
      expect(taps, 1);
    });

    testWidgets('botão da dock conectado sem mídia mostra conectado', (
      tester,
    ) async {
      final session = CastSession.forTesting();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: CastDockButton(session: session, size: 60, onTap: () {}),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.cast), findsOneWidget);
      // Pareou primeiro, sem mídia: ícone conectado, sem capa.
      session.debugHandleState(
        const CastPlaybackState(
          available: true,
          connected: true,
          deviceName: 'Android TV',
          playerState: 'idle',
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.cast_connected), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      final semantics = tester.getSemantics(
        find.byKey(const ValueKey('cast-dock-button')),
      );
      expect(semantics.label, contains('Conectado em Android TV'));
    });

    test('canal ao vivo vira item live de transmissão', () {
      const channel = Channel(
        name: 'Esporte 1',
        url: 'https://cdn.exemplo.com/esporte.m3u8',
        logo: 'https://img.exemplo.com/logo.png',
        group: 'Esportes',
      );
      const source = StreamSource(
        addonId: 'canais',
        addonName: 'Esportes',
        url: 'https://cdn.exemplo.com/esporte.m3u8',
      );
      final item = castItemForChannel(channel, source);
      expect(item.live, isTrue);
      expect(item.title, 'Esporte 1');
      expect(item.posterUrl, 'https://img.exemplo.com/logo.png');
      expect(item.contentType, 'application/x-mpegURL');
    });
  });
}
