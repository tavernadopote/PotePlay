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
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: Center(child: child)),
    ),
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
    // Assistindo + os 4 tipos do topo de catálogo da amostra.
    expect(find.byType(PoteChoiceChip), findsNWidgets(5));
    expect(find.byType(PoteCatalogTopBar), findsOneWidget);
    expect(find.byIcon(Icons.star_border), findsOneWidget);
    expect(find.text('90 de 45002 títulos'), findsOneWidget);
    expect(find.byType(PoteSelectableCard), findsOneWidget);
    expect(find.byType(PotePanel), findsOneWidget);
    expect(find.byType(PoteUnrollDropdown<String>), findsOneWidget);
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

  testWidgets('dropdown desenrola do botão com procura no topo', (
    tester,
  ) async {
    // Superfície alta: espaço embaixo, desenrola pra baixo
    // a partir do botão (pra cima é só sem espaço).
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? picked;
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 220,
          child: PoteUnrollDropdown<String>(
            value: 'all',
            radius: 20,
            searchHint: 'Procurar gênero',
            options: const [
              ('all', 'Todos'),
              ('action', 'Ação'),
              ('adventure', 'Aventura'),
              ('animation', 'Animação'),
              ('comedy', 'Comédia'),
              ('crime', 'Crime'),
              ('drama', 'Drama'),
              ('family', 'Família'),
              ('fantasy', 'Fantasia'),
              ('history', 'História'),
              ('horror', 'Terror'),
              ('romance', 'Romance'),
            ],
            onChanged: (v) => picked = v,
          ),
        ),
      ),
    );
    final closed = tester.getRect(find.byType(PoteUnrollDropdown<String>));
    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();

    // Mesma largura, mesmo topo, mesmo raio do botão fechado:
    // a lista é o botão desenrolado, não um retângulo solto.
    final open = find.byKey(const ValueKey('pote-unroll-dropdown-open'));
    final openRect = tester.getRect(open);
    expect(openRect.left, closed.left);
    expect(openRect.top, closed.top);
    expect(openRect.width, closed.width);
    expect(openRect.height, greaterThan(closed.height));
    final decoration =
        tester.widget<Container>(open).decoration! as BoxDecoration;
    expect(decoration.borderRadius, BorderRadius.circular(20));
    expect(decoration.border, isNotNull);

    // O topo virou barra de procura e filtra sem acento.
    expect(find.byKey(const ValueKey('pote-unroll-search')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('pote-unroll-search')),
      'comedia',
    );
    await tester.pumpAndSettle();
    expect(find.text('Comédia'), findsOneWidget);
    expect(find.text('Ação'), findsNothing);

    await tester.tap(find.text('Comédia'));
    await tester.pumpAndSettle();
    expect(picked, 'comedy');
    expect(open, findsNothing);
  });

  testWidgets('dropdown que soma mantém aberto e marca todos', (tester) async {
    // Superfície alta: espaço embaixo, desenrola pra baixo
    // a partir do botão (pra cima é só sem espaço).
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final picked = <String>[];
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 220,
          child: PoteUnrollDropdown<String>(
            value: 'romance',
            label: 'Romance + Comédia',
            selectedValues: const {'romance', 'comedy'},
            keepOpen: (v) => v != 'all',
            options: const [
              ('all', 'Todos'),
              ('romance', 'Romance'),
              ('comedy', 'Comédia'),
              ('drama', 'Drama'),
            ],
            onChanged: picked.add,
          ),
        ),
      ),
    );
    expect(find.text('Romance + Comédia'), findsOneWidget);
    await tester.tap(find.text('Romance + Comédia'));
    await tester.pumpAndSettle();
    // Lista curta: sem campo de procura decorativo.
    expect(find.byKey(const ValueKey('pote-unroll-search')), findsNothing);
    expect(find.byIcon(Icons.check), findsNWidgets(2));

    await tester.tap(find.text('Drama'));
    await tester.pumpAndSettle();
    expect(picked, ['drama']);
    expect(
      find.byKey(const ValueKey('pote-unroll-dropdown-open')),
      findsOneWidget,
    );

    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    expect(picked, ['drama', 'all']);
    expect(
      find.byKey(const ValueKey('pote-unroll-dropdown-open')),
      findsNothing,
    );
  });
}
