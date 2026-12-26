// Escala da interface como densidade verdadeira
// (Leandro, 25/12/2026): 80% enxerga janela lógica maior
// e tudo menor; 150% enxerga menor e tudo maior — não é
// só texto. Dock minimalista na base, qualquer estilo.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';

void main() {
  Future<({Size logical, Size box, double dpr})> pumpScale(
    WidgetTester tester,
    double scale,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Size logical;
    late double dpr;
    await tester.pumpWidget(
      MaterialApp(
        home: PoteUiScaleViewport(
          scale: scale,
          child: Builder(
            builder: (context) {
              logical = MediaQuery.sizeOf(context);
              dpr = MediaQuery.devicePixelRatioOf(context);
              return const Align(
                alignment: Alignment.topLeft,
                child: SizedBox(key: ValueKey('box'), width: 100, height: 100),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    return (
      logical: logical,
      box: tester.getRect(find.byKey(const ValueKey('box'))).size,
      dpr: dpr,
    );
  }

  testWidgets('80%: janela lógica 2400, elemento físico menor', (tester) async {
    final r = await pumpScale(tester, 0.8);
    expect(r.logical, const Size(2400, 1350));
    expect(r.box.width, closeTo(80, 0.01));
    expect(r.dpr, closeTo(0.8, 0.001));
  });

  testWidgets('150%: janela lógica 1280, elemento físico maior', (
    tester,
  ) async {
    final r = await pumpScale(tester, 1.5);
    expect(r.logical, const Size(1280, 720));
    expect(r.box.width, closeTo(150, 0.01));
    expect(r.dpr, closeTo(1.5, 0.001));
  });

  test('celular: escala é dos elementos, janela intacta', () {
    final settings = AppSettings()
      ..layout = LayoutMode.auto
      ..uiScale = 1.25;
    // Largura de celular: elementos 125%, sem densidade.
    expect(settings.elementScaleForWidth(411), 1.25);
    // Largo/PC e TV: densidade de viewport, elemento 1.
    expect(settings.elementScaleForWidth(1280), 1);
    settings.layout = LayoutMode.pc;
    expect(settings.elementScaleForWidth(411), 1);
    settings.layout = LayoutMode.phone;
    expect(settings.elementScaleForWidth(1280), 1.25);
    // Texto acompanha o elemento no celular.
    final scaler = PoteTextScaler(fontScale: 1, uiScale: 1.25);
    expect(scaler.scale(20), closeTo(25, 0.001));
    // Tema: controle 40 -> 50, sem mudar a janela.
    final theme = settings.theme(Brightness.dark, elementScale: 1.25);
    final min = theme.filledButtonTheme.style!.minimumSize!.resolve({});
    expect(min!.height, closeTo(50, 0.001));
    expect(theme.appBarTheme.toolbarHeight, closeTo(70, 0.001));
  });

  test('ilha do celular é de dedo, não dock minimalista', () {
    expect(PoteDock.phoneButton, 48);
    expect(PoteDock.phoneIcon, 22);
    expect(PoteDock.phoneIslandHeight, 60);
    expect(PoteDock.phoneButton, greaterThan(PoteDock.sideButton));
  });

  test('dock minimalista: ilha/fixada menores que antes', () {
    expect(PoteDock.islandHeight, 44);
    expect(PoteDock.fixedHeight, 44);
    expect(PoteDock.horizontalInset, lessThan(64));
    expect(PoteDock.sideWidth, 48);
    expect(PoteDock.sideInset, lessThan(76));
    expect(PoteDock.phoneFixedHeight, lessThan(64));
    expect(PoteType.uiScaleMax, 1.5);
  });
}
