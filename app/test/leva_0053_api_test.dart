// Leva 0.0.53, fatia API: serviços de streaming TMDB,
// recomendados/similares, episódios de temporada e nota do
// usuário no Simkl (local sem login + fila + pareamento).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SimklApi.clearCachesForTest();
  });

  group('TMDB watch providers', () {
    test('extras: provider_id e prioridade são parseados', () {
      final extras = TmdbApi.parse({
        'watch/providers': {
          'results': {
            'BR': {
              'flatrate': [
                {
                  'provider_id': 8,
                  'provider_name': 'Netflix',
                  'logo_path': '/n.jpg',
                  'display_priority': 1,
                },
              ],
              'rent': [
                {'provider_id': 2, 'provider_name': 'Apple TV'},
              ],
            },
          },
        },
      });
      expect(extras.providersBr, hasLength(2));
      expect(extras.providersBr.first.providerId, 8);
      expect(extras.providersBr.first.displayPriority, 1);
      expect(extras.providersBr.first.kind, 'flatrate');
      expect(extras.providersBr.last.providerId, 2);
      expect(extras.providersBr.last.kind, 'rent');
    });

    test('lista mescla filme+série, dedupe por id, ordena e filtra', () async {
      final seen = <Uri>[];
      final tmdb = TmdbApi(
        'chave',
        client: MockClient((req) async {
          seen.add(req.url);
          if (req.url.path.endsWith('/watch/providers/movie')) {
            return _json({
              'results': [
                {
                  'provider_id': 119,
                  'provider_name': 'Prime Video',
                  'logo_path': '/prime.jpg',
                  'display_priority': 5,
                  'display_priorities': {'BR': 3},
                },
                {
                  'provider_id': 8,
                  'provider_name': 'Netflix',
                  'logo_path': '/netflix.jpg',
                  'display_priority': 1,
                },
                {
                  'provider_id': 999,
                  'provider_name': 'Só Aluguel',
                  'display_priority': 0,
                  'monetization_types': ['rent', 'buy'],
                },
                {
                  'provider_id': 384,
                  'provider_name': 'Com Anúncios',
                  'display_priority': 9,
                  'monetization_types': ['ads'],
                },
              ],
            });
          }
          return _json({
            'results': [
              {
                'provider_id': 119,
                'provider_name': 'Prime Video',
                'display_priority': 2,
              },
              {
                'provider_id': 337,
                'provider_name': 'Disney Plus',
                'logo_path': '/disney.jpg',
                'display_priority': 4,
              },
            ],
          });
        }),
      );
      final providers = await tmdb.watchProviders();
      expect(seen.map((u) => u.path), [
        '/3/watch/providers/movie',
        '/3/watch/providers/tv',
      ]);
      expect(
        seen.every((u) => u.queryParameters['watch_region'] == 'BR'),
        isTrue,
      );
      // Netflix(1), Prime(menor prioridade 2 da série), Disney(4),
      // Com Anúncios(9); Só Aluguel fora.
      expect(providers.map((p) => p.providerId), [8, 119, 337, 384]);
      expect(providers[1].logoPath, '/prime.jpg'); // logo do lado filme
      expect(providers[1].displayPriority, 2);
      expect(providers[1].kind, 'flatrate');
      expect(providers.last.kind, 'ads');
    });

    test('parseWatchProviders puro: sem monetização entra como flatrate', () {
      final providers = TmdbApi.parseWatchProviders([
        {
          'results': [
            {'provider_name': 'Sem Id', 'display_priority': 2},
            {'provider_name': 'sem id', 'display_priority': 1},
          ],
        },
      ]);
      expect(providers, hasLength(1));
      expect(providers.single.kind, 'flatrate');
      expect(providers.single.displayPriority, 1);
    });
  });

  group('TMDB títulos por serviço', () {
    TmdbApi apiWith(List<Uri> seen) => TmdbApi(
      'chave',
      client: MockClient((req) async {
        seen.add(req.url);
        if (req.url.path.endsWith('/discover/movie')) {
          return _json({
            'page': 1,
            'total_pages': 3,
            'total_results': 50,
            'results': [
              {
                'id': 10,
                'title': 'Filme Popular',
                'release_date': '2020-05-01',
                'popularity': 90.0,
              },
              {
                'id': 11,
                'title': 'Filme Novo',
                'release_date': '2026-01-10',
                'popularity': 10.0,
              },
            ],
          });
        }
        return _json({
          'page': 1,
          'total_pages': 2,
          'total_results': 30,
          'results': [
            {
              'id': 10,
              'name': 'Série Mesmo Número',
              'first_air_date': '2024-03-01',
              'popularity': 50.0,
            },
          ],
        });
      }),
    );

    test(
      'all mescla filme+série por popularidade com parâmetros certos',
      () async {
        final seen = <Uri>[];
        final result = await apiWith(seen).providerTitles(8);
        expect(seen, hasLength(2));
        for (final uri in seen) {
          expect(uri.queryParameters['with_watch_providers'], '8');
          expect(uri.queryParameters['watch_region'], 'BR');
          expect(
            uri.queryParameters['with_watch_monetization_types'],
            'flatrate|free|ads',
          );
          expect(uri.queryParameters['sort_by'], 'popularity.desc');
        }
        // Mesmo id 10 em filme e série são obras diferentes: os
        // dois ficam, ordenados por popularidade.
        expect(result.titles.map((t) => t.title), [
          'Filme Popular',
          'Série Mesmo Número',
          'Filme Novo',
        ]);
        expect(result.totalPages, 3);
        expect(result.totalResults, 80);
      },
    );

    test('release ordena por lançamento e usa sort_by de data', () async {
      final seen = <Uri>[];
      final result = await apiWith(seen)
          .providerTitles(119, sort: 'release', region: 'US', page: 2);
      expect(result.titles.map((t) => t.title), [
        'Filme Novo',
        'Série Mesmo Número',
        'Filme Popular',
      ]);
      final sorts = seen.map((u) => u.queryParameters['sort_by']).toSet();
      expect(sorts, {'primary_release_date.desc', 'first_air_date.desc'});
      expect(
        seen.every(
          (u) =>
              u.queryParameters['watch_region'] == 'US' &&
              u.queryParameters['page'] == '2',
        ),
        isTrue,
      );
    });

    test('kind único só chama um discover; inválido lança', () async {
      final seen = <Uri>[];
      final result = await apiWith(seen).providerTitles(8, kind: 'tv');
      expect(seen, hasLength(1));
      expect(result.titles.single.mediaType, 'tv');
      await expectLater(
        apiWith(seen).providerTitles(8, kind: 'anime'),
        throwsArgumentError,
      );
      await expectLater(
        apiWith(seen).providerTitles(8, sort: 'nota'),
        throwsArgumentError,
      );
    });
  });

  group('TMDB recomendados/similares e episódios', () {
    test('recommendations e similar usam a rota do tipo certo', () async {
      final seen = <Uri>[];
      final tmdb = TmdbApi(
        'chave',
        client: MockClient((req) async {
          seen.add(req.url);
          return _json({
            'page': 1,
            'total_pages': 1,
            'results': [
              {'id': 55, 'name': 'Parecida', 'first_air_date': '2022-01-01'},
              {'id': 56, 'title': 'Sem Tipo Certo'},
            ],
          });
        }),
      );
      final rec = await tmdb.recommendations('tv', '123');
      final sim = await tmdb.similar('anime', '456', animeType: 'movie');
      expect(seen.map((u) => u.path), [
        '/3/tv/123/recommendations',
        '/3/movie/456/similar',
      ]);
      expect(rec.titles.map((t) => t.tmdbId), [55, 56]);
      expect(rec.titles.every((t) => t.mediaType == 'tv'), isTrue);
      expect(sim.titles.every((t) => t.mediaType == 'movie'), isTrue);
      await expectLater(
        tmdb.relatedTitles('tv', '1', relation: 'elenco'),
        throwsArgumentError,
      );
    });

    test('seasonEpisodes parseia foto w300, data e duração', () async {
      final seen = <Uri>[];
      final tmdb = TmdbApi(
        'chave',
        client: MockClient((req) async {
          seen.add(req.url);
          return _json({
            'season_number': 2,
            'episodes': [
              {
                'id': 9002,
                'episode_number': 2,
                'season_number': 2,
                'name': 'Segundo',
                'overview': '  Sinopse  ',
                'still_path': '/still2.jpg',
                'air_date': '2024-02-08',
                'runtime': 47,
              },
              {
                'id': 9001,
                'episode_number': 1,
                'name': '',
                'still_path': null,
                'air_date': '',
              },
              {'name': 'Sem número'},
            ],
          });
        }),
      );
      final eps = await tmdb.seasonEpisodes('777', 2);
      expect(seen.single.path, '/3/tv/777/season/2');
      expect(eps.map((e) => e.episode), [1, 2]);
      expect(eps.first.season, 2); // fallback da temporada pedida
      expect(eps.first.name, isNull);
      expect(eps.last.name, 'Segundo');
      expect(eps.last.overview, 'Sinopse');
      expect(eps.last.stillUrl, 'https://image.tmdb.org/t/p/w300/still2.jpg');
      expect(eps.last.airDate, DateTime(2024, 2, 8));
      expect(eps.last.runtime, 47);
      await expectLater(tmdb.seasonEpisodes('777', -1), throwsArgumentError);
    });
  });

  group('Simkl nota do usuário: parse e modelo', () {
    test('fromSimkl lê user_rating; fora da faixa vira sem nota', () {
      final item = MediaItem.fromSimkl({
        'title': 'Filme',
        'ids': {'simkl_id': 1},
        'user_rating': 8,
      });
      expect(item.userRating, 8);
      expect(
        MediaItem.fromSimkl({'title': 'X', 'user_rating': '7'}).userRating,
        7,
      );
      expect(
        MediaItem.fromSimkl({'title': 'X', 'user_rating': 0}).userRating,
        isNull,
      );
      expect(
        MediaItem.fromSimkl({'title': 'X', 'user_rating': 11}).userRating,
        isNull,
      );
    });

    test('biblioteca: user_rating da entrada do all-items', () {
      final entries = SimklApi.parseAllItems({
        'shows': [
          {
            'status': 'watching',
            'user_rating': 9,
            'last_watched_at': '2026-12-01T00:00:00Z',
            'show': {
              'title': 'Série',
              'ids': {'simkl_id': 42},
            },
          },
        ],
        'movies': [
          {
            'status': 'completed',
            'movie': {
              'title': 'Filme',
              'ids': {'simkl_id': 43},
              'user_rating': 6,
            },
          },
        ],
      });
      expect(entries.map((e) => e.$2.userRating), [9, 6]);
      expect(entries.first.$2.status, 'watching');
    });

    test('cache ida/volta, mergedWith, withStatus e withoutStatus', () {
      const rated = MediaItem(
        title: 'Filme',
        simklId: 1,
        status: 'completed',
        userRating: 8,
      );
      final roundTrip = MediaItem.fromCacheJson(
        jsonDecode(jsonEncode(rated.toCacheJson(full: true)))
            as Map<String, dynamic>,
      );
      expect(roundTrip.userRating, 8);
      // Detalhe novo sem nota não apaga a conhecida; com nota, vence.
      expect(rated.mergedWith(roundTrip.withUserRating(null)).userRating, 8);
      expect(rated.mergedWith(rated.withUserRating(10)).userRating, 10);
      expect(rated.withStatus('hold').userRating, 8);
      // Base local compartilhada não recebe dado pessoal.
      final clean = rated.withoutStatus();
      expect(clean.status, isNull);
      expect(clean.userRating, isNull);
      expect(() => rated.withUserRating(0), throwsArgumentError);
    });

    test('LocalLibraryEntry persiste nota e nota apagada conhecida', () {
      final entry = LocalLibraryEntry(
        item: const MediaItem(title: 'Filme', simklId: 1),
        updatedAt: DateTime(2026, 12, 18),
        userRating: 7,
      );
      final back = LocalLibraryEntry.fromJson(
        jsonDecode(jsonEncode(entry.toJson())),
      );
      expect(back!.userRating, 7);
      expect(back.userRatingKnown, isTrue);

      final cleared = LocalLibraryEntry(
        item: const MediaItem(title: 'Filme', simklId: 1),
        updatedAt: DateTime(2026, 12, 18),
        userRatingKnown: true,
      );
      final clearedBack = LocalLibraryEntry.fromJson(
        jsonDecode(jsonEncode(cleared.toJson())),
      );
      expect(clearedBack!.userRating, isNull);
      expect(clearedBack.userRatingKnown, isTrue);
    });
  });

  group('Simkl nota do usuário: escrita', () {
    Future<SimklAuth> loggedAuth() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('simkl_access_token', 'simkl_at_teste');
      await prefs.setString('simkl_refresh_token', 'simkl_rt_teste');
      await prefs.setInt(
        'simkl_token_expires_at',
        DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
      );
      final auth = SimklAuth(client: MockClient((_) async => _json({})));
      await auth.load();
      return auth;
    }

    const show = MediaItem(
      title: 'Série',
      endpointType: 'tv',
      simklId: 42,
      ids: {'tmdb': '777'},
    );

    test('logado: POST /sync/ratings e remove, corpo por tipo', () async {
      final auth = await loggedAuth();
      final sent = <(String, Object?)>[];
      final api = SimklApi(
        'meu-client',
        auth: auth,
        delay: (_) async {},
        client: MockClient((req) async {
          sent.add((req.url.path, jsonDecode(req.body)));
          return _json({'added': {}}, 201);
        }),
      );
      await api.setUserRating(show, 9);
      expect(sent.single.$1, '/sync/ratings');
      expect(sent.single.$2, {
        'shows': [
          {
            'rating': 9,
            'ids': {'simkl': 42, 'tmdb': '777'},
          },
        ],
      });
      expect(await api.userRatingOf(show), 9);
      expect((await api.watchState(show)).userRating, 9);

      await api.setUserRating(show, null);
      expect(sent.last.$1, '/sync/ratings/remove');
      expect(sent.last.$2, {
        'shows': [
          {
            'ids': {'simkl': 42, 'tmdb': '777'},
          },
        ],
      });
      // Nota apagada conhecida vence item velho com nota.
      expect(await api.userRatingOf(show.withUserRating(9)), isNull);
      expect(await api.pendingChanges(), isEmpty);
    });

    test('fora de 1-10 lança sem chamar a rede', () async {
      final auth = await loggedAuth();
      var calls = 0;
      final api = SimklApi(
        'meu-client',
        auth: auth,
        delay: (_) async {},
        client: MockClient((_) async {
          calls++;
          return _json({}, 201);
        }),
      );
      await expectLater(api.setUserRating(show, 0), throwsArgumentError);
      await expectLater(api.setUserRating(show, 11), throwsArgumentError);
      expect(calls, 0);
      expect(await api.userRatingOf(show), isNull);
    });

    test('Simkl fora: nota vale local e fila dedupe pela última', () async {
      final auth = await loggedAuth();
      final api = SimklApi(
        'meu-client',
        auth: auth,
        delay: (_) async {},
        client: MockClient((_) async => _json({}, 500)),
      );
      await api.setUserRating(show, 5);
      await api.setUserRating(show, 8);
      final pending = await api.pendingChanges();
      expect(pending, hasLength(1));
      expect(pending.single.dedupeKey, 'tv|42|rating');
      expect(pending.single.path, '/sync/ratings');
      expect(pending.single.body, {
        'shows': [
          {
            'rating': 8,
            'ids': {'simkl': 42, 'tmdb': '777'},
          },
        ],
      });
      expect(await api.userRatingOf(show), 8);
    });

    test('sem login: nota guarda no aparelho e não entra na lista', () async {
      final api = SimklApi(
        'meu-client',
        delay: (_) async {},
        client: MockClient((_) async => throw http.ClientException('rede')),
      );
      await api.setUserRating(show, 7);
      expect(await api.userRatingOf(show), 7);
      expect(api.knownUserRating(show), 7);
      // Dar nota não põe na Minha Lista.
      expect(await api.homeLibrary(), isEmpty);
      // Sobrevive a "reiniciar" (memória limpa, disco fica).
      SimklApi.clearCachesForTest();
      expect(await api.userRatingOf(show), 7);
    });

    test('pareamento sobe nota dada sem login', () async {
      final anon = SimklApi(
        'meu-client',
        delay: (_) async {},
        client: MockClient((_) async => throw http.ClientException('rede')),
      );
      await anon.setUserRating(show, 6);

      final auth = await loggedAuth();
      final sent = <(String, Object?)>[];
      final api = SimklApi(
        'meu-client',
        auth: auth,
        delay: (_) async {},
        client: MockClient((req) async {
          if (req.url.path == '/sync/activities') {
            return _json({'all': '2026-12-18T00:00:00Z'});
          }
          if (req.url.path == '/sync/all-items') {
            return _json({'shows': [], 'anime': [], 'movies': []});
          }
          sent.add((req.url.path, jsonDecode(req.body)));
          return _json({'added': {}}, 201);
        }),
      );
      expect(await api.pairLocalWithSimkl(), 0);
      expect(sent.single.$1, '/sync/ratings');
      expect(sent.single.$2, {
        'shows': [
          {
            'rating': 6,
            'ids': {'simkl': 42, 'tmdb': '777'},
          },
        ],
      });
      expect(await api.pendingChanges(), isEmpty);
      expect(await api.userRatingOf(show), 6);
    });
  });
}
