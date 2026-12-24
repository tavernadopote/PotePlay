// Barra horizontal TV + foco inicial (Leandro, 24/12/2026):
// app abre com foco no botão Início; barra minimizada
// (48 = 3/4 de 64), esticada de ponta a ponta, sem borda
// lateral cortada/clareando e com cor fraca.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/glass.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    appSettings.navPlacement = NavPlacement.top;
    shellTabNotifier.value = 0;
  });
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    appSettings.navPlacement = NavPlacement.top;
    shellTabNotifier.value = 0;
  });

  testWidgets('barra TV: 48 de altura, ponta a ponta, sem borda, cor fraca', (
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
    expect(tester.getSize(bar).height, 48);
    expect(tester.getSize(bar).width, 1280);
    expect(tester.getTopLeft(bar), Offset.zero);

    // Superfície sem borda em volta e cor fraca (página no
    // fallback da TV, não o cinza elevado que clareava).
    final surface = tester.widget<FrostedSurface>(
      find.descendant(of: bar, matching: find.byType(FrostedSurface)).first,
    );
    expect(surface.borderless, isTrue);
    expect(surface.subtle, isTrue);
    final decorated = tester.widget<DecoratedBox>(
      find.descendant(of: bar, matching: find.byType(DecoratedBox)).first,
    );
    final decoration = decorated.decoration as BoxDecoration;
    expect(decoration.border, isNull);
    final tokens = appSettings
        .theme(Brightness.dark)
        .extension<PoteThemeTokens>()!;
    expect(decoration.color, isNot(tokens.glassFallback));

    // Botão sem nome continua círculo perfeito, agora 40.
    final icon = find.byIcon(Icons.explore_outlined);
    final box = tester.getSize(
      find.ancestor(of: icon, matching: find.byType(AnimatedContainer)).first,
    );
    expect(box, const Size(40, 40));

    final golden = File('test/goldens/barra-tv-1280.png');
    if (golden.existsSync()) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/barra-tv-1280.png'),
      );
    }
  });

  for (final w in [400.0, 1920.0]) {
    testWidgets('barra TV ${w.toInt()}: altura 48 sem estourar', (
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
      await tester.pump();
      expect(tester.getSize(find.byType(TvTopNavBar)).height, 48);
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

    // Início selecionado expandido; Descobrir..Canais e
    // Configurações são bolinhas de 40 só com ícone.
    expect(nav(0).width, greaterThan(96));
    expect(opacity('Início'), 1);
    for (var i = 1; i <= 5; i++) {
      expect(nav(i).width, 40, reason: 'destino $i');
      expect(nav(i).top, nav(0).top, reason: 'destino $i');
    }
    expect(opacity('Descobrir'), 0);
    expect(opacity('Configurações'), 0);
    expect(find.bySemanticsLabel('Configurações'), findsOneWidget);

    // Foco no Descobrir expande o nome sem quebrar a linha;
    // Início segue expandido por estar selecionado.
    shellNavFocusNodes[1].requestFocus();
    await tester.pumpAndSettle();
    expect(nav(1).width, greaterThan(96));
    expect(opacity('Descobrir'), 1);
    expect(nav(0).width, greaterThan(96));
    expect(nav(5).width, 40);
    expect(tester.takeException(), isNull);

    // Foco em Configurações: nome expande na ponta direita.
    shellNavFocusNodes[5].requestFocus();
    await tester.pumpAndSettle();
    expect(nav(5).width, greaterThan(120));
    expect(opacity('Configurações'), 1);
    expect(nav(1).width, 40);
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
