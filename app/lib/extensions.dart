import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'simkl.dart';

/// Extensões no protocolo de addon do Stremio.
///
/// O PotePlay não traz nenhuma extensão embutida nem loja própria:
/// o usuário instala pelo endereço do `manifest.json` e as fontes
/// vêm só do que ele instalou. O catálogo continua sendo o Simkl;
/// pra extensão a gente só traduz o título pro ID que ela entende
/// (imdb/kitsu, que o Simkl já entrega em `ids{}`).

/// Um recurso declarado no manifest: "stream" puro ou
/// {name: stream, types: [movie, series], idPrefixes: [tt, kitsu]}.
class AddonResource {
  const AddonResource({required this.name, this.types, this.idPrefixes});
  final String name;
  final List<String>? types;
  final List<String>? idPrefixes;

  factory AddonResource.fromJson(Object? j) {
    if (j is String) return AddonResource(name: j);
    final m = (j as Map).cast<String, dynamic>();
    List<String>? list(String k) => (m[k] as List?)?.map((e) => '$e').toList();
    return AddonResource(
      name: '${m['name'] ?? ''}',
      types: list('types'),
      idPrefixes: list('idPrefixes'),
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    if (types != null) 'types': types,
    if (idPrefixes != null) 'idPrefixes': idPrefixes,
  };

  bool supports(String type, String id) {
    if (types != null && types!.isNotEmpty && !types!.contains(type)) {
      return false;
    }
    if (idPrefixes != null && idPrefixes!.isNotEmpty) {
      return idPrefixes!.any((p) => id.startsWith(p));
    }
    return true;
  }
}

class AddonCatalog {
  const AddonCatalog({required this.type, required this.id, this.name});
  final String type;
  final String id;
  final String? name;

  factory AddonCatalog.fromJson(Map<String, dynamic> j) => AddonCatalog(
    type: '${j['type'] ?? ''}',
    id: '${j['id'] ?? ''}',
    name: j['name']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'type': type,
    'id': id,
    if (name != null) 'name': name,
  };
}

class AddonManifest {
  const AddonManifest({
    required this.id,
    required this.name,
    this.version,
    this.description,
    this.logo,
    this.types = const [],
    this.resources = const [],
    this.catalogs = const [],
    this.idPrefixes = const [],
  });

  final String id;
  final String name;
  final String? version;
  final String? description;
  final String? logo;
  final List<String> types;
  final List<AddonResource> resources;
  final List<AddonCatalog> catalogs;
  final List<String> idPrefixes;

