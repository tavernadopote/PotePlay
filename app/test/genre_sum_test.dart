// Gêneros somados (Leandro, 28/12/2026): Romance + Comédia
// exige os dois (E, não OU); escolher outro adiciona, não troca.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/trakt.dart';

void main() {
  test('toggleGenre soma, tira e limpa sem trocar o outro', () {
    var f = const DiscoverFilters(type: 'movie');
    f = f.toggleGenre('romance');
    expect(f.allGenres, ['romance']);
    f = f.toggleGenre('comedy');
    expect(f.genre, 'romance');
    expect(f.extraGenres, ['comedy']);
    expect(f.allGenres, ['romance', 'comedy']);
    // Tirar o principal promove o somado, não apaga tudo.
    f = f.toggleGenre('romance');
    expect(f.allGenres, ['comedy']);
    f = f.toggleGenre('all');
    expect(f.allGenres, isEmpty);
    expect(f.isDefault, isTrue);
  });

  test('Trakt: gêneros somados vão juntos no parâmetro', () {
    final p = TraktApi.filterParams(
      genre: 'romance',
      extraGenres: const ['comedy'],
      isShow: false,
    );
    expect(p['genres'], 'romance,comedy');
  });
}
