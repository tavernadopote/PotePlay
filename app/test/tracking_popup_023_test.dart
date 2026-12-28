// Rastreio em popup central (Leandro, 24/12/2026): botão
// de status abre em TV/PC/celular com status, nota,
// episódios e Disponível em/Salva em; sem card fixo.
import 'package:flutter/gestures.dart' show kSecondaryButton;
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
        expect(
          find.byIcon(icon),
          findsWidgets,
          reason: '$icon',
        ); // popup + botão do Detalhe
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
      await tester.ensureVisible(
        find.byKey(const ValueKey('tracking-rating-7')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('tracking-rating-7')));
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
      expect(
        sevenDot.width,
        greaterThanOrEqualTo(sevenDotBefore.width),
      ); // celular: largura da posição limita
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

  // Atalho rápido (Leandro, 27/12/2026): segurar Adicionar
  // e arrastar abre o radial de status; clique normal segue
  // no popup completo, botão direito/tecla de opções no menu.
  testWidgets('segurar e arrastar Adicionar aplica pelo radial', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.phone;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(item: _item, initialEpisodes: _episodes),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('detail-action-list'))),
    );
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.byKey(const ValueKey('radial-status-menu')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-tracking-popup')), findsNothing);
    expect(find.text('Rastreamento'), findsNothing);
    // Bolinhas só com ícone: nome nenhum antes de apontar.
    for (final label in [
      'Quero assistir',
      'Assistindo',
      'Assistido',
      'Em pausa',
      'Abandonado',
    ]) {
      expect(find.text(label), findsNothing, reason: label);
    }
    // Quero assistir é a primeira opção do arco lateral
    // (topo do leque): nome em pílula separada acima do arco,
    // longe da ponta e do corpo do dedo; bolinha não vira
    // pílula embaixo dele.
    final finger = tester.getCenter(
      find.byKey(const ValueKey('detail-action-list')),
    );
    await gesture.moveBy(const Offset(0, -110));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Quero assistir'), findsOneWidget);
    final ball = tester.getRect(
      find.byKey(const ValueKey('radial-status-status:plantowatch')),
    );
    expect(ball.width, lessThan(ball.height * 1.2));
    final labelRect = tester.getRect(
      find.byKey(const ValueKey('radial-status-label')),
    );
    expect(
      labelRect.bottom,
      lessThan(finger.dy - 100),
      reason: 'nome acima do arco, fora do corpo do dedo',
    );
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Marcado como Quero assistir'), findsOneWidget);
    // Clique normal continua abrindo o popup completo.
    await tester.tap(find.byKey(const ValueKey('detail-action-list')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('detail-tracking-popup')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PC: botão direito no ícone abre status rápido', (tester) async {
    appSettings.layout = LayoutMode.pc;
    // Status Assistindo semeado no Local: episódio marcado
    // sozinho não define o status do botão.
    SimklApi.clearCachesForTest();
    await api.setListStatus(_item, 'watching');
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(item: _item, initialEpisodes: _episodes),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(
      find.byKey(const ValueKey('detail-pc-action-list')),
      buttons: kSecondaryButton,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('detail-tracking-popup')), findsNothing);
    expect(find.text('Quero assistir'), findsOneWidget);
    expect(find.text('Abandonado'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('card do carrossel: segurar e arrastar aplica status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 150,
              child: PosterCard(item: _item, adaptiveWidth: 150),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PosterCard)),
    );
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.byKey(const ValueKey('radial-status-menu')), findsOneWidget);
    // Soltar no centro cancela: nada aplicado, radial some.
    await gesture.up();
    await tester.pump();
    expect(find.byKey(const ValueKey('radial-status-menu')), findsNothing);
    expect(find.textContaining('Marcado como'), findsNothing);
    // Segurar de novo e arrastar pro arco aplica Quero assistir.
    final gesture2 = await tester.startGesture(
      tester.getCenter(find.byType(PosterCard)),
    );
    await tester.pump(const Duration(milliseconds: 650));
    await gesture2.moveBy(const Offset(0, -110));
    await tester.pump();
    await gesture2.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Marcado como Quero assistir'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Arco pro lado oposto da mão (Leandro, 27 e 28/12/2026):
  // pressão na esquerda é polegar esquerdo — o leque abre
  // pra direita e o nome desloca pra direita acima dele; na
  // direita, o espelho. Nada de arco só pra cima.
  testWidgets('radial: arco e nome no lado oposto da mão', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    for (final leftSide in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  left: leftSide ? 20 : null,
                  right: leftSide ? null : 20,
                  top: 420,
                  child: RadialStatusHold(
                    item: _item,
                    useLibraryStatus: false,
                    onChosen: (_) async {},
                    child: const SizedBox(
                      width: 90,
                      height: 90,
                      child: ColoredBox(color: Colors.blue),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final finger = tester.getCenter(find.byType(RadialStatusHold));
      final gesture = await tester.startGesture(finger);
      await tester.pump(const Duration(milliseconds: 650));
      expect(find.byKey(const ValueKey('radial-status-menu')), findsOneWidget);
      // Arrastar pra cima aponta a opção do meio do arco.
      await gesture.moveBy(const Offset(0, -100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final label = tester.getRect(
        find.byKey(const ValueKey('radial-status-label')),
      );
      expect(label.bottom, lessThan(finger.dy - 100));
      if (leftSide) {
        expect(label.center.dx, greaterThan(finger.dx + 40));
      } else {
        expect(label.center.dx, lessThan(finger.dx - 40));
      }
      // Leque lateral: centro das bolinhas bem pro lado
      // oposto da mão e nenhuma no quadrante dela (embaixo
      // do lado da pressão).
      final centers = [
        for (final key in [
          'radial-status-status:plantowatch',
          'radial-status-status:watching',
          'radial-status-status:completed',
          'radial-status-status:hold',
          'radial-status-status:dropped',
        ])
          tester.getRect(find.byKey(ValueKey(key))).center,
      ];
      final meanX =
          centers.map((c) => c.dx).reduce((a, b) => a + b) / centers.length;
      if (leftSide) {
        expect(meanX, greaterThan(finger.dx + 50));
        for (final c in centers) {
          expect(c.dx, greaterThan(finger.dx - 20));
        }
      } else {
        expect(meanX, lessThan(finger.dx - 50));
        for (final c in centers) {
          expect(c.dx, lessThan(finger.dx + 20));
        }
      }
      // Arrastar rumo à mão desmarca; soltar cancela.
      await gesture.moveBy(Offset(leftSide ? -80 : 80, 180));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(find.byKey(const ValueKey('radial-status-menu')), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  // Radial aberto toma o gesto pra si (Leandro, 27/12/2026):
  // arrastar pro lado escolhe no radial, sem arrastar junto
  // o carrossel horizontal embaixo; soltar no centro cancela.
  testWidgets('card em carrossel: radial captura o arrastar', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              height: 300,
              child: ListView.builder(
                controller: controller,
                scrollDirection: Axis.horizontal,
                itemCount: 8,
                itemBuilder: (_, i) => SizedBox(
                  width: 150,
                  child: PosterCard(
                    item: MediaItem(
                      title: 'Série do carrossel $i',
                      year: 2026,
                      endpointType: 'tv',
                      simklId: 1000 + i,
                    ),
                    adaptiveWidth: 150,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(controller.offset, 0);

    // Segurar e soltar sem arrastar: cancela, nada aplicado
    // e o carrossel não andou.
    final cancel = await tester.startGesture(
      tester.getCenter(find.byType(PosterCard).first),
    );
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.byKey(const ValueKey('radial-status-menu')), findsOneWidget);
    await cancel.up();
    await tester.pump();
    expect(find.byKey(const ValueKey('radial-status-menu')), findsNothing);
    expect(find.textContaining('Marcado como'), findsNothing);
    expect(controller.offset, 0);

    // Segurar de novo e arrastar pro lado: quem recebe o
    // movimento é o radial; o carrossel fica parado.
    final drag = await tester.startGesture(
      tester.getCenter(find.byType(PosterCard).first),
    );
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.byKey(const ValueKey('radial-status-menu')), findsOneWidget);
    await drag.moveBy(const Offset(-140, 0));
    await tester.pump();
    expect(controller.offset, 0, reason: 'carrossel não arrasta junto');
    await drag.moveBy(const Offset(0, -140));
    await tester.pump();
    expect(controller.offset, 0, reason: 'carrossel segue parado');
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('radial-status-menu')), findsNothing);
    expect(controller.offset, 0);
    expect(tester.takeException(), isNull);
  });

  // Selo de status compartilhado (Leandro, 26/12/2026): o
  // mesmo LibraryStatusBadge do card comum vai nos cards de
  // Relacionados/Recomendados/Similares do Detalhe.
  testWidgets('selo de status aparece e repinta ao trocar estado', (
    tester,
  ) async {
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

  // Botão de rastreio com ícone do status atual (Leandro,
  // 27/12/2026, print PC): Assistindo mostra play, não o
  // marcador genérico; fora da lista, marcador vazio.
  test('ícone do botão segue o status atual', () {
    expect(trackingStatusIcon(null), Icons.bookmark_border);
    expect(
      trackingStatusIcon('watching', selected: true),
      Icons.play_circle_fill,
    );
    expect(trackingStatusIcon('completed', selected: true), Icons.check_circle);
    expect(trackingStatusIcon('dropped', selected: true), Icons.cancel);
  });

  testWidgets('PC: botão só-ícone mostra o status, sem marcador', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.pc;
    // Status Assistindo semeado no Local: episódio marcado
    // sozinho não define o status do botão.
    SimklApi.clearCachesForTest();
    await api.setListStatus(_item, 'watching');
    tester.view.physicalSize = const Size(1280, 800);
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
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 350));
    }
    final button = find.byKey(const ValueKey('detail-pc-action-list'));
    expect(button, findsOneWidget);
    expect(
      find.descendant(
        of: button,
        matching: find.byIcon(Icons.play_circle_fill),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: button, matching: find.byIcon(Icons.bookmark)),
      findsNothing,
    );
  });
}
