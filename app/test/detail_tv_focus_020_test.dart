// Detalhe TV + foco perceptível (Leandro, 24/12/2026):
// capa à esquerda, descrição à direita, Continuar/Fontes/
// Trailer e card de rastreio na mesma linha; ↓ uma vez cai
// nos episódios; temporada única não é parada de foco;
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

  testWidgets('TV: capa esquerda, descrição direita, rastreio na linha',
      (tester) async {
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
    final overview =
        tester.getRect(find.textContaining('Descrição da série'));
    final actions =
        tester.getRect(find.byKey(const ValueKey('detail-tv-actions-tracking')));
    final tracking =
        tester.getRect(find.byKey(const ValueKey('detail-tracking-card')));
    final assistir = tester.getRect(find.text('Continuar'));
    // Descrição à direita da capa, não embaixo dela.
    expect(overview.left, greaterThan(poster.right));
    // Rastreio na mesma linha das ações, à direita delas.
    expect(tracking.left, greaterThan(assistir.right));
    expect(tracking.top, lessThan(actions.bottom));
    expect(tracking.bottom, greaterThan(actions.top));
  });

  testWidgets('TV: ↓ das ações cai direto no episódio, sem temporada',
      (tester) async {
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

    // Foco inicial no Continuar (autofocus TV).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final primary = FocusManager.instance.primaryFocus;
    expect(primary?.debugLabel, 'detail-first-episode');
  });

  test('voltar do controle em camadas no player', () {
    final src = File('lib/player.dart').readAsStringSync();
    expect(src.contains('LogicalKeyboardKey.goBack'), isTrue);
    expect(src.contains('_hideControls();'), isTrue);
    // HUD visível esconde antes de sair da mídia.
    final back = src.lastIndexOf('LogicalKeyboardKey.goBack');
    final hide = src.indexOf('_hideControls();', back);
    final pop = src.indexOf('maybePop', back);
    expect(hide, greaterThan(back));
    expect(pop, greaterThan(hide));
  });

  test('foco TV tem preenchimento + borda interna grossa', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main.contains('rrect.deflate(2)'), isTrue);
    expect(main.contains('..strokeWidth = 4'), isTrue);
    final settings = File('lib/settings.dart').readAsStringSync();
    expect(settings.contains('PoteAlpha.focusTv'), isTrue);
  });
}
