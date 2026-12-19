// Leva 0.0.53, fatia player: clique esquerdo simples do
// mouse na área do vídeo pausa/reproduz, convivendo com o
// clique duplo = tela cheia (a arena de gestos segura o
// simples até descartar o duplo, sem piscar play/pausa);
// toque simples continua alternando os controles e, com
// painel aberto, o clique só fecha o painel.
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/player.dart';

void main() {
  group('clique/toque simples no vídeo (singleTapAction)', () {
    SingleTapAction tap({
      PointerDeviceKind kind = PointerDeviceKind.mouse,
      int buttons = kPrimaryButton,
      bool panelOpen = false,
      bool blocked = false,
    }) => singleTapAction(
      kind: kind,
      buttons: buttons,
      panelOpen: panelOpen,
      blocked: blocked,
    );

    test('esquerdo do mouse pausa/reproduz', () {
      expect(tap(), SingleTapAction.playPause);
    });

    test('direito, meio e acorde do mouse não pausam', () {
      expect(tap(buttons: kSecondaryButton), SingleTapAction.ignore);
      expect(tap(buttons: kMiddleMouseButton), SingleTapAction.ignore);
      expect(
        tap(buttons: kPrimaryButton | kSecondaryButton),
        SingleTapAction.ignore,
      );
      expect(tap(buttons: 0), SingleTapAction.ignore);
    });

    test('toque (e caneta) alterna os controles, não pausa', () {
      expect(
        tap(kind: PointerDeviceKind.touch),
        SingleTapAction.toggleControls,
      );
      expect(
        tap(kind: PointerDeviceKind.stylus),
        SingleTapAction.toggleControls,
      );
    });

    test('painel aberto: clique/toque só fecha o painel', () {
      expect(tap(panelOpen: true), SingleTapAction.closePanel);
      expect(
        tap(kind: PointerDeviceKind.touch, panelOpen: true),
        SingleTapAction.closePanel,
      );
    });

    test('pergunta continuar/erro na tela: fundo não toca atrás', () {
      expect(tap(blocked: true), SingleTapAction.ignore);
      expect(
        tap(kind: PointerDeviceKind.touch, blocked: true),
        SingleTapAction.ignore,
      );
      // Fechar painel continua valendo mesmo bloqueado:
      // dispensar painel nunca toca o vídeo.
      expect(tap(panelOpen: true, blocked: true), SingleTapAction.closePanel);
    });

    test('duplo do mouse segue tela cheia (convivência)', () {
      for (final x in [10.0, 500.0, 990.0]) {
        expect(
          doubleTapAction(kind: PointerDeviceKind.mouse, x: x, width: 1000),
          DoubleTapAction.fullscreen,
        );
      }
    });
  });
}
