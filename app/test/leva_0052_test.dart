// Leva 0.0.52 (Leandro, 18/12/2026 noite): formato de tela,
// espaçamentos, painel do Detalhe, D-pad subindo por
// Relacionados, títulos alternativos/TMDB em linhas embaixo e
// destaque hover/foco forte com geometria.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('formato de tela', () {
    test('modos, fit e proporções fixas', () {
      expect(PlayerAspectMode.fit.boxFit, BoxFit.contain);
      expect(PlayerAspectMode.fit.aspectRatio, isNull);
      expect(PlayerAspectMode.fill.boxFit, BoxFit.cover);
      expect(PlayerAspectMode.stretch.boxFit, BoxFit.fill);
      expect(PlayerAspectMode.ratio169.aspectRatio, closeTo(16 / 9, 0.001));
      expect(PlayerAspectMode.ratio43.aspectRatio, closeTo(4 / 3, 0.001));
      expect(PlayerAspectMode.ratio219.aspectRatio, closeTo(21 / 9, 0.001));
      expect(PlayerAspectMode.fromName('ratio43'), PlayerAspectMode.ratio43);
      expect(PlayerAspectMode.fromName('lixo'), PlayerAspectMode.fit);
      expect(PlayerAspectMode.fromName(null), PlayerAspectMode.fit);
    });

    test('zoom limitado e atalho R', () {
      expect(clampPlayerZoom(0.5), 1.0);
      expect(clampPlayerZoom(1.5), 1.5);
      expect(clampPlayerZoom(3), 2.0);
      expect(
        playerShortcutFor(LogicalKeyboardKey.keyR, tvLayout: false),
        PlayerShortcut.aspectPanel,
      );
      expect(
        playerShortcutFor(LogicalKeyboardKey.keyR, tvLayout: true),
        PlayerShortcut.aspectPanel,
      );
    });

    test('ícone de cada formato desenha a proporção do modo', () {
      final fit = playerAspectIconRect(PlayerAspectMode.fit, 20);
      final fill = playerAspectIconRect(PlayerAspectMode.fill, 20);
      final stretch = playerAspectIconRect(PlayerAspectMode.stretch, 20);
      // Caber: vídeo menor que a moldura, com faixa em volta.
      expect(fit.width, lessThan(fill.width));
      expect(fit.height, lessThan(fill.height));
      // Preencher e Esticar ocupam a moldura inteira; o que
      // muda é o desenho (corte × seta), não o retângulo.
      expect(stretch, fill);
      // Razões fixas: retângulo na razão exata, cada um com
      // altura própria pra não confundir 16:9, 4:3 e 21:9.
      final r169 = playerAspectIconRect(PlayerAspectMode.ratio169, 20);
      final r43 = playerAspectIconRect(PlayerAspectMode.ratio43, 20);
      final r219 = playerAspectIconRect(PlayerAspectMode.ratio219, 20);
      expect(r169.width / r169.height, closeTo(16 / 9, 0.001));
      expect(r43.width / r43.height, closeTo(4 / 3, 0.001));
      expect(r219.width / r219.height, closeTo(21 / 9, 0.001));
      expect(r43.height, greaterThan(r169.height));
      expect(r169.height, greaterThan(r219.height));
      // Escala junto com o tamanho pedido (botão 20, aviso 40).
      expect(playerAspectIconRect(PlayerAspectMode.ratio169, 40).width,
          r169.width * 2);
    });

    testWidgets('cada modo tem ícone próprio renderizável', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                for (final mode in PlayerAspectMode.values)
                  PlayerAspectModeIcon(mode: mode, size: 20),
              ],
            ),
          ),
        ),
      );
      expect(
        find.byType(PlayerAspectModeIcon),
        findsNWidgets(PlayerAspectMode.values.length),
      );
      for (final mode in PlayerAspectMode.values) {
        expect(
          find.byWidgetPredicate(
            (w) => w is PlayerAspectModeIcon && w.mode == mode,
          ),
          findsOneWidget,
        );
      }
    });

    test('chave por mídia carrega perfil e título', () {
      const item = MediaItem(title: 'X', simklId: 7, endpointType: 'anime');
      expect(playerAspectKeyFor(item), contains('player_aspect_anime_7'));
    });
  });

  group('destaque forte com geometria', () {
    test('sobreposição clareada visível nos dois layouts', () {
      appSettings.layout = LayoutMode.tv;
      focusRingKeyboardNotifier.value = true;
      final tv = appSettings.theme(Brightness.dark);
      // 0.2: foco neutro (onSurface) — tingir de primary
      // derrubava o contraste do próprio texto. Na TV uma
      // pintura só (moldura/global/botão): focusColor
      // transparente pra não somar véu; fora da TV 0,16.
      expect(tv.focusColor.a, 0);
      expect(tv.hoverColor.a, closeTo(0.12, 0.001));
      appSettings.layout = LayoutMode.pc;
      final pc = appSettings.theme(Brightness.light);
      expect(pc.focusColor.a, closeTo(0.16, 0.001));
      expect(pc.hoverColor.a, closeTo(0.12, 0.001));
      appSettings.layout = LayoutMode.auto;
      focusRingKeyboardNotifier.value = false;
    });

    test('overlay dos botões resolve por estado, fio exato na TV', () {
      appSettings.layout = LayoutMode.tv;
      focusRingKeyboardNotifier.value = true;
      final theme = appSettings.theme(Brightness.dark);
      final style = theme.filledButtonTheme.style!;
      final overlay = style.overlayColor!;
      expect(
        overlay.resolve({WidgetState.focused})!.a,
        closeTo(PoteAlpha.focusTv, 0.001),
      );
      expect(overlay.resolve({WidgetState.hovered})!.a, closeTo(0.12, 0.001));
      expect(overlay.resolve({}), isNull);
      expect(style.side!.resolve({WidgetState.focused})!.width, 2);
      final shape = style.shape!.resolve({});
      expect(shape, isA<RoundedRectangleBorder>());
      appSettings.layout = LayoutMode.auto;
      focusRingKeyboardNotifier.value = false;
    });
  });

  group('detalhe TV abaixo do elenco', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      appSettings.layout = LayoutMode.tv;
      focusRingKeyboardNotifier.value = true;
      // Idioma de título fixo: no aparelho de teste (en) o
      // alternativo 'en' viraria o título exibido e sairia
      // da lista de alternativos (não é duplicação).
      appSettings.titleLangAnime = 'pt';
    });
    tearDown(() {
      appSettings.layout = LayoutMode.auto;
      appSettings.titleLangAnime = 'device';
    });

    const item = MediaItem(
      title: 'Anime de Teste',
      year: 2026,
      endpointType: 'anime',
      rating: 5.5,
      epCount: 13,
      runtime: 2,
      status: 'airing',
      country: 'JP',
      originalLanguage: 'ja',
      rank: 8282,
      ratings: {'simkl': RatingInfo(rating: 5.5, votes: 412)},
      usersStats: {'watching': 41, 'total': 100},
      altTitles: [AltTitle(name: 'Ghost Meets Gal!', type: 'en')],
      relations: [
        MediaItem(
          title: 'Relacionado Único',
          year: 2011,
          endpointType: 'anime',
          relationType: 'other',
        ),
      ],
      similar: [
        MediaItem(title: 'Similar Um', year: 2011, endpointType: 'anime'),
        MediaItem(title: 'Similar Dois', year: 2019, endpointType: 'anime'),
        MediaItem(title: 'Similar Três', year: 2015, endpointType: 'anime'),
        MediaItem(title: 'Similar Quatro', year: 2026, endpointType: 'anime'),
        MediaItem(title: 'Similar Cinco', year: 2011, endpointType: 'anime'),
        MediaItem(title: 'Similar Seis', year: 2012, endpointType: 'anime'),
      ],
    );
    const extras = TmdbExtras(
      cast: [CastMember(name: 'Atriz Um', character: 'Heroína')],
      creators: ['Criadora Um'],
      keywords: ['anime', 'ghost'],
    );

    Future<void> pumpDetail(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.light),
          home: const DetailPage(
            item: item,
            initialEpisodes: [],
            initialExtras: extras,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('alt/TMDB embaixo, painel dentro da janela', (tester) async {
      await pumpDetail(tester);
      // Rola até o fim pra montar as seções de baixo
      // (Detalhe novo é mais alto: 6 arrastos não chegam).
      for (var i = 0; i < 14; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Títulos alternativos'), findsOneWidget);
      expect(find.text('Onde assistir e mais'), findsOneWidget);
      expect(find.text('Palavras-chave'), findsOneWidget);
      final altY = tester.getTopLeft(find.text('Títulos alternativos')).dy;
      final similarY = tester.getTopLeft(find.text('Similares')).dy;
      expect(altY, greaterThan(similarY));
      // Largura cheia: começa na margem esquerda, não na coluna
      // da direita.
      expect(
        tester.getTopLeft(find.text('Títulos alternativos')).dx,
        lessThan(200),
      );
      // Painel de informações não vaza da janela.
      final panelRight = tester.getBottomRight(find.text('Informações')).dx;
      expect(panelRight, lessThanOrEqualTo(1920));
      expect(tester.takeException(), isNull);
    });

    testWidgets('subir de Similares passa por Relacionados', (tester) async {
      await pumpDetail(tester);
      for (var i = 0; i < 6; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
        await tester.pump(const Duration(milliseconds: 200));
      }
      final far = find.byKey(const ValueKey('detail-similares-5'));
      expect(far, findsOneWidget);
      final ink = tester.widget<InkWell>(far);
      ink.focusNode!.requestFocus();
      await tester.pump();
      expect(ink.focusNode!.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      final related = find.byKey(const ValueKey('detail-relacionados-0'));
      final relatedInk = tester.widget<InkWell>(related);
      expect(relatedInk.focusNode!.hasFocus, isTrue);
    });
  });
}
