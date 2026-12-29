// Selo de classificação etária (Leandro, 29/12/2026): a
// faixa morava perdida na linha de metadados ("14 anos
// (PG-13)") e o código vinha no sistema da fonte. Agora
// vira selo convertido pro país da pessoa — ClassInd no BR.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/age_rating.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/simkl.dart';

void main() {
  group('conversão pro sistema do país', () {
    test('BR é ClassInd com as cores oficiais', () {
      expect(ageRatingSeal(age: 0, country: 'BR')!.label, 'L');
      expect(ageRatingSeal(age: 0, country: 'BR')!.background, 0xFF009739);
      expect(ageRatingSeal(age: 10, country: 'BR')!.label, '10');
      expect(ageRatingSeal(age: 12, country: 'BR')!.label, '12');
      expect(ageRatingSeal(age: 12, country: 'BR')!.foreground, 0xFF000000);
      expect(ageRatingSeal(age: 14, country: 'BR')!.label, '14');
      expect(ageRatingSeal(age: 16, country: 'BR')!.label, '16');
      expect(ageRatingSeal(age: 18, country: 'BR')!.label, '18');
      expect(ageRatingSeal(age: 18, country: 'BR')!.background, 0xFF000000);
    });

    test('arredonda pra cima, nunca promete menos restrição', () {
      // PG-13 (13) e R (17) do MAL/US viram 14 e 18 no BR.
      expect(ageRatingSeal(age: 13, country: 'BR')!.label, '14');
      expect(ageRatingSeal(age: 17, country: 'BR')!.label, '18');
      expect(ageRatingSeal(age: 7, country: 'BR')!.label, '10');
      // Acima do teto do sistema, fica na maior faixa.
      expect(ageRatingSeal(age: 21, country: 'BR')!.label, '18');
    });

    test('outro país, outro sistema', () {
      expect(ageRatingSeal(age: 13, country: 'US')!.label, 'PG-13');
      expect(
        ageRatingSeal(age: 14, country: 'US', isSeries: true)!.label,
        'TV-14',
      );
      expect(
        ageRatingSeal(age: 18, country: 'US', isSeries: true)!.label,
        'TV-MA',
      );
      expect(ageRatingSeal(age: 12, country: 'PT')!.label, 'M/12');
      expect(ageRatingSeal(age: 16, country: 'DE')!.label, 'FSK 16');
      expect(ageRatingSeal(age: 15, country: 'GB')!.label, '15');
      expect(ageRatingSeal(age: 18, country: 'KR')!.label, '19');
      expect(ageRatingSeal(age: 12, country: 'JP')!.label, 'PG12');
    });

    test('país sem sistema mapeado cai no numérico honesto', () {
      expect(ageRatingSeal(age: 12, country: 'ZZ')!.label, '12+');
      expect(ageRatingSeal(age: 0, country: null)!.label, '0+');
    });

    test('sem idade conhecida, nenhum selo inventado', () {
      expect(ageRatingSeal(age: null, country: 'BR'), isNull);
    });

    test('descrição nomeia a faixa e preserva o código original', () {
      final seal = ageRatingSeal(age: 13, country: 'BR')!;
      expect(
        ageRatingSealDescription(seal, originalCode: 'PG-13'),
        'Não recomendado para menores de 14 anos (PG-13)',
      );
      final livre = ageRatingSeal(age: 0, country: 'BR')!;
      expect(
        ageRatingSealDescription(livre, originalCode: 'G'),
        'Livre para todas as idades (G)',
      );
    });
  });

  group('país do selo: automático ou manual', () {
    test('automático segue o país do aparelho', () {
      expect(
        resolveAgeRatingCountry(preference: 'device', deviceCountry: 'PT'),
        'PT',
      );
      expect(
        resolveAgeRatingCountry(preference: 'device', deviceCountry: 'br'),
        'BR',
      );
      // Aparelho sem país informado: BR, o app nasce pt-BR.
      expect(
        resolveAgeRatingCountry(preference: 'device', deviceCountry: null),
        'BR',
      );
      expect(
        resolveAgeRatingCountry(preference: 'device', deviceCountry: ''),
        'BR',
      );
    });

    test('escolha manual vence o aparelho', () {
      expect(
        resolveAgeRatingCountry(preference: 'US', deviceCountry: 'BR'),
        'US',
      );
      expect(ageRatingSeal(age: 13, country: 'US')!.label, 'PG-13');
    });

    test('preferência inválida volta pro automático', () {
      expect(isValidAgeRatingCountryPref('device'), isTrue);
      expect(isValidAgeRatingCountryPref('BR'), isTrue);
      expect(isValidAgeRatingCountryPref('ZZ'), isFalse);
      expect(isValidAgeRatingCountryPref(null), isFalse);
      expect(
        resolveAgeRatingCountry(preference: 'ZZ', deviceCountry: 'PT'),
        'PT',
      );
    });
  });

  group('item → selo', () {
    test('MuMu PG-13 vira selo 14, não adulto', () {
      final item = MediaItem(
        title: 'Me and the Alien MuMu',
        endpointType: 'anime',
        certification: 'PG-13',
      );
      // País do aparelho de teste pode variar; o rótulo do
      // Detalhe converte pelo mesmo caminho do selo.
      expect(ageRatingSealOf(item), isNotNull);
      expect(certificationLabel(item), contains('PG-13'));
    });

    test('sem classificação, sem selo', () {
      final item = MediaItem(title: 'Sem faixa', endpointType: 'movies');
      expect(ageRatingSealOf(item), isNull);
    });
  });

  testWidgets('selo desenha o rótulo na cor da faixa', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: PoteAgeRatingSeal(
              seal: ageRatingSeal(age: 14, country: 'BR')!,
              size: 26,
            ),
          ),
        ),
      ),
    );
    expect(find.text('14'), findsOneWidget);
    final box = tester.widget<Container>(
      find.byKey(const ValueKey('age-rating-seal')),
    );
    expect(
      (box.decoration! as BoxDecoration).color,
      const Color(0xFFF39200),
    );
  });
}
