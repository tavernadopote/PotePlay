// Prints 0.0.59 olhados: Minha Lista no PaginaDeConteudo e
// painel do Descobrir com categoria da extensão —
// 1920/1280/400.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

Future<void> _loadFont() async {
  final bytes = File(
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
  ).readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFont);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    profileStore.profiles = const [Profile(id: 'padrao', name: 'Principal')];
    profileStore.activeId = 'padrao';
    profileStore.needsFirstProfile = false;
    addonStore.addons.clear();
    discoverSourceNotifier.value = 'auto';
  });
  tearDown(() {
    addonStore.addons.clear();
    discoverSourceNotifier.value = 'auto';
  });

  for (final (w, h, label) in [
    (1920.0, 1080.0, '1920'),
    (1280.0, 900.0, '1280'),
    (400.0, 800.0, '400'),
  ]) {
    testWidgets('minha lista modelo novo $label', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: RepaintBoundary(
            key: ValueKey('shot-lista-0059-$label'),
            child: const LibraryPage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Título é Text.rich ('Minha Lista · Sua biblioteca').
      expect(find.textContaining('Minha Lista'), findsOneWidget);
      expect(find.byKey(const ValueKey('content-page-filters')), findsOneWidget);
      await expectLater(
        find.byKey(ValueKey('shot-lista-0059-$label')),
        matchesGoldenFile('goldens/minha-lista-0059-$label.png'),
      );
    });

    testWidgets('descobrir categoria extensao $label', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addonStore.addons.add(
        InstalledAddon(
          manifestUrl: 'https://fenix.exemplo/manifest.json',
          manifest: const AddonManifest(
            id: 'fenix',
            name: 'FenixFlix',
            types: ['movie', 'series'],
            resources: [AddonResource(name: 'stream')],
            catalogs: [
              AddonCatalog(type: 'movies', id: 'top', name: 'Em alta'),
              AddonCatalog(type: 'series', id: 'top', name: 'Em alta'),
              AddonCatalog(
                type: 'movie',
                id: 'privado',
                name: 'Minhas coisas',
                extra: [
                  AddonCatalogExtra(
                    name: 'genre',
                    options: ['Ação', 'Drama'],
                  ),
                  AddonCatalogExtra(
                    name: 'ano',
                    options: ['2026', '2025'],
                  ),
                ],
              ),
            ],
          ),
          enabled: true,
        ),
      );
      discoverSourceNotifier.value = 'ext:FenixFlix';
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: RepaintBoundary(
            key: ValueKey('shot-descobrir-0059-$label'),
            child: DiscoverPage(
              initialItems: [
                MediaItem(
                  title: 'Filme da extensão',
                  endpointType: 'movies',
                  year: 2026,
                  rating: 8,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Mais filtros').first);
      await tester.pumpAndSettle();
      expect(find.text('Categoria de FenixFlix'), findsOneWidget);
      expect(find.text('Todos'), findsWidgets);
      await expectLater(
        find.byKey(ValueKey('shot-descobrir-0059-$label')),
        matchesGoldenFile('goldens/descobrir-categoria-0059-$label.png'),
      );
    });
  }
}
