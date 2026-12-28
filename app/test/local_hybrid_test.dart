// Base local, híbrido TMDB/Simkl, portão activities e contador
// de cota (leva pós-0.0.37, sem fechar versão).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/main.dart'
    show
        TmdbFeatures,
        displayTitleOf,
        enrichLocalizedTitles,
        localizeMediaTitlesDeduped,
        localizeRelatedTitles,
        mediaItemOfTmdbTitle,
        overviewLangNotifier,
        tmdbFeaturesNotifier,
        tmdbKeyNotifier;
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

http.Response _json(
  Object body, [
  int status = 200,
  Map<String, String> headers = const {},
]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: headers,
);

MediaItem _item(
  String title, {
  int? simklId,
  String endpointType = 'movies',
  int? year,
  List<String> genres = const [],
  double? rating,
  Map<String, String> ids = const {},
  String? country,
  String? originalLanguage,
  String? animeType,
  String? network,
  int? rank,
}) => MediaItem(
  title: title,
  simklId: simklId,
  endpointType: endpointType,
  year: year,
  genres: genres,
  rating: rating,
  ids: ids,
  country: country,
  originalLanguage: originalLanguage,
  animeType: animeType,
  network: network,
  rank: rank,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SimklApi.clearCachesForTest();
    LocalBase.clearForTest();
  });
  tearDown(LocalBase.clearForTest);

  test(
    'base fora da RAM: remember enfileira sem carregar e entra na busca',
    () async {
      LocalBase.unloadForTest();
      await localBase.remember([
        _item('Voltou do Player', simklId: 99, year: 2026),
      ]);
      // Não carregou a base inteira só pra guardar um item:
      // era o congelamento ao sair do player (26/12/2026).
      expect(localBase.loaded, isFalse);
      expect(localBase.size, 0);
      final found = await localBase.search('voltou player', 'movie');
      expect(found.map((e) => e.title), ['Voltou do Player']);
      expect(localBase.loaded, isTrue);
    },
  );

  test('base local: busca sem acento e browse com filtros', () async {
    await localBase.remember([
      _item(
        'Ação em Lisboa',
        simklId: 1,
        year: 2024,
        genres: ['Action'],
        rating: 8,
      ),
      _item(
        'Drama Calmo',
        simklId: 2,
        year: 2020,
        genres: ['Drama'],
        rating: 9,
      ),
      _item(
        'Anime X',
        simklId: 3,
        endpointType: 'anime',
        year: 2024,
        genres: ['Action'],
      ),
    ]);
    final found = await localBase.search('acao lisboa', 'movie');
    expect(found.map((e) => e.title), ['Ação em Lisboa']);
    final browse = await localBase.browse(
      const DiscoverFilters(type: 'movie', genre: 'action', year: 2024),
    );
    expect(browse.map((e) => e.title), ['Ação em Lisboa']);
  });

  test(
    'base local: browse respeita país, formato, emissora e década',
    () async {
      await localBase.remember([
        _item(
          'Série JP',
          simklId: 11,
          endpointType: 'tv',
          year: 2021,
          country: 'JP',
          network: 'Netflix',
        ),
        _item(
          'Série Japão nome',
          simklId: 12,
          endpointType: 'tv',
          year: 2015,
          country: 'Japan',
        ),
        _item(
          'Série idioma ja',
          simklId: 13,
          endpointType: 'tv',
          year: 2019,
          originalLanguage: 'ja',
        ),
        _item(
          'Série US',
          simklId: 14,
          endpointType: 'tv',
          year: 2021,
          country: 'US',
          network: 'HBO',
        ),
        _item('Série sem país', simklId: 15, endpointType: 'tv', year: 2021),
        _item(
          'Anime OVA',
          simklId: 16,
          endpointType: 'anime',
          year: 2020,
          animeType: 'ova',
        ),
        _item(
          'Anime TV',
          simklId: 17,
          endpointType: 'anime',
          year: 2020,
          animeType: 'tv',
        ),
      ]);
      // O bug do Leandro: Séries + Japão com a cota estourada
      // devolvia tudo. País conhecido casa; desconhecido não passa.
      final jp = await localBase.browse(
        const DiscoverFilters(type: 'tv', country: 'jp', sort: 'release-date'),
      );
      expect(jp.map((e) => e.title), [
        'Série JP',
        'Série idioma ja',
        'Série Japão nome',
      ]);
      final netflix = await localBase.browse(
        const DiscoverFilters(type: 'tv', network: 'netflix'),
      );
      expect(netflix.map((e) => e.title), ['Série JP']);
      final decade = await localBase.browse(
        const DiscoverFilters(type: 'tv', year: 2010, yearIsDecade: true),
      );
      expect(
        decade.map((e) => e.title),
        containsAll(['Série Japão nome', 'Série idioma ja']),
      );
      expect(decade.map((e) => e.title), isNot(contains('Série JP')));
      final ova = await localBase.browse(
        const DiscoverFilters(type: 'anime', animeType: 'ovas'),
      );
      expect(ova.map((e) => e.title), ['Anime OVA']);
    },
  );

  test('base local: merge enriquece sem duplicar', () async {
    await localBase.remember([
      _item('Filme', simklId: 7, ids: {'tmdb': '70'}),
    ]);
    await localBase.remember([
      MediaItem(
        title: 'Filme',
        endpointType: 'movies',
        overview: 'Sinopse completa',
        ids: {'tmdb': '70'},
      ),
    ]);
    expect(localBase.size, 1);
    final found = await localBase.search('filme', 'movie');
    expect(found.single.simklId, 7);
    expect(found.single.overview, 'Sinopse completa');
  });

  test('TMDB: searchTitles parseia gênero, ano e capa externa', () async {
    final tmdb = TmdbApi(
      'chave',
      client: MockClient((req) async {
        expect(req.url.path, contains('/search/movie'));
        return _json({
          'page': 1,
          'total_pages': 3,
          'results': [
            {
              'id': 42,
              'title': 'Filme TMDB',
              'release_date': '2023-05-01',
              'genre_ids': [28, 878],
              'poster_path': '/p.jpg',
              'backdrop_path': '/b.jpg',
              'vote_average': 7.5,
              'overview': 'Texto',
              'original_language': 'ja',
              'origin_country': ['JP'],
            },
          ],
        });
      }),
    );
    final r = await tmdb.searchTitles('movie', 'filme');
    expect(r.totalPages, 3);
    final item = mediaItemOfTmdbTitle(r.titles.single);
    expect(item.tmdbId, '42');
    expect(item.simklId, isNull);
    expect(item.year, 2023);
    expect(item.genres, ['Action', 'Science Fiction']);
    expect(item.country, 'jp');
    expect(item.externalPosterUrl, contains('/p.jpg'));
  });

  test('merge TMDB→anime Simkl adota tipo anime (marcação segura)', () {
    final tmdbItem = _item('Anime Y', endpointType: 'tv', ids: {'tmdb': '99'});
    final resolved = _item('Anime Y', simklId: 5, endpointType: 'anime');
    final merged = tmdbItem.mergedWith(resolved);
    expect(merged.endpointType, 'anime');
    expect(merged.simklId, 5);
  });

  Future<SimklApi> loggedApi(
    Future<http.Response> Function(http.Request) handler,
  ) async {
    SharedPreferences.setMockInitialValues({
      'simkl_access_token': 'simkl_at_teste',
      'simkl_refresh_token': 'simkl_rt_teste',
      'simkl_token_expires_at': DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch,
    });
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    return SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient(handler),
    );
  }

  Map<String, dynamic> activities(String all, {String? removed}) => {
    'all': all,
    'movies': {'completed': all, 'removed_from_list': ?removed},
    'tv_shows': {},
    'anime': {},
  };

  Map<String, dynamic> allItems(List<int> movieIds) => {
    'movies': [
      for (final id in movieIds)
        {
          'status': 'completed',
          'last_watched_at': '2026-12-14T10:00:00Z',
          'movie': {
            'title': 'Filme $id',
            'ids': {'simkl': id},
          },
        },
    ],
    'shows': [],
    'anime': [],
  };

  test('activities sem mudança: force custa só o portão; '
      'contador de cota lê headers e persiste', () async {
    final paths = <String>[];
    final api = await loggedApi((req) async {
      paths.add(req.url.path);
      if (req.url.path == '/sync/activities') {
        return _json(activities('2026-12-14T10:00:00Z'), 200, {
          'x-ratelimit-remaining': '431',
          'x-ratelimit-limit': '500',
        });
      }
      return _json(allItems([11]));
    });
    await api.library('completed', 'movies');
    expect(paths, ['/sync/activities', '/sync/all-items']);
    expect(SimklApi.rateLimitRemaining, 431);
    expect(SimklApi.rateLimitLimit, 500);
    // Refresh explícito com nada mexido: 1 chamada (o portão).
    await api.library('completed', 'movies', force: true);
    expect(paths, ['/sync/activities', '/sync/all-items', '/sync/activities']);
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    // Persistido na chave do escopo (perfil+conta), não global.
    final quotaKeys = prefs
        .getKeys()
        .where((k) => k.startsWith('simkl_quota_') && k.endsWith('_remaining'))
        .toList();
    expect(quotaKeys, hasLength(1));
    expect(prefs.getInt(quotaKeys.single), 431);
  });

  test('remoção: removed_from_list dispara ids-only e some da cópia', () async {
    final paths = <String>[];
    var round = 0;
    final api = await loggedApi((req) async {
      paths.add('${req.url.path}?${req.url.query}');
      if (req.url.path == '/sync/activities') {
        round++;
        return _json(
          round == 1
              ? activities('2026-12-14T10:00:00Z')
              : activities(
                  '2026-12-15T10:00:00Z',
                  removed: '2026-12-15T10:00:00Z',
                ),
        );
      }
      if (req.url.queryParameters['extended'] == 'simkl_ids_only') {
        return _json({
          'movies': [
            {
              'movie': {
                'ids': {'simkl': 11},
              },
            },
          ],
          'shows': [],
          'anime': [],
        });
      }
      if (req.url.queryParameters.containsKey('date_from')) {
        return _json(allItems([]));
      }
      return _json(allItems([11, 12]));
    });
    var items = await api.library('completed', 'movies');
    expect(items.map((e) => e.simklId), containsAll([11, 12]));
    items = await api.library('completed', 'movies', force: true);
    expect(items.map((e) => e.simklId), [11]);
    expect(paths.where((p) => p.contains('simkl_ids_only')), hasLength(1));
    expect(paths.where((p) => p.contains('date_from')), hasLength(1));
  });

  test('busca por título alternativo exibe no idioma configurado', () async {
    // Dorama achado pelo nome em inglês; card mostra pt-BR.
    final simklItem = MediaItem(
      title: 'Nine to Six',
      simklId: 77,
      endpointType: 'tv',
      year: 2026,
      ids: const {'tmdb': '1234'},
      altTitles: const [AltTitle(name: 'Nine to Six', type: 'en')],
    );
    TmdbApi.clearLocalizedTitleCacheForTest();
    var calls = 0;
    final api = TmdbApi(
      'chave',
      client: MockClient((req) async {
        calls++;
        expect(req.url.path, '/3/tv/1234');
        expect(req.url.queryParameters['language'], 'pt-BR');
        return _json({'id': 1234, 'name': 'Das Nove às Seis'});
      }),
    );
    final oldKey = tmdbKeyNotifier.value;
    final oldLang = overviewLangNotifier.value;
    final oldFeatures = tmdbFeaturesNotifier.value;
    tmdbKeyNotifier.value = 'chave';
    overviewLangNotifier.value = 'pt';
    final oldTitleLang = appSettings.titleLangMoviesSeries;
    appSettings.titleLangMoviesSeries = 'pt';
    tmdbFeaturesNotifier.value = const TmdbFeatures();
    try {
      final enriched = await enrichLocalizedTitles([
        simklItem,
      ], apiOverride: api);
      expect(displayTitleOf(enriched.single), 'Das Nove às Seis');
      // Nome buscado continua pesquisável na base local.
      await localBase.remember(enriched);
      final byAlt = await localBase.search('nine to six', 'tv');
      expect(byAlt.single.simklId, 77);
      expect(displayTitleOf(byAlt.single), 'Das Nove às Seis');
      final byLocalized = await localBase.search('das nove as seis', 'tv');
      expect(byLocalized.single.simklId, 77);
      // Cache: enriquecer de novo não repete a chamada.
      await enrichLocalizedTitles([simklItem], apiOverride: api);
      expect(calls, 1);
      // Recurso desligado: vale o título do Simkl (escolha dele).
      tmdbFeaturesNotifier.value = const TmdbFeatures(localizedTitles: false);
      expect(displayTitleOf(enriched.single), 'Nine to Six');
      // Idioma trocado: título pt velho não é exibido.
      tmdbFeaturesNotifier.value = const TmdbFeatures();
      appSettings.titleLangMoviesSeries = 'en';
      expect(displayTitleOf(enriched.single), 'Nine to Six');
    } finally {
      tmdbKeyNotifier.value = oldKey;
      overviewLangNotifier.value = oldLang;
      tmdbFeaturesNotifier.value = oldFeatures;
      appSettings.titleLangMoviesSeries = oldTitleLang;
    }
  });

  test('carrossel do Detalhe localiza antes de abrir', () async {
    // Recomendado do Simkl em inglês (com ponte TMDB) e
    // similar só com IMDb: os dois ganham o nome localizado
    // no carrossel, sem abrir o Detalhe de cada um
    // (Leandro, 28/12/2026).
    TmdbApi.clearLocalizedTitleCacheForTest();
    TmdbApi.clearFindByImdbCacheForTest();
    final paths = <String>[];
    final api = TmdbApi(
      'chave',
      client: MockClient((req) async {
        paths.add(req.url.path);
        return switch (req.url.path) {
          '/3/tv/20' => _json({'id': 20, 'name': 'Amor Apimentado'}),
          '/3/find/tt1234567' => _json({
            'tv_results': [
              {'id': 21},
            ],
          }),
          '/3/tv/21' => _json({'id': 21, 'name': 'Similar Localizado'}),
          _ => _json({}, 404),
        };
      }),
    );
    final oldKey = tmdbKeyNotifier.value;
    final oldFeatures = tmdbFeaturesNotifier.value;
    final oldTitleLang = appSettings.titleLangMoviesSeries;
    tmdbKeyNotifier.value = 'chave';
    tmdbFeaturesNotifier.value = const TmdbFeatures();
    appSettings.titleLangMoviesSeries = 'pt';
    try {
      final result = await localizeRelatedTitles(
        relations: const [],
        recommendations: [
          MediaItem(
            title: 'Spice Up Our Love',
            endpointType: 'tv',
            year: 2024,
            simklId: 2,
            ids: const {'tmdb': '20'},
            usersPercent: '24%',
          ),
        ],
        similar: [
          MediaItem(
            title: 'Similar in English',
            endpointType: 'tv',
            year: 2024,
            simklId: 3,
            ids: const {'imdb': 'tt1234567'},
          ),
          // Sem ponte nenhuma: fica o nome do Simkl, sem
          // parear por busca parecida.
          MediaItem(
            title: 'No Bridge',
            endpointType: 'tv',
            year: 2024,
            simklId: 4,
          ),
        ],
        apiOverride: api,
      );
      expect(displayTitleOf(result.recommendations.single), 'Amor Apimentado');
      expect(result.recommendations.single.usersPercent, '24%');
      expect(displayTitleOf(result.similar.first), 'Similar Localizado');
      expect(result.similar.first.tmdbId, '21');
      expect(displayTitleOf(result.similar.last), 'No Bridge');
      expect(paths, containsAll(['/3/tv/20', '/3/find/tt1234567', '/3/tv/21']));
    } finally {
      tmdbKeyNotifier.value = oldKey;
      tmdbFeaturesNotifier.value = oldFeatures;
      appSettings.titleLangMoviesSeries = oldTitleLang;
    }
  });

  test('atividade e calendário localizam sem repetir consulta', () async {
    // Mesma série repetida (histórico agrupado, dois dias do
    // calendário): uma consulta só, nome localizado em todas
    // as ocorrências e data/episódio de cada uma intactos
    // (Leandro, 28/12/2026).
    TmdbApi.clearLocalizedTitleCacheForTest();
    TmdbApi.clearFindByImdbCacheForTest();
    var calls = 0;
    final api = TmdbApi(
      'chave',
      client: MockClient((req) async {
        calls++;
        return switch (req.url.path) {
          '/3/find/tt7654321' => _json({
            'tv_results': [
              {'id': 30},
            ],
          }),
          '/3/tv/30' => _json({'id': 30, 'name': 'Nosso Destino'}),
          '/3/tv/31' => _json({'id': 31, 'name': 'Nove às Seis'}),
          _ => _json({}, 404),
        };
      }),
    );
    final oldKey = tmdbKeyNotifier.value;
    final oldFeatures = tmdbFeaturesNotifier.value;
    final oldTitleLang = appSettings.titleLangMoviesSeries;
    tmdbKeyNotifier.value = 'chave';
    tmdbFeaturesNotifier.value = const TmdbFeatures();
    appSettings.titleLangMoviesSeries = 'pt';
    try {
      MediaItem destined(DateTime at, String label) => MediaItem(
        title: 'Destined With You',
        endpointType: 'tv',
        year: 2023,
        simklId: 10,
        ids: const {'imdb': 'tt7654321'},
        airDate: at,
        episodeLabel: label,
      );
      final result = await localizeMediaTitlesDeduped(
        [
          destined(DateTime(2026, 12, 28, 5, 55), 'T1:E3'),
          destined(DateTime(2026, 12, 27, 22, 10), 'T1:E2'),
          MediaItem(
            title: 'Nine to Six',
            endpointType: 'tv',
            year: 2026,
            simklId: 11,
            ids: const {'tmdb': '31'},
            airDate: DateTime(2026, 12, 30, 9),
            episodeLabel: 'T1 · E11',
          ),
          MediaItem(
            title: 'Nine to Six',
            endpointType: 'tv',
            year: 2026,
            simklId: 11,
            ids: const {'tmdb': '31'},
            airDate: DateTime(2026, 12, 31, 9),
            episodeLabel: 'T1 · E12',
          ),
        ],
        apiOverride: api,
      );
      expect(displayTitleOf(result[0]), 'Nosso Destino');
      expect(displayTitleOf(result[1]), 'Nosso Destino');
      expect(result[0].episodeLabel, 'T1:E3');
      expect(result[1].airDate, DateTime(2026, 12, 27, 22, 10));
      expect(displayTitleOf(result[2]), 'Nove às Seis');
      expect(displayTitleOf(result[3]), 'Nove às Seis');
      expect(result[3].episodeLabel, 'T1 · E12');
      // Ponte + dois títulos: repetição não vira consulta nova.
      expect(calls, 3);
    } finally {
      tmdbKeyNotifier.value = oldKey;
      tmdbFeaturesNotifier.value = oldFeatures;
      appSettings.titleLangMoviesSeries = oldTitleLang;
    }
  });
}
