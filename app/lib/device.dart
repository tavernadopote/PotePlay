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
