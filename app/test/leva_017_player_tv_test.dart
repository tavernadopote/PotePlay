import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/settings.dart';

// Leva 0.1.7 (21/12/2026): player TV travando em 1080p leve,
// controles de baixo sem navegação, play central na TV,
// voltar em camadas, menu do episódio, segurar OK esperando
// soltar e foco por sobreposição clareada.
void main() {
  group('player TV fraca (0.1.7)', () {
    test('hwdec Android é mediacodec zero-copy, nunca auto-safe/copy', () {
      final value = playerHwdecValue(DecoderMode.gpuSafe, android: true);
      expect(value, 'mediacodec,mediacodec-copy');
      expect(value.startsWith('mediacodec,'), isTrue);
      expect(playerHwdecValue(DecoderMode.cpu, android: true), 'no');
      expect(
        playerHwdecValue(DecoderMode.gpuSafe, android: false),
        'auto-copy',
      );
    });

    test('textura TV: 540p automático, 720p só no Alta', () {
      final auto = playerTextureCap(
        videoWidth: 1920,
        videoHeight: 1080,
        physicalWidth: 1920,
        physicalHeight: 1080,
        weakTv: true,
        leve: false,
      );
      expect((auto.width, auto.height), (960, 540));
      final alta = playerTextureCap(
        videoWidth: 1920,
        videoHeight: 1080,
        physicalWidth: 1920,
        physicalHeight: 1080,
        weakTv: true,
        leve: false,
        alta: true,
      );
      expect((alta.width, alta.height), (1280, 720));
    });

    test('cache TV enxuto pra não congestionar 1 GB', () {
      final tuning = playerNetworkTuning(
        weakTv: true,
        live: false,
        leve: false,
        alta: false,
        cacheSecs: 120,
      );
      expect(tuning['demuxer-max-bytes'], '16MiB');
      expect(tuning['demuxer-max-back-bytes'], '2MiB');
      expect(tuning['cache-secs'], '20');
      expect(tuning['stream-buffer-size'], '256KiB');
    });

    test('HUD escondido não redesenha a cada posição', () {
      expect(
        playerHudNeedsRebuild(
          controlsVisible: false,
          panelOpen: false,
          nextCardVisible: false,
          skipButtonVisible: false,
          feedbackVisible: false,
        ),
        isFalse,
      );
      expect(
        playerHudNeedsRebuild(
          controlsVisible: true,
          panelOpen: false,
          nextCardVisible: false,
          skipButtonVisible: false,
          feedbackVisible: false,
        ),
        isTrue,
      );
      expect(
        playerHudNeedsRebuild(
          controlsVisible: false,
          panelOpen: false,
          nextCardVisible: true,
          skipButtonVisible: false,
          feedbackVisible: false,
        ),
        isTrue,
      );
    });

    test('voltar em camadas, sem play central e seta acorda barra', () {
      final src = File('lib/player.dart').readAsStringSync();
      // Voltar 1 esconde a interface, voltar 2 sai (TV).
      expect(src.contains('_hideControls()'), isTrue);
      expect(
        src.contains(
          'appSettings.effectiveLayout == LayoutMode.tv && _controlsVisible',
        ),
        isTrue,
      );
      // Sem botões centrais na TV.
      expect(
        src.contains(
          'appSettings.effectiveLayout != LayoutMode.tv &&',
        ),
        isTrue,
      );
      // Seta acorda focando a barra de baixo.
      expect(src.contains('_showControlsAndFocusBottom()'), isTrue);
      expect(src.contains('_bottomFirstFocusNode.requestFocus()'), isTrue);
      // Segurar OK só marca; comando sai ao soltar.
      expect(src.contains('Segurar OK só MARCA o toque longo'), isTrue);
      expect(
        src.contains('_openRemoteOptions();\n            } else {'),
        isTrue,
      );
    });

    test('foco é sobreposição clareada, sem anel no app', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(main.contains('TvFocusOverlayPainter'), isTrue);
      expect(main.contains('TvFocusRingPainter'), isFalse);
      expect(main.contains('alpha: 0.34'), isTrue);
      final settings = File('lib/settings.dart').readAsStringSync();
      expect(settings.contains('const WidgetStatePropertyAll(null)'), isTrue);
      // Segurar OK no episódio também espera soltar.
      expect(main.contains('o menu abre ao'), isTrue);
    });
  });
}
