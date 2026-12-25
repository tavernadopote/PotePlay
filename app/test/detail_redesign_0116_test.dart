// Redesenho Detalhe 0.2 (celular + PC; TV sem piorar):
// capa expandida blur/fade, top bar transparente, pôster
// centralizado, ações horizontais e rastreio preservado.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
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
      expect(find.byTooltip('Salvar na minha lista'), findsOneWidget);
      final poster = tester.getRect(
        find.byKey(const ValueKey('detail-poster')),
      );
      if (w >= 900) {
        // PC 3 colunas: pôster fixo à esquerda (232) com
        // ações sob ele, título na central, episódios à
        // direita.
        expect(poster.left, closeTo(24, 1));
        expect(poster.width, 232);
        final title = tester.getRect(find.text('Série do Hero'));
        final actions = tester.getRect(
          find.byKey(const ValueKey('detail-pc-action-play')),
        );
        expect(title.left, greaterThan(poster.right));
        expect(actions.left, closeTo(poster.left, 2));
        expect(actions.top, greaterThan(poster.bottom));
        expect(actions.bottom, lessThan(h));
        expect(find.byTooltip('Fontes'), findsOneWidget);
        expect(find.byTooltip('Trailer'), findsOneWidget);
        expect(find.byType(DetailEpisodeColumn), findsOneWidget);
      }
      if (w < 600) {
        expect(poster.center.dx, closeTo(w / 2, 1));
        for (final label in ['Início', 'Explorar', 'Minha Lista', 'Perfil']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
      }
      expect(find.text('Continuar'), findsOneWidget);
      if (w < 900) {
        for (final label in ['Fontes', 'Trailer', 'Na minha lista']) {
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
