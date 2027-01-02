// Histórico de assistidos (Leandro, 23/12/2026).
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('rótulo do episódio/filme no histórico', () {
    const item = MediaItem(title: 'Anime', endpointType: 'anime');
    expect(
      WatchHistoryEntry(
        item: item,
        episodeKey: '1:4',
        at: DateTime(2026),
      ).episodeLabel,
      'Temporada 1 · Episódio 4',
    );
    expect(
      WatchHistoryEntry(
        item: item,
        episodeKey: 'filme',
        at: DateTime(2026),
      ).episodeLabel,
      'Filme',
    );
  });

  test('histórico local persiste na entrada da biblioteca', () {
    final entry = LocalLibraryEntry(
      item: const MediaItem(title: 'Anime', endpointType: 'anime'),
      updatedAt: DateTime(2026, 12, 23),
      lastWatchedAt: DateTime(2026, 12, 23, 10),
      history: [('1:4', DateTime(2026, 12, 23, 10))],
    );
    final back = LocalLibraryEntry.fromJson(entry.toJson())!;
    expect(back.history.single.$1, '1:4');
    expect(back.lastWatchedAt, DateTime(2026, 12, 23, 10));
  });

  test('agrupa por mídia mantendo ordem recente (27/12/2026)', () {
    const serie = MediaItem(title: 'Série', endpointType: 'tv', simklId: 1);
    const filme = MediaItem(title: 'Filme', endpointType: 'movies', simklId: 2);
    final groups = groupWatchHistory([
      WatchHistoryEntry(
        item: serie,
        episodeKey: '1:3',
        at: DateTime(2026, 12, 27, 12),
      ),
      WatchHistoryEntry(
        item: filme,
        episodeKey: 'filme',
        at: DateTime(2026, 12, 27, 11),
      ),
      WatchHistoryEntry(
        item: serie,
        episodeKey: '1:2',
        at: DateTime(2026, 12, 27, 10),
      ),
      WatchHistoryEntry(
        item: serie,
        episodeKey: '1:1',
        at: DateTime(2026, 12, 27, 9),
      ),
    ]);
    expect(groups.length, 2);
    expect(groups.first.item.title, 'Série');
    expect(groups.first.entries.map((e) => e.episodeKey), [
      '1:3',
      '1:2',
      '1:1',
    ]);
    expect(groups.last.entries.single.episodeKey, 'filme');
  });

  test('lançamentos recentes: 30 dias, já saiu, sem repetir', () {
    final now = DateTime(2026, 12, 27, 18);
    MediaItem item(int id, DateTime at, [String? ep]) => MediaItem(
      title: 'T$id',
      endpointType: 'anime',
      simklId: id,
      airDate: at,
      episodeLabel: ep,
    );
    final out = SimklApi.filterRecentReleases([
      item(1, DateTime(2026, 12, 26), 'Ep. 3'),
      item(1, DateTime(2026, 12, 26), 'Ep. 3'),
      item(2, DateTime(2026, 12, 28), 'Ep. 1'),
      item(3, DateTime(2026, 11, 20), 'Ep. 9'),
      item(4, DateTime(2026, 12, 27, 10), 'Ep. 5'),
    ], now);
    expect(out.map((e) => e.simklId), [4, 1]);
  });

  test('Atividade é aba visível própria (27/12/2026)', () {
    expect(AppTab.historico.label, 'Atividade');
    expect(AppTab.historico.shellIndex, 5);
    expect(sanitizeVisibleTabs(const ['historico']), {AppTab.historico});
    expect(sanitizeVisibleTabs(const []), contains(AppTab.historico));
  });

  testWidgets('card de dois quadradinhos; grupo expande episódios com '
      'separadores (27/12/2026)', (tester) async {
    const serie = MediaItem(
      title: 'Cyberpunk: Edgerunners',
      endpointType: 'anime',
      simklId: 7,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HistoryPage(
          initialEntries: [
            WatchHistoryEntry(
              item: serie,
              episodeKey: '1:3',
              at: DateTime(2026, 12, 27, 20, 12),
            ),
            WatchHistoryEntry(
              item: serie,
              episodeKey: '1:2',
              at: DateTime(2026, 12, 27, 19, 40),
            ),
            WatchHistoryEntry(
              item: serie,
              episodeKey: '1:1',
              at: DateTime(2026, 12, 27, 19, 5),
            ),
          ],
          initialRecent: const [],
        ),
      ),
    );
    await tester.pump();

    // Pôster 72×108: card de ~132 de altura (dois
    // quadradinhos do histórico antigo), não o card
    // grande da Minha Lista.
    final poster = find.byKey(
      const ValueKey('activity-poster-anime-7-Cyberpunk: Edgerunners'),
    );
    expect(tester.getSize(poster), const Size(72, 108));
    expect(find.text('Cyberpunk: Edgerunners'), findsOneWidget);
    expect(
      find.text(
        'Último: Temporada 1 · Episódio 3 · 27/12/2026 20:12 · 3 registros',
      ),
      findsOneWidget,
    );
    // Cabeçalho do dia organiza a lista.
    expect(find.text('27/12/2026'), findsOneWidget);

    // Recolhido: episódios não aparecem (o último mora no
    // subtítulo do grupo, não como linha própria).
    expect(find.text('Temporada 1 · Episódio 3'), findsNothing);
    expect(find.text('Temporada 1 · Episódio 2'), findsNothing);
    expect(find.byType(Divider), findsNothing);

    await tester.tap(find.text('Ver os 3 episódios'));
    await tester.pump();

    // Título em cima; abaixo, cada episódio com sua data,
    // um separador entre cada par.
    for (final (label, at) in [
      ('Temporada 1 · Episódio 3', '27/12/2026 20:12'),
      ('Temporada 1 · Episódio 2', '27/12/2026 19:40'),
      ('Temporada 1 · Episódio 1', '27/12/2026 19:05'),
    ]) {
      expect(find.text(label), findsOneWidget);
      expect(find.text(at), findsWidgets);
    }
    expect(find.byType(Divider), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('Temporada 1 · Episódio 3')).dy,
      greaterThan(tester.getBottomLeft(find.text('Cyberpunk: Edgerunners')).dy),
    );

    // Recolher volta à linha única.
    await tester.tap(find.text('Esconder episódios'));
    await tester.pump();
    expect(find.text('Temporada 1 · Episódio 2'), findsNothing);
  });

  testWidgets('embutida, título e chips descem pelo inset da dock '
      'flutuante (27/12/2026)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(padding: const EdgeInsets.only(top: 52)),
          child: child!,
        ),
        home: const HistoryPage(
          embedded: true,
          initialEntries: [],
          initialRecent: [],
        ),
      ),
    );
    await tester.pump();

    // Título fora da faixa da dock/perfil (52) e chips
    // abaixo dele, nenhum sob a ilha.
    expect(tester.getTopLeft(find.text('Atividade')).dy, greaterThan(52));
    expect(
      tester.getTopLeft(find.text('Histórico')).dy,
      greaterThan(tester.getBottomLeft(find.text('Atividade')).dy),
    );
  });

  testWidgets('TV: uma parada por card, OK expande, segurar exclui, '
      'moldura exata no painel (27/12/2026)', (tester) async {
    appSettings.layout = LayoutMode.tv;
    addTearDown(() => appSettings.layout = LayoutMode.auto);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const serie = MediaItem(title: 'Série A', endpointType: 'tv', simklId: 1);
    const filme = MediaItem(
      title: 'Filme B',
      endpointType: 'movies',
      simklId: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HistoryPage(
          initialEntries: [
            WatchHistoryEntry(
              item: serie,
              episodeKey: '1:2',
              at: DateTime(2026, 12, 27, 20),
            ),
            WatchHistoryEntry(
              item: serie,
              episodeKey: '1:1',
              at: DateTime(2026, 12, 27, 19),
            ),
            WatchHistoryEntry(
              item: filme,
              episodeKey: 'filme',
              at: DateTime(2026, 12, 27, 18),
            ),
          ],
          initialRecent: const [],
        ),
      ),
    );
    await tester.pump();

    Key? focusedCardKey() {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx == null) return null;
      Key? found;
      ctx.visitAncestorElements((e) {
        if (e.widget is InkWell && e.widget.key is ValueKey<String>) {
          found = e.widget.key;
          return false;
        }
        return true;
      });
      return found;
    }

    // Tab até o primeiro card: lixeira e "Ver os episódios"
    // não são paradas no caminho.
    for (var i = 0; i < 12 && focusedCardKey() == null; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focusedCardKey(), const ValueKey('history-group-tv|1'));

    // Moldura no retângulo/raio exatos do painel, sem escala
    // e sem o respiro de baixo dentro dela.
    final frame = find.ancestor(
      of: find.byKey(const ValueKey('history-group-tv|1')),
      matching: find.byType(TvFocusFrame),
    );
    final panel = find.descendant(
      of: find.byKey(const ValueKey('history-group-tv|1')),
      matching: find.byType(PotePanel),
    );
    expect(tester.getRect(frame), tester.getRect(panel));
    final frameWidget = tester.widget<TvFocusFrame>(frame);
    expect(frameWidget.exactRadius, appSettings.geometry.radii.panel);
    expect(frameWidget.scaleOnFocus, isFalse);

    // Descer vai direto pro próximo card.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focusedCardKey(), const ValueKey('history-group-movies|2'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(focusedCardKey(), const ValueKey('history-group-tv|1'));

    // OK expande; OK de novo recolhe.
    expect(find.text('Temporada 1 · Episódio 2'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('Temporada 1 · Episódio 2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('Temporada 1 · Episódio 2'), findsNothing);

    // Segurar abre Abrir/Excluir; excluir pede confirmação.
    await tester.longPress(find.byKey(const ValueKey('history-group-tv|1')));
    await tester.pumpAndSettle();
    expect(find.text('Abrir mídia'), findsOneWidget);
    expect(find.text('Excluir do histórico'), findsOneWidget);
    await tester.tap(find.text('Excluir do histórico'));
    await tester.pumpAndSettle();
    expect(find.text('Apagar do histórico?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Apagar do histórico?'), findsNothing);
  });
}
