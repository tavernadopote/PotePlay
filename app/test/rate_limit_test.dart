// 429 do Simkl: espera com Retry-After, cache fresco evita repetir
// consulta, cache velho segura a tela com aviso, mensagem amigável.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/simkl.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

Future<SimklAuth> _auth() async {
  SharedPreferences.setMockInitialValues({
    'simkl_access_token': 'token-teste',
    'simkl_refresh_token': 'refresh-teste',
    'simkl_token_expires_at': DateTime.now()
        .add(const Duration(days: 1))
        .millisecondsSinceEpoch,
  });
  final auth = SimklAuth(client: MockClient((_) async => _json({})));
  await auth.load();
  return auth;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(SimklApi.clearCachesForTest);
  queueTests();

  test('429 com Retry-After curto: espera e tenta de novo', () async {
    var calls = 0;
    final waits = <Duration>[];
    final api = SimklApi(
      'client',
      auth: await _auth(),
      delay: (d) async => waits.add(d),
      client: MockClient((req) async {
        calls++;
        if (calls == 1) {
          return http.Response('slow down', 429, headers: {'retry-after': '3'});
        }
        return _json([
          {
            'title': 'Achou',
            'ids': {'simkl_id': 1},
          },
        ]);
      }),
    );
    final items = await api.search('anime', 'achou');
    expect(items.single.title, 'Achou');
    expect(calls, 2);
    expect(waits, [const Duration(seconds: 3)]);
  });

  test('429 persistente: mensagem amigável, sem código cru', () async {
    final api = SimklApi(
      'client',
      auth: await _auth(),
      delay: (_) async {},
      client: MockClient((_) async => http.Response('slow', 429)),
    );
    await expectLater(
      api.discover(const DiscoverFilters()),
      throwsA(
        isA<SimklRateLimitException>().having(
          (e) => e.toString(),
          'mensagem',
          contains('pediu uma pausa'),
        ),
      ),
    );
  });

  test('cache fresco: repetir a consulta não volta ao Simkl', () async {
    var calls = 0;
    final api = SimklApi(
      'client',
      auth: await _auth(),
      client: MockClient((_) async {
        calls++;
        return _json([
          {
            'title': 'Cacheado',
            'ids': {'simkl_id': 2},
          },
        ], 200);
      }),
    );
    await api.discover(const DiscoverFilters());
    final again = await api.discover(const DiscoverFilters());
    expect(calls, 1);
    expect(again.items.single.title, 'Cacheado');
    expect(again.warning, isNull);
  });

  test('429 depois do cache fresco: serve o velho com aviso', () async {
    var now = DateTime(2026, 12, 16, 12);
    var limited = false;
    final api = SimklApi(
      'client',
      auth: await _auth(),
      clock: () => now,
      delay: (_) async {},
      client: MockClient((_) async {
        if (limited) return http.Response('slow', 429);
        return _json([
          {
            'title': 'Salvo',
            'ids': {'simkl_id': 3},
          },
        ]);
      }),
    );
    await api.discover(const DiscoverFilters());
    now = now.add(const Duration(hours: 7)); // passou o fresco (6 h)
    limited = true;
    final r = await api.discover(const DiscoverFilters());
    expect(r.items.single.title, 'Salvo');
    expect(r.warning, contains('resultados salvos'));
  });

  test(
    'Retry-After da cota diária: formato humano, sem segundos crus',
    () async {
      final api = SimklApi(
        'client',
        auth: await _auth(),
        delay: (_) async {},
        client: MockClient(
          (_) async =>
              http.Response('quota', 429, headers: {'retry-after': '40550'}),
        ),
      );
      await expectLater(
        api.search('anime', 'x'),
        throwsA(
          isA<SimklRateLimitException>()
              .having(
                (e) => e.retryAfter,
                'retryAfter',
                const Duration(seconds: 40550),
              )
              .having(
                (e) => e.toString(),
                'mensagem',
                allOf(
                  contains('cota diária'),
                  contains('11h16'),
                  isNot(contains('40550')),
                ),
              ),
        ),
      );
    },
  );

  test('cooldown da cota não bloqueia episódio (público, sem token)', () async {
    String? episodeAuth;
    final api = SimklApi(
      'client',
      auth: await _auth(),
      delay: (_) async {},
      client: MockClient((req) async {
        if (req.url.path.contains('/episodes/')) {
          episodeAuth = req.headers['authorization'];
          return _json([
            {'episode': 1, 'season': 1, 'title': 'Piloto'},
          ]);
        }
        return http.Response('quota', 429, headers: {'retry-after': '40550'});
      }),
    );
    await expectLater(
      api.search('anime', 'x'),
      throwsA(isA<SimklRateLimitException>()),
    );
    final eps = await api.episodes(
      const MediaItem(title: 'Série', endpointType: 'tv', simklId: 987654),
    );
    expect(eps.single.title, 'Piloto');
    expect(episodeAuth, isNull);
  });

  test('episódios vêm do cache quando o Simkl limita', () async {
    var limited = false;
    final api = SimklApi(
      'client',
      auth: await _auth(),
      delay: (_) async {},
      client: MockClient((req) async {
        if (limited) return http.Response('slow', 429);
        return _json([
          {'episode': 2, 'season': 1, 'title': 'Segundo'},
          {'episode': 1, 'season': 1, 'title': 'Primeiro'},
        ]);
      }),
    );
    const item = MediaItem(title: 'Série', endpointType: 'tv', simklId: 987655);
    expect((await api.episodes(item)).first.title, 'Primeiro');
    limited = true;
    // Cache fresco dispensa a rede: nem chega no 429.
    expect((await api.episodes(item)).length, 2);
  });
}

