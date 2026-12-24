// Onda 3 da remaquiagem: telas grandes migradas pros
// componentes/tokens do design system (23/12/2026).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'visual_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPoteVisualFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('telas grandes sem estado de carregamento montado à mão', () {
    for (final path in ['lib/main.dart', 'lib/channels.dart']) {
      final source = File(path).readAsStringSync();
      expect(
        source.contains('Center(child: CircularProgressIndicator'),
        isFalse,
        reason: '$path deve usar PoteStateView.loading',
      );
      expect(source.contains('PoteStateView.loading'), isTrue);
      expect(source.contains('PoteSpace.'), isTrue);
    }
    final cast = File('lib/cast_ui.dart').readAsStringSync();
    expect(cast.contains('PoteSpace.'), isTrue);
  });

  for (final (w, h) in [(400.0, 800.0), (1280.0, 800.0), (1920.0, 1080.0)]) {
    testWidgets('componentes simétricos ${w.toInt()}', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: Scaffold(
            body: ListView(
              children: [
                const PageHeader(
                  title: 'Minha Lista',
                  subtitle: 'Sua biblioteca',
                ),
                SearchFilterBar(
                  searchField: const TextField(
                    decoration: InputDecoration(hintText: 'Buscar...'),
                  ),
                  onFilters: () {},
                  activeFilters: 2,
                ),
                // Componente de página nasce com a margem de
                // página; painel é superfície e recebe a
                // margem de quem chama (convenção única).
                const ChipRow(
                  children: [
                    ChoiceChip(label: Text('Todos'), selected: true),
                    ChoiceChip(label: Text('Filmes'), selected: false),
                    ChoiceChip(label: Text('Séries'), selected: false),
                    ChoiceChip(label: Text('Anime'), selected: false),
                  ],
                ),
                const SectionHeader(title: 'Continuar assistindo'),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: PoteSpace.pageMargin(width: w, tv: false),
                  ),
                  child: const PotePanel(child: Text('Painel padronizado')),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: PoteSpace.pageMargin(width: w, tv: false),
                    vertical: PoteSpace.sm,
                  ),
                  child: Wrap(
                    spacing: PoteSpace.xs,
                    runSpacing: PoteSpace.xs,
                    children: [
                      PoteButton(label: 'Assistir', onPressed: () {}),
                      PoteButton(
                        label: 'Detalhes',
                        variant: PoteButtonVariant.secondary,
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
                const SizedBox(
                  height: 220,
                  child: PoteStateView.empty(message: 'Nada por aqui ainda.'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Minha Lista'), findsOneWidget);
      expect(find.text('Filtros'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Badge de filtros dentro da tela, sem corte na margem.
      final badge = tester.getRect(find.byType(Badge));
      expect(badge.right, lessThanOrEqualTo(w));
      expect(badge.left, greaterThanOrEqualTo(0));
      await expectPoteGolden(
        find.byType(Scaffold),
        'design-system-onda3-${w.toInt()}.png',
      );
    });
  }
}
