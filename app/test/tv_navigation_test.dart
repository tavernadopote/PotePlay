// Navegação TV (Leandro, 16/12/2026): coluna <-> cabeçalho
// aplica na hora; cabeçalho persiste na página do título;
// Descobrir encolhe os filtros ao rolar/navegar nos resultados,
// voltar uma vez reabre, voltar de novo vai ao cabeçalho, e o
// foco não prende na barra de pesquisa. Detalhe TV 16:9: ações
// e sinopse na coluna central com foco inicial no Assistir,
// painel lateral de notas/informações como uma parada só,
// seções de informação sem pular, stepper de episódios em
// pílula (←/→ ajusta, OK salva).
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
  epCount: 16,
  network: 'Emissora X',
  genres: ['Drama', 'Aventura'],
  overview:
      'Uma descrição bem visível da série, para conferir a '
      'coluna central do Detalhe no modo TV.',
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
  ],
);

bool _hasFocus(WidgetTester tester, Finder finder) =>
    Focus.of(tester.element(finder)).hasFocus;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFont);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    appSettings.navPlacement = NavPlacement.side;
    shellTabNotifier.value = 0;
    SimklApi.clearCachesForTest();
  });
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    appSettings.navPlacement = NavPlacement.side;
    shellTabNotifier.value = 0;
  });

  Future<void> pumpDetail(WidgetTester tester, double w, double h) async {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: _item,
          initialEpisodes: _episodes,
          initialExtras: _extras,
          initialWatched: const {'1:1', '1:2'},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('coluna <-> cabeçalho aplica na hora, sem trocar de modo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Shell(),
      ),
    );
    await tester.pump();
    expect(find.byType(TvTopNavBar), findsNothing);
    expect(find.byTooltip('Descobrir'), findsOneWidget);

    appSettings.setNavPlacement(NavPlacement.top);
    await tester.pump();
    expect(find.byType(TvTopNavBar), findsOneWidget);
    expect(find.text('Descobrir'), findsWidgets);

    appSettings.setNavPlacement(NavPlacement.side);
    await tester.pump();
    expect(find.byType(TvTopNavBar), findsNothing);
    expect(find.byTooltip('Descobrir'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('cabeçalho persiste na página do título e navega', (
    tester,
  ) async {
    appSettings.navPlacement = NavPlacement.top;
    await pumpDetail(tester, 1920, 1080);
    expect(find.byType(TvTopNavBar), findsOneWidget);
    for (final label in ['Início', 'Descobrir', 'Canais', 'Configurações']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    await tester.tap(find.text('Descobrir').first);
    await tester.pump();
    expect(shellTabNotifier.value, 1);
  });

  testWidgets('Detalhe TV 1920: foco no Assistir, painel lateral único', (
    tester,
  ) async {
    await pumpDetail(tester, 1920, 1080);
    // Ação principal é a primeira parada.
    expect(_hasFocus(tester, find.text('Assistir')), isTrue);
    // Painel lateral com notas/comunidade/informações, sem
    // repetir as seções embaixo.
    expect(find.text('Notas e comunidade'), findsOneWidget);
    expect(find.text('Informações'), findsOneWidget);
    expect(find.text('Rank Simkl'), findsOneWidget);
    expect(find.text('#42'), findsOneWidget);
    expect(find.text('País'), findsOneWidget);
    // Painel à direita do pôster/título.
    final poster = tester.getRect(find.byKey(const ValueKey('detail-poster')));
    final panel = tester.getRect(find.text('Notas e comunidade'));
    expect(panel.left, greaterThan(poster.right + 400));

    // Direita a partir das ações chega no painel como uma
    // parada só (não linha por linha).
    var reached = false;
    for (var i = 0; i < 5 && !reached; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      reached = _hasFocus(tester, find.text('Rank Simkl'));
    }
    expect(reached, isTrue, reason: 'direita cai no painel lateral');

    // Baixo do painel segue o caminho (não prende).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_hasFocus(tester, find.text('Rank Simkl')), isFalse);
  });

  testWidgets('Detalhe TV: descer das ações chega nos episódios', (
    tester,
  ) async {
    await pumpDetail(tester, 1920, 1080);
    expect(_hasFocus(tester, find.text('Assistir')), isTrue);
    var reached = false;
    for (var i = 0; i < 10 && !reached; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 120));
      reached =
          FocusManager.instance.primaryFocus?.debugLabel == 'tv-episode-focus';
    }
    expect(reached, isTrue, reason: 'caminho até o episódio sem armadilha');
  });

  testWidgets('Detalhe TV estreito: notas viram parada, sem pular', (
    tester,
  ) async {
    await pumpDetail(tester, 1000, 562);
    // Sem largura pro painel: seção embaixo, uma vez só.
    await tester.scrollUntilVisible(
      find.text('Notas e comunidade'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Notas e comunidade'), findsOneWidget);
    // A seção inteira é focável (descer rola até ela).
    Focus.of(tester.element(find.text('Rank Simkl'))).requestFocus();
    await tester.pump();
    expect(_hasFocus(tester, find.text('Rank Simkl')), isTrue);
  });

  testWidgets('stepper TV: pílula única, ←/→ ajusta, OK salva', (tester) async {
    await pumpDetail(tester, 1920, 1080);
    expect(find.text('2 de 16'), findsOneWidget);
    expect(find.text('Episódios: ← → ajusta · OK salva'), findsOneWidget);
    // Sem campo de texto no modo TV.
    expect(find.byType(TextField), findsNothing);

    Focus.of(
      tester.element(find.byKey(const ValueKey('detail-tv-stepper-pill'))),
    ).requestFocus();
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(find.text('5 de 16'), findsOneWidget);
    expect(find.text('OK salva'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('4 de 16'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.pump();
    expect(find.text('9 de 16'), findsOneWidget);

    // OK tenta salvar (sem login, avisa e mantém o pendente).
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Entre com sua conta'), findsWidgets);
    expect(find.text('9 de 16'), findsOneWidget);

    // ↑/↓ sai da pílula (não prende).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      _hasFocus(tester, find.byKey(const ValueKey('detail-tv-stepper-pill'))),
      isFalse,
    );
  });

  Future<void> pumpDiscover(
    WidgetTester tester,
    double w,
    double h, {
    String? goldenKey,
  }) async {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    shellTabNotifier.value = 1;
    final items = [
      for (var i = 1; i <= 24; i++)
        MediaItem(
          title: 'Título $i',
          year: 2026,
          endpointType: 'anime',
          rating: 8.0,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: RepaintBoundary(
          key: ValueKey(goldenKey ?? 'shot-discover'),
          child: Scaffold(
            body: Column(
              children: [
                TvTopNavBar(
                  selectedIndex: 1,
                  onSelect: (_) {},
                  onProfile: () {},
                  focusNodes: shellNavFocusNodes,
                ),
                Expanded(
                  child: DiscoverPage(embedded: true, initialItems: items),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets(
    'Descobrir TV: foco sai da busca, filtros encolhem, voltar em 2 passos',
    (tester) async {
      appSettings.navPlacement = NavPlacement.top;
      await pumpDiscover(tester, 1280, 720);
      expect(find.text('Filmes'), findsOneWidget);
      expect(find.text('Filtros'), findsNothing);

      // Foco na barra de pesquisa: ↓ sai do campo.
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'discover-search');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        isNot('discover-search'),
      );

      // ↑ a partir da busca sai do campo (passa pelo convite
      // de login) e chega no cabeçalho.
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        isNot('discover-search'),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(shellNavFocusNodes.any((n) => n.hasFocus), isTrue);

      // Rolar os resultados encolhe os filtros na barrinha.
      await tester.drag(find.byType(PosterGrid), const Offset(0, -400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Filtros'), findsOneWidget);
      expect(find.textContaining('Anime'), findsWidgets);
      expect(find.text('Filmes'), findsNothing);

      // Foco num resultado (uso real com controle), aí voltar.
      Focus.of(
        tester.element(find.textContaining('Título').first),
      ).requestFocus();
      await tester.pump();

      // Voltar uma vez: reabre os filtros e foca o primeiro chip.
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Filmes'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'discover-filters-first',
      );

      // Voltar de novo: foco vai pro cabeçalho.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(shellNavFocusNodes[1].hasFocus, isTrue);
    },
  );

  for (final (w, h) in [(1280.0, 720.0), (400.0, 800.0)]) {
    testWidgets('visual Descobrir encolhido ${w.toInt()}', (tester) async {
      appSettings.navPlacement = NavPlacement.top;
      await pumpDiscover(tester, w, h, goldenKey: 'shot-discover-$w');
      await tester.drag(find.byType(PosterGrid), const Offset(0, -400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(find.text('Filtros'), findsOneWidget);
      await expectLater(
        find.byKey(ValueKey('shot-discover-$w')),
        matchesGoldenFile('goldens/descobrir-encolhido-${w.toInt()}.png'),
      );
    });
  }
}
