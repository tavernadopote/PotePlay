// Redesenho Detalhe 0.2 (celular + PC; TV sem piorar):
// capa expandida blur/fade, top bar transparente, pôster
// centralizado, ações horizontais e rastreio preservado.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'visual_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPoteVisualFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUp(() => appSettings.alwaysShowSourceButtons = true);
  tearDown(() => appSettings.layout = LayoutMode.auto);

  const item = MediaItem(
    title: 'Série do Hero',
    year: 2026,
    endpointType: 'tv',
    simklId: 1,
    rating: 8.8,
    epCount: 12,
    overview: 'Sinopse preservada no redesenho.',
    trailers: [TrailerInfo(name: 'Trailer', youtubeId: 'abc')],
  );
  final episodes = [
    for (var i = 1; i <= 12; i++)
      EpisodeItem(number: i, season: 1, title: 'Episódio $i'),
  ];
  final watched = {for (var i = 1; i <= 7; i++) '1:$i'};

  for (final (w, h) in [(1920.0, 1080.0), (1280.0, 800.0), (400.0, 800.0)]) {
    testWidgets('detalhe redesenhado ${w.toInt()}', (tester) async {
      appSettings.layout = w < 600 ? LayoutMode.phone : LayoutMode.auto;
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: RepaintBoundary(
            key: const ValueKey('shot'),
            child: DetailPage(
              item: item,
              initialEpisodes: episodes,
              initialWatched: watched,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const ValueKey('detail-backdrop')), findsOneWidget);
      if (w >= 900) {
        // PC 3 colunas (24/12): outdoor cobre esquerda+
        // central com ~96% da altura (dobro dos ~48%
        // anteriores) e para nos episódios.
        final backdrop = tester.getRect(
          find.byKey(const ValueKey('detail-backdrop-image')),
        );
        final episodeColumn = (w * 0.28).clamp(340.0, 380.0);
        expect(backdrop.right, closeTo(w - episodeColumn - 1, 2));
        // Fundo sem empurrar conteúdo, formato ~16:9.
        expect(
          backdrop.height,
          closeTo((backdrop.width * 9 / 16).clamp(0.0, h * 0.96), 2),
        );
        expect(
          find.byKey(const ValueKey('detail-pc-three-columns')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('detail-pc-left-column')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('detail-pc-center-scroll')),
          findsOneWidget,
        );
        expect(find.text('Rastreamento'), findsNothing); // popup, sem card fixo
        expect(find.text('Próximo: T1:E8'), findsOneWidget);
      }
      expect(find.byTooltip('Voltar'), findsOneWidget);
      expect(find.byTooltip('Compartilhar'), findsOneWidget);
      // PC: bandeira da direita saiu (27/12/2026), status
      // mora abaixo do Assistir. Celular mantém na AppBar.
      expect(
        find.byTooltip('Salvar na minha lista'),
        w >= 900 ? findsNothing : findsOneWidget,
      );
      final poster = tester.getRect(
        find.byKey(const ValueKey('detail-poster')),
      );
      if (w >= 900) {
        // PC 3 colunas: pôster fixo à esquerda (232) com
        // ações sob ele, título na central, episódios à
        // direita.
        expect(poster.left, closeTo(24, 1));
        expect(poster.width, 232);
        // Voltar discreto (28/12/2026): só ícone embaixo
        // do perfil, centro alinhado com o da ilha e 8
        // abaixo da base dela, sem pílula de vidro, alvo
        // de 36 (régua da dock). Bloco esquerdo desceu
        // colado embaixo (pôster em 120). Sem AppBar no
        // PC, o clique chega.
        final back = tester.getRect(find.byKey(const ValueKey('detail-back')));
        final profileIsland = tester.getRect(
          find.byKey(const ValueKey('profile-nav-island')),
        );
        expect(back.size, const Size(36, 36));
        expect(back.center.dx, closeTo(profileIsland.center.dx, 1));
        expect(back.top, closeTo(profileIsland.bottom + 8, 1));
        expect(poster.top, closeTo(120, 1));
        expect(back.bottom, lessThanOrEqualTo(poster.top));
        // Compartilhar sozinho embaixo de Configurações,
        // centro alinhado com o da ilha, mesma linha do
        // voltar, sem bandeira.
        final share = tester.getRect(find.byTooltip('Compartilhar'));
        final settingsIsland = tester.getRect(
          find.byKey(const ValueKey('settings-nav-island')),
        );
        expect(share.center.dx, closeTo(settingsIsland.center.dx, 1));
        expect(share.top, closeTo(settingsIsland.bottom + 8, 1));
        expect(share.center.dy, closeTo(back.center.dy, 1));
        await tester.tap(find.byKey(const ValueKey('detail-back')));
        await tester.pump();
        expect(
          find.ancestor(
            of: find.byKey(const ValueKey('detail-back')),
            matching: find.byType(FakeGlassSurface),
          ),
          findsNothing,
        );
        final title = tester.getRect(find.text('Série do Hero'));
        final actions = tester.getRect(
          find.byKey(const ValueKey('detail-pc-action-play')),
        );
        expect(title.left, greaterThan(poster.right));
        // Bloco esquerdo desce inteiro e colado
        // (28/12/2026): topo da capa na mesma linha do
        // título, galeria embaixo da capa e botões/pill
        // descem junto, sem encolher o pôster.
        expect(poster.top, closeTo(title.top, 1));
        expect(actions.left, closeTo(poster.left, 2));
        final gallery = tester.getRect(
          find.byKey(const ValueKey('detail-gallery')),
        );
        expect(gallery.top, closeTo(poster.bottom + 12, 1));
        expect(actions.top, closeTo(gallery.bottom + 16, 1));
        expect(actions.bottom, lessThan(h));
        final nextPill = tester.getRect(
          find.byKey(const ValueKey('detail-next-pill')),
        );
        final leftActions = tester.getRect(
          find.byKey(const ValueKey('detail-pc-left-actions')),
        );
        expect(nextPill.top, closeTo(leftActions.bottom + 16, 1));
        expect(nextPill.bottom, lessThan(h));
        expect(find.byTooltip('Fontes'), findsOneWidget);
        // Trailer sem botão separado: item da galeria.
        expect(
          find.byKey(const ValueKey('detail-gallery-trailer')),
          findsOneWidget,
        );
        expect(find.byType(DetailEpisodeColumn), findsOneWidget);
      }
      if (w < 600) {
        expect(poster.center.dx, closeTo(w / 2, 1));
        // Celular (print Leandro, 25/12/2026): Fontes +
        // Assistindo somados ocupam exatamente a largura
        // do Continuar — mesma borda esquerda e direita.
        // Trailer mora na galeria, sem botão na fileira.
        final play = tester.getRect(
          find.byKey(const ValueKey('detail-action-play')),
        );
        final sources = tester.getRect(
          find.byKey(const ValueKey('detail-action-sources')),
        );
        expect(
          find.byKey(const ValueKey('detail-gallery-trailer')),
          findsOneWidget,
        );
        final list = tester.getRect(
          find.byKey(const ValueKey('detail-action-list')),
        );
        expect(sources.left, closeTo(play.left, 1));
        expect(list.right, closeTo(play.right, 1));
        expect(list.left - sources.right, closeTo(8, 1));
        expect(sources.top, closeTo(list.top, 1));
        expect(sources.height, closeTo(list.height, 1));
        // Ilha do celular só com ícones (nome na legenda e na
        // semântica), igual ao Shell.
        expect(find.byKey(const ValueKey('phone-nav-island')), findsOneWidget);
      }
      expect(find.text('Continuar'), findsOneWidget);
      if (w < 900) {
        for (final label in ['Fontes', 'Adicionar']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
      }
      // Rastreio virou popup pelo botão de status: nada de
      // Disponível/Salva/stepper/nota fixos no Detalhe.
      expect(find.text('Disponível em:'), findsNothing);
      // PC: status é ícone com legenda sob o pôster, sem
      // seta do botão dividido; celular mantém a seta.
      expect(
        find.byIcon(Icons.arrow_drop_down),
        w >= 900 ? findsNothing : findsOneWidget,
      );
      expect(find.byKey(const ValueKey('detail-rating-star')), findsNothing);
      expect(find.textContaining('Sinopse preservada'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectPoteGolden(
        find.byKey(const ValueKey('shot')),
        'detalhe-redesenho-${w.toInt()}.png',
      );
      // Drena o timer de ritmo do Simkl (pace ~350ms).
      await tester.pump(const Duration(milliseconds: 500));
    });
  }
}
