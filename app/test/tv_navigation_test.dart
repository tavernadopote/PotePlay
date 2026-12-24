// Navegação TV (Leandro, 16/12/2026): coluna <-> cabeçalho
// aplica na hora; cabeçalho persiste na página do título;
// Descobrir encolhe os filtros ao rolar/navegar nos resultados,
// voltar uma vez reabre, voltar de novo vai ao cabeçalho, e o
// foco não prende na barra de pesquisa. Detalhe TV 16:9: ações
// e sinopse na coluna central com foco inicial no Assistir,
// Minha lista (split + stepper −/+) na linha das ações sem
// caixa, abaixo do elenco relacionados à esquerda e
// notas/informações em coluna à direita como uma parada só.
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
  relations: [
    MediaItem(
      title: 'Continuação de Teste',
      year: 2027,
      endpointType: 'tv',
      relationType: 'sequel',
    ),
  ],
  similar: [
    MediaItem(title: 'Parecida de Teste', year: 2025, endpointType: 'tv'),
  ],
  altTitles: [AltTitle(name: 'Tesuto Shirizu', type: 'ja')],
  trailers: [
    TrailerInfo(name: 'Trailer Oficial', youtubeId: 'abc123', type: 'Trailer'),
    TrailerInfo(name: 'Teaser 1', youtubeId: 'def456', type: 'Teaser'),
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
  ],
);

bool _hasFocus(WidgetTester tester, Finder finder) =>
    Focus.of(tester.element(finder)).hasFocus;

