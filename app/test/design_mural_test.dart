// Mural do design system (Leandro, 27/12/2026): botão,
// chip, card e foco nascem de peças únicas. O foco pinta no
// retângulo/raio exatos do componente, sem escala e sem um
// objeto medido por cima cruzando o texto — inclusive no
// card selecionado sobre AMOLED e com escala maior.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/settings/design_system.dart';

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  theme: ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Colors.black,
    extensions: const [PoteGeometry(GeometryPreset.redondo)],
  ),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: Center(child: child)),
  ),
);

List<PoteFocusPainter> _painters(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((w) => w.foregroundPainter)
    .whereType<PoteFocusPainter>()
    .toList();

void main() {
  test('respiro do card protege o texto da curva', () {
    expect(PoteControlMetrics.cardVerticalPadding(0), PoteSpace.sm);
    expect(
      PoteControlMetrics.cardVerticalPadding(25.2),
      greaterThan(PoteSpace.sm),
    );
    expect(PoteControlMetrics.cardVerticalPadding(999), 20);
  });

  testWidgets('mural reúne as peças canônicas', (tester) async {
    await tester.pumpWidget(_app(const PoteDesignMural(tv: true)));
    expect(find.byType(PoteButton), findsNWidgets(2));
    expect(find.byType(PoteChoiceChip), findsOneWidget);
    expect(find.byType(PoteSelectableCard), findsOneWidget);
    expect(find.byType(PotePanel), findsOneWidget);
    expect(find.text('Preto AMOLED'), findsOneWidget);
  });

  testWidgets('foco do card AMOLED é exato e sem escala', (tester) async {
    await tester.pumpWidget(
      _app(
        PoteSelectableCard(
          selected: true,
          width: 132,
          minHeight: 96,
          radius: 25.2,
          semanticLabel: 'Preto AMOLED',
          onTap: () {},
          child: const Text('Preto AMOLED', textAlign: TextAlign.center),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    final cardRect = tester.getRect(find.byType(PoteSelectableCard));
    final exactRect = tester.getRect(find.byType(PoteExactFocus));
    expect(exactRect, cardRect);
    expect(_painters(tester).single.radius, 25.2);
    expect(find.byType(AnimatedScale), findsNothing);
    // Texto nasce dentro do respiro da curva, não sob a borda.
    final textRect = tester.getRect(find.text('Preto AMOLED'));
    expect(textRect.bottom, lessThan(cardRect.bottom - PoteSpace.sm));
  });

  testWidgets('card cresce com a escala em vez de espremer', (tester) async {
    Future<double> heightAt(double scale) async {
      await tester.pumpWidget(
        _app(
          PoteSelectableCard(
            selected: true,
            width: 132,
            minHeight: 96,
            radius: 25.2,
            onTap: () {},
            child: const Text(
              'Preto AMOLED selecionado',
              textAlign: TextAlign.center,
            ),
          ),
          textScale: scale,
        ),
      );
      return tester.getSize(find.byType(PoteSelectableCard)).height;
    }

    final normal = await heightAt(1);
    final large = await heightAt(1.5);
    expect(large, greaterThan(normal));
    expect(tester.takeException(), isNull);
  });

  testWidgets('foco do chip mora só no chip desenhado', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      _app(
        PoteChoiceChip(
          label: 'Assistindo',
          selected: true,
          tv: true,
          focusNode: node,
          onSelected: (_) {},
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();

    expect(
      tester.getRect(find.byType(PoteExactFocus)),
      tester.getRect(find.byType(ChoiceChip)),
    );
    expect(
      tester.getSize(find.byType(PoteChoiceChip)).height,
      PoteSpace.controlHeight,
    );
    expect(_painters(tester).single.radius, 999);
  });
}
