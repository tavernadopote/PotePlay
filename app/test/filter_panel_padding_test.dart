// Painéis de filtro (21/12/2026): cantos arredondados não
// podem encostar em Tipo/Sem/Aplicar — respiro interno
// acompanha o raio do painel.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Descobrir: coluna/Sem/Aplicar longe da curva', (tester) async {
    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DiscoverPage())),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Mais filtros'));
    await tester.pump(const Duration(milliseconds: 300));

    final panel = tester.getRect(
      find.byKey(const ValueKey('discover-filters-panel')),
    );
    final tipo = tester.getRect(find.text('Ordenação e preferências'));
    final sem = tester.getRect(find.textContaining('alterações'));
    final aplicar = tester.getRect(
      find.ancestor(
        of: find.text('Aplicar'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(tipo.left - panel.left, greaterThanOrEqualTo(22));
    expect(tipo.top - panel.top, greaterThanOrEqualTo(22));
    expect(sem.left - panel.left, greaterThanOrEqualTo(22));
    expect(panel.right - aplicar.right, greaterThanOrEqualTo(22));
    expect(panel.bottom - aplicar.bottom, greaterThanOrEqualTo(22));
    expect(tester.takeException(), isNull);
  });

  testWidgets('PaginaDeConteudo: Filtros/Sem/Aplicar longe da curva', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(520, 820);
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
      find
          .ancestor(of: find.text('Filtros'), matching: find.byType(Material))
          .first,
    );
    final tipo = tester.getRect(find.text('Ordenação e preferências'));
    final sem = tester.getRect(find.text('Sem filtro ativo'));
    final aplicar = tester.getRect(
      find.ancestor(
        of: find.text('Aplicar filtros'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(tipo.left - panel.left, greaterThanOrEqualTo(24));
    expect(sem.left - panel.left, greaterThanOrEqualTo(24));
    expect(panel.right - aplicar.right, greaterThanOrEqualTo(24));
    expect(panel.bottom - aplicar.bottom, greaterThanOrEqualTo(22));
    expect(tester.takeException(), isNull);
  });
}
