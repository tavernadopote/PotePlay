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
      // Nota e episódios dentro do popup, como rascunho local:
      // aplica uma vez só ao fechar.
      expect(find.text('Sua nota'), findsOneWidget);
      expect(find.text('As alterações aplicam ao fechar.'), findsOneWidget);
      expect(find.textContaining('de 12'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Voltar/Esc fecha e devolve o foco pra tela.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const ValueKey('detail-tracking-popup')), findsNothing);
    });
  }
}
