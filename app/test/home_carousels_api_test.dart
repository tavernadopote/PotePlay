// Carrosséis novos da Home (Leandro, 28/12/2026): as 8
// recomendadas das APIs que o app já tem — Lançamentos
// recentes (Simkl), Em cartaz/mais bem avaliados/em
// exibição/doramas (TMDB) e Animes em alta (AniList).
// Em breve e Doramas mais bem avaliados ficaram fora.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

const _newRows = [
  'simkl:recent-releases',
  'tmdb:now-playing',
  'tmdb:top-movies',
  'anilist:trending',
  'tmdb:dorama-trending',
  'tmdb:dorama-airing',
  'tmdb:tv-airing',
  'tmdb:top-tv',
];

MediaItem _item(
  String title, {
  String type = 'tv',
  int? year,
  int? simklId,
  String? tmdbId,
  String? episode,
}) => MediaItem(
  title: title,
  endpointType: type,
  year: year,
  simklId: simklId,
  ids: {'tmdb': ?tmdbId},
  episodeLabel: episode,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmdbKeyNotifier.value = '';
    appSettings.homeRows = [...AppSettings.defaultHomeRows];
    appSettings.hiddenHomeRows = {};
    appSettings.homeRowPins = {'simkl:history': 0, 'simkl:library': 1};
    appSettings.homeAutoExtensionRows = false;
    appSettings.homeSportsFirst = false;
    appSettings.homeRowUsage = {};
    appSettings.watchedTypeUsage = {};
  });

  group('8 carrosséis novos', () {
    test('padrão traz as 8 e cada uma tem título', () {
      for (final row in _newRows) {
        expect(AppSettings.defaultHomeRows, contains(row), reason: row);
        expect(apiHomeRowTitles[row], isNotNull, reason: row);
      }
      expect(apiHomeRowTitles['tmdb:dorama-airing'], 'Doramas em exibição');
      for (final row in removedHomeRows) {
        expect(AppSettings.defaultHomeRows, isNot(contains(row)));
        expect(apiHomeRowTitles[row], isNull, reason: row);
        expect(tmdbRowLabels[row], isNull, reason: row);
      }
    });

    test('sem chave TMDB só entram Simkl/AniList; com chave, todas', () {
      var rows = effectiveHomeRows();
      expect(rows, contains('simkl:recent-releases'));
      expect(rows, contains('anilist:trending'));
      for (final row in _newRows.where((r) => r.startsWith('tmdb:'))) {
        expect(rows, isNot(contains(row)), reason: row);
      }
      tmdbKeyNotifier.value = 'chave';
      rows = effectiveHomeRows();
      for (final row in _newRows) {
        expect(rows, contains(row), reason: row);
      }
      expect(rows[2], 'simkl:recent-releases');
      expect(
        rows.indexOf('tmdb:dorama-airing'),
        lessThan(rows.indexOf('tmdb:dorama-trending')),
      );
      expect(
        rows.indexOf('tmdb:dorama-trending'),
        lessThan(rows.indexOf('tmdb:top-tv')),
      );
    });

    test('ordem salva antiga ganha as novas; oculta não volta', () {
      tmdbKeyNotifier.value = 'chave';
      // Ordem salva antiga, inclusive com as 2 removidas e
      // uma das novas oculta: removida não volta morta,
      // oculta não volta sozinha, o resto entra.
      appSettings.homeRows = [
        'simkl:tv',
        'simkl:movies',
        'tmdb:upcoming',
        'tmdb:dorama-top',
      ];
      appSettings.hiddenHomeRows = {'tmdb:dorama-trending'};
      final rows = effectiveHomeRows();
      for (final row in _newRows) {
        if (row == 'tmdb:dorama-trending') {
          expect(rows, isNot(contains(row)));
        } else {
          expect(rows, contains(row), reason: row);
        }
      }
      for (final row in removedHomeRows) {
        expect(rows, isNot(contains(row)), reason: row);
      }
      expect(rows.take(2), pinnedHomeRows);
    });

    test('parâmetros TMDB: janela, voto mínimo e dorama coreano', () {
      final now = DateTime(2026, 12, 28);
      final cartaz = TmdbApi.homeCatalogParams('tmdb:now-playing', now: now);
      expect(cartaz['primary_release_date.lte'], '2026-12-28');
      expect(cartaz['primary_release_date.gte'], '2026-11-13');
      final top = TmdbApi.homeCatalogParams('tmdb:top-tv', now: now);
      expect(top['sort_by'], 'vote_average.desc');
      expect(top['vote_count.gte'], '500');
      final dorama = TmdbApi.homeCatalogParams('tmdb:dorama-airing', now: now);
      expect(dorama['with_origin_country'], 'KR');
      expect(dorama['with_original_language'], 'ko');
      expect(dorama['air_date.gte'], '2026-12-21');
      expect(dorama['air_date.lte'], '2026-12-28');
      expect(TmdbApi.homeCatalogKind('tmdb:now-playing'), 'movie');
      expect(TmdbApi.homeCatalogKind('tmdb:dorama-airing'), 'tv');
      for (final row in removedHomeRows) {
        expect(
          () => TmdbApi.homeCatalogParams(row, now: now),
          throwsArgumentError,
          reason: row,
        );
      }
      expect(
        () => TmdbApi.homeCatalogParams('tmdb:streaming'),
        throwsArgumentError,
      );
    });

    test('descoberta não repete o Continuar nem a si mesma', () {
      final continuing = [
        _item('Nosso Destino', year: 2023, simklId: 1, tmdbId: '99'),
      ];
      final discovery = [
        _item('Destined With You', year: 2023, tmdbId: '99'),
        _item('Outro Dorama', year: 2024, tmdbId: '100'),
        _item('Outro Dorama', year: 2024, tmdbId: '100'),
      ];
      final out = filterHomeDiscoveryItems(discovery, continuing);
      expect(out.map((i) => i.title), ['Outro Dorama']);
    });

    test('lançamentos recentes: um card por mídia', () {
      final out = dedupeRecentReleaseItems([
        _item('Série', simklId: 7, episode: 'T1:E3'),
        _item('Série', simklId: 7, episode: 'T1:E2'),
        _item('Filme', type: 'movies', simklId: 8),
      ]);
      expect(out.map((i) => i.episodeLabel), ['T1:E3', null]);
    });

    test('afinidade por tipo das fileiras novas', () {
      expect(homeRowAffinityTypes('anilist:trending'), ['anime']);
      expect(homeRowAffinityTypes('tmdb:now-playing'), ['movies']);
      expect(homeRowAffinityTypes('tmdb:dorama-airing'), ['tv']);
    });
  });
}
