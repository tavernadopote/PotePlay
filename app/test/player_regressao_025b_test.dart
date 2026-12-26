// Regressão player TV 0.2.4/0.2.5 (Leandro, 25/12/2026):
// abrir episódio travava/fechava na TCL, sendo que a 0.2.0
// tocava sem travar. Peso residente antes do player cresceu
// (cache de carrosséis/grades, imagens) e sync/buffer disputavam
// a abertura. Guardas pra não voltar.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/device.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/media3_player.dart';
import 'package:poteplay/ram_brain.dart';

void main() {
  weakTvManual1080Guards();
  diagnosticCapabilitiesGuards();
  test('FFmpeg do pacote: empacotamento provado por ABI', () {
    // Log TCL 0.2.6: FFmpeg indisponível na armeabi-v7a,
    // áudio caiu no MediaCodec. Guardas: extração legada
    // das .so e referência direta à classe. O passo de CI
    // que confere a libffmpegJNI em cada APK mora no
    // workflow, que o conector não empurra (403): teste não
    // pode depender dele, senão a CI quebra pelo arquivo
    // que ela mesma não recebeu (CI 153).
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle.contains('useLegacyPackaging = true'), isTrue);
    expect(gradle.contains('media3-ffmpeg-decoder'), isTrue);
    final kt = File(
      'android/app/src/main/kotlin/br/tavernadopote/poteplay/'
      'Media3PlayerView.kt',
    ).readAsStringSync();
    expect(
      kt.contains('import androidx.media3.decoder.ffmpeg.FfmpegLibrary'),
      isTrue,
    );
    expect(kt.contains('FfmpegLibrary.isAvailable()'), isTrue);
  });
  test('buffer folgado da 0.2.0: livre/4 preso 8–24 MiB', () {
    for (final available in [98, 150, 250, 400]) {
      final plan = decideRamPlan(
        memory: DeviceMemory(totalMb: 917, availableMb: available),
        weakTv: true,
        performanceMode: true,
      );
      expect(
        plan.bufferTargetBytes,
        inInclusiveRange(8 << 20, 24 << 20),
        reason: 'livre ${available}MB: buffer da 0.2.0, sem estrangular',
      );
    }
  });

  test('caches de rolagem do desempenho enxutos, Home vertical fica', () {
    final src = File('lib/main.dart').readAsStringSync();
    // Home vertical 800: foco desce pro carrossel seguinte.
    expect('ScrollCacheExtent.pixels(800)'.allMatches(src).length, 2);
    // Grades/lista 300 e carrossel horizontal 240: menos card
    // construído/decodificado residente antes do player.
    expect('ScrollCacheExtent.pixels(300)'.allMatches(src).length, 2);
    expect('ScrollCacheExtent.pixels(240)'.allMatches(src).length, 1);
    expect(src.contains('ScrollCacheExtent.pixels(500)'), isFalse);
  });

  test('sync de biblioteca não nasce durante o vídeo', () {
    final simkl = File('lib/simkl.dart').readAsStringSync();
    expect(simkl.contains('static bool playbackActive'), isTrue);
    expect(simkl.contains('playbackActive && lib.snapshot != null'), isTrue);
    final main = File('lib/main.dart').readAsStringSync();
    expect(main.contains('SimklApi.playbackActive = true'), isTrue);
    expect(main.contains('SimklApi.playbackActive = false'), isTrue);
  });

  test('hardware do fabricante primeiro, FFmpeg só na ausência', () {
    final kt = File(
      'android/app/src/main/kotlin/br/tavernadopote/poteplay/'
      'Media3PlayerView.kt',
    ).readAsStringSync();
    // Política atual (Leandro, 25/12/2026): OMX.MS e demais
    // hardware vendor primeiro em vídeo e áudio; software
    // MediaCodec é reserva e FFmpeg só entra sem MediaCodec.
    expect(kt.contains('CodecPolicy.selector(weakTv)'), isTrue);
    expect(kt.contains('PREFER_SOFTWARE'), isFalse);
    expect(kt.contains('EXTENSION_RENDERER_MODE_ON'), isTrue);
    // PREFER só no resgate FFmpeg após falha do MediaCodec
    // de áudio (log TCL 0.2.8), nunca como padrão: uma única
    // ocorrência, atrás da bandeira do resgate.
    expect('EXTENSION_RENDERER_MODE_PREFER'.allMatches(kt).length, 1);
    expect(kt.contains('tryFfmpegAudioRescue'), isTrue);
    expect(kt.contains('MediaCodecAudioRenderer'), isTrue);
    expect(kt.contains('ffmpegAudioRescueForSession'), isTrue);
    final policy = File(
      'android/app/src/main/kotlin/br/tavernadopote/poteplay/'
      'CodecPolicy.kt',
    ).readAsStringSync();
    expect(policy.contains('"omx.ms."'), isTrue);
    expect(policy.contains('"c2.mtk."'), isTrue);
    expect(policy.contains('"c2.amlogic."'), isTrue);
    expect(policy.contains('MimeTypes.isVideo(mimeType)'), isTrue);
  });

  test('capacidade do aparelho limita qualidade e tecnologia', () {
    StreamSource src(String name) => StreamSource(
      addonId: 'a',
      addonName: 'A',
      name: name,
      url: 'https://x/ep.mkv',
    );
    const caps = DeviceCapabilities(
      videoCodecMaxHeight: {'video/avc': 720},
      audioCodecs: {'audio/mp4a-latm'},
    );
    // HEVC/HDR sem decoder/tela: fora da fila automática.
    expect(sourceTechUnsupported(src('1080p HEVC'), caps), isTrue);
    expect(sourceTechUnsupported(src('720p HDR10'), caps), isTrue);
    expect(sourceTechUnsupported(src('720p x264 AAC'), caps), isFalse);
    // AC3 tem reserva FFmpeg: não condena.
    expect(sourceTechUnsupported(src('720p AC3 5.1'), caps), isFalse);
    // Teto do aparelho (720) vence folga de RAM (1080).
    final capped = capSourcesForWeakTv(
      [src('1080p'), src('720p')],
      availableMemoryMb: 420,
      caps: caps,
    );
    expect(capped.map((e) => e.name), ['720p']);
    // Sem leitura de capacidade, nada é cortado.
    expect(
      sourceTechUnsupported(src('1080p HEVC'), const DeviceCapabilities()),
      isFalse,
    );
  });

  test('fila automática TV fraca: AVC antes de HEVC/10-bit', () {
    StreamSource src(String name) => StreamSource(
      addonId: 'a',
      addonName: 'A',
      name: name,
      url: 'https://x/ep.mkv',
    );
    final queue = capSourcesForWeakTv([
      src('720p HEVC 10bit'),
      src('720p'),
      src('720p x264'),
    ], preferredMaxHeight: 720);
    // Hierarquia preservada dentro da metade leve; pesado no fim.
    expect(queue.map((e) => e.name), ['720p', '720p x264', '720p HEVC 10bit']);
  });

  test('casa do player respira antes de abrir o vídeo', () {
    final src = File('lib/ram_brain.dart').readAsStringSync();
    expect(src.contains('Duration(milliseconds: 150)'), isTrue);
  });
}

