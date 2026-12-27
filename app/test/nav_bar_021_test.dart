// Barra horizontal TV + foco inicial (Leandro, 24/12/2026):
// app abre com foco no botão Início; destinos em ilha
// flutuante central (conceito Gemini), perfil e
// Configurações como bolinhas separadas nas pontas.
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
    appSettings.navPlacement = NavPlacement.top;
    shellTabNotifier.value = 0;
    // Foco expandindo só na janela pós-tecla (27/12/2026).
    focusRingKeyboardNotifier.value = true;
  });
  tearDown(() {
    focusRingKeyboardNotifier.value = false;
    appSettings.layout = LayoutMode.auto;
    appSettings.navPlacement = NavPlacement.top;
    shellTabNotifier.value = 0;
  });

  testWidgets('barra TV: ilha flutuante central, pontas separadas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Column(
            children: [
              TvTopNavBar(
                selectedIndex: 0,
                onSelect: (_) {},
                onProfile: () {},
                focusNodes: shellNavFocusNodes,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final bar = find.byType(TvTopNavBar);
    expect(tester.getSize(bar).height, PoteDock.horizontalInset);
    expect(tester.getSize(bar).width, 1280);

    // Ilha central solta: não encosta nas pontas, destinos
    // dentro dela, Configurações fora à direita.
    final island = tester.getRect(find.byKey(const ValueKey('top-nav-island')));
    expect(island.left, greaterThan(200));
    expect(island.right, lessThan(1080));
    expect(island.height, PoteDock.islandHeight);
    final settings = tester.getRect(find.byKey(const ValueKey('top-nav-6')));
    expect(settings.left, greaterThan(island.right));
    final home = tester.getRect(find.byKey(const ValueKey('top-nav-0')));
    expect(home.left, greaterThan(island.left));
    expect(home.right, lessThan(island.right));

    // Botão sem nome continua círculo perfeito, agora 36.
    final icon = find.byIcon(Icons.explore_outlined);
    final box = tester.getSize(
      find.ancestor(of: icon, matching: find.byType(AnimatedContainer)).first,
    );
    expect(box, const Size(PoteDock.button, PoteDock.button));

    // Sem golden aqui: PNG antigo no repo + dock menor =
    // pixel diferente na CI, e PNG novo não vai no snapshot
    // de texto (CI 153). As asserções acima são a prova.
  });

  for (final w in [400.0, 1920.0]) {
    testWidgets('barra TV ${w.toInt()}: dock mínima sem estourar', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: Scaffold(
            body: Column(
              children: [
                TvTopNavBar(
                  selectedIndex: 0,
                  onSelect: (_) {},
                  onProfile: () {},
                  focusNodes: shellNavFocusNodes,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(TvTopNavBar)).height,
        PoteDock.horizontalInset,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('barra TV: selecionado expande nome, resto bolinha; '
      'focado expande também', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Column(
            children: [
              TvTopNavBar(
                selectedIndex: 0,
                onSelect: (_) {},
                onProfile: () {},
                focusNodes: shellNavFocusNodes,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    Rect nav(int i) => tester.getRect(find.byKey(ValueKey('top-nav-$i')));
    double opacity(String text) => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.text(text),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;

    // Início selecionado expandido; Descobrir..Atividade e
    // Configurações são bolinhas de 36 só com ícone.
    expect(nav(0).width, greaterThan(88));
    expect(opacity('Início'), 1);
    for (var i = 1; i <= 6; i++) {
      expect(nav(i).width, PoteDock.button, reason: 'destino $i');
      if (i < 6) {
        expect(nav(i).top, nav(0).top, reason: 'destino $i');
      }
    }
    expect(opacity('Descobrir'), 0);
    expect(opacity('Configurações'), 0);
    expect(find.bySemanticsLabel('Configurações'), findsOneWidget);

    // Foco no Descobrir expande o nome sem quebrar a linha;
    // Início segue expandido por estar selecionado.
    shellNavFocusNodes[1].requestFocus();
    await tester.pumpAndSettle();
    expect(nav(1).width, greaterThan(88));
    expect(opacity('Descobrir'), 1);
    expect(nav(0).width, greaterThan(88));
    expect(nav(6).width, PoteDock.button);
    expect(tester.takeException(), isNull);

    // Foco em Configurações: ilha de canto é só ícone,
    // nome na legenda — nunca expande (25/12/2026).
    shellNavFocusNodes[6].requestFocus();
    await tester.pumpAndSettle();
    expect(nav(6).width, PoteDock.button);
    expect(opacity('Configurações'), 0);
    expect(nav(1).width, PoteDock.button);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Configurações TV: sem título redundante ao lado da busca', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const SettingsPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final appBar = find.byType(AppBar);
    expect(
      find.descendant(of: appBar, matching: find.text('Configurações')),
      findsNothing,
    );
    expect(
      find.descendant(of: appBar, matching: find.byType(TextField)),
      findsOneWidget,
    );
  });

  testWidgets('TV abre com foco no botão Início', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Shell(),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      shellNavFocusNodes[0].hasPrimaryFocus,
      isTrue,
      reason: 'abrir o app na TV nasce no Home, sem caçar o foco',
    );
    await tester.pump(const Duration(seconds: 2));
  });
}
