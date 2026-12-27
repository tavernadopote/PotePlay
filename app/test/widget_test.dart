import 'dart:io';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/external_player.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    appSettings.alwaysShowSourceButtons = true;
    SharedPreferences.setMockInitialValues({});
    SimklApi.clearCachesForTest();
    LocalBase.clearForTest();
    addTearDown(LocalBase.clearForTest);
  });
  _regressaoVo();
  detailEpisodeColumnTests();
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

  test('histórico: cópia local via activities + 1 all-items', () async {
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
      delay: (_) async {},
      client: MockClient((req) async {
        paths.add(req.url.path);
        expect(req.headers['Authorization'], startsWith('Bearer '));
        if (req.url.path == '/sync/activities') {
          return _json({
            'all': '2026-12-14T10:00:00Z',
            'anime': {'watching': '2026-12-14T10:00:00Z'},
            'movies': {'completed': '2026-12-10T10:00:00Z'},
            'tv_shows': {},
          });
        }
        expect(req.url.path, '/sync/all-items');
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
          'movies': [
            {
              'last_watched_at': '2026-12-10T10:00:00Z',
              'status': 'completed',
              'movie': {
                'title': 'Filme Visto',
                'ids': {'simkl': 11, 'imdb': 'tt11'},
              },
            },
          ],
          'shows': [],
        });
      }),
    );
    final history = await api.history();
    // Continuar assistindo é só Assistindo/progresso: filme
    // Assistido sem progresso não vaza pra fileira (26/12/2026),
    // mas continua na biblioteca.
    expect(history.map((e) => e.title), ['Anime Visto']);
    expect(history.first.episodeLabel, 'Próximo: T1 E6');
    expect(history.first.simklId, 10);
    final completed = await api.library('completed', 'movies');
    expect(completed.single.imdbId, 'tt11');
    // Portão + biblioteca inteira: 2 chamadas, e repetir dentro
    // da janela do portão não chama nada.
    expect(paths, ['/sync/activities', '/sync/all-items']);
    await api.history();
    await api.library('watching', 'all');
    expect(paths.length, 2);
  });

  testWidgets('app abre na tela inicial; busca sem login é convite', (
    tester,
  ) async {
    // Janela estreita = celular: barra inferior só ícones.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Semeia a Home (CDN mockado) p/ tela abrir com catálogo.
    await tester.runAsync(
      () => SimklApi(
        'meu-client',
        client: MockClient((req) async {
          if (req.url.path.contains('trending')) {
            return _json({
              'movies': [
                {
                  'title': 'Filme Alta',
                  'poster': '1/abc',
                  'fanart': '2/def',
                  'ids': {'simkl_id': 1},
                },
              ],
              'tv': [],
              'anime': [],
            });
          }
          return _json({'calendar': [], 'metadata': {}});
        }),
      ).home(force: true),
    );
    await tester.pumpWidget(const PotePlayApp());
    await tester.pump();
    await tester.pump();
    // Sem barra superior solta na Home (0.0.37): nada de
    // atualizar/busca/calendário/perfil no topo.
    expect(find.byTooltip('Atualizar'), findsNothing);
    expect(find.byTooltip('Busca'), findsNothing);
    expect(find.byTooltip('Calendário da semana'), findsNothing);
    // Catálogo padrão é anônimo; convite Simkl/TMDB mora no
    // banner rolável da Home (0.0.56), sem caixa de aviso.
    expect(find.text('Em alta'), findsOneWidget);
    expect(
      find.text('Faça login no Simkl para ver seu histórico e favoritos'),
      findsNothing,
    );
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Entrar no Simkl'), findsOneWidget);
    // Barra inferior virou ilha só de ícones (0.2.5): sem
    // NavigationBar nem rótulo embaixo, nome na legenda.
    expect(find.byType(NavigationBar), findsNothing);
    for (final label in [
      'Início',
      'Descobrir',
      'Minha Lista',
      'Meu calendário',
      'Canais',
      'Configurações',
    ]) {
      expect(find.byTooltip(label), findsWidgets, reason: label);
    }
    // Dispara o timer de salvamento da base local (2 s).
    await tester.pump(const Duration(seconds: 3));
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
    expect(
      const DiscoverFilters(
        type: 'tv',
        country: 'jp',
        network: 'netflix',
        year: 2010,
        yearIsDecade: true,
      ).path,
      '/tv/genres/all/all/jp/netflix/2010s/popular-this-month',
    );
    expect(
      const DiscoverFilters(type: 'anime', network: 'tv-tokyo').path,
      '/anime/genres/all/all/tv-tokyo/all/popular-this-month',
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
    // "Não adicionado": remove da lista/histórico sem temporadas.
    await api.removeFromLibrary(anime);
    expect(bodies['/sync/history/remove'], {
      'anime': [
        {
          'ids': {'simkl': 42, 'mal': '7'},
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
  test('minha lista: status x tipo da cópia local, delta no gate', () async {
    SharedPreferences.setMockInitialValues({
      'simkl_access_token': 'simkl_at_teste',
      'simkl_refresh_token': 'simkl_rt_teste',
      'simkl_token_expires_at': DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch,
    });
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    final requests = <Uri>[];
    var activitiesAll = '2026-12-14T10:00:00Z';
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((req) async {
        requests.add(req.url);
        if (req.url.path == '/sync/activities') {
          return _json({
            'all': activitiesAll,
            'anime': {'plantowatch': activitiesAll},
            'movies': {'plantowatch': '2026-12-14T10:00:00Z'},
            'tv_shows': {},
          });
        }
        if (req.url.queryParameters.containsKey('date_from')) {
          // Delta: só o anime novo que entrou na fila.
          return _json({
            'anime': [
              {
                'status': 'plantowatch',
                'added_at': '2026-12-15T10:00:00Z',
                'show': {
                  'title': 'Anime Novo',
                  'ids': {'simkl': 22},
                },
              },
            ],
          });
        }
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
          'shows': [],
        });
      }),
    );
    final all = await api.library('plantowatch', 'all');
    // Mais recente primeiro; tipo preservado p/ detalhe/ponte.
    expect(all.map((e) => e.title), ['Filme Na Fila', 'Anime Na Fila']);
    expect(all.last.endpointType, 'anime');
    expect(all.last.malId, '8');
    // Trocar tipo/status lê da cópia: nenhuma chamada nova.
    final onlyAnime = await api.library('plantowatch', 'anime');
    expect(onlyAnime.single.title, 'Anime Na Fila');
    expect(requests.length, 2);
    // Atualizar explícito com nada mexido: só o portão.
    await api.library('plantowatch', 'all', force: true);
    expect(requests.length, 3);
    expect(requests.last.path, '/sync/activities');
    // Balde mexeu fora daqui: portão + 1 delta com date_from.
    activitiesAll = '2026-12-15T10:00:00Z';
    final updated = await api.library('plantowatch', 'all', force: true);
    expect(updated.map((e) => e.title), [
      'Anime Novo',
      'Filme Na Fila',
      'Anime Na Fila',
    ]);
    expect(requests.length, 5);
    expect(requests.last.queryParameters['date_from'], '2026-12-14T10:00:00Z');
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
    // Tema Vidro descartado: quem estava em vidro migra pro
    // Material e as chaves antigas são removidas.
    final prefs0 = await SharedPreferences.getInstance();
    expect(prefs0.getString('ui_style'), isNull);
    expect(settings.palette.name, 'Dracula');
    expect(settings.themeMode.name, 'light');
    expect(settings.layout, LayoutMode.pc);
    expect(palettes.length, 10);
    final dark = settings.theme(Brightness.dark);
    expect(dark.scaffoldBackgroundColor, const Color(0xFF282A36));
    settings.setPalette('verde');
    final prefs = await SharedPreferences.getInstance();
    await Future<void>.delayed(Duration.zero);
    expect(prefs.getString('palette'), 'verde');
  });

  test(
    'perfis: padrão adulto, criar infantil com PIN, filtro e troca',
    () async {
      // Instalação existente (perfil salvo): app zerado sem
      // usuário fantasma é a leva 0.0.58, testada à parte —
      // aqui o primeiro create é o segundo usuário.
      SharedPreferences.setMockInitialValues({
        'profiles_v1': jsonEncode([
          const Profile(id: 'padrao', name: 'Principal').toJson(),
        ]),
        'active_profile': 'padrao',
      });
      final store = ProfileStore();
      await store.load();
      expect(store.profiles.length, 1);
      expect(store.active.kid, isFalse);
      expect(store.needsFirstProfile, isFalse);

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
      expect(kid.allowsItem(adult), isFalse);
      expect(kid.allowsItem(teen), isFalse);
      expect(kid.allowsItem(livre), isTrue);
      final unknown = MediaItem.fromSimkl({
        'title': 'Sem classificação',
        'endpoint_type': 'movies',
        'ids': {'simkl_id': 12},
      });
      expect(kid.allowsItem(unknown), isFalse);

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
    },
  );

  test('extensão: manifest, instalação e fontes com mock', () async {
    final requested = <String>[];
    final client = MockClient((req) async {
      requested.add(req.url.path);
      if (req.url.path.endsWith('/manifest.json')) {
        return _json({
          'id': 'com.exemplo.fontes',
          'name': 'Fontes Exemplo',
          'version': '1.2.3',
          'description': 'Extensão de teste',
          'types': ['movie', 'series'],
          'resources': [
            {
              'name': 'stream',
              'types': ['movie', 'series'],
              'idPrefixes': ['tt', 'kitsu'],
            },
            'catalog',
          ],
          'catalogs': [
            {'type': 'movie', 'id': 'top', 'name': 'Top'},
          ],
        });
      }
      if (req.url.path.contains('/stream/series/')) {
        // Só responde no formato temporada (TVDB), não no corrido.
        if (Uri.decodeComponent(req.url.path).contains('tt999:2:1')) {
          return _json({
            'streams': [
              {
                'name': 'Exemplo 1080p',
                'title': 'Episódio 1080p\n👤 42 💾 1.4 GB',
                'infoHash': '0123456789abcdef0123456789abcdef01234567',
                'fileIdx': 0,
              },
              {
                'name': 'HTTP direto',
                'title': 'Episódio via HTTP',
                'url': 'https://exemplo.invalid/video.mp4',
              },
            ],
          });
        }
        return _json({'streams': []});
      }
      if (req.url.path.contains('/catalog/')) {
        return _json({
          'metas': [
            {'id': 'tt1', 'type': 'movie', 'name': 'Filme'},
          ],
        });
      }
      if (req.url.path.contains('/meta/')) {
        return _json({
          'meta': {'id': 'tt1', 'type': 'movie', 'name': 'Filme'},
        });
      }
      return _json({}, 404);
    });
    final store = AddonStore(StremioClient(client));
    // Normalização do endereço colado pelo usuário.
    final addon = await store.install('stremio://exemplo.invalid/addon');
    expect(addon.manifestUrl, 'https://exemplo.invalid/addon/manifest.json');
    expect(addon.manifest.name, 'Fontes Exemplo');
    expect(addon.manifest.supports('stream', 'series', 'tt999:2:1'), isTrue);
    expect(addon.manifest.supports('stream', 'series', 'mal:1:1'), isFalse);

    // Persistência local.
    final reloaded = AddonStore(StremioClient(client));
    await reloaded.load();
    expect(reloaded.addons.single.manifest.id, 'com.exemplo.fontes');

    // Anime corrido x temporada: tenta kitsu:25, depois imdb T2E1.
    const anime = MediaItem(
      title: 'Anime Teste',
      endpointType: 'anime',
      animeType: 'tv',
      ids: {'imdb': 'tt999', 'kitsu': '555', 'mal': '777'},
    );
    const ep = EpisodeItem(number: 25, tvdbSeason: 2, tvdbEpisode: 1);
    expect(streamIdCandidates(anime, ep), [
      'kitsu:555:25',
      'tt999:2:1',
      'tt999:1:25',
      'mal:777:25',
    ]);
    final result = await store.fetchSources(anime, ep);
    expect(result.sources.length, 2);
    final p2p = result.sources.first;
    expect(p2p.isP2p, isTrue);
    expect(p2p.seeders, 42);
    expect(p2p.sizeLabel, '1.4 GB');
    final httpSource = result.sources.last;
    expect(httpSource.isP2p, isFalse);
    expect(httpSource.seeders, isNull);
    expect(requested.any((p) => p.contains('kitsu')), isTrue);

    // catalog/meta do protocolo.
    final metas = await store.client.catalog(addon, 'movie', 'top');
    expect(metas.single['name'], 'Filme');
    final meta = await store.client.meta(addon, 'movie', 'tt1');
    expect(meta?['name'], 'Filme');
  });

  testWidgets('atalho Ctrl+K abre a busca', (tester) async {
    await tester.pumpWidget(const PotePlayApp());
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Filme, série ou anime…'), findsOneWidget);
  });

  test('progresso do player salva, retoma e limpa no fim', () async {
    SharedPreferences.setMockInitialValues({});
    const item = MediaItem(title: 'Filme', simklId: 42);
    await PlaybackProgress.save(
      item,
      null,
      const Duration(minutes: 20),
      const Duration(hours: 2),
    );
    expect(
      await PlaybackProgress.load(item, null),
      const Duration(minutes: 20),
    );
    // Passou de 95%: limpa pra próxima vez começar do zero.
    await PlaybackProgress.save(
      item,
      null,
      const Duration(hours: 1, minutes: 59),
      const Duration(hours: 2),
    );
    expect(await PlaybackProgress.load(item, null), isNull);
    // Episódio tem chave própria.
    const ep = EpisodeItem(number: 3, season: 1);
    expect(
      PlaybackProgress.keyFor(item, ep),
      isNot(PlaybackProgress.keyFor(item, null)),
    );
  });

  test('fontes em streaming, hierarquia e configurável', () async {
    SharedPreferences.setMockInitialValues({});
    final order = <String>[];
    final client = MockClient((req) async {
      final host = req.url.host;
      if (req.url.path.endsWith('/manifest.json')) {
        return _json({
          'id': 'com.$host',
          'name': host,
          'types': ['movie'],
          'resources': ['stream'],
          'behaviorHints': {'configurable': host == 'a.invalid'},
        });
      }
      order.add(host);
      // A lenta responde depois; no sequencial ela vai primeiro mesmo.
      if (host == 'a.invalid') {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return _json({
        'streams': [
          {'name': host, 'url': 'https://$host/v.mp4'},
        ],
      });
    });
    final store = AddonStore(StremioClient(client));
    await store.install('https://a.invalid/manifest.json');
    await store.install('https://b.invalid/manifest.json');
    expect(store.addons.first.manifest.configurable, isTrue);
    expect(store.addons.first.configureUrl, 'https://a.invalid/configure');

    const movie = MediaItem(title: 'Filme', ids: {'imdb': 'tt1'});
    // Sequencial: lotes na ordem da hierarquia.
    final batches = await store
        .fetchSourcesStream(movie, null, SourceSearchMode.sequential)
        .toList();
    expect(batches.map((b) => b.addon.manifest.name), [
      'a.invalid',
      'b.invalid',
    ]);
    expect(batches.last.done, 2);
    expect(order, ['a.invalid', 'b.invalid']);

    // Reordenar muda a prioridade.
    await store.move(store.addons.last, -1);
    expect(store.addons.first.manifest.name, 'b.invalid');
    final result = await store.fetchSources(movie);
    expect(result.sources.first.addonName, 'b.invalid');

    // Reinstalar reconhece e atualiza sem duplicar.
    final prepared = await store.prepareInstall(
      'https://a.invalid/manifest.json',
    );
    expect(prepared.existing, isNotNull);
    final updated = await store.installPrepared(
      prepared.url,
      prepared.manifest,
    );
    expect(updated.updated, isTrue);
    expect(store.addons.length, 2);
  });

  testWidgets('configurações em categorias, busca e sem client_id editável', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
    // Lista de categorias agrupada com descrição+estado; duas
    // colunas na janela larga. A lista rola: confere o topo e
    // rola até o fim conferindo o resto.
    expect(find.text('CONTA E PERFIS'), findsOneWidget);
    for (final title in ['Perfis', 'Contas', 'Aparência']) {
      expect(find.text(title), findsWidgets, reason: title);
    }
    await tester.scrollUntilVisible(
      find.text('Sobre'),
      200,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      ),
    );
    for (final title in ['Canais', 'Extensões', 'Sobre']) {
      expect(find.text(title), findsWidgets, reason: title);
    }
    await tester.scrollUntilVisible(
      find.text('Player e fontes'),
      -200,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Localização'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Contas'),
      -200,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      ),
    );
    // Resumo do cartão de Contas na grade.
    expect(find.textContaining('Simkl'), findsWidgets);
    // Contas: seções Conta do app / Simkl / TMDB; sem
    // Avançado/client_id editável (fixo embutido, decisão
    // do Leandro 15/12/2026).
    expect(find.text('Sinopse e elenco'), findsNothing);
    await Scrollable.ensureVisible(
      tester.element(find.text('Contas').first),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contas').first);
    await tester.pumpAndSettle();
    expect(find.text('Conta do app'), findsOneWidget);
    expect(find.text('Conta Simkl'), findsOneWidget);
    expect(find.text('Conta TMDB'), findsOneWidget);
    expect(find.text('Avançado'), findsNothing);
    expect(find.textContaining('client_id'), findsNothing);
    // Pasta aberta é tela própria: a busca mora na grade
    // (linha do título); aqui ficam os campos das contas
    // (chave TMDB, Client ID/token AniList, Trakt).
    expect(find.byType(TextField), findsWidgets);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    // Busca filtra as categorias da grade.
    await tester.enterText(find.byType(TextField).first, 'paleta');
    await tester.pump();
    expect(find.text('Aparência'), findsWidgets);
    expect(find.text('Canais'), findsNothing);
  });

  testWidgets('extensões gerencia direto nas configurações, loja no topo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Extensões'),
      200,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      ),
    );
    await Scrollable.ensureVisible(tester.element(find.text('Extensões').first), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extensões').first);
    await tester.pumpAndSettle();
    // Sem camada intermediária: nada de botão Gerenciar, o
    // gerenciador já está na tela (instalar por endereço etc.).
    expect(find.text('Gerenciar'), findsNothing);
    expect(find.byType(ExtensionsManager), findsOneWidget);
    expect(find.text('Endereço da extensão'), findsOneWidget);
    // Repositórios NÃO moram mais aqui: foram pra dentro da loja.
    expect(find.text('Repositórios de extensões'), findsNothing);
    // Botão Loja abre a tela própria da lojinha; sem nada
    // configurado, o campo de adicionar mora lá dentro.
    expect(find.text('Loja'), findsOneWidget);
    await tester.tap(find.text('Loja'));
    await tester.pumpAndSettle();
    expect(find.byType(AddonStorePage), findsOneWidget);
    expect(
      find.text('Nenhuma loja ou repositório configurado'),
      findsOneWidget,
    );
    expect(find.text('Endereço da loja ou do repositório'), findsOneWidget);
    expect(find.text('Buscar na loja'), findsOneWidget);
    expect(find.text('Todas'), findsOneWidget);
  });

  test('player externo: args do mpv/vlc levam headers e posição', () {
    final mpv = mpvArgs(
      url: 'https://exemplo/video.m3u8',
      title: 'Filme',
      headers: const {'Referer': 'https://exemplo/'},
      start: const Duration(minutes: 12),
      audioLang: 'pt,jpn',
      subLang: 'pt',
    );
    expect(mpv, contains('--start=720'));
    expect(mpv.any((a) => a.startsWith('--http-header-fields=')), isTrue);
    expect(mpv.any((a) => a.contains('Referer: https://exemplo/')), isTrue);
    expect(mpv.last, 'https://exemplo/video.m3u8');
    final vlc = vlcArgs(
      url: 'https://exemplo/video.m3u8',
      title: 'Filme',
      headers: const {'Referer': 'https://exemplo/'},
      start: const Duration(minutes: 12),
    );
    expect(vlc, contains('--start-time=720'));
    expect(vlc, contains('--http-referrer=https://exemplo/'));
  });

  test('auditoria mpv: framedrop/skiploopfilter só TV fraca e Leve', () {
    final src = File('lib/player.dart').readAsStringSync();
    // PC Automático: framedrop só no vo, sem skiploopfilter.
    expect(
      src.contains(
        "if (!AppSettings.weakDevice || alta)\n        'framedrop': leve ? 'decoder+vo' : 'vo'",
      ),
      isTrue,
    );
    // TV fraca (0.1.6): descarte decoder+vo e skiploopfilter nonkey
    // só dentro do bloco da TV; Leve usa 'all'.
    expect(src.contains('if (AppSettings.weakDevice && !alta)'), isTrue);
    expect(src.contains("'vd-lavc-skiploopfilter': 'nonkey'"), isTrue);
    expect(src.contains("'vd-lavc-skiploopfilter': 'all'"), isTrue);
    expect(src.contains("'video-sync': appSettings.videoSync"), isTrue);
  });

  testWidgets(
    'detalhe: sem outdoor, gênero depois da sinopse, emissora embaixo',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      const item = MediaItem(
        title: 'Nine to Six',
        endpointType: 'tv',
        fanartPath: '2/def',
        posterPath: '1/abc',
        network: 'SBS',
        genres: ['Comedy'],
        overview: 'Sinopse.',
      );
      await tester.pumpWidget(const MaterialApp(home: DetailPage(item: item)));
      await tester.pump();
      // Backdrop é a arte da obra com fade (0.2.3), sem faixa
      // sólida atrás do título.
      final poster = tester.getRect(
        find.byKey(const ValueKey('detail-poster')),
      );
      // Gêneros depois da sinopse, largura cheia (desenho
      // 23/12/2026) — não mais ao lado do pôster. Emissora
      // na seção unificada Onde assistir, fora do pôster.
      final sinopse = tester.getRect(find.text('Sinopse.'));
      // Assistir visível sem rolar numa janela 1280x800.
      expect(tester.getRect(find.text('Assistir')).bottom, lessThan(800));
      // Gênero abaixo da dobra no redesenho: rola até ele.
      await tester.scrollUntilVisible(
        find.text('Comedy'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('detail-pc-center-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump();
      final comedyWide = tester.getRect(find.text('Comedy'));
      // 3 colunas: gênero na central, à direita do pôster fixo.
      expect(comedyWide.left, greaterThan(poster.right));
      expect(sinopse.top, greaterThan(poster.top));

      // Estreito: mesmo padrão, sem outdoor.
      tester.view.physicalSize = const Size(400, 800);
      await tester.pump();
      final posterEstreito = tester.getRect(
        find.byKey(const ValueKey('detail-poster')),
      );
      await tester.scrollUntilVisible(
        find.text('Comedy'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('detail-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump();
      final comedy = tester.getRect(find.text('Comedy'));
      expect(comedy.left, lessThan(posterEstreito.right));
    },
  );

  testWidgets('fontes: painel com recarregar, reutiliza busca feita', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const item = MediaItem(title: 'Filme Painel', ids: {'imdb': 'tt123'});
    // Painel compacto como o do player: largura fixa, altura
    // limitada, botão Recarregar e fechar presentes.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: SizedBox(
              width: 440,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 500),
                child: SourcesPanel(item: item, onClose: () {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Recarregar fontes'), findsOneWidget);
    expect(find.byTooltip('Fechar'), findsOneWidget);
    expect(find.textContaining('Fontes · Filme Painel'), findsOneWidget);
    // Sem extensões instaladas no teste: convite pra instalar,
    // sem erro e sem folha modal.
    expect(find.text('Instalar extensão'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('sidebar PC: configurações separada no fundo da coluna', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Coluna é escolha explícita; padrão virou barra no topo.
    appSettings.navPlacement = NavPlacement.left;
    addTearDown(() => appSettings.navPlacement = NavPlacement.top);
    await tester.pumpWidget(const MaterialApp(home: Shell()));
    await tester.pump();
    final canais = tester.getCenter(find.byTooltip('Canais'));
    final config = tester.getCenter(find.byTooltip('Configurações'));
    // Ilhas próprias (0.2.5): Configurações na ilha do canto
    // de baixo, destinos na ilha central.
    expect(config.dy, greaterThan(canais.dy));
    expect(config.dy - canais.dy, lessThan(320));
  });

  testWidgets('troca de aba mantém o estado (sem recarregar a página)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Shell()));
    await tester.pump();
    await tester.tap(find.byTooltip('Descobrir'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'yumi');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byTooltip('Canais'));
    await tester.pump();
    await tester.tap(find.byTooltip('Descobrir'));
    await tester.pump();
    // IndexedStack com ValueKey(_index) recriava a página e
    // apagava busca/filtros/rolagem a cada troca (delay +
    // spinner de novo). O estado tem que sobreviver.
    expect(find.text('yumi'), findsOneWidget);
  });

  test('preto AMOLED: fundo preto puro, destaque da paleta intacto', () {
    final s = AppSettings()..paletteId = 'dracula';
    final normal = s.theme(Brightness.dark);
    expect(normal.scaffoldBackgroundColor, const Color(0xFF282A36));
    s.amoledBlack = true;
    final amoled = s.theme(Brightness.dark);
    expect(amoled.scaffoldBackgroundColor, Colors.black);
    expect(amoled.colorScheme.surface, Colors.black);
    expect(amoled.colorScheme.primary, normal.colorScheme.primary);
    // No claro o AMOLED não mexe em nada.
    expect(
      s.theme(Brightness.light).scaffoldBackgroundColor,
      isNot(Colors.black),
    );
  });
}

void _regressaoVo() {
  // Regressão 0.0.16: 'vo': 'gpu' fazia o libmpv abrir janela
  // própria. O vídeo tem que ficar embutido (vo=libmpv do media_kit).
  test('player não força vo (vídeo embutido, sem janela externa)', () {
    final src = File('lib/player.dart').readAsStringSync();
    expect(src.contains("'vo':"), isFalse);
    expect(src.contains('"vo":'), isFalse);
  });

  // Regressão FPS picotando embutido (0.0.17): zero-copy
  // (auto-safe/auto) não presta com a textura do media_kit no
  // Linux; o padrão tem que ser copy-back.
  test('decodificador: aparelho fraco limita threads, sem cópia forçada', () {
    final src = File('lib/settings.dart').readAsStringSync();
    expect(src.contains("DecoderMode.gpuSafe => 'auto-copy'"), isTrue);
    final player = File('lib/player.dart').readAsStringSync();
    // 0.2: capacidade é weakDevice (TV fraca ou celular fraco),
    // não qualquer TV; Media3 é o caminho da TV e libmpv não
    // volta pra mediacodec-copy como reserva automática.
    expect(
      player.contains("'vd-lavc-threads': AppSettings.weakDevice ? '2' : '0'"),
      isTrue,
    );
    expect(player.contains("'framedrop': leve ? 'decoder+vo' : 'vo'"), isTrue);
  });
}

void detailEpisodeColumnTests() {
  test(
    'temporadas: ordem crescente, anime é Temporada 1, especiais por último',
    () {
      final groups = episodeSeasonGroups(const [
        EpisodeItem(number: 1, season: 3),
        EpisodeItem(number: 1),
        EpisodeItem(number: 2, season: 2),
        EpisodeItem(number: 1, isSpecial: true),
      ]);
      expect(groups.keys.toList(), [
        'Temporada 1',
        'Temporada 2',
        'Temporada 3',
        'Especiais',
      ]);
    },
  );

  test('chips de temporada: recolhido cabe em 2 linhas', () {
    final labels = [for (var i = 1; i <= 20; i++) 'Temporada $i'];
    final visible = visibleSeasonChips(labels, 348);
    expect(visible, lessThan(20));
    expect(visible, greaterThanOrEqualTo(4));
    expect(visibleSeasonChips(const ['Temporada 1'], 348), 1);
  });

  testWidgets('coluna PC: temporadas, mostrar mais/menos, lista da temporada', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final episodes = [
      for (var season = 1; season <= 15; season++)
        EpisodeItem(number: 1, season: season, title: 'Estreia $season'),
      const EpisodeItem(number: 2, season: 1, title: 'Segundo'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 380,
              child: DetailEpisodeColumn(
                episodes: episodes,
                watched: const {},
                busy: const {},
                loggedIn: false,
                onTapEpisode: (_, [_, _]) {},
                onToggleEpisode: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // Recolhido: Temporada 1 visível, última escondida, busca presente.
    expect(find.text('Temporada 1'), findsOneWidget);
    expect(find.text('Temporada 15'), findsNothing);
    expect(find.byTooltip('Buscar temporada'), findsOneWidget);
    expect(find.text('2. Segundo'), findsOneWidget);
    // Expandir mostra todas + Mostrar menos.
    await tester.tap(find.text('Mostrar mais'));
    await tester.pump();
    expect(find.text('Temporada 15'), findsOneWidget);
    expect(find.text('Mostrar menos'), findsOneWidget);
    // Selecionar recolhe sozinho e troca a lista.
    await tester.tap(find.text('Temporada 15'));
    await tester.pump();
    expect(find.text('Mostrar menos'), findsNothing);
    expect(find.text('1. Estreia 15'), findsOneWidget);
    expect(find.text('2. Segundo'), findsNothing);
  });
}
