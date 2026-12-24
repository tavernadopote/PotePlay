// Vidro fosco de verdade 0.2 (Leandro escolheu vidro,
// conceitos Início/Explorar 23/12/2026): blur real no
// celular/PC, fallback opacidade em TV/desempenho/fraco.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/floating.dart';
import 'package:poteplay/glass.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'visual_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPoteVisualFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    appSettings.economicMode = false;
    appSettings.layout = LayoutMode.auto;
    AppSettings.deviceIsTv = false;
    AppSettings.deviceLowRam = false;
    AppSettings.deviceLowMemory = false;
    AppSettings.deviceTotalMemoryMb = 0;
    AppSettings.deviceAvailableMemoryMb = 0;
  });

  test('decisão: vidro só celular/PC com folga', () {
    bool decide({
      bool tv = false,
      bool perf = false,
      bool weak = false,
      bool tight = false,
    }) => frostedGlassEnabled(
      tvLayout: tv,
      performanceMode: perf,
      weakDevice: weak,
      memoryTight: tight,
    );
    expect(decide(), isTrue);
    expect(decide(tv: true), isFalse);
    expect(decide(perf: true), isFalse);
    expect(decide(weak: true), isFalse);
    expect(decide(tight: true), isFalse);
  });

  test('tokens de vidro translúcidos, fallback quase opaco', () {
    for (final brightness in Brightness.values) {
      final theme = appSettings.theme(brightness);
      final tokens = theme.extension<PoteThemeTokens>()!;
      expect(tokens.glass.a, closeTo(0.72, 0.001)); // onda 2: fonte única
      expect(tokens.glassStrong.a, greaterThan(tokens.glass.a));
      expect(tokens.glassFallback.a, greaterThan(0.9));
      expect(tokens.glassBlur, 16);
      expect(theme.chipTheme.backgroundColor, tokens.glass);
      expect(theme.inputDecorationTheme.fillColor, tokens.glass);
      expect(theme.dialogTheme.backgroundColor, tokens.glassStrong);
      expect(theme.bottomSheetTheme.backgroundColor, tokens.glassStrong);
      expect(theme.navigationBarTheme.backgroundColor, Colors.transparent);
      expect(theme.navigationBarTheme.indicatorColor, tokens.accentContainer);
    }
  });

  for (final (w, h) in [(400.0, 800.0), (1280.0, 800.0), (1920.0, 1080.0)]) {
    testWidgets('cena vidro ${w.toInt()} busca/chips/nav/hero', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFF274E13)),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const TvTextField(
                        decoration: InputDecoration(
                          hintText: 'Filme, série ou anime...',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Todos'),
                            selected: true,
                            onSelected: (_) {},
                          ),
                          ChoiceChip(
                            label: const Text('Filmes'),
                            selected: false,
                            onSelected: (_) {},
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FrostedSurface(
                        radius: BorderRadius.circular(999),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text('Em alta'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            bottomNavigationBar: FrostedSurface(
              strong: true,
              radius: BorderRadius.zero,
              child: NavigationBar(
                selectedIndex: 1,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    label: 'Início',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.explore),
                    label: 'Explorar',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // Onda 1: campo de busca virou vidro fingido; blur
      // real só nas superfícies grandes (selo hero + nav),
      // dentro do orçamento de 2 por tela.
      expect(find.byType(BackdropFilter), findsNWidgets(2));
      expect(find.byKey(const ValueKey('frosted-glass')), findsNWidgets(2));
      expect(find.byKey(const ValueKey('fake-glass')), findsWidgets);
      await expectPoteGolden(find.byType(Scaffold), 'glass-${w.toInt()}.png');
    });
  }

  testWidgets('fallback sem blur em desempenho/TV', (tester) async {
    appSettings.economicMode = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(
          body: FrostedSurface(strong: true, child: Text('sheet')),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(
      find.byKey(const ValueKey('frosted-glass-fallback')),
      findsOneWidget,
    );
  });

  testWidgets('janela flutuante nasce em vidro', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showCenteredFloating<void>(
                context,
                builder: (_) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Filtros'),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Filtros'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
  });
}
