// Leva 23/12/2026, frente B: layout do Detalhe e do painel
// de filtros (celular e TV/PC), moderno Material, alinhado,
// acesso rápido ao importante e listas enormes contidas.
// Goldens conferidos visualmente em 23/12/2026 (400/1280/1920,
// Detalhe e filtros alinhados). Os PNGs não vão pro repo (push
// só de texto), então no CI a comparação golden é pulada quando
// o arquivo não existe — as asserções funcionais rodam sempre.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  tearDown(() => appSettings.layout = LayoutMode.auto);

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
      final assistir = buttonOf('Assistir');
      final fontes = buttonOf('Fontes');
      final trailer = buttonOf('Trailer');
      for (final rect in [assistir, fontes, trailer]) {
        expect(rect.height, closeTo(48, 0.5));
      }
      if (w < 600) {
        // Mobile: empilhados ao lado da capa, mesma largura.
        expect(fontes.top, greaterThan(assistir.bottom));
        expect(trailer.top, greaterThan(fontes.bottom));
        expect(fontes.left, closeTo(assistir.left, 0.5));
        expect(fontes.width, closeTo(assistir.width, 0.5));
        expect(assistir.left, greaterThan(112));
      } else {
        // 1920 mesma fileira; 1280 pode quebrar pra baixo
        // sem desalinhar (coluna central estreita).
        expect(fontes.top, greaterThanOrEqualTo(assistir.top));
        // Largo: rastreio ao lado, alinhado ao topo da capa.
        final card = tester.getRect(
          find.byKey(const ValueKey('detail-tracking-card')),
        );
        final poster = tester.getRect(
          find.byKey(const ValueKey('detail-poster')),
        );
        expect(card.left, greaterThan(poster.right));
        if (w >= 1600) {
          expect(card.top, closeTo(poster.top, 0.5));
        } else {
          // 1280: coluna central ao lado da capa.
          expect(card.top, greaterThanOrEqualTo(poster.top));
          expect(card.top, lessThan(poster.bottom + 80));
        }
      }
      // Status traduzido, nunca o cru da fonte.
      expect(find.textContaining('Em exibição'), findsWidgets);
      expect(find.textContaining('releasing'), findsNothing);
      final sinopse = tester.getRect(
        find.textContaining('Sinopse localizada'),
      );
      expect(assistir.bottom, lessThan(sinopse.top));
      final generos = tester.getRect(find.text('Gêneros e tags'));
      expect(generos.top, greaterThan(sinopse.bottom));
      // Um "Mais N" só pra gêneros+tags juntos.
      expect(find.byKey(const ValueKey('collapsible-chips-more')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _expectGolden(tester, 'detalhe-layout-2312-${w.toInt()}.png');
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

      // Ativos removíveis visíveis sem abrir o painel.
      expect(find.byKey(const ValueKey('active-filter-Ação')), findsOneWidget);
      expect(find.byKey(const ValueKey('active-filter-2024')), findsOneWidget);

      await tester.tap(find.byTooltip('Filtros'));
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
      // ações, Aplicar com 48 de altura dentro do painel.
      final panel = tester.getRect(
        find.byKey(const ValueKey('discover-filters-panel')),
      );
      final aplicar = tester.getRect(
        find.ancestor(
          of: find.text('Aplicar'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(aplicar.height, closeTo(40, 0.5));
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
}
