import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/floating.dart';
import 'package:poteplay/settings.dart';

void main() {
  testWidgets('menu ancorado: sobreposição visível, setas, OK e voltar', (
    tester,
  ) async {
    String? chosen;
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  chosen = await showAnchoredOptions<String>(
                    context,
                    options: const [
                      AnchoredOption(value: 'play', label: 'Assistir'),
                      AnchoredOption(value: 'sources', label: 'Fontes'),
                      AnchoredOption(value: 'toggle', label: 'Marcar'),
                    ],
                  );
                  completed = true;
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );

    // Anel só na janela pós-tecla (27/12/2026): na TV o
    // menu abre pela tecla de opções, não por toque.
    focusRingKeyboardNotifier.value = true;
    addTearDown(() => focusRingKeyboardNotifier.value = false);
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    bool hasRing(String label) {
      final materials = find.ancestor(
        of: find.text(label),
        matching: find.byType(Material),
      );
      return tester.widgetList<Material>(materials).any(
        (m) => m.color != null && m.color!.a > 0.05 && m.color!.a < 0.5,
      );
    }

    final menuRect = tester.getRect(find.text('Assistir'));
    expect(menuRect.left, greaterThan(100));
    expect(menuRect.top, greaterThan(50));
    expect(hasRing('Assistir'), isTrue);
    expect(hasRing('Fontes'), isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(hasRing('Assistir'), isFalse);
    expect(hasRing('Fontes'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(chosen, 'sources');

    completed = false;
    chosen = 'sentinela';
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(chosen, isNull);
  });
}
