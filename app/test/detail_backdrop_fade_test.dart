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
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    appSettings.alwaysShowSourceButtons = false;
  });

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
        closeTo((backdropRect.width * 9 / 16).clamp(0.0, h * 0.96), 2),
      );
      expect(
        backdropRect.width / backdropRect.height,
        greaterThanOrEqualTo(16 / 9 - 0.01),
      );

      // Prazo de validade: dissolução longa transparente
      // -> fundo fechando em ~680px de conteúdo (antes do
      // Elenco), nada cortando a arte na área do título;
      // abaixo, fundo limpo do tema.
      final fadeRect = tester.getRect(
        find.byKey(const ValueKey('detail-backdrop-fade')),
      );
      expect(fadeRect.top, greaterThan(200));
      expect(fadeRect.bottom, lessThanOrEqualTo(682));
      expect(fadeRect.height, closeTo(260, 2));
      if (backdropRect.height > 680) {
        final cleanRect = tester.getRect(
          find.byKey(const ValueKey('detail-backdrop-clean')),
        );
        expect(cleanRect.top, closeTo(fadeRect.bottom, 2));
        expect(cleanRect.bottom, closeTo(h, 2));
      }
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

  testWidgets('halo escuro atrás do texto claro (tema escuro)', (tester) async {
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

  testWidgets('seções de texto PC em superfície de leitura', (tester) async {
    appSettings.layout = LayoutMode.pc;
    appSettings.alwaysShowSourceButtons = true;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      title: 'Série Legível',
      year: 2026,
      endpointType: 'tv',
      simklId: 2,
      epCount: 12,
      overview: 'Sinopse sobre a arte.',
      genres: ['Comedy', 'Drama'],
      runtime: 45,
      country: 'KR',
      network: 'Emissora X',
      altTitles: [AltTitle(name: 'Título Alt', type: 'ko')],
      ratings: {'tmdb': RatingInfo(rating: 8.5, votes: 93)},
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.light),
        home: DetailPage(
          item: item,
          initialEpisodes: [
            for (var i = 1; i <= 12; i++)
              EpisodeItem(number: i, season: 1, title: 'Episódio $i'),
          ],
          initialWatched: {for (var i = 1; i <= 7; i++) '1:$i'},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Painéis de leitura por seção, backdrop inteiro atrás.
    for (final id in [
      'sinopse',
      'generos',
      'informacoes',
      'titulos-alternativos',
      'onde-assistir',
    ]) {
      expect(
        find.byKey(ValueKey('detail-reading-$id')),
        findsOneWidget,
        reason: id,
      );
    }
    expect(find.byKey(const ValueKey('detail-backdrop-image')), findsOneWidget);

    // Chip de gênero sólido (arte não vaza atrás do rótulo).
    final chip = tester.widget<ActionChip>(
      find.widgetWithText(ActionChip, 'Comedy'),
    );
    expect(chip.backgroundColor, isNotNull);
    expect(chip.backgroundColor!.a, greaterThanOrEqualTo(0.92));

    // Ações na coluna esquerda fixa sob o pôster:
    // Continuar largura toda, Fontes/Assistindo ícones
    // com legenda no tooltip; sinopse alinhada ao fundo
    // do pôster.
    final posterRect = tester.getRect(
      find.byKey(const ValueKey('detail-poster')),
    );
    final playRect = tester.getRect(
      find.byKey(const ValueKey('detail-pc-action-play')),
    );
    expect(playRect.left, closeTo(posterRect.left, 2));
    expect(playRect.width, greaterThan(200));
    expect(playRect.top, greaterThan(posterRect.bottom));
    for (final key in ['detail-pc-action-sources', 'detail-pc-action-list']) {
      final rect = tester.getRect(find.byKey(ValueKey(key)));
      expect(rect.left, lessThan(272), reason: key);
      expect(rect.top, greaterThan(playRect.bottom), reason: key);
    }
    expect(find.byTooltip('Fontes'), findsOneWidget);
    final synopsisRect = tester.getRect(
      find.byKey(const ValueKey('detail-reading-sinopse')),
    );
    expect(
      (synopsisRect.top - posterRect.bottom).abs(),
      lessThan(48),
      reason: 'sinopse alinhada ao fundo do pôster',
    );

    // Título de seção solto ganha pill; dentro de painel
    // de leitura, não (superfície sobre superfície).
    expect(
      find.byKey(const ValueKey('detail-section-pill-Notas e comunidade')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('detail-section-pill-Sinopse')),
      findsNothing,
    );

    // Outdoor acompanha a rolagem central pra cima e sai
    // de cena: seção profunda rola sobre fundo limpo.
    final before = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    await tester.drag(
      find.byKey(const ValueKey('detail-pc-center-scroll')),
      const Offset(0, -500),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final after = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    expect(after.top, lessThan(before.top - 100));

    // "Próximo" em pill na coluna esquerda.
    expect(find.byKey(const ValueKey('detail-next-pill')), findsOneWidget);
    expect(find.text('Próximo: T1:E8'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 500));
  });
}
