import 'dart:io';

import 'package:flutter/services.dart';

/// Ponte com o aparelho Android (canal `poteplay/device`):
/// é TV? e volume do sistema. Fora do Android, tudo cai no
/// comportamento de PC (não é TV, volume separado).
class DeviceBridge {
  static const _channel = MethodChannel('poteplay/device');

  /// Android TV de verdade (UiMode/leanback). Chamado uma vez
  /// na abertura; layout Automático numa TV vira layout TV.
  static Future<bool> isTv() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isTv') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Resumo do aparelho pro relatório de erro opt-in:
  /// fabricante/modelo, Android, ABI, RAM e se é TV. Sem
  /// serial, sem ID, sem nome do dono. Fora do Android,
  /// sistema/versão do Dart.
  static Future<String> deviceInfo() async {
    if (!Platform.isAndroid) {
      return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    }
    try {
      final info = await _channel.invokeMethod<String>('deviceInfo');
      if (info != null && info.isNotEmpty) return info;
    } catch (_) {}
    return 'Android ${Platform.operatingSystemVersion}';
  }

  static Future<DeviceMemory> memoryInfo() async {
    if (!Platform.isAndroid) return const DeviceMemory();
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('memoryInfo');
      if (m != null) {
        return DeviceMemory(
          totalMb: (m['totalMb'] as num?)?.toInt() ?? 0,
          availableMb: (m['availableMb'] as num?)?.toInt() ?? 0,
          lowMemory: m['lowMemory'] == true,
          lowRamDevice: m['lowRamDevice'] == true,
        );
      }
    } catch (_) {}
    return const DeviceMemory();
  }

  /// Volume de mídia do aparelho, 0–100. Null fora do Android
  /// ou se o canal falhar (player usa o volume próprio).
  static Future<double?> systemVolume() async {
    if (!Platform.isAndroid) return null;
    try {
      final v = await _channel.invokeMethod<num>('systemVolume');
      return v?.toDouble().clamp(0, 100);
    } catch (_) {
      return null;
    }
  }

  /// Ajusta o volume de mídia do aparelho (0–100) e devolve o
  /// valor real aplicado (o Android trabalha em degraus).
  static Future<double?> setSystemVolume(double percent) async {
    if (!Platform.isAndroid) return null;
    try {
      final v = await _channel.invokeMethod<num>(
        'setSystemVolume',
        percent.clamp(0, 100),
      );
      return v?.toDouble().clamp(0, 100);
    } catch (_) {
      return null;
    }
  }
}

/// RAM real do aparelho (total/livre) pra gerenciar conforme
/// a capacidade: apertar só onde precisa, liberar antes do
/// vídeo e restaurar depois — sem capar função nenhuma.
class DeviceMemory {
  const DeviceMemory({
    this.totalMb = 0,
    this.availableMb = 0,
    this.lowMemory = false,
    this.lowRamDevice = false,
  });
  final int totalMb;
  final int availableMb;
  final bool lowMemory;
  final bool lowRamDevice;

  /// TV fraca de verdade (TCL do Leandro: 917 MB). Desconhecido
  /// (0) não condena: quem chama decide pelo contexto.
  bool get weak => lowRamDevice || (totalMb > 0 && totalMb <= 1280);

  /// Livre apertado agora: hora de liberar cache e preferir
  /// fonte mais leve; com folga, nada é cortado.
  bool get tight => lowMemory || (availableMb > 0 && availableMb < 180);
}

/// Um decoder real do aparelho, lido do MediaCodecList sem
/// instanciar nada. É a unidade do sistema inteligente de
/// codecs: nome/família, hardware/software/vendor e limites
/// decidem a rota antes de a fonte ser tentada.
class DeviceDecoder {
  const DeviceDecoder({
    required this.name,
    required this.mime,
    this.canonicalName = '',
    this.alias = false,
    this.hardware = false,
    this.softwareOnly = false,
    this.vendor = false,
    this.maxWidth = 0,
    this.maxHeight = 0,
    this.fps720,
    this.fps1080,
    this.bitrateMax = 0,
    this.profiles = const [],
    this.adaptive = false,
    this.tunneling = false,
    this.secure = false,
    this.maxInstances = 0,
    this.audioMaxChannels = 0,
    this.audioSampleRateMax = 0,
  });

