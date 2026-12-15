import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('parse de item do Simkl com nota e pôster pequeno', () {
    final item = MediaItem.fromSimkl({
      'title': 'Teste',
      'year': 2024,
      'endpoint_type': 'anime',
      'type': 'ova',
      'poster': '63/636830_0',
      'ids': {
        'simkl_id': 123,
        'imdb': 'tt1234567',
        'kitsu': 1213,
        'slug': 'teste',
      },
      'ratings': {
        'simkl': {'rating': 8.5},
      },
    });
    expect(item.simklId, 123);
    expect(item.rating, 8.5);
    expect(item.typeLabel, 'Anime · OVA');
    expect(item.posterUrl, contains('w=240'));
    expect(item.imdbId, 'tt1234567');
    expect(item.kitsuId, '1213');
    expect(item.slug, 'teste');
  });

  test('PKCE gera verifier válido e challenge S256', () {
    final (verifier, challenge) = SimklAuth.pkcePair();
    expect(verifier.length, inInclusiveRange(43, 128));
    expect(challenge, isNot(contains('=')));
    expect(challenge.length, 43);
  });

  test('home: trending + calendário públicos, sem token', () async {
    final now = DateTime.now().toUtc();
    String iso(DateTime d) => d.toIso8601String();
    final api = SimklApi(
      'meu-client',
      client: MockClient((req) async {
        expect(req.headers.containsKey('Authorization'), isFalse);
        if (req.url.path.contains('trending')) {
          return _json({
            'movies': [
              {
                'title': 'Filme Alta',
                'poster': '1/abc',
                'fanart': '2/def',
                'release_date': '2026-01-01T00:00:00Z',
                'ids': {'simkl_id': 1, 'imdb': 'tt1'},
              },
            ],
            'tv': [],
            'anime': [
              {
                'title': 'Anime Alta',
                'anime_type': 'tv',
                'ids': {'simkl_id': 2, 'kitsu': '99'},
              },
            ],
          });
        }
        return _json({
          'calendar': [
            {
              'simkl_id': 2,
              'date': iso(now.add(const Duration(days: 2))),
              'episode': {'episode': 5},
            },
            {
              'simkl_id': 2,
              'date': iso(now.add(const Duration(days: 3))),
              'episode': {'episode': 6},
            },
            {
              'simkl_id': 3,
              'date': iso(now.subtract(const Duration(days: 1))),
              'episode': {'episode': 1},
            },
          ],
          'metadata': {
            '2': {
              'title': 'Anime Alta',
              'ids': {'simkl_id': 2, 'mal': '7'},
            },
            '3': {
              'title': 'Passado',
              'ids': {'simkl_id': 3},
            },
          },
        });
      }),
    );
    final home = await api.home(force: true);
    expect(home.trendingMovies.single.fanartUrl, contains('fanart/2/def'));
    expect(home.trendingMovies.single.year, 2026);
    expect(home.trendingAnime.single.kitsuId, '99');
    expect(home.calendarAnime.length, 1); // dedupe + fora da janela
    expect(home.calendarAnime.single.episodeLabel, 'Ep. 5');
    expect(home.calendarAnime.single.malId, '7');
  });

  test(
    'histórico: watching + completed ordenado por last_watched_at',
    () async {
      SharedPreferences.setMockInitialValues({
        'simkl_access_token': 'simkl_at_teste',
        'simkl_refresh_token': 'simkl_rt_teste',
        'simkl_token_expires_at': DateTime.now()
            .add(const Duration(days: 1))
            .millisecondsSinceEpoch,
      });
      final auth = SimklAuth(client: MockClient((_) async => _json({})));
      await auth.load();
      final api = SimklApi(
        'meu-client',
        auth: auth,
        client: MockClient((req) async {
          expect(req.headers['Authorization'], 'Bearer simkl_at_teste');
          if (req.url.path.contains('/anime/')) {
            return _json({
              'anime': [
                {
                  'last_watched_at': '2026-12-14T10:00:00Z',
                  'status': 'watching',
                  'next_to_watch': {'season': 1, 'episode': 6},
                  'show': {
                    'title': 'Anime Visto',
                    'poster': '1/a',
                    'ids': {'simkl': 10, 'mal': '5'},
                  },
                },
              ],
            });
          }
          if (req.url.path.contains('/movies/')) {
            return _json({
              'movies': [
                {
                  'last_watched_at': '2026-12-10T10:00:00Z',
                  'movie': {
                    'title': 'Filme Visto',
                    'ids': {'simkl': 11, 'imdb': 'tt11'},
                  },
                },
              ],
            });
          }
          return _json({'shows': []});
        }),
      );
      final history = await api.history();
      expect(history.map((e) => e.title), ['Anime Visto', 'Filme Visto']);
      expect(history.first.episodeLabel, 'Próximo: T1 E6');
      expect(history.first.simklId, 10);
      expect(history.last.imdbId, 'tt11');
    },
  );

  testWidgets('app abre na tela inicial; busca sem login é convite', (
    tester,
  ) async {
    // Janela estreita = celular: barra inferior com rótulos.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const PotePlayApp());
    await tester.pump();
    expect(find.text('PotePlay'), findsWidgets);
    // Catálogo padrão é anônimo; busca pede login com convite, sem erro.
    expect(
      find.text('Faça login no Simkl para ver seu histórico e favoritos'),
      findsWidgets,
    );
    // Minha Lista é aba própria (5 destinos, celular não lota).
    expect(find.text('Minha Lista'), findsWidgets);
  });

  test('episódios: parse TV/anime, especiais e still pequeno', () {
    final tv = EpisodeItem.fromSimkl({
      'title': 'Days Gone Bye',
      'season': 1,
      'episode': 1,
      'type': 'episode',
      'aired': true,
      'runtime': 67,
      'img': '33/33039065126ec2470',
      'date': '2010-10-31T05:00:00.000Z',
      'ids': {'simkl_id': 310766},
    });
    expect(tv.key, '1:1');
    expect(tv.imgUrl, contains('episodes/33/33039065126ec2470_c.webp'));
    final anime = EpisodeItem.fromSimkl({
      'title': 'To You',
      'episode': 1,
      'type': 'episode',
      'aired': true,
      'tvdb': {'season': 1, 'episode': 1},
    });
    expect(anime.season, isNull);
    expect(anime.key, '1:1');
    expect(anime.tvdbSeason, 1);
  });

  test('descobrir: caminho dos filtros e contagem paginada', () async {
    // Critério do Leandro: anime de 2026 por data, ano inteiro.
    const f = DiscoverFilters(type: 'anime', year: 2026, sort: 'release-date');
    expect(f.path, '/anime/genres/all/all/all/2026/release-date');
    expect(
      const DiscoverFilters(
        type: 'tv',
        genre: 'drama',
        country: 'kr',
        year: 2025,
      ).path,
      '/tv/genres/drama/all/kr/all/2025/popular-this-month',
    );
    expect(
      const DiscoverFilters(type: 'movie', genre: 'action', country: 'br').path,
      '/movies/genres/action/movies/br/all/popular-this-month',
    );
    SharedPreferences.setMockInitialValues({
      'simkl_access_token': 'simkl_at_teste',
      'simkl_refresh_token': 'simkl_rt_teste',
      'simkl_token_expires_at': DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch,
    });
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    final api = SimklApi(
      'meu-client',
      auth: auth,
      client: MockClient((req) async {
        expect(req.headers['Authorization'], 'Bearer simkl_at_teste');
        expect(req.url.queryParameters['limit'], '60');
        return http.Response(
          jsonEncode([
            {
              'title': 'Anime 2026',
              'year': 2026,
              'anime_type': 'tv',
              'poster': '1/a',
              'ids': {'simkl_id': 9, 'mal': '3'},
              'ratings': {
                'mal': {'rating': 8.2},
              },
            },
            {
              'title': 'Fraquinho',
              'year': 2026,
              'anime_type': 'ova',
              'ids': {'simkl_id': 10},
              'ratings': {
                'mal': {'rating': 5.0},
              },
            },
          ]),
          200,
          headers: {
            'x-pagination-page': '1',
            'x-pagination-page-count': '12',
            'x-pagination-item-count': '700',
          },
        );
      }),
    );
    final r = await api.discover(f.copyWith(minRating: 7));
    expect(r.totalItems, 700);
    expect(r.pageCount, 12);
    expect(r.hasMore, isTrue);
    expect(r.items.single.title, 'Anime 2026'); // nota mínima local
  });

  test('marcar episódio e lista: payloads do sync', () async {
    SharedPreferences.setMockInitialValues({
      'simkl_access_token': 'simkl_at_teste',
      'simkl_refresh_token': 'simkl_rt_teste',
      'simkl_token_expires_at': DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch,
    });
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    final bodies = <String, dynamic>{};
    final api = SimklApi(
      'meu-client',
      auth: auth,
      client: MockClient((req) async {
        bodies[req.url.path] = jsonDecode(req.body);
        if (req.url.path == '/sync/watched') {
          return _json([
            {
              'result': true,
              'list': 'watching',
              'seasons': [
                {
                  'number': 1,
                  'episodes': [
                    {'number': 1, 'watched': true},
                    {'number': 2, 'watched': false},
                  ],
                },
              ],
            },
          ]);
        }
        return _json({'added': {}}, 201);
      }),
    );
    const anime = MediaItem(
      title: 'Anime',
      endpointType: 'anime',
      simklId: 42,
      ids: {'simkl_id': '42', 'mal': '7', 'slug': 'anime'},
    );
    final state = await api.watchState(anime);
    expect(state.list, 'watching');
    expect(state.watchedEpisodes, {'1:1'});
    await api.setEpisodeWatched(anime, const EpisodeItem(number: 3), true);
    expect(bodies['/sync/history'], {
      'anime': [
        {
          'ids': {'simkl': 42, 'mal': '7'},
          'episodes': [
            {'number': 3},
          ],
        },
      ],
    });
    await api.setListStatus(anime, 'plantowatch');
    expect(bodies['/sync/add-to-list'], {
      'anime': [
        {
          'ids': {'simkl': 42, 'mal': '7'},
          'to': 'plantowatch',
        },
      ],
    });
  });

  test('TMDB: sinopse pt, elenco e rede; Simkl: network', () {
    final extras = TmdbApi.parse({
      'overview': 'Sinopse em português.',
      'networks': [
        {'name': 'HBO'},
      ],
      'credits': {
        'cast': [
          {'name': 'Ator Um', 'character': 'Herói', 'profile_path': '/a.jpg'},
          {'name': 'Atriz Dois', 'character': 'Rainha'},
        ],
      },
    });
    expect(extras.overview, 'Sinopse em português.');
    expect(extras.networks, ['HBO']);
    expect(extras.cast.first.character, 'Herói');
    expect(extras.cast.first.photoUrl, contains('/w185/a.jpg'));
    final item = MediaItem.fromSimkl({
      'title': 'X',
      'network': 'Fuji TV',
      'ids': {'simkl': 1},
    }, fallbackType: 'anime');
    expect(item.network, 'Fuji TV');
  });
  test('minha lista: status x tipo, todos = 3 chamadas', () async {
    SharedPreferences.setMockInitialValues({
      'simkl_access_token': 'simkl_at_teste',
      'simkl_refresh_token': 'simkl_rt_teste',
      'simkl_token_expires_at': DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch,
    });
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    final paths = <String>[];
    final api = SimklApi(
      'meu-client',
      auth: auth,
      client: MockClient((req) async {
        paths.add(req.url.path);
        if (req.url.path == '/sync/all-items/anime/plantowatch') {
          return _json({
            'anime': [
              {
                'status': 'plantowatch',
                'added_at': '2026-12-13T10:00:00Z',
                'show': {
                  'title': 'Anime Na Fila',
                  'poster': '1/a',
                  'ids': {'simkl': 20, 'mal': '8'},
                },
              },
            ],
          });
        }
        if (req.url.path == '/sync/all-items/movies/plantowatch') {
          return _json({
            'movies': [
              {
                'status': 'plantowatch',
                'added_at': '2026-12-14T10:00:00Z',
                'movie': {
                  'title': 'Filme Na Fila',
                  'ids': {'simkl': 21, 'imdb': 'tt21'},
                },
              },
            ],
          });
        }
        return _json({'shows': []});
      }),
    );
    final all = await api.library('plantowatch', 'all');
    expect(paths.toSet(), {
      '/sync/all-items/movies/plantowatch',
      '/sync/all-items/tv/plantowatch',
      '/sync/all-items/anime/plantowatch',
    });
    // Mais recente primeiro; tipo preservado p/ detalhe/ponte.
    expect(all.map((e) => e.title), ['Filme Na Fila', 'Anime Na Fila']);
    expect(all.last.endpointType, 'anime');
    expect(all.last.malId, '8');
    final onlyAnime = await api.library('plantowatch', 'anime');
    expect(onlyAnime.single.title, 'Anime Na Fila');
  });

  test('calendário da semana: sem dedupe, janela de hoje a +7d', () {
    final now = DateTime(2026, 12, 14, 15, 30); // segunda
    String iso(DateTime d) => d.toUtc().toIso8601String();
    final items = SimklApi.parseCalendarWeek({
      'calendar': [
        {
          'simkl_id': 2,
          'date': iso(DateTime(2026, 12, 14, 9)), // hoje mais cedo
          'episode': {'episode': 5},
        },
        {
          'simkl_id': 2,
          'date': iso(DateTime(2026, 12, 16, 22)),
          'episode': {'episode': 6},
        },
        {
          'simkl_id': 3,
          'date': iso(DateTime(2026, 12, 13, 22)), // ontem
          'episode': {'episode': 1},
        },
        {
          'simkl_id': 4,
          'date': iso(DateTime(2026, 12, 22, 22)), // fora da janela
          'episode': {'episode': 2},
        },
      ],
      'metadata': {
        '2': {
          'title': 'Anime Semana',
          'ids': {'simkl_id': 2},
        },
        '3': {
          'title': 'Ontem',
          'ids': {'simkl_id': 3},
        },
        '4': {
          'title': 'Longe',
          'ids': {'simkl_id': 4},
        },
      },
    }, now);
    expect(items.map((e) => e.episodeLabel), ['Ep. 5', 'Ep. 6']);
    expect(items.first.airDate!.day, 14);
  });

  test('configurações: paletas, tema e persistência', () async {
    SharedPreferences.setMockInitialValues({
      'ui_style': 'glass',
      'palette': 'dracula',
      'theme_mode': 'light',
      'layout_mode': 'pc',
      'font_scale': 1.2,
    });
    final settings = AppSettings();
    await settings.load();
    expect(settings.style, UiStyle.glass);
    expect(settings.blur, isFalse); // leveza TV: blur fora por padrão
    expect(settings.palette.name, 'Dracula');
    expect(settings.themeMode.name, 'light');
    expect(settings.layout, LayoutMode.pc);
    expect(palettes.length, 9);
    final dark = settings.theme(Brightness.dark);
    expect(dark.scaffoldBackgroundColor, const Color(0xFF282A36));
    settings.setPalette('verde');
    final prefs = await SharedPreferences.getInstance();
    await Future<void>.delayed(Duration.zero);
    expect(prefs.getString('palette'), 'verde');
  });

  test('perfis: padrão adulto, criar infantil com PIN, filtro e troca',
      () async {
    final store = ProfileStore();
    await store.load(); // primeira abertura, sem fricção
    expect(store.profiles.length, 1);
    expect(store.active.kid, isFalse);

    final kid = await store.create(
      name: 'Filha',
      emoji: '🦊',
      kid: true,
      ageCeiling: 10,
      pin: '1234',
    );
    expect(kid.checkPin('1234'), isTrue);
    expect(kid.checkPin('0000'), isFalse);
    expect(kid.ageLabel, contains('10'));

    final adult = MediaItem.fromSimkl({
      'title': 'Adulto',
      'endpoint_type': 'anime',
      'genres': ['Hentai'],
      'ids': {'simkl_id': 9},
    });
    final teen = MediaItem.fromSimkl({
      'title': 'Teen',
      'endpoint_type': 'tv',
      'certification': 'TV-14',
      'ids': {'simkl_id': 10},
    });
    final livre = MediaItem.fromSimkl({
      'title': 'Livre',
      'endpoint_type': 'movies',
      'certification': 'L',
      'ids': {'simkl_id': 11},
    });
    expect(kid.allowsInRecommendations(adult), isFalse);
    expect(kid.allowsInRecommendations(teen), isFalse);
    expect(kid.allowsInRecommendations(livre), isTrue);

    // Persistência + troca de perfil.
    await store.setActive(kid.id);
    final reloaded = ProfileStore();
    await reloaded.load();
    expect(reloaded.profiles.length, 2);
    expect(reloaded.active.name, 'Filha');

    // Tema é por perfil: padrão usa chaves legadas, novo usa prefixo.
    final settings = AppSettings();
    await settings.loadForProfile(kid.id);
    settings.setPalette('nord');
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('profile_${kid.id}_palette'), 'nord');
    expect(prefs.getString('palette'), isNull);
    await settings.loadForProfile(ProfileStore.defaultId);
    expect(settings.paletteId, 'verde');
  });
}
