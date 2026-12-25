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
  });

  /// MIME de vídeo -> altura máxima do decoder (ex.:
  /// 'video/avc' -> 1080, 'video/hevc' -> 2160).
  final Map<String, int> videoCodecMaxHeight;
  final Set<String> audioCodecs;

  /// 'hdr10', 'dolbyVision', 'hlg', 'hdr10Plus'.
  final Set<String> hdrTypes;

  bool get known => videoCodecMaxHeight.isNotEmpty;

  /// Maior altura que algum decoder de vídeo aguenta.
  int get maxVideoHeight => videoCodecMaxHeight.values.fold(
    0,
    (a, b) => b > a ? b : a,
  );

  bool supportsVideoCodec(String mime) =>
      !known || videoCodecMaxHeight.containsKey(mime);

  bool get supportsHdr10 => hdrTypes.contains('hdr10');
  bool get supportsDolbyVision => hdrTypes.contains('dolbyVision');

  String get line {
    if (!known) return 'capacidade de mídia: sem leitura';
    final codecs = videoCodecMaxHeight.entries
        .map((e) => '${e.key.replaceFirst('video/', '')} até ${e.value}p')
        .join(', ');
    final hdr = hdrTypes.isEmpty ? 'sem HDR' : hdrTypes.join('/');
    return 'capacidade de mídia: $codecs · $hdr';
  }
}

extension DeviceBridgeCapabilities on DeviceBridge {
  static Future<DeviceCapabilities> mediaCapabilities() async {
    if (!Platform.isAndroid) return const DeviceCapabilities();
    try {
      final m = await DeviceBridge._channel
          .invokeMapMethod<String, dynamic>('mediaCapabilities');
      if (m == null) return const DeviceCapabilities();
      final video = <String, int>{};
      final rawVideo = m['videoCodecs'];
      if (rawVideo is Map) {
        rawVideo.forEach((k, v) {
          if (k is String && v is num) video[k] = v.toInt();
        });
      }
      Set<String> strings(Object? raw) => raw is List
          ? {for (final e in raw) if (e is String) e}
          : const {};
      return DeviceCapabilities(
        videoCodecMaxHeight: video,
        audioCodecs: strings(m['audioCodecs']),
        hdrTypes: strings(m['hdrTypes']),
      );
    } catch (_) {
      return const DeviceCapabilities();
    }
  }
}
