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
    test('Android não usa auto-copy; Linux preserva o caminho provado', () {
      expect(
        playerHwdecValue(DecoderMode.gpuSafe, android: true),
        'auto-safe',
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
      expect(tuning['cache-secs'], '30');
      expect(tuning['demuxer-max-bytes'], '32MiB');
      expect(tuning['demuxer-max-back-bytes'], '4MiB');
      expect(tuning['hls-bitrate'], '4000000');
    });

    test('textura da TV não passa de 720p', () {
      final cap = playerTextureCap(
        videoWidth: 3840,
        videoHeight: 2160,
        physicalWidth: 1920,
        physicalHeight: 1080,
        weakTv: true,
        leve: false,
      );
      expect(cap.width, 1280);
      expect(cap.height, 720);
    });

    test('automático prefere até 1080p, sem esconder se só houver 4K', () {
      final mixed = [
        source('2160p'),
        source('1080p'),
        source('720p'),
      ];
      expect(
        capSourcesForWeakTv(mixed).map((s) => s.name),
        ['1080p', '720p'],
      );
      final only4k = [source('2160p')];
      expect(capSourcesForWeakTv(only4k), only4k);
    });

    test('normalização na TV usa filtro leve', () {
      expect(
        playerNormalizeAf(enabled: true, economicMode: false, weakTv: true),
        'lavfi=[dynaudnorm=f=150:g=15:p=0.95]',
      );
    });
  });
}
