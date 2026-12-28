// Correções pós-0.0.46 (sem fechar versão): auth refresh,
// fila pendente, settings, disk_cache, base local, canais,
// calendário/cota/CDN do Simkl e perfis corrompidos.
import 'dart:convert';
import 'dart:io' show Directory, File, GZipCodec;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/app_version.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/disk_cache.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

Future<SimklAuth> _authWith(
  Future<http.Response> Function(http.Request) handler, {
  bool expired = true,
}) async {
  SharedPreferences.setMockInitialValues({
    'simkl_access_token': 'at_velho',
    'simkl_refresh_token': 'rt_velho',
    'simkl_token_expires_at': DateTime.now()
        .add(expired ? const Duration(hours: -1) : const Duration(days: 1))
        .millisecondsSinceEpoch,
  });
  final auth = SimklAuth(client: MockClient(handler));
  await auth.load();
  return auth;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SimklApi.clearCachesForTest();
    LocalBase.clearForTest();
  });
  tearDown(LocalBase.clearForTest);

  group('auth refresh', () {
    test('transitório (500/rede) mantém a sessão guardada', () async {
      var auth = await _authWith((_) async => _json({'error': 'x'}, 500));
      expect(await auth.refresh('c'), isNull);
      expect(auth.isLoggedIn, isTrue);
      var prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('simkl_refresh_token'), 'rt_velho');

      auth = await _authWith((_) async => throw http.ClientException('rede'));
      expect(await auth.refresh('c'), isNull);
      expect(auth.isLoggedIn, isTrue);
      prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('simkl_refresh_token'), 'rt_velho');
    });

    test('invalid_grant/401 confirmado desloga e apaga', () async {
      var auth = await _authWith(
        (_) async => _json({'error': 'invalid_grant'}, 400),
      );
      expect(await auth.refresh('c'), isNull);
      expect(auth.isLoggedIn, isFalse);
      var prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('simkl_refresh_token'), isNull);

      auth = await _authWith((_) async => _json({'error': 'nope'}, 401));
      expect(await auth.refresh('c'), isNull);
      expect(auth.isLoggedIn, isFalse);
      prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('simkl_access_token'), isNull);
    });

    test('refresh sem rotação mantém o refresh; app-version atual', () async {
      Uri? seen;
      final auth = await _authWith((req) async {
        seen = req.url;
        return _json({'access_token': 'at_novo', 'expires_in': 3600});
      });
      expect(await auth.refresh('c'), 'at_novo');
      expect(seen?.queryParameters['app-version'], appVersion);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('simkl_refresh_token'), 'rt_velho');
      expect(prefs.getString('simkl_access_token'), 'at_novo');
    });

    test('resposta incompleta não muta os tokens guardados', () async {
      final auth = await _authWith((_) async => _json({'expires_in': 3600}));
      expect(await auth.refresh('c'), isNull);
      expect(auth.isLoggedIn, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('simkl_access_token'), 'at_velho');
      expect(prefs.getString('simkl_refresh_token'), 'rt_velho');
    });
  });

  group('fila pendente', () {
    const anime = MediaItem(
      title: 'Anime',
      endpointType: 'anime',
      simklId: 42,
      ids: {'mal': '7'},
    );

    test('sessão expirada pausa mantendo; not_found guarda pra parear', () async {
      final auth = await _authWith(
        (_) async => _json({'error': 'x'}, 500), // refresh transitório
        expired: false,
      );
      var mode = 'offline';
      final api = SimklApi(
        'c',
        auth: auth,
        delay: (_) async {},
        client: MockClient((req) async {
          if (mode == 'offline') return _json({}, 500);
          if (mode == 'expired') return _json({}, 401);
          return _json({
            'not_found': {
              'anime': [
                {
                  'ids': {'simkl': 42},
                },
              ],
            },
          }, 201);
        }),
      );
      await api.setListStatus(anime, 'watching');
      expect(await api.pendingChanges(), hasLength(1));

      // Access vence e o refresh falha transitório: 401 na escrita.
      mode = 'expired';
      // Força expiração recarregando o auth com access vencido.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        'simkl_token_expires_at',
        DateTime.now()
            .subtract(const Duration(hours: 1))
            .millisecondsSinceEpoch,
      );
      await auth.load();
      expect(await api.flushPending(), 0);
      expect(await api.pendingChanges(), hasLength(1)); // pausou, manteve
      expect(auth.isLoggedIn, isTrue);

      // Sessão volta, mas o título ainda não existe no Simkl:
      // guarda pra parear depois, sem descartar a edição.
      await prefs.setInt(
        'simkl_token_expires_at',
        DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
      );
      await auth.load();
      mode = 'notfound';
      expect(await api.flushPending(), 0);
      expect(await api.pendingChanges(), hasLength(1));
    });

    test('forceSync não tenta subir a fila duas vezes', () async {
      final auth = await _authWith((_) async => _json({}), expired: false);
      var posts = 0;
      final api = SimklApi(
        'c',
        auth: auth,
        delay: (_) async {},
        client: MockClient((req) async {
          if (req.url.path == '/sync/add-to-list') {
            posts++;
            return _json({}, 500);
          }
          if (req.url.path == '/sync/activities') {
            return _json({
              'all': '2026-12-14T10:00:00Z',
              'movies': {},
              'tv_shows': {},
              'anime': {},
            });
          }
          return _json({'movies': [], 'shows': [], 'anime': []});
        }),
      );
      await api.setListStatus(anime, 'watching');
      expect(posts, 1);
      await api.forceSync();
      expect(posts, 2); // um flush só, sem repetir na releitura
      expect(await api.pendingChanges(), hasLength(1));
    });

    test('carga simultânea da fila divide o mesmo resultado', () async {
      final auth = await _authWith((_) async => _json({}), expired: false);
      final api = SimklApi(
        'c',
        auth: auth,
        delay: (_) async {},
        client: MockClient((_) async => _json({}, 500)),
      );
      await api.setListStatus(anime, 'watching');
      SimklApi.clearCachesForTest(); // força reler do disco
      final both = await Future.wait([
        api.pendingChanges(),
        api.pendingChanges(),
      ]);
      expect(both[0], hasLength(1));
      expect(both[1], hasLength(1));
    });
  });

  group('settings e perfis', () {
    test('idioma primário Nenhum persiste', () async {
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      expect(settings.audioPrimary, 'pt');
      settings.setAudioPrimary(null);
      settings.setSubPrimary(null);
      await Future<void>.delayed(Duration.zero);

      final other = AppSettings();
      await other.loadForProfile('padrao');
      expect(other.audioPrimary, isNull);
      expect(other.subPrimary, isNull);
    });

    test('perfis corrompidos não derrubam a abertura', () async {
      SharedPreferences.setMockInitialValues({'profiles_v1': '{lixo'});
      final store = ProfileStore();
      await store.load();
      expect(store.profiles.single.id, ProfileStore.defaultId);

      SharedPreferences.setMockInitialValues({
        'profiles_v1': jsonEncode([
          {'id': 'p1', 'name': 'Bom'},
          {'id': 'p2', 'ageCeiling': 'não-é-número'},
          'nem-mapa',
        ]),
        'active_profile': 'p1',
      });
      await store.load();
      expect(store.profiles.map((p) => p.id), ['p1']);
      expect(store.activeId, 'p1');
    });
  });

  group('disk_cache', () {
    late Directory dir;
    DiskCache make() => DiskCache(
      directory: () async => dir,
      freeBytes: (_) async => 1024 * 1024,
      config: () => const DiskCacheConfig(percent: 10, capMb: 50),
      reserveBytes: 0,
      touchInterval: Duration.zero,
    );
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('poteplay-cache-fix');
    });
    tearDown(() async => dir.delete(recursive: true));

    test('prioridade é relida do índice entre instâncias', () async {
      final chunk = 'x' * (40 * 1024);
      await make().put('local-base-chunk-0', chunk, priority: 1);
      final outra = make();
      await outra.put('poster|a', chunk);
      await outra.put('poster|b', chunk);
      expect(await outra.get('local-base-chunk-0'), isNotNull);
    });

    test('sobrescrita conta o tamanho cheio na eviction', () async {
      final cache = make();
      await cache.put('a', 'x' * (40 * 1024));
      await cache.put('b', 'x' * (40 * 1024));
      await cache.put('a', 'y' * (70 * 1024));
      final usage = await cache.usage();
      expect(usage.$1, lessThanOrEqualTo(usage.$2));
      expect(await cache.get('b'), isNull);
      expect((await cache.get('a'))?.$1.length, 70 * 1024);
    });

    test('clear/trim preservam pessoal e base; órfão sai', () async {
      final cache = make();
      await cache.put('personal|v1|escopo', 'biblioteca');
      await cache.put('watch|escopo|anime|1', 'estado');
      await cache.put('local-base-v2', 'base', priority: 1);
      await cache.put('poster|a', 'capa');
      await File('${dir.path}/orfao.json').writeAsString('lixo');
      await File('${dir.path}/meio.tmp').writeAsString('lixo');
      await cache.clear();
      expect((await cache.get('personal|v1|escopo'))?.$1, 'biblioteca');
      expect((await cache.get('watch|escopo|anime|1'))?.$1, 'estado');
      expect((await cache.get('local-base-v2'))?.$1, 'base');
      expect(await cache.get('poster|a'), isNull);
      expect(await File('${dir.path}/orfao.json').exists(), isFalse);
      expect(await File('${dir.path}/meio.tmp').exists(), isFalse);
    });
  });

  group('base local', () {
    test('id exato casa antes do nome; status pessoal não entra', () async {
      await localBase.remember([
        const MediaItem(
          title: 'Homônimo',
          endpointType: 'movies',
          simklId: 1,
          year: 2020,
          rating: 5,
          status: 'watching',
        ),
        const MediaItem(
          title: 'Homônimo',
          endpointType: 'movies',
          simklId: 2,
          year: 2020,
          rating: 6,
        ),
      ]);
      expect(localBase.size, 2);
      await localBase.remember([
        const MediaItem(
          title: 'Homônimo',
          endpointType: 'movies',
          simklId: 2,
          year: 2020,
          rating: 9,
          status: 'completed',
        ),
      ]);
      expect(localBase.size, 2);
      final found = await localBase.search('homonimo', 'movie');
      final byId = {for (final e in found) e.simklId: e};
      expect(byId[1]?.rating, 5);
      expect(byId[2]?.rating, 9); // campo mutável: item novo vence
      expect(found.every((e) => e.status == null), isTrue);
    });
  });

  group('canais', () {
    test('M3U: aspas simples, vírgula em atributo e no nome', () {
      final channels = parseM3u('''
#EXTM3U
#EXTINF:-1 tvg-id='a.br' group-title='Filmes, Ação',Filme, Parte 2
https://x/filme.m3u8
''');
      expect(channels.single.tvgId, 'a.br');
      expect(channels.single.group, 'Filmes, Ação');
      expect(channels.single.name, 'Filme, Parte 2');
    });

    test('XMLTV: HHMM sem segundos e sem fuso = local', () {
      final epg = Epg.parse('''
<tv><channel id="a"><display-name>A</display-name></channel>
<programme start="202612142030" stop="202612142130" channel="a"><title>X</title></programme>
<programme start="20261214203000 -0300" stop="20261214213000 -0300" channel="a"><title>Y</title></programme>
</tv>''');
      final list = epg.byChannel['a']!;
      expect(list[0].start, DateTime(2026, 12, 14, 20, 30));
      expect(list[0].start.isUtc, isFalse);
      expect(list[1].start, DateTime.utc(2026, 12, 14, 23, 30).toLocal());
    });

    test(
      'setEpgUrl vazio limpa a grade; removePlaylist limpa órfãos',
      () async {
        final store = ChannelStore(
          MockClient((_) async => http.Response('<tv></tv>', 200)),
        );
        final playlist = await store.addFromText(
          'Teste',
          '#EXTM3U\n#EXTINF:-1,Globo\nhttps://x/globo.m3u8\n',
        );
        final channel = playlist.channels.single;
        await store.toggleFavorite(channel);
        await store.setNumber(channel, 7);
        await store.setEpgUrl('https://x/epg.xml');
        expect(store.epg, isNotNull);
        await store.setEpgUrl('');
        expect(store.epg, isNull);
        expect(store.epgUrl, isEmpty);

        await store.removePlaylist(playlist);
        expect(store.favorites, isEmpty);
        expect(store.customNumbers, isEmpty);
      },
    );

    test('addFromUrl aceita .m3u.gz', () async {
      final gz = GZipCodec().encode(
        utf8.encode('#EXTM3U\n#EXTINF:-1,Globo\nhttps://x/g.m3u8\n'),
      );
      final store = ChannelStore(
        MockClient((_) async => http.Response.bytes(gz, 200)),
      );
      final playlist = await store.addFromUrl('Gz', 'https://x/lista.m3u.gz');
      expect(playlist.channels.single.name, 'Globo');
    });

    test('EPG curto Xtream: base64 sem padding', () {
      String b64(String s) => base64.encode(utf8.encode(s)).replaceAll('=', '');
      final result = parseXtreamShortEpg({
        'epg_listings': [
          {'title': b64('Jornal da Noite')},
          {'title': b64('Novela')},
        ],
      });
      expect(result.now, 'Jornal da Noite');
      expect(result.next, 'Novela');
    });

    test('Stalker: token inválido renova e ordered_list pagina', () async {
      var handshakes = 0;
      final store = ChannelStore(
        MockClient((req) async {
          final q = req.url.queryParameters;
          if (q['action'] == 'handshake') {
            handshakes++;
            return _json({
              'js': {'token': 'token$handshakes'},
            });
          }
          if (req.headers['Authorization'] == 'Bearer token1' &&
              q['action'] == 'get_genres') {
            return http.Response('{}', 401);
          }
          if (q['action'] == 'get_genres') {
            return _json({
              'js': [
                {'id': '1', 'title': 'Abertos'},
              ],
            });
          }
          if (q['action'] == 'get_all_channels') {
            return _json({
              'js': {'data': []},
            });
          }
          if (q['action'] == 'get_ordered_list') {
            final page = int.parse(q['p']!);
            Map<String, dynamic> ch(int n) => {
              'id': '$n',
              'name': 'Canal $n',
              'cmd': 'ffmpeg http://x/$n',
              'tv_genre_id': '1',
              'number': '$n',
            };
            return _json({
              'js': {
                'total_items': 3,
                'max_page_items': 2,
                'data': page == 1 ? [ch(1), ch(2)] : [ch(3)],
              },
            });
          }
          return _json({'js': {}});
        }),
      );
      final playlist = await store.addStalker(
        'Portal',
        'http://portal.exemplo',
        '00:1A:79:00:00:01',
      );
      expect(handshakes, 2); // token1 recusado -> handshake novo
      expect(playlist.channels.map((c) => c.name), [
        'Canal 1',
        'Canal 2',
        'Canal 3',
      ]);
      expect(playlist.channels.first.group, 'Abertos');
    });
  });

  group('simkl calendário/cota/cdn', () {
    test('calendário: fim da janela é exclusivo', () {
      Map<String, dynamic> data(String date) => {
        'calendar': [
          {
            'simkl_id': 1,
            'date': date,
            'episode': {'episode': 1},
          },
        ],
        'metadata': {
          '1': {
            'title': 'Anime',
            'ids': {'simkl': 1},
          },
        },
      };
      final now = DateTime(2026, 12, 14, 10);
      final inside = SimklApi.parseCalendarWeek(
        data(DateTime(2026, 12, 20, 23, 59).toUtc().toIso8601String()),
        now,
      );
      final atEnd = SimklApi.parseCalendarWeek(
        data(DateTime(2026, 12, 21).toUtc().toIso8601String()),
        now,
      );
      expect(inside, hasLength(1));
      expect(atEnd, isEmpty);
    });

    test('cota: leitura de outro dia (leste dos EUA) não vale', () {
      // 23:30 EST de 16/12 -> 00:30 EST de 17/12: reset no meio.
      expect(
        SimklApi.quotaReadingIsCurrent(
          DateTime.utc(2026, 12, 17, 4, 30),
          DateTime.utc(2026, 12, 17, 5, 30),
        ),
        isFalse,
      );
      expect(
        SimklApi.quotaReadingIsCurrent(
          DateTime.utc(2026, 12, 17, 6),
          DateTime.utc(2026, 12, 17, 20),
        ),
        isTrue,
      );
    });

    test('CDN: pedidos simultâneos dividem um download', () async {
      var downloads = 0;
      final api = SimklApi(
        'c',
        delay: (_) async {},
        client: MockClient((req) async {
          downloads++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return _json({'calendar': [], 'metadata': {}});
        }),
      );
      await Future.wait([api.calendarWeek(), api.calendarWeek()]);
      expect(downloads, 1);
    });

    test('personalCalendar force não força a biblioteca', () async {
      final auth = await _authWith((_) async => _json({}), expired: false);
      var activities = 0;
      final api = SimklApi(
        'c',
        auth: auth,
        delay: (_) async {},
        client: MockClient((req) async {
          if (req.url.path == '/sync/activities') {
            activities++;
            return _json({
              'all': '2026-12-14T10:00:00Z',
              'movies': {},
              'tv_shows': {},
              'anime': {'watching': '2026-12-14T10:00:00Z'},
            });
          }
          if (req.url.path == '/sync/all-items') {
            return _json({
              'movies': [],
              'shows': [],
              'anime': [
                {
                  'status': 'watching',
                  'anime': {
                    'title': 'Anime',
                    'ids': {'simkl': 42},
                  },
                },
              ],
            });
          }
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day, 0, 1);
          return _json({
            'calendar': [
              {
                'simkl_id': 42,
                'date': today.toIso8601String(),
                'episode': {'season': 1, 'episode': 7},
              },
            ],
            'metadata': {
              '42': {
                'title': 'Anime',
                'ids': {'simkl': 42},
              },
            },
          });
        }),
      );
      await api.library('watching', 'anime');
      expect(activities, 1);
      await api.personalCalendar(force: true);
      expect(activities, 1); // force foi só do CDN
      // A data do episódio que já saiu fica guardada pra
      // ordem do Continuar assistindo sem baixar de novo.
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(
        prefs.getString('continue_release_dates') ?? '{}',
      ) as Map;
      expect(saved.keys, contains('anime|42'));
    });
  });
}
