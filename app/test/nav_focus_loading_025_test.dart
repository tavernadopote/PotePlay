// TV (Leandro, 25/12/2026): botão de navegação expansível
// duplicava a pílula de foco (pintor próprio + overlay
// global medido antes de expandir) e o carregamento eram
// dois retângulos sem significado. Uma pintura só e
// spinner Material.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
    appSettings.navPlacement = NavPlacement.top;
    shellTabNotifier.value = 0;
  });
  tearDown(() {
    focusRingKeyboardNotifier.value = false;
    appSettings.layout = LayoutMode.auto;
    shellTabNotifier.value = 0;
  });

  testWidgets('foco em Minha Lista pinta uma pílula só', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: Column(
              children: [
                TvTopNavBar(
                  selectedIndex: 2,
                  onSelect: (_) {},
                  onProfile: () {},
                  focusNodes: shellNavFocusNodes,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    shellNavFocusNodes[2].requestFocus();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final painters = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .where((p) => p.foregroundPainter is TvFocusOverlayPainter)
        .length;
    expect(painters, 1, reason: 'foco expansível = uma pintura só');
  });

  testWidgets('carregando é spinner, sem retângulos', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(body: PoteStateView.loading()),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(AspectRatio), findsNothing);
    expect(find.text('Carregando…'), findsOneWidget);
  });
}
