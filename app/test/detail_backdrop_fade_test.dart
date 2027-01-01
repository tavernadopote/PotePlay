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

      // Sem sombra/iluminação na letra (Leandro,
      // 25/12/2026, tema claro): contraste só do
      // degradê + mancha uniforme, sem manchinhas
      // concentradas nas palavras; título não desce.
      final title = tester.widget<Text>(find.text('Série do Fundo'));
      expect(title.style?.shadows, anyOf(isNull, isEmpty));
      expect(tester.getRect(find.text('Série do Fundo')).top, closeTo(120, 2));
      // Mancha única larga atrás de título, meta e
      // sinopse: dissolve pras bordas (alfa zero no fim),
      // alfa contido e outdoor segue inteiro ao redor.
      final scrim = find.byKey(const ValueKey('detail-text-scrim'));
      expect(scrim, findsOneWidget);
      // Retângulo borrado uniforme (não elipse radial,
      // que morria antes das pontas do bloco largo).
      expect(
        find.descendant(of: scrim, matching: find.byType(CustomPaint)),
        findsWidgets,
      );
      expect(
        find.descendant(of: scrim, matching: find.text('Sinopse')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 500));
    });
  }

  testWidgets('sem sombra na letra, mancha uniforme (tema escuro)', (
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
    final title = tester.widget<Text>(find.text('Série do Fundo'));
    expect(title.style?.shadows, anyOf(isNull, isEmpty));
    expect(find.byKey(const ValueKey('detail-text-scrim')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('faixa AniList cobre a caixa inteira no PC', (tester) async {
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
    // Cover na altura inteira: fitWidth fazia a faixa
    // terminar seca no meio, antes do degradê fechar
    // (print PC JoJo 25/12/2026).
    expect(image.fit, BoxFit.cover);
    expect(image.alignment, Alignment.topCenter);
    final imageRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    final fadeRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-fade')),
    );
    expect(fadeRect.bottom, closeTo(imageRect.bottom, 2));
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('faixa AniList cobre a caixa inteira no celular', (tester) async {
    appSettings.layout = LayoutMode.phone;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      title: 'Anime da Faixa Celular',
      year: 2026,
      endpointType: 'anime',
      externalFanartUrl: 'https://s4.anilist.co/file/banner.jpg',
      overview: 'Sinopse.',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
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
    // Regressão 01/01/2027: fitWidth no celular fazia a
    // faixa AniList virar listrinha no topo ao trocar o
    // outdoor no enriquecimento, sem degradê fechando.
    expect(image.fit, BoxFit.cover);
    expect(image.alignment, Alignment.topCenter);
    final imageRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    final fadeRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-fade')),
    );
    expect(imageRect.height, closeTo(328, 2));
    expect(fadeRect.bottom, closeTo(imageRect.bottom, 2));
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

    // Painéis de leitura nas seções profundas, backdrop
    // inteiro atrás. Sinopse não tem caixa (Leandro,
    // 25/12/2026): mora no bloco título/meta sobre o
    // degradê, legível pela mancha única.
    expect(find.byKey(const ValueKey('detail-reading-sinopse')), findsNothing);
    for (final id in [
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
    // com legenda no tooltip; sinopse logo abaixo de
    // título/meta, sem descer até a base do pôster.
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
      find.byKey(const ValueKey('detail-synopsis-pc')),
    );
    final titleRect = tester.getRect(find.text('Série Legível'));
    expect(
      synopsisRect.left,
      closeTo(titleRect.left, 2),
      reason: 'sinopse alinhada com título/meta',
    );
    expect(
      synopsisRect.top,
      lessThan(posterRect.bottom - 40),
      reason: 'sinopse não desce até a base do pôster',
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

  testWidgets('celular 400: outdoor termina abaixo do pôster e sobe', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.phone;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      title: 'Série do Celular',
      year: 2026,
      endpointType: 'tv',
      simklId: 3,
      epCount: 12,
      posterPath: 'abc123',
      overview: 'Sinopse legível sobre fundo limpo.',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: item,
          initialEpisodes: [
            for (var i = 1; i <= 12; i++)
              EpisodeItem(number: i, season: 1, title: 'Episódio $i'),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final posterRect = tester.getRect(
      find.byKey(const ValueKey('detail-poster')),
    );
    final backdropRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    final fadeRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-fade')),
    );
    final titleRect = tester.getRect(find.text('Série do Celular'));
    // Outdoor curto: dissolve logo abaixo do pôster e
    // fecha antes do título (fundo limpo pra leitura).
    expect(backdropRect.height, closeTo(328, 2));
    expect(fadeRect.bottom, closeTo(backdropRect.bottom, 2));
    expect(fadeRect.bottom, lessThan(titleRect.top + 8));
    expect(posterRect.bottom, lessThan(fadeRect.bottom));
    final cleanRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-clean')),
    );
    expect(cleanRect.top, closeTo(fadeRect.bottom, 2));
    // Mancha única atrás de título/meta/sinopse também
    // no celular, sem sombra densa na letra.
    final scrim = find.byKey(const ValueKey('detail-text-scrim'));
    expect(scrim, findsOneWidget);
    expect(
      find.descendant(
        of: scrim,
        matching: find.textContaining('Sinopse legível'),
      ),
      findsOneWidget,
    );

    // Rolando, o outdoor sobe junto e sai de cena.
    await tester.fling(
      find.byKey(const ValueKey('detail-scroll')),
      const Offset(0, -400),
      1200,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final after = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    expect(after.top, lessThan(backdropRect.top - 100));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('TV: outdoor com prazo dissolve antes dos episódios e sobe', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.tv;
    tester.view.physicalSize = const Size(1920, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      title: 'Série da TV',
      year: 2026,
      endpointType: 'tv',
      simklId: 4,
      epCount: 12,
      posterPath: 'abc123',
      overview: 'Sinopse legível sobre a dissolução do outdoor.',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: item,
          initialEpisodes: [
            for (var i = 1; i <= 12; i++)
              EpisodeItem(number: i, season: 1, title: 'Episódio $i'),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final heroRect = tester.getRect(
      find.byKey(const ValueKey('detail-tv-hero')),
    );
    final backdropRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    final fadeRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-fade')),
    );
    final cleanRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-clean')),
    );
    // Outdoor termina na base do hero (antes dos
    // episódios), dissolução longa atravessando a
    // sinopse e fundo limpo abaixo.
    expect(backdropRect.bottom, closeTo(heroRect.bottom + 12, 2));
    expect(fadeRect.bottom, closeTo(backdropRect.bottom, 2));
    // Degradê por zonas desde o topo: transparente,
    // título ~30%, botões forte, fundo total no fim.
    expect(fadeRect.top, closeTo(0, 2));
    expect(fadeRect.height, closeTo(backdropRect.height, 2));
    final tvFadeBox = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byKey(const ValueKey('detail-backdrop-fade')),
        matching: find.byType(DecoratedBox),
      ),
    );
    final tvGradient =
        (tvFadeBox.decoration as BoxDecoration).gradient! as LinearGradient;
    expect(tvGradient.colors.first.a, 0);
    expect(tvGradient.colors[1].a, closeTo(0.3, 0.01));
    expect(tvGradient.colors[3].a, closeTo(0.8, 0.01));
    expect(tvGradient.colors.last.a, 1);
    expect(cleanRect.top, closeTo(fadeRect.bottom, 2));
    expect(cleanRect.bottom, closeTo(540, 2));
    // Arte cobre a caixa inteira na TV (faixa AniList
    // inclusive): degradê sempre fecha no fundo do
    // tema, sem borda seca da imagem.
    final backdropImage = tester.widget<Image>(
      find.descendant(
        of: find.byKey(const ValueKey('detail-backdrop-image')),
        matching: find.byType(Image),
      ),
    );
    expect(backdropImage.fit, BoxFit.cover);

    // Mancha única atrás de título, meta e sinopse,
    // sem sombra na letra (Leandro, 25/12/2026).
    final title = tester.widget<Text>(find.text('Série da TV'));
    expect(title.style?.shadows, anyOf(isNull, isEmpty));
    final scrim = find.byKey(const ValueKey('detail-text-scrim'));
    expect(scrim, findsOneWidget);
    expect(
      find.descendant(of: scrim, matching: find.textContaining('Sinopse')),
      findsWidgets,
    );

    // Rolando pra baixo, o outdoor sobe junto e sai de
    // cena (não fica fixo atrás das seções).
    tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const ValueKey('detail-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .jumpTo(300);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final after = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    expect(after.top, lessThan(backdropRect.top - 100));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('celular: outdoor quebrado cai pro pôster, não some', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.phone;
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      title: 'Anime Sem Fundo',
      year: 2019,
      endpointType: 'anime',
      posterPath: 'abc123',
      externalFanartUrl: 'https://exemplo.invalido/banner.jpg',
      overview: 'Sinopse.',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DetailPage(item: item),
      ),
    );
    // HTTP de teste falha: a cadeia anda até o pôster.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final images = tester
        .widgetList<Image>(
          find.descendant(
            of: find.byKey(const ValueKey('detail-backdrop-image')),
            matching: find.byType(Image),
          ),
        )
        .toList();
    expect(images, isNotEmpty);
    final raw = images.first.image;
    final provider =
        (raw is ResizeImage ? raw.imageProvider : raw) as NetworkImage;
    expect(provider.url, contains('simkl.in/posters'));
    expect(images.first.fit, BoxFit.cover);
    final fadeRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-fade')),
    );
    final imageRect = tester.getRect(
      find.byKey(const ValueKey('detail-backdrop-image')),
    );
    expect(fadeRect.bottom, closeTo(imageRect.bottom, 2));
    await tester.pump(const Duration(milliseconds: 500));
  });
}
