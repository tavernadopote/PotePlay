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

      final fade = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('detail-backdrop-fade')),
      );
      final gradient =
          (fade.decoration as BoxDecoration).gradient! as LinearGradient;
      // Transparente sobre a arte; degradê natural só na
      // borda final (a partir de 84% da altura).
      expect(gradient.colors.first, Colors.transparent);
      expect(gradient.colors[1], Colors.transparent);
      expect(gradient.colors.last.a, 1);
      expect(gradient.stops, const [0, 0.84, 1]);
      // Nenhum gradiente preto de borda sobre o backdrop.
      final backdrop = find.byKey(const ValueKey('detail-backdrop'));
      for (final box in tester.widgetList<DecoratedBox>(
        find.descendant(of: backdrop, matching: find.byType(DecoratedBox)),
      )) {
        final g = (box.decoration as BoxDecoration).gradient;
        if (g is LinearGradient) {
          for (final c in g.colors) {
            expect(
              c.r == 0 && c.g == 0 && c.b == 0 && c.a > 0,
              isFalse,
              reason: 'gradiente preto sobre a arte: $c',
            );
          }
        }
      }
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 500));
    });
  }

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
