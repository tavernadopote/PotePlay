// Título/sinopse selecionáveis sem rolagem própria
// (Leandro, 31/12/2026): SelectableText roubava o arrasto
// da página; SelectionArea+Text seleciona segurando e o
// arrastar rola a página.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/text_context_menu.dart';

void main() {
  testWidgets('texto selecionável não é SelectableText rolável', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [poteSelectableText('Sinopse longa ' * 40, maxLines: 3)],
          ),
        ),
      ),
    );
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('sem seleção (TV) é Text comum', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: poteSelectableText('Título', selectable: false)),
      ),
    );
    expect(find.byType(SelectionArea), findsNothing);
    expect(find.text('Título'), findsOneWidget);
  });
}