  final String name;
  final String mime;
  final String canonicalName;
  final bool alias;
  final bool hardware;
  final bool softwareOnly;
  final bool vendor;
  final int maxWidth;
  final int maxHeight;
  final double? fps720;
  final double? fps1080;
  final int bitrateMax;
  final List<String> profiles;
  final bool adaptive;
  final bool tunneling;
  final bool secure;
  final int maxInstances;
  final int audioMaxChannels;
  final int audioSampleRateMax;

  bool get platformSoftware {
    final lower = name.toLowerCase();
    return lower.startsWith('c2.android.') || lower.startsWith('omx.google.');
  }

  bool get software => softwareOnly || platformSoftware;

  /// Família de SoC/TV reconhecida pelo nome. Só desempate:
  /// vendor novo entra pela flag, sem precisar estar aqui.
  bool get knownVendorFamily {
    final lower = name.toLowerCase();
    const prefixes = [
      'omx.ms.',
      'c2.ms.',
      'omx.mstar.',
      'c2.mstar.',
      'omx.mtk.',
      'c2.mtk.',
      'omx.amlogic.',
      'c2.amlogic.',
      'omx.rk.',
      'c2.rk.',
      'omx.rockchip.',
      'c2.rockchip.',
      'omx.qcom.',
      'c2.qti.',
      'omx.qti.',
      'omx.exynos.',
      'c2.exynos.',
      'omx.hisi.',
      'c2.hisi.',
      'omx.hisilicon.',
      'c2.hisilicon.',
      'omx.nvidia.',
      'c2.nvidia.',
      'omx.intel.',
      'c2.intel.',
      'omx.broadcom.',
      'c2.broadcom.',
      'omx.brcm.',
      'c2.brcm.',
      'omx.realtek.',
      'c2.realtek.',
      'omx.rtk.',
      'c2.rtk.',
      'omx.novatek.',
      'c2.novatek.',
      'omx.sprd.',
      'c2.sprd.',
      'omx.unisoc.',
      'c2.unisoc.',
      'omx.tcl.',
      'c2.tcl.',
      'omx.skyworth.',
      'c2.skyworth.',
      'omx.cvte.',
      'c2.cvte.',
      'omx.mediatek.',
      'c2.mediatek.',
      'c2.google.',
    ];
    return prefixes.any(lower.startsWith);
  }

  /// Menor é melhor. Mesma escada do CodecPolicy nativo:
  /// hardware vendor, hardware plataforma, vendor provável,
  /// plataforma, software vendor, software plataforma.
  int get priorityTier {
    if (software) return (vendor || knownVendorFamily) ? 5 : 6;
    if (hardware && knownVendorFamily) return 0;
    if (hardware && vendor) return 1;
    if (hardware) return 2;
    if (vendor || knownVendorFamily) return 3;
    return 4;
  }

  String get routeLabel => switch (priorityTier) {
    0 || 1 => 'hardware do fabricante',
    2 => 'hardware da plataforma',
    3 => 'fabricante (hardware provável)',
    4 => 'plataforma',
    5 => 'software do fabricante',
    _ => 'software da plataforma',
  };

  /// Altura útil sem acreditar em teto absurdo declarado
  /// (32768p já apareceu em TV antiga).
  int get saneMaxHeight => maxHeight > 4320 ? 4320 : maxHeight;
}

enum CodecRoute {
  vendorHardware,
  platformHardware,
  vendorProbable,
  platform,
  vendorSoftware,
  platformSoftware,
  ffmpegOnly,
  unsupported,
  unknown,
}

extension CodecRouteLabel on CodecRoute {
  String get label => switch (this) {
    CodecRoute.vendorHardware => 'hardware do fabricante',
    CodecRoute.platformHardware => 'hardware da plataforma',
    CodecRoute.vendorProbable => 'fabricante (hardware provável)',
    CodecRoute.platform => 'plataforma',
    CodecRoute.vendorSoftware => 'software do fabricante',
    CodecRoute.platformSoftware => 'software da plataforma',
    CodecRoute.ffmpegOnly => 'FFmpeg do pacote (sem MediaCodec)',
    CodecRoute.unsupported => 'sem decoder',
    CodecRoute.unknown => 'sem leitura do aparelho',
  };
}

/// Áudio que a extensão FFmpeg do pacote decodifica quando o
/// aparelho não tem MediaCodec. Fora desta lista e sem
/// decoder do aparelho, a fonte não tem rota de áudio.
const ffmpegAudioMimes = {
  'audio/mp4a-latm',
  'audio/aac',
  'audio/ac3',
  'audio/eac3',
  'audio/vnd.dts',
  'audio/vnd.dts.hd',
  'audio/true-hd',
  'audio/flac',
  'audio/mpeg',
  'audio/alac',
  'audio/mlp',
  'audio/g711-alaw',
  'audio/g711-mlaw',
};

