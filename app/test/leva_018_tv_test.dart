// 0.1.8 (teste do Leandro na TCL, 22/12/2026): seleção de
// usuário inicial com botão voltar indevido e foco duplicado
// nos cards; player fechando o app ao abrir episódio
// (zero-copy mediacodec na TV fraca, repetido em outro
// episódio); navegação da barra de baixo congelando em
// episódio anterior/próximo, sem alcançar Fontes/Áudio/
// Legendas e caindo nos números do tempo.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  test('TV fraca: hwdec nunca zero-copy, em nenhuma configuração', () {
    for (final mode in [DecoderMode.gpuSafe, DecoderMode.gpuAuto]) {
      expect(
        playerHwdecValue(mode, android: true, weakTv: true),
        'mediacodec-copy',
      );
    }
    expect(
      playerHwdecValue(DecoderMode.cpu, android: true, weakTv: true),
      'no',
    );
    // Android forte mantém o zero-copy com reserva.
    expect(
      playerHwdecValue(DecoderMode.gpuSafe, android: true),
      'mediacodec,mediacodec-copy',
    );
  });

  testWidgets('seleção inicial: sem voltar; card focado, um overlay só', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final oldProfiles = profileStore.profiles;
    final oldActive = profileStore.activeId;
    addTearDown(() {
      profileStore.profiles = oldProfiles;
      profileStore.activeId = oldActive;
    });
    profileStore.profiles = const [
      Profile(id: 'um', name: 'Um', emoji: '🦊'),
      Profile(id: 'dois', name: 'Dois', emoji: '🐼'),
    ];
    profileStore.activeId = 'um';
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const TvGlobalFocusRing(child: ProfilesPage(initial: true)),
      ),
    );
    await tester.pump();
    // Início: nenhum botão voltar no canto.
    expect(find.byType(AppBar), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);

    Focus.of(tester.element(find.text('🦊'))).requestFocus();
    await tester.pump();
    await tester.pump();
    // Um overlay só (o da moldura do card); o global não
    // duplica e não há borda de foco no card focado.
    final overlays = find
        .byType(CustomPaint)
        .evaluate()
        .where(
          (e) =>
              (e.widget as CustomPaint).foregroundPainter
                  is TvFocusOverlayPainter,
        )
        .length;
    expect(overlays, 1);
    final card = tester.widget<Card>(
      find.ancestor(of: find.text('🦊'), matching: find.byType(Card)).first,
    );
    final shape = card.shape! as RoundedRectangleBorder;
    expect(shape.side, BorderSide.none);
    // Lados andam só entre usuários.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(Focus.of(tester.element(find.text('🐼'))).hasFocus, isTrue);
  });
}
