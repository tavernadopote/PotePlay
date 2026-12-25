// Layout TV do Detalhe (Leandro, 16/12/2026): episódios logo
// abaixo da descrição e acima do elenco — linha de temporadas +
// linha de episódios; foco só nos episódios (ícone de assistido
// não é parada); segurar OK/opções abre o menu do episódio.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

Future<void> _loadFont() async {
  for (final path in [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
  ]) {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    await loader.load();
  }
}

const _item = MediaItem(
  title: 'Série de Teste',
  year: 2026,
  endpointType: 'tv',
  rating: 8.5,
  epCount: 24,
  network: 'Emissora X',
  genres: ['Drama', 'Aventura'],
  overview:
      'Uma descrição bem visível da série, para conferir que os '
      'episódios vêm logo abaixo dela e acima do elenco.',
  runtime: 45,
  status: 'airing',
  country: 'JP',
  originalLanguage: 'ja',
  enTitle: 'Test Series',
  rank: 42,
  droprate: '3,2%',
  ratings: {
    'simkl': RatingInfo(rating: 8.5, votes: 12345),
    'imdb': RatingInfo(rating: 8.9, votes: 98765),
    'mal': RatingInfo(rating: 8.7, votes: 54321),
  },
  usersStats: {'watching': 3210, 'completed': 8765, 'total': 15000},
  altTitles: [AltTitle(name: 'Teste no Japão', type: 'ja')],
  relations: [
    MediaItem(
      title: 'Continuação de Teste',
      year: 2027,
      endpointType: 'tv',
      relationType: 'sequel',
    ),
    MediaItem(
      title: 'Anterior de Teste',
      year: 2024,
      endpointType: 'tv',
      relationType: 'prequel',
    ),
  ],
  recommendations: [
    MediaItem(
      title: 'Recomendada de Teste',
      year: 2025,
      endpointType: 'tv',
      usersPercent: '87%',
    ),
  ],
  similar: [
    MediaItem(title: 'Parecida de Teste', year: 2025, endpointType: 'tv'),
    MediaItem(title: 'Outra Parecida', year: 2023, endpointType: 'tv'),
  ],
);

final _episodes = [
  for (var season = 1; season <= 2; season++)
    for (var n = 1; n <= 8; n++)
      EpisodeItem(
        number: n,
        season: season,
        title: 'Capítulo $n da temporada $season',
        runtime: 45,
        date: DateTime(2026, season, n),
      ),
];

