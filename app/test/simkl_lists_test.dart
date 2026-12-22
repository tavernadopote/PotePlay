import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/simkl.dart';

void main() {
  group('listas Simkl (sem busca global na API)', () {
    test('texto livre não vira busca; link/ID extrai o id', () {
      expect(SimklCustomList.extractListId('anime'), isNull);
      expect(SimklCustomList.extractListId('12345'), 12345);
      expect(
        SimklCustomList.extractListId(
          'https://simkl.com/lists/678/melhor-anime',
        ),
        678,
      );
    });

    test('premium_only de conta gratuita é reconhecido', () {
      expect(SimklCustomList.isPremiumOnly({'error': 'premium_only'}), isTrue);
      expect(SimklCustomList.isPremiumOnly({'items': []}), isFalse);
    });

    test('lista com itens vira títulos do tipo da lista', () {
      final list = SimklCustomList.fromJson({
        'id': 9,
        'name': 'Anime pra ver',
        'media_type': 'anime',
        'counts': {'items': 2},
        'pagination': {'total_pages': 3},
        'items': [
          {
            'title': 'Frieren',
            'year': 2023,
            'ids': {'simkl_id': 111},
          },
          {'title': 'Sem título'},
        ],
      })!;
      expect(list.itemCount, 2);
      expect(list.totalPages, 3);
      expect(list.items, hasLength(1));
      expect(list.items.single.endpointType, 'anime');
      expect(list.items.single.simklId, 111);
    });
  });
}
