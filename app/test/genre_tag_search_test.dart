// Barra de pesquisa de gêneros/tags (Leandro, 28/12/2026):
// o Descobrir só tinha os gêneros curados; as centenas de
// tags do AniList do Detalhe entram no filtro pela coleção
// pública inteira.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/simkl.dart';

void main() {
  test('coleção de tags parseia, dedup e ordena', () {
    final tags = AniListApi.parseTagCollection({
      'MediaTagCollection': [
        {'name': 'Nudity', 'isAdult': true},
        {'name': 'Monster Girl', 'isAdult': false},
        {'name': 'monster girl', 'isAdult': false},
        {'name': '  ', 'isAdult': false},
        {'name': 'Slapstick'},
        'lixo',
      ],
    });
    expect(tags.map((t) => t.name), ['Monster Girl', 'Nudity', 'Slapstick']);
    expect(tags[1].isAdult, isTrue);
    expect(tags[0].isAdult, isFalse);
  });

  test('tag exata da coleção vai como veio, slug capitaliza', () {
    expect(
      AniListApi.variablesFor(
        'Monster Girl',
        page: 1,
        sort: 'popular-this-month',
      ),
      containsPair('tags', ['Monster Girl']),
    );
    expect(
      AniListApi.variablesFor('CGI', page: 1, sort: 'popular-this-month'),
      containsPair('tags', ['CGI']),
    );
    expect(
      AniListApi.variablesFor('school', page: 1, sort: 'popular-this-month'),
      containsPair('tags', ['School']),
    );
  });

  test('tag adulta da coleção é opt-in, comum não', () {
    expect(const DiscoverFilters(type: 'anime', tag: 'Nudity').isAdultTag,
        isTrue);
    expect(
        const DiscoverFilters(type: 'anime', tag: 'Monster Girl').isAdultTag,
        isFalse);
  });
}
