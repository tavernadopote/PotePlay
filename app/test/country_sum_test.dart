// Países somados (Leandro, 28/12/2026): Coreia do Sul +
// Japão entra obra de qualquer um dos dois (OU, não E).
// TMDB/Trakt aceitam vários na consulta; AniList só um
// por vez, então junta uma consulta por país.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';
import 'package:poteplay/trakt.dart';

void main() {
  test('toggleCountry soma, tira e limpa sem trocar o outro', () {
    var f = const DiscoverFilters(type: 'tv');
    f = f.toggleCountry('kr');
    expect(f.allCountries, ['kr']);
    f = f.toggleCountry('jp');
    expect(f.country, 'kr');
    expect(f.extraCountries, ['jp']);
    expect(f.allCountries, ['kr', 'jp']);
    // Tirar o principal promove o somado, não apaga tudo.
    f = f.toggleCountry('kr');
    expect(f.allCountries, ['jp']);
    f = f.toggleCountry('all');
    expect(f.allCountries, isEmpty);
    expect(f.isDefault, isTrue);
  });

  test('Trakt: países somados vão juntos no parâmetro', () {
    final p = TraktApi.filterParams(
      country: 'kr',
      extraCountries: const ['jp'],
      isShow: true,
    );
    expect(p['countries'], 'kr,jp');
  });

  test('TMDB: países somados vão com barra vertical (OU)', () async {
    Uri? seen;
    final api = TmdbApi(
      'chave',
      client: MockClient((req) async {
        seen = req.url;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({'results': [], 'total_pages': 1, 'total_results': 0}),
          ),
          200,
        );
      }),
    );
    await api.discoverFiltered(
      'tv',
      country: 'kr',
      extraCountries: const ['jp'],
    );
    expect(seen!.queryParameters['with_origin_country'], 'KR|JP');
  });

  test('AniList: um país por consulta, união dos dois', () async {
    final seenCountries = <Object?>[];
    final api = AniListApi(
      client: MockClient((req) async {
        final variables =
            (jsonDecode(req.body) as Map)['variables'] as Map<String, dynamic>;
        seenCountries.add(variables['country']);
        final kr = variables['country'] == 'KR';
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'data': {
                'Page': {
                  'pageInfo': {'total': 1, 'hasNextPage': false},
                  'media': [
                    {
                      'id': kr ? 1 : 2,
                      'title': {'romaji': kr ? 'Coreano' : 'Japonês'},
                      'format': 'TV',
                      'countryOfOrigin': kr ? 'KR' : 'JP',
                      'isAdult': false,
                    },
                  ],
                },
              },
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final r = await api.browsePage(country: 'kr', extraCountries: const ['jp']);
    expect(seenCountries, ['KR', 'JP']);
    expect(r.items.map((i) => i.title), ['Coreano', 'Japonês']);
    expect(r.total, 2);
  });
}
