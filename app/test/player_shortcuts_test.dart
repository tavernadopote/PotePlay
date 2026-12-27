// Atalhos/gestos do player (Leandro, 16/12/2026): dois
// cliques do mouse = tela cheia; toque duplo nos lados
// avança/volta 10s e no centro pausa; teclado completo no
// PC/celular, mas no modo TV as setas navegam nos controles.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('toque/clique duplo', () {
    test('mouse é sempre tela cheia', () {
      for (final x in [10.0, 500.0, 990.0]) {
        expect(
          doubleTapAction(kind: PointerDeviceKind.mouse, x: x, width: 1000),
          DoubleTapAction.fullscreen,
        );
      }
    });

    test('toque nos lados avança/volta, centro pausa', () {
      expect(
        doubleTapAction(kind: PointerDeviceKind.touch, x: 100, width: 1000),
        DoubleTapAction.seekBack,
      );
      expect(
        doubleTapAction(kind: PointerDeviceKind.touch, x: 900, width: 1000),
        DoubleTapAction.seekForward,
      );
      expect(
        doubleTapAction(kind: PointerDeviceKind.touch, x: 500, width: 1000),
        DoubleTapAction.playPause,
      );
    });
  });

  group('teclado', () {
    test('atalhos principais', () {
      PlayerShortcut? s(LogicalKeyboardKey k) =>
          playerShortcutFor(k, tvLayout: false);
      expect(s(LogicalKeyboardKey.space), PlayerShortcut.playPause);
      expect(s(LogicalKeyboardKey.keyK), PlayerShortcut.playPause);
      expect(s(LogicalKeyboardKey.keyF), PlayerShortcut.fullscreen);
      expect(s(LogicalKeyboardKey.keyM), PlayerShortcut.mute);
      expect(s(LogicalKeyboardKey.keyN), PlayerShortcut.nextEpisode);
      expect(s(LogicalKeyboardKey.keyE), PlayerShortcut.episodesPanel);
      expect(s(LogicalKeyboardKey.keyG), PlayerShortcut.channelsPanel);
      expect(s(LogicalKeyboardKey.keyS), PlayerShortcut.sourcesPanel);
      expect(s(LogicalKeyboardKey.keyJ), PlayerShortcut.seekBack10);
      expect(s(LogicalKeyboardKey.keyL), PlayerShortcut.seekForward10);
      expect(
        s(LogicalKeyboardKey.escape),
        PlayerShortcut.exitFullscreenOrPanel,
      );
      expect(
        s(LogicalKeyboardKey.mediaTrackNext),
        PlayerShortcut.nextEpisode,
      );
    });

    test('setas buscam/volume fora da TV, navegam na TV', () {
      expect(
        playerShortcutFor(LogicalKeyboardKey.arrowLeft, tvLayout: false),
        PlayerShortcut.seekBack5,
      );
      expect(
        playerShortcutFor(LogicalKeyboardKey.arrowUp, tvLayout: false),
        PlayerShortcut.volumeUp,
      );
      expect(
        playerShortcutFor(LogicalKeyboardKey.arrowLeft, tvLayout: true),
        isNull,
      );
      expect(
        playerShortcutFor(LogicalKeyboardKey.arrowDown, tvLayout: true),
        isNull,
      );
      // Teclas de mídia seguem valendo na TV.
      expect(
        playerShortcutFor(LogicalKeyboardKey.mediaPlayPause, tvLayout: true),
        PlayerShortcut.playPause,
      );
    });
  });

  group('próximo episódio', () {
    final eps = [
      const EpisodeItem(number: 1, season: 1),
      const EpisodeItem(number: 2, season: 1),
      const EpisodeItem(number: 1, season: 2),
    ];

    test('seguinte na ordem, inclusive virando temporada', () {
      expect(nextEpisodeAfter(eps, eps[0])?.key, '1:2');
      expect(nextEpisodeAfter(eps, eps[1])?.key, '2:1');
      expect(nextEpisodeAfter(eps, eps[2]), isNull);
      expect(nextEpisodeAfter(eps, null), isNull);
      expect(nextEpisodeAfter(const [], eps[0]), isNull);
    });
  });

  group('atalho por contexto (HUD/painel/diálogo)', () {
    bool allowed(
      PlayerShortcut shortcut,
      LogicalKeyboardKey key, {
      bool controlsVisible = true,
      bool panelOpen = false,
      bool blocked = false,
      bool editingText = false,
      bool playerNodeFocused = true,
    }) => playerShortcutAllowedInContext(
      shortcut: shortcut,
      key: key,
      controlsVisible: controlsVisible,
      panelOpen: panelOpen,
      blocked: blocked,
      editingText: editingText,
      playerNodeFocused: playerNodeFocused,
    );

    test('duplo clique com painel/pergunta/erro não vira tela cheia', () {
      expect(
        doubleTapAction(
          kind: PointerDeviceKind.mouse,
          x: 500,
          width: 1000,
          overlayOpen: true,
        ),
        DoubleTapAction.ignore,
      );
      expect(
        doubleTapAction(
          kind: PointerDeviceKind.touch,
          x: 100,
          width: 1000,
          overlayOpen: true,
        ),
        DoubleTapAction.ignore,
      );
    });

    test('PC: setas buscam/volume com HUD aberto ou fechado', () {
      for (final visible in [true, false]) {
        expect(
          directionalShortcutAllowed(
            controlsVisible: visible,
            tvLayout: false,
          ),
          isTrue,
        );
        expect(
          allowed(
            PlayerShortcut.seekForward5,
            LogicalKeyboardKey.arrowRight,
            controlsVisible: visible,
          ),
          isTrue,
        );
        expect(
          allowed(
            PlayerShortcut.volumeUp,
            LogicalKeyboardKey.arrowUp,
            controlsVisible: visible,
          ),
          isTrue,
        );
      }
      // TV: HUD visível, seta é navegação de foco.
      expect(
        directionalShortcutAllowed(controlsVisible: true, tvLayout: true),
        isFalse,
      );
      expect(
        directionalShortcutAllowed(controlsVisible: false, tvLayout: true),
        isTrue,
      );
    });

    test('painel aberto: só Esc e alternar painel', () {
      expect(
        allowed(
          PlayerShortcut.playPause,
          LogicalKeyboardKey.space,
          panelOpen: true,
        ),
        isFalse,
      );
      expect(
        allowed(
          PlayerShortcut.seekForward5,
          LogicalKeyboardKey.arrowRight,
          panelOpen: true,
        ),
        isFalse,
      );
      expect(
        allowed(
          PlayerShortcut.fullscreen,
          LogicalKeyboardKey.keyF,
          panelOpen: true,
        ),
        isFalse,
      );
      expect(
        allowed(
          PlayerShortcut.sourcesPanel,
          LogicalKeyboardKey.keyS,
          panelOpen: true,
        ),
        isTrue,
      );
      expect(
        allowed(
          PlayerShortcut.exitFullscreenOrPanel,
          LogicalKeyboardKey.escape,
          panelOpen: true,
        ),
        isTrue,
      );
    });

    test('pergunta/erro e campo de texto bloqueiam atalho atrás', () {
      expect(
        allowed(
          PlayerShortcut.playPause,
          LogicalKeyboardKey.space,
          blocked: true,
        ),
        isFalse,
      );
      expect(
        allowed(
          PlayerShortcut.sourcesPanel,
          LogicalKeyboardKey.keyS,
          editingText: true,
        ),
        isFalse,
      );
      expect(
        allowed(
          PlayerShortcut.exitFullscreenOrPanel,
          LogicalKeyboardKey.escape,
          editingText: true,
        ),
        isTrue,
      );
    });

    test('espaço com botão focado ativa o botão, não pausa atrás', () {
      expect(
        allowed(
          PlayerShortcut.playPause,
          LogicalKeyboardKey.space,
          playerNodeFocused: false,
        ),
        isFalse,
      );
      expect(
        allowed(
          PlayerShortcut.playPause,
          LogicalKeyboardKey.space,
          playerNodeFocused: true,
        ),
        isTrue,
      );
      // K e tecla de mídia pausam em qualquer foco.
      expect(
        allowed(
          PlayerShortcut.playPause,
          LogicalKeyboardKey.keyK,
          playerNodeFocused: false,
        ),
        isTrue,
      );
    });

    test('Home/End com HUD visível são da timeline focada', () {
      expect(
        allowed(PlayerShortcut.seekStart, LogicalKeyboardKey.home),
        isFalse,
      );
      expect(
        allowed(
          PlayerShortcut.seekStart,
          LogicalKeyboardKey.home,
          controlsVisible: false,
        ),
        isTrue,
      );
    });
  });

  group('voltar em camadas na TV', () {
    PlayerBackAction a({
      bool tv = true,
      bool visible = true,
      bool panel = false,
      bool seek = false,
      bool prompt = false,
      bool reflex = false,
    }) => playerBackAction(
      tvLayout: tv,
      controlsVisible: visible,
      panelOpen: panel,
      pendingSeek: seek,
      resumePrompt: prompt,
      hudAutoHideReflex: reflex,
    );

    test('HUD visível oculta, oculto fecha', () {
      expect(a(), PlayerBackAction.hideControls);
      expect(a(visible: false), PlayerBackAction.exit);
    });

    test('painel e busca vêm antes do HUD; pergunta sai', () {
      expect(a(panel: true), PlayerBackAction.closePanel);
      expect(a(panel: true, seek: true), PlayerBackAction.cancelSeek);
      expect(a(prompt: true, panel: true), PlayerBackAction.exit);
    });

    test('fora da TV voltar sai, painel ainda fecha', () {
      expect(a(tv: false), PlayerBackAction.exit);
      expect(a(tv: false, panel: true), PlayerBackAction.closePanel);
    });

    test('reflexo pós-sumir automático absorve, não fecha', () {
      // HUD sumiu sozinho e o voltar veio no reflexo de
      // esconder: absorve. Sem reflexo (escondido pelo
      // próprio voltar ou janela vencida), sai.
      expect(
        a(visible: false, reflex: true),
        PlayerBackAction.absorbAutoHideReflex,
      );
      expect(a(visible: false), PlayerBackAction.exit);
      // Camadas de cima continuam vencendo o reflexo.
      expect(a(reflex: true), PlayerBackAction.hideControls);
      expect(
        a(visible: false, panel: true, reflex: true),
        PlayerBackAction.closePanel,
      );
      expect(
        a(visible: false, seek: true, reflex: true),
        PlayerBackAction.cancelSeek,
      );
      expect(
        a(visible: false, prompt: true, reflex: true),
        PlayerBackAction.exit,
      );
      // Fora da TV não há tolerância: voltar sai.
      expect(
        a(tv: false, visible: false, reflex: true),
        PlayerBackAction.exit,
      );
    });

    test('janela do reflexo é de 2s e limpar desarma', () {
      final reflex = HudAutoHideBackReflex();
      final t0 = DateTime(2026, 12, 26, 18, 56);
      expect(reflex.tolerates(t0), isFalse);
      reflex.armed(t0);
      expect(
        reflex.tolerates(t0.add(const Duration(milliseconds: 1900))),
        isTrue,
      );
      expect(
        reflex.tolerates(t0.add(const Duration(milliseconds: 2100))),
        isFalse,
      );
      reflex.armed(t0);
      reflex.clear();
      expect(reflex.tolerates(t0), isFalse);
    });

    test('entrega dupla do mesmo aperto é ignorada', () {
      final guard = PlayerBackGuard();
      final t0 = DateTime(2026, 12, 26, 13, 59);
      expect(guard.isDuplicate(t0), isFalse);
      guard.consumed(t0);
      // Tecla + sistema no mesmo aperto: duplicado.
      expect(
        guard.isDuplicate(t0.add(const Duration(milliseconds: 80))),
        isTrue,
      );
      // Entrega dupla atrasada da TV fraca ainda é o mesmo
      // aperto; segundo voltar depois da janela vale.
      expect(
        guard.isDuplicate(t0.add(const Duration(milliseconds: 600))),
        isTrue,
      );
      expect(
        guard.isDuplicate(t0.add(const Duration(milliseconds: 800))),
        isFalse,
      );
    });
  });

  group('tela cheia', () {
    test('canal nativo recebe o pedido', () async {
      final calls = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('poteplay/window'),
            (call) async {
              calls.add(call.arguments);
              return null;
            },
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding
            .instance
            .defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('poteplay/window'),
              null,
            ),
      );
      expect(await WindowFullscreen.set(true), isTrue);
      expect(await WindowFullscreen.set(false), isTrue);
      expect(calls, [true, false]);
    });
  });
}
