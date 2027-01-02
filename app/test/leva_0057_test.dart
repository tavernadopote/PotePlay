// Leva 0.0.57 (Leandro, 19/12/2026): chave TMDB enxuta e
// compartilhável, selos na capa, histórico de pesquisa, busca
// na Minha Lista, organizar separado de filtrar, episódios de
// TMDB/extensão, clique sem extensão + nota compacta,
// compartilhar por perfil, primeira abertura em perfis e
// criar usuário flutuante com Simkl.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

InstalledAddon _addon({String? owner, bool shared = true}) => InstalledAddon(
  manifestUrl: 'https://ext.exemplo/manifest.json',
  manifest: const AddonManifest(
    id: 'ext.teste',
    name: 'ExtTeste',
    types: ['movie', 'series'],
    resources: [AddonResource(name: 'stream')],
  ),
  ownerProfileId: owner,
  shared: shared,
);

MediaItem _item(
  String title, {
  int? year,
  double? rating,
  DateTime? released,
  String type = 'movies',
  int? simklId,
}) => MediaItem(
  title: title,
  year: year,
  rating: rating,
  released: released,
  endpointType: type,
  simklId: simklId,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    addonStore.addons.clear();
    addonStore.setActiveProfile('padrao');
    appSettings.showLibraryBadge = true;
    appSettings.showSourceBadge = true;
    appSettings.showReleaseBadge = true;
    tmdbKeyNotifier.value = '';
  });

  group('compartilhar extensão por perfil', () {
    test('só minha não aparece pra outro; compartilhada aparece', () {
      final mine = _addon(owner: 'p1', shared: false);
      expect(mine.visibleFor('p1'), isTrue);
      expect(mine.visibleFor('p2'), isFalse);
      final shared = _addon(owner: 'p1');
      expect(shared.visibleFor('p2'), isTrue);
      // Legado sem dono: de todos (nada some no upgrade).
      expect(_addon().visibleFor('p2'), isTrue);
    });

    test('quem recebe e remove, remove só pra si', () async {
      final addon = _addon(owner: 'p1');
      addonStore.addons.add(addon);
      addonStore.setActiveProfile('p2');
      await addonStore.remove(addon);
      expect(addonStore.addons, contains(addon));
      expect(addon.visibleFor('p2'), isFalse);
      expect(addon.visibleFor('p1'), isTrue);
      expect(addonStore.visible, isEmpty);
      // Dono remove de verdade.
      addonStore.setActiveProfile('p1');
      await addonStore.remove(addon);
      expect(addonStore.addons, isEmpty);
    });

    test('JSON antigo sem dono/compartilhamento continua válido', () {
      final addon = InstalledAddon.fromJson({
        'manifestUrl': 'https://ext.exemplo/manifest.json',
        'manifest': {
          'id': 'ext.teste',
          'name': 'ExtTeste',
          'types': ['series'],
          'resources': ['stream'],
        },
        'enabled': true,
      });
      expect(addon.ownerProfileId, isNull);
      expect(addon.shared, isTrue);
      expect(addon.visibleFor('qualquer'), isTrue);
    });
  });

  group('chave TMDB compartilhável', () {
    test('dono compartilha, receptor apaga só pra si', () async {
      SharedPreferences.setMockInitialValues({});
      await profileStore.load();
      await tmdbKeySharing.save('token-secreto', share: true);
      expect(tmdbKeyNotifier.value, 'token-secreto');
      // Outro perfil enxerga a compartilhada.
      profileStore.activeId = 'outro';
      await tmdbKeySharing.reload();
      expect(tmdbKeyNotifier.value, 'token-secreto');
      final deleted = await tmdbKeySharing.deleteForActive();
      expect(deleted, isFalse);
      expect(tmdbKeyNotifier.value, '');
      // Dono continua com ela.
      profileStore.activeId = 'padrao';
      await tmdbKeySharing.reload();
      expect(tmdbKeyNotifier.value, 'token-secreto');
      // Dono apaga de verdade.
      expect(await tmdbKeySharing.deleteForActive(), isTrue);
      await tmdbKeySharing.reload();
      expect(tmdbKeySharing.hasStoredKey, isFalse);
    });

    test('só minha não vaza pra outro perfil', () async {
      SharedPreferences.setMockInitialValues({});
      profileStore.activeId = 'padrao';
      await tmdbKeySharing.save('token-secreto', share: false);
      profileStore.activeId = 'outro';
      await tmdbKeySharing.reload();
      expect(tmdbKeyNotifier.value, '');
      profileStore.activeId = 'padrao';
      await tmdbKeySharing.reload();
      expect(tmdbKeyNotifier.value, 'token-secreto');
    });
  });

  group('selo de lançamento', () {
    final now = DateTime(2026, 12, 19);
    test('filme salvo que acabou de lançar', () {
      final item = _item('Novo', released: DateTime(2026, 12, 18));
      expect(releaseBadgeLabel(item, inLibrary: true, now: now), 'Lançamento');
      expect(releaseBadgeLabel(item, inLibrary: false, now: now), isNull);
    });
    test('episódio novo e estreia de série', () {
      final ep = MediaItem(
        title: 'Série',
        endpointType: 'tv',
        status: 'watching',
        releaseStatus: 'airing',
        firstAired: DateTime(2020),
        lastAired: DateTime(2026, 12, 17),
      );
      expect(releaseBadgeLabel(ep, inLibrary: true, now: now), 'Episódio novo');
      final estreia = MediaItem(
        title: 'Estreia',
        endpointType: 'anime',
        firstAired: DateTime(2026, 12, 19),
        lastAired: DateTime(2026, 12, 19),
      );
      expect(
        releaseBadgeLabel(estreia, inLibrary: true, now: now),
        'Lançamento',
      );
      final velho = _item('Velho', released: DateTime(2026, 10, 1));
      expect(releaseBadgeLabel(velho, inLibrary: true, now: now), isNull);
    });
  });

  group('histórico e busca da lista', () {
    test('histórico: nova primeiro, sem repetir, teto 12', () {
      var h = addSearchHistory(const [], 'jojo');
      h = addSearchHistory(h, 'house');
      h = addSearchHistory(h, 'JoJo');
      expect(h, ['JoJo', 'house']);
      for (var i = 0; i < 20; i++) {
        h = addSearchHistory(h, 'busca $i');
      }
      expect(h.length, 12);
    });
    test('busca na lista ignora acento e acha alternativo', () {
      final item = MediaItem(
        title: 'Das Nove às Seis',
        enTitle: 'Nine to Six',
        endpointType: 'movies',
      );
      expect(librarySearchMatches(item, 'nove as'), isTrue);
      expect(librarySearchMatches(item, 'nine'), isTrue);
      expect(librarySearchMatches(item, 'jojo'), isFalse);
    });
  });

  group('organizar separado de filtrar', () {
    final items = [
      _item('Meio', year: 2010, rating: 7),
      _item('Novo', year: 2024, rating: 6),
      _item('Antigo bom', year: 1990, rating: 9),
    ];
    test('recentes, antigos e nota', () {
      expect(organizeItems(items, 'release-date').first.title, 'Novo');
      expect(
        organizeItems(items, 'release-date-asc').first.title,
        'Antigo bom',
      );
      expect(organizeItems(items, 'rank').first.title, 'Antigo bom');
    });
    test('popularidade mantém ordem da fonte', () {
      expect(organizeItems(items, 'popular-this-month'), items);
    });
  });

  group('episódios TMDB e extensão', () {
    test('temporadas TMDB sem especiais quando há normais', () {
      expect(
        TmdbApi.parseSeasonNumbers({
          'seasons': [
            {'season_number': 0},
            {'season_number': 2},
            {'season_number': 1},
          ],
        }),
        [1, 2],
      );
    });
    test('conversão TMDB preserva temporada/número/foto', () {
      final ep = episodeItemOfTmdb(
        const TmdbEpisodeInfo(
          season: 2,
          episode: 5,
          name: 'Capítulo',
          stillPath: '/x.jpg',
        ),
      );
      expect(ep.key, '2:5');
      expect(ep.imgUrl, contains('image.tmdb.org'));
    });
    test('videos da extensão viram episódios com id de fonte', () {
      final eps = episodesFromMeta({
        'videos': [
          {
            'id': 'tt123:1:2',
            'season': 1,
            'episode': 2,
            'title': 'Dois',
            'released': '2020-01-02T00:00:00.000Z',
            'thumbnail': 'https://img.exemplo/2.jpg',
          },
          {'id': 'tt123:1:1', 'season': 1, 'episode': 1, 'title': 'Um'},
          {'id': 'tt123:0:1', 'season': 0, 'episode': 1, 'title': 'Especial'},
        ],
      });
      expect(eps.map((e) => e.key), ['0:1', '1:1', '1:2']);
      expect(eps.last.sourceId, 'tt123:1:2');
      expect(eps.first.isSpecial, isTrue);
      final item = MediaItem(
        title: 'Série',
        endpointType: 'tv',
        sourceType: 'series',
        sourceId: 'tt123',
      );
      expect(streamIdCandidates(item, eps.last).first, 'tt123:1:2');
    });
  });

  test('nome do usuário Simkl em formatos variados', () {
    expect(
      SimklApi.parseUserDisplayName({
        'user': {'name': 'Leandro'},
      }),
      'Leandro',
    );
    expect(SimklApi.parseUserDisplayName({'username': 'leo'}), 'leo');
    expect(SimklApi.parseUserDisplayName({'outro': 1}), isNull);
  });

  testWidgets('criar usuário é janela flutuante compacta com Simkl', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showCreateProfileDialog(context),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    // 0.0.58: sem linha de título, o botão diz o que é.
    expect(find.text('Novo usuário'), findsNothing);
    expect(find.text('Conectar Simkl já na criação'), findsOneWidget);
    expect(find.text('Criar usuário'), findsOneWidget);
    // Janela, não tela inteira.
    expect(
      find.byWidgetPredicate((w) => w is SizedBox && w.width == 400),
      findsWidgets,
    );
  });

  testWidgets('escolha de usuário mostra criar novo visível', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    profileStore.profiles = const [Profile(id: 'padrao', name: 'Principal')];
    profileStore.activeId = 'padrao';
    await tester.pumpWidget(const MaterialApp(home: ProfilesPage()));
    await tester.pump();
    expect(find.text('Quem vai assistir?'), findsWidgets);
    expect(find.text('Novo usuário'), findsOneWidget);
  });

  testWidgets('Detalhe: estrelinha compacta, sem botão Dar nota', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: DetailPage(item: _item('Filme', year: 2024, simklId: 1)),
      ),
    );
    await tester.pump();
    // Rastreio virou popup (0.2.3): a estrelinha mora nele.
    expect(find.byKey(const ValueKey('detail-rating-star')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('detail-pc-action-list')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('detail-rating-star')), findsOneWidget);
    expect(find.text('Dar nota'), findsNothing);
    // Drena timers de rede/cache do Detalhe.
    await tester.pump(const Duration(seconds: 30));
  });
}
