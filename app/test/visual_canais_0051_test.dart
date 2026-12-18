// Visual 0.0.51: Canais com filtro por fonte e estilos
// (lista EPG/grade/compacta) em 1920/1280/400, prints olhados.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/settings.dart';

Future<void> _loadFont() async {
  final bytes = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
      .readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  await loader.load();
}

ChannelStore _store() {
  final store = ChannelStore();
  store.playlists.addAll([
    ChannelPlaylist(
      id: 'p1',
      name: 'Lista M3U',
      channels: [
        for (var i = 1; i <= 14; i++)
          Channel(
            name: 'Canal Filme $i',
            url: 'https://exemplo/f$i.m3u8',
            group: i.isEven ? 'Filmes' : 'Esportes',
            playlistId: 'p1',
          ),
      ],
    ),
    const ChannelPlaylist(
      id: 'p2',
      name: 'Conta Xtream',
      kind: 'xtream',
      server: 'http://servidor',
      channels: [
        Channel(
          name: 'Canal Notícia',
          url: 'https://exemplo/n.m3u8',
          group: 'Notícias',
          playlistId: 'p2',
        ),
        Channel(
          name: 'Canal Kids',
          url: 'https://exemplo/k.m3u8',
          group: 'Infantil',
          playlistId: 'p2',
        ),
      ],
    ),
  ]);
  store.extensionChannels = const [
    Channel(
      name: 'Jogo ao vivo',
      url: '',
      group: 'Futebol',
      playlistId: 'ext:ext1',
      addonId: 'ext1',
      sourceType: 'tv',
      sourceId: 'jogo1',
      isSports: true,
    ),
  ];
  return store;
}

Future<void> _pump(
  WidgetTester tester,
  double w,
  double h,
  ChannelsViewMode mode,
  String key,
) async {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final settings = AppSettings()..channelsViewMode = mode;
  await tester.pumpWidget(
    MaterialApp(
      theme: settings.theme(Brightness.dark),
      home: RepaintBoundary(
        key: ValueKey(key),
        child: ChannelsPage(
          store: _store(),
          settings: settings,
          openChannel: (_, _) async {},
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFont);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('canais lista EPG + fontes 1920', (tester) async {
    await _pump(tester, 1920, 1080, ChannelsViewMode.list, 'shot-canais-1920');
    expect(find.text('Fontes'), findsOneWidget);
    expect(find.text('Sem grade pra este canal'), findsWidgets);
    // Sem golden aqui: a régua de EPG mostra a hora atual e o
    // print mudaria a cada minuto (o print foi olhado na
    // entrega da 0.0.51, goldens de grade/compacta cobrem).
  });

  testWidgets('canais grade 1280', (tester) async {
    await _pump(tester, 1280, 900, ChannelsViewMode.grid, 'shot-canais-1280');
    expect(find.text('1 · Canal Filme 1'), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('shot-canais-1280')),
      matchesGoldenFile('goldens/canais-0051-grade-1280.png'),
    );
  });

  testWidgets('canais compacta 400 (busca)', (tester) async {
    await _pump(tester, 400, 800, ChannelsViewMode.compact, 'shot-canais-400');
    await tester.enterText(find.byType(TextField).first, 'Canal');
    await tester.pump();
    expect(find.text('Canal Filme 1'), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('shot-canais-400')),
      matchesGoldenFile('goldens/canais-0051-compacta-400.png'),
    );
  });
}
