// Fila AniList/Trakt: edição offline persiste e redução só
// viaja marcada como ação manual explícita.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tracking.dart';

void main() {
  test('pending destination sync round-trip mínimo', () {
    const pending = PendingDestinationSync(
      kind: TrackerKind.anilist,
      item: MediaItem(
        title: 'Anime',
        endpointType: 'anime',
        simklId: 7,
        ids: {'anilist': '42'},
      ),
      status: 'watching',
      progress: 3,
      episodesWatched: [EpisodeItem(number: 3, season: 1)],
    );
    final back = PendingDestinationSync.fromJson(pending.toJson())!;
    expect(back.kind, TrackerKind.anilist);
    expect(back.item.ids['anilist'], '42');
    expect(back.progress, 3);
    expect(back.explicitReduction, isFalse);
    expect(back.dedupeKey, pending.dedupeKey);
  });

  test('desmarcar viaja como redução explícita', () {
    const pending = PendingDestinationSync(
      kind: TrackerKind.trakt,
      item: MediaItem(title: 'Série', endpointType: 'tv', simklId: 9),
      episodesUnwatched: [EpisodeItem(number: 2, season: 1)],
      explicitReduction: true,
    );
    final back = PendingDestinationSync.fromJson(pending.toJson())!;
    expect(back.explicitReduction, isTrue);
    expect(back.episodesUnwatched.single.number, 2);
  });
}
