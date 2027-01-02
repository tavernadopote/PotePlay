// Detalhe TV + foco perceptível (Leandro, 24/12/2026):
// capa à esquerda, descrição à direita, Continuar/Fontes
// e card de rastreio na mesma linha; trailer mora na
// galeria embaixo da capa e ↓ passa por ela antes dos
// episódios; temporada única não é parada de foco;
// voltar do player com HUD visível só esconde a interface.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

const _item = MediaItem(
  title: 'Série de Teste',
  year: 2026,
  endpointType: 'tv',
  rating: 8.5,
  epCount: 12,
  genres: ['Drama'],
  overview: 'Descrição da série ao lado da capa, na TV.',
  runtime: 45,
  status: 'airing',
  trailers: [TrailerInfo(name: 'Trailer', youtubeId: 'abc')],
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
    appSettings.layout = LayoutMode.tv;
  });
  tearDown(() => appSettings.layout = LayoutMode.auto);

  testWidgets('TV: capa esquerda, descrição direita, rastreio na linha', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: _item,
          initialEpisodes: _episodes,
          initialWatched: const {'1:1'},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final poster = tester.getRect(find.byKey(const ValueKey('detail-poster')));
    final overview = tester.getRect(find.textContaining('Descrição da série'));
    final actions = tester.getRect(
      find.byKey(const ValueKey('detail-tv-actions-tracking')),
    );
    final assistir = tester.getRect(find.text('Continuar'));
    // Descrição à direita da capa, não embaixo dela.
    expect(overview.left, greaterThan(poster.right));
    // Conceito Gemini sem card fixo: rastreio virou popup
    // pelo botão de status; base de pôster e botões na
    // mesma linha, título acima dos botões.
    final title = tester.getRect(find.text('Série de Teste'));
    expect(find.byKey(const ValueKey('detail-tracking-card')), findsNothing);
    expect(title.top, greaterThanOrEqualTo(poster.top));
    expect(title.bottom, lessThan(assistir.top));
    expect(actions.bottom, closeTo(poster.bottom, 1));
    // Episódios sobem: título/temporada e fileira na
    // primeira tela de 1080, sem rolar.
    final epTitle = tester.getRect(
      find.byKey(const ValueKey('detail-tv-episodes')),
    );
    final epRow = tester.getRect(
      find.byKey(const ValueKey('detail-tv-episode-row')),
    );
    expect(epTitle.top, greaterThan(poster.bottom));
    expect(epRow.top, lessThan(1080));
    expect(epRow.bottom, lessThanOrEqualTo(1080));
  });

  testWidgets('TV: ↓ das ações passa pela galeria e cai no episódio', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: _item,
          initialEpisodes: _episodes,
          initialWatched: const {'1:1'},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Foco inicial no Continuar (autofocus TV). Galeria
    // embaixo da capa é a primeira parada da descida;
    // o ↓ seguinte cai no episódio, sem temporada.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'detail-gallery-first',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final primary = FocusManager.instance.primaryFocus;
    expect(primary?.debugLabel, 'detail-first-episode');
  });

  testWidgets('TV: ações bolinha, focada expande com nome na linha', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: _item,
          initialEpisodes: _episodes,
          initialWatched: const {'1:1'},
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    Rect pill(String name) =>
        tester.getRect(find.byKey(ValueKey('detail-tv-action-$name')));
    double labelOpacity(String text) => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.text(text),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;

    // Foco inicial no Continuar: expandido com nome; as
    // outras são bolinhas de 36 só com ícone.
    expect(pill('play').width, greaterThanOrEqualTo(100));
    expect(labelOpacity('Continuar'), 1);
    for (final name in ['sources', 'list']) {
      expect(pill(name).width, 36, reason: name);
      expect(pill(name).height, 36, reason: name);
      expect(pill(name).top, pill('play').top, reason: name);
    }
    expect(labelOpacity('Fontes'), 0);
    // Trailer sem pílula: miniatura na galeria da capa.
    expect(
      find.byKey(const ValueKey('detail-gallery-trailer')),
      findsOneWidget,
    );
    // Nome sempre no Semantics, mesmo recolhido.
    expect(
      find.bySemanticsLabel('Ver fontes de Série de Teste'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('Adicionar à minha lista')),
      findsOneWidget,
    );

    // → Fontes expande e empurra; Continuar volta a bolinha.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(pill('sources').width, greaterThanOrEqualTo(100));
    expect(labelOpacity('Fontes'), 1);
    expect(pill('play').width, 36);
    expect(labelOpacity('Continuar'), 0);
    expect(pill('list').left, greaterThan(pill('sources').right));
    expect(pill('list').top, pill('sources').top);

    // → Assistindo: mesmo comportamento, sem quebra de
    // linha em nenhuma parada.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(pill('list').width, greaterThanOrEqualTo(100));
    expect(pill('sources').width, 36);
    for (final name in ['play', 'sources']) {
      expect(pill(name).top, pill('list').top, reason: name);
    }

    // ← volta expandindo Fontes de novo.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(pill('sources').width, greaterThanOrEqualTo(100));
    expect(pill('list').width, 36);
  });

  test('voltar do controle em camadas no player', () {
    final src = File('lib/player.dart').readAsStringSync();
    expect(src.contains('LogicalKeyboardKey.goBack'), isTrue);
    expect(src.contains('_hideControls();'), isTrue);
    // HUD visível esconde antes de sair da mídia; com a
    // pergunta de continuar aberta, voltar sai direto.
    // Decisão única playerBackAction consumida por
    // _consumeBackLayer (tecla e PopScope): esconder o HUD
    // é camada própria, sair só quando a ação é exit.
    final back = src.indexOf('bool _consumeBackLayer()');
    final hide = src.indexOf('_hideControls();', back);
    final pop = src.indexOf('maybePop', back);
    expect(back, greaterThan(0));
    expect(hide, greaterThan(back));
    expect(pop, greaterThan(hide));
    expect(src.contains('PlayerBackGuard'), isTrue);
    expect(src.contains('_resumePromptAt != null'), isTrue);
  });

  test('foco TV tem preenchimento + borda interna grossa', () {
    // Pintura mora no mural (design_system.dart), não mais no main.
    final mural = File('lib/settings/design_system.dart').readAsStringSync();
    expect(mural.contains('rrect.deflate(1)'), isTrue);
    expect(mural.contains('..strokeWidth = 2'), isTrue);
    final settings = File('lib/settings.dart').readAsStringSync();
    expect(settings.contains('PoteAlpha.focusTv'), isTrue);
  });
}
