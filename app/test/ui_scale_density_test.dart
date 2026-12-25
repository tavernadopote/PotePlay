// Escala da interface como densidade verdadeira
// (Leandro, 25/12/2026): 80% enxerga janela lógica maior
// e tudo menor; 150% enxerga menor e tudo maior — não é
// só texto. Dock minimalista na base, qualquer estilo.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
