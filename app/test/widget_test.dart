import 'package:flutter_test/flutter_test.dart';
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

  testWidgets('app abre na tela inicial com aviso de exemplo', (tester) async {
    await tester.pumpWidget(const PotePlayApp());
    await tester.pump();
    expect(find.text('PotePlay'), findsWidgets);
    expect(find.text('Sem client_id do Simkl'), findsOneWidget);
  });
}
