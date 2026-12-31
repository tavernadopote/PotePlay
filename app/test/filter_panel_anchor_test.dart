import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/settings/design_system.dart';

void main() {
  test('painel de filtros desce até um pouco acima da dock', () {
    // Área abaixo da busca: 700; dock publica 76 de respiro.
    expect(
      poteFilterPanelMaxHeight(available: 700, bottomInset: 76),
      700 - 76 - PoteSpace.sm,
    );
    // Sem dock embaixo, usa quase tudo com respiro.
    expect(
      poteFilterPanelMaxHeight(available: 700, bottomInset: 0),
      700 - PoteSpace.sm,
    );
    // Área curta não vira altura negativa.
    expect(poteFilterPanelMaxHeight(available: 150, bottomInset: 76), 150);
  });

  testWidgets('ícone de filtros centrado no estreito', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          extensions: const [PoteGeometry(GeometryPreset.redondo)],
        ),
        home: Scaffold(
          body: PoteCatalogTopBar(
            searchFieldBuilder: (context, metrics) =>
                const TextField(decoration: InputDecoration(hintText: 'x')),
            onFilters: () {},
            filtersKey: const ValueKey('filters-btn'),
          ),
        ),
      ),
    );
    final button = tester.getRect(find.byKey(const ValueKey('filters-btn')));
    final icon = tester.getRect(find.byIcon(Icons.tune));
    expect((icon.center.dx - button.center.dx).abs(), lessThan(0.6));
    expect((icon.center.dy - button.center.dy).abs(), lessThan(0.6));
  });
}
