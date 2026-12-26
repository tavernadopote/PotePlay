// Rastreio em popup central (Leandro, 24/12/2026): botão
// de status abre em TV/PC/celular com status, nota,
// episódios e Disponível em/Salva em; sem card fixo.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _item = MediaItem(
  title: 'Série do Popup',
  year: 2026,
  endpointType: 'tv',
  simklId: 123,
  ids: {'tmdb': '456'},
  epCount: 12,
  overview: 'Sinopse da série do popup.',
  runtime: 45,
);

final _episodes = [
  for (var n = 1; n <= 12; n++)
    EpisodeItem(number: n, season: 1, title: 'Capítulo $n', runtime: 45),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    appSettings.alwaysShowSourceButtons = true;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => appSettings.layout = LayoutMode.auto);

  for (final (name, mode, size) in [
    ('TV', LayoutMode.tv, const Size(1920, 1080)),
    ('PC', LayoutMode.pc, const Size(1280, 800)),
    ('celular', LayoutMode.phone, const Size(400, 800)),
  ]) {
    testWidgets('$name: status abre popup central de rastreio', (tester) async {
      appSettings.layout = mode;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: DetailPage(
            item: _item,
            initialEpisodes: _episodes,
            initialWatched: const {'1:1', '1:2'},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Sem card fixo no Detalhe.
      expect(find.byKey(const ValueKey('detail-tracking-card')), findsNothing);
      expect(find.text('Rastreamento'), findsNothing);

      if (mode == LayoutMode.tv) {
        // Travessia: Continuar → Fontes → Assistindo/Na
        // minha lista, OK abre o popup com foco no status.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(milliseconds: 350));
      } else if (mode == LayoutMode.pc) {
        // PC: status é ícone com legenda sob o pôster.
        await tester.tap(find.byKey(const ValueKey('detail-pc-action-list')));
        await tester.pump(const Duration(milliseconds: 350));
      } else {
        await tester.tap(find.byIcon(Icons.arrow_drop_down));
        await tester.pump(const Duration(milliseconds: 350));
      }

      final popup = tester.getRect(
        find.byKey(const ValueKey('detail-tracking-popup')),
      );
      expect(popup.center.dx, closeTo(size.width / 2, 2));
      expect(popup.center.dy, closeTo(size.height / 2, 80));
      expect(find.text('Rastreamento'), findsOneWidget);
      for (final label in [
        'Não adicionado',
        'Quero assistir',
        'Assistindo',
        'Assistido',
        'Em pausa',
        'Abandonado',
        'Disponível em:',
        'Salva em:',
        'Local',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      // Cada status com seu ícone ao lado do texto
      // (26/12/2026); selecionado preenchido, resto contorno.
      for (final icon in [
        Icons.bookmark_add_outlined,
        Icons.check_circle_outline,
        Icons.pause_circle_outline,
        Icons.cancel_outlined,
      ]) {
        expect(find.byIcon(icon), findsWidgets, reason: '$icon'); // popup + botão do Detalhe
      }
      expect(
        find.byIcon(Icons.bookmark_border).evaluate().isNotEmpty ||
            find.byIcon(Icons.bookmark).evaluate().isNotEmpty,
        isTrue,
      );
      expect(
        find.byIcon(Icons.play_circle_outline).evaluate().isNotEmpty ||
            find.byIcon(Icons.play_circle_fill).evaluate().isNotEmpty,
        isTrue,
      );
      // Nota e episódios dentro do popup, como rascunho local:
      // aplica uma vez só ao fechar.
      expect(find.text('Sua nota'), findsOneWidget);
      // Nota em bolinhas numa linha só em qualquer aparelho:
      // sem nota + 1..10 na mesma altura, alvo de 44 em cada
      // posição e desenho pequeno; a selecionada expande.
      final ratingRects = [
        for (final key in [
          'tracking-rating-none',
          for (var n = 1; n <= 10; n++) 'tracking-rating-$n',
        ])
          tester.getRect(find.byKey(ValueKey(key))),
      ];
      for (final rect in ratingRects) {
        expect(rect.top, closeTo(ratingRects.first.top, 0.5));
        expect(rect.height, 44);
      }
      // Sem nota nasce selecionada: bolinha dela expandida,
      // as demais pequenas.
      final noneDot = tester.getRect(
        find.byKey(const ValueKey('tracking-rating-dot-none')),
      );
      final sevenDotBefore = tester.getRect(
        find.byKey(const ValueKey('tracking-rating-dot-7')),
      );
      expect(noneDot.height, 40);
      expect(sevenDotBefore.height, 24);
      // Tocar numa bolinha expande ela e encolhe a anterior,
      // sem mudar o alvo de toque.
      await tester.tap(find.byKey(const ValueKey('tracking-rating-7')), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      final sevenDot = tester.getRect(
        find.byKey(const ValueKey('tracking-rating-dot-7')),
      );
      final noneDotAfter = tester.getRect(
        find.byKey(const ValueKey('tracking-rating-dot-none')),
      );
      expect(sevenDot.height, 40);
      expect(sevenDot.width, greaterThanOrEqualTo(sevenDotBefore.width)); // celular: largura da posição limita
      expect(noneDotAfter.height, 24);
      expect(
        tester.getRect(find.byKey(const ValueKey('tracking-rating-7'))).height,
        44,
      );
      // Rótulo acessível da bolinha de sem nota.
      final noneSemantics = tester
          .widgetList<Semantics>(
            find.ancestor(
              of: find.byKey(const ValueKey('tracking-rating-none')),
              matching: find.byType(Semantics),
            ),
          )
          .where((w) => w.properties.label != null)
          .first;
      expect(noneSemantics.properties.label, 'Sem nota');
      expect(noneSemantics.properties.button, isTrue);
      expect(find.textContaining('de 12'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Fechar pelo X aplica o rascunho e volta pra tela.
      await tester.ensureVisible(find.byTooltip('Fechar e aplicar'));
      await tester.pump();
      await tester.tap(find.byTooltip('Fechar e aplicar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('detail-tracking-popup')), findsNothing);
    });
  }

  // Selo de status compartilhado (Leandro, 26/12/2026): o
  // mesmo LibraryStatusBadge do card comum vai nos cards de
  // Relacionados/Recomendados/Similares do Detalhe.
  testWidgets('selo de status aparece e repinta ao trocar estado',
      (tester) async {
    addTearDown(() {
      SimklApi.libraryKeysNotifier.value = const {};
      SimklApi.libraryStatusNotifier.value = const {};
    });
    SimklApi.libraryKeysNotifier.value = SimklApi.libraryKeysOf(_item);
    SimklApi.libraryStatusNotifier.value = {
      for (final k in SimklApi.libraryKeysOf(_item)) k: 'watching',
    };
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LibraryStatusBadge(item: _item)),
      ),
    );
    expect(find.byKey(const ValueKey('poster-library-badge')), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_fill), findsOneWidget);
    expect(find.bySemanticsLabel('Assistindo'), findsOneWidget);
    // Trocar o estado repinta o desenho sem remontar a tela.
    SimklApi.libraryStatusNotifier.value = {
      for (final k in SimklApi.libraryKeysOf(_item)) k: 'dropped',
    };
    await tester.pump();
    expect(find.byIcon(Icons.cancel), findsOneWidget);
    expect(find.bySemanticsLabel('Abandonado'), findsOneWidget);
    // Fora da biblioteca, sem selo.
    SimklApi.libraryKeysNotifier.value = const {};
    await tester.pump();
    expect(find.byKey(const ValueKey('poster-library-badge')), findsNothing);
  });
}
