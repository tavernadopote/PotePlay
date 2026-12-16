// Hover do card recortado no próprio card: destaque não
// vaza pra área dos filtros acima da grade (Descobrir).
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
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
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('hover do card não vaza pros filtros', (tester) async {
    await _loadFont();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const items = [
      MediaItem(title: 'Shingeki no Kyojin', year: 2013, endpointType: 'anime'),
      MediaItem(title: 'Bleach', year: 2004, endpointType: 'anime'),
      MediaItem(title: 'Hunter x Hunter', year: 2011, endpointType: 'anime'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: RepaintBoundary(
            key: const ValueKey('shot'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      Chip(label: Text('Todos os formatos')),
                      Chip(label: Text('TV')),
                      Chip(label: Text('Filme')),
                    ],
                  ),
                ),
                Expanded(child: PosterGrid(items: items)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Material próprio do card recorta o ink do hover.
    final material = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(PosterCard).first,
            matching: find.byType(Material),
          )
          .first,
    );
    expect(material.clipBehavior, Clip.antiAlias);
    expect(material.type, MaterialType.transparency);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.byType(PosterCard).first));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byKey(const ValueKey('shot')),
      matchesGoldenFile('goldens/card-hover-filtros.png'),
    );
  });
}
