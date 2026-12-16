// Busca ampliada TMDB (0.0.35): parse de referências, títulos de
// coleção/empresa/palavra-chave e ids nos extras do Detalhe.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  test('search/person|company|collection|keyword: refs com id e página', () {
    final r = TmdbApi.parseSearchRefs({
      'page': 1,
      'total_pages': 3,
      'results': [
        {
          'id': 42,
          'name': 'Park Min-young',
          'known_for_department': 'Acting',
          'profile_path': '/p.jpg',
        },
        {'id': 7, 'name': 'Studio Ghibli', 'logo_path': '/g.png'},
        {'id': 0, 'name': ''}, // sem nome: fora
        {'name': 'Sem id'}, // sem id: fora
      ],
    });
    expect(r.totalPages, 3);
    expect(r.refs.map((e) => e.name), ['Park Min-young', 'Studio Ghibli']);
    expect(r.refs.first.id, 42);
    expect(r.refs.first.subtitle, 'Acting');
    expect(r.refs.first.imageUrl, contains('/p.jpg'));
  });

  test('títulos de coleção/discover: parse com tipo e ano', () {
    final parts = TmdbApi.parseTitleList([
      {'id': 1, 'title': 'Filme Um', 'release_date': '2001-01-01'},
      {'id': 2, 'name': 'Série Dois', 'first_air_date': '2020-06-01'},
    ], mediaType: 'movie');
    expect(parts.length, 2);
    expect(parts.first.mediaType, 'movie');
    expect(parts.first.year, 2001);
    // Sem media_type no JSON, vale o tipo da rota (discover/tv etc.).
    final tv = TmdbApi.parseTitleList([
      {'id': 3, 'name': 'Série Três'},
    ], mediaType: 'tv');
    expect(tv.single.mediaType, 'tv');
  });

  test('extras guardam ids: emissora, empresa, criador, diretor, '
      'coleção, palavra-chave e título localizado', () {
    final ex = TmdbApi.parse({
      'name': 'Título em Português',
      'overview': 'Sinopse.',
      'networks': [
        {'id': 10, 'name': 'tvN'},
      ],
      'production_companies': [
        {'id': 20, 'name': 'Studio Dragon'},
      ],
      'created_by': [
        {'id': 30, 'name': 'Criadora'},
      ],
      'belongs_to_collection': {'id': 40, 'name': 'Franquia X'},
      'keywords': {
        'results': [
          {'id': 50, 'name': 'viagem no tempo'},
        ],
      },
      'credits': {
        'cast': [],
        'crew': [
          {'id': 60, 'name': 'Diretora', 'job': 'Director'},
          {'id': 61, 'name': 'Produtor', 'job': 'Producer'},
        ],
      },
    });
    expect(ex.localizedTitle, 'Título em Português');
    expect(ex.networkRefs.single.id, 10);
    expect(ex.companyRefs.single.id, 20);
    expect(ex.creatorRefs.single.id, 30);
    expect(ex.directorRefs.single.name, 'Diretora');
    expect(ex.collectionRef?.id, 40);
    expect(ex.keywordRefs.single.id, 50);
  });
}
