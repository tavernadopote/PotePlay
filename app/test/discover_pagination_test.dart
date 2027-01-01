// Paginação do Descobrir não apaga o carregado; capa otimizada.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart'
    show LocalPoster, PosterGrid, countryMatchesCode, mediaItemOfTmdbTitle, organizeItems;
import 'package:poteplay/tmdb.dart';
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

  testWidgets(
    'PosterGrid: trocar de filtro com mesma contagem não trava o fim',
    (tester) async {
      var calls = 0;
      List<MediaItem> items(int base) => [
        for (var i = 0; i < 30; i++)
          MediaItem(
            title: 'T${base + i}',
            simklId: base + i,
            endpointType: 'movies',
          ),
      ];
      Widget app(int base) => MaterialApp(
        home: Scaffold(
          body: PosterGrid(items: items(base), onNearEnd: () => calls++),
        ),
      );
      await tester.pumpWidget(app(0));
      for (var i = 0; i < 5; i++) {
        await tester.drag(find.byType(GridView), const Offset(0, -3000));
        await tester.pumpAndSettle();
      }
      expect(calls, 1);
      // Outro filtro, mesma quantidade (100 -> 100 no caso
      // real), já parado no fim: dispara de novo sozinho,
      // sem precisar rolar (não há pra onde rolar).
      await tester.pumpWidget(app(1000));
      await tester.pumpAndSettle();
      expect(calls, 2);
    },
  );

  test('mais recentes mesclado: data real, futuro não lidera', () {
    final now = DateTime.now();
    MediaItem item(String t, {DateTime? d, int? y, String type = 'movies'}) =>
        MediaItem(
          title: t,
          endpointType: type,
          year: y ?? d?.year,
          released: type == 'movies' ? d : null,
          firstAired: type == 'movies' ? null : d,
        );
    final items = [
      item('Futuro 2027', d: DateTime(now.year + 1, 6)),
      item('Anime 2019', d: DateTime(2019, 4), type: 'anime'),
      item('Atual', d: now.subtract(const Duration(days: 3))),
      // Ano passado sem data: na virada do ano, 'ano atual'
      // sem data (1º de janeiro) passava na frente do item
      // de 3 dias atrás (dezembro) e o teste quebrava.
      item('Sem data ano passado', y: now.year - 1, type: 'anime'),
      item('Mês passado', d: now.subtract(const Duration(days: 40))),
    ];
    expect(organizeItems(items, 'release-date').map((i) => i.title), [
      'Atual',
      'Mês passado',
      'Sem data ano passado',
      'Anime 2019',
      'Futuro 2027',
    ]);
  });

  test('data do TMDB atravessa pro item e país casa por nome/código', () {
    final movie = mediaItemOfTmdbTitle(
      TmdbTitle(
        tmdbId: 1,
        mediaType: 'movie',
        title: 'Filme',
        releaseDate: DateTime(2026, 12, 20),
      ),
    );
    expect(movie.released, DateTime(2026, 12, 20));
    final tv = mediaItemOfTmdbTitle(
      TmdbTitle(
        tmdbId: 2,
        mediaType: 'tv',
        title: 'Série',
        releaseDate: DateTime(2026, 12, 21),
      ),
    );
    expect(tv.firstAired, DateTime(2026, 12, 21));
    expect(countryMatchesCode('South Korea', 'kr'), isTrue);
    expect(countryMatchesCode('jp', 'kr'), isFalse);
    expect(countryMatchesCode(null, 'kr'), isFalse);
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
