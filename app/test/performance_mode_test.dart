// Modo desempenho adaptativo 0.1.16 (Leandro, 23/12/2026):
// gerenciar/redirecionar conforme RAM/capacidade, sem capar
// tudo nem remover função.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/device.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';

StreamSource src(String name, {String? filename, String addon = 'a'}) =>
    StreamSource(
      addonId: addon,
      addonName: addon,
      name: name,
      filename: filename,
      url: 'https://exemplo.invalid/$name',
    );

void main() {
  setUp(() {
    AppSettings.deviceIsTv = false;
    AppSettings.deviceTotalMemoryMb = 0;
    AppSettings.deviceAvailableMemoryMb = 0;
    AppSettings.deviceLowMemory = false;
    AppSettings.deviceLowRam = false;
    appSettings.economicMode = false;
  });

  test('desempenho força só em TV fraca medida, não em qualquer TV', () {
    AppSettings.deviceIsTv = true;
    AppSettings.deviceTotalMemoryMb = 4096;
    expect(appSettings.performanceMode, isFalse);
    AppSettings.deviceTotalMemoryMb = 917;
    expect(AppSettings.weakTv, isTrue);
    expect(appSettings.performanceMode, isTrue);
    // TV fraca: simultânea em lote pequeno, não uma por vez.
    appSettings.sourceMode = SourceSearchMode.simultaneous;
    appSettings.sourceSearchConcurrency = 4;
    expect(appSettings.effectiveSourceMode, SourceSearchMode.simultaneous);
    expect(appSettings.effectiveSourceSearchConcurrency, 2);
    expect(appSettings.effectivePrefetchNextEpisode, isFalse);
  });

  test('RAM livre apertada é momento, não condenação', () {
    const tight = DeviceMemory(totalMb: 917, availableMb: 98);
    const roomy = DeviceMemory(totalMb: 917, availableMb: 420);
    expect(tight.weak, isTrue);
    expect(tight.tight, isTrue);
    expect(roomy.tight, isFalse);
  });

  test('pôster decodifica no tamanho exibido', () {
    expect(
      posterDecodeWidth(
        displayWidth: 120,
        devicePixelRatio: 1,
        performance: true,
      ),
      120,
    );
    expect(
      posterDecodeWidth(
        displayWidth: 300,
        devicePixelRatio: 2,
        performance: true,
      ),
      256,
    );
    expect(
      posterDecodeWidth(
        displayWidth: 300,
        devicePixelRatio: 2,
        performance: false,
      ),
      342,
    );
  });

  test('fonte incompatível Media3 sai da fila automática', () {
    final avi = src('1080p', filename: 'ep.avi');
    final mkv = src('1080p', filename: 'ep.mkv');
    final unknown = src('720p');
    expect(media3LikelyUnsupported(avi), isTrue);
    expect(media3LikelyUnsupported(mkv), isFalse);
    expect(media3LikelyUnsupported(unknown), isFalse);
    // Extractor interno do Media3: não cortar da fila.
    for (final ext in ['flv', 'mpg', 'mpeg', 'f4v', '3gp']) {
      expect(
        media3LikelyUnsupported(src('720p', filename: 'ep.$ext')),
        isFalse,
        reason: ext,
      );
    }
    expect(capSourcesForWeakTv([avi, mkv]), [mkv]);
    expect(capSourcesForWeakTv([avi]), isEmpty);
  });

  test('qualidade adaptativa: apertado prefere 720p, folga mantém 1080p', () {
    final sources = [src('1080p'), src('720p')];
    expect(
      capSourcesForWeakTv(sources, availableMemoryMb: 98).map((s) => s.name),
      ['720p'],
    );
    expect(
      capSourcesForWeakTv(sources, availableMemoryMb: 420).map((s) => s.name),
      ['1080p', '720p'],
    );
  });

  test('erro de contêiner não repete fonte irmã do mesmo formato', () {
    final a = src('1080p', filename: 'ep.mkv');
    final b = src('1080p', filename: 'ep2.mkv');
    final c = src('720p mp4', filename: 'ep.mp4', addon: 'b');
    expect(
      media3ContainerUnsupported(
        'Media3 ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED',
      ),
      isTrue,
    );
    final attempts = orderSourceAttempts(
      [a, b, c],
      hierarchy: appSettings.sourceHierarchy,
      skipFormatSignatures: {sourceFormatSignature(a)},
    );
    expect(attempts, [c]);
  });

  test('vídeo preto pula irmã igual, não outra extensão/qualidade', () {
    final a = src('720p x264', filename: 'ep.mkv');
    final sibling = src('720p x264', filename: 'ep-alt.mkv');
    final otherQuality = src('1080p x264', filename: 'ep.mkv');
    final otherAddon = src('720p x264', filename: 'ep.mkv', addon: 'b');
    expect(
      media3DecoderOrBlackFailure('Media3 video-preto: sem frame'),
      isTrue,
    );
    expect(
      media3DecoderOrBlackFailure('ERROR_CODE_DECODER_INIT_FAILED'),
      isTrue,
    );
    expect(media3DecoderOrBlackFailure('ERROR_CODE_IO_NETWORK'), isFalse);
    expect(
      sourceDecoderFailureSignature(sibling),
      sourceDecoderFailureSignature(a),
    );
    expect(
      sourceDecoderFailureSignature(otherQuality),
      isNot(sourceDecoderFailureSignature(a)),
    );
    expect(
      sourceDecoderFailureSignature(otherAddon),
      isNot(sourceDecoderFailureSignature(a)),
    );
  });
}
