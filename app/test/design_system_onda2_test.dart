// Fundação onda 2: bloqueios dos validadores — foco do
// botão preenchido na TV, piso 12 com clamp, geometria nos
// defaults, altura 48, vidro 0.72 único, orçamento de blur,
// SmartLogo reduzido, RamPlan no nativo, cores semânticas.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/device.dart';
import 'package:poteplay/glass.dart';
import 'package:poteplay/media3_player.dart';
import 'package:poteplay/ram_brain.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/smart_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    focusRingKeyboardNotifier.value = false;
    appSettings.layout = LayoutMode.auto;
    appSettings.geometry = GeometryPreset.redondo;
    appSettings.amoledBlack = false;
    appSettings.fontScale = 1;
    appSettings.uiScale = 1;
    appSettings.economicMode = false;
    ramBrain.plan = null;
  });

  test('piso 12: clamp font/ui e literal segue a escala', () {
    expect(PoteType.clampFontScale(0.5), 0.8);
    expect(PoteType.clampFontScale(9), 1.4);
    expect(PoteType.clampFontScale(double.nan), 1);
    expect(PoteType.clampUiScale(0.1), 0.8);
    expect(PoteType.clampUiScale(9), 1.5);
    final t = PoteType.textTheme(0.8);
    expect(t.labelSmall!.fontSize, 12);
    expect(t.bodyMedium!.fontSize, 12);
    expect(t.titleLarge!.fontSize, 16);
    // Raiz: fonte 0,8 não derruba literal 12 pra 9,6.
    // Escala da interface é densidade (viewport), não texto.
    final scaler = PoteTextScaler(fontScale: 0.8);
    expect(scaler.scale(12), 12);
    expect(scaler.scale(20), closeTo(16, 0.001));
    final big = PoteTextScaler(fontScale: 1.4);
    expect(big.scale(12), closeTo(16.8, 0.001));
    appSettings.setFontScale(0.1);
    expect(appSettings.fontScale, 0.8);
    appSettings.setUiScale(9);
    expect(appSettings.uiScale, 1.5);
  });

  test('vidro 0.72 fonte única tema/fingido/real', () {
    expect(PoteAlpha.glass, 0.72);
    expect(PoteAlpha.fakeGlass, PoteAlpha.glass);
    for (final b in Brightness.values) {
      final theme = appSettings.theme(b);
      final tokens = theme.extension<PoteThemeTokens>()!;
      expect(tokens.glass.a, closeTo(0.72, 0.001));
      expect(tokens.glassStrong.a, closeTo(0.85, 0.001));
      expect(theme.chipTheme.backgroundColor, tokens.glass);
      expect(theme.inputDecorationTheme.fillColor, tokens.glass);
    }
  });

  test('geometria defaults: pill/panel/fake/frosted/nav', () {
    appSettings.geometry = GeometryPreset.quadrado;
    final theme = appSettings.theme(Brightness.dark);
    final shape =
        theme.navigationBarTheme.indicatorShape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.zero);
    expect(PoteRadius.pill(GeometryPreset.quadrado.radii), BorderRadius.zero);
    expect(
      PoteRadius.pill(GeometryPreset.suave.radii),
      BorderRadius.circular(10),
    );
    expect(
      PoteRadius.panel(GeometryPreset.redondo.radii),
      BorderRadius.circular(32),
    );
  });

  testWidgets('defaults fake/frosted/painel seguem o preset', (tester) async {
    appSettings.geometry = GeometryPreset.quadrado;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(
          body: Column(
            children: [
              FakeGlassSurface(child: Text('fake')),
              FrostedSurface(enabled: false, child: Text('frosted')),
              PotePanel(child: Text('painel')),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    for (final d in tester.widgetList<DecoratedBox>(
      find.byType(DecoratedBox),
    )) {
      final deco = d.decoration as BoxDecoration;
      expect(deco.borderRadius, BorderRadius.zero);
    }
  });

  testWidgets('botão/chip compacto fora da TV, 48 nela, linha única', (
    tester,
  ) async {
    Widget scene() => MaterialApp(
      theme: appSettings.theme(Brightness.dark),
      home: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FilledButton(onPressed: () {}, child: const Text('Assistir')),
            OutlinedButton(onPressed: () {}, child: const Text('Fontes')),
            IconButton(onPressed: () {}, icon: const Icon(Icons.settings)),
            ChoiceChip(
              label: const Text('Todos'),
              selected: true,
              onSelected: (_) {},
            ),
            PoteButton(
              label: 'Rótulo bem comprido que não pode quebrar',
              onPressed: () {},
            ),
          ],
        ),
      ),
    );
    // PC/celular: desenho e ocupação 40 (chip menor).
    appSettings.layout = LayoutMode.pc;
    await tester.pumpWidget(scene());
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FilledButton).first).height, 40);
    expect(tester.getSize(find.byType(OutlinedButton)).height, 40);
    expect(tester.getSize(find.byType(IconButton)).height, 40);
    expect(
      tester.getSize(find.byType(ChoiceChip)).height,
      lessThanOrEqualTo(PoteSpace.visualChipHeight),
    );
    expect(find.byType(PoteButton), findsOneWidget);
    final label = tester.widget<Text>(
      find.text('Rótulo bem comprido que não pode quebrar'),
    );
    expect(label.maxLines, 1);
    expect(label.overflow, TextOverflow.ellipsis);
    expect(PoteSpace.button.horizontal, 24);
    expect(PoteSpace.chip.vertical, 16);
    // TV: desenho e pintura do foco seguem 48.
    appSettings.layout = LayoutMode.tv;
    await tester.pumpWidget(scene());
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FilledButton).first).height, 48);
    expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
    expect(tester.getSize(find.byType(IconButton)).height, 48);
    expect(tester.getSize(find.byType(ChoiceChip)).height, 48);
    expect(PoteSpace.tvButton.horizontal, 32);
    expect(PoteSpace.tvChip.vertical, 32);
  });

  test('foco preenchido TV: overlay onSurface + fio exato', () {
    appSettings.layout = LayoutMode.tv;
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
    final theme = appSettings.theme(Brightness.dark);
    final style = theme.filledButtonTheme.style!;
    final overlay = style.overlayColor!.resolve({WidgetState.focused})!;
    // onSurface clareando o verde: onPrimary escuro
    // escurecia o Continuar e sumia no fundo (24/12/2026).
    final onSurface = theme.colorScheme.onSurface;
    expect(overlay.r, closeTo(onSurface.r, 0.001));
    expect(overlay.g, closeTo(onSurface.g, 0.001));
    expect(overlay, isNot(theme.colorScheme.primary));
    expect(overlay.a, closeTo(PoteAlpha.focusTv, 0.001));
    final side = style.side!.resolve({WidgetState.focused})!;
    expect(side.width, 2);
    expect(side.color, theme.colorScheme.onSurface);
    // Contornado mantém borda idle e acende no foco.
    final out = theme.outlinedButtonTheme.style!;
    expect(out.side!.resolve({})!.color.a, greaterThan(0));
    expect(
      out.side!.resolve({WidgetState.focused})!.color,
      theme.colorScheme.primary,
    );
    // Segmented não perde as divisórias.
    final seg = theme.segmentedButtonTheme.style!;
    expect(seg.side!.resolve({})!.color, theme.colorScheme.outline);
  });

  testWidgets('orçamento blur: 3 superfícies, só 2 shaders', (tester) async {
    Widget scene({required bool showPanel}) => MaterialApp(
      theme: appSettings.theme(Brightness.dark),
      home: Scaffold(
        body: Column(
          children: [
            const FrostedSurface(
              key: ValueKey('nav'),
              blurPriority: 10,
              enabled: true,
              child: Text('nav'),
            ),
            const FrostedSurface(
              key: ValueKey('float'),
              blurPriority: 10,
              enabled: true,
              child: Text('float'),
            ),
            if (showPanel)
              const FrostedSurface(
                key: ValueKey('panel'),
                enabled: true,
                child: Text('panel'),
              ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(scene(showPanel: true));
    await tester.pump();
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('panel')),
        matching: find.byKey(const ValueKey('frosted-glass-fallback')),
      ),
      findsOneWidget,
    );
    // Slot libera: painel volta a ter blur sozinho.
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(
          body: FrostedSurface(
            key: ValueKey('panel'),
            enabled: true,
            child: Text('panel'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  test('SmartLogo decode reduzido e cache com teto', () {
    expect(smartLogoDecodeWidth(width: 40, devicePixelRatio: 2), 64);
    expect(smartLogoDecodeWidth(height: 30), 32);
    expect(smartLogoDecodeWidth(), 88);
    expect(smartLogoDecodeWidth(width: double.infinity), 88);
    expect(smartLogoDecodeWidth(width: 1000, devicePixelRatio: 3), 342);
    expect(smartLogoPlateCacheMax, 128);
    final src = File('lib/smart_logo.dart').readAsStringSync();
    expect(src, contains('ResizeImage('));
    expect(src, contains('width: 64'));
    expect(src, isNot(contains('platformBrightness')));
  });

  test('RamPlan buffer inteiro vai pro nativo', () {
    ramBrain.plan = decideRamPlan(
      memory: const DeviceMemory(
        totalMb: 917,
        availableMb: 98,
        lowMemory: true,
        lowRamDevice: true,
      ),
      weakTv: true,
      performanceMode: true,
    );
    final args = ramPlanBufferArgs();
    expect(args['bufferMinMs'], ramBrain.plan!.bufferMinMs);
    expect(args['bufferMaxMs'], ramBrain.plan!.bufferMaxMs);
    expect(args['bufferTargetBytes'], ramBrain.plan!.bufferTargetBytes);
    expect(args['bufferTargetBytes'], greaterThan(0));
    // Estado nativo devolve a janela aplicada.
    final state = Media3PlayerState.fromMap({
      'bufferMinMs': 10000,
      'bufferMaxMs': 20000,
      'bufferTargetBytes': 123,
    });
    expect(state.bufferMinMs, 10000);
    expect(state.bufferMaxMs, 20000);
    final kt = File(
      'android/app/src/main/kotlin/br/tavernadopote/poteplay/'
      'Media3PlayerView.kt',
    ).readAsStringSync();
    expect(kt, contains('bufferTargetBytesPlan'));
    expect(kt, isNot(contains('setBufferDurationsMs(10_000, 20_000')));
  });

  test('AMOLED borda neutra visível, sem redAccent/white38', () {
    appSettings.amoledBlack = true;
    final theme = appSettings.theme(Brightness.dark);
    expect(theme.colorScheme.outline, const Color(0xFF737373));
    expect(theme.colorScheme.outlineVariant, const Color(0xFF595959));
    expect(theme.extension<PoteThemeTokens>()!.border, const Color(0xFF595959));
    for (final f in ['lib/main.dart', 'lib/channels.dart', 'lib/player.dart']) {
      final src = File(f).readAsStringSync();
      expect(src, isNot(contains('Colors.redAccent')), reason: f);
      expect(src, isNot(contains('Colors.white38')), reason: f);
    }
    expect(
      File('lib/main.dart').readAsStringSync(),
      isNot(contains('_tvTrackingControls')),
    );
  });
}