/// Capacidade real de mídia do aparelho (decoder/HDR), lida
/// uma vez na abertura pelo canal nativo. Desconhecida (PC,
/// falha de leitura) não condena nada: tudo segue como antes.
/// Conhecida, manda no teto: opção de qualidade acima do
/// aparelho nasce desativada e fonte automática com codec/HDR
/// sem suporte nem entra na fila (manual continua mostrando).
class DeviceCapabilities {
  const DeviceCapabilities({
    this.videoCodecMaxHeight = const {},
    this.audioCodecs = const {},
    this.hdrTypes = const {},
    this.displayWidth = 0,
    this.displayHeight = 0,
    this.decoderDetails = const [],
    this.decoders = const [],
    this.displayModes = const [],
    this.hdrDetails = '',
    this.apiLevel = 0,
    this.abis = const [],
    this.ramTotalMb = 0,
    this.ramAvailableMb = 0,
    this.lowRamDevice = false,
  });

  /// MIME de vídeo -> altura máxima do decoder (ex.:
  /// 'video/avc' -> 1080, 'video/hevc' -> 2160).
  final Map<String, int> videoCodecMaxHeight;
  final Set<String> audioCodecs;

  /// 'hdr10', 'dolbyVision', 'hlg', 'hdr10Plus'.
  final Set<String> hdrTypes;

  /// Resolução física máxima da tela, lida dos modos do
  /// display Android. Zero = sem leitura (PC/falha): não corta.
  final int displayWidth;
  final int displayHeight;

  /// Leitura completa, uma linha por decoder/MIME, montada no
  /// nativo sem instanciar decoder: nome, hw/sw/vendor,
  /// perfil/nível, resolução, fps, bitrate, instâncias, cor,
  /// recursos e limites de áudio. É diagnóstico e base pra
  /// decidir o que falta trazer dentro do app; a decisão
  /// rápida continua nos mapas resumidos acima.
  final List<String> decoderDetails;
  final List<DeviceDecoder> decoders;
  final List<String> displayModes;
  final String hdrDetails;
  final int apiLevel;
  final List<String> abis;
  final int ramTotalMb;
  final int ramAvailableMb;
  final bool lowRamDevice;

  bool get known => videoCodecMaxHeight.isNotEmpty || displayHeight > 0;

  /// Maior altura que algum decoder de vídeo aguenta.
  int get maxVideoHeight =>
      videoCodecMaxHeight.values.fold(0, (a, b) => b > a ? b : a);

  /// Maior altura de vídeo por HARDWARE. Software não libera
  /// teto em TV: decoder de CPU declarando 1080p não torna
  /// 1080p seguro na TCL. Sem inventário estruturado, cai no
  /// mapa resumido antigo.
  int get maxHardwareVideoHeight {
    if (decoders.isEmpty) return maxVideoHeight;
    return decoders
        .where((d) => d.mime.startsWith('video/') && !d.software)
        .fold(0, (a, d) => d.saneMaxHeight > a ? d.saneMaxHeight : a);
  }

  List<DeviceDecoder> decodersFor(String mime) {
    final list = decoders.where((d) => d.mime == mime).toList()
      ..sort((a, b) {
        final byTier = a.priorityTier.compareTo(b.priorityTier);
        if (byTier != 0) return byTier;
        return b.saneMaxHeight.compareTo(a.saneMaxHeight);
      });
    return list;
  }

  DeviceDecoder? bestDecoderFor(String mime) {
    final list = decodersFor(mime);
    return list.isEmpty ? null : list.first;
  }

  bool supportsHardwareVideoCodec(String mime) =>
      decodersFor(mime).any((d) => !d.software);

  int hardwareVideoCodecMaxHeight(String mime) =>
      decodersFor(mime)
          .where((d) => !d.software)
          .fold(0, (a, d) => d.saneMaxHeight > a ? d.saneMaxHeight : a);

  /// Rota que este codec tomaria neste aparelho, na ordem
  /// inteligente: hardware vendor, hardware plataforma,
  /// software MediaCodec e só então FFmpeg (áudio) quando
  /// não há MediaCodec nenhum.
  CodecRoute codecRoute(String mime) {
    if (decoders.isEmpty && !known) return CodecRoute.unknown;
    final best = bestDecoderFor(mime);
    if (best != null) {
      return switch (best.priorityTier) {
        0 || 1 => CodecRoute.vendorHardware,
        2 => CodecRoute.platformHardware,
        3 => CodecRoute.vendorProbable,
        4 => CodecRoute.platform,
        5 => CodecRoute.vendorSoftware,
        _ => CodecRoute.platformSoftware,
      };
    }
    if (ffmpegAudioMimes.contains(mime)) return CodecRoute.ffmpegOnly;
    return CodecRoute.unsupported;
  }