/// "Filmes" existe na fileira de tipo E no painel: finder
/// solto é ambíguo. Painel aberto/fechado se prova escopado.
Finder panelText(String text) => find.descendant(
  of: find.byKey(const ValueKey('discover-filters-panel')),
  matching: find.text(text),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFont);
  setUp(() {
    appSettings.alwaysShowSourceButtons = true;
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
    // Em 1280 só o destino selecionado tem nome no
    // cabeçalho (senão estoura); os outros vão de ícone
    // com tooltip. Nome em todos só com folga (>=1500).
    expect(find.text('Início'), findsWidgets);
    expect(find.text('Descobrir'), findsNothing);
    expect(find.byTooltip('Descobrir'), findsOneWidget);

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

  testWidgets('Detalhe TV 1920: Minha lista nas ações, colunas abaixo', (
    tester,
  ) async {
    await pumpDetail(tester, 1920, 1080);
    // Ação principal é a primeira parada. Série já começada
    // (1:1 e 1:2 assistidos): o botão é só Continuar (alvo fora dele),
    // não Assistir.
    expect(_hasFocus(tester, find.text('Continuar')), isTrue);
    // Split + stepper na mesma linha das ações, sem caixa:
    // mesmos topos (uma fileira só).
    final assistir = tester.getRect(find.text('Continuar'));
    final split = tester.getRect(find.text('Na minha lista'));
    final stepper = tester.getRect(
      find.byKey(const ValueKey('detail-tv-stepper-pill')),
    );
    expect((split.top - assistir.top).abs(), lessThan(24));
    expect(stepper.top, greaterThan(assistir.bottom));
    expect(split.left, greaterThan(assistir.right));
    expect(find.text('2 de 16'), findsOneWidget);

    // Abaixo do elenco: relacionados à esquerda,
    // notas/informações em coluna à direita, uma vez só.
    await tester.scrollUntilVisible(
      find.text('Notas e comunidade'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Notas e comunidade'), findsOneWidget);
    expect(find.text('Informações'), findsOneWidget);
    expect(find.text('Rank Simkl'), findsOneWidget);
    expect(find.text('País'), findsOneWidget);
    final related = tester.getRect(find.text('Relacionados'));
    final panel = tester.getRect(find.text('Notas e comunidade'));
    expect(panel.left, greaterThan(related.right + 200));
    expect((panel.top - related.top).abs(), lessThan(60));

    // Painel de notas/informações SEM parada de foco: é só
    // leitura, o controle pula pros clicáveis.
    expect(
      find.bySemanticsLabel('Notas, comunidade e informações'),
      findsNothing,
    );
    // Títulos alternativos abaixo do painel, clicáveis.
    await tester.scrollUntilVisible(
      find.text('Tesuto Shirizu (ja)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Títulos alternativos'), findsOneWidget);
    final altTop = tester.getRect(find.text('Tesuto Shirizu (ja)')).top;
    expect(altTop, greaterThan(panel.top));
  });

  testWidgets('Detalhe: título alternativo busca; trailer abre popup', (
    tester,
  ) async {
    await pumpDetail(tester, 1920, 1080);
    // Sem linha própria de trailers no Detalhe.
    expect(find.text('Trailer Oficial'), findsNothing);
    // Botão Trailer abre o popup estilo Fontes com o carrossel.
    await tester.tap(find.text('Trailer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Trailers e vídeos'), findsOneWidget);
    expect(find.text('Trailer Oficial'), findsOneWidget);
    expect(find.text('Teaser 1'), findsOneWidget);
    // Fecha o popup e toca no título alternativo: busca por ele.
    await tester.tapAt(const Offset(960, 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(
      find.text('Tesuto Shirizu (ja)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.text('Tesuto Shirizu (ja)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller?.text, 'Tesuto Shirizu');
  });

  testWidgets('Detalhe TV: descer das ações chega nos episódios', (
    tester,
  ) async {
    await pumpDetail(tester, 1920, 1080);
    // Já começada: ação principal é Continuar, alvo T1:E3 fora do botão.
    expect(_hasFocus(tester, find.text('Continuar')), isTrue);
    var reached = false;
    var steps = 0;
    for (var i = 0; i < 10 && !reached; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 120));
      steps++;
      reached =
          FocusManager.instance.primaryFocus?.debugLabel == 'tv-episode-focus';
    }
    expect(reached, isTrue, reason: 'caminho até o episódio sem armadilha');
    // Episódios perto do topo: Assistir → temporadas →
    // episódios (antes eram ~5 cliques passando por
    // emissoras/gêneros/Minha lista).
    expect(steps, lessThanOrEqualTo(3), reason: 'episódio em $steps cliques');

    // Emissoras/gêneros abaixo dos episódios (Minha lista
    // subiu pra linha das ações).
    final episodes = tester.getRect(
      find.byKey(const ValueKey('detail-tv-episode-row')),
    );
    final network = tester.getRect(find.text('Emissora X'));
    expect(network.top, greaterThan(episodes.bottom));
  });

  testWidgets('Detalhe TV: carrossel para nas pontas, sem cair no elenco', (
    tester,
  ) async {
    await pumpDetail(tester, 1920, 1080);
    FocusNode episodeNode(String key) {
      final card = find.byKey(ValueKey('tv-episode-$key'));
      final focus = tester.widget<Focus>(
        find.descendant(of: card, matching: find.byType(Focus)).first,
      );
      return focus.focusNode!;
    }

    void focusEpisode(String key) => episodeNode(key).requestFocus();
    bool episodeFocused(String key) => episodeNode(key).hasFocus;

    // Anda até o último da temporada (a lista é preguiçosa:
    // o card só existe quando o foco chega perto).
    focusEpisode('1:1');
    await tester.pump();
    for (var i = 0; i < 7; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(episodeFocused('1:8'), isTrue);

    // Segurar → no último não desce pro elenco.
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(episodeFocused('1:8'), isTrue, reason: 'parou no último episódio');

    // Volta até o primeiro e segura ←: também para.
    for (var i = 0; i < 7; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(episodeFocused('1:1'), isTrue);
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(episodeFocused('1:1'), isTrue, reason: 'parou no primeiro episódio');

    // No meio, → continua andando normalmente.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 80));
    expect(episodeFocused('1:2'), isTrue);
  });

  testWidgets('Detalhe TV: recomendados/similares/elenco param nas pontas', (
    tester,
  ) async {
    // Segurar → no último recomendado vazava pros títulos
    // alternativos (coluna da direita); idem similares/elenco.
    final item = MediaItem(
      title: 'Série Carrossel',
      year: 2026,
      endpointType: 'tv',
      overview: 'Descrição.',
      recommendations: [
        for (var i = 1; i <= 3; i++)
          MediaItem(title: 'Recomendada $i', endpointType: 'tv'),
      ],
      similar: [
        for (var i = 1; i <= 3; i++)
          MediaItem(title: 'Similar $i', endpointType: 'tv'),
      ],
      altTitles: const [AltTitle(name: 'Titulo Alternativo', type: 'en')],
    );
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: item,
          initialEpisodes: _episodes,
          initialExtras: _extras,
          initialWatched: const {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    Future<void> holdRightAt(String label) async {
      await tester.scrollUntilVisible(
        find.text(label),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      Focus.of(tester.element(find.text(label))).requestFocus();
      await tester.pump();
      expect(_hasFocus(tester, find.text(label)), isTrue, reason: label);
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(
        _hasFocus(tester, find.text(label)),
        isTrue,
        reason: 'segurar → parou no último: $label',
      );
    }

    await holdRightAt('Recomendada 3');
    await holdRightAt('Similar 3');
    await holdRightAt('Ator Dois');

    // Primeiro da lista: segurar ← também para.
    await tester.scrollUntilVisible(
      find.text('Recomendada 1'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    Focus.of(tester.element(find.text('Recomendada 1'))).requestFocus();
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(_hasFocus(tester, find.text('Recomendada 1')), isTrue);
    // No meio, → continua andando.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 80));
    expect(_hasFocus(tester, find.text('Recomendada 2')), isTrue);
  });

  testWidgets('Detalhe TV estreito: notas visíveis, sem parada', (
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
    // Sem parada de foco na seção de informação.
    expect(
      find.bySemanticsLabel('Notas, comunidade e informações'),
      findsNothing,
    );
  });

  testWidgets('stepper TV: − e + focáveis separados, OK aplica', (
    tester,
  ) async {
    await pumpDetail(tester, 1920, 1080);
    expect(find.text('2 de 16'), findsOneWidget);
    // Sem campo de texto nem caixa de salvar no modo TV.
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Salvar'), findsNothing);

    final minus = find.byKey(const ValueKey('detail-tv-stepper-minus'));
    final plus = find.byKey(const ValueKey('detail-tv-stepper-plus'));
    bool buttonFocused(Finder f) {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx == null || f.evaluate().isEmpty) return false;
      final key = tester.widget(f).key;
      if (ctx.widget.key == key) return true;
      var found = false;
      ctx.visitAncestorElements((e) {
        if (e.widget.key == key) found = true;
        return !found;
      });
      return found;
    }

    expect(minus, findsOneWidget);
    expect(plus, findsOneWidget);

    // Stepper mora no cartão de rastreio ABAIXO das ações:
    // descer até ele (direita das ações cai nos episódios),
    // depois − e + são paradas separadas.
    var reachedMinus = false;
    for (var i = 0; i < 12 && !reachedMinus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      reachedMinus = buttonFocused(minus);
      // Na fileira do cartão, − fica à direita da estrela.
      for (var r = 0; r < 3 && !reachedMinus; r++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        reachedMinus = buttonFocused(minus);
      }
    }
    expect(reachedMinus, isTrue, reason: 'descer chega no botão −');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(buttonFocused(plus), isTrue, reason: 'depois cai no botão +');

    // OK no + aplica na hora (sem login, vai pra biblioteca
    // local e pareia ao conectar — 17/12/2026).
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 800)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.textContaining('Progresso salvo'),
      findsWidgets,
      reason: 'snack',
    );
    expect(find.text('3 de 16'), findsOneWidget);

    // ↓ sai do stepper (não prende).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 120));
    expect(buttonFocused(plus), isFalse);
    // Drena o timer do snack (senão vaza pro próximo teste).
    await tester.pump(const Duration(seconds: 5));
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
    // Cache quente de teste anterior mudava o caminho
    // (com/sem botão Erro): estado inicial sempre igual.
    SimklApi.clearCachesForTest();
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
    // Status da fonte resolve assíncrono: esperar ele
    // assentar deixa o golden determinístico (Erro ou não).
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets(
    'Descobrir TV: barra fixa, painel abre/fecha, voltar em 2 passos',
    (tester) async {
      appSettings.navPlacement = NavPlacement.top;
      await pumpDiscover(tester, 1280, 720);
      // Barra fixa de uma linha: busca + Filtros, sem título
      // próprio (só o "Descobrir" da pílula de navegação) e
      // painel fechado.
      expect(find.text('Descobrir'), findsOneWidget);
      expect(find.text('Filtros'), findsOneWidget);
      expect(panelText('Filmes'), findsNothing);

      // Foco de navegação na barra de pesquisa (toque entra
      // em edição; pousar sem editar é pelo nó): ↓ sai.
      tester
          .widget<TvTextField>(find.byType(TvTextField).first)
          .focusNode
          ?.requestFocus();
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
      tester
          .widget<TvTextField>(find.byType(TvTextField).first)
          .focusNode
          ?.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        isNot('discover-search'),
      );
      // Até 2 subidas (convite de login no caminho ou direto):
      // o destino é o cabeçalho, sem prender no campo.
      for (
        var i = 0;
        i < 2 &&
            !shellProfileFocusNode.hasFocus &&
            !shellNavFocusNodes.any((n) => n.hasFocus);
        i++
      ) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
      }
      expect(
        shellProfileFocusNode.hasFocus ||
            shellNavFocusNodes.any((n) => n.hasFocus),
        isTrue,
      );

      // Rolar/navegar nos resultados NÃO abre nem fecha nada
      // sozinho: barra fixa, painel continua fechado.
      await tester.drag(find.byType(PosterGrid), const Offset(0, -400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Filtros'), findsOneWidget);
      expect(panelText('Filmes'), findsNothing);

      // Clicar em Filtros abre o painel flutuante e restaura
      // o foco no chip selecionado (Todos é o padrão).
      await tester.tap(find.text('Filtros'));
      await tester.pump();
      expect(panelText('Filmes'), findsOneWidget);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'discover-filter-all',
      );

      // Clicar de novo fecha.
      await tester.tap(find.text('Filtros'));
      await tester.pump();
      expect(panelText('Filmes'), findsNothing);

      // Abrir e tocar fora (nos resultados) fecha.
      await tester.tap(find.text('Filtros'));
      await tester.pump();
      expect(panelText('Filmes'), findsOneWidget);
      await tester.tapAt(const Offset(640, 680));
      await tester.pump();
      expect(panelText('Filmes'), findsNothing);

      // Abrir e voltar: fecha e o foco volta pro botão.
      await tester.tap(find.text('Filtros'));
      await tester.pump();
      expect(panelText('Filmes'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(panelText('Filmes'), findsNothing);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'discover-filters-button',
      );

      // Voltar de novo: foco vai pro cabeçalho.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(shellNavFocusNodes[1].hasFocus, isTrue);
    },
  );

  for (final (w, h) in [(1920.0, 1080.0), (1280.0, 720.0), (400.0, 800.0)]) {
    testWidgets('visual Descobrir barra fixa ${w.toInt()}', (tester) async {
      appSettings.navPlacement = NavPlacement.top;
      await pumpDiscover(tester, w, h, goldenKey: 'shot-discover-$w');
      await tester.drag(find.byType(PosterGrid), const Offset(0, -400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      // Erro da fonte chega assíncrono (fila de ritmo):
      // esperar assentar deixa o golden determinístico.
      for (var i = 0; i < 30 && find.text('Erro').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.byTooltip('Filtros'), findsOneWidget);
      expect(panelText('Filmes'), findsNothing);
      await expectLater(
        find.byKey(ValueKey('shot-discover-$w')),
        matchesGoldenFile('goldens/descobrir-barra-fixa-${w.toInt()}.png'),
      );
    });

    testWidgets('visual Descobrir painel de filtros ${w.toInt()}', (
      tester,
    ) async {
      appSettings.navPlacement = NavPlacement.top;
      await pumpDiscover(tester, w, h, goldenKey: 'shot-panel-$w');
      await tester.tap(find.byTooltip('Filtros'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      // Erro da fonte chega assíncrono (fila de ritmo):
      // esperar assentar deixa o golden determinístico.
      for (var i = 0; i < 30 && find.text('Erro').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(panelText('Filmes'), findsOneWidget);
      await expectLater(
        find.byKey(ValueKey('shot-panel-$w')),
        matchesGoldenFile('goldens/descobrir-painel-filtros-${w.toInt()}.png'),
      );
    });
  }
  testWidgets('Descobrir TV: Filtros ao lado da busca e foco preso no painel', (
    tester,
  ) async {
    appSettings.navPlacement = NavPlacement.top;
    await pumpDiscover(tester, 1280, 720);

    // Filtros logo ao lado da barra de busca (antes vinha
    // depois do botão de base local/resumo).
    final search = tester.getRect(find.byType(TextField));
    final filters = tester.getRect(find.text('Filtros'));
    expect(filters.left - search.right, lessThan(80));

    // Abre o painel: foco no chip selecionado (Todos).
    await tester.tap(find.text('Filtros'));
    await tester.pump();
    expect(panelText('Filmes'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'discover-filter-all',
    );

    // ↑ na fileira do topo não vaza pro cabeçalho/busca:
    // continua preso no painel.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(panelText('Filmes'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      startsWith('discover-filter-'),
    );

    // ←/→ andam entre os chips do painel, sem cair nos
    // resultados atrás dele.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(panelText('Filmes'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      startsWith('discover-filter-'),
    );

    // ↓ desce pelas fileiras do painel (Refinar/Formato) sem
    // fechar; descer além da última fecha e cai no resultado.
    var closed = false;
    for (var i = 0; i < 8 && !closed; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 80));
      closed = panelText('Filmes').evaluate().isEmpty;
      if (!closed) {
        // Ainda aberto: foco continua dentro do painel
        // (chip de tipo ou controle de Refinar/Formato),
        // nunca num pôster atrás.
        final ctx = FocusManager.instance.primaryFocus?.context;
        var inPanel = false;
        ctx?.visitAncestorElements((e) {
          if (e.widget is FocusScope) inPanel = true;
          return !inPanel;
        });
        expect(inPanel, isTrue, reason: 'foco vazou do painel no ↓ $i');
      }
    }
    expect(closed, isTrue, reason: 'descer além da última fileira fecha');
    // Caiu nos resultados (primeiro pôster), não no botão.
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      isNot('discover-filters-button'),
    );
    final focusCtx = FocusManager.instance.primaryFocus?.context;
    var inGrid = false;
    focusCtx?.visitAncestorElements((e) {
      if (e.widget is PosterGrid) inGrid = true;
      return !inGrid;
    });
    expect(inGrid, isTrue, reason: 'sair por baixo cai nos resultados');
  });

  testWidgets('Descobrir: filtro só vale ao aplicar; fechar descarta', (
    tester,
  ) async {
    appSettings.navPlacement = NavPlacement.top;
    await pumpDiscover(tester, 1280, 720);
    expect(find.textContaining('Todos · Popularidade'), findsOneWidget);

    // Mexer no painel é rascunho: resumo/grade não mudam.
    await tester.tap(find.text('Filtros'));
    await tester.pump();
    await tester.tap(panelText('Séries'));
    await tester.pump();
    expect(find.textContaining('Alterações pendentes'), findsOneWidget);
    expect(find.textContaining('Todos · Popularidade'), findsOneWidget);
    expect(find.textContaining('Séries · Popularidade'), findsNothing);

    // Fechar sem aplicar descarta.
    await tester.tap(find.text('Filtros'));
    await tester.pump();
    expect(panelText('Filmes'), findsNothing);
    expect(find.textContaining('Todos · Popularidade'), findsOneWidget);

    // Aplicar confirma de uma vez e fecha o painel.
    await tester.tap(find.text('Filtros'));
    await tester.pump();
    await tester.tap(panelText('Séries'));
    await tester.pump();
    await tester.tap(find.text('Aplicar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(panelText('Filmes'), findsNothing);
    expect(find.textContaining('Séries · Popularidade'), findsOneWidget);
  });

  testWidgets('Detalhe TV: relacionados antes do TMDB, sem sumir', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: _item,
          initialEpisodes: _episodes,
          initialExtras: const TmdbExtras(
            cast: [CastMember(name: 'Atriz Um', character: 'Heroína')],
            keywords: ['magia'],
            creators: ['Criador Um'],
            tagline: 'Uma frase.',
          ),
          initialWatched: const {'1:1'},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Descer do topo: episódios → emissora/gênero → elenco →
    // relacionados (antes de Mais do TMDB/informações).
    final seen = <String>[];
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 200));
      final ctx = FocusManager.instance.primaryFocus?.context;
      final texts = <String>[];
      void visit(Element e) {
        if (e.widget is Text) texts.add((e.widget as Text).data ?? '');
        e.visitChildren(visit);
      }

      ctx?.visitChildElements(visit);
      seen.add(texts.join(' '));
      if (texts.any((t) => t.contains('Continuação de Teste'))) break;
    }
    // Descendo pela coluna de informações o TMDB não
    // aparece antes dos relacionados (que moram à esquerda,
    // acima das informações).
    expect(
      seen.any((t) => t.contains('Mais do TMDB')),
      isFalse,
      reason: 'TMDB não pode vir antes dos relacionados: $seen',
    );

    // Seções existem e relacionados ficam acima do TMDB.
    await tester.scrollUntilVisible(
      find.text('Relacionados'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Relacionados'), findsOneWidget);
    expect(find.text('Similares'), findsOneWidget);
    // Relacionado é focável de verdade (parada do controle).
    await tester.scrollUntilVisible(
      find.text('Continuação de Teste'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    Focus.of(tester.element(find.text('Continuação de Teste'))).requestFocus();
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.context,
      isNotNull,
      reason: 'relacionado recebe foco',
    );
    final related = tester.getRect(find.text('Relacionados'));
    final panel = tester.getRect(find.text('Notas e comunidade'));
    expect(panel.left, greaterThan(related.right));
  });
}
