// Anel de foco oculto por padrão (Leandro, 27/12/2026,
// print no celular): no layout automático do celular/PC o
// toque/mouse deixava um oval maior que o chip "Filmes".
// Regra em todo aparelho: tecla de navegação mostra por
// 5s (renova a cada tecla), ponteiro apaga na hora;
// moldura pinta o retângulo exato do chip.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:shared_preferences/shared_preferences.dart';

int _focusPaints(WidgetTester tester) => find
    .byType(CustomPaint)
    .evaluate()
    .map((e) => e.widget as CustomPaint)
    .where((w) => w.foregroundPainter is PoteFocusPainter)
    .length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Layout automático é o do aparelho real (celular/PC):
    // era ele que vazava o anel, não o layout "celular".
    appSettings.layout = LayoutMode.auto;
    focusRingKeyboardNotifier.value = false;
  });
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    focusRingKeyboardNotifier.value = false;
  });

  Future<FocusNode> pumpChip(WidgetTester tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: FocusRingInputTracker(
          child: Scaffold(
            body: Center(
              child: PoteChoiceChip(
                tv: appSettings.isTvLayout,
                showFocusListenable: focusRingKeyboardNotifier,
                label: 'Filmes',
                selected: true,
                focusNode: node,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    return node;
  }

  testWidgets('automático: foco sem tecla não pinta anel', (tester) async {
    final node = await pumpChip(tester);
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);
    expect(_focusPaints(tester), 0, reason: 'toque/mouse não deixam anel');
  });

  testWidgets('tecla acende, toque apaga, no retângulo exato do chip', (
    tester,
  ) async {
    final node = await pumpChip(tester);
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_focusPaints(tester), 1, reason: 'teclado enxerga onde está');
    // Moldura = chip desenhado, nunca oval maior que o botão.
    final frameRect = tester.getRect(find.byType(PoteExactFocus));
    final chipRect = tester.getRect(find.byType(ChoiceChip));
    expect(frameRect, chipRect);
    expect(
      tester.getSize(find.byType(PoteChoiceChip)).height,
      PoteSpace.visualControlHeight,
      reason: 'caixa de alvo fora da TV é 40, não 48 de TV',
    );
    await tester.tap(find.byType(ChoiceChip));
    await tester.pump();
    expect(_focusPaints(tester), 0, reason: 'toque apaga o anel');
    // Tecla mostra de novo e o timeout apaga sozinho.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_focusPaints(tester), 1);
    await tester.pump(focusRingTimeout - const Duration(seconds: 1));
    expect(_focusPaints(tester), 1, reason: 'ainda dentro da janela');
    await tester.pump(const Duration(seconds: 2));
    expect(_focusPaints(tester), 0, reason: 'timeout apaga sem tecla');
  });

  testWidgets('TV: oculto por padrão, tecla mostra, timeout some', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.tv;
    final node = await pumpChip(tester);
    node.requestFocus();
    await tester.pump();
    expect(_focusPaints(tester), 0, reason: 'oculto por padrão até na TV');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_focusPaints(tester), 1, reason: 'tecla do controle mostra');
    expect(
      tester.getSize(find.byType(PoteChoiceChip)).height,
      PoteSpace.controlHeight,
    );
    // Mouse na TV também apaga; tecla do controle reacende.
    await tester.tap(find.byType(ChoiceChip));
    await tester.pump();
    expect(_focusPaints(tester), 0, reason: 'mouse na TV apaga o anel');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_focusPaints(tester), 1, reason: 'controle reacende');
  });

  test('tema fora da TV: borda/overlay de foco só com teclado', () {
    const focused = {WidgetState.focused};
    var theme = appSettings.theme(Brightness.dark);
    expect(
      theme.outlinedButtonTheme.style!.side!.resolve(focused)!.color,
      isNot(theme.colorScheme.primary),
      reason: 'clique não ganha borda de foco',
    );
    expect(theme.focusColor.a, 0);
    focusRingKeyboardNotifier.value = true;
    theme = appSettings.theme(Brightness.dark);
    expect(
      theme.outlinedButtonTheme.style!.side!.resolve(focused)!.color,
      theme.colorScheme.primary,
    );
    expect(theme.focusColor.a, greaterThan(0));
  });
}
