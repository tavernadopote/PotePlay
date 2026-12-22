import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/trakt.dart';

void main() {
  test('AniList: listas públicas, personalizada primeiro', () {
    final lists = AniListApi.parseUserLists({
      'MediaListCollection': {
        'lists': [
          {
            'name': 'Completed',
            'isCustomList': false,
            'entries': [
              {
                'media': {
                  'id': 1,
                  'idMal': 10,
                  'title': {'romaji': 'A'},
                  'format': 'TV',
                  'isAdult': false,
                },
              },
            ],
          },
          {
            'name': 'Favoritos',
            'isCustomList': true,
            'entries': [
              {
                'media': {
                  'id': 2,
                  'title': {'romaji': 'B'},
                  'format': 'MOVIE',
                  'isAdult': true,
                },
              },
            ],
          },
        ],
      },
    });
    expect(lists.first.name, 'Favoritos');
    expect(lists.first.items.single.certification, 'Rx');
    expect(lists.last.items.single.ids['mal'], '10');
  });

  test('Trakt: sem Client ID não chama a API', () async {
    final api = TraktApi('');
    expect(api.configured, isFalse);
    expect(() => api.searchLists('anime'), throwsStateError);
    expect(officialTraktClientId, isEmpty);
  });

  test('Trakt: busca lista e itens com header do app', () async {
    final seen = <String>[];
    final client = MockClient((req) async {
      seen.add('${req.url.path} ${req.headers['trakt-api-key']}');
      if (req.url.path == '/search/list') {
        return http.Response(
          '[{"type":"list","list":{"name":"Melhores doramas",'
          '"item_count":42,"likes":7,"ids":{"trakt":99},'
          '"user":{"username":"alguem"}}}]',
          200,
        );
      }
      return http.Response(
        '[{"type":"movie","movie":{"title":"Filme","year":2020,'
        '"ids":{"trakt":1,"imdb":"tt1","tmdb":2}}},'
        '{"type":"episode","episode":{"title":"Ep"}}]',
        200,
      );
    });
    final api = TraktApi('client-id-publico', client: client);
    final lists = await api.searchLists('doramas');
    expect(lists.single.name, 'Melhores doramas');
    expect(lists.single.itemCount, 42);
    final items = await api.listItems(99);
    expect(items.items.single.title, 'Filme');
    expect(items.items.single.ids['imdb'], 'tt1');
    expect(seen.every((s) => s.endsWith('client-id-publico')), isTrue);
  });
}
