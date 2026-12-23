// Continuar assistindo por último assistido de verdade
// (Leandro, 23/12/2026): só adicionado não sobe pro topo.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';

void main() {
  MediaItem item(String title, DateTime? watched) => MediaItem(
    title: title,
    endpointType: 'anime',
    status: 'watching',
    lastWatchedAt: watched,
  );

  test('compareLastWatched: assistido primeiro, adicionado por último', () {
    final items = [
      item('Só adicionado', null),
      item('Antigo', DateTime(2026, 12, 20)),
      item('Recente', DateTime(2026, 12, 23)),
    ]..sort(compareLastWatched);
    expect(items.map((i) => i.title), ['Recente', 'Antigo', 'Só adicionado']);
  });

  test('Atualizado recentemente usa último assistido', () {
    final out = applyTitleListFilters(
      [
        item('Só adicionado', null),
        item('Recente', DateTime(2026, 12, 23)),
      ],
      const TitleListFilters(
        showStatus: true,
        status: 'watching',
        sort: TitleSortFilter.updated,
      ),
    );
    expect(out.first.title, 'Recente');
    expect(out.last.title, 'Só adicionado');
  });

  test('parseLibraryBucket: added_at não vira último assistido', () {
    final out = SimklApi.parseLibraryBucket(
      {
        'anime': [
          {
            'status': 'watching',
            'added_at': '2026-12-23T10:00:00Z',
            'anime': {'title': 'Novo na lista', 'ids': {'simkl': 1}},
          },
          {
            'status': 'watching',
            'last_watched_at': '2026-12-22T10:00:00Z',
            'anime': {'title': 'Assistido ontem', 'ids': {'simkl': 2}},
          },
        ],
      },
      'anime',
    );
    expect(out.first.$2.lastWatchedAt, isNull);
    expect(out.last.$2.lastWatchedAt, isNotNull);
  });
}
