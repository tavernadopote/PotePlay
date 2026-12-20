import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/services.dart' show MethodChannel;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';

/// Verificador de atualização via GitHub Releases (Leandro,
/// 19/12/2026, antes da tag 0.1.0): estável = release normal,
/// instável = pre-release com tag `-instavel`. Sem token
/// embutido — repo público, consulta anônima com cache local.
/// Desenho completo em docs/canais-atualizacao.md.

const String updateReleasesUrl =
    'https://api.github.com/repos/tavernadopote/PotePlay/releases?per_page=20';

/// Versão comparável: 0.1.3-instavel vira (0,1,3,instável).
class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(this.parts, {this.unstable = false});

  final List<int> parts;
  final bool unstable;

  static ReleaseVersion? parse(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
    final unstable = s.endsWith('-instavel');
    if (unstable) s = s.substring(0, s.length - '-instavel'.length);
    final bits = s.split('.');
    if (bits.length < 2 || bits.length > 3) return null;
    final parts = <int>[];
    for (final b in bits) {
      final n = int.tryParse(b);
      if (n == null || n < 0) return null;
      parts.add(n);
    }
    while (parts.length < 3) {
      parts.add(0);
    }
    return ReleaseVersion(parts, unstable: unstable);
  }

  @override
  int compareTo(ReleaseVersion other) {
    for (var i = 0; i < 3; i++) {
      final c = parts[i].compareTo(other.parts[i]);
      if (c != 0) return c;
    }
    // Mesma base: estável é mais nova que a instável dela.
    if (unstable == other.unstable) return 0;
    return unstable ? -1 : 1;
  }

  bool operator >(ReleaseVersion other) => compareTo(other) > 0;

  String get label =>
      '${parts.join('.')}${unstable ? '-instavel' : ''}';

  @override
  String toString() => label;
}

class UpdateAsset {
  const UpdateAsset(this.name, this.url, this.size);
  final String name;
  final String url;
  final int size;
}

class AvailableUpdate {
  const AvailableUpdate({
    required this.version,
    required this.unstable,
    required this.notes,
    required this.pageUrl,
    required this.assets,
  });

  final ReleaseVersion version;
  final bool unstable;
  final String notes;
  final String pageUrl;
  final List<UpdateAsset> assets;

  /// Arquivo certo desta plataforma, pelo nome padronizado
  /// (`PotePlay-VERSAO-PLATAFORMA`); nomes genéricos
  /// antigos entram como reserva.
  UpdateAsset? assetFor({String? platform, String? arch}) {
    final p = platform ??
        (Platform.isAndroid
            ? 'android'
            : Platform.isWindows
            ? 'windows'
            : 'linux');
    bool has(String needle) =>
        assets.any((a) => a.name.toLowerCase().contains(needle));
    UpdateAsset? pick(bool Function(String name) test) {
      for (final a in assets) {
        if (test(a.name.toLowerCase())) return a;
      }
      return null;
    }

    switch (p) {
      case 'android':
        // TV TCL é armeabi-v7a; celular moderno, arm64-v8a.
        final want = arch ?? 'arm64-v8a';
        // Com ABI conhecida, nunca entregar outra arquitetura:
        // APK errado não instala/atualiza na TV.
        if (arch != null) {
          return pick((n) => n.endsWith('.apk') && n.contains(want));
        }
        return pick((n) => n.endsWith('.apk') && n.contains(want)) ??
            pick((n) => n.endsWith('.apk'));
      case 'windows':
        return pick((n) => n.contains('windows') && n.endsWith('.zip')) ??
            pick((n) => n.endsWith('.zip'));
      default:
        if (!has('appimage')) return null;
        return pick((n) => n.contains('linux') && n.endsWith('.appimage')) ??
            pick((n) => n.endsWith('.appimage'));
    }
  }
}

