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
    expect(cast.map((c) => c.name), ['Dubladora Um', 'Sem Voz', 'Diretor Um']);
    expect(cast.first.character, 'Ayaha');
    expect(cast.first.photoUrl, 'https://x/va.jpg');
    expect(cast.last.character, 'Director');
  });
}
