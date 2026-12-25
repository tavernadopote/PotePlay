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

  bool supportsVideoCodec(String mime) =>
      !known || videoCodecMaxHeight.containsKey(mime);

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
              'teto padrão ${resolutionCeilingHeight}p · '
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
      return DeviceCapabilities(
        videoCodecMaxHeight: video,
        audioCodecs: strings(m['audioCodecs']),
        hdrTypes: strings(m['hdrTypes']),
        displayWidth: (m['displayWidth'] as num?)?.toInt() ?? 0,
        displayHeight: (m['displayHeight'] as num?)?.toInt() ?? 0,
        decoderDetails: stringList(m['decoderDetails']),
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
