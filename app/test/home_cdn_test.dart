// 0.0.34: bug grave da Home — runtime do CDN vem em texto
// ("25m"/"2h 9m") e o cast pra num derrubava tudo.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/simkl.dart';

Map<String, dynamic> cdnItem(String title, Object? runtime) => {
  'title': title,
  'runtime': runtime,
  'drop_rate': '18.2%',
  'ratings': {
    'simkl': {'rating': null, 'votes': null},
    'mal': {'rating': 7.3, 'votes': 10},
  },
  'ids': {'simkl_id': 1, 'slug': 'x'},
  'genres': ['Action'],
  'total_episodes': 12,
  'status': 'ongoing',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(SimklApi.clearCachesForTest);

  test('runtime em texto do CDN vira minutos', () {
    expect(MediaItem.fromSimkl(cdnItem('A', '25m')).runtime, 25);
    expect(MediaItem.fromSimkl(cdnItem('B', '2h 9m')).runtime, 129);
    expect(MediaItem.fromSimkl(cdnItem('C', '11m')).runtime, 11);
    expect(MediaItem.fromSimkl(cdnItem('D', 47)).runtime, 47);
    expect(MediaItem.fromSimkl(cdnItem('E', null)).runtime, isNull);
    expect(MediaItem.fromSimkl(cdnItem('F', '25m')).droprate, '18.2%');
  });

  test('tipos errados não lançam', () {
    final item = MediaItem.fromSimkl({
      'title': 'X',
      'ids': 'não é mapa',
      'ratings': [1, 2],
      'genres': 'Action',
      'studios': 'MAPPA',
      'runtime': 'abc',
      'rank': '3',
      'total_episodes': '12',
    });
    expect(item.title, 'X');
    expect(item.rank, 3);
    expect(item.epCount, 12);
  });

  test('home com formato real do CDN carrega', () async {
    SharedPreferences.setMockInitialValues({});
    final client = MockClient((req) async {
      if (req.url.path.contains('calendar')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'calendar': [
              {
                'simkl_id': 1,
                'date': DateTime.now()
                    .add(const Duration(hours: 2))
                    .toUtc()
                    .toIso8601String(),
                'episode': {'episode': 3},
              },
            ],
            'metadata': {'1': cdnItem('Anime Cal', '11m')},
          })),
          200,
        );
      }
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'anime': [cdnItem('Anime Teste', '25m')],
          'movies': [cdnItem('Filme Teste', '2h 9m')],
          'tv': [cdnItem('Série Teste', '47m')],
        })),
        200,
      );
    });
    final home = await SimklApi('teste', client: client).home(force: true);
    expect(home.trendingAnime.single.runtime, 25);
    expect(home.trendingMovies.single.runtime, 129);
    expect(home.calendarAnime.single.title, 'Anime Cal');
    expect(SimklApi.lastHomeError, isNull);
  });

  test('home: JSON quebrado num arquivo não derruba o outro', () async {
    SharedPreferences.setMockInitialValues({});
    final client = MockClient((req) async {
      if (req.url.path.contains('calendar')) {
        return http.Response('<html>erro</html>', 200);
      }
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'anime': [cdnItem('Anime Teste', '25m')],
          'movies': [],
          'tv': [],
        })),
        200,
      );
    });
    final home = await SimklApi('teste', client: client).home(force: true);
    expect(home.trendingAnime.single.title, 'Anime Teste');
  });

  test('home: rede caindo nos dois guarda diagnóstico', () async {
    SharedPreferences.setMockInitialValues({});
    final client = MockClient(
      (_) async => throw http.ClientException('sem rede'),
    );
    final api = SimklApi('teste', client: client);
    await expectLater(api.home(force: true), throwsA(anything));
    expect(SimklApi.lastHomeError, contains('sem rede'));
  });
}
