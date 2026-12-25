import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/settings.dart';

StreamSource source(String name) => StreamSource(
  addonId: 'teste',
  addonName: 'Teste',
  name: name,
  url: 'https://exemplo.invalid/$name',
);

void main() {
  group('player TV fraca (0.1.6)', () {
    test('Android zero-copy mediacodec; Linux preserva o caminho provado', () {
      expect(
        playerHwdecValue(DecoderMode.gpuSafe, android: true),
        'mediacodec,mediacodec-copy',
      );
      expect(
        playerHwdecValue(DecoderMode.gpuSafe, android: false),
        'auto-copy',
      );
      expect(playerHwdecValue(DecoderMode.cpu, android: true), 'no');
    });

    test('cache da TV tem teto duro de memória', () {
      final tuning = playerNetworkTuning(
        weakTv: true,
        live: false,
        leve: false,
        alta: false,
        cacheSecs: 120,
      );
      expect(tuning['cache-secs'], '20');
      expect(tuning['demuxer-max-bytes'], '16MiB');
      expect(tuning['demuxer-max-back-bytes'], '2MiB');
      expect(tuning['hls-bitrate'], '4000000');
    });

    test('textura da TV não passa de 540p no automático', () {
      final cap = playerTextureCap(
        videoWidth: 3840,
        videoHeight: 2160,
        physicalWidth: 1920,
        physicalHeight: 1080,
        weakTv: true,
        leve: false,
      );
      expect(cap.width, 960);
      expect(cap.height, 540);
    });

    test('automático prefere até 1080p e teto não sobe sozinho', () {
      final mixed = [source('2160p'), source('1080p'), source('720p')];
      expect(capSourcesForWeakTv(mixed).map((s) => s.name), ['1080p', '720p']);
      // Só 4K: fila automática vazia, escolha manual com aviso.
      expect(capSourcesForWeakTv([source('2160p')]), isEmpty);
    });

    test('normalização na TV usa filtro leve', () {
      expect(
        playerNormalizeAf(enabled: true, economicMode: false, weakTv: true),
        'lavfi=[dynaudnorm=f=150:g=15:p=0.95]',
      );
    });
  });
}
