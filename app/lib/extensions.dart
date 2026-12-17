import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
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
    this.configurable = false,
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

  /// behaviorHints.configurable: tem página /configure própria.
  final bool configurable;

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
      configurable: (j['behaviorHints'] as Map?)?['configurable'] == true,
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
    if (configurable) 'behaviorHints': {'configurable': true},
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

  /// Página de configuração da extensão (quando configurável).
  String get configureUrl => '${baseUrl}configure';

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

/// Qualidade detectada no texto da fonte. É configuração pessoal:
/// cada uma liga/desliga sozinha em Configurações → Player e
/// fontes (quem tem TV 1080p desmarca 4K; quem tem TV 4K mantém
/// tudo e prioriza). Nenhum teto é imposto pelo app.
enum SourceQuality {
  q2160('4K/2160p'),
  q1440('1440p'),
  q1080('1080p'),
  q720('720p'),
  q480('480p'),
  q360OrLess('360p ou menor'),
  cam('CAM/TS (gravação de câmera)'),
  unknown('Sem informação de qualidade');

  const SourceQuality(this.label);
  final String label;

  /// Peso pra ordenar "melhor qualidade": resolução maior primeiro.
  /// Sem informação fica entre 480p e 360p — pode ser boa, mas não
  /// passa na frente de qualidade conhecida decente. CAM por último.
  int get rank => switch (this) {
    SourceQuality.q2160 => 7,
    SourceQuality.q1440 => 6,
    SourceQuality.q1080 => 5,
    SourceQuality.q720 => 4,
    SourceQuality.q480 => 3,
    SourceQuality.unknown => 2,
    SourceQuality.q360OrLess => 1,
    SourceQuality.cam => 0,
  };
}

/// Como ordenar as fontes que passaram no filtro de qualidade.
enum SourcePriority {
  /// Maior resolução primeiro; empate decide pelo sinal.
  quality,

  /// Melhor sinal primeiro: HTTP direto (toca na hora), no P2P mais
  /// seeders; depois arquivo menor. Qualidade não manda aqui — quem
  /// não quer CAM/4K desmarca no filtro.
  signal,
}

/// Detecta a qualidade no texto completo da fonte (name + title +
/// description + filename). CAM/TS vence qualquer resolução citada
/// ("1080p CAM" continua sendo gravação de câmera). Sem CAM, vale a
/// maior resolução mencionada — é assim que as extensões anunciam.
SourceQuality detectSourceQuality(String text) {
  final t = text.toLowerCase();
  if (RegExp(
    r'\b(hdcam|camrip|cam|hdts|hd-ts|telesync|telecine|dvdscr|screener|workprint)\b'
    r'|\bts\b|grava[cç][aã]o de c[aâ]mera|filmado no cinema',
  ).hasMatch(t)) {
    return SourceQuality.cam;
  }
  // Dimensões explícitas (1920x1080) valem pela altura.
  SourceQuality? byDimensions;
  for (final m in RegExp(r'\b(\d{3,4})\s?x\s?(\d{3,4})\b').allMatches(t)) {
    final h = int.parse(m.group(2)!);
    final q = switch (h) {
      > 1800 => SourceQuality.q2160,
      > 1200 => SourceQuality.q1440,
      > 900 => SourceQuality.q1080,
      > 540 => SourceQuality.q720,
      > 360 => SourceQuality.q480,
      _ => SourceQuality.q360OrLess,
    };
    if (byDimensions == null || q.rank > byDimensions.rank) {
      byDimensions = q;
    }
  }
  SourceQuality? byName;
  void check(SourceQuality q, String pattern) {
    if (byName == null && RegExp(pattern).hasMatch(t)) byName = q;
  }

  check(SourceQuality.q2160, r'\b(2160p?|4k|uhd|ultra[ -]?hd)\b');
  check(SourceQuality.q1440, r'\b(1440p?|2k|qhd)\b');
  check(SourceQuality.q1080, r'\b(1080[pi]?|fhd|full[ -]?hd)\b');
  // "HD" sozinho é como muita fonte anuncia 720p.
  check(SourceQuality.q720, r'\b(720[pi]?|hd)\b');
  check(SourceQuality.q480, r'\b(480[pi]?|sd)\b');
  check(SourceQuality.q360OrLess, r'\b(360|270|240|144)[pi]?\b');
  final found = [byDimensions, byName].whereType<SourceQuality>().toList()
    ..sort((a, b) => b.rank.compareTo(a.rank));
  return found.isEmpty ? SourceQuality.unknown : found.first;
}

