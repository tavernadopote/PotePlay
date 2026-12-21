import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/floating.dart';

void main() {
  testWidgets('menu ancorado: anel visível, setas, OK e voltar', (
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

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    bool hasRing(String label) {
      final containers = find.ancestor(
        of: find.text(label),
        matching: find.byType(Container),
      );
      return tester.widgetList<Container>(containers).any((container) {
        final decoration = container.decoration;
        return decoration is BoxDecoration &&
            decoration.border is Border &&
            (decoration.border! as Border).top.width == 3 &&
            (decoration.border! as Border).top.color != Colors.transparent;
      });
    }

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
