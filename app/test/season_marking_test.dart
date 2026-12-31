// Marcar temporada inteira: menu de contexto no chip de
// temporada (marcar, desmarcar, esta e as anteriores) e
// linhas de temporada no popup de rastreio respeitando o
// rascunho que só aplica ao fechar.
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Sem simklId: o Detalhe não busca episódios na rede e
// usa os semeados (com simklId a busca falharia no teste e
// a seção de episódios viraria aviso de erro).
const _item = MediaItem(
  title: 'Série das Temporadas',
  year: 2026,
  endpointType: 'tv',
  ids: {'tmdb': '654'},
  epCount: 5,
  overview: 'Sinopse da série das temporadas.',
  runtime: 45,
);

// T1: 2 exibidos. T2: 2 exibidos + 1 ainda não saiu.
final _episodes = <EpisodeItem>[
  const EpisodeItem(number: 1, season: 1, title: 'T1E1', runtime: 45),
  const EpisodeItem(number: 2, season: 1, title: 'T1E2', runtime: 45),
  const EpisodeItem(number: 1, season: 2, title: 'T2E1', runtime: 45),
  const EpisodeItem(number: 2, season: 2, title: 'T2E2', runtime: 45),
  const EpisodeItem(
    number: 3,
    season: 2,
    title: 'T2E3',
    runtime: 45,
    aired: false,
  ),
  const EpisodeItem(number: 1, season: 0, title: 'Especial', isSpecial: true),
];

Future<void> _seedLocal(Set<String> watched, String status) async {
  SimklApi.clearCachesForTest();
  SharedPreferences.setMockInitialValues({});
  final eps = _episodes.where((e) => watched.contains(e.key)).toList();
  if (eps.isNotEmpty) await api.setEpisodesWatched(_item, eps, true);
  await api.setListStatus(_item, status);
}