void weakTvManual1080Guards() {
  test('risco manual 1080p: AVC leve cautela, pesado alto', () {
    StreamSource src(String name, {int? size}) => StreamSource(
      addonId: 'a',
      addonName: 'A',
      name: name,
      url: 'https://x/${name.hashCode}.mkv',
      videoSizeBytes: size,
    );
    // 700 MB / 24 min ≈ 3,9 Mbps: 1080p AVC é cautela.
    expect(
      weakTvSourceAssessment(
        src('1080p x264', size: 700 << 20),
        runtimeMinutes: 24,
      ).risk,
      WeakTvSourceRisk.caution,
    );
    expect(
      weakTvSourceAssessment(src('1080p HEVC 10bit')).risk,
      WeakTvSourceRisk.high,
    );
    // 2,4 GB / 24 min ≈ 13,3 Mbps: bitrate sozinho condena.
    expect(
      weakTvSourceAssessment(
        src('1080p x264', size: 2400 << 20),
        runtimeMinutes: 24,
      ).risk,
      WeakTvSourceRisk.high,
    );
    // HEVC/10-bit suportado vai pro FIM da fila automática,
    // não pra fora (25/12/2026).
    expect(
      capSourcesForWeakTv([
        src('720p HEVC 10bit'),
        src('720p x264'),
      ], preferredMaxHeight: 720).map((s) => s.name),
      ['720p x264', '720p HEVC 10bit'],
    );
    // Sem decoder HEVC no aparelho, aí sim fica fora.
    expect(
      capSourcesForWeakTv(
        [src('720p HEVC'), src('720p x264')],
        preferredMaxHeight: 720,
        caps: const DeviceCapabilities(
          videoCodecMaxHeight: {'video/avc': 1080},
        ),
      ).map((s) => s.name),
      ['720p x264'],
    );
    // HDR declarado continua fora do automático.
    expect(
      capSourcesForWeakTv([
        src('720p HEVC HDR10'),
        src('720p x264'),
      ], preferredMaxHeight: 720).map((s) => s.name),
      ['720p x264'],
    );
    // Fila de tentativas na TV mantém pesado por último
    // DENTRO do primeiro grupo da hierarquia (idioma, aqui
    // desconhecido nos dois), sem atravessar o grupo.
    expect(
      orderSourceAttempts(
        [src('720p HEVC'), src('480p x264')],
        hierarchy: defaultSourceHierarchy,
        heavyCodecLast: true,
      ).map((s) => s.name),
      ['480p x264', '720p HEVC'],
    );
  });

  test('teto padrão é a tela; decoder menor vence', () {
    const tv = DeviceCapabilities(
      videoCodecMaxHeight: {'video/avc': 2048, 'video/hevc': 2048},
      displayWidth: 1920,
      displayHeight: 1080,
    );
    expect(tv.displayVideoHeight, 1080);
    expect(tv.resolutionCeilingHeight, 1080);
    const weakDecoder = DeviceCapabilities(
      videoCodecMaxHeight: {'video/avc': 720},
      displayWidth: 3840,
      displayHeight: 2160,
    );
    expect(weakDecoder.resolutionCeilingHeight, 720);
  });

  test('TrackSelector nunca deseleciona a única faixa (vídeo preto)', () {
    final kt = File(
      'android/app/src/main/kotlin/br/tavernadopote/poteplay/'
      'Media3PlayerView.kt',
    ).readAsStringSync();
    // Limite duro (exceed=false) + fonte real acima do
    // declarado = faixa de vídeo deselecionada, áudio tocando
    // com tela preta e nenhum erro (TCL 0.2.7, BXStream).
    expect(kt.contains('setExceedVideoConstraintsIfNecessary(true)'), isTrue);
    expect(
      kt.contains('setExceedVideoConstraintsIfNecessary(!weakTv)'),
      isFalse,
    );
    expect(kt.contains('declaredSourceHeight'), isTrue);
    // FFmpeg atrás do MediaCodec, como na 0.2.0: PREFER punha
    // decode de áudio por software disputando com o vídeo.
    expect(kt.contains('EXTENSION_RENDERER_MODE_ON'), isTrue);
    // PREFER só no resgate FFmpeg após falha do MediaCodec
    // de áudio (log TCL 0.2.8), nunca como padrão: uma única
    // ocorrência, atrás da bandeira do resgate.
    expect('EXTENSION_RENDERER_MODE_PREFER'.allMatches(kt).length, 1);
    expect(kt.contains('tryFfmpegAudioRescue'), isTrue);
    expect(kt.contains('MediaCodecAudioRenderer'), isTrue);
    expect(kt.contains('ffmpegAudioRescueForSession'), isTrue);
    // Prova de frame/superfície/faixa no diagnóstico.
    expect(kt.contains('onRenderedFirstFrame'), isTrue);
    expect(kt.contains('surfaceReport'), isTrue);
    expect(kt.contains('selectedVideoReport'), isTrue);
    // Sem segundo limitador: bitrate/fps como na 0.2.0.
    expect(kt.contains('.setMaxVideoBitrate(Int.MAX_VALUE)'), isTrue);
    expect(kt.contains('.setMaxVideoFrameRate(Int.MAX_VALUE)'), isTrue);
    expect(kt.contains('8_000_000'), isFalse);
    // TV fraca nunca cai pra decoder de vídeo por software
    // no fallback: sem hardware, a fonte falha e a fila desce.
    final policy = File(
      'android/app/src/main/kotlin/br/tavernadopote/poteplay/'
      'CodecPolicy.kt',
    ).readAsStringSync();
    expect(policy.contains('MimeTypes.isVideo(mimeType)'), isTrue);
    expect(policy.contains('softwareOnly'), isTrue);
    // Hardware da TV (OMX.MS) primeiro em vídeo e AC3/EAC3;
    // FFmpeg só sem decoder MediaCodec (modo ON acima).
    expect(policy.contains('"omx.ms."'), isTrue);
    expect(policy.contains('hardwareAccelerated'), isTrue);
    // Retry de rede padrão (3), como na 0.2.0: 1 retry
    // transformava IO_NETWORK transitório em troca de fonte
    // com recriação de decoder/superfície na TV fraca.
    expect(kt.contains('DefaultLoadErrorHandlingPolicy(3)'), isTrue);
    expect(
      kt.contains('DefaultLoadErrorHandlingPolicy(if (weakTv) 1'),
      isFalse,
    );
    // Presença real de faixa vem do nativo; a lista da UI
    // sempre tem o item sintético "auto".
    expect(kt.contains('"hasVideoTrack"'), isTrue);
    expect(kt.contains('"hasSelectedVideoTrack"'), isTrue);
  });

  test('estado Media3 distingue rádio de faixa deselecionada', () {
    final radio = Media3PlayerState.fromMap({
      'playing': true,
      'tracksIncluded': true,
      'videoTracks': const [],
      'audioTracks': const [],
      'subtitleTracks': const [],
      'hasVideoTrack': false,
      'hasSelectedVideoTrack': false,
    });
    // A lista da UI tem "auto" mesmo sem vídeo; a vigia usa
    // o campo nativo, então rádio não vira vídeo preto.
    expect(radio.tracks.video, isNotEmpty);
    expect(radio.hasVideoTrack, isFalse);
    final deselected = Media3PlayerState.fromMap({
      'playing': true,
      'tracksIncluded': false,
      'hasVideoTrack': true,
      'hasSelectedVideoTrack': false,
    }, previous: radio);
    expect(deselected.hasVideoTrack, isTrue);
    expect(deselected.hasSelectedVideoTrack, isFalse);
  });

  test('vídeo preto com áudio é falha nomeada, rádio não', () {
    expect(
      blackVideoFailure(
        playing: true,
        firstFrameRendered: false,
        hasVideoTrack: true,
        playingFor: const Duration(seconds: 10),
      ),
      isTrue,
    );
    expect(
      blackVideoFailure(
        playing: true,
        firstFrameRendered: false,
        hasVideoTrack: false,
        playingFor: const Duration(minutes: 5),
      ),
      isFalse,
    );
    expect(
      blackVideoFailure(
        playing: true,
        firstFrameRendered: true,
        hasVideoTrack: true,
        playingFor: const Duration(minutes: 5),
      ),
      isFalse,
    );
    expect(
      blackVideoFailure(
        playing: false,
        firstFrameRendered: false,
        hasVideoTrack: true,
        playingFor: const Duration(minutes: 5),
      ),
      isFalse,
    );
    // VOD com faixa de vídeo deselecionada/ausente também é
    // falha: áudio tocando não prova reprodução.
    expect(
      blackVideoFailure(
        playing: true,
        firstFrameRendered: false,
        hasVideoTrack: false,
        expectedVideo: true,
        playingFor: const Duration(seconds: 10),
      ),
      isTrue,
    );
  });
}