  String codecLadderLine(String label, String mime) {
    final list = decodersFor(mime);
    if (list.isEmpty) {
      return '$label: ${codecRoute(mime).label}';
    }
    final names = list.map((d) => '${d.name} (${d.routeLabel})').join(' > ');
    final ffmpeg = ffmpegAudioMimes.contains(mime) ? ' > FFmpeg do pacote' : '';
    return '$label: $names$ffmpeg';
  }

  /// Altura útil de vídeo da tela: o lado menor. Numa TV
  /// 1920×1080 são 1080; num celular 1080×2400 deitado,
  /// também 1080 — a altura do vídeo é o lado curto.
  int get displayVideoHeight {
    if (displayWidth <= 0 || displayHeight <= 0) return 0;
    return displayWidth < displayHeight ? displayWidth : displayHeight;
  }

  /// Teto padrão de resolução (Leandro, 25/12/2026): a tela
  /// manda — fonte acima dela não ganha nada e só pesa. Se o
  /// decoder aguenta menos que a tela, ele vira o teto. Sem
  /// leitura nenhuma, zero = sem teto. Opções avançadas
  /// desbloqueiam ligar qualidade maior na mão.
  int get resolutionCeilingHeight {
    final display = displayVideoHeight;
    final decoder = maxVideoHeight;
    if (display > 0 && decoder > 0) {
      return display < decoder ? display : decoder;
    }
    return display > 0 ? display : decoder;
  }

  /// Teto da FONTE, separado do teto da tela. Em TV Android é
  /// comum a interface/framebuffer nascer em 1280×720 mesmo
  /// com decoder de hardware capaz de 1920×1088 e saída que
  /// reduz a imagem: usar a UI como teto anulava o 1080p com
  /// folga e bloqueava até a escolha manual na TCL. Nesse
  /// caso específico o decoder manda até 1080p; tela maior
  /// continua mandando (não libera 4K numa TV 1080p só porque
  /// o decoder declara mais), e decoder menor continua teto.
  int sourceCeilingHeight({required bool tv}) {
    final display = displayVideoHeight;
    final decoder = tv ? maxHardwareVideoHeight : maxVideoHeight;
    if (tv && display > 0 && display <= 720 && decoder >= 1080) {
      return 1080;
    }
    return resolutionCeilingHeight;
  }

  bool supportsVideoCodec(String mime) {
    if (decoders.isNotEmpty) return decodersFor(mime).isNotEmpty;
    return !known || videoCodecMaxHeight.containsKey(mime);
  }

  bool get supportsHdr10 => hdrTypes.contains('hdr10');
  bool get supportsDolbyVision => hdrTypes.contains('dolbyVision');

  String get line {
    if (!known && decoderDetails.isEmpty && apiLevel <= 0) {
      return 'capacidade de mídia: sem leitura';
    }
    final codecs = videoCodecMaxHeight.entries
        .map((e) => '${e.key.replaceFirst('video/', '')} até ${e.value}p')
        .join(', ');
    final hdr = hdrTypes.isEmpty ? 'sem HDR' : hdrTypes.join('/');
    final display = displayWidth > 0 && displayHeight > 0
        ? 'tela ${displayWidth}x$displayHeight · '
              'teto tela ${resolutionCeilingHeight}p · '
              'teto fonte TV ${sourceCeilingHeight(tv: true)}p · '
        : '';
    final lines = <String>['capacidade de mídia: $display$codecs · $hdr'];
    if (apiLevel > 0 || abis.isNotEmpty || ramTotalMb > 0) {
      lines.add(
        'aparelho: API $apiLevel · ABI ${abis.join(', ')} · '
        'RAM $ramAvailableMb/$ramTotalMb MB livres'
        '${lowRamDevice ? ' · low-RAM' : ''}',
      );
    }
    if (displayModes.isNotEmpty) {
      lines.add('tela modos: ${displayModes.join(', ')}');
    }
    if (hdrDetails.isNotEmpty) lines.add('HDR tela: $hdrDetails');
    if (audioCodecs.isNotEmpty) {
      final audio = audioCodecs.toList()..sort();
      lines.add('áudio aparelho: ${audio.join(', ')}');
    }
    if (decoders.isNotEmpty) {
      lines.add('escada de codecs do aparelho:');
      for (final (label, mime) in const [
        ('AVC', 'video/avc'),
        ('HEVC', 'video/hevc'),
        ('VP9', 'video/x-vnd.on2.vp9'),
        ('AV1', 'video/av01'),
        ('AAC', 'audio/mp4a-latm'),
        ('AC3', 'audio/ac3'),
        ('EAC3', 'audio/eac3'),
        ('DTS', 'audio/vnd.dts'),
        ('TrueHD', 'audio/true-hd'),
      ]) {
        lines.add('- ${codecLadderLine(label, mime)}');
      }
    }
    if (decoderDetails.isNotEmpty) {
      lines.add('decoders do aparelho (${decoderDetails.length}):');
      lines.addAll(decoderDetails.map((d) => '- $d'));
    }
    return lines.join('\n');
  }
}

