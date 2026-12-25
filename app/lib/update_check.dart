import 'dart:convert';
import 'dart:io' show Directory, File, Platform;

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
/// Revisão pequena com letra (regra Leandro 24/12/2026):
/// correção pequena da mesma versão ganha letra — 0.2.4a,
/// 0.2.4b, até 0.2.4c (3 correções); depois sobe o patch.
class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(this.parts, {this.unstable = false, this.revision = 0});

  final List<int> parts;
  final bool unstable;

  /// 0 = sem letra, 1 = a, 2 = b, 3 = c.
  final int revision;

  static ReleaseVersion? parse(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
    final unstable = s.endsWith('-instavel');
    if (unstable) s = s.substring(0, s.length - '-instavel'.length);
    var revision = 0;
    if (s.isNotEmpty) {
      final last = s.codeUnitAt(s.length - 1);
      if (last >= 0x61 && last <= 0x63) {
        revision = last - 0x60;
        s = s.substring(0, s.length - 1);
      }
    }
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
    return ReleaseVersion(parts, unstable: unstable, revision: revision);
  }

  @override
  int compareTo(ReleaseVersion other) {
    for (var i = 0; i < 3; i++) {
      final c = parts[i].compareTo(other.parts[i]);
      if (c != 0) return c;
    }
    final r = revision.compareTo(other.revision);
    if (r != 0) return r;
    // Mesma base: estável é mais nova que a instável dela.
    if (unstable == other.unstable) return 0;
    return unstable ? -1 : 1;
  }

  bool operator >(ReleaseVersion other) => compareTo(other) > 0;

  String get label =>
      '${parts.join('.')}${revision == 0 ? '' : String.fromCharCode(0x60 + revision)}'
      '${unstable ? '-instavel' : ''}';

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
    final p =
        platform ??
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
        assets.add(UpdateAsset(name, url, (a['size'] as num?)?.toInt() ?? 0));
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
    await p.setInt(_lastKey, (now ?? DateTime.now()).millisecondsSinceEpoch);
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

/// O que o popup faz ao confirmar, por plataforma: Android
/// baixa e abre o instalador por cima; PC/Windows só avisa e
/// abre a release (troca automática não sobrescreve o app
/// rodando).
enum UpdateConfirmAction { downloadAndInstall, openRelease }

UpdateConfirmAction updateConfirmAction({String? platform}) {
  final p =
      platform ??
      (Platform.isAndroid
          ? 'android'
          : Platform.isWindows
          ? 'windows'
          : 'linux');
  return p == 'android'
      ? UpdateConfirmAction.downloadAndInstall
      : UpdateConfirmAction.openRelease;
}

/// Baixa o asset para [directory] com progresso, via `.part`
/// + rename: instalador nunca vê arquivo pela metade. Se o
/// tamanho da release é conhecido, divergência = falha.
Future<File> downloadUpdateAsset(
  UpdateAsset asset, {
  required Directory directory,
  http.Client? client,
  void Function(double? fraction)? onProgress,
}) async {
  final own = client == null;
  final c = client ?? http.Client();
  try {
    await directory.create(recursive: true);
    final safeName = asset.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final target = File('${directory.path}/$safeName');
    final part = File('${target.path}.part');
    if (await part.exists()) await part.delete();
    final request = http.Request('GET', Uri.parse(asset.url))
      ..headers['User-Agent'] = appUserAgent;
    final response = await c.send(request).timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw StateError('download HTTP ${response.statusCode}');
    }
    final total =
        response.contentLength ?? (asset.size > 0 ? asset.size : null);
    var received = 0;
    final sink = part.openWrite();
    try {
      await for (final chunk in response.stream) {
        received += chunk.length;
        sink.add(chunk);
        onProgress?.call(total == null || total == 0 ? null : received / total);
      }
    } finally {
      await sink.close();
    }
    if (asset.size > 0 && received != asset.size) {
      await part.delete();
      throw StateError('download incompleto: $received/${asset.size}');
    }
    if (await target.exists()) await target.delete();
    return await part.rename(target.path);
  } finally {
    if (own) c.close();
  }
}

/// Abre o instalador do sistema sobre o APK baixado (instala
/// por cima, mesma assinatura + versionCode maior). Retorna
/// 'installer', 'permission' (abriu Ajustes pra permitir
/// instalar) ou null em falha/fora do Android.
Future<String?> installAndroidUpdate(File apk) async {
  if (!Platform.isAndroid) return null;
  try {
    return await const MethodChannel('poteplay/device')
        .invokeMethod<String>('installApk', apk.path);
  } catch (_) {
    return null;
  }
}

/// Pasta de cache do app pra guardar o APK da atualização.
Future<Directory?> updateDownloadDirectory() async {
  try {
    final cache = await const MethodChannel('poteplay/storage')
        .invokeMethod<String>('cacheDir');
    if (cache == null || cache.isEmpty) return null;
    return Directory('$cache/updates');
  } catch (_) {
    return null;
  }
}

/// Changelog de uma release publicada (janela de novidades).
class ReleaseChangelog {
  const ReleaseChangelog({
    required this.version,
    required this.unstable,
    required this.notes,
    required this.pageUrl,
  });
  final String version;
  final bool unstable;
  final String notes;
  final String pageUrl;

  /// É a versão instalada agora? (marcador "versão atual")
  bool get isCurrent => version == appVersion;
}

/// Releases publicadas, mais nova primeiro (0.1.4).
Future<List<ReleaseChangelog>> fetchReleaseChangelogs({
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  try {
    final resp = await c
        .get(
          Uri.parse(updateReleasesUrl),
          headers: {'User-Agent': appUserAgent},
        )
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) return const [];
    final raw = jsonDecode(resp.body);
    if (raw is! List) return const [];
    final out = <ReleaseChangelog>[];
    for (final e in raw.whereType<Map>()) {
      final tag = '${e['tag_name'] ?? ''}';
      final v = ReleaseVersion.parse(tag);
      if (v == null) continue;
      out.add(
        ReleaseChangelog(
          version: v.parts.join('.'),
          unstable: v.unstable || e['prerelease'] == true,
          notes: '${e['body'] ?? ''}'.trim(),
          pageUrl: '${e['html_url'] ?? ''}',
        ),
      );
    }
    return out;
  } catch (_) {
    return const [];
  } finally {
    if (client == null) c.close();
  }
}
