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
