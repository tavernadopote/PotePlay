import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  test('detalhe Simkl completo: notas, trailers, stats, relacionados', () {
    final item = MediaItem.fromSimkl({
      'title': 'Kimetsu no Yaiba',
      'en_title': 'Demon Slayer',
      'year': 2019,
      'anime_type': 'tv',
      'ids': {'simkl': 831411, 'tmdb': '85937'},
      'rank': 14,
      'droprate': '0.8%',
      'runtime': 25,
      'certification': 'TV-MA',
      'country': 'JP',
      'original_language': 'ja',
      'status': 'ended',
      'first_aired': '2019-04-06',
      'last_aired': '2024-06-30',
      'airs': {'day': 'Sunday', 'time': '23:15', 'timezone': 'Asia/Tokyo'},
      'total_episodes': 55,
      'season_name_year': 'Spring 2019',
      'alt_titles': [
        {'name': 'Demon Slayer', 'type': 'official'},
      ],
      'ratings': {
        'simkl': {'rating': 8.7, 'votes': 1850},
        'mal': {'rating': 8.6, 'votes': 1620000},
      },
      'trailers': [
        {
          'name': 'Trailer 1',
          'youtube': 'VQGCKyvzIM4',
          'type': 'trailer',
          'size': 1080,
        },
      ],
      'users_stats': {'watching': 32918, 'completed': 45186, 'total': 85193},
      'users_recommendations': [
        {
          'title': 'Jujutsu Kaisen',
          'year': 2020,
          'type': 'anime',
          'users_percent': '24%',
          'users_count': 75,
          'ids': {'simkl': 1211265},
        },
      ],
      'relations': [
        {
          'title': 'Mugen Ressha Hen',
          'anime_type': 'tv',
          'relation_type': 'sequel',
          'ids': {'simkl': 1738291},
        },
      ],
      'similar': [
        {
          'title': 'Shield Hero',
          'type': 'anime',
          'ids': {'simkl': 695799},
        },
      ],
      'budget': 160000000,
      'revenue': 839030630,
      'release_dates': [
        {
          'iso_3166_1': 'BR',
          'results': [
            {'type': 3, 'release_date': '2010-08-06'},
          ],
        },
      ],
    }, fallbackType: 'anime');
    expect(item.ratings['mal']!.votes, 1620000);
    expect(item.runtime, 25);
    expect(item.country, 'JP');
    expect(item.rank, 14);
    expect(item.trailers.single.url, contains('VQGCKyvzIM4'));
    expect(item.usersStats['watching'], 32918);
    expect(item.recommendations.single.usersPercent, '24%');
    expect(item.relations.single.relationType, 'sequel');
    expect(item.similar.single.simklId, 695799);
    expect(item.releaseDates.single.country, 'BR');
    expect(item.budget, 160000000);
  });

  test('TMDB embaixo: provedores BR, criador, coleção, keywords, tagline', () {
    final ex = TmdbApi.parse({
      'overview': 'Sinopse.',
      'tagline': 'Uma frase.',
      'created_by': [
        {'name': 'Criadora'},
      ],
      'belongs_to_collection': {'name': 'Coleção X'},
      'keywords': {
        'keywords': [
          {'name': 'magia'},
        ],
      },
      'watch/providers': {
        'results': {
          'BR': {
            'flatrate': [
              {'provider_name': 'StreamBR', 'logo_path': '/logo.png'},
            ],
            'rent': [
              {'provider_name': 'AlugaBR'},
            ],
          },
        },
      },
      'credits': {'cast': []},
    });
    expect(ex.providersBr.length, 2);
    expect(ex.providersBr.first.kindLabel, 'Streaming');
    expect(ex.creators, ['Criadora']);
    expect(ex.collection, 'Coleção X');
    expect(ex.keywords, ['magia']);
    expect(ex.tagline, 'Uma frase.');
    expect(ex.hasBottomExtras, isTrue);
  });
  test('cache do detalhe guarda relacionados (não somem na 2ª visita)', () {
    const item = MediaItem(
      title: 'Anime',
      simklId: 1,
      endpointType: 'anime',
      rank: 7,
      ratings: {'simkl': RatingInfo(rating: 8.5, votes: 10)},
      usersStats: {'watching': 3},
      altTitles: [AltTitle(name: 'Alt', type: 'ja')],
      relations: [
        MediaItem(
          title: 'Continuação',
          simklId: 2,
          endpointType: 'anime',
          relationType: 'sequel',
        ),
      ],
      recommendations: [
        MediaItem(
          title: 'Recomendado',
          simklId: 3,
          endpointType: 'anime',
          usersPercent: '87%',
        ),
      ],
      similar: [
        MediaItem(title: 'Parecido', simklId: 4, endpointType: 'anime'),
      ],
    );
    // Forma completa (cache do Detalhe): ida e volta pelo JSON.
    final full = MediaItem.fromCacheJson(
      (jsonDecode(jsonEncode(item.toCacheJson(full: true))) as Map)
          .cast<String, dynamic>(),
    );
    expect(full.relations.single.title, 'Continuação');
    expect(full.relations.single.relationType, 'sequel');
    expect(full.recommendations.single.usersPercent, '87%');
    expect(full.similar.single.simklId, 4);
    expect(full.ratings['simkl']!.votes, 10);
    expect(full.usersStats['watching'], 3);
    expect(full.altTitles.single.type, 'ja');
    // Forma enxuta (base local/busca): sem listas aninhadas.
    final lean = MediaItem.fromCacheJson(
      (jsonDecode(jsonEncode(item.toCacheJson())) as Map)
          .cast<String, dynamic>(),
    );
    expect(lean.relations, isEmpty);
    expect(lean.rank, 7);
  });
}
