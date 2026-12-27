// Barra de navegação configurável (Leandro, 24/12/2026):
// posição esquerda/direita/topo/inferior, ilha flutuante
// ou fixada ocupando a tela, sempre visível ou auto-oculta
// 3–5 s após o foco sair (reaparece ao navegar pra ela),
// tudo persistido por perfil.
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _shell() =>
    MaterialApp(theme: appSettings.theme(Brightness.dark), home: const Shell());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    appSettings.navPlacement = NavPlacement.top;
    appSettings.navStyle = NavStyle.island;
    appSettings.navVisibility = NavVisibility.always;
    appSettings.navAutoHideSeconds = 4;
    shellTabNotifier.value = 0;
  });
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    appSettings.navPlacement = NavPlacement.top;
    appSettings.navStyle = NavStyle.island;
    appSettings.navVisibility = NavVisibility.always;
    shellTabNotifier.value = 0;
  });

  test('parse: side antigo vira esquerda, padrões seguros', () {
    expect(parseNavPlacement('side'), NavPlacement.left);
    expect(parseNavPlacement('right'), NavPlacement.right);
    expect(parseNavPlacement('bottom'), NavPlacement.bottom);
    expect(parseNavPlacement(null), NavPlacement.top);
    expect(parseNavStyle('fixed'), NavStyle.fixed);
    expect(parseNavStyle(null), NavStyle.island);
    expect(parseNavVisibility('autoHide'), NavVisibility.autoHide);
    expect(parseNavVisibility(null), NavVisibility.always);
  });

  test('persiste por perfil e transfere sem segredo', () async {
    appSettings.setNavPlacement(NavPlacement.right);
    appSettings.setNavStyle(NavStyle.fixed);
    appSettings.setNavVisibility(NavVisibility.autoHide);
    appSettings.setNavAutoHideSeconds(9);
    expect(appSettings.navAutoHideSeconds, 5);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('nav_placement'), 'right');
    expect(prefs.getString('nav_style'), 'fixed');
    expect(prefs.getString('nav_visibility'), 'autoHide');
    expect(prefs.getInt('nav_auto_hide_seconds'), 5);
    final json = appSettings.toTransferJson();
    expect(json['nav_placement'], 'right');
    expect(json['nav_style'], 'fixed');
    final clean = AppSettings.sanitizeTransferSettings({
      'nav_placement': 'bottom',
      'nav_style': 'island',
      'nav_visibility': 'autoHide',
      'nav_auto_hide_seconds': 99,
    });
    expect(clean['nav_placement'], 'bottom');
    expect(clean['nav_auto_hide_seconds'], 5);
    // Perfil novo não herda: volta ao padrão e lê o dele.
    await prefs.setString('profile_outro_nav_placement', 'bottom');
    await appSettings.loadForProfile('outro');
    expect(appSettings.navPlacement, NavPlacement.bottom);
    expect(appSettings.navStyle, NavStyle.island);
    await appSettings.loadForProfile('padrao');
    expect(appSettings.navPlacement, NavPlacement.right);
  });

  for (final placement in NavPlacement.values) {
    testWidgets('posição ${placement.name}: barra no lugar certo', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      appSettings.navPlacement = placement;
      await tester.pumpWidget(_shell());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final bar = tester.getRect(find.byKey(const ValueKey('nav-shell-bar')));
      switch (placement) {
        case NavPlacement.top:
          expect(bar.top, lessThan(20));
          expect(find.byKey(const ValueKey('top-nav-island')), findsOneWidget);
        case NavPlacement.bottom:
          expect(bar.bottom, greaterThan(700));
        case NavPlacement.left:
          expect(bar.left, lessThan(20));
          expect(find.byKey(const ValueKey('side-nav-island')), findsOneWidget);
        case NavPlacement.right:
          expect(bar.right, greaterThan(1260));
      }
      expect(tester.takeException(), isNull);
    });
  }

  // Leandro, 24/12/2026 (print PC 0.2.4c): perfil e
  // Configurações também têm ilha própria, separadas da
  // central — antes eram bolinhas soltas sem fundo na
  // horizontal e moravam dentro da ilha única na lateral.
  for (final placement in NavPlacement.values) {
    testWidgets('ilhas próprias ${placement.name}: perfil e '
        'Configurações fora da central', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      appSettings.navPlacement = placement;
      await tester.pumpWidget(_shell());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final profile = tester.getRect(
        find.byKey(const ValueKey('profile-nav-island')),
      );
      final settings = tester.getRect(
        find.byKey(const ValueKey('settings-nav-island')),
      );
      final central = tester.getRect(
        find.byKey(
          ValueKey(
            placement.horizontal ? 'top-nav-island' : 'side-nav-island',
          ),
        ),
      );
      // Três superfícies distintas, nenhuma sobre a outra.
      expect(profile.overlaps(central), isFalse);
      expect(settings.overlaps(central), isFalse);
      expect(profile.overlaps(settings), isFalse);
      // Cantos opostos com a central no meio, no eixo da
      // barra: horizontal perfil esquerda/Configurações
      // direita; lateral perfil cima/Configurações baixo.
      if (placement.horizontal) {
        expect(profile.right, lessThan(central.left));
        expect(settings.left, greaterThan(central.right));
        expect(profile.height, central.height);
        expect(settings.height, central.height);
      } else {
        expect(profile.bottom, lessThan(central.top));
        expect(settings.top, greaterThan(central.bottom));
        expect(profile.width, central.width);
        expect(settings.width, central.width);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fixada ocupa ponta a ponta, ilha não', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    appSettings.navStyle = NavStyle.fixed;
    await tester.pumpWidget(_shell());
    await tester.pump();
    final fixed = tester.getRect(find.byKey(const ValueKey('top-nav-fixed')));
    expect(fixed.width, 1280);
    expect(fixed.height, 44);
    expect(find.byKey(const ValueKey('top-nav-island')), findsNothing);
  });

  // Leandro, 25/12/2026 (foto Configurações TV): busca e
  // ícones de topo nasciam sob a dock flutuante. A ilha
  // publica inset dinâmico: cabeçalho fixo reposiciona,
  // corpo rolável continua tela cheia por baixo dela.
  testWidgets('ilha no topo: busca da AppBar nasce abaixo dela', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: NavShell(
            placement: NavPlacement.top,
            nav: TvTopNavBar(
              selectedIndex: 5,
              onSelect: (_) {},
              onProfile: () {},
            ),
            body: Scaffold(
              appBar: AppBar(
                title: const TextField(
                  key: ValueKey('busca-topo'),
                  decoration: InputDecoration(hintText: 'Buscar'),
                ),
              ),
              body: const SizedBox.expand(key: ValueKey('corpo-cheio')),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final island = tester.getRect(find.byKey(const ValueKey('top-nav-island')));
    final search = tester.getRect(find.byKey(const ValueKey('busca-topo')));
    expect(search.top, greaterThanOrEqualTo(island.bottom));
    expect(search.overlaps(island), isFalse);
    // Sem espaço dedicado: corpo segue tela cheia.
    expect(
      tester.getRect(find.byKey(const ValueKey('corpo-cheio'))).height,
      greaterThanOrEqualTo(600),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto-oculta após foco sair e reaparece ao navegar pra ela', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    appSettings.navVisibility = NavVisibility.autoHide;
    appSettings.navAutoHideSeconds = 3;
    final contentNode = FocusNode();
    addTearDown(contentNode.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: NavShell(
            placement: NavPlacement.top,
            nav: TvTopNavBar(
              selectedIndex: 0,
              onSelect: (_) {},
              onProfile: () {},
              focusNodes: shellNavFocusNodes,
            ),
            body: Center(
              child: FilledButton(
                focusNode: contentNode,
                key: const ValueKey('conteudo'),
                onPressed: () {},
                child: const Text('Conteúdo'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    double opacity() => tester
        .widget<AnimatedOpacity>(
          find.byKey(const ValueKey('nav-shell-opacity')),
        )
        .opacity;
    expect(opacity(), 1);
    // Foco na barra, depois sai pro conteúdo: conta 3 s e some.
    shellNavFocusNodes[0].requestFocus();
    await tester.pump();
    contentNode.requestFocus();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(opacity(), 1);
    await tester.pump(const Duration(seconds: 2));
    expect(opacity(), 0);
    // Navegar de volta pra ela (↑ do conteúdo) reaparece.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(opacity(), 1);
  });

  // Leandro, 24/12/2026 (print PC): na barra lateral o nome
  // expandindo sobrepunha desbalanceado. Lateral é só ícone,
  // largura fixa; nome é legenda ao lado no hover/foco.
  testWidgets('lateral ilha: só ícone, legenda no foco sem esticar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    appSettings.navPlacement = NavPlacement.left;
    await tester.pumpWidget(_shell());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final island = find.byKey(const ValueKey('side-nav-island'));
    expect(tester.getRect(island).width, 48);
    // Selecionado (Início) não estica: nome, se aparece,
    // é só a legenda do foco inicial, fora da ilha.
    if (find.text('Início').evaluate().isNotEmpty) {
      expect(
        tester.getRect(find.text('Início').first).left,
        greaterThan(tester.getRect(island).right),
      );
    }
    expect(tester.getRect(find.byKey(const ValueKey('top-nav-0'))).width, 40);
    // Foco: legenda ao lado, fora da ilha, largura igual.
    // Legenda de foco só na janela pós-tecla (27/12/2026).
    focusRingKeyboardNotifier.value = true;
    addTearDown(() => focusRingKeyboardNotifier.value = false);
    shellNavFocusNodes[1].requestFocus();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Descobrir'), findsOneWidget);
    expect(
      tester.getRect(find.text('Descobrir')).left,
      greaterThan(tester.getRect(island).right),
    );
    expect(tester.getRect(island).width, 48);
    expect(tester.getRect(find.byKey(const ValueKey('top-nav-1'))).width, 40);
    // Hover do mouse também mostra a legenda.
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('top-nav-3'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Meu calendário'), findsOneWidget);
    expect(tester.getRect(island).width, 48);
    expect(tester.takeException(), isNull);
  });

  // Estilo manda no espaço, visibilidade não (Leandro,
  // 24/12/2026): ilha é sempre flutuante sobre o conteúdo,
  // sem faixa reservada atrás em qualquer posição e mesmo
  // sempre visível; não-ilha fixada reserva seu espaço no
  // fluxo, inclusive quando auto-oculta e some da pintura.
  for (final placement in NavPlacement.values) {
    for (final visibility in NavVisibility.values) {
      for (final style in NavStyle.values) {
        testWidgets('${style.name} ${placement.name} ${visibility.name}: '
            '${style == NavStyle.island ? 'sem reserva' : 'reserva espaço'}', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(1280, 720);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          appSettings.navPlacement = placement;
          appSettings.navStyle = style;
          appSettings.navVisibility = visibility;
          appSettings.navAutoHideSeconds = 3;
          await tester.pumpWidget(
            MaterialApp(
              theme: appSettings.theme(Brightness.dark),
              home: Scaffold(
                body: NavShell(
                  placement: placement,
                  nav: const SizedBox(width: 48, height: 48),
                  body: Container(key: const ValueKey('conteudo-cheio')),
                ),
              ),
            ),
          );
          await tester.pump();
          final expected = switch ((style, placement)) {
            (NavStyle.island, _) => const Rect.fromLTWH(0, 0, 1280, 720),
            (NavStyle.fixed, NavPlacement.top) => const Rect.fromLTWH(
              0,
              48,
              1280,
              672,
            ),
            (NavStyle.fixed, NavPlacement.bottom) => const Rect.fromLTWH(
              0,
              0,
              1280,
              672,
            ),
            (NavStyle.fixed, NavPlacement.left) => const Rect.fromLTWH(
              49,
              0,
              1231,
              720,
            ),
            (NavStyle.fixed, NavPlacement.right) => const Rect.fromLTWH(
              0,
              0,
              1231,
              720,
            ),
          };
          expect(
            tester.getRect(find.byKey(const ValueKey('conteudo-cheio'))),
            expected,
          );
          if (visibility == NavVisibility.autoHide) {
            // Some da pintura sem mudar o espaço: ilha segue
            // sobre tela cheia; fixada segue reservando.
            await tester.pump(const Duration(seconds: 4));
            expect(
              tester
                  .widget<AnimatedOpacity>(
                    find.byKey(const ValueKey('nav-shell-opacity')),
                  )
                  .opacity,
              0,
            );
            expect(
              tester.getRect(find.byKey(const ValueKey('conteudo-cheio'))),
              expected,
            );
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  // Leandro, 25/12/2026: ilha no topo ficava em cima de
  // voltar/compartilhar do Detalhe (bandeira da direita
  // saiu em 27/12, duplicava o status sob o Assistir).
  // Voltar ao lado do perfil e compartilhar ao lado de
  // Configurações, sem sobrepor as ilhas, em toda posição.
  for (final placement in NavPlacement.values) {
    testWidgets('Detalhe ${placement.name}: ilhas sem cobrir '
        'voltar/compartilhar', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      appSettings.layout = LayoutMode.pc;
      addTearDown(() => appSettings.layout = LayoutMode.auto);
      appSettings.navPlacement = placement;
      appSettings.navStyle = NavStyle.island;
      const item = MediaItem(
        title: 'Filme dos Cantos',
        year: 2026,
        endpointType: 'movie',
        simklId: 3,
        overview: 'Sinopse.',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const DetailPage(item: item),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byTooltip('Salvar na minha lista'), findsNothing);
      final pageButtons = [
        tester.getRect(find.byTooltip('Voltar')),
        tester.getRect(find.byTooltip('Compartilhar')),
      ];
      for (final key in [
        'profile-nav-island',
        'settings-nav-island',
        'top-nav-island',
        'side-nav-island',
      ]) {
        final island = find.byKey(ValueKey(key));
        if (island.evaluate().isEmpty) continue;
        final rect = tester.getRect(island);
        for (final button in pageButtons) {
          expect(rect.overlaps(button), isFalse, reason: '$key x $button');
        }
      }
      if (placement == NavPlacement.top) {
        // Cantos só ícone: largura fixa de bolinha + respiro.
        expect(
          tester.getRect(find.byKey(const ValueKey('profile-nav-island'))).width,
          lessThan(64),
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('settings-nav-island'))).width,
          lessThan(64),
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 500));
    });
  }
}
