// Borda duplicada do hero TV (Leandro, 24/12/2026): o banner
// é Focus por fora e TvFocusFrame por dentro; o foco global
// só procurava moldura nos ancestrais, não via a de dentro e
// pintava uma segunda borda com raio de botão (pílula 999 no
// Bem redondo = oval dentro do hero). Uma borda só, no raio
// exato do token PoteRadius.hero.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
    appSettings.navPlacement = NavPlacement.top;
    // Pior caso: botão pílula 999 era o raio da borda extra.
    appSettings.geometry = GeometryPreset.redondo;
    shellTabNotifier.value = 0;
  });
  tearDown(() {
    focusRingKeyboardNotifier.value = false;
    appSettings.layout = LayoutMode.auto;
    appSettings.geometry = GeometryPreset.redondo;
    shellTabNotifier.value = 0;
  });

  testWidgets('hero TV focado: uma borda só, raio exato do token', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final items = [
      MediaItem(
        title: 'Banner Um',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/um.jpg',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: TvGlobalFocusRing(
            child: Column(
              children: [
                TvTopNavBar(
                  selectedIndex: 0,
                  onSelect: (_) {},
                  onProfile: () {},
                  focusNodes: shellNavFocusNodes,
                  visibleIndices: const [0],
                ),
                HomeBannerCarousel(items: items),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    shellNavFocusNodes[0].requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'home-banner');

    // Exatamente UM pintor de borda de foco na tela inteira:
    // a moldura do hero. O global não pinta a segunda (oval).
    final painters = <TvFocusOverlayPainter>[];
    for (final e in find.byType(CustomPaint).evaluate()) {
      final p = (e.widget as CustomPaint).foregroundPainter;
      if (p is TvFocusOverlayPainter) painters.add(p);
    }
    expect(painters, hasLength(1));
    final heroRadius = PoteRadius.hero(GeometryPreset.redondo).topLeft.x;
    expect(painters.single.radius, heroRadius);

    // Recorte da capa no mesmo raio da borda: nada desalinhado.
    final clip = tester.widget<ClipRRect>(
      find
          .descendant(
            of: find.byType(HomeBanner),
            matching: find.byType(ClipRRect),
          )
          .first,
    );
    expect(clip.borderRadius, PoteRadius.hero(GeometryPreset.redondo));
  });

  test('token do hero escala com a geometria, sem número solto', () {
    expect(PoteRadius.hero(GeometryPreset.quadrado), BorderRadius.zero);
    expect(
      PoteRadius.hero(GeometryPreset.arredondado).topLeft.x,
      PoteRadius.heroBase,
    );
    expect(
      PoteRadius.hero(GeometryPreset.redondo).topLeft.x,
      greaterThan(PoteRadius.heroBase),
    );
  });
}
