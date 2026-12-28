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
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
  });
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    focusRingKeyboardNotifier.value = false;
  });

  test('preenchimento TV leve + borda 2px, sem anel externo', () {
    expect(PoteAlpha.focusTv, 0.14);
    // Pintura mora no mural (design_system.dart), não mais no main.
    final mural = File('lib/settings/design_system.dart').readAsStringSync();
    // Borda pintada por dentro (deflate), nunca inflando.
    expect(mural, contains('rrect.deflate(1)'));
    expect(mural, contains('..strokeWidth = 2'));
    expect(mural, isNot(contains('rrect.inflate')));
  });

  test('tema: todo botão tem borda interna de 2px na TV', () {
    final theme = appSettings.theme(Brightness.dark);
    const focused = {WidgetState.focused};
    expect(theme.filledButtonTheme.style!.side!.resolve(focused)!.width, 2);
    expect(theme.textButtonTheme.style!.side!.resolve(focused)!.width, 2);
    expect(theme.elevatedButtonTheme.style!.side!.resolve(focused)!.width, 2);
    expect(theme.iconButtonTheme.style!.side!.resolve(focused)!.width, 2);
    expect(theme.outlinedButtonTheme.style!.side!.resolve(focused)!.width, 2);
    expect(theme.segmentedButtonTheme.style!.side!.resolve(focused)!.width, 2);
    // Overlay de foco leve em todos.
    for (final style in [
      theme.filledButtonTheme.style!,
      theme.textButtonTheme.style!,
      theme.iconButtonTheme.style!,
      theme.segmentedButtonTheme.style!,
    ]) {
      expect(
        style.overlayColor!.resolve(focused)!.a,
        closeTo(PoteAlpha.focusTv, 0.001),
      );
    }
    // Uma pintura só na TV: focusColor transparente, senão
    // InkWell/ListTile/chip somam o segundo véu sobre a
    // moldura/foco global (branco duplicado/triplicado).
    expect(theme.focusColor.a, 0);
    expect(
      theme.switchTheme.overlayColor!.resolve(focused)!.a,
      0,
      reason: 'interruptor não pinta dentro da linha focada',
    );
  });

  testWidgets('Configurações: foco no interruptor acende a linha inteira', (
    tester,
  ) async {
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

  testWidgets('dropdown focado ganha destaque global (não só sublinhado)', (
    tester,
  ) async {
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
                  OutlinedButton(onPressed: () {}, child: const Text('Fontes')),
                ],
              ),
            ),
          ),
        ),
      );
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

  testWidgets('Detalhe TV: Assistindo -> Continuar verde não some no foco', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final theme = appSettings.theme(Brightness.dark);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: TvGlobalFocusRing(
            child: Row(
              children: [
                FilledButton(onPressed: () {}, child: const Text('Continuar')),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: () {},
                  child: const Text('Assistindo'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // Começa no Assistindo e anda pro Continuar, como no
    // Detalhe: o foco tem que continuar perceptível.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus;
    expect(focused, isNotNull);
    // Estilo focado do preenchido: borda interna 4px
    // onSurface (clara no escuro) + véu clareando, nunca
    // onPrimary escuro escurecendo o verde.
    final style = theme.filledButtonTheme.style!;
    final side = style.side!.resolve({WidgetState.focused})!;
    expect(side.width, 2);
    expect(side.color, theme.colorScheme.onSurface);
    final overlay = style.overlayColor!.resolve({WidgetState.focused})!;
    expect(overlay.a, closeTo(PoteAlpha.focusTv, 0.001));
    final blended = Color.alphaBlend(overlay, theme.colorScheme.primary);
    expect(
      blended.computeLuminance(),
      greaterThan(theme.colorScheme.primary.computeLuminance()),
      reason: 'foco clareia o verde em vez de escurecer',
    );
    // Borda clara contra a página escura: contraste alto.
    expect(
      side.color.computeLuminance(),
      greaterThan(theme.scaffoldBackgroundColor.computeLuminance() + 0.3),
    );
  });

  testWidgets('molduras aninhadas: uma pintura só, raio da interna', (
    tester,
  ) async {
    appSettings.geometry = GeometryPreset.arredondado;
    addTearDown(() => appSettings.geometry = GeometryPreset.redondo);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: TvFocusFrame(
              radius: 24,
              child: TvFocusFrame(
                radius: 16,
                child: TvFocusFrame(
                  exactRadius: appSettings.geometry.radii.chip,
                  child: ChoiceChip(
                    label: const Text('Chip'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.pump();
    final paints = _focusPaints(tester);
    expect(paints, hasLength(1), reason: 'véu/borda não somam 3x');
    final painter = paints.single.foregroundPainter! as TvFocusOverlayPainter;
    expect(painter.radius, appSettings.geometry.radii.chip);
    expect(painter.fillAlpha, PoteAlpha.focusTv);
  });

  testWidgets('global: card largo usa raio de card, ícone curto é círculo', (
    tester,
  ) async {
    appSettings.geometry = GeometryPreset.redondo;
    final cardNode = FocusNode();
    final iconNode = FocusNode();
    addTearDown(cardNode.dispose);
    addTearDown(iconNode.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: Column(
              children: [
                InkWell(
                  focusNode: cardNode,
                  onTap: () {},
                  child: const SizedBox(width: 320, height: 120),
                ),
                InkWell(
                  focusNode: iconNode,
                  onTap: () {},
                  child: const SizedBox(width: 40, height: 40),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    cardNode.requestFocus();
    await tester.pump();
    await tester.pump();
    var paints = _focusPaints(tester);
    expect(paints, hasLength(1));
    expect(
      (paints.single.foregroundPainter! as TvFocusOverlayPainter).radius,
      GeometryPreset.redondo.radii.card,
      reason: 'nada de oval de botão dentro do card',
    );
    iconNode.requestFocus();
    await tester.pump();
    await tester.pump();
    paints = _focusPaints(tester);
    expect(paints, hasLength(1));
    expect(
      (paints.single.foregroundPainter! as TvFocusOverlayPainter).radius,
      999,
      reason: 'botão curtinho de ícone: círculo intencional',
    );
  });

  test('card de Geometria: foco no raio da opção, não no atual', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('final cardRadius = g.scale(12);'));
    expect(main, contains('radius: cardRadius'));
    // Escala da opção é a configurada dela em qualquer preset.
    expect(GeometryPreset.quadrado.scale(12), 0);
    expect(GeometryPreset.suave.scale(12), closeTo(7.2, 0.001));
    expect(GeometryPreset.arredondado.scale(12), 12);
    expect(GeometryPreset.redondo.scale(12), closeTo(21.6, 0.001));
  });
}
