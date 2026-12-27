// Switch e pílula de tema na TV (Leandro, 21/12/2026):
// foco invisível nos switches (AMOLED e todos) e pílula
// Escuro/Claro/Sistema presa no Escuro. Anel forte, OK
// entra, lados escolhem, OK confirma, voltar cancela.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    focusRingKeyboardNotifier.value = true;
  });
  tearDown(() => focusRingKeyboardNotifier.value = false);

  testWidgets('pílula: OK entra, lado escolhe Claro, OK confirma', (
    tester,
  ) async {
    var mode = ThemeMode.dark;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TvEditGate(
              current: mode,
              onRestore: (v) => setState(() => mode = v as ThemeMode),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.dark, label: Text('Escuro')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('Sistema'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (v) => setState(() => mode = v.first),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // entra
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter); // confirma
    await tester.pumpAndSettle();
    expect(mode, ThemeMode.light);
  });

  testWidgets('pílula: voltar cancela e restaura Escuro', (tester) async {
    var mode = ThemeMode.dark;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TvEditGate(
              current: mode,
              onRestore: (v) => setState(() => mode = v as ThemeMode),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.dark, label: Text('Escuro')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                ],
                selected: {mode},
                onSelectionChanged: (v) => setState(() => mode = v.first),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(mode, ThemeMode.dark);
  });

  test('tema: foco forte em switch/lista/pílula', () {
    final theme = appSettings.theme(Brightness.dark);
    // Uma pintura só na TV: linha/moldura pinta, focusColor e
    // interruptor não somam véu/contorno dentro dela.
    expect(theme.focusColor.a, 0);
    expect(
      theme.switchTheme.overlayColor!.resolve({WidgetState.focused})!.a,
      0,
    );
    final width = theme.switchTheme.trackOutlineWidth!.resolve({
      WidgetState.focused,
    });
    expect(width, 1.0);
    // Focado não parece selecionado: fundo só no selecionado,
    // foco é o véu neutro do overlay.
    final bg = theme.segmentedButtonTheme.style!.backgroundColor!.resolve({
      WidgetState.focused,
    });
    expect(bg, isNull);
    final overlay = theme.segmentedButtonTheme.style!.overlayColor!.resolve({
      WidgetState.focused,
    });
    expect(overlay, isNotNull);
  });
}
