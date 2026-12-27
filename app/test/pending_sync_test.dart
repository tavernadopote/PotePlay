// Fila local de alterações pendentes (leva pós-0.0.37): edição
// com o Simkl indisponível vale local, fica guardada e sobe depois.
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

  Future<SimklAuth> loggedAuth() async {
    SharedPreferences.setMockInitialValues({
      'simkl_access_token': 'simkl_at_teste',
      'simkl_refresh_token': 'simkl_rt_teste',
      'simkl_token_expires_at': DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch,
    });
    final auth = SimklAuth(client: MockClient((_) async => _json({})));
    await auth.load();
    return auth;
  }

  const anime = MediaItem(
    title: 'Anime',
    endpointType: 'anime',
    simklId: 42,
    ids: {'mal': '7'},
  );

  setUp(() => SimklApi.clearCachesForTest());

  test('cota estourada: edição vale local e fica na fila', () async {
    final auth = await loggedAuth();
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient(
        (_) async => http.Response(
          '{}',
          429,
          headers: {'retry-after': '40550'},
        ),
      ),
    );
    // Não lança: o usuário não se preocupa.
    await api.setEpisodeWatched(anime, const EpisodeItem(number: 3), true);
    await api.setListStatus(anime, 'watching');

    final pending = await api.pendingChanges();
    expect(pending, hasLength(2));
    expect(pending.first.description, contains('episódio 3'));
    expect(pending.last.description, contains('Assistindo'));
    // Estado local já reflete, sem reler do Simkl.
    final state = await api.watchState(anime);
    expect(state.list, 'watching');
    expect(state.watchedEpisodes, contains('1:3'));
  });

  test('fila persiste e sobe quando o Simkl volta', () async {
    final auth = await loggedAuth();
    var online = false;
    final sent = <String>[];
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((req) async {
        if (!online) throw http.ClientException('sem rede');
        sent.add(req.url.path);
        return _json({'added': {}}, 201);
      }),
    );
    await api.setListStatus(anime, 'plantowatch');
    expect(await api.pendingChanges(), hasLength(1));

    // "Reinicia" o app: memória limpa, fila volta do disco.
    SimklApi.clearCachesForTest();
    expect(await api.pendingChanges(), hasLength(1));

    online = true;
    expect(await api.flushPending(), 1);
    expect(sent, ['/sync/add-to-list']);
    expect(await api.pendingChanges(), isEmpty);
  });

  test('mesma alteração de novo substitui; remover limpa o título',
      () async {
    final auth = await loggedAuth();
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((_) async => _json({}, 500)),
    );
    await api.setListStatus(anime, 'watching');
    await api.setListStatus(anime, 'dropped');
    var pending = await api.pendingChanges();
    expect(pending, hasLength(1));
    expect(pending.single.description, contains('Abandonado'));

    await api.setEpisodeWatched(anime, const EpisodeItem(number: 1), true);
    await api.removeFromLibrary(anime);
    pending = await api.pendingChanges();
    expect(pending, hasLength(1));
    expect(pending.single.description, contains('Remover'));
  });

  test('Simkl não reconhece: salva local, fila guarda e pareia depois',
      () async {
    final auth = await loggedAuth();
    var recognized = false;
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((_) async => recognized
          ? _json({'added': {}}, 201)
          : _json({
              'not_found': {
                'anime': [
                  {'ids': {'simkl': 42}},
                ],
              },
            }, 201)),
    );
    // Não lança: Local vale e o pareamento fica pra depois.
    await api.setListStatus(anime, 'plantowatch');
    expect((await api.watchState(anime)).list, 'plantowatch');
    expect(await api.pendingChanges(), hasLength(1));
    // Flush com o título ainda sem par: guarda, não descarta.
    expect(await api.flushPending(), 0);
    expect(await api.pendingChanges(), hasLength(1));
    // Título entra no Simkl depois: a mesma edição sobe.
    recognized = true;
    expect(await api.flushPending(), 1);
    expect(await api.pendingChanges(), isEmpty);
  });

  test('título sem par não trava o resto da fila', () async {
    final auth = await loggedAuth();
    var mode = 'offline';
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient((req) async {
        if (mode == 'offline') return _json({}, 500);
        if (req.body.contains('42')) {
          return _json({
            'not_found': {
              'anime': [
                {'ids': {'simkl': 42}},
              ],
            },
          }, 201);
        }
        return _json({'added': {}}, 201);
      }),
    );
    await api.setListStatus(anime, 'watching');
    await api.setListStatus(
      const MediaItem(title: 'Outro', endpointType: 'anime', simklId: 43),
      'watching',
    );
    expect(await api.pendingChanges(), hasLength(2));
    mode = 'online';
    expect(await api.flushPending(), 1);
    final pending = await api.pendingChanges();
    expect(pending, hasLength(1));
    expect(pending.single.title, 'Anime');
  });
}
