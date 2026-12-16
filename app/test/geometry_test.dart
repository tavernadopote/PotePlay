// Geometria (quadrado x arredondado) + Texto e layout dentro
// de Aparência: print olhado + raios do tema conferidos.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';

Future<void> _loadFont() async {
  final bytes = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
      .readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  await loader.load();
}

double _radius(ShapeBorder? shape) =>
    ((shape as RoundedRectangleBorder).borderRadius as BorderRadius).topLeft.x;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.geometry = GeometryPreset.arredondado;
  });
  tearDown(() => appSettings.geometry = GeometryPreset.arredondado);

  test('raios por pré-configuração e escala dos raios fixos', () {
    expect(GeometryPreset.quadrado.radii.card, 0);
    expect(GeometryPreset.arredondado.radii.card, 12);
    expect(GeometryPreset.redondo.radii.chip, 999);
    expect(GeometryPreset.quadrado.scale(10), 0);
    expect(GeometryPreset.arredondado.scale(10), 10);
    appSettings.geometry = GeometryPreset.quadrado;
    final t = appSettings.theme(Brightness.dark);
    expect(_radius(t.cardTheme.shape), 0);
    expect(_radius(t.chipTheme.shape), 0);
    appSettings.geometry = GeometryPreset.redondo;
    final t2 = appSettings.theme(Brightness.dark);
    expect(_radius(t2.cardTheme.shape), 24);
  });

  testWidgets('aparência: geometria + texto e layout juntos', (tester) async {
    await _loadFont();
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const RepaintBoundary(
          key: ValueKey('shot-geo'),
          child: SettingsPage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Texto e layout'), findsNothing);
    await tester.tap(find.text('Aparência').first);
    await tester.pumpAndSettle();
    for (final label in [
      'Geometria',
      'Quadrado',
      'Suave',
      'Arredondado',
      'Bem redondo',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    await expectLater(
      find.byKey(const ValueKey('shot-geo')),
      matchesGoldenFile('goldens/aparencia-geometria.png'),
    );
    // Tocar Quadrado aplica na hora.
    await tester.tap(find.text('Quadrado'));
    await tester.pump();
    expect(appSettings.geometry, GeometryPreset.quadrado);
    // Contas: seções juntas, print olhado.
    await tester.tap(find.text('Contas').first);
    await tester.pumpAndSettle();
    expect(find.text('Conta TMDB'), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('shot-geo')),
      matchesGoldenFile('goldens/contas.png'),
    );
    await tester.tap(find.text('Aparência').first);
    await tester.pumpAndSettle();
    // Texto e layout mora na mesma página (rolando).
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Texto e layout'), findsOneWidget);
    expect(find.textContaining('Tamanho da fonte'), findsOneWidget);
  });
}
