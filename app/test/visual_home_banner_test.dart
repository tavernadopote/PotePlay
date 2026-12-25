// Verificação visual do banner da Home (skill
// professional_app_ui): degradê suave sem faixa preta no
// largo, título legível sobre imagem clara, 1920/1280/400.
import 'dart:convert';
import 'dart:io';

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

  // PNG 1x1 branco: pior caso de legibilidade (imagem clara).
  final white = MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4//8/AAX+Av4N70a4AAAAAElFTkSuQmCC',
    ),
  );
  const item = MediaItem(
    title: 'The Laid-Off Cheat-Granting Mage Enjoys a Second Lease on Life',
    year: 2026,
    endpointType: 'anime',
    rating: 7.2,
    genres: ['Action', 'Comedy', 'Fantasy'],
    fanartPath: 'exemplo',
  );

  for (final (w, h) in [(1920.0, 700.0), (1280.0, 700.0), (400.0, 700.0)]) {
    testWidgets('visual banner home ${w.toInt()}', (tester) async {
      await _loadFont();
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: RepaintBoundary(
                key: const ValueKey('shot'),
                child: HomeBanner(item: item, imageProvider: white),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await precacheImage(white, tester.element(find.byType(HomeBanner)));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Degradê em 3 paradas, suave, sem salto pra preto sólido.
      final box = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('home-banner-gradient')),
      );
      final gradient =
          (box.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.stops, [0, 0.45, 0.62, 0.82, 1]);
      expect(gradient.colors.length, 5);
      expect(gradient.colors.first.a, 0);
      expect(gradient.colors[2].a, closeTo(0.30, 0.01));
      expect(gradient.colors.last.a, closeTo(0.88, 0.01));
      // Título dentro do banner, sobre a parte escurecida.
      final banner = tester.getRect(find.byType(HomeBanner));
      final title = tester.getRect(find.textContaining('Laid-Off'));
      expect(title.top, greaterThan(banner.top));
      expect(title.bottom, lessThan(banner.bottom));
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/banner-home-${w.toInt()}.png'),
      );
    });
  }
}
