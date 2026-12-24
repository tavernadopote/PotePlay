import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/credits.dart';

void main() {
  test('créditos cobrem fontes e inspirações pedidas', () {
    final names = [
      for (final group in creditGroups)
        for (final entry in group.entries) entry.name,
    ].join(' | ');
    for (final expected in [
      'Simkl',
      'TMDB',
      'AniList',
      'Trakt',
      'MyAnimeList',
      'Fribb/anime-lists',
      'Seanime',
      'Jellyfin',
      'Arvio',
      'Nuvio',
      'Stremio',
      'Kototoro',
      'SmartTube',
      'Just Player',
      'FFmpeg',
      'MALSync',
    ]) {
      expect(names, contains(expected), reason: expected);
    }
    // Toda entrada explica o papel; link, quando existe, é https.
    for (final group in creditGroups) {
      for (final entry in group.entries) {
        expect(entry.role.trim(), isNotEmpty, reason: entry.name);
        if (entry.url != null) {
          expect(entry.url, startsWith('https://'), reason: entry.name);
        }
      }
    }
  });
}