void diagnosticCapabilitiesGuards() {
  test('diagnóstico leva capacidade completa do aparelho', () {
    const caps = DeviceCapabilities(
      videoCodecMaxHeight: {'video/avc': 2048},
      audioCodecs: {'audio/mp4a-latm'},
      hdrTypes: {'hdr10', 'hlg'},
      displayWidth: 1920,
      displayHeight: 1080,
      decoderDetails: [
        'c2.android.aac.decoder [sw] audio/mp4a-latm · canais até 6',
        'OMX.vendor.avc [hw+vendor] video/avc · perfil/nível p8/l1024 · '
            'fps@1080p 1-60 · instâncias 2 · cor YUV420SP,Surface',
      ],
      displayModes: ['1920x1080@60Hz'],
      hdrDetails: 'tipos hdr10/hlg · luminância desejada máx 1000 nits',
      apiLevel: 30,
      abis: ['armeabi-v7a'],
      ramTotalMb: 917,
      ramAvailableMb: 122,
      lowRamDevice: true,
    );
    final line = caps.line;
    expect(line, contains('aparelho: API 30 · ABI armeabi-v7a'));
    expect(line, contains('RAM 122/917 MB livres · low-RAM'));
    expect(line, contains('tela modos: 1920x1080@60Hz'));
    expect(line, contains('HDR tela: tipos hdr10/hlg'));
    expect(line, contains('decoders do aparelho (2):'));
    expect(line, contains('perfil/nível p8/l1024'));
    expect(line, contains('fps@1080p 1-60'));
    final kt = File(
      'android/app/src/main/kotlin/br/tavernadopote/poteplay/'
      'MainActivity.kt',
    ).readAsStringSync();
    for (final token in [
      'decoderDetails',
      'profileLevels',
      'maxSupportedInstances',
      'getSupportedFrameRatesFor',
      'supportedSampleRateRanges',
      'desiredMaxLuminance',
      'Build.SUPPORTED_ABIS',
    ]) {
      expect(kt.contains(token), isTrue, reason: token);
    }
  });
}
