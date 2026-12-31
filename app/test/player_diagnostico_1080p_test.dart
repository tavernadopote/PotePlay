// Instrumentação de abertura Media3 e diagnóstico 1080p na TV fraca:
// - sendState(full = false) por padrão evita Debug.getPss() síncrono na
//   thread principal em toda troca de estado/surface/comando.
// - dispose() remove o analyticsListener antes de liberar o ExoPlayer.
// - diagnóstico separa tempo até o primeiro frame, rota/init do decoder,
//   resgate FFmpeg, hierarquia efetiva de fontes e plano do RamBrain.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/media3_player.dart';

void main() {
  test('Media3PlayerState preserva métricas de abertura em ticks leves', () {
    final full = Media3PlayerState.fromMap({
      'playing': true,
      'firstFrameRendered': true,
      'timeToFirstFrameMs': 840,
      'decoderName': 'OMX.MS.AVC.Decoder',
      'videoDecoderRoute': 'hardware do fabricante',
      'videoDecoderInitMs': 112,
      'audioDecoderName': 'FFmpeg do pacote (resgate)',
      'audioDecoderInitMs': 18,
      'ffmpegRescued': true,
      'tracksIncluded': false,
    });
    expect(full.timeToFirstFrameMs, 840);
    expect(full.videoDecoderRoute, 'hardware do fabricante');
    expect(full.videoDecoderInitMs, 112);
    expect(full.audioDecoderInitMs, 18);
    expect(full.ffmpegRescued, isTrue);

    final light = Media3PlayerState.fromMap({
      'playing': true,
      'firstFrameRendered': true,
      'tracksIncluded': false,
    }, previous: full);
    expect(light.timeToFirstFrameMs, 840);
    expect(light.videoDecoderRoute, 'hardware do fabricante');
    expect(light.videoDecoderInitMs, 112);
    expect(light.audioDecoderInitMs, 18);
    expect(light.ffmpegRescued, isTrue);
  });

  test('Media3PlayerView evita PSS síncrono em todo evento e limpa listener', () {
    final kt = File(
      'android/app/src/main/kotlin/br/tavernadopote/poteplay/'
      'Media3PlayerView.kt',
    ).readAsStringSync();
    expect(kt.contains('private fun sendState(full: Boolean = false)'), isTrue);
    expect(kt.contains('player.removeAnalyticsListener(analyticsListener)'), isTrue);
    expect(kt.contains('timeToFirstFrameMs'), isTrue);
    expect(kt.contains('formatErrorCauseChain'), isTrue);
    expect(kt.contains('lookupDecoderRoute'), isTrue);
    // Invariante herdado da 0.2.8: PREFER aparece uma única vez (só no resgate).
    expect('EXTENSION_RENDERER_MODE_PREFER'.allMatches(kt).length, 1);
  });

  test('diagnóstico do player expõe hierarquia efetiva e plano do RamBrain', () {
    final player = File('lib/player.dart').readAsStringSync();
    expect(player.contains('hierarquia \${appSettings.sourceHierarchy'), isTrue);
    expect(player.contains('plano RAM \${ramBrain.plan?.line'), isTrue);
  });
}
