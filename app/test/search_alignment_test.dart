// Alinhamento vertical dos campos (relato Leandro
// 25/12/2026: texto da busca acima do ícone): centro do
// texto e centro do ícone na mesma linha, campo do app e
// campo cru pelo tema.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'visual_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPoteVisualFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('busca: texto e ícone centrados 400', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                TvTextField(
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Buscar nesta página',
                    border: OutlineInputBorder(),
                  ),
                ),
                SizedBox(height: 16),
                TextField(
                  decoration: InputDecoration(
                    labelText: 'Buscar canal',
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final icons = find.byIcon(Icons.search);
    expect(icons, findsNWidgets(2));
    for (final (icon, text) in [
      (icons.first, find.text('Buscar nesta página')),
      (icons.last, find.text('Buscar canal')),
    ]) {
      final iconCenter = tester.getCenter(icon).dy;
      final textCenter = tester.getCenter(text).dy;
      expect(
        (iconCenter - textCenter).abs(),
        lessThan(3),
        reason: 'ícone $iconCenter x texto $textCenter',
      );
    }
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/busca-alinhamento-400.png'),
    );
  });
}
