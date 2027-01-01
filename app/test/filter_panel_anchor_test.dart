import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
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

  test('celular reserva a dock mesmo com posição de PC/TV no topo', () {
    // Regressão 01/01/2027: posição padrão é topo, mas a
    // ilha do celular flutua embaixo — painel passava
    // atrás dela porque a reserva exigia posição inferior.
    expect(
      poteFilterBottomReserve(
        phone: true,
        island: true,
        bottomPlacement: false,
        systemBottom: 24,
        phoneIslandHeight: 56,
      ),
      24 + 8 + 56,
    );
    // Fixada reserva no fluxo: só sistema.
    expect(
      poteFilterBottomReserve(
        phone: true,
        island: false,
        bottomPlacement: false,
        systemBottom: 24,
        phoneIslandHeight: 56,
      ),
      24,
    );
    // Largo: ilha inferior reserva o inset publicado;
    // topo/lateral não.
    expect(
      poteFilterBottomReserve(
        phone: false,
        island: true,
        bottomPlacement: true,
        systemBottom: 0,
        phoneIslandHeight: 0,
      ),
      PoteDock.horizontalInset,
    );
    expect(
      poteFilterBottomReserve(
        phone: false,
        island: true,
        bottomPlacement: false,
        systemBottom: 0,
        phoneIslandHeight: 0,
      ),
      0,
    );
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

  testWidgets('celular 411x914: painel Descobrir acima da dock', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.phone;
    appSettings.navPlacement = NavPlacement.top;
    appSettings.navStyle = NavStyle.island;
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DiscoverPage())),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Mais filtros'));
    await tester.pump(const Duration(milliseconds: 300));
    final panel = tester.getRect(
      find.byKey(const ValueKey('discover-filters-panel')),
    );
    final aplicar = tester.getRect(
      find.ancestor(
        of: find.text('Aplicar'),
        matching: find.byType(FilledButton),
      ),
    );
    // Dock do celular: ilha ~60 + margem 8 no fim da tela.
    expect(panel.bottom, lessThanOrEqualTo(914 - 68));
    expect(aplicar.bottom, lessThanOrEqualTo(panel.bottom));
    expect(aplicar.bottom, lessThanOrEqualTo(914 - 68));
    expect(tester.takeException(), isNull);
  });

  testWidgets('celular 411x914: painel da grade acima da dock', (tester) async {
    appSettings.layout = LayoutMode.phone;
    appSettings.navPlacement = NavPlacement.top;
    appSettings.navStyle = NavStyle.island;
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleListFiltersBar(
            filters: const TitleListFilters(),
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('content-page-filters')));
    await tester.pumpAndSettle();
    final panel = tester.getRect(
      find.byKey(const ValueKey('content-filters-panel')),
    );
    expect(panel.bottom, lessThanOrEqualTo(914 - 68));
    expect(tester.takeException(), isNull);
  });
}

// Regressão visual 01/01/2027 (prints do Leandro, Moto
// G84 ~411x914): painel do Descobrir e das grades termina
// acima da dock, com Aplicar inteiro visível acima dela.