void queueTests() {
  test('fila serializada: nunca duas chamadas ao mesmo tempo', () async {
    var active = 0;
    var maxActive = 0;
    final api = SimklApi(
      'client',
      auth: await _auth(),
      delay: (_) async {},
      client: MockClient((req) async {
        active++;
        maxActive = active > maxActive ? active : maxActive;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        active--;
        return _json([
          {
            'title': 'X',
            'ids': {'simkl_id': 1},
          },
        ]);
      }),
    );
    // Biblioteca pede 3 baldes em paralelo; a fila serializa.
    await Future.wait([
      api.search('anime', 'a'),
      api.search('tv', 'b'),
      api.discover(const DiscoverFilters()),
    ]);
    expect(maxActive, 1);
  });

  test('GET idêntico em andamento é coalescido numa consulta só', () async {
    var calls = 0;
    final api = SimklApi(
      'client',
      auth: await _auth(),
      delay: (_) async {},
      client: MockClient((_) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return _json([
          {
            'title': 'Um só',
            'ids': {'simkl_id': 4},
          },
        ]);
      }),
    );
    final both = await Future.wait([
      api.discover(const DiscoverFilters()),
      api.discover(const DiscoverFilters()),
    ]);
    expect(calls, 1);
    expect(both[0].items.single.title, 'Um só');
    expect(both[1].items.single.title, 'Um só');
  });

  test('cooldown global: depois do 429 ninguém bate na API', () async {
    var calls = 0;
    final api = SimklApi(
      'client',
      auth: await _auth(),
      delay: (_) async {},
      client: MockClient((_) async {
        calls++;
        return http.Response('slow', 429, headers: {'retry-after': '60'});
      }),
    );
    await expectLater(
      api.search('anime', 'x'),
      throwsA(isA<SimklRateLimitException>()),
    );
    final before = calls;
    // Outra consulta qualquer: nem sai da máquina durante a pausa.
    await expectLater(
      api.discover(const DiscoverFilters()),
      throwsA(isA<SimklRateLimitException>()),
    );
    expect(calls, before);
  });
}
