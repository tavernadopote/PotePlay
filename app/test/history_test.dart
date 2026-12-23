// Histórico de assistidos (Leandro, 23/12/2026).
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('rótulo do episódio/filme no histórico', () {
    const item = MediaItem(title: 'Anime', endpointType: 'anime');
    expect(
      WatchHistoryEntry(item: item, episodeKey: '1:4', at: DateTime(2026))
          .episodeLabel,
      'Temporada 1 · Episódio 4',
    );
    expect(
      WatchHistoryEntry(item: item, episodeKey: 'filme', at: DateTime(2026))
          .episodeLabel,
      'Filme assistido',
    );
  });

  test('histórico local persiste na entrada da biblioteca', () {
    final entry = LocalLibraryEntry(
      item: const MediaItem(title: 'Anime', endpointType: 'anime'),
      updatedAt: DateTime(2026, 12, 23),
      lastWatchedAt: DateTime(2026, 12, 23, 10),
      history: [('1:4', DateTime(2026, 12, 23, 10))],
    );
    final back = LocalLibraryEntry.fromJson(entry.toJson())!;
    expect(back.history.single.$1, '1:4');
    expect(back.lastWatchedAt, DateTime(2026, 12, 23, 10));
  });
}
