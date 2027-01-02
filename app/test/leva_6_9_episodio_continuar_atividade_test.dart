// Itens 6–9 da fila (01/01/2027): selo Episódio novo só
// lançado + não assistido + série ainda lançando; Buscar
// por (Pessoas/Estúdios/Coleções/Streaming/Listas) sem
// quebrar Todos/Filmes/Séries/Anime; Continuar pela
// última atualização real; Atividade com dado simples,
// sem fingir distinguir assistido de marcado.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final now = DateTime(2027, 1, 1, 20);

  MediaItem series({
    String? status = 'watching',
    String? releaseStatus = 'airing',
    DateTime? lastAired,
    DateTime? lastWatchedAt,
    int? watched,
    int? total,
    int? unaired,
    bool? next,
  }) => MediaItem(
    title: 'Série',
    endpointType: 'tv',
    status: status,
    releaseStatus: releaseStatus,
    firstAired: DateTime(2020),
    lastAired: lastAired ?? DateTime(2026, 12, 30),
    lastWatchedAt: lastWatchedAt,
    watchedEpisodeCount: watched,
    epCount: total,
    unairedEpisodeCount: unaired,
    hasNextEpisode: next,
  );

  group('(6) selo Episódio novo', () {
    test('lançado + não assistido + ainda lançando ganha selo', () {
      expect(
        releaseBadgeLabel(series(), inLibrary: true, now: now),
        'Episódio novo',
      );
      // Sem estado da obra, mas com próximo esperando e
      // episódio por lançar: evidência de que ainda lança.
      expect(
        hasNewEpisodeBadge(
          series(releaseStatus: null, next: true, unaired: 3),
          now: now,
        ),
        isTrue,
      );
    });

    test('série antiga completa/encerrada nunca ganha selo', () {
      for (final state in ['ended', 'finished', 'cancelled']) {
        expect(
          releaseBadgeLabel(
            series(releaseStatus: state),
            inLibrary: true,
            now: now,
          ),
          isNull,
          reason: state,
        );
      }
      // Sem nenhuma evidência de ainda lançar: sem selo.
      expect(
        hasNewEpisodeBadge(series(releaseStatus: null), now: now),
        isFalse,
      );
      // Status pessoal não vira estado da obra.
      expect(normalizedReleaseStatus(series(releaseStatus: null)), isNull);
    });

    test('já assistido/em dia/futuro/velho não ganha selo', () {
      expect(
        hasNewEpisodeBadge(
          series(lastWatchedAt: DateTime(2026, 12, 31)),
          now: now,
        ),
        isFalse,
        reason: 'assistiu depois que saiu',
      );
      expect(
        hasNewEpisodeBadge(series(next: false), now: now),
        isFalse,
        reason: 'em dia, sem próximo esperando',
      );
      expect(
        hasNewEpisodeBadge(
          series(watched: 10, total: 12, unaired: 2),
          now: now,
        ),
        isFalse,
        reason: 'assistiu tudo que já saiu',
      );
      expect(
        hasNewEpisodeBadge(series(lastAired: DateTime(2027, 1, 5)), now: now),
        isFalse,
        reason: 'ainda não lançou',
      );
      expect(
        hasNewEpisodeBadge(series(lastAired: DateTime(2026, 11, 1)), now: now),
        isFalse,
        reason: 'lançamento velho',
      );
      expect(
        hasNewEpisodeBadge(series(status: 'completed'), now: now),
        isFalse,
      );
      expect(releaseBadgeLabel(series(), inLibrary: false, now: now), isNull);
    });

    test('bucket Simkl separa estado da obra do pessoal', () {
      final out = SimklApi.parseLibraryBucket({
        'shows': [
          {
            'status': 'watching',
            'added_at': '2026-12-20T10:00:00Z',
            'last_watched_at': '2026-12-28T10:00:00Z',
            'show': {
              'title': 'Andando',
              'ids': {'simkl': 1},
              'status': 'airing',
              'last_aired': '2026-12-30T21:00:00Z',
            },
          },
        ],
      }, 'tv');
      final item = out.single.$2;
      expect(item.status, 'watching');
      expect(item.releaseStatus, 'airing');
      expect(item.libraryAt, DateTime.parse('2026-12-28T10:00:00Z'));
      expect(hasNewEpisodeBadge(item, now: now), isTrue);
      // Cache preserva o estado da obra.
      expect(
        MediaItem.fromCacheJson(item.toCacheJson()).releaseStatus,
        'airing',
      );
    });
  });

  group('(8) Continuar: última atualização real', () {
    test('filme completo sai; série só com episódio lançado', () {
      const movie = MediaItem(
        title: 'Filme',
        endpointType: 'movies',
        status: 'watching',
      );
      expect(
        belongsInContinueWatching(
          movie,
          hasResumableProgress: false,
          completedPlayback: true,
        ),
        isFalse,
      );
      expect(
        belongsInContinueWatching(movie, hasResumableProgress: true),
        isTrue,
      );
      // Nada lançado ainda (total = não lançados): fora,
      // mesmo sem ter assistido nenhum.
      expect(
        belongsInContinueWatching(
          series(watched: 0, total: 12, unaired: 12),
          hasResumableProgress: false,
        ),
        isFalse,
      );
      // Sem próximo esperando, mesmo sem contagem: fora.
      expect(
        belongsInContinueWatching(
          series(next: false),
          hasResumableProgress: false,
        ),
        isFalse,
      );
      // Episódio lançado esperando: dentro.
      expect(
        belongsInContinueWatching(
          series(watched: 3, total: 12, unaired: 2, next: true),
          hasResumableProgress: false,
        ),
        isTrue,
      );
    });

    test('added_at/libraryAt conta como atualização', () {
      final added = MediaItem(
        title: 'Adicionado hoje',
        endpointType: 'tv',
        status: 'watching',
        libraryAt: DateTime(2027, 1, 1, 10),
      );
      expect(
        continueWatchingActivityAt(added, now: now),
        DateTime(2027, 1, 1, 10),
      );
      // Lançamento de obra encerrada/em dia não destaca.
      final ended = series(
        releaseStatus: 'ended',
        lastWatchedAt: DateTime(2026, 12, 20),
        lastAired: DateTime(2026, 12, 31),
      );
      expect(
        continueWatchingActivityAt(ended, now: now),
        DateTime(2026, 12, 20),
      );
      final caughtUp = series(
        next: false,
        lastWatchedAt: DateTime(2026, 12, 20),
        lastAired: DateTime(2026, 12, 31),
      );
      expect(
        continueWatchingActivityAt(caughtUp, now: now),
        DateTime(2026, 12, 20),
      );
    });

    test('AniList: updatedAt/createdAt da entrada', () {
      final entry = AniListEntry.fromJson({
        'status': 'CURRENT',
        'progress': 4,
        'updatedAt': 1767225600, // 2026-01-01T00:00:00Z
        'createdAt': 1767139200,
      });
      expect(entry.libraryAt, entry.updatedAt);
      expect(entry.progress, 4);

      final lists = AniListApi.parseUserLists({
        'MediaListCollection': {
          'lists': [
            {
              'name': 'Watching',
              'isCustomList': false,
              'entries': [
                {
                  'status': 'CURRENT',
                  'progress': 2,
                  'updatedAt': 1767139200,
                  'createdAt': 1767139200,
                  'media': {
                    'id': 1,
                    'type': 'ANIME',
                    'format': 'TV',
                    'status': 'RELEASING',
                    'episodes': 12,
                    'title': {'romaji': 'Velho'},
                  },
                },
                {
                  'status': 'CURRENT',
                  'progress': 5,
                  'updatedAt': 1767225600,
                  'createdAt': 1767052800,
                  'media': {
                    'id': 2,
                    'type': 'ANIME',
                    'format': 'TV',
                    'status': 'RELEASING',
                    'episodes': 12,
                    'title': {'romaji': 'Mexido agora'},
                  },
                },
              ],
            },
          ],
        },
      });
      final items = lists.single.items;
      // Última atualização primeiro; status pessoal e
      // progresso lidos; estado da obra preservado.
      expect(items.map((i) => i.title), ['Mexido agora', 'Velho']);
      expect(items.first.status, 'watching');
      expect(items.first.releaseStatus, 'releasing');
      expect(items.first.watchedEpisodeCount, 5);
      expect(items.first.libraryAt, isNotNull);
    });
  });

  group('(9) Atividade: dado simples, sem fingir', () {
    test('rótulos neutros: episódio/filme/atualização', () {
      const item = MediaItem(title: 'X', endpointType: 'tv');
      String label(String key) =>
          WatchHistoryEntry(item: item, episodeKey: key, at: now).episodeLabel;
      expect(label('2:5'), 'Temporada 2 · Episódio 5');
      expect(label('filme'), 'Filme');
      expect(label(''), 'Atualização registrada');
    });

    test('agrupa por mídia, recente primeiro, mesmo fora de ordem', () {
      const a = MediaItem(title: 'A', endpointType: 'tv', simklId: 1);
      const b = MediaItem(title: 'B', endpointType: 'movies', simklId: 2);
      final groups = groupWatchHistory([
        WatchHistoryEntry(
          item: a,
          episodeKey: '1:1',
          at: DateTime(2026, 12, 30),
        ),
        WatchHistoryEntry(
          item: b,
          episodeKey: 'filme',
          at: DateTime(2026, 12, 31),
        ),
        WatchHistoryEntry(item: a, episodeKey: '1:2', at: DateTime(2027, 1, 1)),
      ]);
      expect(groups.map((g) => g.item.title), ['A', 'B']);
      expect(groups.first.entries.map((e) => e.episodeKey), ['1:2', '1:1']);
    });

    testWidgets('card diz o que mudou e quando, com dia', (tester) async {
      const serie = MediaItem(title: 'Série A', endpointType: 'tv', simklId: 1);
      await tester.pumpWidget(
        MaterialApp(
          home: HistoryPage(
            initialEntries: [
              WatchHistoryEntry(
                item: serie,
                episodeKey: '1:3',
                at: DateTime.now(),
              ),
              WatchHistoryEntry(
                item: serie,
                episodeKey: '1:2',
                at: DateTime.now().subtract(const Duration(hours: 1)),
              ),
            ],
            initialRecent: const [],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Hoje'), findsOneWidget);
      expect(
        find.textContaining('Último: Temporada 1 · Episódio 3 · hoje'),
        findsOneWidget,
      );
      expect(find.textContaining('2 registros'), findsOneWidget);
      expect(find.textContaining('assistido'), findsNothing);
    });
  });

  group('(7) Botão Outros/Outras opções', () {
    testWidgets('abre as cinco, botão toma o nome, Todos reseta', (
      tester,
    ) async {
      appSettings.layout = LayoutMode.auto;
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: DiscoverPage(initialItems: [])),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Títulos: Todos/Filmes/Séries/Anime + botão.
      for (final label in ['Todos', 'Filmes', 'Séries', 'Anime']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('Outras opções'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('other-search-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // As cinco opções, sempre visíveis (TMDB sem chave
      // desabilita Pessoas/Estúdios/Coleções).
      for (final label in [
        'Pessoas',
        'Estúdios',
        'Coleções',
        'Streaming',
        'Listas',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }

      await tester.tap(find.text('Listas'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Botão tomou o nome da opção; Todos continua
      // visível pra resetar; Filmes/Séries/Anime somem.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('other-search-button')),
          matching: find.text('Listas'),
        ),
        findsOneWidget,
      );
      expect(find.text('Outras opções'), findsNothing);
      expect(find.text('Todos'), findsOneWidget);
      expect(find.text('Filmes'), findsNothing);

      await tester.tap(find.text('Todos'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Reset: botão volta a Outras opções e o escopo de
      // títulos (Todos/Filmes/Séries/Anime) volta junto.
      expect(find.text('Outras opções'), findsOneWidget);
      for (final label in ['Todos', 'Filmes', 'Séries', 'Anime']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
    });

    testWidgets('estreito: botão chama Outros', (tester) async {
      appSettings.layout = LayoutMode.phone;
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: DiscoverPage(initialItems: [])),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Outros'), findsOneWidget);
      expect(find.text('Outras opções'), findsNothing);
    });

    testWidgets('painel: Buscar por com Títulos e outras buscas', (
      tester,
    ) async {
      appSettings.layout = LayoutMode.auto;
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: DiscoverPage(initialItems: [])),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byTooltip('Mais filtros'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Buscar por'), findsOneWidget);
      expect(find.text('Títulos'), findsOneWidget);
      // Sem chave TMDB: Streaming/Listas ficam, modos TMDB não.
      expect(find.text('Streaming'), findsOneWidget);
      expect(find.text('Listas'), findsOneWidget);
      expect(find.text('Outras buscas'), findsNothing);
      expect(find.text('Escopo de busca'), findsNothing);
    });
  });
}
