// Home fixada (Continuar assistindo + Minha Lista sempre os
// dois primeiros) e filtro "Ocultar o que já está na minha
// biblioteca" do Descobrir/busca (Leandro, 17/12/2026).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> savedRows;
  late bool savedAuto;
  late bool savedSports;
  late Map<String, int> savedUsage;
  late bool savedHide;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SimklApi.clearCachesForTest();
    savedRows = [...appSettings.homeRows];
    savedAuto = appSettings.homeAutoExtensionRows;
    savedSports = appSettings.homeSportsFirst;
    savedUsage = {...appSettings.homeRowUsage};
    savedHide = appSettings.discoverHideInLibrary;
    appSettings.discoverHideInLibrary = false;
    tmdbKeyNotifier.value = '';
  });

  tearDown(() {
    appSettings.homeRows = savedRows;
    appSettings.homeAutoExtensionRows = savedAuto;
    appSettings.homeSportsFirst = savedSports;
    appSettings.homeRowUsage = savedUsage;
    appSettings.discoverHideInLibrary = savedHide;
    addonStore.addons.clear();
    SimklApi.libraryKeysNotifier.value = const {};
    shellTabNotifier.value = 0;
  });

  group('Home: Continuar + Minha Lista fixos no topo', () {
    test('reordenado/removido + esporte + adaptativa não passam', () {
      addonStore.addons.add(
        InstalledAddon(
          manifestUrl: 'https://exemplo.test/manifest.json',
          manifest: const AddonManifest(
            id: 'esporte',
            name: 'Esporte',
            catalogs: [
              AddonCatalog(
                type: 'tv',
                id: 'futebol-ao-vivo',
                name: 'Futebol ao vivo',
              ),
              AddonCatalog(type: 'movie', id: 'trending', name: 'Trending'),
            ],
          ),
        ),
      );
      // Usuário reordenou (histórico no meio), Minha Lista nem
      // está na lista salva, esporte priorizado e adaptativa
      // com uso altíssimo em filmes.
      appSettings.homeRows = [
        'simkl:calendar',
        'simkl:history',
        'simkl:movies',
      ];
      appSettings.homeAutoExtensionRows = true;
      appSettings.homeSportsFirst = true;
      appSettings.homeRowUsage = {'simkl:movies': 100, 'simkl:calendar': 50};

      final rows = effectiveHomeRows();
      expect(rows.take(2), pinnedHomeRows);
      expect(rows[0], 'simkl:history');
      expect(rows[1], 'simkl:library');
      // Esporte é o primeiro DEPOIS das fixas.
      expect(rows[2], 'ext:esporte|tv|futebol-ao-vivo');
      // Sem duplicar as fixas nem o conceito já coberto.
      expect(rows.where((r) => r == 'simkl:history'), hasLength(1));
      expect(rows.where((r) => r == 'simkl:library'), hasLength(1));
      expect(rows, isNot(contains('ext:esporte|movie|trending')));
    });

    test('tudo removido: fixas continuam os dois primeiros', () {
      appSettings.homeRows = [];
      appSettings.homeAutoExtensionRows = false;
      expect(effectiveHomeRows(), [
        ...pinnedHomeRows,
        'simkl:recent-releases',
        'anilist:season',
        'anilist:trending',
      ]);
    });

    test('homeLibrary/history leem a biblioteca local sem login', () async {
      final auth = SimklAuth(
        client: MockClient(
          (_) async => http.Response.bytes(utf8.encode('{}'), 500),
        ),
      );
      await auth.load();
      final api = SimklApi(
        'meu-client',
        auth: auth,
        delay: (_) async {},
        client: MockClient(
          (_) async => http.Response.bytes(utf8.encode('{}'), 500),
        ),
      );
      const filme = MediaItem(
        title: 'Filme guardado',
        endpointType: 'movies',
        simklId: 10,
        year: 2024,
      );
      const serie = MediaItem(
        title: 'Série assistindo',
        endpointType: 'tv',
        simklId: 20,
      );
      await api.setListStatus(filme, 'plantowatch');
      await api.setListStatus(serie, 'watching');
      final library = await api.homeLibrary();
      expect(library.map((e) => e.simklId), containsAll([10, 20]));
      final history = await api.history();
      expect(history.map((e) => e.simklId), [20]);
    });
  });

  group('Ocultar o que já está na minha biblioteca', () {
    const naBiblioteca = MediaItem(
      title: 'Já tenho',
      endpointType: 'movies',
      simklId: 1,
      ids: {'tmdb': '99'},
    );
    const fora = MediaItem(
      title: 'Novo pra mim',
      endpointType: 'movies',
      simklId: 2,
    );
    // Resultado TMDB sem simklId, mas a obra está na biblioteca.
    const viaTmdb = MediaItem(
      title: 'Já tenho (TMDB)',
      endpointType: 'movies',
      ids: {'tmdb': '99'},
    );
    // Mesmo número TMDB em série é outra obra: não some.
    const serieMesmoNumero = MediaItem(
      title: 'Série 99',
      endpointType: 'tv',
      ids: {'tmdb': '99'},
    );

    test('casa por id Simkl e por id TMDB (com tipo)', () {
      final keys = {'movies|1', 'tmdb|movies|99'};
      expect(SimklApi.isInLibrary(naBiblioteca, keys), isTrue);
      expect(SimklApi.isInLibrary(viaTmdb, keys), isTrue);
      expect(SimklApi.isInLibrary(fora, keys), isFalse);
      expect(SimklApi.isInLibrary(serieMesmoNumero, keys), isFalse);
      expect(
        SimklApi.withoutLibraryItems([
          naBiblioteca,
          fora,
          viaTmdb,
          serieMesmoNumero,
        ], keys).map((e) => e.title),
        ['Novo pra mim', 'Série 99'],
      );
    });

    test('filtro entra em igualdade/isDefault/copyWith', () {
      const on = DiscoverFilters(hideInLibrary: true);
      expect(on.isDefault, isFalse);
      expect(on, isNot(const DiscoverFilters()));
      expect(on.copyWith(genre: 'action').hideInLibrary, isTrue);
      expect(on.copyWith(hideInLibrary: false), const DiscoverFilters());
      // Não muda o caminho da API (filtro local, sem repagar).
      expect(on.path, const DiscoverFilters().path);
    });

    test('base local: browse + corte esconde a biblioteca', () async {
      LocalBase.clearForTest();
      await localBase.remember([naBiblioteca, fora]);
      final local = await localBase.browse(
        const DiscoverFilters(type: 'movie', hideInLibrary: true),
      );
      expect(local, hasLength(2));
      final visible = SimklApi.withoutLibraryItems(local, {
        'movies|1',
        'tmdb|movies|99',
      });
      expect(visible.map((e) => e.title), ['Novo pra mim']);
    });

    test('persistido por perfil', () async {
      SharedPreferences.setMockInitialValues({
        'discover_hide_in_library': true,
        'profile_outro_discover_hide_in_library': false,
      });
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      expect(settings.discoverHideInLibrary, isTrue);
      await settings.loadForProfile('outro');
      expect(settings.discoverHideInLibrary, isFalse);
      settings.setDiscoverHideInLibrary(true);
      await Future<void>.delayed(Duration.zero);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('profile_outro_discover_hide_in_library'), isTrue);
      expect(prefs.getBool('discover_hide_in_library'), isTrue);
      // Exportar/importar leva junto (allowlist).
      expect(
        AppSettings.sanitizeTransferSettings({
          'discover_hide_in_library': true,
        }),
        {'discover_hide_in_library': true},
      );
    });

    testWidgets('Descobrir: grade esconde, badge conta', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SimklApi.libraryKeysNotifier.value = {'movies|1', 'tmdb|movies|99'};
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const DiscoverPage(
            initialFilters: DiscoverFilters(hideInLibrary: true),
            initialItems: [naBiblioteca, fora, viaTmdb],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Novo pra mim'), findsOneWidget);
      expect(find.text('Já tenho'), findsNothing);
      expect(find.text('Já tenho (TMDB)'), findsNothing);
      // Badge de filtros ativos conta o toggle.
      expect(find.text('1'), findsOneWidget);
      expect(find.textContaining('Ocultando minha biblioteca'), findsWidgets);
    });

    testWidgets('painel: toggle + Aplicar esconde e persiste', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SimklApi.libraryKeysNotifier.value = {'movies|1'};
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const DiscoverPage(initialItems: [naBiblioteca, fora]),
        ),
      );
      await tester.pump();
      expect(find.text('Já tenho'), findsOneWidget);

      await tester.tap(find.text('Mais filtros'));
      await tester.pump();
      final toggle = find.byKey(const ValueKey('hide-in-library-toggle'));
      expect(toggle, findsOneWidget);
      expect(
        find.text('Ocultar minha biblioteca'),
        findsOneWidget,
      );
      await tester.tap(toggle);
      await tester.pump();
      // Rascunho: ainda não aplicou.
      await tester.tap(find.text('Aplicar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Já tenho'), findsNothing);
      expect(find.text('Novo pra mim'), findsOneWidget);
      expect(appSettings.discoverHideInLibrary, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('discover_hide_in_library'), isTrue);
      // Deixa a gravação agrupada da base local (2s) terminar,
      // senão o timer fica pendente no fim do teste.
      await tester.pump(const Duration(seconds: 3));
    });
  });
}
