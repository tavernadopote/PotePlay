// Lista básica + pesquisa de países (Leandro, 28/12/2026):
// país era dropdown com ~55 opções e sem procura — fora da
// lista, não existia pra filtrar. Agora são os 249 países
// ISO, básicos visíveis sem procurar e o resto pela barra,
// mesmo molde de gêneros/tags.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/countries.dart';

void main() {
  test('são todos os 249 países ISO, sem código repetido', () {
    expect(appCountries.length, 249);
    expect(appCountries.map((c) => c.code).toSet().length, 249);
    // Fora da lista antiga de ~55: existiam pra fonte, não
    // existiam pro filtro.
    expect(countryByCode('ph')?.name, 'Filipinas');
    expect(countryByCode('ng')?.name, 'Nigéria');
    expect(countryByCode('is')?.name, 'Islândia');
  });

  test('sem procura, só a lista básica', () {
    final basic = searchCountries('');
    expect(basic.map((c) => c.code), basicCountryCodes);
    expect(basic.first.name, 'Brasil');
    expect(basic.map((c) => c.code), containsAll(['jp', 'kr', 'us']));
    expect(basic.map((c) => c.code), isNot(contains('ph')));
  });

  test('procura acha qualquer país, com ou sem acento', () {
    expect(searchCountries('filipinas').map((c) => c.code), ['ph']);
    expect(searchCountries('japao').map((c) => c.code), ['jp']);
    expect(searchCountries('Japão').map((c) => c.code), ['jp']);
    expect(searchCountries('coreia').map((c) => c.code),
        containsAll(['kr', 'kp']));
    // Nome em inglês e código também acham.
    expect(searchCountries('south korea').map((c) => c.code), ['kr']);
    expect(searchCountries('KR').map((c) => c.code), contains('kr'));
    expect(searchCountries('holanda').map((c) => c.code), ['nl']);
    expect(searchCountries('xyzzy'), isEmpty);
  });

  test('nome da fonte casa com o código escolhido', () {
    expect(countryMatchesCode('South Korea', 'kr'), isTrue);
    expect(countryMatchesCode('Korea', 'kr'), isTrue);
    expect(countryMatchesCode('Philippines', 'ph'), isTrue);
    expect(countryMatchesCode('Filipinas', 'ph'), isTrue);
    expect(countryMatchesCode('USA', 'us'), isTrue);
    expect(countryMatchesCode('Holland', 'nl'), isTrue);
    expect(countryMatchesCode('jp', 'kr'), isFalse);
    expect(countryMatchesCode(null, 'kr'), isFalse);
    expect(countryMatchesCode('Nárnia', 'kr'), isFalse);
  });

  test('countryCodeOf resolve código, nome e apelido', () {
    expect(countryCodeOf('JP'), 'jp');
    expect(countryCodeOf('Japan'), 'jp');
    expect(countryCodeOf('Japão'), 'jp');
    expect(countryCodeOf('Philippines'), 'ph');
    expect(countryCodeOf('Korea'), 'kr');
    expect(countryCodeOf(''), isNull);
    expect(countryCodeOf(null), isNull);
    expect(countryCodeOf('Nárnia'), isNull);
  });
}