  factory AddonManifest.fromJson(Map<String, dynamic> j) {
    final id = j['id']?.toString() ?? '';
    final name = j['name']?.toString() ?? '';
    if (id.isEmpty || name.isEmpty) {
      throw const FormatException(
        'Esse endereço não parece um manifest de extensão (sem id/nome).',
      );
    }
    return AddonManifest(
      id: id,
      name: name,
      version: j['version']?.toString(),
      description: j['description']?.toString(),
      logo: j['logo']?.toString(),
      types: ((j['types'] as List?) ?? const []).map((e) => '$e').toList(),
      resources: ((j['resources'] as List?) ?? const [])
          .map(AddonResource.fromJson)
          .toList(),
      catalogs: ((j['catalogs'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AddonCatalog.fromJson(e.cast<String, dynamic>()))
          .toList(),
      idPrefixes: ((j['idPrefixes'] as List?) ?? const [])
          .map((e) => '$e')
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (version != null) 'version': version,
    if (description != null) 'description': description,
    if (logo != null) 'logo': logo,
    'types': types,
    'resources': resources.map((r) => r.toJson()).toList(),
    'catalogs': catalogs.map((c) => c.toJson()).toList(),
    'idPrefixes': idPrefixes,
  };

  /// A extensão atende esse recurso/tipo/id? Manifest antigo pode só
  /// declarar resources como texto e idPrefixes na raiz.
  bool supports(String resource, String type, String id) {
    for (final r in resources) {
      if (r.name != resource) continue;
      if (r.types == null && r.idPrefixes == null) {
        if (types.isNotEmpty && !types.contains(type)) return false;
        if (idPrefixes.isNotEmpty && !idPrefixes.any((p) => id.startsWith(p))) {
          return false;
        }
        return true;
      }
      return r.supports(type, id);
    }
    // Sem declarar o recurso: catalogs implicam catalog.
    if (resource == 'catalog') return catalogs.isNotEmpty;
    return false;
  }
}

class InstalledAddon {
  InstalledAddon({
    required this.manifestUrl,
    required this.manifest,
    this.enabled = true,
  });

  /// URL completa do manifest.json; a base da extensão é o diretório.
  final String manifestUrl;
  AddonManifest manifest;
  bool enabled;

  String get baseUrl =>
      manifestUrl.substring(0, manifestUrl.length - 'manifest.json'.length);

  Map<String, dynamic> toJson() => {
    'manifestUrl': manifestUrl,
    'manifest': manifest.toJson(),
    'enabled': enabled,
  };

  factory InstalledAddon.fromJson(Map<String, dynamic> j) => InstalledAddon(
    manifestUrl: '${j['manifestUrl']}',
    manifest: AddonManifest.fromJson(
      (j['manifest'] as Map).cast<String, dynamic>(),
    ),
    enabled: j['enabled'] != false,
  );
}

/// Uma fonte devolvida por uma extensão (recurso stream).
class StreamSource {
  const StreamSource({
    required this.addonId,
    required this.addonName,
    this.name,
    this.title,
    this.description,
    this.url,
    this.infoHash,
    this.fileIdx,
    this.seeders,
    this.sizeLabel,
  });

  final String addonId;
  final String addonName;
  final String? name;
  final String? title;
  final String? description;
  final String? url;
  final String? infoHash;
  final int? fileIdx;

  /// Seeders só fazem sentido em P2P; HTTP não mostra.
  final int? seeders;
  final String? sizeLabel;

  bool get isP2p => infoHash != null && infoHash!.isNotEmpty;
  bool get playable => (url != null && url!.isNotEmpty) || isP2p;

  String get displayTitle {
    final t = (title ?? description ?? '').trim();
    if (t.isNotEmpty) return t.split('\n').first;
    return name?.trim().isNotEmpty == true ? name!.trim() : 'Fonte sem título';
  }

  factory StreamSource.fromJson(
    Map<String, dynamic> j, {
    required String addonId,
    required String addonName,
  }) {
    final hints = (j['behaviorHints'] as Map?)?.cast<String, dynamic>();
    final text =
        '${j['name'] ?? ''}\n${j['title'] ?? ''}\n'
        '${j['description'] ?? ''}';
    return StreamSource(
      addonId: addonId,
      addonName: addonName,
      name: j['name']?.toString(),
      title: j['title']?.toString(),
      description: j['description']?.toString(),
      url: j['url']?.toString(),
      infoHash: j['infoHash']?.toString(),
      fileIdx: (j['fileIdx'] as num?)?.toInt(),
      seeders: _parseSeeders(text),
      sizeLabel: _parseSize(text, hints),
    );
  }

  static int? _parseSeeders(String text) {
    // Padrões comuns: "👤 123", "Seeders: 123", "S:123".
    final m = RegExp(
      r'(?:👤|seeders?|seeds?)\D{0,3}(\d+)',
      caseSensitive: false,
    ).firstMatch(text);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  static String? _parseSize(String text, Map<String, dynamic>? hints) {
    final bytes = (hints?['videoSize'] as num?)?.toInt();
    if (bytes != null && bytes > 0) {
      final gb = bytes / (1 << 30);
      return gb >= 1
          ? '${gb.toStringAsFixed(2)} GB'
          : '${(bytes / (1 << 20)).round()} MB';
    }
    final m = RegExp(
      r'(\d+(?:[.,]\d+)?\s?(?:GB|MB))',
      caseSensitive: false,
    ).firstMatch(text);
    return m?.group(1)?.toUpperCase();
  }
}

/// Cliente do protocolo Stremio. [client] injetável p/ teste com mock.
class StremioClient {
  StremioClient([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  static const _timeout = Duration(seconds: 20);

  /// Aceita o que o usuário colar: com/sem https, stremio://,
  /// com/sem /manifest.json no fim.
  static String normalizeManifestUrl(String raw) {
    var url = raw.trim();
    if (url.startsWith('stremio://')) {
      url = 'https://${url.substring('stremio://'.length)}';
    }
    if (!url.contains('://')) url = 'https://$url';
    final uri = Uri.parse(url);
    var path = uri.path;
    if (!path.endsWith('manifest.json')) {
      if (!path.endsWith('/')) path = '$path/';
      path = '${path}manifest.json';
    }
    return uri.replace(path: path, query: null, fragment: null).toString();
  }

  Future<Map<String, dynamic>> _getJson(String url) async {
    final res = await _client
        .get(Uri.parse(url), headers: {'User-Agent': 'PotePlay/0.0.10'})
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw Exception('Extensão respondeu ${res.statusCode} em $url');
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map) throw const FormatException('Resposta inválida.');
    return body.cast<String, dynamic>();
  }

  Future<AddonManifest> fetchManifest(String manifestUrl) async =>
      AddonManifest.fromJson(await _getJson(manifestUrl));

  /// catalog/{type}/{id}.json (+ extra=chave=valor&... no caminho,
  /// como manda o protocolo).
  Future<List<Map<String, dynamic>>> catalog(
    InstalledAddon addon,
    String type,
    String id, {
    Map<String, String> extra = const {},
  }) async {
    final extraPart = extra.isEmpty
        ? ''
        : '/${extra.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';
    final j = await _getJson(
      '${addon.baseUrl}catalog/$type/$id$extraPart.json',
    );
    return ((j['metas'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
  }

  Future<Map<String, dynamic>?> meta(
    InstalledAddon addon,
    String type,
    String id,
  ) async {
    final j = await _getJson(
      '${addon.baseUrl}meta/$type/${Uri.encodeComponent(id)}.json',
    );
    final meta = j['meta'];
    return meta is Map ? meta.cast<String, dynamic>() : null;
  }

  Future<List<StreamSource>> streams(
    InstalledAddon addon,
    String type,
    String id,
  ) async {
    final j = await _getJson(
      '${addon.baseUrl}stream/$type/${Uri.encodeComponent(id)}.json',
    );
    return ((j['streams'] as List?) ?? const [])
        .whereType<Map>()
        .map(
          (e) => StreamSource.fromJson(
            e.cast<String, dynamic>(),
            addonId: addon.manifest.id,
            addonName: addon.manifest.name,
          ),
        )
        .where((s) => s.playable)
        .toList();
  }
}

/// Tipo Stremio do título: filme ou série (anime de TV/OVA é série).
String stremioType(MediaItem item) {
  if (item.endpointType == 'movies') return 'movie';
  if (item.endpointType == 'anime' &&
      (item.animeType ?? '').toLowerCase() == 'movie') {
    return 'movie';
  }
  return 'series';
}

/// IDs candidatos pra pedir fontes, em ordem de tentativa.
///
/// Anime é o caso chato: Simkl/AniDB numera corrido (ep. 25), muita
/// extensão pensa em temporada (T2 E1). Então tenta os dois jeitos:
/// kitsu corrido, imdb com temporada TVDB (quando o Simkl entrega),
/// imdb T1 corrido e mal corrido.
List<String> streamIdCandidates(MediaItem item, [EpisodeItem? episode]) {
  final ids = <String>[];
  void add(String? id) {
    if (id != null && id.isNotEmpty && !ids.contains(id)) ids.add(id);
  }

  final imdb = item.imdbId;
  if (episode == null || stremioType(item) == 'movie') {
    add(imdb);
    if (item.kitsuId != null) add('kitsu:${item.kitsuId}');
    if (item.malId != null) add('mal:${item.malId}');
    return ids;
  }
  if (item.endpointType == 'anime') {
    if (item.kitsuId != null) add('kitsu:${item.kitsuId}:${episode.number}');
    if (imdb != null && episode.tvdbSeason != null) {
      add(
        '$imdb:${episode.tvdbSeason}:${episode.tvdbEpisode ?? episode.number}',
      );
    }
    if (imdb != null) add('$imdb:1:${episode.number}');
    if (item.malId != null) add('mal:${item.malId}:${episode.number}');
  } else {
    if (imdb != null) {
      add('$imdb:${episode.season ?? 1}:${episode.number}');
      if (episode.tvdbSeason != null) {
        add(
          '$imdb:${episode.tvdbSeason}:${episode.tvdbEpisode ?? episode.number}',
        );
      }
    }
  }
  return ids;
}

/// Resultado da busca de fontes num título/episódio.
class SourcesResult {
  const SourcesResult({required this.sources, required this.errors});
  final List<StreamSource> sources;

  /// Erro por extensão (nome -> mensagem), pra mostrar sem esconder.
  final Map<String, String> errors;
}

/// Extensões instaladas, guardadas neste aparelho (global, não por
/// perfil: quem administra instala uma vez pra família toda).
class AddonStore extends ChangeNotifier {
  AddonStore([StremioClient? client]) : client = client ?? StremioClient();
  final StremioClient client;
  final List<InstalledAddon> addons = [];

  List<InstalledAddon> get enabled => addons.where((a) => a.enabled).toList();

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('addons_v1');
    addons.clear();
    if (raw != null && raw.isNotEmpty) {
      try {
        for (final e in jsonDecode(raw) as List) {
          addons.add(
            InstalledAddon.fromJson((e as Map).cast<String, dynamic>()),
          );
        }
      } catch (_) {
        // Lista corrompida não pode derrubar o app.
      }
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'addons_v1',
      jsonEncode(addons.map((a) => a.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<InstalledAddon> install(String rawUrl) async {
    final url = StremioClient.normalizeManifestUrl(rawUrl);
    final manifest = await client.fetchManifest(url);
    final existing = addons.indexWhere(
      (a) => a.manifestUrl == url || a.manifest.id == manifest.id,
    );
    final addon = InstalledAddon(manifestUrl: url, manifest: manifest);
    if (existing >= 0) {
      addon.enabled = addons[existing].enabled;
      addons[existing] = addon;
    } else {
      addons.add(addon);
    }
    await _save();
    return addon;
  }

  Future<void> remove(InstalledAddon addon) async {
    addons.remove(addon);
    await _save();
  }

  Future<void> setEnabled(InstalledAddon addon, bool value) async {
    addon.enabled = value;
    await _save();
  }

  Future<void> refresh(InstalledAddon addon) async {
    addon.manifest = await client.fetchManifest(addon.manifestUrl);
    await _save();
  }

  /// Pergunta as fontes a todas as extensões ligadas, em paralelo.
  /// Cada uma tenta os IDs candidatos em ordem até responder com algo.
  Future<SourcesResult> fetchSources(
    MediaItem item, [
    EpisodeItem? episode,
  ]) async {
    final type = stremioType(item);
    final candidates = streamIdCandidates(item, episode);
    if (candidates.isEmpty) {
      return const SourcesResult(
        sources: [],
        errors: {
          'PotePlay':
              'Este título não tem ID imdb/kitsu no Simkl, '
              'então não dá pra pedir fontes às extensões.',
        },
      );
    }
    final errors = <String, String>{};
    final perAddon = await Future.wait([
      for (final addon in enabled)
        () async {
          final usable = candidates
              .where((id) => addon.manifest.supports('stream', type, id))
              .toList();
          if (usable.isEmpty) return const <StreamSource>[];
          Object? lastError;
          for (final id in usable) {
            try {
              final found = await client.streams(addon, type, id);
              if (found.isNotEmpty) return found;
            } catch (e) {
              lastError = e;
            }
          }
          if (lastError != null) {
            errors[addon.manifest.name] = '$lastError';
          }
          return const <StreamSource>[];
        }(),
    ]);
    return SourcesResult(
      sources: [for (final list in perAddon) ...list],
      errors: errors,
    );
  }
}
