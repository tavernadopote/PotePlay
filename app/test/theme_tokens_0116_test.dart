// Tokens semânticos 0.2: AMOLED preto, escuro suave da
// paleta, claro com scrim leve; fade/botões/pills do tema.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'visual_fonts.dart';

double _contrast(Color a, Color b) {
  double lum(Color c) {
    double f(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
  }

  final hi = math.max(lum(a), lum(b));
  final lo = math.min(lum(a), lum(b));
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPoteVisualFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    appSettings.paletteId = 'verde';
    appSettings.amoledBlack = false;
    appSettings.economicMode = false;
    appSettings.layout = LayoutMode.auto;
  });

  test('AMOLED preto, escuro suave e claro têm tokens próprios', () {
    appSettings.paletteId = 'dracula';
    final soft = appSettings.theme(Brightness.dark);
    final softTokens = soft.extension<PoteThemeTokens>()!;
    expect(softTokens.page, const Color(0xFF282A36));
    expect(soft.navigationBarTheme.backgroundColor, Colors.transparent);
    expect(softTokens.scrim, Colors.black);
    expect(_contrast(softTokens.onScrim, softTokens.scrim), greaterThan(7));

    appSettings.amoledBlack = true;
    final amoled = appSettings.theme(Brightness.dark);
    expect(amoled.extension<PoteThemeTokens>()!.page, Colors.black);
    expect(amoled.scaffoldBackgroundColor, Colors.black);

    appSettings.amoledBlack = false;
    appSettings.paletteId = 'catppuccin';
    final light = appSettings.theme(Brightness.light);
    final lightTokens = light.extension<PoteThemeTokens>()!;
    expect(lightTokens.page, const Color(0xFFEFF1F5));
    expect(lightTokens.scrim, Colors.white);
    expect(lightTokens.fadeStartAlpha, lessThan(softTokens.fadeStartAlpha));
    expect(_contrast(lightTokens.onScrim, lightTokens.scrim), greaterThan(7));
    expect(_contrast(lightTokens.onAccent, lightTokens.accent), greaterThan(3));
    expect(
      _contrast(lightTokens.onAccentContainer, lightTokens.accentContainer),
      greaterThan(4.5),
    );
  });

  test('accent e container vêm do preset ativo', () {
    appSettings.paletteId = 'nord';
    final theme = appSettings.theme(Brightness.dark);
    final tokens = theme.extension<PoteThemeTokens>()!;
    expect(tokens.accent, theme.colorScheme.primary);
    expect(tokens.accentContainer, theme.colorScheme.primaryContainer);
    expect(
      theme.chipTheme.selectedColor,
      tokens.accentContainer.withValues(alpha: 0.85),
    );
    expect(theme.navigationBarTheme.indicatorColor, tokens.accentContainer);
  });

  for (final (name, brightness, amoled) in [
    ('claro', Brightness.light, false),
    ('escuro', Brightness.dark, false),
    ('amoled', Brightness.dark, true),
  ]) {
    for (final (w, h) in [(1920.0, 1080.0), (1280.0, 800.0), (400.0, 800.0)]) {
      testWidgets('detalhe tema $name ${w.toInt()}', (tester) async {
        appSettings.paletteId = 'catppuccin';
        appSettings.amoledBlack = amoled;
        appSettings.layout = w < 600 ? LayoutMode.phone : LayoutMode.auto;
        tester.view.physicalSize = Size(w, h);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const item = MediaItem(
          title: 'Série Tema',
          year: 2026,
          endpointType: 'tv',
          simklId: 1,
          overview: 'Sinopse legível em qualquer tema.',
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: appSettings.theme(brightness),
            home: RepaintBoundary(
              key: const ValueKey('shot'),
              child: const DetailPage(item: item),
            ),
          ),
        );
        await tester.pump();
        expect(find.byKey(const ValueKey('detail-backdrop')), findsOneWidget);
        expect(find.text('Série Tema'), findsOneWidget);
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
        final expected = amoled
            ? Colors.black
            : brightness == Brightness.light
            ? const Color(0xFFEFF1F5)
            : const Color(0xFF1E1E2E);
        expect(scaffold.backgroundColor, expected);
        expect(tester.takeException(), isNull);
        await expectPoteGolden(
          find.byKey(const ValueKey('shot')),
          'detalhe-tema-$name-${w.toInt()}.png',
        );
        // Drena o timer de ritmo do Simkl (pace ~350ms).
        await tester.pump(const Duration(milliseconds: 500));
      });
    }
  }

  testWidgets('blur adulto é só borrão, sem véu de cor', (tester) async {
    // Leandro, 27/12/2026 (print PC, tema claro): opacidade
    // sobre fundo claro + scrim virava sobreposição branca
    // e apagava a capa. Borrão vem do decode minúsculo
    // esticado em opacidade cheia; olho cortado fica.
    appSettings.economicMode = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.light),
        home: Builder(
          builder: (context) => SizedBox(
            width: 100,
            height: 150,
            child: adultCoverFallback(
              context,
              const ColoredBox(color: Colors.red),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(ImageFiltered), findsNothing);
    // Sem Opacity lavando a arte e sem caixa de cor por
    // cima: o único ColoredBox opaco é a própria capa
    // (vermelha); o círculo do olho é transparente.
    expect(find.byType(Opacity), findsNothing);
    final opaque = tester
        .widgetList<ColoredBox>(find.byType(ColoredBox))
        .where((box) => box.color.a > 0)
        .toList();
    expect(opaque, hasLength(1));
    expect(opaque.single.color, Colors.red);
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
  });
}
