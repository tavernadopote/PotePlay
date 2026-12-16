import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  test('combined_credits: parse, dedupe cast/crew, recentes primeiro', () {
    final credits = TmdbApi.parsePersonCredits({
      'cast': [
        {'id': 1, 'media_type': 'tv', 'name': 'Série A',
         'first_air_date': '2024-01-01', 'character': 'Heroína',
         'poster_path': '/a.jpg', 'vote_average': 8.1},
        {'id': 2, 'media_type': 'movie', 'title': 'Filme B',
         'release_date': '2019-05-02', 'character': 'Vilã'},
        {'id': 3, 'media_type': 'movie', 'title': ''}, // sem título: fora
      ],
      'crew': [
        {'id': 1, 'media_type': 'tv', 'name': 'Série A', 'job': 'Direção'},
        {'id': 4, 'media_type': 'movie', 'title': 'Filme C',
         'release_date': '2026-01-01', 'job': 'Produção'},
      ],
    });
    expect(credits.map((c) => c.title), ['Filme C', 'Série A', 'Filme B']);
    expect(credits[1].role, 'Heroína');
    expect(credits[1].year, 2024);
    expect(credits[1].posterUrl, contains('w342/a.jpg'));
  });

  test('elenco guarda o id da pessoa', () {
    final m = CastMember.fromTmdb(
        {'id': 42, 'name': 'Park Min-young', 'character': 'Kang Yi-ji'});
    expect(m.id, 42);
  });
}
