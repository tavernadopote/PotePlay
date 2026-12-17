// Ponte TMDB→Simkl: id TMDB não é único entre filme e série.
// Regressão do bug relatado em 17/12/2026: clicar na série
// "As Células de Yumi" (2021) abria o Detalhe do filme
// "¡Olé torero!" (mesmo número TMDB) com a capa da série,
// porque a ponte não mandava o tipo e pegava o 1º resultado.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

Map<String, dynamic> _simklItem(
  String title,
  String endpointType,
  int year,
  int simklId,
) => {
  'title': title,
  'year': year,
  'endpoint_type': endpointType,
  'ids': {'simkl_id': simklId, 'tmdb': '999'},
};

SimklApi _api(
  Future<http.Response> Function(http.Request) handler,
) => SimklApi(
  'test-client',
  client: MockClient(handler),
  delay: (_) async {},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SimklApi.clearCachesForTest();
    LocalBase.clearForTest();
    TmdbApi.clearLocalizedTitleCacheForTest();
  });
  tearDown(LocalBase.clearForTest);

  test('ponte manda type=tv e escolhe a série, não o filme', () async {
    Uri? asked;
    final api = _api((req) async {
      asked = req.url;
      // Servidor devolve os dois donos do mesmo número TMDB,
      // filme primeiro (era ele que o código antigo pegava).
      return _json([
        _simklItem('¡Olé torero!', 'movies', 1959, 111),
        _simklItem("Yumi's Cells", 'tv', 2021, 222),
      ]);
    });
    final item = await api.byTmdbId('999', endpointType: 'tv', year: 2021);
    expect(asked?.path, '/search/id');
    expect(asked?.queryParameters['tmdb'], '999');
    expect(asked?.queryParameters['type'], 'tv');
    expect(item?.title, "Yumi's Cells");
    expect(item?.endpointType, 'tv');
    expect(item?.simklId, 222);
  });

  test('só filme na resposta p/ série: sem rastreio, nunca a obra errada',
      () async {
    final api = _api(
      (_) async => _json([_simklItem('¡Olé torero!', 'movies', 1959, 111)]),
    );
    expect(await api.byTmdbId('999', endpointType: 'tv', year: 2021), isNull);
  });

  test('ano divergente do mesmo tipo é rejeitado; ±1 ano aceita', () async {
    final api = _api(
      (_) async => _json([_simklItem('Série Antiga', 'tv', 1959, 333)]),
    );
    expect(await api.byTmdbId('999', endpointType: 'tv', year: 2021), isNull);

    SimklApi.clearCachesForTest();
    final api2 = _api(
      (_) async => _json([_simklItem('Série Festival', 'tv', 2020, 444)]),
    );
    final ok = await api2.byTmdbId('999', endpointType: 'tv', year: 2021);
    expect(ok?.simklId, 444);
  });

  test('série TMDB que é anime no Simkl resolve como anime', () async {
    final api = _api(
      (_) async => _json([_simklItem('Anime X', 'anime', 2024, 555)]),
    );
    final item = await api.byTmdbId('999', endpointType: 'tv', year: 2024);
    expect(item?.endpointType, 'anime');
  });

  test('cache da ponte é por tipo: filme e série do mesmo id não se misturam',
      () async {
    var calls = 0;
    final api = _api((req) async {
      calls++;
      final type = req.url.queryParameters['type'];
      return _json([
        type == 'movie'
            ? _simklItem('Filme 999', 'movies', 2021, 111)
            : _simklItem('Série 999', 'tv', 2021, 222),
      ]);
    });
    final tv = await api.byTmdbId('999', endpointType: 'tv', year: 2021);
    final movie = await api.byTmdbId(
      '999',
      endpointType: 'movies',
      year: 2021,
    );
    expect(tv?.simklId, 222);
    expect(movie?.simklId, 111);
    expect(calls, 2);
    // Repetir o mesmo tipo usa o cache (sem nova chamada).
    await api.byTmdbId('999', endpointType: 'tv', year: 2021);
    expect(calls, 2);
  });

  test('extras TMDB não caem pra outra rota quando a certa falha', () async {
    final paths = <String>[];
    final tmdb = TmdbApi(
      'key',
      client: MockClient((req) async {
        paths.add(req.url.path);
        return _json({'status_message': 'not found'}, 404);
      }),
    );
    expect(await tmdb.extras('tv', '999'), isNull);
    expect(paths, ['/3/tv/999']);

    paths.clear();
    expect(await tmdb.localizedTitle('tv', '999'), isNull);
    expect(paths, ['/3/tv/999']);
  });

  test('filme de anime usa a rota de filme do TMDB', () async {
    final paths = <String>[];
    final tmdb = TmdbApi(
      'key',
      client: MockClient((req) async {
        paths.add(req.url.path);
        return _json({'title': 'Filme Anime', 'credits': {'cast': []}});
      }),
    );
    final extras = await tmdb.extras('anime', '999', animeType: 'movie');
    expect(extras?.localizedTitle, 'Filme Anime');
    expect(paths, ['/3/movie/999']);
    expect(TmdbApi.kindOf('anime'), 'tv');
    expect(TmdbApi.kindOf('movies'), 'movie');
  });

  test('base local descarta entrada envenenada (ano ≠ lançamento)', () async {
    final poisoned = MediaItem(
      title: '¡Olé torero!',
      simklId: 111,
      endpointType: 'movies',
      year: 2021, // ano da série, herdado no merge errado
      released: DateTime(1959, 5, 1),
      ids: const {'tmdb': '999'},
    );
    expect(LocalBase.looksPoisoned(poisoned), isTrue);
    await localBase.remember([poisoned]);
    expect(await localBase.search('ole torero', 'all'), isEmpty);

    final sane = MediaItem(
      title: 'Filme Sadio',
      simklId: 112,
      endpointType: 'movies',
      year: 2020,
      released: DateTime(2021, 1, 15), // festival × estreia: ok
    );
    expect(LocalBase.looksPoisoned(sane), isFalse);
    await localBase.remember([sane]);
    expect(
      (await localBase.search('filme sadio', 'all')).map((e) => e.title),
      ['Filme Sadio'],
    );
  });
}
