// Fonte de pesquisa AniList/Trakt + filtros unificados
// (22/12/2026): AniList é fonte de anime, Trakt de
// filme/série; gênero/ano/década/nota/faixa/país aplicam
// na fonte, não só no corte local.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/trakt.dart';

void main() {
  test('Trakt: filtros unificados viram parâmetros da API', () {
    final p = TraktApi.filterParams(
      genre: 'science-fiction',
      year: 2010,
      yearIsDecade: true,
      minRating: 7,
      ageRating: 14,
      country: 'kr',
      network: 'netflix',
      isShow: true,
    );
    expect(p['genres'], 'science-fiction');
    expect(p['years'], '2010-2019');
    expect(p['ratings'], '70-100');
    expect(p['countries'], 'kr');
    expect(p['networks'], 'Netflix');
    expect(p['certifications'], 'tv-14');
    // Gênero que o Trakt não tem não vai disfarçado.
    expect(
      TraktApi.filterParams(genre: 'reality', isShow: true),
      isNot(contains('genres')),
    );
  });

  test('Trakt: Descobrir semana é trending, desembrulha e pagina', () async {
    Uri? seen;
    final api = TraktApi(
      'client-id-publico',
      client: MockClient((req) async {
        seen = req.url;
        // API real responde JSON em UTF-8; o mock também.
        return http.Response.bytes(
          utf8.encode(
            '[{"watchers":9,"show":{"title":"Série","year":2024,'
          '"rating":8.5,"votes":100,"certification":"TV-MA",'
          '"network":"Netflix","country":"kr",'
          '"first_aired":"2024-01-02T00:00:00.000Z",'
            '"genres":["drama"],"ids":{"trakt":1,"tmdb":2}}}]',
          ),
          200,
          headers: {
            'x-pagination-page': '1',
            'x-pagination-page-count': '3',
            'x-pagination-item-count': '150',
          },
        );
      }),
    );
    final r = await api.browsePage(
      'tv',
      sort: 'popular-this-week',
      genre: 'drama',
      country: 'kr',
    );
    expect(seen!.path, '/shows/trending');
    expect(seen!.queryParameters['genres'], 'drama');
    expect(seen!.queryParameters['countries'], 'kr');
    expect(r.hasMore, isTrue);
    expect(r.total, 150);
    expect(r.items.single.title, 'Série');
    expect(r.items.single.endpointType, 'tv');
    expect(r.items.single.network, 'Netflix');
    expect(r.items.single.usersCount, 100);
  });

  test('Trakt: busca de título com filtro na fonte', () async {
    Uri? seen;
    final api = TraktApi(
      'client-id-publico',
      client: MockClient((req) async {
        seen = req.url;
        return http.Response(
          '[{"type":"movie","movie":{"title":"Filme","year":2020,'
          '"ids":{"trakt":3,"imdb":"tt3"}}}]',
          200,
        );
      }),
    );
    final r = await api.searchTitles(
      'filme',
      type: 'movie',
      year: 2020,
      minRating: 6,
    );
    expect(seen!.path, '/search/movie');
    expect(seen!.queryParameters['years'], '2020');
    expect(seen!.queryParameters['ratings'], '60-100');
    expect(r.items.single.ids['imdb'], 'tt3');
  });

  test('AniList: década, nota e país vão na consulta', () async {
    Map<String, dynamic>? variables;
    final api = AniListApi(
      client: MockClient((req) async {
        variables =
            (jsonDecode(req.body) as Map)['variables'] as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'data': {
              'Page': {
                'pageInfo': {'total': 1, 'hasNextPage': false},
                'media': [
                  {
                    'id': 1,
                    'idMal': 2,
                    'title': {'romaji': 'Anime'},
                    'format': 'TV',
                    'countryOfOrigin': 'KR',
                    'isAdult': false,
                  },
                ],
              },
            },
          }),
          200,
        );
      }),
    );
    final r = await api.browsePage(
      genre: 'action',
      format: 'tv',
      year: 2010,
      yearIsDecade: true,
      minRating: 7,
      country: 'kr',
    );
    expect(variables!['genres'], ['Action']);
    expect(variables!['format'], 'TV');
    expect(variables!['from'], 20091231);
    expect(variables!['to'], 20200101);
    expect(variables!['minScore'], 69);
    expect(variables!['country'], 'KR');
    expect(variables!['isAdult'], isFalse);
    expect(r.items.single.country, 'kr');
  });

  test('AniList: busca comum exclui adulto, opt-in não força', () async {
    final seen = <Map<String, dynamic>>[];
    final api = AniListApi(
      client: MockClient((req) async {
        seen.add(
          (jsonDecode(req.body) as Map)['variables'] as Map<String, dynamic>,
        );
        return http.Response(
          '{"data":{"Page":{"pageInfo":{"total":0,'
          '"hasNextPage":false},"media":[]}}}',
          200,
        );
      }),
    );
    await api.searchAnime('x');
    await api.searchAnime('x', adultOptIn: true);
    expect(seen.first['isAdult'], isFalse);
    expect(seen.last.containsKey('isAdult'), isFalse);
  });
}