/// Dublado/legendado detectável no texto da fonte. Vazio = a
/// extensão não disse nada (não inventamos).
List<String> detectSourceLanguages(String text) {
  final t = text.toLowerCase();
  final dual = RegExp(r'\bdual\b').hasMatch(t);
  final dubbed =
      dual ||
      RegExp(r'\b(dublado|dub|áudio pt|audio pt|pt[ -]?br dub)\b').hasMatch(t);
  final subbed =
      dual ||
      RegExp(r'\b(legendado|legendas?|leg|sub|subs|subtitle|subtitles)\b')
          .hasMatch(t);
  return [
    if (dubbed && subbed) 'Dublado e legendado',
    if (dubbed && !subbed) 'Dublado',
    if (subbed && !dubbed) 'Legendado',
  ];
}

/// Uma fonte devolvida por uma extensão (recurso stream).
class StreamSource {
  const StreamSource({
    required this.addonId,
    required this.addonName,
    this.addonLogo,
    this.name,
    this.title,
    this.description,
    this.filename,
    this.url,
    this.infoHash,
    this.fileIdx,
    this.seeders,
    this.sizeLabel,
    this.videoSizeBytes,
    this.notWebReady = false,
    this.bingeGroup,
    this.trackerSources = const [],
    this.subtitleLangs = const [],
    this.httpHeaders = const {},
    this.audioUrl,
  });

  final String addonId;
  final String addonName;

  /// Logo do manifesto da extensão (null = ícone genérico).
  final String? addonLogo;
  final String? name;
  final String? title;
  final String? description;

  /// behaviorHints.filename: nome do arquivo dentro do torrent/link.
  final String? filename;
  final String? url;
  final String? infoHash;
  final int? fileIdx;

  /// Seeders só fazem sentido em P2P; HTTP não mostra.
  final int? seeders;
  final String? sizeLabel;

  /// behaviorHints.videoSize em bytes (tamanho exato, quando vem).
  final int? videoSizeBytes;

  /// behaviorHints.notWebReady: a extensão avisa que o arquivo pode
  /// precisar de conversão em player web (no libmpv costuma tocar).
  final bool notWebReady;

  /// behaviorHints.bingeGroup: grupo pra maratona (mesma fonte nos
  /// próximos episódios), guardado e mostrado nos dados da fonte.
  final String? bingeGroup;

  /// Trackers do torrent (campo sources do stream), quando vêm.
  final List<String> trackerSources;

  /// Idiomas das legendas que a própria fonte carrega (subtitles).
  final List<String> subtitleLangs;

  /// Headers que a fonte exige (behaviorHints.proxyHeaders do
  /// protocolo Stremio): User-Agent, Referer etc.
  final Map<String, String> httpHeaders;

  /// Áudio separado do vídeo (trailer do YouTube: vídeo e áudio
  /// vêm em streams distintos; o libmpv junta via audio-file).
  final String? audioUrl;

  bool get isP2p => infoHash != null && infoHash!.isNotEmpty;
  bool get playable => (url != null && url!.isNotEmpty) || isP2p;

  /// Texto completo que a extensão entregou, sem cortar linha.
  String get fullText => [
    name,
    title,
    description,
    filename,
  ].where((s) => s != null && s.trim().isNotEmpty).join('\n');

  SourceQuality get quality => detectSourceQuality(fullText);

  List<String> get languageLabels => detectSourceLanguages(fullText);

  /// Título COMPLETO (todas as linhas), pra folha de Fontes.
  String get fullTitle {
    for (final s in [title, description, filename, name]) {
      if (s != null && s.trim().isNotEmpty) return s.trim();
    }
    return 'Fonte sem título';
  }

  /// Primeira linha, só pra rótulos curtos (semântica/leitor de tela).
  String get displayTitle => fullTitle.split('\n').first;

  /// Tamanho em bytes pra ordenar: exato do videoSize, senão o
  /// aproximado do rótulo ("1.4 GB") que veio no texto.
  int? get sizeBytes {
    if (videoSizeBytes != null && videoSizeBytes! > 0) return videoSizeBytes;
    final m = RegExp(
      r'(\d+(?:[.,]\d+)?)\s?(GB|MB)',
      caseSensitive: false,
    ).firstMatch(sizeLabel ?? '');
    if (m == null) return null;
    final value = double.parse(m.group(1)!.replaceAll(',', '.'));
    return (value * (m.group(2)!.toUpperCase() == 'GB' ? 1 << 30 : 1 << 20))
        .round();
  }

