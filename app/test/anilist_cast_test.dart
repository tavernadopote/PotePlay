import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/anilist.dart';

void main() {
  test('elenco AniList: dublador, personagem sem dublador e equipe', () {
    final cast = AniListApi.castFromAniListMedia({
      'characters': {
        'edges': [
          {
            'role': 'MAIN',
            'node': {
              'name': {'full': 'Ayaha'},
              'image': {'medium': 'https://x/ayaha.jpg'},
            },
            'voiceActors': [
              {
                'name': {'full': 'Dubladora Um'},
                'image': {'medium': 'https://x/va.jpg'},
              },
            ],
          },
          {
            'role': 'SUPPORTING',
            'node': {
              'name': {'full': 'Sem Voz'},
              'image': {'medium': 'https://x/sem.jpg'},
            },
            'voiceActors': [],
          },
        ],
      },
      'staff': {
        'edges': [
          {
            'role': 'Director',
            'node': {
              'name': {'full': 'Diretor Um'},
              'image': {'medium': 'https://x/dir.jpg'},
            },
          },
          {
            'role': 'Director',
            'node': {
              'name': {'full': 'Dubladora Um'},
            },
          },
        ],
      },
    });
    // Mesma pessoa como elenco e equipe aparece dos dois
    // lados (dublou e dirigiu); equipe traz job, não papel.
    expect(cast.map((c) => c.name), [
      'Dubladora Um',
      'Sem Voz',
      'Diretor Um',
      'Dubladora Um',
    ]);
    expect(cast.first.character, 'Ayaha');
    expect(cast.first.photoUrl, 'https://x/va.jpg');
    expect(cast[2].job, 'Director');
    expect(cast[2].character, isNull);
    expect(cast.last.job, 'Director');
  });
}
