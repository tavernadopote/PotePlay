// Grades de mídia no padrão do Descobrir (Leandro,
// 29/12/2026): topo de busca/filtros era o padrão, foi
// fracionado entre Minha Lista/streaming/listas/carrossel e
// volta a ser um só — busca larga, Todos/Filmes/Séries/
// Anime, Mais filtros e, no largo, Organizar/Gênero/Ano/
// Nota rápidos com a contagem à direita. Identidade da
// página (serviço/ator/lista) mora à esquerda ocupando as
// duas linhas no largo — mockup Prime do Leandro — sem
// terceira linha nem AppBar duplicando o nome; no estreito
// vai acima da busca.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  const items = [
    MediaItem(
      title: 'Romance Um',
      year: 2024,
      rating: 8,
      genres: ['Romance', 'Comédia'],
    ),
    MediaItem(
      title: 'Romance Dois',
      year: 2023,
      rating: 7,
      genres: ['Romance'],
    ),
    MediaItem(
      title: 'Série Três',
      year: 2025,
      rating: 9,
      endpointType: 'tv',
      genres: ['Comédia'],
    ),
  ];

  group('filtro de gênero das grades', () {
    test('gêneros somam com E, igual ao Descobrir', () {
      final out = applyTitleListFilters(
        items,
        const TitleListFilters(genres: ['Romance', 'Comédia']),
      );
      expect(out.map((e) => e.title), ['Romance Um']);
    });

    test('opções nascem dos gêneros presentes, sem repetir', () {
      expect(titleGenreOptions(items), ['Comédia', 'Romance']);
    });

    test('toggle soma e tira; limpar volta ao padrão da página', () {
      const f = TitleListFilters(
        showStatus: true,
        sort: TitleSortFilter.rating,
        defaultSort: TitleSortFilter.updated,
        query: 'romance',
      );
      expect(f.toggleGenre('Romance').genres, ['Romance']);
      expect(f.toggleGenre('Romance').toggleGenre('Romance').genres, isEmpty);
      final cleared = f.toggleGenre('Romance').cleared();
      expect(cleared.sort, TitleSortFilter.updated);
      expect(cleared.genres, isEmpty);
      expect(cleared.query, 'romance');
      expect(cleared.activeCount, 0);
    });
  });

  testWidgets('largo: comando sem rápidos fixos + contagem', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    TitleListFilters? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleListFiltersBar(
            filters: const TitleListFilters(),
            onChanged: (f) => got = f,
            genreOptions: titleGenreOptions(items),
            counterText: '3 de 3 títulos',
            actions: [
              IconButton(
                key: const ValueKey('page-action-star'),
                tooltip: 'Favoritar',
                icon: const Icon(Icons.star_border, size: 22),
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    // Topo é a peça única do mural, não layout da página.
    expect(find.byType(PoteCatalogTopBar), findsOneWidget);
    expect(find.byKey(const ValueKey('content-page-search')), findsOneWidget);
    for (final label in ['Todos', 'Filmes', 'Séries', 'Anime']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('Mais filtros'), findsOneWidget);
    // UI kit 3 camadas: sem linha fixa de dropdowns e sem
    // pílula quando não há filtro ativo.
    expect(find.text('Populares'), findsNothing);
    expect(find.text('Qualquer ano'), findsNothing);
    expect(find.text('Filtros ativos:'), findsNothing);
    expect(find.text('3 de 3 títulos'), findsOneWidget);
    // Ação da página no espaço livre da camada 3,
    // imediatamente antes da contagem (estrela do print).
    final star = tester.getRect(find.byKey(const ValueKey('page-action-star')));
    final counter = tester.getRect(find.text('3 de 3 títulos'));
    expect(star.right, lessThan(counter.left));
    expect((star.center.dy - counter.center.dy).abs(), lessThan(20));

    await tester.tap(find.text('Filmes'));
    await tester.pump();
    expect(got?.kind, TitleKindFilter.movies);
  });

  testWidgets('estreito: tipos em fileira, sem rápidos', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleListFiltersBar(
            filters: const TitleListFilters(),
            onChanged: (_) {},
            genreOptions: titleGenreOptions(items),
            counterText: '3 de 3 títulos',
            actions: [
              IconButton(
                key: const ValueKey('page-action-star'),
                tooltip: 'Favoritar',
                icon: const Icon(Icons.star_border, size: 22),
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('content-page-search')), findsOneWidget);
    expect(find.text('Anime'), findsOneWidget);
    // Estreito: ação continua acessível, à direita do resumo.
    expect(find.byKey(const ValueKey('page-action-star')), findsOneWidget);
    expect(find.byTooltip('Mais filtros'), findsOneWidget);
    expect(find.text('Qualquer ano'), findsNothing);
    expect(find.text('3 de 3 títulos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('grade de carrossel tem busca e filtra', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: CarouselGridPage(title: 'Em alta', items: items),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('content-page-search')), findsOneWidget);
    expect(find.text('Mais filtros'), findsOneWidget);
    expect(find.text('3 de 3 títulos'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('content-page-search')),
      'Série',
    );
    await tester.pump();
    expect(find.text('1 de 3 títulos'), findsOneWidget);
  });

  testWidgets('largo: identidade à esquerda nas duas linhas', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContentPageHeader(
            showBack: true,
            identity: const Row(
              key: ValueKey('page-identity'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tv_outlined, size: 64),
                SizedBox(width: 16),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Amazon Prime Video',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text('Streaming · Brasil'),
                    ],
                  ),
                ),
              ],
            ),
            filters: const TitleListFilters(),
            onChanged: (_) {},
            genreOptions: titleGenreOptions(items),
            counterText: '90 de 45002 títulos',
            actions: [
              IconButton(
                key: const ValueKey('page-action-star'),
                tooltip: 'Favoritar',
                icon: const Icon(Icons.star_border, size: 22),
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    final identity = tester.getRect(
      find.byKey(const ValueKey('page-identity')),
    );
    final search = tester.getRect(
      find.byKey(const ValueKey('content-page-search')),
    );
    final counter = tester.getRect(find.text('90 de 45002 títulos'));
    // Identidade à esquerda da busca, centrada entre a
    // linha de comando e a camada 3/contagem.
    expect(identity.right, lessThan(search.left));
    expect(identity.center.dy, greaterThan(search.center.dy));
    expect(identity.center.dy, lessThan(counter.center.dy));
    // 1280 com identidade + tipos inline: busca continua
    // larga o bastante pra digitar sem espremer os chips.
    expect(search.width, greaterThan(240));
    expect(find.text('90 de 45002 títulos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('estreito: identidade acima da busca', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContentPageHeader(
            identity: const Text(
              'Amazon Prime Video',
              key: ValueKey('page-identity'),
            ),
            filters: const TitleListFilters(),
            onChanged: (_) {},
            counterText: '40 títulos',
          ),
        ),
      ),
    );
    final identity = tester.getRect(
      find.byKey(const ValueKey('page-identity')),
    );
    final search = tester.getRect(
      find.byKey(const ValueKey('content-page-search')),
    );
    expect(search.top, greaterThan(identity.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('serviço empurrado: sem AppBar, voltar ao lado da identidade', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ProviderPage(
                    provider: WatchProviderInfo(
                      name: 'Amazon Prime Video',
                      kind: 'flatrate',
                      providerId: 9,
                    ),
                  ),
                ),
              ),
              child: const Text('abrir serviço'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir serviço'));
    await tester.pumpAndSettle();
    // Nome uma vez só, na identidade; AppBar duplicada fora.
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Amazon Prime Video'), findsOneWidget);
    expect(find.text('Streaming · Brasil'), findsOneWidget);
    final back = tester.getRect(
      find.byKey(const ValueKey('content-page-back')),
    );
    final search = tester.getRect(
      find.byKey(const ValueKey('content-page-search')),
    );
    expect(back.right, lessThan(search.left));
    await tester.tap(find.byKey(const ValueKey('content-page-back')));
    await tester.pumpAndSettle();
    expect(find.text('abrir serviço'), findsOneWidget);
  });

  testWidgets('filtro ativo vira pílula removível + Limpar tudo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    TitleListFilters? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleListFiltersBar(
            mode: PoteCatalogMode.provider,
            searchHint: 'Buscar no Prime Video...',
            filters: const TitleListFilters(genres: ['Romance'], minRating: 7),
            onChanged: (f) => got = f,
            genreOptions: titleGenreOptions(items),
            counterText: '2 de 3 títulos',
          ),
        ),
      ),
    );
    expect(find.text('Filtros ativos:'), findsOneWidget);
    expect(find.byKey(const ValueKey('active-filter-Romance')), findsOneWidget);
    expect(find.byKey(const ValueKey('active-filter-Nota 7+')), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('active-filter-Romance')),
        matching: find.byIcon(Icons.close),
      ),
    );
    await tester.pump();
    expect(got?.genres, isEmpty);
    expect(got?.minRating, 7);
  });
}
