// Fundo do Detalhe sem véu sobre a arte (relato Leandro
// 24/12/2026, print PC tema claro): outdoor com o dobro da
// altura anterior (~96% da janela), nada cobrindo a capa e
// só dissolução transparente -> página na borda final.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => appSettings.layout = LayoutMode.auto);

  for (final (w, h) in [(1280.0, 800.0), (1920.0, 1080.0)]) {
    testWidgets('backdrop PC claro ${w.toInt()} sem camada sobre a arte', (
      tester,
    ) async {
      appSettings.layout = LayoutMode.pc;
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const item = MediaItem(
        title: 'Série do Fundo',
        year: 2026,
        endpointType: 'tv',
        simklId: 1,
        posterPath: 'abc123',
        overview: 'Sinopse.',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.light),
          home: const DetailPage(item: item),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Outdoor é fundo e respeita o formato ~16:9 da
      // arte: altura derivada da largura, arte digna
      // visível sem faixa estreita nem corte indigo.
      final backdropRect = tester.getRect(
        find.byKey(const ValueKey('detail-backdrop-image')),
      );
      expect(
        backdropRect.height,
        closeTo(
          (backdropRect.width * 9 / 16).clamp(0.0, h * 0.96),
          2,
        ),
      );
      expect(backdropRect.width / backdropRect.height,
          greaterThanOrEqualTo(16 / 9 - 0.01));

      // Degradê só na borda inferior do banner (últimos
      // ~16%), transparente -> fundo: nada cortando a
      // arte na área do título.
      final fadeRect = tester.getRect(
        find.byKey(const ValueKey('detail-backdrop-fade')),
      );
      expect(fadeRect.top, greaterThan(backdropRect.height * 0.8));
      expect(fadeRect.bottom, closeTo(backdropRect.bottom, 2));
      final fadeBox = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byKey(const ValueKey('detail-backdrop-fade')),
          matching: find.byType(DecoratedBox),
        ),
      );
      final gradient =
          (fadeBox.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors.first.a, 0);
      expect(gradient.colors.last.a, 1);

      // Halo claro atrás do texto escuro (tema claro):
      // título legível sobre a arte sem camada por cima.
      final title = tester.widget<Text>(find.text('Série do Fundo'));
      final shadows = DefaultTextStyle.of(
        tester.element(find.text('Série do Fundo')),
      ).style.shadows;
      expect(title.style?.shadows ?? shadows, isNotEmpty);
      expect(
        (title.style?.shadows ?? shadows)!.first.color,
        Colors.white.withValues(alpha: 0.9),
      );
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 500));
    });
  }

  testWidgets('halo escuro atrás do texto claro (tema escuro)', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.pc;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      title: 'Série do Fundo',
      year: 2026,
      endpointType: 'tv',
      simklId: 1,
      posterPath: 'abc123',
      overview: 'Sinopse.',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DetailPage(item: item),
      ),
    );
    await tester.pump();
    final shadows = DefaultTextStyle.of(
      tester.element(find.text('Série do Fundo')),
    ).style.shadows;
    expect(shadows, isNotEmpty);
    expect(shadows!.first.color, Colors.black.withValues(alpha: 0.9));
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('faixa AniList adapta sem espremer', (tester) async {
    appSettings.layout = LayoutMode.pc;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      title: 'Anime da Faixa',
      year: 2026,
      endpointType: 'anime',
      externalFanartUrl: 'https://s4.anilist.co/file/banner.jpg',
      overview: 'Sinopse.',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.light),
        home: const DetailPage(item: item),
      ),
    );
    await tester.pump();
    final image = tester.widget<Image>(
      find.descendant(
        of: find.byKey(const ValueKey('detail-backdrop-image')),
        matching: find.byType(Image),
      ),
    );
    expect(image.fit, BoxFit.fitWidth);
    expect(image.alignment, Alignment.topCenter);
    await tester.pump(const Duration(milliseconds: 500));
  });
}
