// Biblioteca híbrida local+Simkl (17/12/2026): local funciona
// sem login, lista única sem duplicar, pareamento automático ao
// conectar, selo na capa e posição no Simkl (porcentagem).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/simkl.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const filme = MediaItem(
    title: 'Filme',
    endpointType: 'movies',
    simklId: 10,
    year: 2024,
  );
  const serie = MediaItem(title: 'Série', endpointType: 'tv', simklId: 20);

  setUp(() {
    SimklApi.clearCachesForTest();
    SharedPreferences.setMockInitialValues({});
  });

  test('sem login: Quero assistir fica e relê (bug 17/12)', () async {
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((_) async => _json({}, 500)),
    );
    await api.setListStatus(filme, 'plantowatch');
    final state = await api.watchState(filme);
    expect(state.list, 'plantowatch');
    final list = await api.library('plantowatch', 'all');
    expect(list.map((e) => e.simklId), [10]);
    expect(SimklApi.libraryKeysNotifier.value, contains('movies|10'));
    // Selo do card lê o status, não só a presença na lista.
    expect(
      SimklApi.libraryStatusOf(filme, SimklApi.libraryStatusNotifier.value),
      'plantowatch',
    );
    final stats = await api.localLibraryStats();
    expect(stats, (1, 1));
  });

  test('ao conectar pareia: local sobe e marca pareado', () async {
    // Primeiro sem login.
    var auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    var api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((_) async => _json({}, 500)),
    );
    await api.setListStatus(serie, 'plantowatch');
    await api.setEpisodeWatched(
      serie,
      const EpisodeItem(number: 2, season: 1),
      true,
    );

    // Conecta: Simkl vazio, escritas aceitas.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('simkl_access_token', 'at');
    await prefs.setString('simkl_refresh_token', 'rt');
    await prefs.setInt(
      'simkl_token_expires_at',
      DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
    );
    auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    final posted = <String>[];
    api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((req) async {
        if (req.url.path.endsWith('/sync/activities')) {
          return _json({
            'all': '2026-12-17T00:00:00Z',
            'tv_shows': {'plantowatch': 'x'},
          });
        }
        if (req.url.path.endsWith('/sync/all-items')) {
          return _json({'shows': [], 'movies': [], 'anime': []});
        }
        posted.add(req.url.path);
        return _json({});
      }),
    );
    final unpaired = await api.pairLocalWithSimkl();
    expect(unpaired, 0);
    expect(posted, contains('/sync/add-to-list'));
    expect(posted, contains('/sync/history'));
    // Marcar episódio moveu Quero assistir -> Assistindo
    // (0.0.50); união sem duplicar nessa lista.
    final list = await api.library('watching', 'all');
    expect(list, hasLength(1));
  });

  test('episódio anterior pula não lançado e para no primeiro', () {
    const eps = [
      EpisodeItem(number: 1, season: 1),
      EpisodeItem(number: 2, season: 1, aired: false),
      EpisodeItem(number: 3, season: 1),
    ];
    expect(previousEpisodeBefore(eps, eps[2])?.number, 1);
    expect(previousEpisodeBefore(eps, eps[0]), isNull);
    expect(previousEpisodeBefore(eps, null), isNull);
  });

  test('posição Simkl: salva porcentagem e lê de volta', () async {
    SharedPreferences.setMockInitialValues({
      'simkl_access_token': 'at',
      'simkl_refresh_token': 'rt',
      'simkl_token_expires_at': DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch,
    });
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    Map<String, dynamic>? scrobbleBody;
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((req) async {
        if (req.url.path.endsWith('/scrobble/pause')) {
          scrobbleBody = jsonDecode(req.body) as Map<String, dynamic>;
          return _json({'action': 'pause'});
        }
        if (req.url.path.endsWith('/sync/playback')) {
          return _json([
            {
              'id': 1,
              'progress': 42.5,
              'movie': {
                'title': 'Filme',
                'ids': {'simkl': 10},
              },
            },
          ]);
        }
        return _json({}, 404);
      }),
    );
    await api.savePlaybackPosition(
      filme,
      null,
      const Duration(minutes: 25),
      const Duration(minutes: 100),
    );
    expect(scrobbleBody?['progress'], 25.0);
    expect((scrobbleBody?['movie'] as Map)['ids'], {'simkl': 10});
    expect(await api.playbackPercent(filme, null), 42.5);
  });
}
