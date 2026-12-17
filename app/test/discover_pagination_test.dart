// Paginação do Descobrir não apaga o carregado; capa otimizada.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart' show LocalPoster, PosterGrid;
import 'package:poteplay/simkl.dart';

void main() {
  testWidgets('PosterGrid: perto do fim dispara uma vez por tamanho', (
    tester,
  ) async {
    var calls = 0;
    List<MediaItem> items(int n) => [
      for (var i = 0; i < n; i++)
        MediaItem(title: 'T$i', simklId: i, endpointType: 'movies'),
    ];
    Widget app(int n) => MaterialApp(
      home: Scaffold(
        body: PosterGrid(items: items(n), onNearEnd: () => calls++),
      ),
    );
    await tester.pumpWidget(app(30));
    // Rola até o fim várias vezes: uma chamada só.
    for (var i = 0; i < 5; i++) {
      await tester.drag(find.byType(GridView), const Offset(0, -3000));
      await tester.pumpAndSettle();
    }
    expect(calls, 1);
    // Página nova anexada: pode disparar de novo no novo fim.
    await tester.pumpWidget(app(60));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.drag(find.byType(GridView), const Offset(0, -3000));
      await tester.pumpAndSettle();
    }
    expect(calls, 2);
  });

  test('capa otimizada: TMDB w342, Simkl wsrv w=342 q=75', () {
    expect(
      LocalPoster.optimizedUrl('https://image.tmdb.org/t/p/original/abc.jpg'),
      'https://image.tmdb.org/t/p/w342/abc.jpg',
    );
    expect(
      LocalPoster.optimizedUrl(
        'https://wsrv.nl/?url=simkl.in/posters/x_m.webp&w=240&q=80',
      ),
      'https://wsrv.nl/?url=simkl.in/posters/x_m.webp&w=342&q=75',
    );
    // Extensão sem tamanho conhecido: como veio.
    expect(
      LocalPoster.optimizedUrl('https://ex.com/capa.jpg'),
      'https://ex.com/capa.jpg',
    );
  });
}
