// Leva 0.0.53 (Leandro, 18/12/2026 noite): Home estática,
// formato do card pela imagem, streamings + filtros ator/
// serviço, check redundante fora, nota do usuário, recomendações
// mescladas, episódios enriquecidos, carrosséis TMDB e o extra
// de perfis (abertura, centralizado, PIN com teclado próprio).
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

MediaItem _item(
  String title, {
  String type = 'movies',
  int? year,
  double? rating,
  int? simklId,
  String? tmdbId,
  String? localized,
  String? en,
}) => MediaItem(
  title: title,
  endpointType: type,
  year: year,
  rating: rating,
  simklId: simklId,
  ids: {'tmdb': ?tmdbId},
  localizedTitle: localized,
  enTitle: en,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmdbKeyNotifier.value = '';
    appSettings.homeRows = [...AppSettings.defaultHomeRows];
    appSettings.hiddenHomeRows = {};
    appSettings.homeRowPins = {'simkl:history': 0, 'simkl:library': 1};
    appSettings.homeAutoExtensionRows = true;
    appSettings.homeSportsFirst = false;
    appSettings.homeRowUsage = {};
    appSettings.watchedTypeUsage = {};
  });

  group('formato do card pela imagem real', () {
    test('pôster, quadrado/logo e capa horizontal', () {
      expect(classifyCardImage(2 / 3), CardImageFormat.poster);
      expect(classifyCardImage(0.5), CardImageFormat.poster);
      expect(classifyCardImage(1), CardImageFormat.square);
      expect(classifyCardImage(1.3), CardImageFormat.square);
      expect(classifyCardImage(16 / 9), CardImageFormat.horizontal);
      expect(classifyCardImage(null), CardImageFormat.poster);
      expect(classifyCardImage(null, isLive: true), CardImageFormat.square);
    });
  });

  group('filtros ator/serviço', () {
    final items = [
      _item(
        'Filme Novo',
        year: 2024,
        rating: 7,
        localized: 'Filme Novo',
        en: 'New Movie',
      ),
      _item('Série Velha', type: 'tv', year: 2010, rating: 9),
      _item('Filme Velho', year: 2000, rating: 8),
    ];

    test('tipo, lançamento, nota e localizado', () {
      expect(
        applyTitleListFilters(
          items,
          const TitleListFilters(kind: TitleKindFilter.movies),
        ).map((i) => i.title),
        ['Filme Novo', 'Filme Velho'],
      );
      expect(
        applyTitleListFilters(
          items,
          const TitleListFilters(sort: TitleSortFilter.release),
        ).first.title,
        'Filme Novo',
      );
      expect(
        applyTitleListFilters(
          items,
          const TitleListFilters(sort: TitleSortFilter.rating),
        ).first.title,
        'Série Velha',
      );
      expect(
        applyTitleListFilters(
          items,
          const TitleListFilters(localizedOnly: true),
        ).map((i) => i.title),
        ['Filme Novo'],
      );
      expect(hasLocalizedTitle(items[1]), isFalse);
    });
  });

  group('recomendações mescladas', () {
    test('Simkl primeiro, TMDB completa, sem duplicar nem o próprio', () {
      final self = _item('Eu', simklId: 1, tmdbId: '10');
      final merged = mergeRelatedTitles(
        [_item('A', simklId: 2), _item('Eu de novo', simklId: 1)],
        [
          _item('A TMDB', tmdbId: '20'),
          _item('B', tmdbId: '21'),
          _item('B repetido', tmdbId: '21'),
          _item('Eu TMDB', tmdbId: '10'),
        ],
        self,
      );
      // A (Simkl) e A TMDB têm ids de fontes distintas: ambos
      // ficam; duplicata exata e o próprio título saem.
      expect(merged.map((i) => i.title), ['A', 'A TMDB', 'B']);
    });

    test('duplicado Simkl×TMDB vira um card com título localizado', () {
      // Caso Leandro 28/12/2026: carrossel mostrava o nome em
      // inglês do Simkl e só ao abrir localizava. Com a ponte
      // de id, o duplicado TMDB entrega o nome localizado.
      final self = _item('Eu', simklId: 1, tmdbId: '10');
      final merged = mergeRelatedTitles(
        [
          MediaItem(
            title: 'Spice Up Our Love',
            endpointType: 'tv',
            year: 2024,
            simklId: 2,
            ids: const {'tmdb': '20'},
            usersPercent: '24%',
          ),
        ],
        [
          MediaItem(
            title: 'Amor Apimentado',
            endpointType: 'tv',
            year: 2024,
            ids: const {'tmdb': '20'},
            localizedTitle: 'Amor Apimentado',
            localizedTitleLanguage: 'pt-BR',
          ),
        ],
        self,
      );
      expect(merged, hasLength(1));
      expect(merged.single.simklId, 2);
      expect(merged.single.usersPercent, '24%');
      expect(merged.single.localizedTitle, 'Amor Apimentado');
      final oldLang = appSettings.titleLangMoviesSeries;
      appSettings.titleLangMoviesSeries = 'pt';
      addTearDown(() => appSettings.titleLangMoviesSeries = oldLang);
      expect(displayTitleOf(merged.single), 'Amor Apimentado');
    });
  });

  group('carrosséis TMDB na Home', () {
    test('streamings entra só com chave e sai ocultando', () {
      expect(effectiveHomeRows(), isNot(contains('tmdb:streaming')));
      tmdbKeyNotifier.value = 'chave';
      expect(effectiveHomeRows(), contains('tmdb:streaming'));
      appSettings.hiddenHomeRows = {'tmdb:streaming'};
      expect(effectiveHomeRows(), isNot(contains('tmdb:streaming')));
    });

    test('populares TMDB são opt-in e conceito dedupa extensão', () {
      tmdbKeyNotifier.value = 'chave';
      expect(effectiveHomeRows(), isNot(contains('tmdb:popular-movies')));
      appSettings.homeRows = [
        ...AppSettings.defaultHomeRows,
        'tmdb:popular-movies',
      ];
      final rows = effectiveHomeRows();
      expect(rows, contains('tmdb:popular-movies'));
      expect(tmdbRowLabels['tmdb:popular-movies'], contains('TMDB'));
      expect(tmdbRowConcepts['tmdb:popular-movies'], 'trending:movies');
    });
  });

  group('perfis', () {
    testWidgets('cards centralizados e PIN com teclado próprio', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await profileStore.load();
      await tester.pumpWidget(const MaterialApp(home: ProfilesPage()));
      await tester.pumpAndSettle();
      expect(find.text('Quem vai assistir?'), findsWidgets);
      final center = tester.getCenter(find.text('Novo usuário'));
      expect(center.dx, closeTo(960, 220));
      // PIN: diálogo sem campo de texto, teclas 0-9 na tela.
      final profile = Profile(
        id: 'teste',
        name: 'Teste',
        pinHash: Profile.hashPin('teste', '1234'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showDialog<bool>(
                    context: context,
                    builder: (_) => PinDialog(profile: profile),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      for (final d in ['0', '1', '5', '9']) {
        expect(find.text(d), findsOneWidget);
      }
      for (final d in ['1', '2', '3', '4']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();
      expect(find.text('PIN do perfil'), findsNothing);
    });

    test('opção de abrir perfis ao iniciar persiste', () async {
      await setProfilesOnStartup(true);
      expect(profilesOnStartupNotifier.value, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('profiles_on_startup'), isTrue);
      await setProfilesOnStartup(false);
    });
  });

  group('relevância treinada pelo que assiste', () {
    test('assistir anime sobe fileira de anime sem abrir por ela', () {
      for (var i = 0; i < 12; i++) {
        appSettings.recordWatchedType('anime');
      }
      expect(homeRowAffinityTypes('simkl:anime'), ['anime']);
      expect(homeRowAffinityTypes('simkl:calendar'), ['anime']);
      expect(
        homeRowDynamicRelevance('simkl:anime'),
        greaterThan(homeRowDynamicRelevance('simkl:movies')),
      );
      final rows = effectiveHomeRows();
      expect(
        rows.indexOf('simkl:anime'),
        lessThan(rows.indexOf('simkl:movies')),
      );
      // Fixadas continuam no topo.
      expect(rows.take(2), pinnedHomeRows);
    });

    test('tipo da mídia assistida', () {
      expect(watchedTypeOfItem(_item('A', type: 'anime')), 'anime');
      expect(watchedTypeOfItem(_item('F')), 'movies');
      expect(watchedTypeOfItem(_item('S', type: 'tv')), 'tv');
    });
  });

  group('página do serviço', () {
    testWidgets('sem chave explica o limite do TMDB', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ProviderPage(
            provider: WatchProviderInfo(
              name: 'Netflix',
              kind: 'flatrate',
              providerId: 8,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('precisa da sua chave'), findsOneWidget);
      // 0.0.58: filtros atrás do botão Filtros (pop-up).
      await tester.tap(find.byKey(const ValueKey('content-page-filters')));
      await tester.pumpAndSettle();
      expect(find.text('Filmes'), findsOneWidget);
      expect(find.text('Localizado'), findsOneWidget);
    });
  });
}
