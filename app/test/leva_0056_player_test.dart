// Item 10 da 0.0.56: gestos mobile do player (modelo VLC
// Android) + interruptores de atalhos. Lógica pura dos
// gestos: classificação do arrasto, valores, seek, brilho,
// layout compacto, duplo toque desligado e teclas do
// controle. O arrasto em si é manual via Listener no
// player.dart (fora da arena, sem quebrar slider/painéis).

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/simkl.dart';

void main() {
  group('arrasto: classificação (VLC)', () {
    PlayerDragGesture? drag({
      double dx = 0,
      double dy = 0,
      double startX = 100,
      bool brightness = true,
      bool volume = true,
      bool seek = true,
      bool live = false,
    }) => playerDragGesture(
      dx: dx,
      dy: dy,
      startX: startX,
      width: 400,
      brightnessEnabled: brightness,
      volumeEnabled: volume,
      seekEnabled: seek,
      isLive: live,
    );

    test('vertical esquerda = brilho, direita = volume', () {
      expect(drag(dy: -80, startX: 60), PlayerDragGesture.brightness);
      expect(drag(dy: 80, startX: 340), PlayerDragGesture.volume);
      // Exatamente no meio conta como direita (volume).
      expect(drag(dy: -80, startX: 200), PlayerDragGesture.volume);
    });

    test('horizontal dominante = seek, dos dois lados', () {
      expect(drag(dx: 90, dy: 20, startX: 60), PlayerDragGesture.seek);
      expect(drag(dx: -90, dy: -20, startX: 340), PlayerDragGesture.seek);
    });

    test('cada gesto desligado não vira outro gesto', () {
      expect(drag(dy: -80, startX: 60, brightness: false), isNull);
      expect(drag(dy: -80, startX: 340, volume: false), isNull);
      // Horizontal sem seek não cai pra brilho/volume.
      expect(drag(dx: 90, dy: 20, seek: false), isNull);
      // Vertical sem brilho não cai pra seek.
      expect(drag(dx: 10, dy: -90, brightness: false), isNull);
    });

    test('live não busca, mas brilho/volume valem', () {
      expect(drag(dx: 90, live: true), isNull);
      expect(drag(dy: -80, live: true), PlayerDragGesture.brightness);
      expect(drag(dy: -80, startX: 340, live: true), PlayerDragGesture.volume);
    });

    test('largura inválida não classifica', () {
      expect(
        playerDragGesture(
          dx: 90,
          dy: 0,
          startX: 10,
          width: 0,
          brightnessEnabled: true,
          volumeEnabled: true,
          seekEnabled: true,
        ),
        isNull,
      );
    });
  });

  group('arrasto: valores', () {
    test('pra cima aumenta, pra baixo diminui, com teto', () {
      // Altura 800: arrastar 200 pra cima = +25 pontos.
      expect(playerGestureValue(startValue: 50, dy: -200, height: 800), 75);
      expect(playerGestureValue(startValue: 50, dy: 200, height: 800), 25);
      expect(playerGestureValue(startValue: 90, dy: -800, height: 800), 100);
      expect(playerGestureValue(startValue: 10, dy: 800, height: 800), 0);
      expect(playerGestureValue(startValue: 50, dy: -200, height: 0), 50);
    });

    test('seek: largura cheia = 1/4 da duração, 30s..3min', () {
      // Filme de 2h: teto de 3min por largura cheia.
      expect(
        playerSeekTarget(
          start: const Duration(minutes: 30),
          duration: const Duration(hours: 2),
          dx: 400,
          width: 400,
        ),
        const Duration(minutes: 33),
      );
      // Episódio de 20min: 1/4 = 5min, também no teto.
      expect(
        playerSeekTarget(
          start: const Duration(minutes: 10),
          duration: const Duration(minutes: 20),
          dx: -200,
          width: 400,
        ),
        const Duration(minutes: 8, seconds: 30),
      );
      // Clipe de 2min: 1/4 = 30s (piso).
      expect(
        playerSeekTarget(
          start: const Duration(seconds: 60),
          duration: const Duration(minutes: 2),
          dx: 200,
          width: 400,
        ),
        const Duration(seconds: 75),
      );
    });

    test('seek não passa do começo nem do fim', () {
      expect(
        playerSeekTarget(
          start: const Duration(seconds: 10),
          duration: const Duration(minutes: 20),
          dx: -400,
          width: 400,
        ),
        Duration.zero,
      );
      expect(
        playerSeekTarget(
          start: const Duration(minutes: 19),
          duration: const Duration(minutes: 20),
          dx: 400,
          width: 400,
        ),
        const Duration(minutes: 20),
      );
      // Sem duração conhecida, não mexe.
      expect(
        playerSeekTarget(
          start: const Duration(seconds: 10),
          duration: Duration.zero,
          dx: 400,
          width: 400,
        ),
        const Duration(seconds: 10),
      );
    });
  });

  group('brilho do gesto', () {
    test('50% é neutro no mpv e no véu', () {
      expect(playerBrightnessMpvValue(50), 0);
      expect(playerBrightnessVeilAlpha(50), 0);
    });

    test('extremos mapeiam sem estourar', () {
      expect(playerBrightnessMpvValue(100), 40);
      expect(playerBrightnessMpvValue(0), -40);
      expect(playerBrightnessMpvValue(150), 40);
      expect(playerBrightnessVeilAlpha(0), -0.45);
      expect(playerBrightnessVeilAlpha(100), closeTo(0.14, 0.001));
      expect(playerBrightnessVeilAlpha(25), lessThan(0));
      expect(playerBrightnessVeilAlpha(75), greaterThan(0));
    });
  });

  group('compacto e duplo toque', () {
    test('celular em pé/deitado é compacto, PC/tablet não', () {
      expect(playerCompactLayout(const Size(390, 844)), isTrue);
      expect(playerCompactLayout(const Size(844, 390)), isTrue);
      expect(playerCompactLayout(const Size(1920, 1080)), isFalse);
      expect(playerCompactLayout(const Size(768, 1024)), isFalse);
      expect(playerCompactLayout(const Size(600, 900)), isFalse);
    });

    test('duplo toque desligado ignora toque, mouse segue tela cheia', () {
      expect(
        doubleTapAction(
          kind: PointerDeviceKind.touch,
          x: 900,
          width: 1000,
          doubleTapEnabled: false,
        ),
        DoubleTapAction.ignore,
      );
      expect(
        doubleTapAction(
          kind: PointerDeviceKind.mouse,
          x: 900,
          width: 1000,
          doubleTapEnabled: false,
        ),
        DoubleTapAction.fullscreen,
      );
      // Ligado (padrão): comportamento de sempre.
      expect(
        doubleTapAction(kind: PointerDeviceKind.touch, x: 100, width: 1000),
        DoubleTapAction.seekBack,
      );
    });
  });

  group('quem arrasta', () {
    test('dedo/caneta sempre, mouse só no compacto', () {
      for (final kind in [
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      ]) {
        expect(playerDragPointerAllowed(kind: kind, compact: false), isTrue);
        expect(playerDragPointerAllowed(kind: kind, compact: true), isTrue);
      }
      // PC em tela larga inalterado; janela estreita (teste do
      // Leandro redimensionando) arrasta como celular.
      expect(
        playerDragPointerAllowed(kind: PointerDeviceKind.mouse, compact: false),
        isFalse,
      );
      expect(
        playerDragPointerAllowed(kind: PointerDeviceKind.mouse, compact: true),
        isTrue,
      );
      expect(
        playerDragPointerAllowed(
          kind: PointerDeviceKind.trackpad,
          compact: true,
        ),
        isFalse,
      );
    });
  });

  group('interruptores de atalhos', () {
    test('PC usa o do teclado, TV usa o do controle', () {
      expect(
        playerShortcutsAllowed(
          tvLayout: false,
          keyboardEnabled: true,
          remoteEnabled: false,
        ),
        isTrue,
      );
      expect(
        playerShortcutsAllowed(
          tvLayout: false,
          keyboardEnabled: false,
          remoteEnabled: true,
        ),
        isFalse,
      );
      expect(
        playerShortcutsAllowed(
          tvLayout: true,
          keyboardEnabled: false,
          remoteEnabled: true,
        ),
        isTrue,
      );
      expect(
        playerShortcutsAllowed(
          tvLayout: true,
          keyboardEnabled: true,
          remoteEnabled: false,
        ),
        isFalse,
      );
    });

    test('teclas de opções e OK do controle', () {
      expect(isPlayerRemoteOptionsKey(LogicalKeyboardKey.contextMenu), isTrue);
      expect(
        isPlayerRemoteOptionsKey(LogicalKeyboardKey.gameButtonStart),
        isTrue,
      );
      expect(isPlayerRemoteOptionsKey(LogicalKeyboardKey.space), isFalse);
      expect(isPlayerRemoteOkKey(LogicalKeyboardKey.select), isTrue);
      expect(isPlayerRemoteOkKey(LogicalKeyboardKey.enter), isTrue);
      expect(isPlayerRemoteOkKey(LogicalKeyboardKey.gameButtonA), isTrue);
      expect(isPlayerRemoteOkKey(LogicalKeyboardKey.arrowLeft), isFalse);
    });
  });

  group('engrenagem no HUD', () {
    test('onOpenShortcutSettings é opcional e guardado', () {
      const item = MediaItem(title: 'Filme');
      const source = StreamSource(addonId: 'a', addonName: 'Extensão');
      const sem = PlayerPage(item: item, source: source);
      expect(sem.onOpenShortcutSettings, isNull);
      var abriu = false;
      final com = PlayerPage(
        item: item,
        source: source,
        onOpenShortcutSettings: () => abriu = true,
      );
      com.onOpenShortcutSettings!();
      expect(abriu, isTrue);
    });
  });
}
