// Navegação sem barra superior solta (Leandro, 16/12/2026):
// Calendário vira destino entre Minha Lista e Canais, busca
// mora no Descobrir, atualizar é re-clicar no Início. Modo TV
// escolhe em Aparência coluna à esquerda ou cabeçalho no topo
// (perfil à esquerda, destinos no meio com nome, Configurações
// no canto). Prints olhados em 1920/1280/400.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'visual_fonts.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/simkl.dart';

Future<void> _loadFont() async {
  for (final path in [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
  ]) {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFont);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.auto;
    appSettings.navPlacement = NavPlacement.left;
    appSettings.navStyle = NavStyle.island;
    appSettings.navVisibility = NavVisibility.always;
    appSettings.uiScale = 1;
    shellTabNotifier.value = 0;
    SimklApi.clearCachesForTest();
  });
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    appSettings.navPlacement = NavPlacement.left;
    appSettings.navStyle = NavStyle.island;
    appSettings.navVisibility = NavVisibility.always;
    appSettings.uiScale = 1;
    shellTabNotifier.value = 0;
  });

  Future<void> pumpShell(
    WidgetTester tester,
    double w,
    double h,
    String key,
  ) async {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: RepaintBoundary(key: ValueKey(key), child: const Shell()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    // Home carrega de verdade (CDN mockado 400): espera o
    // spinner sair, com teto — a primeira carga é a mais lenta.
    for (var i = 0; i < 25; i++) {
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
    }
    await tester.pump();
  }

  testWidgets('aquecimento: fonte e logo carregam', (tester) async {
    await pumpShell(tester, 800, 600, 'shot-warm');
  });

  for (final (w, h) in [(1920.0, 800.0), (1280.0, 800.0)]) {
    testWidgets('visual coluna ${w.toInt()}', (tester) async {
      appSettings.layout = LayoutMode.tv;
      await pumpShell(tester, w, h, 'shot-side');
      // Sem barra superior solta na Home.
      expect(find.byTooltip('Atualizar'), findsNothing);
      expect(find.byTooltip('Busca'), findsNothing);
      expect(find.byTooltip('Calendário da semana'), findsNothing);
      // Calendário é destino, entre Minha Lista e Canais.
      final lista = tester.getCenter(find.byTooltip('Minha Lista'));
      final calendario = tester.getCenter(find.byTooltip('Meu calendário'));
      final canais = tester.getCenter(find.byTooltip('Canais'));
      expect(calendario.dy, greaterThan(lista.dy));
      expect(canais.dy, greaterThan(calendario.dy));
      // Ilha vertical centrada: Configurações é a última
      // bolinha da ilha, abaixo dos destinos.
      final config = tester.getCenter(find.byTooltip('Configurações'));
      expect(config.dy, greaterThan(canais.dy));
      expect(find.byKey(const ValueKey('side-nav-island')), findsOneWidget);
      await expectPoteGolden(find.byKey(const ValueKey('shot-side')), 'nav-027-coluna-${w.toInt()}.png');
    });

    testWidgets('visual cabeçalho TV ${w.toInt()}', (tester) async {
      appSettings.layout = LayoutMode.tv;
      appSettings.navPlacement = NavPlacement.top;
      await pumpShell(tester, w, h, 'shot-top');
      // Destinos no meio; perfil à esquerda; Configurações
      // no canto direito. Nome em todos só com folga
      // (>=1500); em 1280 só o selecionado tem nome e os
      // outros são ícone+tooltip (senão a barra estoura).
      for (final label in [
        'Início',
        'Descobrir',
        'Minha Lista',
        'Meu calendário',
        'Canais',
        'Configurações',
      ]) {
        expect(find.byTooltip(label), findsOneWidget, reason: label);
        // Nome só no selecionado (Início): os outros são
        // bolinha com nome recolhido (opacidade zero).
        final inIsland = find.descendant(
          of: find.byKey(const ValueKey('top-nav-island')),
          matching: find.text(label),
        );
        final opacity = label == 'Configurações'
            ? tester
                  .widgetList<AnimatedOpacity>(
                    find.ancestor(
                      of: find.text(label).last,
                      matching: find.byType(AnimatedOpacity),
                    ),
                  )
                  .first
                  .opacity
            : tester
                  .widgetList<AnimatedOpacity>(
                    find.ancestor(
                      of: inIsland,
                      matching: find.byType(AnimatedOpacity),
                    ),
                  )
                  .first
                  .opacity;
        expect(opacity, label == 'Início' ? 1 : 0, reason: label);
      }
      final perfil = tester.getCenter(
        find.byTooltip('Perfil: ${profileStore.active.name}'),
      );
      final inicio = tester.getCenter(find.byTooltip('Início'));
      final calendario = tester.getCenter(find.byTooltip('Meu calendário'));
      final canais = tester.getCenter(find.byTooltip('Canais'));
      final config = tester.getCenter(find.byTooltip('Configurações'));
      expect(perfil.dx, lessThan(inicio.dx));
      expect(inicio.dy, lessThan(64));
      expect(calendario.dx, greaterThan(inicio.dx));
      expect(canais.dx, greaterThan(calendario.dx));
      expect(config.dx, greaterThan(w - 220));
      // Meio de verdade: bloco de destinos centrado.
      expect((inicio.dx + canais.dx) / 2, closeTo(w / 2, 90));
      await expectPoteGolden(find.byKey(const ValueKey('shot-top')), 'nav-027-cabecalho-${w.toInt()}.png');
    });
  }

  testWidgets('visual celular 400: ilha flutuante só ícones', (tester) async {
    appSettings.layout = LayoutMode.phone;
    appSettings.navPlacement = NavPlacement.top; // não vale no celular
    appSettings.navStyle = NavStyle.island;
    await pumpShell(tester, 400, 800, 'shot-phone');
    // Ilha sobre o conteúdo, sem barra fixa nem texto
    // embaixo de ícone nenhum (Leandro, 25/12/2026).
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byKey(const ValueKey('phone-nav-island')), findsOneWidget);
    final island = tester.getRect(
      find.byKey(const ValueKey('phone-nav-island')),
    );
    expect(island.bottom, lessThan(800));
    expect(island.width, lessThan(400));
    // Ilha de dedo (Leandro, 25/12/2026): 6 botões de 48
    // + respiros = 320x60, não o dock minimalista 268x48.
    expect(island.width, closeTo(320, 1));
    expect(island.height, closeTo(PoteDock.phoneIslandHeight, 1));
    for (final label in [
      'Início',
      'Descobrir',
      'Minha Lista',
      'Meu calendário',
      'Canais',
      'Configurações',
    ]) {
      // Nome na legenda/semântica, nunca como texto visível.
      expect(find.byTooltip(label), findsOneWidget, reason: label);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('phone-nav-island')),
          matching: find.text(label),
        ),
        findsNothing,
        reason: label,
      );
    }
    expect(find.byIcon(Icons.calendar_month_outlined), findsWidgets);
    expect(find.byTooltip('Atualizar'), findsNothing);
    expect(find.byTooltip('Busca'), findsNothing);
    await expectPoteGolden(find.byKey(const ValueKey('shot-phone')), 'nav-027-celular-400.png');
  });

  testWidgets('celular auto-ocultar: some, volta na borda e no toque', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.phone;
    appSettings.navStyle = NavStyle.island;
    appSettings.navVisibility = NavVisibility.autoHide;
    appSettings.navAutoHideSeconds = 3;
    await pumpShell(tester, 400, 800, 'shot-phone-auto');
    bool shown() =>
        tester
            .widget<AnimatedSlide>(
              find.ancestor(
                of: find.byKey(const ValueKey('phone-nav-island')),
                matching: find.byType(AnimatedSlide),
              ),
            )
            .offset ==
        Offset.zero;
    expect(shown(), isTrue);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(), isFalse);
    expect(find.byKey(const ValueKey('phone-nav-edge')), findsOneWidget);
    // Toque na borda inferior traz de volta.
    await tester.tapAt(const Offset(200, 790));
    await tester.pump();
    expect(shown(), isTrue);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(), isFalse);
    // Toque no conteúdo também.
    await tester.tapAt(const Offset(200, 120));
    await tester.pump();
    expect(shown(), isTrue);
  });

  testWidgets('PC usa cabeçalho horizontal quando escolhido', (tester) async {
    appSettings.layout = LayoutMode.pc;
    appSettings.navPlacement = NavPlacement.top;
    await pumpShell(tester, 1280, 800, 'shot-pc');
    // Cabeçalho: destinos lado a lado no topo também no PC.
    final inicio = tester.getCenter(find.byTooltip('Início'));
    final descobrir = tester.getCenter(find.byTooltip('Descobrir'));
    expect(descobrir.dx, greaterThan(inicio.dx));
    expect((descobrir.dy - inicio.dy).abs(), lessThan(8));
  });

  testWidgets('re-clicar no Início atualiza; no Calendário também', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.tv;
    await pumpShell(tester, 1280, 800, 'shot-retap');
    final homeBefore = homeRefreshTick.value;
    await tester.tap(find.byTooltip('Início'));
    await tester.pump();
    expect(homeRefreshTick.value, homeBefore + 1);
    await tester.tap(find.byTooltip('Meu calendário'));
    await tester.pump();
    expect(shellTabNotifier.value, 3);
    final calBefore = calendarRefreshTick.value;
    await tester.tap(find.byTooltip('Meu calendário'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(calendarRefreshTick.value, calBefore + 1);
  });

  testWidgets('aparência: botões coluna x cabeçalho aplicam e persistem', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const RepaintBoundary(
          key: ValueKey('shot-aparencia-nav'),
          child: SettingsPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Aparência').first);
    await tester.pumpAndSettle();
    // Rola até a seção de navegação (fica abaixo de Texto e layout).
    await tester.scrollUntilVisible(
      find.text('Navegação no PC e na TV'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Esquerda'), findsOneWidget);
    expect(find.text('Topo'), findsOneWidget);
    // Funcional antes do golden: golden velho não pode
    // esconder se aplicar/persistir quebrou.
    await tester.tap(find.text('Topo'));
    await tester.pump();
    expect(appSettings.navPlacement, NavPlacement.top);
    final prefs = await SharedPreferences.getInstance();
    // _save é assíncrono; espera gravar.
    await tester.pump(const Duration(milliseconds: 50));
    expect(prefs.getString('nav_placement'), 'top');
    // Volta pra coluna: o print é da seção como abre.
    await tester.tap(find.text('Esquerda'));
    await tester.pump();
    expect(appSettings.navPlacement, NavPlacement.left);
    await expectPoteGolden(find.byKey(const ValueKey('shot-aparencia-nav')), 'aparencia-027-navegacao-tv.png');
  });
}