Future<void> _pumpDetail(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appSettings.theme(Brightness.dark),
      home: DetailPage(item: _item, initialEpisodes: _episodes),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _longPressSeasonChip(WidgetTester tester, String season) async {
  final chip = find.byKey(ValueKey('season-chip-$season'));
  await tester.ensureVisible(chip);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.longPress(chip);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    appSettings.alwaysShowSourceButtons = true;
    appSettings.layout = LayoutMode.phone;
  });
  tearDown(() => appSettings.layout = LayoutMode.auto);

  group('helpers de temporada', () {
    test('marcar só alcança exibido não marcado da temporada', () {
      final changes = seasonMarkChanges(
        _episodes,
        'Temporada 2',
        SeasonMarkAction.mark,
        {'1:1', '2:1'},
      );
      expect(changes.map((e) => e.key), ['2:2']);
    });

    test('esta e anteriores soma temporadas anteriores, sem especiais', () {
      final changes = seasonMarkChanges(
        _episodes,
        'Temporada 2',
        SeasonMarkAction.markWithPrevious,
        {'1:1'},
      );
      expect(changes.map((e) => e.key), ['1:2', '2:1', '2:2']);
    });

    test('desmarcar só alcança marcado da temporada', () {
      final changes = seasonMarkChanges(
        _episodes,
        'Temporada 1',
        SeasonMarkAction.unmark,
        {'1:1', '2:1', '0:1'},
      );
      expect(changes.map((e) => e.key), ['1:1']);
    });

    test('rascunho: marcar temporada não inventa nem apaga fora dela', () {
      final draft = trackingDraftAfterSeasonMark(
        _episodes,
        'Temporada 2',
        SeasonMarkAction.mark,
        {'0:1'},
      );
      expect(draft, {'0:1', '2:1', '2:2'});
      final undone = trackingDraftAfterSeasonMark(
        _episodes,
        'Temporada 2',
        SeasonMarkAction.unmark,
        draft,
      );
      expect(undone, {'0:1'});
    });

    test(
      'contador sobre conjunto não contíguo não reescreve os primeiros N',
      () {
        final regular = _episodes.where((e) => !e.isSpecial).toList();
        expect(trackingDraftAfterCountStep(regular, {'2:1', '2:2'}, 1), {
          '1:1',
          '2:1',
          '2:2',
        });
        expect(trackingDraftAfterCountStep(regular, {'2:1', '2:2'}, -1), {
          '2:1',
        });
      },
    );
  });

  testWidgets('celular: menu do chip marca só a temporada escolhida', (
    tester,
  ) async {
    await _seedLocal({'1:1'}, 'watching');
    await _pumpDetail(tester);

    await _longPressSeasonChip(tester, 'Temporada 2');
    expect(find.text('Marcar Temporada 2 como assistida'), findsOneWidget);
    expect(
      find.text('Marcar Temporada 2 e as anteriores como assistidas'),
      findsOneWidget,
    );
    expect(find.text('Desmarcar Temporada 2'), findsOneWidget);

    await tester.tap(find.text('Marcar Temporada 2 como assistida'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    final state = await api.watchState(_item);
    // 1:2 continua sem marcar e o 2:3 (não saiu) também.
    expect(state.watchedEpisodes, {'1:1', '2:1', '2:2'});
    expect(state.list, 'watching');
    expect(
      find.textContaining('Temporada 2 marcada como assistida'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('celular: desmarcar temporada de Assistido volta a Assistindo; '
      'esta e anteriores conclui de novo', (tester) async {
    await _seedLocal({'1:1', '1:2', '2:1', '2:2'}, 'completed');
    await _pumpDetail(tester);

    await _longPressSeasonChip(tester, 'Temporada 2');
    await tester.tap(find.text('Desmarcar Temporada 2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    var state = await api.watchState(_item);
    expect(state.watchedEpisodes, {'1:1', '1:2'});
    expect(state.list, 'watching');

    await _longPressSeasonChip(tester, 'Temporada 2');
    await tester.tap(
      find.text('Marcar Temporada 2 e as anteriores como assistidas'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    state = await api.watchState(_item);
    expect(state.watchedEpisodes, {'1:1', '1:2', '2:1', '2:2'});
    // Tudo que já saiu marcado vira Assistido, mesmo com o
    // episódio futuro ainda por sair.
    expect(state.list, 'completed');
    expect(tester.takeException(), isNull);
  });

  testWidgets('popup: temporada mexe só no rascunho e aplica ao fechar', (
    tester,
  ) async {
    await _seedLocal({'1:1'}, 'watching');
    await _pumpDetail(tester);

    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('detail-tracking-popup')), findsOneWidget);
    expect(find.text('Temporadas'), findsOneWidget);
    expect(find.text('Temporada 1 · 1 de 2'), findsOneWidget);
    expect(find.text('Temporada 2 · 0 de 2'), findsOneWidget);

    // Marcar a Temporada 2 inteira e desmarcar a 1, tudo no
    // rascunho: contagem reflete, Local ainda não.
    final markT2 = find.byKey(
      const ValueKey('tracking-season-mark-Temporada 2'),
    );
    await tester.ensureVisible(markT2);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(markT2);
    await tester.pump();
    expect(find.text('Temporada 2 · 2 de 2'), findsOneWidget);
    expect(find.textContaining('3 de 5'), findsWidgets);

    final unmarkT1 = find.byKey(
      const ValueKey('tracking-season-unmark-Temporada 1'),
    );
    await tester.ensureVisible(unmarkT1);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(unmarkT1);
    await tester.pump();
    expect(find.text('Temporada 1 · 0 de 2'), findsOneWidget);
    expect(find.textContaining('2 de 5'), findsWidgets);
    expect((await api.watchState(_item)).watchedEpisodes, {'1:1'});

    // Fechar aplica uma vez só, preservando a marca não
    // contígua (só a Temporada 2, sem virar "primeiros 2").
    await tester.ensureVisible(find.byTooltip('Fechar e aplicar'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Fechar e aplicar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    final state = await api.watchState(_item);
    expect(state.watchedEpisodes, {'2:1', '2:2'});
    expect(state.list, 'watching');
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV: chip único é focável e tecla de opções abre o menu', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.tv;
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    String? menuSeason;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: DetailTvEpisodes(
            episodes: _episodes.take(2).toList(),
            watched: const {},
            busy: const {},
            loggedIn: true,
            selectedSeason: null,
            onSeason: (_) {},
            onSeasonMenu: (season, point, anchor) => menuSeason = season,
            autoPlay: true,
            onTapEpisode: (_, [point, anchor]) {},
            onMenuEpisode: (_, point, anchor) {},
          ),
        ),
      ),
    );
    await tester.pump();
    final chip = find.byKey(const ValueKey('detail-tv-season-Temporada 1'));
    expect(chip, findsOneWidget);
    // Travessia por teclado/controle pousa no chip (primeira
    // parada) mesmo com temporada única.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pump();
    expect(menuSeason, 'Temporada 1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('PC: botão direito no chip da coluna abre o menu', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.pc;
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    String? menuSeason;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 380,
            child: DetailEpisodeColumn(
              episodes: _episodes,
              watched: const {},
              busy: const {},
              loggedIn: true,
              onTapEpisode: (_, [point, anchor]) {},
              onToggleEpisode: (_) {},
              onSeasonMenu: (season, point, anchor) => menuSeason = season,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final chip = find.byKey(const ValueKey('detail-pc-season-Temporada 2'));
    expect(chip, findsOneWidget);
    await tester.tap(chip, buttons: kSecondaryButton);
    await tester.pump();
    expect(menuSeason, 'Temporada 2');
    expect(tester.takeException(), isNull);
  });
}
