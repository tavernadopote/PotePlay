// Bug TV (Leandro, 24/12/2026): Início só mostrava Continuar
// assistindo; apertando baixo os outros carrosséis não
// apareciam. Causa: scrollCacheExtent 0 no modo desempenho —
// a fileira seguinte, abaixo da dobra, nem era construída,
// então o foco não tinha pra onde descer.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Home mantém um carrossel de cache no modo desempenho', () {
    final src = File('lib/main.dart').readAsStringSync();
    expect(src, isNot(contains('ScrollCacheExtent.pixels(0)')));
    expect(
      'ScrollCacheExtent.pixels(800)'.allMatches(src).length,
      greaterThanOrEqualTo(2),
      reason: 'as duas listas da Home (com e sem catálogo)',
    );
  });

  testWidgets('baixo alcança fileira abaixo da dobra com cache',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            scrollCacheExtent: const ScrollCacheExtent.pixels(800),
            children: [
              for (var i = 0; i < 6; i++)
                SizedBox(
                  height: 300,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: FilledButton(
                      autofocus: i == 0,
                      onPressed: () {},
                      child: Text('Fileira $i'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    // Fileira 3 nasce abaixo da dobra (900 > 720): só existe
    // porque o cache a constrói.
    expect(find.text('Fileira 3', skipOffstage: false), findsOneWidget);
    for (var i = 1; i <= 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(
        find.descendant(
          of: find.byWidget(focused.widget),
          matching: find.text('Fileira $i'),
        ),
        findsOneWidget,
      );
    }
  });
}
