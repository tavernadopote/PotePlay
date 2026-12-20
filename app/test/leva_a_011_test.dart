import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  test('parseExternalIds pega imdb tt e tvdb, ignora lixo', () {
    expect(
      TmdbApi.parseExternalIds({'imdb_id': 'tt1196946', 'tvdb_id': 82484}),
      {'imdb': 'tt1196946', 'tvdb': '82484'},
    );
    expect(TmdbApi.parseExternalIds({'imdb_id': null}), isEmpty);
    expect(TmdbApi.parseExternalIds({'imdb_id': 'xx123'}), isEmpty);
  });

  test('withIds mescla sem perder ids existentes', () {
    final item = MediaItem.fromCacheJson({
      'title': 'O Mentalista',
      'endpoint_type': 'shows',
      'ids': {'tmdb': '5920'},
    });
    final merged = item.withIds({'imdb': 'tt1196946'});
    expect(merged.tmdbId, '5920');
    expect(merged.imdbId, 'tt1196946');
  });

  testWidgets('grade celular 400dp mostra 3 colunas', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final items = [
      for (var i = 0; i < 9; i++)
        MediaItem.fromCacheJson({
          'title': 'Filme $i',
          'endpoint_type': 'movies',
          'ids': {'simkl': '$i'},
        }),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PosterGrid(items: items)),
      ),
    );
    await tester.pump();
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
  });

  testWidgets('seta pra baixo sai do TextField', (tester) async {
    final field = FocusNode();
    final below = FocusNode();
    addTearDown(field.dispose);
    addTearDown(below.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TextFieldEscape(
          child: Scaffold(
            body: Column(
              children: [
                TextField(focusNode: field),
                TextButton(
                  focusNode: below,
                  onPressed: () {},
                  child: const Text('Abaixo'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    field.requestFocus();
    await tester.pump();
    expect(field.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(field.hasFocus, isFalse);
  });
}
