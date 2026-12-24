// Foco TV forte sem anel externo (Leandro, 24/12/2026):
// anel quebra a interface e o destaque atual sumia pulando
// de configuração em configuração. Regra: preenchimento
// forte + borda interna de 4px na forma exata + escala
// sutil; interruptor dentro de linha acende a linha inteira.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<CustomPaint> _focusPaints(WidgetTester tester) => find
    .byType(CustomPaint)
    .evaluate()
    .map((e) => e.widget as CustomPaint)
    .where((w) => w.foregroundPainter is TvFocusOverlayPainter)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
  });
  tearDown(() => appSettings.layout = LayoutMode.auto);

  test('preenchimento TV forte, sem anel externo', () {
    expect(PoteAlpha.focusTv, greaterThanOrEqualTo(0.42));
    final main = File('lib/main.dart').readAsStringSync();
    // Borda pintada por dentro (deflate), nunca inflando.
    expect(main, contains('rrect.deflate(2)'));
    expect(main, contains('..strokeWidth = 4'));
    expect(main, isNot(contains('rrect.inflate')));
  });

  test('tema: todo botão tem borda interna de foco na TV', () {
    final theme = appSettings.theme(Brightness.dark);
    const focused = {WidgetState.focused};
    expect(
      theme.filledButtonTheme.style!.side!.resolve(focused)!.width,
      4,
    );
    expect(
      theme.textButtonTheme.style!.side!.resolve(focused)!.width,
      4,
    );
    expect(
      theme.elevatedButtonTheme.style!.side!.resolve(focused)!.width,
      4,
    );
    expect(
      theme.iconButtonTheme.style!.side!.resolve(focused)!.width,
      4,
    );
    expect(
      theme.outlinedButtonTheme.style!.side!.resolve(focused)!.width,
      4,
    );
    expect(
      theme.segmentedButtonTheme.style!.side!.resolve(focused)!.width,
      4,
    );
    // Overlay de foco forte em todos.
    for (final style in [
      theme.filledButtonTheme.style!,
      theme.textButtonTheme.style!,
      theme.iconButtonTheme.style!,
      theme.segmentedButtonTheme.style!,
    ]) {
      expect(style.overlayColor!.resolve(focused)!.a,
          greaterThanOrEqualTo(0.42));
    }
    expect(theme.focusColor.a, greaterThanOrEqualTo(0.42));
  });

  testWidgets('Configurações: foco no interruptor acende a linha inteira',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: ListView(
              children: [
                SwitchListTile(
                  title: const Text('Modo desempenho'),
                  subtitle: const Text('Ajuste um'),
                  value: true,
                  onChanged: (_) {},
                ),
                SwitchListTile(
                  title: const Text('Avançadas'),
                  subtitle: const Text('Ajuste dois'),
                  value: false,
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Tab até cair no interruptor (segunda parada da linha).
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.pump();
    final paints = _focusPaints(tester);
    expect(paints, hasLength(1));
    final overlayRect = tester.getRect(find.byWidget(paints.single));
    final tileRect = tester.getRect(find.byType(SwitchListTile).first);
    // Linha inteira, não o interruptorzinho.
    expect(overlayRect.width, closeTo(tileRect.width, 1));
    expect(overlayRect.height, closeTo(tileRect.height, 1));
    expect(overlayRect.left, closeTo(tileRect.left, 1));
  });

  testWidgets('dropdown focado ganha destaque global (não só sublinhado)',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: DropdownButton<String>(
              value: 'a',
              items: const [
                DropdownMenuItem(value: 'a', child: Text('Assistindo')),
                DropdownMenuItem(value: 'b', child: Text('Quero assistir')),
              ],
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.pump();
    expect(_focusPaints(tester), hasLength(1));
  });

  for (final (w, h) in [(400.0, 800.0), (1280.0, 800.0), (1920.0, 1080.0)]) {
    testWidgets('cena foco Configurações ${w.toInt()}', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: TvGlobalFocusRing(
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SwitchListTile(
                    title: const Text('Modo desempenho'),
                    subtitle: const Text('Linha focada inteira'),
                    value: true,
                    onChanged: (_) {},
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () {},
                    child: const Text('Continuar'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () {},
                    child: const Text('Fontes'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.pump();
      expect(_focusPaints(tester), hasLength(1));
      final golden = File('test/goldens/foco-tv-${w.toInt()}.png');
      if (golden.existsSync()) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/foco-tv-${w.toInt()}.png'),
        );
      }
    });
  }
}
