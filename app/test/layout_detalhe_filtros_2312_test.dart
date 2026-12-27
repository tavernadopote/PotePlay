// Leva 23/12/2026, frente B: layout do Detalhe e do painel
// de filtros (celular e TV/PC), moderno Material, alinhado,
// acesso rápido ao importante e listas enormes contidas.
// Goldens conferidos visualmente em 23/12/2026 (400/1280/1920,
// Detalhe e filtros alinhados). Os PNGs não vão pro repo (push
// só de texto), então no CI a comparação golden é pulada quando
// o arquivo não existe — as asserções funcionais rodam sempre.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'visual_fonts.dart';

Future<void> _loadFont() => loadPoteVisualFonts();

/// Compara com o golden só quando o PNG existe (local). No CI os
/// goldens não estão no repo e matchesGoldenFile falharia por
/// arquivo ausente, não por regressão visual.
Future<void> _expectGolden(WidgetTester tester, String name) async {
  if (!File('test/goldens/$name').existsSync()) return;
  await expectLater(
    find.byKey(const ValueKey('shot')),
    matchesGoldenFile('goldens/$name'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUp(() => appSettings.alwaysShowSourceButtons = true);
  setUpAll(_loadFont);
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    appSettings.navStyle = NavStyle.island;
    appSettings.navVisibility = NavVisibility.always;
    appSettings.uiScale = 1;
  });

  test('sinopse: pt-BR vence TV de fábrica em inglês', () {
    expect(
      resolveOverviewLanguage(setting: 'auto', deviceLanguage: 'en'),
      'pt-BR',
    );
    expect(
      resolveOverviewLanguage(setting: 'auto', deviceLanguage: 'pt'),
      'pt-BR',
    );
    expect(
      resolveOverviewLanguage(setting: 'en', deviceLanguage: 'pt'),
      'en-US',
    );
    expect(
      resolveOverviewLanguage(
        setting: 'auto',
        deviceLanguage: 'en',
        explicitLocalizationTag: 'es-ES',
      ),
      'es-ES',
    );
    expect(
      resolveOverviewLanguage(
        setting: 'auto',
        deviceLanguage: 'ja',
        deviceCountry: 'JP',
      ),
      'ja-JP',
    );
  });

  const item = MediaItem(
    title: 'THE GHOST IN THE SHELL',
    year: 2026,
    endpointType: 'anime',
    rating: 8.8,
    epCount: 10,
    genres: ['Action', 'Sci-fi', 'Seinen', 'Mecha'],
    tags: [
      'Cyberpunk',
      'Android',
      'Police',
      'Philosophy',
      'Dystopia',
      'Future',
      'Military',
      'Politics',
      'Robot',
      'Artificial Intelligence',
      'Detective',
      'Conspiracy',
      'Hacking',
      'Urban',
      'Violence',
      'Existential',
    ],
    overview: 'Sinopse localizada em português para conferir a ordem.',
    runtime: 24,
    status: 'releasing',
    trailers: [
      TrailerInfo(name: 'Trailer', youtubeId: 'abc123', type: 'trailer'),
    ],
  );

  for (final (w, h) in [(1920.0, 1080.0), (1280.0, 800.0), (400.0, 800.0)]) {
    testWidgets('detalhe alinhado ${w.toInt()}', (tester) async {
      appSettings.layout = w < 600 ? LayoutMode.phone : LayoutMode.auto;
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const RepaintBoundary(
            key: ValueKey('shot'),
            child: DetailPage(item: item),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Título uma vez só (sem duplicar na barra superior).
      expect(find.text('THE GHOST IN THE SHELL'), findsOneWidget);

      // Ações logo após o cabeçalho, mesma altura de 48 e
      // alinhadas no topo; rastreio depois; gêneros/tags
      // depois da sinopse.
      Rect buttonOf(String label) => tester.getRect(
        find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate(
            (widget) => widget is FilledButton || widget is OutlinedButton,
          ),
        ),
      );
      // PC 3 colunas: ações sob o pôster — Assistir
      // nomeado, Fontes/Trailer ícones com legenda.
      // Celular: botões nomeados de sempre.
      final assistir = buttonOf('Assistir');
      final fontes = w >= 1100
          ? tester.getRect(
              find.byKey(const ValueKey('detail-pc-action-sources')),
            )
          : buttonOf('Fontes');
      final trailer = w >= 1100
          ? tester.getRect(
              find.byKey(const ValueKey('detail-pc-action-trailer')),
            )
          : buttonOf('Trailer');
      for (final rect in [assistir, fontes, trailer]) {
        expect(rect.height, closeTo(40, 0.5)); // fora da TV, botão compacto
      }
      if (w < 600) {
        // Mobile redesenho: Continuar/Assistir em destaque e
        // secundários horizontais na linha de baixo.
        expect(fontes.top, greaterThan(assistir.bottom));
        expect(trailer.top, closeTo(fontes.top, 0.5));
        expect(trailer.left, greaterThan(fontes.right));
        expect(find.text('Adicionar'), findsOneWidget);
        // Ilha escolhida continua ilha no Detalhe: nada de
        // barra fixa inventada pela página (25/12/2026).
        expect(find.byKey(const ValueKey('phone-nav-island')), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
      } else {
        // PC: Fontes/Trailer na fileira de ícones sob o
        // Assistir, mesma linha entre si.
        expect(fontes.top, greaterThan(assistir.bottom));
        expect(trailer.top, closeTo(fontes.top, 0.5));
        // Sem card fixo de rastreio: virou popup pelo status.
        expect(
          find.byKey(const ValueKey('detail-tracking-card')),
          findsNothing,
        );
        // Tooltip ganhou o atalho radial (27/12/2026).
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Tooltip &&
                (widget.message?.startsWith(
                      'Adicionar — abrir rastreamento',
                    ) ??
                    false),
          ),
          findsOneWidget,
        );
      }
      // Status traduzido, nunca o cru da fonte.
      expect(find.textContaining('Em exibição'), findsWidgets);
      expect(find.textContaining('releasing'), findsNothing);
      final sinopse = tester.getRect(find.textContaining('Sinopse localizada'));
      // PC: sinopse sem caixa subiu pro bloco título/meta
      // (25/12/2026), acima do Assistir que mora sob o
      // pôster na esquerda fixa.
      if (w >= 1100) {
        expect(sinopse.top, lessThan(assistir.top));
        expect(sinopse.left, greaterThan(assistir.right));
      } else {
        expect(assistir.bottom, lessThan(sinopse.top));
      }
      expect(tester.takeException(), isNull);
      await _expectGolden(tester, 'detalhe-layout-027-${w.toInt()}.png');
      // Gêneros moram abaixo da dobra no redesenho: rola até
      // eles em vez de exigir tudo montado na primeira tela.
      await tester.scrollUntilVisible(
        find.text('Gêneros e tags'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(
                ValueKey(
                  w >= 1100 ? 'detail-pc-center-scroll' : 'detail-scroll',
                ),
              ),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump();
      expect(find.text('Gêneros e tags'), findsOneWidget);
      // "Mais N" depende da fonte (CI sem DejaVu quebra
      // diferente): no máximo um, nunca duplicado.
      expect(
        find.byKey(const ValueKey('collapsible-chips-more')).evaluate().length,
        lessThanOrEqualTo(1),
      );
    });

    testWidgets('painel de filtros alinhado ${w.toInt()}', (tester) async {
      appSettings.layout = w < 600 ? LayoutMode.phone : LayoutMode.auto;
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const RepaintBoundary(
            key: ValueKey('shot'),
            child: DiscoverPage(
              initialFilters: DiscoverFilters(genre: 'action', year: 2024),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Ativos visíveis sem abrir o painel: no largo, gênero
      // e ano moram na barra rápida; no estreito, o resumo
      // pequeno nomeia os ocultos. Sem terceira fileira de
      // chips removíveis repetindo o resumo (26/12/2026).
      if (w >= 1100) {
        expect(find.text('Ação'), findsWidgets);
        expect(find.text('2024'), findsWidgets);
      } else {
        expect(
          find.byKey(const ValueKey('hidden-filter-summary')),
          findsOneWidget,
        );
      }
      expect(find.byKey(const ValueKey('active-filter-Ação')), findsNothing);
      expect(find.byKey(const ValueKey('active-filter-2024')), findsNothing);

      await tester.tap(find.byTooltip('Mais filtros'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Grupos claros, sem traço solto.
      for (final label in [
        'Tipo',
        'Outras buscas',
        'Fonte de pesquisa',
        'Organizar',
        'Filtrar',
        'Refinar',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('—'), findsNothing);

      // Switches em linhas alinhadas: mesmo x direito.
      final hide = tester.getRect(
        find.byKey(const ValueKey('hide-in-library-toggle')),
      );
      final localized = tester.getRect(
        find.byKey(const ValueKey('localized-only-toggle')),
      );
      expect(hide.height, closeTo(48, 0.5));
      expect(localized.height, closeTo(48, 0.5));
      // Switches empilhados na coluna do grupo, mesma largura.
      expect(hide.right, closeTo(localized.right, 0.5));
      expect(hide.left, closeTo(localized.left, 0.5));
      expect(localized.top, greaterThanOrEqualTo(hide.bottom));
      final panelRect = tester.getRect(
        find.byKey(const ValueKey('discover-filters-panel')),
      );
      if (w < 600) {
        // Mobile como aprovado: contido, rolagem visível.
        expect(panelRect.width, lessThanOrEqualTo(720));
        expect(
          find.byKey(const ValueKey('filters-scroll-indicator')),
          findsOneWidget,
        );
      } else {
        // PC: usa o espaço em colunas, sem barra de rolagem.
        expect(panelRect.width, greaterThan(720));
        expect(
          find.byKey(const ValueKey('filters-scroll-indicator')),
          findsNothing,
        );
      }

      // Rodapé fixo sem truncar: estado inteiro acima das
      // ações, Aplicar com 40 de altura fora da TV dentro do painel.
      final panel = tester.getRect(
        find.byKey(const ValueKey('discover-filters-panel')),
      );
      final aplicar = tester.getRect(
        find.ancestor(
          of: find.text('Aplicar'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(aplicar.height, closeTo(40, 0.5)); // fora da TV, compacto
      expect(aplicar.bottom, lessThanOrEqualTo(panel.bottom));
      expect(
        find.byKey(const ValueKey('filters-footer-status')),
        findsOneWidget,
      );
      if (w < 600) {
        expect(
          find.byKey(const ValueKey('filters-scroll-hint')),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
      await _expectGolden(tester, 'filtros-layout-2312-${w.toInt()}.png');
    });
  }

  testWidgets('tags enormes: expandir contido com busca', (tester) async {
    appSettings.layout = LayoutMode.phone;
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DetailPage(item: item),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final more = find.byKey(const ValueKey('collapsible-chips-more'));
    await tester.ensureVisible(more);
    await tester.pump();
    await tester.tap(more);
    await tester.pump();
    // Busca dentro do grupo e rolagem interna: o resto da
    // página não é empurrado pela lista inteira.
    expect(
      find.byKey(const ValueKey('collapsible-chips-search')),
      findsOneWidget,
    );
    expect(find.text('Mostrar menos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('detalhe celular: fixada só quando escolhida', (tester) async {
    appSettings.layout = LayoutMode.phone;
    appSettings.navStyle = NavStyle.fixed;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DetailPage(item: item),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('phone-nav-fixed')), findsOneWidget);
    expect(find.byKey(const ValueKey('phone-nav-island')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Leandro, 25/12/2026: com a barra fixa escolhida havia
  // duas barras diferentes — Home só ícones com todos os
  // destinos, Detalhe com rótulos e só quatro. Uma barra
  // só: mesmos destinos e mesma proporção (ajustável pela
  // Escala da interface) nas duas telas.
  testWidgets('fixada celular: Home e Detalhe, mesmos destinos e proporção', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.phone;
    appSettings.navStyle = NavStyle.fixed;
    appSettings.uiScale = 1.25;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<({List<String> labels, double height, Set<double?> iconSizes})>
    pumpFixed(Widget home) async {
      await tester.pumpWidget(
        MaterialApp(theme: appSettings.theme(Brightness.dark), home: home),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      return (
        labels: [
          for (final d in bar.destinations) (d as NavigationDestination).label,
        ],
        height: tester
            .getRect(find.byKey(const ValueKey('phone-nav-fixed')))
            .height,
        iconSizes: {
          for (final icon in tester.widgetList<Icon>(
            find.descendant(
              of: find.byKey(const ValueKey('phone-nav-fixed')),
              matching: find.byType(Icon),
            ),
          ))
            icon.size,
        },
      );
    }

    final home = await pumpFixed(const Shell());
    final detail = await pumpFixed(const DetailPage(item: item));
    expect(detail.labels, home.labels);
    expect(
      home.labels,
      containsAll(['Início', 'Descobrir', 'Minha Lista', 'Configurações']),
    );
    // Proporção ajustável: 125% multiplica altura (56) e
    // ícone (22) juntos, igual nas duas telas.
    expect(home.height, closeTo(70, 0.5));
    expect(detail.height, closeTo(home.height, 0.5));
    expect(home.iconSizes, {27.5});
    expect(detail.iconSizes, home.iconSizes);
    expect(tester.takeException(), isNull);
  });
}