/// Escolhe a release mais nova acima da versão atual.
/// Canal estável ignora pre-release; com [includeUnstable]
/// elas entram. Rascunho nunca conta.
AvailableUpdate? pickUpdate(
  List<dynamic> releases, {
  required bool includeUnstable,
  String current = appVersion,
}) {
  final cur = ReleaseVersion.parse(current);
  if (cur == null) return null;
  AvailableUpdate? best;
  for (final raw in releases) {
    if (raw is! Map) continue;
    if (raw['draft'] == true) continue;
    final pre = raw['prerelease'] == true;
    final tag = raw['tag_name']?.toString() ?? '';
    final version = ReleaseVersion.parse(tag);
    if (version == null) continue;
    final unstable = pre || version.unstable;
    if (unstable && !includeUnstable) continue;
    if (!(version > cur)) continue;
    if (best != null && !(version > best.version)) continue;
    final assets = <UpdateAsset>[];
    final rawAssets = raw['assets'];
    if (rawAssets is List) {
      for (final a in rawAssets) {
        if (a is! Map) continue;
        final name = a['name']?.toString() ?? '';
        final url = a['browser_download_url']?.toString() ?? '';
        if (name.isEmpty || url.isEmpty) continue;
        assets.add(
          UpdateAsset(name, url, (a['size'] as num?)?.toInt() ?? 0),
        );
      }
    }
    best = AvailableUpdate(
      version: version,
      unstable: unstable,
      notes: (raw['body']?.toString() ?? '').trim(),
      pageUrl: raw['html_url']?.toString() ?? '',
      assets: assets,
    );
  }
  return best;
}

/// ABI Android preferida do aparelho (TV=armeabi-v7a,
/// celular=arm64-v8a). Fora do Android/falha: null.
Future<String?> currentAndroidArch() async {
  if (!Platform.isAndroid) return null;
  try {
    final abis = await const MethodChannel('poteplay/device')
        .invokeListMethod<String>('supportedAbis');
    if (abis == null || abis.isEmpty) return null;
    // SUPPORTED_ABIS vem em ordem de preferência do aparelho.
    return abis.first;
  } catch (_) {
    return null;
  }
}

enum UpdateCheckStatus { updateAvailable, upToDate, failed }

class UpdateCheckResult {
  const UpdateCheckResult(this.status, [this.update]);
  final UpdateCheckStatus status;
  final AvailableUpdate? update;
}

/// Consulta as releases. Falha (offline, limite do GitHub,
/// repo ainda privado) vira [UpdateCheckStatus.failed] —
/// quem chama decide silêncio (automático) ou aviso (manual).
Future<UpdateCheckResult> checkForUpdate({
  required bool includeUnstable,
  http.Client? client,
  String current = appVersion,
}) async {
  final own = client == null;
  final c = client ?? http.Client();
  try {
    final resp = await c
        .get(
          Uri.parse(updateReleasesUrl),
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': appUserAgent,
          },
        )
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) {
      return const UpdateCheckResult(UpdateCheckStatus.failed);
    }
    final decoded = jsonDecode(resp.body);
    if (decoded is! List) {
      return const UpdateCheckResult(UpdateCheckStatus.failed);
    }
    final update = pickUpdate(
      decoded,
      includeUnstable: includeUnstable,
      current: current,
    );
    return update == null
        ? const UpdateCheckResult(UpdateCheckStatus.upToDate)
        : UpdateCheckResult(UpdateCheckStatus.updateAvailable, update);
  } catch (_) {
    return const UpdateCheckResult(UpdateCheckStatus.failed);
  } finally {
    if (own) c.close();
  }
}

/// Cache do automático: no máximo 1 consulta a cada 12h e
/// aviso dispensado por versão não volta a incomodar.
class UpdateAutoCheck {
  static const _lastKey = 'update_last_auto_check_ms';
  static const _dismissedKey = 'update_dismissed_version';
  static const interval = Duration(hours: 12);

  static Future<bool> due({DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    final last = p.getInt(_lastKey);
    if (last == null) return true;
    final at = now ?? DateTime.now();
    return at.millisecondsSinceEpoch - last >= interval.inMilliseconds;
  }

  static Future<void> markChecked({DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(
      _lastKey,
      (now ?? DateTime.now()).millisecondsSinceEpoch,
    );
  }

  static Future<bool> wasDismissed(String versionLabel) async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_dismissedKey) == versionLabel;
  }

  static Future<void> dismiss(String versionLabel) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_dismissedKey, versionLabel);
  }
}
