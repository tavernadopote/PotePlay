import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('histórico flutua sobre a grade na largura da barra', () {
    final src = File('lib/main.dart').readAsStringSync();
    // Largura medida da barra, dinâmica com a janela.
    expect(src, contains('_searchBarWidth ='));
    expect(src, contains('width: _searchBarWidth'));
    // Sem o teto fixo antigo que descolava da barra.
    expect(src, isNot(contains('maxWidth: 560')));
    // Dentro da pilha de resultados (overlay), não na
    // coluna que empurrava a grade pra baixo.
    final stack = src.indexOf('clipBehavior: Clip.none');
    final history = src.indexOf('Histórico flutuante sobre a grade');
    expect(stack, greaterThan(0));
    expect(history, greaterThan(stack));
  });
}