extension DeviceBridgeCapabilities on DeviceBridge {
  static Future<DeviceCapabilities> mediaCapabilities() async {
    if (!Platform.isAndroid) return const DeviceCapabilities();
    try {
      final m = await DeviceBridge._channel.invokeMapMethod<String, dynamic>(
        'mediaCapabilities',
      );
      if (m == null) return const DeviceCapabilities();
      final video = <String, int>{};
      final rawVideo = m['videoCodecs'];
      if (rawVideo is Map) {
        rawVideo.forEach((k, v) {
          if (k is String && v is num) video[k] = v.toInt();
        });
      }
      Set<String> strings(Object? raw) => raw is List
          ? {
              for (final e in raw)
                if (e is String) e,
            }
          : const {};
      List<String> stringList(Object? raw) => raw is List
          ? [
              for (final e in raw)
                if (e is String && e.isNotEmpty) e,
            ]
          : const [];
      DeviceDecoder? parseDecoder(Object? raw) {
        if (raw is! Map) return null;
        final name = raw['name'] as String? ?? '';
        final mime = raw['mime'] as String? ?? '';
        if (name.isEmpty || mime.isEmpty) return null;
        int intOf(String key) => (raw[key] as num?)?.toInt() ?? 0;
        double? doubleOf(String key) => (raw[key] as num?)?.toDouble();
        return DeviceDecoder(
          name: name,
          mime: mime,
          canonicalName: raw['canonicalName'] as String? ?? '',
          alias: raw['alias'] == true,
          hardware: raw['hardware'] == true,
          softwareOnly: raw['softwareOnly'] == true,
          vendor: raw['vendor'] == true,
          maxWidth: intOf('maxWidth'),
          maxHeight: intOf('maxHeight'),
          fps720: doubleOf('fps720'),
          fps1080: doubleOf('fps1080'),
          bitrateMax: intOf('bitrateMax'),
          profiles: stringList(raw['profiles']),
          adaptive: raw['adaptive'] == true,
          tunneling: raw['tunneling'] == true,
          secure: raw['secure'] == true,
          maxInstances: intOf('maxInstances'),
          audioMaxChannels: intOf('audioMaxChannels'),
          audioSampleRateMax: intOf('audioSampleRateMax'),
        );
      }

      final rawDecoders = m['decoderInventory'];
      final decoders = rawDecoders is List
          ? [for (final e in rawDecoders) ?parseDecoder(e)]
          : const <DeviceDecoder>[];
      return DeviceCapabilities(
        videoCodecMaxHeight: video,
        audioCodecs: strings(m['audioCodecs']),
        hdrTypes: strings(m['hdrTypes']),
        displayWidth: (m['displayWidth'] as num?)?.toInt() ?? 0,
        displayHeight: (m['displayHeight'] as num?)?.toInt() ?? 0,
        decoderDetails: stringList(m['decoderDetails']),
        decoders: decoders,
        displayModes: stringList(m['displayModes']),
        hdrDetails: m['hdrDetails'] as String? ?? '',
        apiLevel: (m['apiLevel'] as num?)?.toInt() ?? 0,
        abis: stringList(m['abis']),
        ramTotalMb: (m['ramTotalMb'] as num?)?.toInt() ?? 0,
        ramAvailableMb: (m['ramAvailableMb'] as num?)?.toInt() ?? 0,
        lowRamDevice: m['lowRamDevice'] == true,
      );
    } catch (_) {
      return const DeviceCapabilities();
    }
  }
}