const _extras = TmdbExtras(
  cast: [
    CastMember(name: 'Atriz Um', character: 'Heroína'),
    CastMember(name: 'Ator Dois', character: 'Parceiro'),
    CastMember(name: 'Atriz Três', character: 'Vilã'),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    appSettings.alwaysShowSourceButtons = true;
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
  });
  tearDown(() => appSettings.layout = LayoutMode.auto);

  for (final (w, h) in [(1920.0, 1080.0), (1280.0, 720.0)]) {
    testWidgets('visual detalhe TV ${w.toInt()}', (tester) async {
      await _loadFont();
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: RepaintBoundary(
            key: const ValueKey('shot-tv'),
            child: DetailPage(
              item: _item,
              initialEpisodes: _episodes,
              initialExtras: _extras,
              initialWatched: const {'1:1', '1:2'},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Ordem: descrição → temporadas → episódios → elenco.
      final overview = tester.getRect(find.textContaining('Uma descrição'));
      final seasons = tester.getRect(
        find.byKey(const ValueKey('detail-tv-seasons')),
      );
      final row = tester.getRect(
        find.byKey(const ValueKey('detail-tv-episode-row')),
      );
      // Elenco pode estar abaixo da dobra: rola até ele.
      await tester.scrollUntilVisible(
        find.text('Elenco'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      final cast = tester.getRect(find.text('Elenco'));
      expect(seasons.top, greaterThan(overview.bottom));
      expect(row.top, greaterThan(seasons.bottom));
      expect(cast.height, greaterThan(0));

      // Volta ao topo e fotografa.
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, 1200),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await expectLater(
        find.byKey(const ValueKey('shot-tv')),
        matchesGoldenFile('goldens/detalhe-tv-${w.toInt()}.png'),
      );
    });
  }

  testWidgets('visual detalhe TV abaixo do elenco 1920', (tester) async {
    await _loadFont();
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: RepaintBoundary(
          key: const ValueKey('shot-tv-abaixo'),
          child: DetailPage(
            item: _item,
            initialEpisodes: _episodes,
            initialExtras: _extras,
            initialWatched: const {'1:1', '1:2'},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.scrollUntilVisible(
      find.text('Notas e comunidade'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Relacionados à esquerda, notas/informações à direita.
    final related = tester.getRect(find.text('Relacionados'));
    final panel = tester.getRect(find.text('Notas e comunidade'));
    expect(panel.left, greaterThan(related.right + 200));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await expectLater(
      find.byKey(const ValueKey('shot-tv-abaixo')),
      matchesGoldenFile('goldens/detalhe-tv-abaixo-1920.png'),
    );
  });

  testWidgets('TV: foco só nos episódios, OK curto/longo/opções', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final taps = <int>[];
    final menus = <int>[];
    String? season;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DetailTvEpisodes(
              episodes: _episodes,
              watched: const {'1:1'},
              busy: const {},
              loggedIn: true,
              selectedSeason: season,
              onSeason: (s) => setState(() => season = s),
              autoPlay: true,
              onTapEpisode: (ep, [_, _]) => taps.add(ep.number),
              onMenuEpisode: (ep, _, _) => menus.add(ep.number),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Ícone de assistido não é botão focável.
    expect(
      find.descendant(
        of: find.byType(DetailTvEpisodes),
        matching: find.byType(IconButton),
      ),
      findsNothing,
    );
    // Temporadas sempre visíveis, incl. Temporada 1.
    expect(find.text('Temporada 1'), findsOneWidget);
    expect(find.text('Temporada 2'), findsOneWidget);

    // Foco no episódio 1; direita vai direto pro 2 (sem parar
    // no ícone de marcar).
    await tester.tap(find.byKey(const ValueKey('tv-episode-1:1')));
    await tester.pump();
    expect(taps, [1]); // toque do mouse = OK rápido
    taps.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    // OK curto no episódio focado (2) = fontes.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(taps, [2]);
    expect(menus, isEmpty);

    // Segurar OK = menu, sem disparar fontes.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(menus, [2]);
    expect(taps, [2]);

    // Botão de opções/menu = menu direto.
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pump();
    expect(menus, [2, 2]);
  });

  // Fundo do Detalhe na TV fraca (relato Leandro 24/12/2026:
  // verde repetido em toda obra): backdrop é a arte da obra
  // com fade pro tema, mesmo em modo desempenho — nunca o
  // gradiente accentContainer no lugar da imagem.
  testWidgets('backdrop TV fraca usa fanart da obra', (tester) async {
    AppSettings.deviceIsTv = true;
    AppSettings.deviceTotalMemoryMb = 917;
    addTearDown(() {
      AppSettings.deviceIsTv = false;
      AppSettings.deviceTotalMemoryMb = 0;
    });
    expect(AppSettings.weakTv, isTrue);
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: const MediaItem(
            title: 'Obra com Fanart',
            endpointType: 'tv',
            externalFanartUrl: 'https://example.invalid/fanart.jpg',
          ),
          initialEpisodes: _episodes,
        ),
      ),
    );
    await tester.pump();
    final backdrop = find.byKey(const ValueKey('detail-backdrop-image'));
    final image = tester.widget<Image>(
      find.descendant(of: backdrop, matching: find.byType(Image)),
    );
    expect((image.image as ResizeImage).width, 256);
    // Só o fade pro fundo do tema, como camada irmã da
    // imagem — nada pintado por cima da arte.
    expect(find.byKey(const ValueKey('detail-backdrop-fade')), findsOneWidget);
    expect(
      find.descendant(of: backdrop, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
  });
}
