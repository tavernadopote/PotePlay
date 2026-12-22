import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/anilist_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('status ida e volta app <-> AniList', () {
    expect(aniListStatusOf('watching'), 'CURRENT');
    expect(aniListStatusOf('plantowatch'), 'PLANNING');
    expect(appStatusOfAniList('PAUSED'), 'hold');
    expect(appStatusOfAniList('REPEATING'), 'watching');
    expect(aniListStatusOf(null), isNull);
  });

  test('catálogo anime sem login, adulto fora sem opt-in', () async {
    late Map variables;
    final api = AniListApi(
      client: MockClient((req) async {
        expect(req.headers['Authorization'], isNull);
        variables = (jsonDecode(req.body) as Map)['variables'] as Map;
        return http.Response(
          jsonEncode({
            'data': {
              'Page': {
                'pageInfo': {'total': 1, 'hasNextPage': false},
                'media': [
                  {
                    'id': 1,
                    'idMal': 2,
                    'title': {'romaji': 'Obra'},
                    'format': 'TV',
                  },
                ],
              },
            },
          }),
          200,
        );
      }),
    );
    final r = await api.browsePage(genre: 'action', format: 'tv', year: 2026);
    expect(r.items.single.ids['anilist'], '1');
    expect(variables['genres'], ['Action']);
    expect(variables['format'], 'TV');
    expect(variables['year'], 2026);
    expect(variables['isAdult'], isFalse);
  });

  test('rastreio grava progresso/status/nota com token', () async {
    late Map body;
    final api = AniListApi(
      token: 'tok',
      client: MockClient((req) async {
        expect(req.headers['Authorization'], 'Bearer tok');
        body = jsonDecode(req.body) as Map;
        return http.Response(
          jsonEncode({
            'data': {
              'SaveMediaListEntry': {
                'status': 'CURRENT',
                'progress': 5,
                'score': 80,
              },
            },
          }),
          200,
        );
      }),
    );
    final entry = await api.saveEntry(
      100,
      status: 'CURRENT',
      progress: 5,
      score: 80,
    );
    expect(entry.progress, 5);
    expect((body['variables'] as Map)['scoreRaw'], 80);
    expect(body['query'], contains('SaveMediaListEntry'));
  });

  test('login por token valida Viewer e guarda por perfil', () async {
    SharedPreferences.setMockInitialValues({});
    final auth = AniListAuth(
      client: MockClient((req) async {
        expect(req.headers['Authorization'], 'Bearer abc');
        return http.Response(
          jsonEncode({
            'data': {
              'Viewer': {'id': 9, 'name': 'leandro'},
            },
          }),
          200,
        );
      }),
    );
    await auth.loadForProfile('padrao');
    expect(auth.isConnected, isFalse);
    final name = await auth.connectWithToken(' abc ');
    expect(name, 'leandro');
    expect(auth.isConnected, isTrue);
    final again = AniListAuth();
    await again.loadForProfile('padrao');
    expect(again.userName, 'leandro');
    await again.disconnect();
    expect(again.isConnected, isFalse);
  });

  test('token recusado não conecta', () async {
    SharedPreferences.setMockInitialValues({});
    final auth = AniListAuth(
      client: MockClient((_) async => http.Response('{}', 401)),
    );
    await auth.loadForProfile('padrao');
    await expectLater(auth.connectWithToken('x'), throwsStateError);
    expect(auth.isConnected, isFalse);
  });
}
