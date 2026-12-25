// Sync Simkl aditivo (Leandro, 25/12/2026): episódio marcado
// em outro aparelho entra ao abrir; remoto menor/vazio nunca
// diminui nem remove o progresso local.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/simkl.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const serie = MediaItem(title: 'Série', endpointType: 'tv', simklId: 20);

  setUp(() {
    SimklApi.clearCachesForTest();
    SharedPreferences.setMockInitialValues({});
  });

  Future<SimklApi> loggedApi(
    Future<http.Response> Function(http.Request) handler,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('simkl_access_token', 'at');
    await prefs.setString('simkl_refresh_token', 'rt');
    await prefs.setInt(
      'simkl_token_expires_at',
      DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
    );
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    return SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient(handler),
    );
  }

  test('remoto soma episódio novo sem apagar o local', () async {
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    final offline = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((_) async => _json({}, 500)),
    );
    await offline.setEpisodeWatched(
      serie,
      const EpisodeItem(number: 1, season: 1),
      true,
    );

    final api = await loggedApi((req) async {
      if (req.url.path.endsWith('/sync/activities')) {
        return _json({
          'all': '2026-12-25T00:00:00Z',
          'tv_shows': {'watching': 'x'},
        });
      }
      if (req.url.path.endsWith('/sync/all-items')) {
        return _json({'shows': [], 'movies': [], 'anime': []});
      }
      if (req.url.path.endsWith('/sync/watched')) {
        return _json([
          {
            'list': 'watching',
            'seasons': [
              {
                'number': 1,
                'episodes': [
                  {'number': 2, 'watched': true},
                ],
              },
            ],
          },
        ]);
      }
      return _json({});
    });
    final state = await api.watchState(serie);
    expect(state.watchedEpisodes, {'1:1', '1:2'});
    expect(state.list, 'watching');
  });

  test('remoto vazio não diminui nem remove o local', () async {
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    final offline = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((_) async => _json({}, 500)),
    );
    await offline.setEpisodeWatched(
      serie,
      const EpisodeItem(number: 3, season: 1),
      true,
    );

    final api = await loggedApi((req) async {
      if (req.url.path.endsWith('/sync/activities')) {
        return _json({
          'all': '2026-12-25T00:00:00Z',
          'tv_shows': {'watching': 'x'},
        });
      }
      if (req.url.path.endsWith('/sync/all-items')) {
        return _json({'shows': [], 'movies': [], 'anime': []});
      }
      if (req.url.path.endsWith('/sync/watched')) return _json([]);
      return _json({});
    });
    final state = await api.watchState(serie);
    expect(state.watchedEpisodes, {'1:3'});
    expect(state.list, 'watching');
  });

  test('reabrir o app confere activities mesmo dentro de 15 min', () async {
    var activities = 0;
    Future<http.Response> handler(http.Request req) async {
      if (req.url.path.endsWith('/sync/activities')) {
        activities++;
        return _json({
          'all': '2026-12-25T00:00:00Z',
          'tv_shows': {'watching': 'x'},
        });
      }
      if (req.url.path.endsWith('/sync/all-items')) {
        return _json({'shows': [], 'movies': [], 'anime': []});
      }
      return _json({});
    }

    final api = await loggedApi(handler);
    await api.library('all', 'all');
    await api.library('all', 'all');
    expect(activities, 1, reason: 'portão vale dentro da sessão');

    // Reabertura: memória limpa, cópia em disco continua.
    SimklApi.clearCachesForTest();
    final reopened = await loggedApi(handler);
    await reopened.library('all', 'all');
    expect(activities, 2, reason: 'abertura sempre confere uma vez');
  });
}