  factory StreamSource.fromJson(
    Map<String, dynamic> j, {
    required String addonId,
    required String addonName,
    String? addonLogo,
  }) {
    final hints = (j['behaviorHints'] as Map?)?.cast<String, dynamic>();
    final filename = (hints?['filename'] ?? j['filename'])?.toString();
    final text =
        '${j['name'] ?? ''}\n${j['title'] ?? ''}\n'
        '${j['description'] ?? ''}\n${filename ?? ''}';
    return StreamSource(
      addonId: addonId,
      addonName: addonName,
      addonLogo: addonLogo,
      name: j['name']?.toString(),
      title: j['title']?.toString(),
      description: j['description']?.toString(),
      filename: filename,
      url: j['url']?.toString(),
      infoHash: j['infoHash']?.toString(),
      fileIdx: (j['fileIdx'] as num?)?.toInt(),
      seeders: _parseSeeders(text),
      sizeLabel: _parseSize(text, hints),
      videoSizeBytes: (hints?['videoSize'] as num?)?.toInt(),
      notWebReady: hints?['notWebReady'] == true,
      bingeGroup: hints?['bingeGroup']?.toString(),
      trackerSources: ((j['sources'] as List?) ?? const [])
          .map((e) => '$e')
          .toList(),
      subtitleLangs: ((j['subtitles'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => '${e['lang'] ?? ''}')
          .where((lang) => lang.isNotEmpty)
          .toList(),
      httpHeaders: _parseHeaders(j, hints),
    );
  }

  static Map<String, String> _parseHeaders(
    Map<String, dynamic> j,
    Map<String, dynamic>? hints,
  ) {
    final out = <String, String>{};
    void add(Object? raw) {
      if (raw is Map) {
        raw.forEach((k, v) {
          if (v != null && '$v'.isNotEmpty) out['$k'] = '$v';
        });
      }
    }

    final proxy = (hints?['proxyHeaders'] as Map?)?.cast<String, dynamic>();
    add(proxy?['request']);
    add(j['headers']);
    return out;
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

/// Filtra pelas qualidades ligadas e ordena pela prioridade.
/// [hidden] conta quantas o filtro escondeu (pra folha de Fontes
/// avisar e oferecer "mostrar mesmo assim" com [showHidden]).
/// Empate total mantém a ordem de chegada (hierarquia das
/// extensões) — a ordenação é estável de propósito.
({List<StreamSource> visible, int hidden}) filterAndSortSources(
  List<StreamSource> sources, {
  required Set<SourceQuality> allowed,
  required SourcePriority priority,
  bool showHidden = false,
}) {
  final indexed = sources.indexed.toList();
  final hidden = indexed.where((e) => !allowed.contains(e.$2.quality)).length;
  final kept = showHidden
      ? indexed
      : indexed.where((e) => allowed.contains(e.$2.quality)).toList();

  int bySignal(StreamSource a, StreamSource b) {
    // HTTP direto toca na hora; P2P depende de seeders.
    if (a.isP2p != b.isP2p) return a.isP2p ? 1 : -1;
    if (a.isP2p) {
      final bySeeders = (b.seeders ?? -1).compareTo(a.seeders ?? -1);
      if (bySeeders != 0) return bySeeders;
    }
    // Arquivo menor começa antes; sem tamanho vai pro fim.
    final bySize = (a.sizeBytes ?? 1 << 62).compareTo(b.sizeBytes ?? 1 << 62);
    if (bySize != 0) return bySize;
    return 0;
  }

  kept.sort((x, y) {
    final a = x.$2;
    final b = y.$2;
    var result = 0;
    if (priority == SourcePriority.quality) {
      result = b.quality.rank.compareTo(a.quality.rank);
      if (result == 0) result = bySignal(a, b);
    } else {
      result = bySignal(a, b);
      if (result == 0) result = b.quality.rank.compareTo(a.quality.rank);
    }
    return result != 0 ? result : x.$1.compareTo(y.$1);
  });
  return (visible: [for (final e in kept) e.$2], hidden: hidden);
}

/// Cliente do protocolo Stremio. [client] injetável p/ teste com mock.
class StremioClient {
  StremioClient([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  static const _timeout = Duration(seconds: 12);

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
        .get(Uri.parse(url), headers: {'User-Agent': appUserAgent})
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
            addonLogo: addon.manifest.logo,
          ),
        )
        .where((s) => s.playable)
        .toList();
  }
}

/// Tipo Stremio do título: filme ou série (anime de TV/OVA é série).
String stremioType(MediaItem item) {
  if (item.sourceType != null && item.sourceId != null) {
    return item.sourceType!;
  }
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

  // Item de catálogo de extensão/esporte: pede direto pelo id dela.
  if (episode == null && item.sourceId != null) add(item.sourceId);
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

/// Como perguntar às extensões: uma por vez (padrão, respeita a
/// hierarquia) ou todas ao mesmo tempo. Nos dois modos o resultado
/// aparece assim que chega.
enum SourceSearchMode { sequential, simultaneous }

/// Um lote de resultado: o que uma extensão respondeu, com o
/// progresso da busca (quantas já responderam de quantas).
class SourceBatch {
  const SourceBatch({
    required this.addon,
    required this.sources,
    required this.done,
    required this.total,
    this.error,
  });
  final InstalledAddon addon;
  final List<StreamSource> sources;
  final int done;
  final int total;
  final String? error;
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
  final List<AddonRepository> repositories = [];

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
    final rawRepos = prefs.getString('addon_repositories_v1');
    repositories.clear();
    if (rawRepos != null && rawRepos.isNotEmpty) {
      try {
        for (final e in jsonDecode(rawRepos) as List) {
          repositories.add(
            AddonRepository.fromJson((e as Map).cast<String, dynamic>()),
          );
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _saveRepositories() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'addon_repositories_v1',
      jsonEncode(repositories.map((r) => r.toJson()).toList()),
    );
    notifyListeners();
  }

  /// Adiciona (ou atualiza) um repositório pelo endereço da lista.
  Future<AddonRepository> addRepository(String rawUrl) async {
    var url = rawUrl.trim();
    if (!url.contains('://')) url = 'https://$url';
    final res = await client._client
        .get(Uri.parse(url), headers: {'User-Agent': appUserAgent})
        .timeout(StremioClient._timeout);
    if (res.statusCode != 200) {
      throw Exception('Repositório respondeu ${res.statusCode}.');
    }
    final repo = parseRepository(url, utf8.decode(res.bodyBytes));
    final i = repositories.indexWhere((r) => r.url == url);
    if (i >= 0) {
      repositories[i] = repo;
    } else {
      repositories.add(repo);
    }
    await _saveRepositories();
    return repo;
  }

  Future<void> removeRepository(AddonRepository repo) async {
    repositories.remove(repo);
    await _saveRepositories();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'addons_v1',
      jsonEncode(addons.map((a) => a.toJson()).toList()),
    );
    notifyListeners();
  }

  /// Busca o manifest sem instalar, pra reconhecer se já existe
  /// (mesmo endereço ou mesmo id) e perguntar antes de atualizar.
  Future<({String url, AddonManifest manifest, InstalledAddon? existing})>
  prepareInstall(String rawUrl) async {
    final url = StremioClient.normalizeManifestUrl(rawUrl);
    final manifest = await client.fetchManifest(url);
    InstalledAddon? existing;
    for (final a in addons) {
      if (a.manifestUrl == url || a.manifest.id == manifest.id) {
        existing = a;
        break;
      }
    }
    return (url: url, manifest: manifest, existing: existing);
  }

  /// Instala ou atualiza no lugar (mantém posição na hierarquia e
  /// ligada/desligada — configurações da extensão ficam nela mesma,
  /// na página /configure; aqui nada se perde).
  Future<({InstalledAddon addon, bool updated})> installPrepared(
    String url,
    AddonManifest manifest,
  ) async {
    final existing = addons.indexWhere(
      (a) => a.manifestUrl == url || a.manifest.id == manifest.id,
    );
    if (existing >= 0) {
      final addon = InstalledAddon(manifestUrl: url, manifest: manifest)
        ..enabled = addons[existing].enabled;
      addons[existing] = addon;
      await _save();
      return (addon: addon, updated: true);
    }
    final addon = InstalledAddon(manifestUrl: url, manifest: manifest);
    addons.add(addon);
    await _save();
    return (addon: addon, updated: false);
  }

  Future<InstalledAddon> install(String rawUrl) async {
    final prepared = await prepareInstall(rawUrl);
    return (await installPrepared(prepared.url, prepared.manifest)).addon;
  }

  /// Hierarquia = prioridade: sobe/desce na lista (Assistir
  /// automático e busca sequencial respeitam essa ordem).
  Future<void> move(InstalledAddon addon, int delta) async {
    final i = addons.indexOf(addon);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= addons.length) return;
    addons.removeAt(i);
    addons.insert(j, addon);
    await _save();
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    final addon = addons.removeAt(oldIndex);
    addons.insert(newIndex, addon);
    await _save();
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

  /// Pergunta as fontes às extensões ligadas, entregando cada
  /// resposta assim que chega (nunca espera todas pra mostrar).
  /// Sequencial (padrão): uma por vez, na ordem da hierarquia.
  /// Simultânea: todas ao mesmo tempo, na ordem que responderem.
  Stream<SourceBatch> fetchSourcesStream(
    MediaItem item, [
    EpisodeItem? episode,
    SourceSearchMode mode = SourceSearchMode.sequential,
  ]) async* {
    final type = stremioType(item);
    final candidates = streamIdCandidates(item, episode);
    final targets = enabled
        .where(
          (a) =>
              candidates.any((id) => a.manifest.supports('stream', type, id)),
        )
        .toList();
    var done = 0;

    Future<SourceBatch> ask(InstalledAddon addon) async {
      final usable = candidates
          .where((id) => addon.manifest.supports('stream', type, id))
          .toList();
      Object? lastError;
      for (final id in usable) {
        try {
          final found = await client.streams(addon, type, id);
          if (found.isNotEmpty) {
            return SourceBatch(
              addon: addon,
              sources: found,
              done: ++done,
              total: targets.length,
            );
          }
        } catch (e) {
          lastError = e;
        }
      }
      return SourceBatch(
        addon: addon,
        sources: const [],
        done: ++done,
        total: targets.length,
        error: lastError?.toString(),
      );
    }

    if (mode == SourceSearchMode.sequential) {
      for (final addon in targets) {
        yield await ask(addon);
      }
    } else {
      // Todas ao mesmo tempo; cada lote sai quando a sua chega.
      final pending = targets.map(ask).toList();
      while (pending.isNotEmpty) {
        final batch = await Future.any(
          pending.map((f) => f.then((b) => (future: f, batch: b))),
        );
        pending.remove(batch.future);
        yield batch.batch;
      }
    }
  }

  /// Versão coletada (Assistir automático): espera todas, mas as
  /// fontes voltam ordenadas pela hierarquia das extensões.
  Future<SourcesResult> fetchSources(
    MediaItem item, [
    EpisodeItem? episode,
    SourceSearchMode mode = SourceSearchMode.sequential,
  ]) async {
    if (streamIdCandidates(item, episode).isEmpty) {
      return const SourcesResult(
        sources: [],
        errors: {
          'PotePlay':
              'Este título não tem ID imdb/kitsu no Simkl, '
              'então não dá pra pedir fontes às extensões.',
        },
      );
    }
    final byAddon = <String, List<StreamSource>>{};
    final errors = <String, String>{};
    await for (final batch in fetchSourcesStream(item, episode, mode)) {
      byAddon[batch.addon.manifest.id] = batch.sources;
      if (batch.error != null) errors[batch.addon.manifest.name] = batch.error!;
    }
    return SourcesResult(
      sources: [for (final addon in enabled) ...?byAddon[addon.manifest.id]],
      errors: errors,
    );
  }
}

/// Catálogo é de esporte/ao vivo? Pelo tipo, id ou nome.
bool isSportsCatalog(AddonCatalog c) {
  final t = '${c.type} ${c.id} ${c.name ?? ''}'.toLowerCase();
  return RegExp(
    r'sport|futebol|football|soccer|basquete|basket|volei|vôlei|ao.?vivo|live|event',
  ).hasMatch(t);
}

int? _colorOf(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) {
    final hex = v.replaceAll('#', '').trim();
    if (hex.length == 6) return int.tryParse('FF$hex', radix: 16);
    if (hex.length == 8) return int.tryParse(hex, radix: 16);
  }
  return null;
}

/// Meta de catálogo de extensão vira item do app. O Simkl continua o
/// centro; isto só existe pros carrosséis opt-in e esportes ao vivo.
MediaItem mediaItemFromMeta(Map<String, dynamic> meta, {bool sports = false}) {
  final id = '${meta['id'] ?? ''}';
  final type = '${meta['type'] ?? 'movie'}';
  final hints =
      (meta['behaviorHints'] as Map?)?.cast<String, dynamic>() ?? const {};
  String? str(List<Object?> vs) {
    for (final v in vs) {
      if (v is String && v.trim().isNotEmpty) return v.trim();
      if (v is num) return '$v';
    }
    return null;
  }

  final yearText = str([meta['releaseInfo'], meta['year'], meta['released']]);
  final genres = ((meta['genres'] as List?) ?? const [])
      .map((e) => '$e')
      .toList();
  final ids = <String, String>{
    if (id.startsWith('tt')) 'imdb': id.split(':').first,
    if (id.startsWith('kitsu:')) 'kitsu': id.split(':')[1],
    if (id.startsWith('mal:')) 'mal': id.split(':')[1],
  };
  final live =
      sports ||
      type == 'sports' ||
      hints['live'] == true ||
      meta['isLive'] == true ||
      '${meta['name'] ?? ''}'.toLowerCase().contains('ao vivo');
  return MediaItem(
    title: str([meta['name'], meta['title']]) ?? 'Sem título',
    year: yearText == null
        ? null
        : int.tryParse(RegExp(r'\d{4}').firstMatch(yearText)?.group(0) ?? ''),
    endpointType: switch (type) {
      'movie' => 'movies',
      'anime' => 'anime',
      _ => 'tv',
    },
    rating: double.tryParse('${meta['imdbRating'] ?? ''}'),
    overview: str([meta['description'], meta['overview']]),
    genres: genres,
    ids: ids,
    externalPosterUrl: str([meta['poster'], meta['logo']]),
    externalFanartUrl: str([meta['background'], meta['fanart']]),
    sourceType: type,
    sourceId: id.isEmpty ? null : id,
    isLive: live,
    liveScore: str([
      meta['score'],
      meta['placar'],
      hints['score'],
      if (meta['homeScore'] != null && meta['awayScore'] != null)
        '${meta['homeScore']} × ${meta['awayScore']}',
    ]),
    homeCrest: str([meta['homeLogo'], meta['homeCrest'], hints['homeLogo']]),
    awayCrest: str([meta['awayLogo'], meta['awayCrest'], hints['awayLogo']]),
    homeColor: _colorOf(meta['homeColor'] ?? hints['homeColor']),
    awayColor: _colorOf(meta['awayColor'] ?? hints['awayColor']),
  );
}

/// Uma extensão dentro de um repositório instalável.
class RepositoryAddon {
  const RepositoryAddon({
    required this.name,
    required this.manifestUrl,
    this.description,
    this.logo,
    this.categories = const [],
  });
  final String name;
  final String manifestUrl;
  final String? description;
  final String? logo;

  /// Categorias da extensão (HTTP, Anime, Filmes, P2P...): as que
  /// o repositório declara, ou derivadas dos metadados quando ele
  /// não declara nenhuma. Alimentam os filtros da loja.
  final List<String> categories;

  Map<String, dynamic> toJson() => {
    'name': name,
    'manifestUrl': manifestUrl,
    if (description != null) 'description': description,
    if (logo != null) 'logo': logo,
    if (categories.isNotEmpty) 'categories': categories,
  };

  factory RepositoryAddon.fromJson(Map<String, dynamic> j) => RepositoryAddon(
    name: '${j['name'] ?? 'Extensão'}',
    manifestUrl: '${j['manifestUrl']}',
    description: j['description']?.toString(),
    logo: j['logo']?.toString(),
    categories: ((j['categories'] as List?) ?? const [])
        .map((c) => '$c')
        .toList(),
  );
}

/// Nome de exibição de uma categoria crua vinda da fonte: os tipos
/// do protocolo (movie/series/anime...) e os rótulos que os
/// repositórios usam (http, p2p, torrent...) viram nomes legíveis;
/// o resto passa como veio, só com a primeira letra maiúscula.
String addonCategoryLabel(String raw) {
  final k = raw.trim().toLowerCase();
  return switch (k) {
    'http' || 'https' => 'HTTP',
    'p2p' || 'torrent' || 'torrents' || 'magnet' => 'P2P',
    'anime' || 'animes' => 'Anime',
    'movie' || 'movies' || 'filme' || 'filmes' => 'Filmes',
    'series' || 'serie' || 'série' || 'séries' || 'tv' || 'shows' => 'Séries',
    'subtitle' || 'subtitles' || 'legenda' || 'legendas' => 'Legendas',
    'channel' ||
    'channels' ||
    'canal' ||
    'canais' ||
    'live' ||
    'livetv' ||
    'live tv' ||
    'iptv' => 'Canais',
    'sport' || 'sports' || 'esporte' || 'esportes' => 'Esportes',
    'kids' || 'infantil' => 'Infantil',
    'adult' || 'adulto' => 'Adulto',
    'novela' || 'novelas' || 'dorama' || 'doramas' => 'Novelas/Doramas',
    'catalog' || 'catálogo' || 'catalogo' => 'Catálogos',
    'meta' || 'metadados' => 'Metadados',
    _ =>
      raw.trim().isEmpty
          ? raw
          : '${raw.trim()[0].toUpperCase()}${raw.trim().substring(1)}',
  };
}

/// Deriva categorias do nome/descrição quando a fonte não declara
/// nenhuma: palavra-chave clara no texto vira categoria (a extensão
/// que anuncia "filmes, séries e animes dublados" entra nos três
/// filtros). Sem palavra-chave, lista vazia — a loja mostra a
/// origem (nome do repositório) como categoria.
List<String> deriveAddonCategories(String name, String? description) {
  final text = ' $name ${description ?? ''} '.toLowerCase();
  bool has(List<String> words) =>
      words.any((w) => RegExp('(^|[^a-zà-ÿ])$w([^a-zà-ÿ]|\$)').hasMatch(text));
  return [
    if (has(['anime', 'animes'])) 'Anime',
    if (has(['filme', 'filmes', 'movie', 'movies'])) 'Filmes',
    if (has(['série', 'séries', 'serie', 'series'])) 'Séries',
    if (has(['novela', 'novelas', 'dorama', 'doramas'])) 'Novelas/Doramas',
    if (has(['http', 'https'])) 'HTTP',
    if (has(['p2p', 'torrent', 'torrents', 'magnet'])) 'P2P',
    if (has(['legenda', 'legendas', 'subtitle', 'subtitles'])) 'Legendas',
    if (has(['canal', 'canais', 'iptv', 'ao vivo'])) 'Canais',
    if (has(['esporte', 'esportes', 'futebol', 'sports'])) 'Esportes',
  ];
}

/// Categorias declaradas num item de repositório/catálogo de loja,
/// nos campos que as fontes usam: categories/category/genres/tags/
/// types (texto ou lista), inclusive dentro de um manifest
/// embutido. Sem declaração, deriva do nome/descrição.
List<String> addonCategoriesOf(
  Map<String, dynamic> m, {
  String? name,
  String? description,
}) {
  final found = <String>{};
  void collect(Object? v) {
    if (v is String) {
      for (final part in v.split(RegExp(r'[,;/|]'))) {
        final t = part.trim();
        if (t.isNotEmpty && t.length <= 40) found.add(addonCategoryLabel(t));
      }
    } else if (v is List) {
      v.forEach(collect);
    } else if (v is Map) {
      // {name: 'Anime'} / {id: 'anime'} dentro da lista.
      collect(v['name'] ?? v['id'] ?? v['label']);
    }
  }

  for (final key in [
    'categories',
    'category',
    'genres',
    'genre',
    'tags',
    'tag',
    'types',
    'type',
  ]) {
    collect(m[key]);
  }
  final manifest = m['manifest'];
  if (manifest is Map) {
    final mm = manifest.cast<String, dynamic>();
    collect(mm['types']);
    collect(mm['genres']);
    collect(mm['categories']);
  }
  // 'addon'/'addons' é o tipo do item da loja, não categoria.
  found.removeWhere((c) => c == 'Addon' || c == 'Addons');
  if (found.isNotEmpty) return found.toList()..sort();
  return deriveAddonCategories(name ?? '${m['name'] ?? ''}', description);
}

/// Repositório instalável: uma lista de extensões num endereço que o
/// usuário adiciona. O PotePlay não embute nenhum.
class AddonRepository {
  const AddonRepository({
    required this.url,
    required this.name,
    required this.addons,
  });
  final String url;
  final String name;
  final List<RepositoryAddon> addons;

  Map<String, dynamic> toJson() => {
    'url': url,
    'name': name,
    'addons': addons.map((a) => a.toJson()).toList(),
  };

  factory AddonRepository.fromJson(Map<String, dynamic> j) => AddonRepository(
    url: '${j['url']}',
    name: '${j['name'] ?? 'Repositório'}',
    addons: ((j['addons'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => RepositoryAddon.fromJson(e.cast<String, dynamic>()))
        .toList(),
  );
}

String? _manifestUrlIn(Map<String, dynamic> m) {
  final hints = (m['behaviorHints'] as Map?)?.cast<String, dynamic>();
  for (final v in [
    m['manifestUrl'],
    m['transportUrl'],
    m['manifest'],
    hints?['manifestUrl'],
    hints?['transportUrl'],
    m['url'],
    m['link'],
  ]) {
    if (v is String && v.contains('manifest')) {
      return StremioClient.normalizeManifestUrl(v);
    }
  }
  return null;
}

/// Aceita os formatos que circulam: lista JSON pura, {addons:[...]},
/// {metas:[...]} (catálogo de loja), {name, addons} e texto com uma
/// URL de manifest por linha.
AddonRepository parseRepository(String url, String body) {
  final addons = <RepositoryAddon>[];
  var name = 'Repositório';
  void addEntry(Object? e, {String? groupCategory}) {
    if (e is String) {
      if (e.contains('manifest')) {
        final host = Uri.tryParse(e)?.host ?? 'Extensão';
        addons.add(
          RepositoryAddon(
            name: host,
            manifestUrl: StremioClient.normalizeManifestUrl(e),
            categories: groupCategory == null
                ? deriveAddonCategories(host, null)
                : [addonCategoryLabel(groupCategory)],
          ),
        );
      }
      return;
    }
    if (e is! Map) return;
    final m = e.cast<String, dynamic>();
    // Grupo: {name: 'Anime', addons: [...]} — a categoria do grupo
    // vale pros itens de dentro.
    for (final key in ['addons', 'metas', 'extensions', 'items']) {
      final list = m[key];
      if (list is List && _manifestUrlIn(m) == null) {
        final group =
            groupCategory ?? (m['name'] ?? m['title'] ?? m['category']);
        for (final item in list) {
          addEntry(item, groupCategory: group?.toString());
        }
        return;
      }
    }
    final manifestUrl = _manifestUrlIn(m);
    if (manifestUrl == null) return;
    final entryName =
        '${m['name'] ?? m['title'] ?? Uri.parse(manifestUrl).host}';
    final description = m['description']?.toString();
    final categories = addonCategoriesOf(
      m,
      name: entryName,
      description: description,
    );
    addons.add(
      RepositoryAddon(
        name: entryName,
        manifestUrl: manifestUrl,
        description: description,
        logo: (m['logo'] ?? m['poster'])?.toString(),
        categories: {
          if (groupCategory != null) addonCategoryLabel(groupCategory),
          ...categories,
        }.toList()..sort(),
      ),
    );
  }

  try {
    final decoded = jsonDecode(body);
    if (decoded is List) {
      decoded.forEach(addEntry);
    } else if (decoded is Map) {
      final m = decoded.cast<String, dynamic>();
      name = '${m['name'] ?? m['title'] ?? name}';
      var sawList = false;
      for (final key in ['addons', 'metas', 'extensions', 'items']) {
        final list = m[key];
        if (list is List) {
          sawList = true;
          list.forEach(addEntry);
        }
      }
      // Agrupado por categoria: {anime: [...], http: [...]} ou
      // {categories: [{name: 'Anime', addons: [...]}]}.
      final cats = m['categories'];
      if (cats is List) {
        sawList = true;
        cats.forEach(addEntry);
      }
      if (!sawList) {
        for (final entry in m.entries) {
          if (entry.value is List && !['name', 'title'].contains(entry.key)) {
            sawList = true;
            for (final item in entry.value as List) {
              addEntry(item, groupCategory: entry.key);
            }
          }
        }
      }
      if (addons.isEmpty) addEntry(m);
    }
  } catch (_) {
    for (final line in body.split('\n')) {
      addEntry(line.trim());
    }
  }
  if (addons.isEmpty) {
    throw const FormatException(
      'Esse endereço não parece um repositório de extensões '
      '(nenhum manifest encontrado).',
    );
  }
  return AddonRepository(url: url, name: name, addons: addons);
}

/// Um item de catálogo é uma extensão instalável (loja de addons)?
/// Só conta se trouxer endereço de manifest — filme/série comum
/// (Rei Leão e cia.) NÃO é loja.
bool metaIsInstallableAddon(Map<String, dynamic> meta) =>
    _manifestUrlIn(meta) != null || meta['type'] == 'addon';

/// Catálogo declarado como de addons no manifest (tipo 'addon').
/// Catálogo de mídia comum nunca é loja, mesmo tendo catálogo.
bool catalogIsAddonStore(AddonCatalog catalog) =>
    catalog.type == 'addon' || catalog.type == 'addons';

/// Dos itens de um catálogo, só os que são extensões instaláveis.
List<Map<String, dynamic>> storeMetasOnly(List<Map<String, dynamic>> metas) =>
    metas.where(metaIsInstallableAddon).toList();
