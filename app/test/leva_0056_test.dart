// Leva 0.0.56 (Leandro, 19/12/2026): app zerado utilizável —
// sem extensão somem Assistir/Fontes, ponte TMDB→Simkl antes
// das fontes, banners Simkl/TMDB na Home, Minha Lista local
// sem login, busca/descobrir por extensão sem login/chave,
// painel de filtros compacto + filtros da extensão, QR de
// configuração, sinopse em qualquer idioma, gestos/atalhos.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

InstalledAddon _addon({
  String name = 'ExtTeste',
  bool stream = true,
  bool configurable = false,
  List<AddonCatalog> catalogs = const [],
}) => InstalledAddon(
  manifestUrl: 'https://ext.exemplo/manifest.json',
  manifest: AddonManifest(
    id: 'ext.teste',
    name: name,
    types: const ['movie', 'series'],
    resources: [if (stream) const AddonResource(name: 'stream')],
    catalogs: catalogs,
    configurable: configurable,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    addonStore.addons.clear();
    appSettings.alwaysShowSourceButtons = false;
    appSettings.economicMode = false;
    overviewLangNotifier.value = 'auto';
    tmdbKeyNotifier.value = '';
    discoverSourceNotifier.value = 'auto';
  });

  group('botões Assistir/Fontes sem extensão', () {
    test('automático esconde, sempre mostra, extensão mostra', () {
      expect(hasSourceExtensions, isFalse);
      expect(showSourceButtons, isFalse);
      appSettings.alwaysShowSourceButtons = true;
      expect(showSourceButtons, isTrue);
      appSettings.alwaysShowSourceButtons = false;
      addonStore.addons.add(_addon(stream: false));
      expect(showSourceButtons, isFalse);
      addonStore.addons.add(_addon());
      expect(showSourceButtons, isTrue);
    });

    testWidgets('Detalhe sem extensão: sem Assistir/Fontes, '
        'Trailer fica, rastreio não bloqueia', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      const item = MediaItem(
        title: 'Filme Teste',
        year: 2024,
        endpointType: 'movies',
        trailers: [TrailerInfo(name: 'Trailer', youtubeId: 'abc')],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const DetailPage(item: item),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Assistir'), findsNothing);
      expect(find.text('Fontes'), findsNothing);
      // Trailer fica, agora na galeria da capa (01/01/2027),
      // sem botão separado na fileira de ações.
      expect(find.byTooltip('Trailer'), findsNothing);
      expect(
        find.byKey(const ValueKey('detail-gallery-trailer')),
        findsOneWidget,
      );
      // Rastreio no popup (0.2.3), sem card fixo bloqueando.
      await tester.tap(find.byKey(const ValueKey('detail-pc-action-list')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Salvo neste aparelho'), findsOneWidget);
      expect(find.text('Entrar no Simkl'), findsWidgets);
    });
  });

  group('ponte de IDs antes das fontes', () {
    test('título+ano valida tipo, ano e nome alternativo', () {
      const candidate = MediaItem(
        title: 'JoJo no Kimyou na Bouken',
        simklId: 42,
        year: 2012,
        endpointType: 'anime',
      );
      expect(
        SimklApi.titleYearMatches(
          candidate,
          title: 'JoJo no Kimyou na Bouken',
          year: 2012,
          endpointType: 'anime',
        ),
        isTrue,
      );
      expect(
        SimklApi.titleYearMatches(
          candidate,
          title: 'JoJo no Kimyou na Bouken',
          year: 2020,
          endpointType: 'anime',
        ),
        isFalse,
      );
      expect(
        SimklApi.titleYearMatches(
          candidate,
          title: 'Outra Obra',
          year: 2012,
          endpointType: 'anime',
        ),
        isFalse,
      );
      expect(
        SimklApi.titleYearMatches(
          candidate,
          title: 'JoJo no Kimyou na Bouken',
          year: 2012,
          endpointType: 'movies',
        ),
        isFalse,
      );
    });
  });

  group('banner da Home', () {
    testWidgets('sem conexão, Simkl e TMDB entram na rotação '
        'com timer e pontinhos', (tester) async {
      tester.view.physicalSize = const Size(1280, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      const item = MediaItem(
        title: 'Destaque Teste',
        year: 2026,
        endpointType: 'anime',
        fanartPath: 'exemplo',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const Scaffold(body: HomeBannerCarousel(items: [item])),
        ),
      );
      await tester.pump();
      expect(find.text('Em alta'), findsOneWidget);
      // Timer de 6s avança pro convite Simkl.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Sua lista salva na nuvem'), findsOneWidget);
      expect(find.text('Entrar no Simkl'), findsOneWidget);
      // E depois pro TMDB.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Sinopses e elenco no seu idioma'), findsOneWidget);
      expect(find.text('Adicionar chave do TMDB'), findsOneWidget);
    });
  });

  group('Minha Lista sem login', () {
    testWidgets('lista local liberada com aviso agradável', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const LibraryPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Sua lista neste aparelho'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('content-page-filters')),
        findsOneWidget,
      );
      expect(find.text('Entrar no Simkl'), findsOneWidget);
    });
  });

  group('painel de filtros compacto', () {
    testWidgets('switches na linha do rótulo, estado acima das ações, '
        'filtros da extensão só com ela como fonte', (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      addonStore.addons.add(
        _addon(
          catalogs: const [
            AddonCatalog(
              type: 'movie',
              id: 'top',
              name: 'Top',
              extra: [
                AddonCatalogExtra(name: 'search', isRequired: true),
                AddonCatalogExtra(name: 'genre', options: ['Action', 'Drama']),
              ],
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const DiscoverPage(embedded: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      // Aviso novo: extensão busca sem login/chave.
      expect(find.textContaining('sem login e sem chave'), findsWidgets);
      await tester.tap(find.text('Mais filtros'));
      await tester.pump(const Duration(milliseconds: 300));
      // Filtros da extensão ainda não: fonte é Mesclado.
      expect(find.text('Categoria de ExtTeste'), findsNothing);
      // Switch e rótulo na mesma linha (centros próximos).
      final label = tester.getCenter(find.text('Ocultar minha biblioteca'));
      final toggle = tester.getCenter(
        find.descendant(
          of: find.byKey(const ValueKey('hide-in-library-toggle')),
          matching: find.byType(Switch),
        ),
      );
      expect((label.dy - toggle.dy).abs(), lessThan(12));
      // Rodapé compacto (Leandro, 23/12/2026): uma linha só,
      // estado e ações alinhados, sem bloco alto.
      final state = tester.getCenter(find.textContaining('alterações'));
      final apply = tester.getCenter(find.text('Aplicar'));
      expect((state.dy - apply.dy).abs(), lessThan(12));
      // Escolher a extensão como fonte revela os filtros dela.
      await tester.tap(find.text('ExtTeste'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Categoria de ExtTeste'), findsOneWidget);
      // Gênero da extensão é o filtro do app: sem duplicar.
      expect(find.text('genre: todos'), findsNothing);
    });
  });

  group('QR de configuração', () {
    test('link /configure colado volta pro manifest irmão', () {
      expect(
        StremioClient.normalizeManifestUrl(
          'https://ext.exemplo/abc/configure?token=xyz',
        ),
        'https://ext.exemplo/abc/manifest.json?token=xyz',
      );
      expect(
        StremioClient.normalizeManifestUrl('https://ext.exemplo/configure/'),
        'https://ext.exemplo/manifest.json',
      );
    });

    testWidgets('ícone QR ao lado de Configurar', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      addonStore.addons.add(_addon(configurable: true));
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const Scaffold(
            body: SingleChildScrollView(child: ExtensionsManager()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Configurar'), findsOneWidget);
      expect(find.byTooltip('QR da configuração'), findsOneWidget);
      final configure = tester.getCenter(find.text('Configurar'));
      final qr = tester.getCenter(find.byTooltip('QR da configuração'));
      expect((configure.dy - qr.dy).abs(), lessThan(16));
      expect(qr.dx, greaterThan(configure.dx));
    });
  });

  group('idioma da sinopse', () {
    test('automático segue o aparelho; lista completa vale', () {
      overviewLangNotifier.value = 'auto';
      expect(tmdbLanguage, isNotEmpty);
      overviewLangNotifier.value = 'pt';
      expect(tmdbLanguage, 'pt-BR');
      overviewLangNotifier.value = 'ja';
      expect(tmdbLanguage, 'ja');
      overviewLangNotifier.value = 'ko';
      expect(tmdbLanguage, 'ko');
    });
  });

  group('atalhos e gestos nas configurações', () {
    testWidgets('todos os interruptores presentes e funcionais', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const ShortcutSettingsPage(),
        ),
      );
      await tester.pump();
      for (final label in [
        'Arrastar à esquerda: brilho',
        'Arrastar à direita: volume',
        'Arrastar na horizontal: buscar',
        'Toque duplo nas laterais: ±10s',
        'Atalhos de teclado (PC)',
        'Atalhos do controle (TV)',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(appSettings.gestureBrightness, isTrue);
      await tester.tap(find.text('Arrastar à esquerda: brilho'));
      await tester.pump();
      expect(appSettings.gestureBrightness, isFalse);
      appSettings.setGestureBrightness(true);
    });

    test('persistem no export/import', () {
      appSettings.gestureVolume = false;
      appSettings.keyboardShortcutsEnabled = false;
      appSettings.alwaysShowSourceButtons = true;
      final json = appSettings.toTransferJson();
      expect(json['gesture_volume'], isFalse);
      expect(json['keyboard_shortcuts'], isFalse);
      expect(json['always_show_source_buttons'], isTrue);
      appSettings.gestureVolume = true;
      appSettings.keyboardShortcutsEnabled = true;
      appSettings.alwaysShowSourceButtons = false;
    });
  });
}
