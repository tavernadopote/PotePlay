// 0.1.8: foco duplicado na TV (teste do Leandro, 22/12/2026) —
// borda antiga + sobreposição clareada nos cards da Home, dois
// campos de seleção nos episódios (um redondo, um arredondado e
// maior que o card) e Continuar desalinhado no foco inicial.
// Regra: uma fonte só de foco por controle, overlay exato.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

int _overlayPaints(WidgetTester tester) => find
    .byType(CustomPaint)
    .evaluate()
    .where(
      (e) =>
          (e.widget as CustomPaint).foregroundPainter is TvFocusOverlayPainter,
    )
    .length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
  });
  tearDown(() {
    appSettings.layout = LayoutMode.auto;
    focusRingKeyboardNotifier.value = false;
  });

  testWidgets('card Home focado: só overlay exato, sem borda de foco', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: SizedBox(
              width: 180,
              child: PosterCard(
                item: const MediaItem(title: 'Filme', year: 2026),
                focusNode: node,
              ),
            ),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    await tester.pump();
    // Um overlay só (o do card); o global não duplica.
    expect(_overlayPaints(tester), 1);
    final containers = find
        .descendant(
          of: find.byType(PosterCard),
          matching: find.byType(AnimatedContainer),
        )
        .evaluate()
        .map((e) => (e.widget as AnimatedContainer).decoration)
        .whereType<BoxDecoration>();
    for (final d in containers) {
      final border = d.border as Border?;
      if (border != null) {
        expect(border.top.width, lessThan(3));
      }
    }
    final ink = tester.widget<InkWell>(
      find.descendant(
        of: find.byType(PosterCard),
        matching: find.byType(InkWell),
      ),
    );
    expect(ink.focusColor, Colors.transparent);
  });

  testWidgets('Continuar autofocus: sem overlay global desalinhado', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: FilledButton.icon(
              autofocus: true,
              onPressed: () {},
              icon: const Icon(Icons.play_arrow),
              label: const Text('Continuar T1:E4'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    // Botão do tema clareia pelo overlayColor dele, alinhado
    // por construção; nenhum retângulo global por cima.
    expect(_overlayPaints(tester), 0);
  });

  testWidgets('episódio TV focado: overlay exato no card, um só', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: DetailTvEpisodes(
              episodes: const [
                EpisodeItem(number: 1, season: 1, title: 'Piloto'),
                EpisodeItem(number: 2, season: 1, title: 'Segundo'),
              ],
              watched: const {},
              busy: const {},
              loggedIn: false,
              selectedSeason: null,
              onSeason: (_) {},
              autoPlay: true,
              onTapEpisode: (_, [_, _]) {},
              onMenuEpisode: (_, _, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final ep = find.byKey(const ValueKey('tv-episode-1:1'));
    (tester.widget(
      find.descendant(of: ep, matching: find.byType(Focus)).first,
    ) as Focus).focusNode!.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(_overlayPaints(tester), 0);
    // Container focado tem a largura do card com a escala de foco (288),
    // sem respiro que criava o campo maior/redondo ao redor.
    final focused = find
        .descendant(of: ep, matching: find.byType(AnimatedContainer))
        .evaluate()
        .map((e) => e.widget as AnimatedContainer)
        .where((c) {
          final d = c.decoration as BoxDecoration?;
          return d?.color != null && d!.color != Colors.transparent;
        });
    expect(focused, isNotEmpty);
    expect(tester.getSize(find.byWidget(focused.first)).width, closeTo(244, 2));
  });
}
