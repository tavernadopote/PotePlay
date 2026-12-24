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
