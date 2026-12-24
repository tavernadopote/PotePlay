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
      expect(find.byTooltip('Voltar'), findsOneWidget);
      expect(find.byTooltip('Compartilhar'), findsOneWidget);
      expect(find.byTooltip('Salvar na minha lista'), findsOneWidget);
      final poster = tester.getRect(
        find.byKey(const ValueKey('detail-poster')),
      );
      if (w < 600) {
        expect(poster.center.dx, closeTo(w / 2, 1));
        for (final label in ['Início', 'Explorar', 'Minha Lista', 'Perfil']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
      }
      for (final label in [
        'Continuar',
        'Fontes',
        'Trailer',
        'Na minha lista',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Rastreio preservado: Disponível/Salva, dropdown de
      // status, stepper 7 de 12, avaliação e sinopse.
      expect(find.text('Disponível em:'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
      expect(find.text('Episódios:'), findsOneWidget);
      expect(find.text('de 12'), findsOneWidget);
      expect(find.byKey(const ValueKey('detail-rating-star')), findsOneWidget);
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
