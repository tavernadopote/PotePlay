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
import 'visual_fonts.dart';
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

      // Sem faixa preta (Leandro, 26/12/2026): degradê
      // preso ao bloco de texto, transparente logo acima
      // do "Em alta" e dissolvendo pra baixo até o fundo
      // da página — nunca véu sobre metade do hero.
      final box = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('home-banner-gradient')),
      );
      final gradient =
          (box.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.stops, [0, 0.22, 0.45, 0.75, 1]);
      expect(gradient.colors.length, 5);
      expect(gradient.colors.first.a, 0);
      expect(gradient.colors[1].a, closeTo(0.38, 0.01));
      expect(gradient.colors.last.a, 1);
      final gradientRect = tester.getRect(
        find.byKey(const ValueKey('home-banner-gradient')),
      );
      final chip = tester.getRect(find.text('Em alta'));
      // Nasce colado acima do chip (respiro de dissolução
      // curto) e ocupa só a parte de baixo do banner.
      expect(gradientRect.top, lessThan(chip.top));
      expect(chip.top - gradientRect.top, lessThanOrEqualTo(40));
      expect(
        gradientRect.height,
        lessThan(tester.getRect(find.byType(HomeBanner)).height * 0.7),
      );
      // Título dentro do banner, sobre a parte escurecida.
      final banner = tester.getRect(find.byType(HomeBanner));
      final title = tester.getRect(find.textContaining('Laid-Off'));
      expect(title.top, greaterThan(banner.top));
      expect(title.bottom, lessThan(banner.bottom));
      await expectPoteGolden(find.byKey(const ValueKey('shot')), 'banner-home-027-${w.toInt()}.png');
    });
  }

  // Ilha flutuante no topo (Leandro, 26/12/2026): a dock
  // caía sobre o rosto dos personagens porque o hero
  // nascia no topo absoluto, ignorando o inset dinâmico
  // que a ilha publica no MediaQuery. Com inset, o
  // outdoor desce; sem inset (fixada/celular), fica.
  testWidgets('hero desce pelo inset da ilha no topo', (tester) async {
    tester.view.physicalSize = const Size(1280, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final oldStyle = appSettings.navStyle;
    final oldPlacement = appSettings.navPlacement;
    appSettings.navStyle = NavStyle.island;
    appSettings.navPlacement = NavPlacement.top;
    addTearDown(() {
      appSettings.navStyle = oldStyle;
      appSettings.navPlacement = oldPlacement;
    });

    Future<double> bannerTop(double inset) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(padding: EdgeInsets.only(top: inset)),
              child: const HomeBannerCarousel(items: [item]),
            ),
          ),
        ),
      );
      await tester.pump();
      return tester.getRect(find.byType(HomeBanner).first).top;
    }

    expect(await bannerTop(52), 52);
    expect(await bannerTop(0), 0);
    // Desmonta pra matar o timer de rotação do carrossel.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
