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
      // Título em duas linhas no estreito empurra o bloco
      // pra ~71% da altura; continua sendo só a parte de
      // baixo, sem véu sobre o outdoor inteiro.
      expect(
        gradientRect.height,
        lessThan(tester.getRect(find.byType(HomeBanner)).height * 0.72),
      );
      // Título dentro do banner, sobre a parte escurecida.
      final banner = tester.getRect(find.byType(HomeBanner));
      final title = tester.getRect(find.textContaining('Laid-Off'));
      expect(title.top, greaterThan(banner.top));
      expect(title.bottom, lessThan(banner.bottom));
      await expectPoteGolden(
        find.byKey(const ValueKey('shot')),
        'banner-home-027-${w.toInt()}.png',
      );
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
              // Tamanho junto do inset: MediaQueryData só com
              // padding zera o size e o layout largo some.
              data: MediaQueryData(
                size: const Size(1280, 700),
                padding: EdgeInsets.only(top: inset),
              ),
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

  // Largo cortava o topo do outdoor (Leandro, 27/12/2026):
  // altura fixa 340 em janela larga = faixa 3,8:1 sobre
  // arte 16:9 com recorte centrado. Agora altura cresce
  // com a largura e o foco ancora no topo (rostos), sem
  // faixa/letterbox.
  testWidgets('hero largo: altura proporcional e foco no topo', (tester) async {
    expect(homeBannerAlignment(1.33).y, -0.35);
    expect(homeBannerAlignment(2.8).y, -0.65);
    expect(homeBannerAlignment(4.0).y, -0.85);

    Future<(double, List<Image>)> bannerAt(double w) async {
      tester.view.physicalSize = Size(w, 900);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: HomeBanner(item: item, imageProvider: white),
            ),
          ),
        ),
      );
      await tester.pump();
      final images = tester
          .widgetList<Image>(
            find.descendant(
              of: find.byType(HomeBanner),
              matching: find.byType(Image),
            ),
          )
          .toList();
      return (tester.getRect(find.byType(HomeBanner)).height, images);
    }

    addTearDown(tester.view.reset);
    // Largo (Leandro, 27/12/2026): arte encaixada inteira
    // na altura (contain) sobre a própria arte borrada nas
    // laterais — fundo é decode minúsculo esticado, sem
    // shader, pra não pesar na TV fraca.
    final (wideHeight, wideImages) = await bannerAt(1920);
    expect(wideHeight, greaterThan(340));
    expect(wideImages.length, 2);
    expect(
      find.byKey(const ValueKey('home-banner-blurred-sides')),
      findsOneWidget,
    );
    expect(wideImages.first.fit, BoxFit.cover);
    expect(wideImages.last.fit, BoxFit.contain);
    // Estreito: cover ancorado no topo, sem camada extra.
    final (narrowHeight, narrowImages) = await bannerAt(400);
    expect(narrowHeight, 300);
    expect(narrowImages.length, 1);
    expect(narrowImages.single.fit, BoxFit.cover);
    expect(
      (narrowImages.single.alignment as Alignment).y,
      homeBannerAlignment(400 / 300).y,
    );
  });

  // Carrossel com laterais (Leandro, 27/12/2026): centro
  // no formato da arte, anterior/próximo menores e
  // escuros só com imagem, clique no lateral traz pra
  // frente e não há ponta — gira infinito dos dois lados.
  testWidgets('hero largo: laterais menores escuros clicáveis, infinito', (
    tester,
  ) async {
    expect(
      homeBannerViewportFraction(
        availableWidth: 1920,
        height: 480,
        wide: true,
        count: 5,
      ),
      closeTo(0.453, 0.001),
    );
    expect(
      homeBannerViewportFraction(
        availableWidth: 400,
        height: 300,
        wide: false,
        count: 5,
      ),
      1,
    );
    expect(
      homeBannerViewportFraction(
        availableWidth: 1280,
        height: 410,
        wide: true,
        count: 1,
      ),
      1,
    );
    // Estreito é card único mesmo em layout PC (janela
    // redimensionada); a partir de 720 os laterais abrem.
    expect(
      homeBannerViewportFraction(
        availableWidth: 600,
        height: 340,
        wide: true,
        count: 5,
      ),
      1,
    );
    expect(
      homeBannerViewportFraction(
        availableWidth: 720,
        height: 340,
        wide: true,
        count: 5,
      ),
      lessThan(1),
    );
    // TV mantém os cards laterais mesmo se a largura
    // lógica encolher abaixo de 720 (densidade/escala):
    // vizinho aparece, nunca card único com borrão.
    expect(
      homeBannerViewportFraction(
        availableWidth: 640,
        height: 300,
        wide: true,
        count: 3,
        tv: true,
      ),
      lessThan(1),
    );
    expect(homeBannerSideScale(0), 1);
    expect(homeBannerSideScale(1), closeTo(0.9, 0.001));
    expect(homeBannerSideDarkAlpha(0), 0);
    expect(homeBannerSideDarkAlpha(1), closeTo(0.42, 0.001));

    tester.view.physicalSize = const Size(1280, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final oldLayout = appSettings.layout;
    appSettings.layout = LayoutMode.pc;
    addTearDown(() => appSettings.layout = oldLayout);
    const items = [
      MediaItem(
        title: 'Banner Um',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/um.jpg',
      ),
      MediaItem(
        title: 'Banner Dois',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/dois.jpg',
      ),
      MediaItem(
        title: 'Banner Três',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/tres.jpg',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(
          body: RepaintBoundary(
            key: ValueKey('carousel-shot'),
            child: HomeBannerCarousel(items: items),
          ),
        ),
      ),
    );
    await tester.pump();

    // Centro 16:9 com conteúdo; lateral sem título/botões.
    final center = tester.getRect(find.byType(HomeBanner).first);
    expect(center.width / center.height, closeTo(16 / 9, 0.01));
    expect(find.text('Banner Um'), findsOneWidget);
    expect(find.text('Banner Dois'), findsNothing);
    expect(find.text('Em alta'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Mostrar próximo destaque: Banner Dois'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Mostrar destaque anterior: TMDB'),
      findsOneWidget,
    );
    final overlays = tester
        .widgetList<ColoredBox>(
          find.byKey(const ValueKey('home-banner-dark-overlay')),
        )
        .toList();
    expect(overlays.length, greaterThanOrEqualTo(2));
    expect(overlays.every((o) => (o.color.a - 0.42).abs() < 0.01), isTrue);
    await expectPoteGolden(
      find.byKey(const ValueKey('carousel-shot')),
      'banner-carousel-laterais-1280.png',
    );

    // Clicar no lateral direito traz ele pra frente.
    await tester.tapAt(const Offset(1240, 205));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('Banner Dois'), findsOneWidget);
    expect(find.text('Banner Um'), findsNothing);

    // Lateral esquerdo volta; de novo, passa do primeiro
    // pro último (convite TMDB) sem bater em ponta.
    await tester.tapAt(const Offset(40, 205));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('Banner Um'), findsOneWidget);
    await tester.tapAt(const Offset(40, 205));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('Sinopses e elenco no seu idioma'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Mostrar próximo destaque: Banner Um'),
      findsOneWidget,
    );

    // E do último o lateral direito volta pro primeiro.
    await tester.tapAt(const Offset(1240, 205));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('Banner Um'), findsOneWidget);

    // Desmonta pra matar o timer de rotação.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
