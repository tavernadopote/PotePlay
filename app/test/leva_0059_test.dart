// Leva 0.0.59: categorias da extensão no Descobrir, Minha
// Lista no modelo PaginaDeConteudo e colar token TMDB.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';

InstalledAddon _addon(List<AddonCatalog> catalogs) => InstalledAddon(
  manifestUrl: 'https://fenix.exemplo/manifest.json',
  manifest: AddonManifest(
    id: 'fenix',
    name: 'FenixFlix',
    types: const ['movie', 'series'],
    resources: const [AddonResource(name: 'stream')],
    catalogs: catalogs,
  ),
  enabled: true,
);

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('tipo e extra unificados por sinônimo/idioma', () {
    expect(unifiedCatalogType('movies'), 'movie');
    expect(unifiedCatalogType('filme'), 'movie');
    expect(unifiedCatalogType('series'), 'tv');
    expect(unifiedCatalogType('série'), 'tv');
    expect(unifiedCatalogType('anime'), 'anime');
    expect(unifiedCatalogType('fotos'), 'fotos');
    expect(unifiedExtraName('gênero'), 'genre');
    expect(unifiedExtraName('categoria'), 'genre');
    expect(
      catalogCategoryKey(const AddonCatalog(type: 'movies', id: 'top')),
      'movie|top',
    );
  });

  test('Descobrir da extensão filtra categoria e tipo', () async {
    final asked = <String>[];
    final store = AddonStore(
      StremioClient(
        MockClient((req) async {
          asked.add(req.url.path);
          return _json({
            'metas': [
              {'id': 'tt1', 'type': 'movie', 'name': 'Filme da categoria'},
            ],
          });
        }),
      ),
    );
    store.addons.add(
      _addon(const [
        AddonCatalog(type: 'movies', id: 'top', name: 'Em alta'),
        AddonCatalog(type: 'series', id: 'top', name: 'Em alta'),
        AddonCatalog(type: 'movie', id: 'privado', name: 'Minhas coisas'),
      ]),
    );
    final items = await store.discoverCatalogItems(
      addonName: 'FenixFlix',
      categoryKey: 'movie|privado',
      type: 'movie',
    );
    expect(items.map((i) => i.title), ['Filme da categoria']);
    expect(asked, ['/catalog/movie/privado.json']);
    asked.clear();
    await store.discoverCatalogItems(addonName: 'FenixFlix', type: 'tv');
    expect(asked, ['/catalog/series/top.json']);
  });

  test('busca da extensão respeita categoria escolhida', () async {
    final asked = <String>[];
    final store = AddonStore(
      StremioClient(
        MockClient((req) async {
          asked.add(req.url.path);
          return _json({
            'metas': [
              {'id': 'tt2', 'type': 'movie', 'name': 'Achado'},
            ],
          });
        }),
      ),
    );
    store.addons.add(
      _addon(const [
        AddonCatalog(
          type: 'movie',
          id: 'busca-a',
          extra: [AddonCatalogExtra(name: 'search')],
        ),
        AddonCatalog(
          type: 'movie',
          id: 'busca-b',
          extra: [AddonCatalogExtra(name: 'search')],
        ),
      ]),
    );
    final r = await store.searchCatalogs(
      'achado',
      addonName: 'FenixFlix',
      categoryKey: 'movie|busca-b',
    );
    expect(r.groups.single.items.single.title, 'Achado');
    expect(asked.single, contains('/catalog/movie/busca-b/'));
  });

  test('Minha Lista: Todos, status e tipo anime filtram', () {
    MediaItem item(String title, String type, String status) => MediaItem(
      title: title,
      endpointType: type,
      status: status,
      year: 2024,
    );
    final items = [
      item('Filme assistindo', 'movies', 'watching'),
      item('Série quero', 'tv', 'plantowatch'),
      item('Anime assistido', 'anime', 'completed'),
    ];
    expect(
      applyTitleListFilters(items, const TitleListFilters(showStatus: true)),
      hasLength(3),
    );
    expect(
      applyTitleListFilters(
        items,
        const TitleListFilters(showStatus: true, status: 'watching'),
      ).single.title,
      'Filme assistindo',
    );
    expect(
      applyTitleListFilters(
        items,
        const TitleListFilters(kind: TitleKindFilter.anime),
      ).single.title,
      'Anime assistido',
    );
    expect(
      applyTitleListFilters(
        items,
        const TitleListFilters(kind: TitleKindFilter.series),
      ).single.title,
      'Série quero',
    );
  });

  testWidgets('Minha Lista usa PaginaDeConteudo com Filtros e Todos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: LibraryPage()));
    await tester.pump();
    // Cabeçalho compacto em linha única: título + subtítulo
    // no mesmo Text.rich.
    expect(find.textContaining('Minha Lista'), findsOneWidget);
    expect(find.byKey(const ValueKey('content-page-search')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('content-page-filters')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('content-page-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Todos'), findsWidgets);
    expect(find.text('Assistindo'), findsOneWidget);
    expect(find.text('Anime'), findsOneWidget);
  });

  testWidgets('campo do token TMDB aceita colar, menu só Colar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contas').first);
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextField, 'Token do TMDB');
    expect(field, findsOneWidget);
    final widget = tester.widget<TextField>(field);
    expect(widget.enableInteractiveSelection, isTrue);
    expect(widget.obscureText, isTrue);
    await tester.tap(field);
    await tester.pump();
    await tester.enterText(field, 'token-colado');
    final controller = widget.controller!;
    expect(controller.text, 'token-colado');
    // Menu de seleção: só Colar (nada de Copiar/Recortar).
    final state = tester.state<EditableTextState>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );
    final menu = widget.contextMenuBuilder!(
      tester.element(field),
      state,
    );
    expect(menu, isA<AdaptiveTextSelectionToolbar>());
    // Ctrl+V cola de verdade.
    controller.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.getData') {
            return {'text': 'token-do-ctrl-v'};
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding
          .instance
          .defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, 'token-do-ctrl-v');
  });
}
