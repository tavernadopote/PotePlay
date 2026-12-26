// Investigação reprodução TV 0.2.7 -> acumulado (25-26/12/2026):
// BXStream com áudio FFmpeg PREFER, vídeo ?x?, decoder sem
// engajar, IO_NETWORK, UI 1280x720 e AVC hardware até
// 1920x1088. Estes testes travam as correções de seleção,
// codec inteligente e memória de falha sem depender da TCL.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/device.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/languages.dart';
import 'package:poteplay/memory_house.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/ram_brain.dart';

StreamSource src(
  String name, {
  String addon = 'a',
  String? url,
  String? filename,
  int? size,
  String? infoHash,
  List<ExternalSubtitle> subtitles = const [],
}) => StreamSource(
  addonId: addon,
  addonName: addon,
  name: name,
  filename: filename,
  url: url ?? 'https://cdn-$addon.invalid/${name.hashCode}.mkv',
  infoHash: infoHash,
  videoSizeBytes: size,
  externalSubtitles: subtitles,
);

void main() {
  setUp(clearSourceFailureMemoryForTest);

  test('UI 720p com AVC hardware 1088 libera fonte 1080p na TV', () {
    const caps = DeviceCapabilities(
      displayWidth: 1280,
      displayHeight: 720,
      videoCodecMaxHeight: {'video/avc': 1088},
      decoders: [
        DeviceDecoder(
          name: 'OMX.MS.AVC.Decoder',
          mime: 'video/avc',
          hardware: true,
          vendor: true,
          maxWidth: 1920,
          maxHeight: 1088,
        ),
      ],
    );
    expect(caps.resolutionCeilingHeight, 720);
    expect(caps.sourceCeilingHeight(tv: true), 1080);
    expect(
      capSourcesForWeakTv(
        [src('1080p x264'), src('720p x264')],
        preferredMaxHeight: 1080,
        caps: caps,
      ).map((s) => s.name),
      contains('1080p x264'),
    );
  });

  test('decoder software não libera teto nem entra na TV fraca', () {
    const caps = DeviceCapabilities(
      displayWidth: 1280,
      displayHeight: 720,
      videoCodecMaxHeight: {'video/avc': 1080, 'video/hevc': 1080},
      decoders: [
        DeviceDecoder(
          name: 'OMX.MS.AVC.Decoder',
          mime: 'video/avc',
          hardware: true,
          vendor: true,
          maxHeight: 720,
        ),
        DeviceDecoder(
          name: 'c2.android.hevc.decoder',
          mime: 'video/hevc',
          softwareOnly: true,
          maxHeight: 1080,
        ),
      ],
    );
    expect(caps.maxHardwareVideoHeight, 720);
    expect(caps.sourceCeilingHeight(tv: true), 720);
    expect(caps.codecRoute('video/hevc'), CodecRoute.platformSoftware);
    expect(
      capSourcesForWeakTv(
        [src('720p HEVC'), src('720p x264')],
        preferredMaxHeight: 720,
        caps: caps,
      ).map((s) => s.name),
      ['720p x264'],
    );
    // Fora da contenção fraca, HEVC software continua tentável.
    expect(
      capSourcesForWeakTv(
        [src('720p HEVC'), src('720p x264')],
        caps: caps,
        weakContainment: false,
      ).map((s) => s.name),
      contains('720p HEVC'),
    );
  });

  test('escada inteligente: vendor hardware, software, FFmpeg só ausência', () {
    const caps = DeviceCapabilities(
      displayWidth: 1920,
      displayHeight: 1080,
      decoders: [
        DeviceDecoder(
          name: 'c2.android.avc.decoder',
          mime: 'video/avc',
          softwareOnly: true,
          maxHeight: 1080,
        ),
        DeviceDecoder(
          name: 'OMX.MS.AVC.Decoder',
          mime: 'video/avc',
          hardware: true,
          vendor: true,
          maxHeight: 1088,
        ),
        DeviceDecoder(
          name: 'c2.mtk.hevc.decoder',
          mime: 'video/hevc',
          hardware: true,
          vendor: true,
          maxHeight: 1080,
        ),
        DeviceDecoder(
          name: 'OMX.vendor.aac.decoder',
          mime: 'audio/mp4a-latm',
          softwareOnly: true,
          vendor: true,
        ),
        DeviceDecoder(
          name: 'OMX.MS.AC3.Decoder',
          mime: 'audio/ac3',
          hardware: true,
          vendor: true,
        ),
      ],
    );
    expect(caps.bestDecoderFor('video/avc')!.name, 'OMX.MS.AVC.Decoder');
    expect(caps.bestDecoderFor('video/hevc')!.priorityTier, 0);
    expect(caps.codecRoute('audio/ac3'), CodecRoute.vendorHardware);
    expect(caps.codecRoute('audio/mp4a-latm'), CodecRoute.vendorSoftware);
    expect(caps.codecRoute('audio/eac3'), CodecRoute.ffmpegOnly);
    expect(caps.codecRoute('audio/vnd.dts'), CodecRoute.ffmpegOnly);
    expect(caps.codecRoute('audio/true-hd'), CodecRoute.ffmpegOnly);
    expect(caps.codecRoute('audio/x-ms-wma'), CodecRoute.unsupported);
    expect(caps.codecRoute('audio/ac4'), CodecRoute.unsupported);
    expect(
      caps.codecLadderLine('AC3', 'audio/ac3'),
      contains('OMX.MS.AC3.Decoder'),
    );
    expect(
      caps.codecLadderLine('EAC3', 'audio/eac3'),
      contains('FFmpeg do pacote'),
    );
  });

  test('desconhecida pt não some atrás de 720p inglês conhecido', () {
    final queue = capSourcesForWeakTv(
      [src('720p English x264'), src('Portuguese HLS x264')],
      preferredMaxHeight: 720,
      languagePrimary: 'pt',
    );
    expect(queue.map((s) => s.name), [
      'Portuguese HLS x264',
      '720p English x264',
    ]);
  });

  test('só CAM não vira fila automática', () {
    expect(
      capSourcesForWeakTv([src('1080p CAM')], preferredMaxHeight: 1080),
      isEmpty,
    );
  });

  test('1080p AVC 8-12 Mbps vai pro fim do grupo, não pra fora', () {
    final heavyBitrate = src('1080p x264 Portuguese', size: 1550 << 20);
    final light = src('720p x264 Portuguese', size: 700 << 20);
    final queue = capSourcesForWeakTv(
      [heavyBitrate, light],
      preferredMaxHeight: 1080,
      runtimeMinutes: 24,
      languagePrimary: 'pt',
    );
    expect(queue.map((s) => s.name), [light.name, heavyBitrate.name]);
  });

  test('pesado por último só dentro do grupo de idioma', () {
    final queue = capSourcesForWeakTv(
      [
        src('720p English x264'),
        src('720p Portuguese HEVC'),
        src('720p Portuguese x264'),
      ],
      preferredMaxHeight: 720,
      languagePrimary: 'pt',
    );
    expect(queue.map((s) => s.name), [
      '720p Portuguese x264',
      '720p Portuguese HEVC',
      '720p English x264',
    ]);
  });

  test('TV forte sem contenção não perde 1080p por bitrate', () {
    final source = src('1080p x264', size: 3000 << 20);
    expect(
      capSourcesForWeakTv([source], runtimeMinutes: 24, weakContainment: false),
      [source],
    );
  });

  test('assinatura de contêiner não condena outro codec', () {
    final hevc = src('720p HEVC', filename: 'ep.mkv');
    final avc = src('720p x264', filename: 'ep2.mkv');
    expect(sourceFormatSignature(hevc), isNot(sourceFormatSignature(avc)));
    expect(
      orderSourceAttempts(
        [hevc, avc],
        hierarchy: defaultSourceHierarchy,
        skipFormatSignatures: {sourceFormatSignature(hevc)},
      ),
      [avc],
    );
  });

  test('morta tem TTL e mesma URL de outra extensão é uma tentativa', () {
    final now = DateTime(2026, 12, 26);
    final a = src('720p', addon: 'a', url: 'https://cdn.invalid/ep.mkv?x=1');
    final b = src('720p', addon: 'b', url: 'https://cdn.invalid/ep.mkv?x=2');
    markSourceDead(a, now: now);
    expect(isSourceDead(b, now: now.add(const Duration(minutes: 29))), isTrue);
    expect(isSourceDead(b, now: now.add(const Duration(minutes: 31))), isFalse);
    expect(
      orderSourceAttempts([a, b], hierarchy: defaultSourceHierarchy),
      hasLength(1),
    );
  });

  test('host com IO_NETWORK repetido entra em cooldown', () {
    final now = DateTime.now();
    final a = src('720p', url: 'https://bx.invalid/a.mkv');
    final b = src('720p', url: 'https://bx.invalid/b.mkv');
    final c = src('720p', url: 'https://outra.invalid/c.mkv');
    markSourceHostFailure(a, 'ERROR_CODE_IO_NETWORK', now: now);
    expect(sourceHostCoolingDown(b, now: now), isFalse);
    markSourceHostFailure(b, 'ERROR_CODE_IO_NETWORK', now: now);
    expect(sourceHostCoolingDown(c, now: now), isFalse);
    expect(
      orderSourceAttempts(
        [a, b, c],
        hierarchy: defaultSourceHierarchy,
        maxAttempts: 5,
      ),
      [c],
    );
  });

  test('sinal: HLS antes de progressive plausível e sample suspeito', () {
    final hls = src('720p Portuguese', url: 'https://cdn.invalid/live.m3u8');
    final progressive = src(
      '720p Portuguese',
      url: 'https://cdn.invalid/ep.mkv',
      size: 900 << 20,
    );
    final tiny = src(
      '720p Portuguese',
      url: 'https://cdn.invalid/sample.mkv',
      size: 40 << 20,
    );
    expect(
      orderSourceAttempts(
        [tiny, progressive, hls],
        hierarchy: defaultSourceHierarchy,
        languagePrimary: 'pt',
      ).map((s) => s.url),
      [hls.url, progressive.url, tiny.url],
    );
  });

  test('HTTP com infoHash é automático; magnet não é', () {
    final http = src(
      '720p',
      url: 'https://cdn.invalid/ep.mkv',
      infoHash: '0123456789abcdef0123456789abcdef01234567',
    );
    final magnet = src(
      '720p',
      url: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
    );
    expect(http.isP2p, isFalse);
    expect(http.automaticPlayable, isTrue);
    expect(magnet.automaticPlayable, isFalse);
    expect(
      orderSourceAttempts([magnet, http], hierarchy: defaultSourceHierarchy),
      [http],
    );
  });

  test('rótulos: .ts não é CAM, 576p conhecido, título não vira idioma', () {
    expect(detectSourceQuality('Filme.1080p.WEB-DL.ts'), SourceQuality.q1080);
    expect(detectSourceQuality('Filme 576p'), SourceQuality.q480);
    expect(src('It 2024 1080p').languageScore('pt', 'en'), 1);
    expect(src('De Volta para o Futuro 1080p').languageScore('pt', 'en'), 1);
    expect(languageByCode('Portuguese (Brazil)')?.code, 'pt');
    expect(
      src(
        '720p',
        subtitles: const [
          ExternalSubtitle(
            lang: 'Portuguese (Brazil)',
            url: 'https://cdn.invalid/legenda.srt',
          ),
        ],
      ).languageScore('pt', 'en'),
      3,
    );
  });

  test('faixa sem idioma casado não força a primeira', () {
    expect(pickTrackIndexOrNull(['ja', 'ko'], 'pt', 'en'), isNull);
    expect(pickTrackIndexOrNull(['ja', 'en'], 'pt', 'en'), 1);
  });

  test('canal BR e US de mesmo nome não mesclam', () {
    const br = Channel(name: 'HBO [BR] Full HD', url: 'https://a.invalid/br');
    const us = Channel(name: 'HBO [US] Full HD', url: 'https://a.invalid/us');
    const brVariant = Channel(
      name: 'HBO [BR] H265',
      url: 'https://b.invalid/br',
    );
    expect(channelMergeKey(br), isNot(channelMergeKey(us)));
    expect(channelMergeKey(br), channelMergeKey(brVariant));
    expect(mergeChannelVariants([br, us, brVariant]), hasLength(2));
  });

  test('stall VOD usa intenção de tocar, não playing do buffering', () {
    expect(
      vodStalled(
        opened: true,
        playWhenReady: true,
        buffering: true,
        sinceAdvance: const Duration(seconds: 21),
      ),
      isTrue,
    );
    expect(
      vodStalled(
        opened: true,
        playWhenReady: false,
        buffering: true,
        sinceAdvance: const Duration(minutes: 2),
      ),
      isFalse,
    );
  });

  test('falha ao arrumar casa não vaza profundidade nem catálogo', () async {
    final housekeeper = PlayerHousekeeperForTest();
    final coordinator = PlayerHouseCoordinator(housekeeper.keeper)
      ..releaseHeavyCaches = () async => throw StateError('falha simulada');
    await expectLater(
      coordinator.run(
        () async => 'não deveria abrir',
        weakTv: true,
        performanceMode: true,
      ),
      throwsStateError,
    );
    expect(coordinator.active, isFalse);
    expect(housekeeper.restored, isTrue);
  });

  test('guardas estruturais: zap/aspecto/fonte atual sem rebusca', () {
    final channels = File('lib/channels.dart').readAsStringSync();
    expect(channels.contains('key: ValueKey(_current.key)'), isFalse);
    final player = File('lib/player.dart').readAsStringSync();
    expect(player.contains('Estrutura FIXA sempre'), isTrue);
    expect(player.contains('expectedVideo: !widget.item.isLive'), isTrue);
    final main = File('lib/main.dart').readAsStringSync();
    expect(main.contains('_currentPlayerSourcesKey'), isTrue);
    expect(main.contains('usableForAutomatic'), isTrue);
    final localBase = File('lib/local_base.dart').readAsStringSync();
    expect(localBase.contains('if (_dirty) await _saveNow();'), isTrue);
  });
}

class PlayerHousekeeperForTest {
  bool restored = false;

  late final PlayerHousekeeper keeper = PlayerHousekeeper(
    releaseLightCaches: () {},
    suspendCatalog: () {},
    restoreCatalog: restore,
  );

  void restore() {
    restored = true;
  }
}
