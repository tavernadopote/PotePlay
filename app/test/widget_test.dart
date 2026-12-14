import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';

void main() {
  test('parse de item do Simkl com nota e pôster pequeno', () {
    final item = MediaItem.fromSimkl({
      'title': 'Teste',
      'year': 2024,
      'endpoint_type': 'anime',
      'type': 'ova',
      'poster': '63/636830_0',
      'ids': {'simkl_id': 123},
      'ratings': {
        'simkl': {'rating': 8.5},
      },
    });
    expect(item.simklId, 123);
    expect(item.rating, 8.5);
    expect(item.typeLabel, 'Anime · OVA');
    expect(item.posterUrl, contains('w=240'));
  });

  test('PKCE gera verifier válido e challenge S256', () {
    final (verifier, challenge) = SimklAuth.pkcePair();
    expect(verifier.length, inInclusiveRange(43, 128));
    expect(challenge, isNot(contains('=')));
    expect(challenge.length, 43);
  });

  testWidgets('app abre na tela inicial com aviso de login', (tester) async {
    await tester.pumpWidget(const PotePlayApp());
    await tester.pump();
    expect(find.text('PotePlay'), findsWidgets);
    expect(find.text('Entre com sua conta do Simkl'), findsOneWidget);
  });
}
