import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'device.dart';
import 'languages.dart';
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
    if (j is! Map) return const AddonResource(name: '');
    final m = j.cast<String, dynamic>();
    List<String>? list(String k) {
      final v = m[k];
      if (v is! List) return null;
      return v.map((e) => '$e').toList();
    }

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

/// Um `extra` declarado num catálogo do manifest:
/// `{name: search, isRequired: true}` ou
/// `{name: genre, options: [Ação, Drama]}`. É o extra `search`
/// que habilita buscar dentro do catálogo da extensão.
class AddonCatalogExtra {
  const AddonCatalogExtra({
    required this.name,
    this.isRequired = false,
    this.options = const [],
  });
  final String name;
  final bool isRequired;
  final List<String> options;

  factory AddonCatalogExtra.fromJson(Object? j) {
    if (j is String) return AddonCatalogExtra(name: j);
    if (j is! Map) return const AddonCatalogExtra(name: '');
    final m = j.cast<String, dynamic>();
    final rawOptions = m['options'];
    return AddonCatalogExtra(
      name: '${m['name'] ?? ''}',
      isRequired: m['isRequired'] == true,
      options: rawOptions is List
          ? rawOptions.map((e) => '$e').toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    if (isRequired) 'isRequired': true,
    if (options.isNotEmpty) 'options': options,
  };
}

class AddonCatalog {
  const AddonCatalog({
    required this.type,
    required this.id,
    this.name,
    this.extra = const [],
  });
  final String type;
  final String id;
  final String? name;

  /// Extras que o catálogo aceita (search/genre/skip...), como
  /// declarados no manifest. Guardados no [toJson]: sem isso a
  /// declaração se perdia ao salvar a extensão instalada e a
  /// busca no catálogo sumia no próximo arranque.
  final List<AddonCatalogExtra> extra;

  /// O catálogo declara busca (`extra` com name=search)?
  bool get supportsSearch => extra.any((e) => e.name == 'search');

  factory AddonCatalog.fromJson(Map<String, dynamic> j) {
    // Formato atual: extra: [{name: search, isRequired: true}].
    // Formato antigo de alguns manifests: extraSupported /
    // extraRequired como lista de nomes — aceita os dois.
    final byName = <String, AddonCatalogExtra>{};
    void add(AddonCatalogExtra e) {
      if (e.name.isEmpty) return;
      final old = byName[e.name];
      byName[e.name] = old == null
          ? e
          : AddonCatalogExtra(
              name: e.name,
              isRequired: old.isRequired || e.isRequired,
              options: e.options.isNotEmpty ? e.options : old.options,
            );
    }

    final rawExtra = j['extra'];
    if (rawExtra is List) {
      for (final e in rawExtra) {
        add(AddonCatalogExtra.fromJson(e));
      }
    }
    final supported = j['extraSupported'];
    if (supported is List) {
      for (final e in supported) {
        add(AddonCatalogExtra(name: '$e'));
      }
    }
    final required = j['extraRequired'];
    if (required is List) {
      for (final e in required) {
        add(AddonCatalogExtra(name: '$e', isRequired: true));
      }
    }
    return AddonCatalog(
      type: '${j['type'] ?? ''}',
      id: '${j['id'] ?? ''}',
      name: j['name']?.toString(),
      extra: byName.values.toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'id': id,
    if (name != null) 'name': name,
    if (extra.isNotEmpty) 'extra': extra.map((e) => e.toJson()).toList(),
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
    List<dynamic> listOf(String k) {
      final v = j[k];
      return v is List ? v : const [];
    }

    final hints = j['behaviorHints'];
    return AddonManifest(
      id: id,
      name: name,
      version: j['version']?.toString(),
      description: j['description']?.toString(),
      logo: j['logo']?.toString(),
      types: listOf('types').map((e) => '$e').toList(),
      resources: listOf('resources')
          .map(AddonResource.fromJson)
          .where((r) => r.name.isNotEmpty)
          .toList(),
      catalogs: listOf('catalogs')
          .whereType<Map>()
          .map((e) => AddonCatalog.fromJson(e.cast<String, dynamic>()))
          .toList(),
      idPrefixes: listOf('idPrefixes').map((e) => '$e').toList(),
      configurable: hints is Map && hints['configurable'] == true,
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
    // Manifest pode declarar o mesmo recurso mais de uma vez
    // (ex.: stream p/ movie/tt e stream p/ series/kitsu): basta
    // UMA declaração atender — não decide na primeira.
    var declared = false;
    for (final r in resources) {
      if (r.name != resource) continue;
      declared = true;
      if (r.types == null && r.idPrefixes == null) {
        if (types.isNotEmpty && !types.contains(type)) continue;
        if (idPrefixes.isNotEmpty && !idPrefixes.any((p) => id.startsWith(p))) {
          continue;
        }
        return true;
      }
      if (r.supports(type, id)) return true;
    }
    if (declared) return false;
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
    this.ownerProfileId,
    this.shared = true,
    Set<String>? hiddenForProfiles,
  }) : hiddenForProfiles = hiddenForProfiles ?? {};

  /// URL completa do manifest.json; a base da extensão é o diretório.
  final String manifestUrl;
  AddonManifest manifest;
  bool enabled;

  /// Dono (perfil que instalou) e compartilhamento (Leandro,
  /// 19/12/2026 — caixa grande com caixinhas por usuário):
  /// compartilhada aparece pros outros perfis; só minha, não.
  /// Quem recebe e remove, remove só pra si ([hiddenForProfiles]),
  /// nunca pro dono. Legado sem dono = de todos.
  String? ownerProfileId;
  bool shared;
  final Set<String> hiddenForProfiles;

  bool visibleFor(String? profileId) =>
      !hiddenForProfiles.contains(profileId) &&
      (shared || ownerProfileId == null || ownerProfileId == profileId);

  bool ownedBy(String? profileId) =>
      ownerProfileId == null || ownerProfileId == profileId;

  /// Diretório da extensão, sem query: a query do manifest
  /// (token de configuração de algumas extensões) vai separada
  /// em [querySuffix], no fim de cada endereço montado.
  String get baseUrl {
    final uri = Uri.tryParse(manifestUrl);
    if (uri == null || !uri.hasScheme) {
      final clean = manifestUrl.split('?').first.split('#').first;
      return clean.endsWith('manifest.json')
          ? clean.substring(0, clean.length - 'manifest.json'.length)
          : clean;
    }
    var path = uri.path;
    if (path.endsWith('manifest.json')) {
      path = path.substring(0, path.length - 'manifest.json'.length);
    } else if (!path.endsWith('/')) {
      path = '$path/';
    }
    // Uri.replace(query: null) MANTÉM a query — monta na mão.
    return Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    ).toString();
  }

  /// '?token=...' do manifest, pra reaplicar nos endpoints.
  String get querySuffix {
    final q = Uri.tryParse(manifestUrl)?.query ?? '';
    return q.isEmpty ? '' : '?$q';
  }

  /// Página de configuração da extensão (quando configurável).
  String get configureUrl => '${baseUrl}configure$querySuffix';

  Map<String, dynamic> toJson() => {
    'manifestUrl': manifestUrl,
    'manifest': manifest.toJson(),
    'enabled': enabled,
    'ownerProfileId': ownerProfileId,
    'shared': shared,
    'hiddenForProfiles': hiddenForProfiles.toList(),
  };

  factory InstalledAddon.fromJson(Map<String, dynamic> j) => InstalledAddon(
    manifestUrl: '${j['manifestUrl']}',
    manifest: AddonManifest.fromJson(
      (j['manifest'] as Map).cast<String, dynamic>(),
    ),
    enabled: j['enabled'] != false,
    ownerProfileId: j['ownerProfileId']?.toString(),
    shared: j['shared'] != false,
    hiddenForProfiles: ((j['hiddenForProfiles'] as List?) ?? const [])
        .map((e) => '$e')
        .toSet(),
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

  /// Altura declarada; zero quando a fonte não declara
  /// resolução aproveitável (CAM/desconhecida não fingem leve).
  int get height => switch (this) {
    SourceQuality.q2160 => 2160,
    SourceQuality.q1440 => 1440,
    SourceQuality.q1080 => 1080,
    SourceQuality.q720 => 720,
    SourceQuality.q480 => 480,
    SourceQuality.q360OrLess => 360,
    SourceQuality.cam || SourceQuality.unknown => 0,
  };
}

/// Como ordenar as fontes que passaram no filtro de qualidade.
/// Legado (0.0.49): virou hierarquia ordenável em
/// [SourceCriterion]; este enum fica só pra migrar a escolha
/// antiga e pra testes/chamadas antigas.
enum SourcePriority {
  /// Maior resolução primeiro; empate decide pelo sinal.
  quality,

  /// Melhor sinal primeiro: HTTP direto (toca na hora), no P2P mais
  /// seeders; depois arquivo menor. Qualidade não manda aqui — quem
  /// não quer CAM/4K desmarca no filtro.
  signal,
}

/// Critério da hierarquia de fontes (Leandro, 17/12/2026): a
/// pessoa ordena idioma × qualidade × sinal do jeito dela
/// (ex.: idioma > qualidade > sinal) e o Assistir automático,
/// a folha de Fontes e a abertura de canal multi-fonte seguem
/// essa ordem. Idioma é INFERIDO do texto/metadados da fonte e
/// das legendas externas dela — Simkl/TMDB não prometem
/// dublagem/legenda de fonte nenhuma.
enum SourceCriterion { language, quality, signal }

/// Padrão de fábrica (Leandro, 25/12/2026): primeiro junta
/// tudo no idioma da pessoa, dentro desse grupo ordena por
/// qualidade e, dentro da mesma qualidade, pelo sinal. É
/// agrupamento estrito, nunca soma de pontos: qualidade ou
/// sinal melhores não tiram uma fonte de outro idioma da
/// frente de uma no idioma escolhido.
const defaultSourceHierarchy = [
  SourceCriterion.language,
  SourceCriterion.quality,
  SourceCriterion.signal,
];

extension SourceCriterionX on SourceCriterion {
  String get label => switch (this) {
    SourceCriterion.language => 'Idioma',
    SourceCriterion.quality => 'Qualidade',
    SourceCriterion.signal => 'Sinal',
  };
  String get description => switch (this) {
    SourceCriterion.language =>
      'Áudio/legenda no seu idioma primeiro (pelo texto da fonte)',
    SourceCriterion.quality => 'Maior resolução primeiro',
    SourceCriterion.signal =>
      'HTTP direto e mais seeders primeiro (começa antes)',
  };
}

/// Sanitiza uma hierarquia salva/importada: só critérios
/// conhecidos, sem repetir, sempre os três (faltante entra no
/// fim, na ordem padrão) — hierarquia incompleta não pode
/// deixar critério sem lugar na ordenação.
List<SourceCriterion> sanitizeSourceHierarchy(Iterable<Object?> raw) {
  final out = <SourceCriterion>[];
  for (final e in raw) {
    for (final c in SourceCriterion.values) {
      if (e == c.name && !out.contains(c)) out.add(c);
    }
  }
  for (final c in SourceCriterion.values) {
    if (!out.contains(c)) out.add(c);
  }
  return out;
}

/// Hierarquia equivalente à escolha antiga de prioridade:
/// quem tinha "melhor qualidade" continua com qualidade na
/// frente; idioma entra no meio nos dois casos.
List<SourceCriterion> hierarchyFromLegacyPriority(SourcePriority p) =>
    p == SourcePriority.signal
    ? const [
        SourceCriterion.signal,
        SourceCriterion.language,
        SourceCriterion.quality,
      ]
    : const [
        SourceCriterion.quality,
        SourceCriterion.language,
        SourceCriterion.signal,
      ];

/// Idiomas que o texto da fonte declara (áudio ou legenda),
/// inferidos — nunca prometidos pelo catálogo. Cobre os
/// padrões que as extensões realmente escrevem: dublado/
/// legendado (pt), dual, pt-br, english/eng, español, japonês
/// etc. e códigos soltos entre colchetes/pontos do nome do
/// arquivo. Vazio = a fonte não disse nada.
Set<String> detectSourceLanguageCodes(String text) {
  final t = text.toLowerCase();
  final out = <String>{};
  void add(String code, RegExp pattern) {
    if (pattern.hasMatch(t)) out.add(code);
  }

  // Dublado/legendado sem idioma dito é o padrão brasileiro
  // das extensões daqui (detectSourceLanguages já lia assim).
  // Nome do idioma em inglês também conta ("Portuguese",
  // "Brazilian"): extensão internacional anuncia assim e a
  // fonte em português não pode cair no grupo desconhecido
  // atrás de uma em inglês declarada (relato 25/12/2026).
  add(
    'pt',
    RegExp(
      r'\b(dublado|legendado|dual|pt[ -]?br|ptbr|portugu[eê]s|portuguese|'
      r'brasileir[oa]|brazilian|pob|por)\b|🇧🇷',
    ),
  );
  add('en', RegExp(r'\b(english|ingl[eê]s|eng)\b|🇺🇸|🇬🇧'));
  add('es', RegExp(r'\b(spanish|espa[nñ]ol|castellano|latino|spa)\b'));
  add('ja', RegExp(r'\b(japanese|japon[eê]s|jpn|raw)\b'));
  add('ko', RegExp(r'\b(korean|coreano|kor)\b'));
  add('fr', RegExp(r'\b(french|fran[cç]ais|franc[eê]s|fra|fre)\b'));
  add('de', RegExp(r'\b(german|deutsch|alem[aã]o|deu|ger)\b'));
  add('it', RegExp(r'\b(italian|italiano|ita)\b'));
  // Código solto no nome do arquivo: [pt], .en., _es_.
  // Espaço NÃO é delimitador aqui: título comum virava
  // idioma ("It" = italiano, "De Volta..." = alemão) e a
  // fonte sem declaração caía no grupo "só outro idioma".
  for (final m in RegExp(
    r'(?:^|[\[\(._\-])(pt|en|es|ja|ko|fr|de|it)(?:$|[\]\)._\-])',
  ).allMatches(t)) {
    out.add(m.group(1)!);
  }
  // Código em maiúsculas separado por espaço continua
  // valendo ("Filme 1080p PT"): caixa alta é declaração,
  // palavra de título em caixa normal não é.
  for (final m in RegExp(
    r'(?:^|[\s\[\(._\-])(PT|EN|ES|JA|KO|FR|DE|IT)(?:$|[\s\]\)._\-])',
  ).allMatches(text)) {
    out.add(m.group(1)!.toLowerCase());
  }
  return out;
}

/// Detecta a qualidade no texto completo da fonte (name + title +
/// description + filename). CAM declarado vence qualquer resolução
/// citada ("1080p CAM" continua sendo gravação de câmera), mas a
/// extensão .ts sozinha é contêiner. Sem CAM, declaração concreta
/// vence marketing e resolução repetida não é superestimada.
SourceQuality detectSourceQuality(String text) {
  var t = text.toLowerCase();
  // Extensão .ts é contêiner legítimo, não telesync:
  // "Filme.1080p.WEB-DL.ts" não é CAM. TS de câmera só
  // conta quando declarado como HDTS/telesync/telecine.
  t = t.replaceAll(RegExp(r'\.ts(?=$|[\s\]\)])'), ' ');
  if (RegExp(
    r'\b(hdcam|camrip|cam|hdts|hd-ts|telesync|telecine|dvdscr|screener|workprint)\b'
    r'|grava[cç][aã]o de c[aâ]mera|filmado no cinema',
  ).hasMatch(t)) {
    return SourceQuality.cam;
  }
  SourceQuality qualityForHeight(int h) => switch (h) {
    > 1800 => SourceQuality.q2160,
    > 1200 => SourceQuality.q1440,
    > 900 => SourceQuality.q1080,
    > 600 => SourceQuality.q720,
    > 360 => SourceQuality.q480,
    _ => SourceQuality.q360OrLess,
  };
  // Dimensões explícitas (1920x1080) são a declaração mais
  // concreta. Com várias, a última costuma ser o encode
  // real ("4K remux, encode 1920x1080"); a maior era
  // marketing e furava o teto da TV.
  final dimensions = RegExp(r'\b(\d{3,4})\s?x\s?(\d{3,4})\b')
      .allMatches(t)
      .toList();
  if (dimensions.isNotEmpty) {
    return qualityForHeight(int.parse(dimensions.last.group(2)!));
  }
  // Resoluções numéricas explícitas: com mais de uma
  // distinta, vale a menor declarada — não superestimar é
  // o lado seguro pro teto/fila, e "4K remux, encode
  // 1080p" é 1080p. 540p/576p são qualidade conhecida
  // abaixo de 720p, não desconhecida.
  final heights = <int>{
    for (final m in RegExp(
      r'\b(2160|1440|1080|720|576|540|480|360|270|240|144)[pi]\b',
    ).allMatches(t))
      int.parse(m.group(1)!),
  };
  if (heights.isNotEmpty) {
    return qualityForHeight(heights.reduce((a, b) => a < b ? a : b));
  }
  if (RegExp(r'\b(4k|uhd|ultra[ -]?hd)\b').hasMatch(t)) {
    return SourceQuality.q2160;
  }
  if (RegExp(r'\b(2k|qhd)\b').hasMatch(t)) return SourceQuality.q1440;
  if (RegExp(r'\b(fhd|full[ -]?hd)\b').hasMatch(t)) {
    return SourceQuality.q1080;
  }
  // "HD" sozinho é como muita fonte anuncia 720p.
  if (RegExp(r'\bhd\b').hasMatch(t)) return SourceQuality.q720;
  if (RegExp(r'\bsd\b').hasMatch(t)) return SourceQuality.q480;
  return SourceQuality.unknown;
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

/// Legenda externa só entra por HTTP(S) com host e sem
/// credencial embutida na URL: extensão maliciosa não pode
/// mandar o player abrir `file://` nem outro esquema local
/// via `sub-add`. Servidor local do próprio usuário
/// (127.0.0.1/LAN) continua válido — quem instalou a
/// extensão escolheu confiar nela.
bool isSafeSubtitleUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

/// Normaliza infoHash BitTorrent v1: 40 hex ou 32 base32
/// (magnet antigo) viram 40 hex minúsculo. Qualquer outra
/// coisa — inclusive hash v2 de 64 hex, que o motor local
/// não sabe buscar metadados — devolve null e a fonte P2P
/// não é considerada tocável.
String? normalizeInfoHash(String? raw) {
  final value = raw?.trim().toLowerCase() ?? '';
  if (RegExp(r'^[0-9a-f]{40}$').hasMatch(value)) return value;
  if (!RegExp(r'^[a-z2-7]{32}$').hasMatch(value)) return null;
  const alphabet = 'abcdefghijklmnopqrstuvwxyz234567';
  var buffer = 0;
  var bits = 0;
  final bytes = <int>[];
  for (final char in value.split('')) {
    buffer = (buffer << 5) | alphabet.indexOf(char);
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      bytes.add((buffer >> bits) & 0xff);
    }
  }
  if (bytes.length != 20) return null;
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Legenda externa: a que a própria fonte carrega (campo
/// `subtitles` do stream) ou a do recurso `subtitles` da
/// extensão. Guardar só o idioma descartava a legenda — o
/// player adiciona cada uma via sub-add.
class ExternalSubtitle {
  const ExternalSubtitle({
    required this.lang,
    required this.url,
    this.id,
    this.addonId,
    this.addonName,
  });
  final String lang;
  final String url;

  /// Id da legenda dentro da extensão (recurso subtitles);
  /// legenda embutida numa fonte pode não trazer.
  final String? id;

  /// Extensão de onde a legenda veio (rótulo na lista de
  /// legendas: a mesma língua pode vir de várias).
  final String? addonId;
  final String? addonName;

  Map<String, dynamic> toJson() => {
    'lang': lang,
    'url': url,
    if (id != null) 'id': id,
    if (addonId != null) 'addonId': addonId,
    if (addonName != null) 'addonName': addonName,
  };

  /// Null quando não há URL utilizável (item defensivo).
  static ExternalSubtitle? fromJson(
    Object? j, {
    String? addonId,
    String? addonName,
  }) {
    if (j is! Map) return null;
    final m = j.cast<String, dynamic>();
    String? str(Object? v) {
      if (v is! String && v is! num) return null;
      final t = '$v'.trim();
      return t.isEmpty ? null : t;
    }

    final url = str(m['url']);
    if (url == null || !isSafeSubtitleUrl(url)) return null;
    return ExternalSubtitle(
      lang: str(m['lang']) ?? '',
      url: url,
      id: str(m['id']),
      addonId: str(m['addonId']) ?? addonId,
      addonName: str(m['addonName']) ?? addonName,
    );
  }

  /// Identidade é o arquivo (idioma + endereço): a mesma
  /// legenda vinda de duas extensões é o mesmo arquivo pra
  /// tocar. Quem lista separa pela extensão ([addonId]) antes
  /// de deduplicar, se quiser mostrar as duas origens.
  @override
  bool operator ==(Object other) =>
      other is ExternalSubtitle && other.lang == lang && other.url == url;

  @override
  int get hashCode => Object.hash(lang, url);
}

enum SourceTransport { adaptive, progressive, unknown }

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
    this.videoHash,
    this.fileMustInclude,
    this.notWebReady = false,
    this.bingeGroup,
    this.trackerSources = const [],
    this.externalSubtitles = const [],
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

  /// behaviorHints.videoHash: hash do arquivo (OpenSubtitles)
  /// pra extensão de legenda casar a legenda exata.
  final String? videoHash;

  /// fileMustInclude do stream: padrão que o nome do arquivo
  /// dentro do torrent precisa casar (escolha do arquivo).
  final String? fileMustInclude;

  /// behaviorHints.notWebReady: a extensão avisa que o arquivo pode
  /// precisar de conversão em player web (no libmpv costuma tocar).
  final bool notWebReady;

  /// behaviorHints.bingeGroup: grupo pra maratona (mesma fonte nos
  /// próximos episódios), guardado e mostrado nos dados da fonte.
  final String? bingeGroup;

  /// Trackers do torrent (campo sources do stream), quando vêm.
  final List<String> trackerSources;

  /// Legendas externas que a própria fonte carrega (subtitles),
  /// com endereço pra tocar — não só o idioma.
  final List<ExternalSubtitle> externalSubtitles;

  /// Idiomas dessas legendas (rótulo na folha de Fontes).
  List<String> get subtitleLangs => [
    for (final s in externalSubtitles)
      if (s.lang.isNotEmpty) s.lang,
  ];

  /// Headers que a fonte exige (behaviorHints.proxyHeaders do
  /// protocolo Stremio): User-Agent, Referer etc.
  final Map<String, String> httpHeaders;

  /// Áudio separado do vídeo (trailer do YouTube: vídeo e áudio
  /// vêm em streams distintos; o libmpv junta via audio-file).
  final String? audioUrl;

  /// Mesma fonte com outra URL (reconexão live com sessão
  /// nova, sem perder headers/nome).
  StreamSource withUrl(String newUrl) => StreamSource(
    addonId: addonId,
    addonName: addonName,
    addonLogo: addonLogo,
    name: name,
    title: title,
    description: description,
    filename: filename,
    url: newUrl,
    infoHash: infoHash,
    fileIdx: fileIdx,
    seeders: seeders,
    sizeLabel: sizeLabel,
    videoSizeBytes: videoSizeBytes,
    videoHash: videoHash,
    fileMustInclude: fileMustInclude,
    notWebReady: notWebReady,
    bingeGroup: bingeGroup,
    trackerSources: trackerSources,
    externalSubtitles: externalSubtitles,
    httpHeaders: httpHeaders,
    audioUrl: audioUrl,
  );

  String? get normalizedInfoHash => normalizeInfoHash(infoHash);

  /// URL direta utilizável pelo player interno. Link
  /// magnet/página/esquema estranho não é fonte HTTP só por
  /// estar no campo url.
  bool get hasDirectUrl {
    final uri = Uri.tryParse(url?.trim() ?? '');
    return uri != null &&
        const {
          'http',
          'https',
          'file',
          'content',
          'rtsp',
          'rtsps',
        }.contains(uri.scheme.toLowerCase()) &&
        (uri.host.isNotEmpty || uri.path.isNotEmpty);
  }

  /// P2P de verdade é hash SEM URL direta: fonte com HTTP e
  /// infoHash toca pelo HTTP e pode entrar no automático;
  /// tratar como torrent escondia a fonte boa.
  bool get isP2p => normalizedInfoHash != null && !hasDirectUrl;
  bool get playable => hasDirectUrl || normalizedInfoHash != null;

  /// Automático só tenta rede direta HTTP(S): esquema
  /// estranho/magnet gastava tentativa e virava "morta".
  bool get automaticPlayable {
    final uri = Uri.tryParse(url?.trim() ?? '');
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  /// Transporte pelo contêiner da URL: adaptativo
  /// (HLS/DASH/SmoothStreaming) deixa o TrackSelector
  /// segurar a variante que a TV aguenta; progressive é
  /// arquivo único; desconhecido não promete nada.
  SourceTransport get transport {
    final lower = (url ?? '').toLowerCase().split('?').first;
    if (lower.endsWith('.m3u8') ||
        lower.endsWith('.mpd') ||
        lower.endsWith('.ism') ||
        lower.endsWith('.isml') ||
        lower.contains('.ism/') ||
        lower.contains('.isml/')) {
      return SourceTransport.adaptive;
    }
    if (RegExp(r'\.(mkv|mp4|m4v|mov|webm|ts|m2ts|mpg|mpeg|flv|f4v|3gp)$')
        .hasMatch(lower)) {
      return SourceTransport.progressive;
    }
    return SourceTransport.unknown;
  }

  /// Texto completo que a extensão entregou, sem cortar linha.
  String get fullText => [
    name,
    title,
    description,
    filename,
  ].where((s) => s != null && s.trim().isNotEmpty).join('\n');

  SourceQuality get quality => detectSourceQuality(fullText);

  List<String> get languageLabels => detectSourceLanguages(fullText);

  /// Idiomas inferidos desta fonte: texto + legendas externas
  /// que ela carrega (idioma da legenda conta: fonte com
  /// legenda pt serve quem quer legenda pt).
  Set<String> get languageCodes => {
    ...detectSourceLanguageCodes(fullText),
    for (final sub in externalSubtitles)
      if (languageByCode(sub.lang) != null) languageByCode(sub.lang)!.code,
  };

  /// Pontuação de idioma pra hierarquia: casa o primário (3),
  /// o secundário (2), não declarou nada (1 — pode ser o seu,
  /// não pune) ou declarou só outro idioma (0).
  int languageScore(String? primary, String? secondary) {
    final codes = languageCodes;
    if (codes.isEmpty) return 1;
    final p = languageByCode(primary)?.code;
    if (p != null && codes.contains(p)) return 3;
    final sec = languageByCode(secondary)?.code;
    if (sec != null && codes.contains(sec)) return 2;
    return 0;
  }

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
    // Parse defensivo: extensão entrega campo com tipo errado
    // (número como texto, hints como lista...) e isso não pode
    // derrubar a fonte — muito menos a extensão inteira.
    final rawHints = j['behaviorHints'];
    final hints = rawHints is Map ? rawHints.cast<String, dynamic>() : null;
    String? str(Object? v) {
      // Lista/mapa virando texto ('[a, b]') criava URL falsa
      // tocável — só texto/número contam.
      if (v is! String && v is! num) return null;
      final t = '$v'.trim();
      return t.isEmpty ? null : t;
    }

    int? integer(Object? v) {
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v.trim());
      return null;
    }

    final filename = str(hints?['filename'] ?? j['filename']);
    final text =
        '${j['name'] ?? ''}\n${j['title'] ?? ''}\n'
        '${j['description'] ?? ''}\n${filename ?? ''}';
    final rawSources = j['sources'];
    final rawSubs = j['subtitles'];
    return StreamSource(
      addonId: addonId,
      addonName: addonName,
      addonLogo: addonLogo,
      name: str(j['name']),
      title: str(j['title']),
      description: str(j['description']),
      filename: filename,
      url: str(j['url']),
      infoHash: normalizeInfoHash(str(j['infoHash'])),
      fileIdx: (integer(j['fileIdx']) ?? -1) >= 0
          ? integer(j['fileIdx'])
          : null,
      seeders: _parseSeeders(text),
      sizeLabel: _parseSize(text, hints),
      videoSizeBytes: (integer(hints?['videoSize']) ?? 0) > 0
          ? integer(hints?['videoSize'])
          : null,
      videoHash: _validVideoHash(str(hints?['videoHash'])),
      fileMustInclude: _boundedText(str(j['fileMustInclude']), 300),
      notWebReady: hints?['notWebReady'] == true,
      bingeGroup: str(hints?['bingeGroup']),
      trackerSources: rawSources is List
          ? rawSources
                .whereType<String>()
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty && e.length <= 500)
                .take(50)
                .toList()
          : const [],
      externalSubtitles: rawSubs is List
          ? [
              for (final e in rawSubs)
                ?ExternalSubtitle.fromJson(
                  e,
                  addonId: addonId,
                  addonName: addonName,
                ),
            ]
          : const [],
      httpHeaders: _parseHeaders(j, hints),
    );
  }

  static String? _validVideoHash(String? value) =>
      value != null && RegExp(r'^[0-9a-fA-F]{8,64}$').hasMatch(value)
      ? value.toLowerCase()
      : null;

  static String? _boundedText(String? value, int maxLength) =>
      value != null && value.length <= maxLength ? value : null;

  static Map<String, String> _parseHeaders(
    Map<String, dynamic> j,
    Map<String, dynamic>? hints,
  ) {
    final out = <String, String>{};
    void add(Object? raw) {
      if (raw is Map) {
        raw.forEach((k, v) {
          // Chave normalizada em minúsculas: 'User-Agent' e
          // 'user-agent' são o mesmo header — sem isso ele
          // duplicava rio abaixo (player externo, identidade).
          final key = '$k'.trim().toLowerCase();
          final value = '$v'.replaceAll(RegExp(r'[\r\n]'), ' ').trim();
          if (key.isNotEmpty && v != null && value.isNotEmpty) {
            out[key] = value;
          }
        });
      }
    }

    final proxy = hints?['proxyHeaders'];
    if (proxy is Map) add(proxy['request']);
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
    final rawBytes = hints?['videoSize'];
    final bytes = rawBytes is num
        ? rawBytes.toInt()
        : int.tryParse('${rawBytes ?? ''}');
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

/// Filtro rápido de seeders mínimos da janela de Fontes
/// (Leandro, 28/12/2026): vale só pro torrent — fonte HTTP
/// não depende de seeder e continua na lista. Torrent sem
/// seeders declarados não prova o mínimo e sai; quem quer
/// só torrent combina com o filtro de tipo.
bool sourcePassesMinSeeders(StreamSource s, int minSeeders) {
  if (minSeeders <= 0 || !s.isP2p) return true;
  return (s.seeders ?? -1) >= minSeeders;
}

/// Ordenação "Mais seeders" da janela de Fontes: diferente
/// do "Melhor sinal" (HTTP primeiro), aqui quem pediu quer
/// a quantidade de seeders mandando — torrent com mais
/// seeders primeiro, torrent sem declaração depois e HTTP
/// (sem seeders) por último. Empate: arquivo menor primeiro
/// (começa antes), depois qualidade maior.
int compareSourcesBySeeders(StreamSource a, StreamSource b) {
  int group(StreamSource s) => !s.isP2p ? 2 : (s.seeders == null ? 1 : 0);
  final byGroup = group(a).compareTo(group(b));
  if (byGroup != 0) return byGroup;
  final bySeeders = (b.seeders ?? -1).compareTo(a.seeders ?? -1);
  if (bySeeders != 0) return bySeeders;
  final bySize = (a.sizeBytes ?? 1 << 62).compareTo(b.sizeBytes ?? 1 << 62);
  if (bySize != 0) return bySize;
  return b.quality.rank.compareTo(a.quality.rank);
}

/// Comparador ÚNICO da hierarquia (Leandro, 25/12/2026):
/// agrupamento estrito, critério por critério, na ordem que
/// a pessoa configurou. O primeiro critério separa os grupos
/// (ex.: tudo em português antes de qualquer outro idioma),
/// o segundo ordena DENTRO de cada grupo (qualidade) e o
/// terceiro desempata dentro do subgrupo (sinal). Nunca é
/// soma de pontos: critério de baixo não compensa critério
/// de cima. Lista de Fontes, Assistir automático, fallback,
/// Cast, canal e próximo episódio usam este mesmo comparador
/// — duas lógicas divergindo foi o que deixou uma fonte em
/// inglês passar na frente das em português.
int compareSourceCriterion(
  StreamSource a,
  StreamSource b,
  SourceCriterion criterion, {
  String? languagePrimary,
  String? languageSecondary,
}) {
  int bySignal() {
    // HTTP direto toca na hora; P2P depende de seeders.
    if (a.isP2p != b.isP2p) return a.isP2p ? 1 : -1;
    if (a.isP2p) {
      final bySeeders = (b.seeders ?? -1).compareTo(a.seeders ?? -1);
      if (bySeeders != 0) return bySeeders;
    }
    // Adaptativo antes de progressive/desconhecido no mesmo
    // grupo: HLS/DASH deixa o TrackSelector segurar a
    // variante da TV; MKV único ou pega ou não pega.
    final transportRank = {
      SourceTransport.adaptive: 0,
      SourceTransport.progressive: 1,
      SourceTransport.unknown: 2,
    };
    final byTransport = transportRank[a.transport]!.compareTo(
      transportRank[b.transport]!,
    );
    if (byTransport != 0) return byTransport;
    // Tamanho é sanidade, não prêmio: arquivo minúsculo pra
    // qualidade declarada (sample/errado/bitrate miserável)
    // vai pro fim; entre tamanhos plausíveis, o menor
    // começa antes; sem tamanho fica no meio.
    int sizeBucket(StreamSource s) {
      final size = s.sizeBytes;
      if (size == null) return 1;
      return size < 500 * 1024 * 1024 ? 2 : 0;
    }

    final byBucket = sizeBucket(a).compareTo(sizeBucket(b));
    if (byBucket != 0) return byBucket;
    return (a.sizeBytes ?? 1 << 62).compareTo(b.sizeBytes ?? 1 << 62);
  }

  return switch (criterion) {
    // Primário (3) > secundário (2) > sem declaração (1,
    // pode ser o seu idioma) > só outro idioma (0).
    SourceCriterion.language =>
      b
          .languageScore(languagePrimary, languageSecondary)
          .compareTo(a.languageScore(languagePrimary, languageSecondary)),
    SourceCriterion.quality => b.quality.rank.compareTo(a.quality.rank),
    SourceCriterion.signal => bySignal(),
  };
}

int compareSourcesByHierarchy(
  StreamSource a,
  StreamSource b, {
  required List<SourceCriterion> hierarchy,
  String? languagePrimary,
  String? languageSecondary,
}) {
  final order = sanitizeSourceHierarchy(hierarchy.map((c) => c.name));
  for (final criterion in order) {
    final result = compareSourceCriterion(
      a,
      b,
      criterion,
      languagePrimary: languagePrimary,
      languageSecondary: languageSecondary,
    );
    if (result != 0) return result;
  }
  return 0;
}

/// Filtra pelas qualidades ligadas e ordena pela prioridade.
/// [hidden] conta quantas o filtro escondeu (pra folha de Fontes
/// avisar e oferecer "mostrar mesmo assim" com [showHidden]).
/// Empate total mantém a ordem de chegada (hierarquia das
/// extensões) — a ordenação é estável de propósito.
({List<StreamSource> visible, int hidden}) filterAndSortSources(
  List<StreamSource> sources, {
  required Set<SourceQuality> allowed,
  SourcePriority priority = SourcePriority.quality,
  List<SourceCriterion>? hierarchy,
  String? languagePrimary,
  String? languageSecondary,
  bool showHidden = false,
  bool includeP2p = true,
}) {
  final order = hierarchy == null
      ? hierarchyFromLegacyPriority(priority)
      : sanitizeSourceHierarchy(hierarchy.map((c) => c.name));
  final indexed = sources.indexed
      .where((e) => includeP2p || !e.$2.isP2p)
      .toList();
  final hidden = indexed.where((e) => !allowed.contains(e.$2.quality)).length;
  final kept = showHidden
      ? indexed
      : indexed.where((e) => allowed.contains(e.$2.quality)).toList();

  kept.sort((x, y) {
    final result = compareSourcesByHierarchy(
      x.$2,
      y.$2,
      hierarchy: order,
      languagePrimary: languagePrimary,
      languageSecondary: languageSecondary,
    );
    return result != 0 ? result : x.$1.compareTo(y.$1);
  });
  return (visible: [for (final e in kept) e.$2], hidden: hidden);
}

/// Contêiner declarado da fonte (extensão do arquivo/URL),
/// minúsculo e sem ponto; null quando a extensão não diz.
/// Query nunca entra: token não é formato.
String? sourceContainerOf(StreamSource source) {
  String? extOf(String? raw) {
    if (raw == null) return null;
    final clean = raw.split('?').first.split('#').first.trim();
    final base = clean.split(RegExp(r'[/\\]')).last;
    final dot = base.lastIndexOf('.');
    if (dot <= 0 || dot == base.length - 1) return null;
    final ext = base.substring(dot + 1).toLowerCase();
    return RegExp(r'^[a-z0-9]{2,5}$').hasMatch(ext) ? ext : null;
  }

  return extOf(source.filename) ?? extOf(source.url);
}

/// Formato que o Media3 da TV comprovadamente não abre
/// (diagnóstico TCL 23/12/2026: ERROR_CODE_PARSING_CONTAINER_
/// UNSUPPORTED repetido 3x gastando RAM/tempo). Só o certo:
/// contêiner sem extractor no Media3 (avi/wmv/rm/vob/iso/
/// divx/asf) e codec de vídeo sem decoder Android comum
/// declarado no texto (xvid/divx/wmv/vc-1). MKV/MP4/WebM/TS/
/// FLV/MPG/MPEG/F4V/3GP têm extractor interno do pacote
/// (auditoria 25/12/2026) e NÃO são cortados; HLS/DASH/
/// SmoothStreaming/RTSP idem. Desconhecido também passa —
/// quem decide é a
/// tentativa, e o erro marca a assinatura pra não repetir.
bool media3LikelyUnsupported(StreamSource source) {
  const badContainers = {
    'avi',
    'wmv',
    'rm',
    'rmvb',
    'vob',
    'iso',
    'divx',
    'asf',
  };
  if (badContainers.contains(sourceContainerOf(source))) return true;
  final text = source.fullText.toLowerCase();
  return RegExp(r'\b(xvid|divx|wmv3?|vc-?1)\b').hasMatch(text);
}

String? sourceDeclaredCodecToken(StreamSource source) {
  final text = source.fullText.toLowerCase();
  final raw = RegExp(
    r'\b(hevc|h\.?265|x265|avc|h\.?264|x264|av1|vp9|vp8|10[ -]?bit|hdr10\+?|hdr)\b',
  ).firstMatch(text)?.group(0);
  return switch (raw) {
    'h265' || 'h.265' || 'x265' => 'hevc',
    'h264' || 'h.264' || 'x264' => 'avc',
    '10bit' || '10-bit' || '10 bit' => '10bit',
    _ => raw,
  };
}

/// Assinatura de formato pra não repetir o mesmo erro sem
/// condenar o formato inteiro: contêiner + codec declarado
/// + faixa de altura. Um MKV HEVC quebrado não pula todos
/// os MKV AVC da fila (a maioria das fontes). Sem codec
/// declarado, a assinatura volta a ser por extensão.
String sourceFormatSignature(StreamSource source) {
  final container = sourceContainerOf(source) ?? 'sem-formato';
  final codec = sourceDeclaredCodecToken(source);
  // Sempre por extensão: contêiner recusado numa fonte (ex.:
  // arquivo disfarçado/HTML de erro do host, log TCL 0.2.8)
  // não condena o mesmo formato vindo de outra extensão.
  return '${source.addonId}|$container|${source.quality.height}|'
      '${codec ?? 'codec?'}';
}

/// Erro de contêiner do Media3 (formato não suportado), pra
/// pular as fontes irmãs do mesmo formato sem tentar de novo.
bool media3ContainerUnsupported(Object error) =>
    '$error'.contains('PARSING_CONTAINER_UNSUPPORTED') ||
    '$error'.contains('ERROR_CODE_PARSING_CONTAINER');

/// Falha de decoder/vídeo preto: repetir fonte irmã da mesma
/// extensão, contêiner, altura e codec declarado só recria o
/// mesmo decoder na TV fraca. Assinatura estreita de propósito:
/// outra extensão ou outra qualidade continua tentável.
String sourceDecoderFailureSignature(StreamSource source) {
  final codec = sourceDeclaredCodecToken(source);
  return '${source.addonId}|${sourceContainerOf(source) ?? 'sem-formato'}|'
      '${source.quality.height}|${codec ?? 'codec?'}';
}

/// Falha do decoder de ÁUDIO (AAC software da TCL, log
/// 0.2.8): o resgate FFmpeg em runtime tenta a mesma fonte;
/// se ainda assim cair, a fila desce fonte a fonte — nunca
/// marca assinatura de decoder de vídeo, que pularia irmãs
/// com o mesmo vídeo e áudio bom.
bool media3AudioDecoderFailure(Object error) =>
    '$error'.contains('MediaCodecAudioRenderer');

bool media3DecoderOrBlackFailure(Object error) =>
    !media3AudioDecoderFailure(error) &&
    ('$error'.contains('DECODER_INIT_FAILED') ||
        '$error'.contains('ERROR_CODE_DECODING_FAILED') ||
        '$error'.contains('video-preto'));

/// Fonte HTTP barrada pela política cleartext do Android
/// (ERROR_CODE_IO_CLEARTEXT_NOT_PERMITTED, TCL 24/12/2026).
/// A config de rede libera mídia/extensão do usuário e força
/// HTTPS nos domínios de conta; se ainda assim barrar, as
/// fontes HTTP irmãs são puladas e a saída é trocar de fonte.
bool media3CleartextBlocked(Object error) =>
    '$error'.contains('CLEARTEXT_NOT_PERMITTED') ||
    '$error'.toLowerCase().contains('cleartext http traffic');

/// Tecnologia declarada na fonte que o aparelho não decodifica
/// (Leandro, 25/12/2026): codec de vídeo sem decoder (HEVC,
/// AV1, VP9) ou HDR/Dolby Vision sem suporte na tela. Áudio
/// AC3/EAC3/DTS/TrueHD NÃO entra: a extensão FFmpeg decodifica
/// por software quando falta hardware. Capacidade desconhecida
/// não condena; fonte sem declaração de codec passa (quem
/// decide é a tentativa, com erro marcado pra não repetir).
bool sourceTechUnsupported(
  StreamSource source,
  DeviceCapabilities caps, {
  bool requireHardwareVideo = false,
}) {
  if (!caps.known && caps.decoders.isEmpty) return false;
  final text = source.fullText.toLowerCase();
  bool declared(String pattern) => RegExp(pattern).hasMatch(text);

  bool videoUnsupported(String mime) {
    if (requireHardwareVideo && caps.decoders.isNotEmpty) {
      if (!caps.supportsHardwareVideoCodec(mime)) return true;
      final maxHeight = caps.hardwareVideoCodecMaxHeight(mime);
      final height = source.quality.height;
      // Teto declarado absurdo já vem saneado; altura da
      // fonte acima do hardware não entra no automático.
      if (height > 0 && maxHeight > 0 && height > maxHeight + 8) {
        return true;
      }
      return false;
    }
    return !caps.supportsVideoCodec(mime);
  }

  if (declared(r'\b(hevc|h\.?265|x265)\b') && videoUnsupported('video/hevc')) {
    return true;
  }
  if (declared(r'\bav1\b') && videoUnsupported('video/av01')) {
    return true;
  }
  if (declared(r'\bvp9\b') && videoUnsupported('video/x-vnd.on2.vp9')) {
    return true;
  }
  if (declared(r'\b(avc|h\.?264|x264)\b') &&
      requireHardwareVideo &&
      videoUnsupported('video/avc')) {
    return true;
  }
  // Áudio: AC3/EAC3/DTS/TrueHD/AAC/MP3/FLAC têm rota
  // MediaCodec ou FFmpeg do pacote; WMA/AC-4/IAMF sem
  // decoder do aparelho não têm rota no Media3 da TV.
  final audioMime = switch (true) {
    _ when declared(r'\b(wma|windows media audio)\b') => 'audio/x-ms-wma',
    _ when declared(r'\b(ac-?4|iamf|mpeg-h)\b') => 'audio/ac4',
    _ => null,
  };
  if (audioMime != null &&
      caps.codecRoute(audioMime) == CodecRoute.unsupported) {
    return true;
  }
  if (declared(r'\b(dolby[ -]?vision|dovi|dv)\b') &&
      !caps.supportsDolbyVision) {
    return true;
  }
  if (declared(r'\b(hdr10\+?|hdr)\b') &&
      !caps.supportsHdr10 &&
      !caps.supportsDolbyVision) {
    return true;
  }
  return false;
}

bool sourceIsCleartextHttp(StreamSource source) =>
    (source.url ?? '').toLowerCase().startsWith('http://');

/// Risco de uma fonte na TV fraca (reinícios TCL 25/12/2026,
/// inclusive fonte manual 1080p com engasgos): resolução
/// sozinha não conta a história — codec pesado, 10-bit, HDR,
/// 60 fps e bitrate estimado pelo tamanho/duração decidem se
/// 1080p é só cautela ou combinação pra bloquear sem o
/// desbloqueio avançado. Sem declaração, não inventa: 1080p
/// desconhecido é cautela, nunca "seguro" presumido.
enum WeakTvSourceRisk { safe, caution, high }

class WeakTvSourceAssessment {
  const WeakTvSourceAssessment(
    this.risk,
    this.reasons,
    this.bitrateMbps, {
    this.codecOnlyHighRisk = false,
  });
  final WeakTvSourceRisk risk;
  final List<String> reasons;

  /// Alto risco sem fator duro: codec pesado/10-bit ou
  /// bitrate de 8–12 Mbps. Na fila automática isso vai pro
  /// FIM do grupo, não pra fora: anime 1080p AVC de
  /// ~8,3 Mbps é decodificável e não pode sumir. HDR,
  /// 50/60 fps, bitrate acima de 12 Mbps ou acima de 1080p
  /// continuam fora do automático.
  final bool codecOnlyHighRisk;

  /// Declarado no texto ou estimado por tamanho ÷ duração.
  final double? bitrateMbps;
}

WeakTvSourceAssessment weakTvSourceAssessment(
  StreamSource source, {
  int? runtimeMinutes,
  DeviceCapabilities caps = const DeviceCapabilities(),
}) {
  final text = source.fullText.toLowerCase();
  bool declared(String pattern) => RegExp(pattern).hasMatch(text);
  final reasons = <String>[];
  var score = 0;
  var hardFactor = false;

  final height = source.quality.height;
  if (height > 1080) {
    hardFactor = true;
    score += 3;
    reasons.add('${height}p acima do teto da TV fraca');
  } else if (height == 1080) {
    score += 1;
    reasons.add('1080p na TV de ~1 GB');
  }

  final heavyCodec = declared(r'\b(hevc|h\.?265|x265|av1|vp9)\b');
  if (heavyCodec) {
    score += height >= 1080 ? 2 : 1;
    reasons.add('codec pesado declarado (HEVC/AV1/VP9)');
  }
  if (declared(r'\b10[ -]?bit\b')) {
    score += 2;
    reasons.add('10-bit declarado');
  }
  if (declared(r'\b(hdr10\+?|hdr|dolby[ -]?vision|dovi)\b')) {
    hardFactor = true;
    score += 2;
    reasons.add('HDR/Dolby Vision declarado');
  }
  if (declared(r'\b(50|60)\s?fps\b')) {
    hardFactor = true;
    score += 2;
    reasons.add('50/60 fps declarado');
  }
  if (sourceTechUnsupported(source, caps, requireHardwareVideo: true)) {
    hardFactor = true;
    score += 3;
    reasons.add('tecnologia sem suporte no aparelho');
  }
  if (source.notWebReady) {
    score += 1;
    reasons.add('fonte marcada como não pronta pra web');
  }

  double? bitrateMbps;
  final declaredBitrate = RegExp(
    r'(\d+(?:[.,]\d+)?)\s?(mbps|mbit/s|kbps|kbit/s)\b',
  ).firstMatch(text);
  if (declaredBitrate != null) {
    final value = double.parse(declaredBitrate.group(1)!.replaceAll(',', '.'));
    bitrateMbps = declaredBitrate.group(2)!.startsWith('k')
        ? value / 1000
        : value;
  } else if (source.sizeBytes != null &&
      runtimeMinutes != null &&
      runtimeMinutes > 0) {
    bitrateMbps = source.sizeBytes! * 8 / (runtimeMinutes * 60) / 1000000;
  }
  if (bitrateMbps != null) {
    if (bitrateMbps > 12) {
      hardFactor = true;
      score += 3;
      reasons.add('bitrate estimado ${bitrateMbps.toStringAsFixed(1)} Mbps');
    } else if (bitrateMbps > 8) {
      // 8–12 Mbps: fim da fila, não fora dela.
      score += 2;
      reasons.add('bitrate estimado ${bitrateMbps.toStringAsFixed(1)} Mbps');
    } else if (height >= 1080 && bitrateMbps > 6) {
      score += 1;
      reasons.add('bitrate estimado ${bitrateMbps.toStringAsFixed(1)} Mbps');
    }
  } else if (height >= 1080 && !declared(r'\b(avc|h\.?264|x264)\b')) {
    reasons.add('codec/bitrate não declarados');
  }

  final risk = score >= 3
      ? WeakTvSourceRisk.high
      : score >= 1
      ? WeakTvSourceRisk.caution
      : WeakTvSourceRisk.safe;
  return WeakTvSourceAssessment(
    risk,
    reasons,
    bitrateMbps,
    codecOnlyHighRisk:
        risk == WeakTvSourceRisk.high &&
        !hardFactor &&
        (heavyCodec ||
            (bitrateMbps != null && bitrateMbps > 8 && bitrateMbps <= 12)),
  );
}

/// Teto automático pra TV fraca: teto é teto, não preferência.
/// Sem fonte dentro dele a fila volta vazia e a pessoa escolhe
/// na mão com aviso — o automático nunca sobe pra 1080p/4K só
/// porque não achou 720p (reinício TCL em fonte 1080p,
/// 25/12/2026). Desconhecida sem sinal pesado pode entrar
/// atrás das conhecidas; HEVC/AV1/VP9/10-bit suportado vai
/// pro fim da fila, não pra fora — fora só sem decoder no
/// aparelho, HDR, 50/60 fps, bitrate alto ou acima do teto.
List<StreamSource> capSourcesForWeakTv(
  List<StreamSource> sources, {
  int availableMemoryMb = 0,
  int? preferredMaxHeight,
  int? runtimeMinutes,
  DeviceCapabilities caps = const DeviceCapabilities(),
  bool weakContainment = true,
  List<SourceCriterion> hierarchy = defaultSourceHierarchy,
  String? languagePrimary,
  String? languageSecondary,
}) {
  final assessments = <StreamSource, WeakTvSourceAssessment>{};
  final compatible = sources.where((s) {
    if (media3LikelyUnsupported(s) ||
        sourceTechUnsupported(s, caps, requireHardwareVideo: weakContainment)) {
      return false;
    }
    if (!weakContainment) return true;
    final assessment = weakTvSourceAssessment(
      s,
      runtimeMinutes: runtimeMinutes,
      caps: caps,
    );
    assessments[s] = assessment;
    return assessment.risk != WeakTvSourceRisk.high ||
        assessment.codecOnlyHighRisk;
  }).toList();
  if (compatible.isEmpty) return const [];

  SourceQuality qualityForCeiling(int height) => switch (height) {
    > 1800 => SourceQuality.q2160,
    > 1200 => SourceQuality.q1440,
    > 900 => SourceQuality.q1080,
    > 600 => SourceQuality.q720,
    > 360 => SourceQuality.q480,
    _ => SourceQuality.q360OrLess,
  };

  var ceiling = weakContainment
      ? (preferredMaxHeight != null
            ? (preferredMaxHeight <= 720
                  ? SourceQuality.q720
                  : SourceQuality.q1080)
            : (availableMemoryMb > 0 && availableMemoryMb < 180)
            ? SourceQuality.q720
            : SourceQuality.q1080)
      : SourceQuality.q2160;
  // Teto da fonte no aparelho: decoder que só aguenta 720p
  // não recebe 1080p; UI 720p com decoder 1080p na TV não
  // bloqueia 1080p (sourceCeilingHeight separa os dois).
  final deviceCeilingHeight = caps.sourceCeilingHeight(tv: true);
  if (deviceCeilingHeight > 0) {
    final deviceCeiling = qualityForCeiling(deviceCeilingHeight);
    if (deviceCeiling.rank < ceiling.rank) ceiling = deviceCeiling;
  }

  bool known(StreamSource s) => s.quality.height > 0;
  final within = compatible
      .where((s) => known(s) && s.quality.rank <= ceiling.rank)
      .toList();
  final unknown = compatible
      .where((s) => !known(s) && s.quality != SourceQuality.cam)
      .toList();
  // Desconhecida entra JUNTO, na ordem da hierarquia que
  // chegou: fonte pt sem qualidade declarada (HLS comum)
  // não some porque existe uma 720p em outro idioma. CAM
  // é qualidade conhecida ruim, não desconhecida: só CAM
  // na lista = fila automática vazia e escolha manual.
  final allowed = <StreamSource>[
    for (final s in compatible)
      if (within.contains(s) || unknown.contains(s)) s,
  ];
  if (allowed.isEmpty) return const [];
  if (!weakContainment) return allowed;

  // Codec pesado por último DENTRO do primeiro grupo da
  // hierarquia, nunca atravessando ele: pt HEVC continua
  // antes de en AVC quando idioma manda; dentro do grupo
  // pt, AVC tenta antes de HEVC.
  final order = sanitizeSourceHierarchy(hierarchy.map((c) => c.name));
  final indexed = allowed.indexed.toList();
  indexed.sort((x, y) {
    final byFirst = compareSourceCriterion(
      x.$2,
      y.$2,
      order.first,
      languagePrimary: languagePrimary,
      languageSecondary: languageSecondary,
    );
    if (byFirst != 0) return byFirst;
    bool endOfGroup(StreamSource s) =>
        sourceHeavyCodecDeclared(s) ||
        (assessments[s]?.codecOnlyHighRisk ?? false);
    final byCodec = (endOfGroup(x.$2) ? 1 : 0).compareTo(
      endOfGroup(y.$2) ? 1 : 0,
    );
    if (byCodec != 0) return byCodec;
    // Desconhecida entra no grupo, mas atrás da conhecida do
    // mesmo grupo: não fingir leveza nem roubar a vez.
    final byKnown = (known(x.$2) ? 0 : 1).compareTo(known(y.$2) ? 0 : 1);
    if (byKnown != 0) return byKnown;
    return x.$1.compareTo(y.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Fila de tentativas do Assistir automático/canal: mesmo
/// agrupamento estrito da lista de Fontes
/// ([compareSourcesByHierarchy]), sem as mortas da sessão e
/// com limite de tentativas. Empate total mantém a ordem de
/// chegada (hierarquia das extensões). Na TV fraca, codec
/// pesado declarado tenta por último por segurança do
/// aparelho — é a única coisa acima da hierarquia, junto
/// dos cortes de incompatibilidade/teto.
bool sourceHeavyCodecDeclared(StreamSource s) =>
    RegExp(r'\b(hevc|h\.?265|x265|av1|vp9|10[ -]?bit)\b')
        .hasMatch(s.fullText.toLowerCase());

List<StreamSource> orderSourceAttempts(
  List<StreamSource> sources, {
  required List<SourceCriterion> hierarchy,
  String? languagePrimary,
  String? languageSecondary,
  int maxAttempts = 5,
  Set<String>? deadKeys,
  Set<String>? skipFormatSignatures,
  bool includeP2p = false,
  bool heavyCodecLast = false,
}) {
  final seen = <String>{};
  final indexed = sources.indexed.where((e) {
    final source = e.$2;
    if (!source.playable) return false;
    if (!includeP2p && !source.automaticPlayable) return false;
    if (includeP2p && source.isP2p) {
      // P2P só entra quando quem chama pediu explicitamente.
    } else if (source.isP2p) {
      return false;
    }
    final key = sourceAttemptKey(source);
    // Mesma URL vinda de várias extensões é uma tentativa
    // só, não cinco: deduplica antes de contar o teto.
    if (!seen.add(key)) return false;
    if (deadKeys != null ? deadKeys.contains(key) : isSourceDead(source)) {
      return false;
    }
    if (sourceHostCoolingDown(source)) return false;
    if (skipFormatSignatures?.contains(sourceFormatSignature(source)) ??
        false) {
      return false;
    }
    return true;
  }).toList();
  final order = sanitizeSourceHierarchy(hierarchy.map((c) => c.name));
  indexed.sort((x, y) {
    if (heavyCodecLast) {
      // Pesado por último dentro do primeiro grupo da
      // hierarquia, sem atravessar idioma/qualidade que a
      // pessoa pôs na frente.
      final byFirst = compareSourceCriterion(
        x.$2,
        y.$2,
        order.first,
        languagePrimary: languagePrimary,
        languageSecondary: languageSecondary,
      );
      if (byFirst != 0) return byFirst;
      final byCodec = (sourceHeavyCodecDeclared(x.$2) ? 1 : 0).compareTo(
        sourceHeavyCodecDeclared(y.$2) ? 1 : 0,
      );
      if (byCodec != 0) return byCodec;
    }
    final byHierarchy = compareSourcesByHierarchy(
      x.$2,
      y.$2,
      hierarchy: hierarchy,
      languagePrimary: languagePrimary,
      languageSecondary: languageSecondary,
    );
    return byHierarchy != 0 ? byHierarchy : x.$1.compareTo(y.$1);
  });
  return [for (final e in indexed.take(maxAttempts)) e.$2];
}

/// Reprodução rápida (Leandro, 25/12/2026): a primeira fonte
/// que já cumpre os requisitos toca sem esperar todas as
/// extensões responderem; o restante da busca continua em
/// segundo plano e vira a reserva ordenada pela hierarquia.
/// "Boa o bastante pra não esperar" é conservador de propósito:
/// idioma primário quando idioma manda, qualidade no teto útil
/// (1080p, ou o teto do aparelho/filtro quando menor) e sinal
/// decente (HTTP direto; bitrate estimado sem exagero quando
/// tamanho e duração são conhecidos). Fonte mediana não rouba
/// a vez de uma melhor que chegaria segundos depois — nesse
/// caso a busca termina e a hierarquia escolhe com tudo na mão.
bool sourceIsFastStartReady(
  StreamSource s, {
  required Set<SourceQuality> allowed,
  required List<SourceCriterion> hierarchy,
  String? languagePrimary,
  String? languageSecondary,
  int? maxHeight,
  int? runtimeMinutes,
  bool avoidHeavyCodec = false,
}) {
  if (!s.automaticPlayable || s.isP2p || !allowed.contains(s.quality)) {
    return false;
  }
  if (isSourceDead(s) || sourceHostCoolingDown(s)) return false;
  if (avoidHeavyCodec && sourceHeavyCodecDeclared(s)) return false;
  final height = s.quality.height;
  if (height < 720) return false;
  if (maxHeight != null && maxHeight > 0 && height > maxHeight) return false;
  // Teto útil: não espera 4K pra começar (1080p já é o alvo),
  // mas também não começa em 720p se o aparelho/filtro aceita
  // 1080p e uma fonte melhor pode estar a caminho.
  var targetHeight = 1080;
  if (maxHeight != null && maxHeight > 0 && maxHeight < targetHeight) {
    targetHeight = maxHeight;
  }
  final allowedHeights = allowed.map((q) => q.height).where((h) => h > 0);
  if (allowedHeights.isNotEmpty) {
    final bestAllowed = allowedHeights.reduce((a, b) => a > b ? a : b);
    if (bestAllowed < targetHeight) targetHeight = bestAllowed;
  }
  if (height < targetHeight) return false;
  final order = sanitizeSourceHierarchy(hierarchy.map((c) => c.name));
  final score = s.languageScore(languagePrimary, languageSecondary);
  // Idioma na frente da hierarquia: só o primário libera o
  // começo rápido. Outro critério na frente: secundário ou
  // primário servem, outro idioma declarado espera a busca
  // completa (a hierarquia ainda pode escolhê-lo no fim).
  if (order.first == SourceCriterion.language) {
    if (languagePrimary != null && score < 3) return false;
    if (languagePrimary == null && score < 1) return false;
  } else if (score < 2 && languagePrimary != null) {
    return false;
  }
  // Sinal decente: arquivo gigante pra duração é bitrate alto
  // demais pra começar sem pensar (buffer eterno). Sem tamanho
  // ou duração conhecidos, HTTP direto já é o sinal bom.
  final size = s.sizeBytes;
  if (size != null && runtimeMinutes != null && runtimeMinutes > 0) {
    final mbps = size * 8 / (runtimeMinutes * 60) / 1000000;
    if (mbps > (avoidHeavyCodec ? 12 : 25)) return false;
  }
  return true;
}

/// Identidade de uma fonte pra marca de morta: endereço
/// sem query (token muda, o arquivo é o mesmo), sem a
/// extensão — a mesma URL vinda de cinco extensões é o
/// mesmo arquivo morto, não cinco tentativas.
String sourceAttemptKey(StreamSource s) {
  final url = (s.url ?? '').trim();
  if (url.isNotEmpty) return 'url|${url.split('?').first.split('#').first}';
  return 'hash|${s.normalizedInfoHash ?? ''}|${s.fileIdx ?? ''}';
}

/// Fontes que já falharam: não são tentadas de novo no
/// automático por 30 min (transitório de rede não condena
/// a fonte boa até fechar o app). Escolha manual em
/// Fontes continua livre — quem manda é a pessoa.
final Map<String, DateTime> deadSourceKeys = {};

void markSourceDead(StreamSource s, {DateTime? now}) {
  deadSourceKeys[sourceAttemptKey(s)] = now ?? DateTime.now();
}

bool isSourceDead(StreamSource s, {DateTime? now}) {
  final at = deadSourceKeys[sourceAttemptKey(s)];
  if (at == null) return false;
  final current = now ?? DateTime.now();
  if (current.difference(at) > const Duration(minutes: 30)) {
    deadSourceKeys.remove(sourceAttemptKey(s));
    return false;
  }
  return true;
}

/// Cooldown por host: CDN fora do ar queimava a fila
/// inteira fonte a fonte (caso BXStream/IO_NETWORK).
/// Depois de 2 falhas de rede/HTTP no mesmo host em
/// 10 min, irmãs do host são puladas na fila automática.
final Map<String, List<DateTime>> _sourceHostFailures = {};

String? sourceHostOf(StreamSource s) {
  final host = Uri.tryParse(s.url ?? '')?.host.toLowerCase();
  return host == null || host.isEmpty ? null : host;
}

bool media3NetworkOrHttpFailure(Object error) {
  final text = '$error'.toUpperCase();
  return text.contains('IO_NETWORK') ||
      text.contains('IO_BAD_HTTP_STATUS') ||
      text.contains('ERROR_CODE_IO') ||
      RegExp(r'\b(403|404|429|500|502|503|504)\b').hasMatch(text);
}

void markSourceHostFailure(StreamSource s, Object error, {DateTime? now}) {
  if (!media3NetworkOrHttpFailure(error)) return;
  final host = sourceHostOf(s);
  if (host == null) return;
  final current = now ?? DateTime.now();
  final list = _sourceHostFailures.putIfAbsent(host, () => []);
  list.removeWhere(
    (at) => current.difference(at) > const Duration(minutes: 10),
  );
  list.add(current);
}

bool sourceHostCoolingDown(StreamSource s, {DateTime? now}) {
  final host = sourceHostOf(s);
  if (host == null) return false;
  final current = now ?? DateTime.now();
  final list = _sourceHostFailures[host];
  if (list == null) return false;
  list.removeWhere(
    (at) => current.difference(at) > const Duration(minutes: 10),
  );
  if (list.isEmpty) _sourceHostFailures.remove(host);
  return list.length >= 2;
}

void clearSourceFailureMemoryForTest() {
  deadSourceKeys.clear();
  _sourceHostFailures.clear();
}

/// Fontes do próximo episódio: a hierarquia configurada
/// manda primeiro, em agrupamento estrito
/// ([compareSourcesByHierarchy]); continuar na "mesma fonte"
/// do episódio anterior é só DESEMPATE dentro do grupo que
/// empatou em todos os critérios (mesmo idioma, mesma
/// qualidade, mesmo sinal). Continuidade nunca fura a
/// hierarquia: bingeGroup em inglês não passa na frente de
/// fonte em português quando idioma é o primeiro critério
/// (relato do Leandro, 25/12/2026).
///
/// Desempate, do mais pro menos preferido:
/// 1. mesmo `bingeGroup` E mesma extensão da fonte anterior;
/// 2. mesmo `bingeGroup` em outra extensão;
/// 3. mesma extensão e mesma qualidade;
/// 4. mesma extensão e qualidade parecida (um degrau);
/// 5. ordem de chegada (hierarquia das extensões).
///
/// A referência é [previous] (fonte tocada) ou, sem ela,
/// [last] (última fonte guardada do título — ver
/// [LastSourceCache]).
List<StreamSource> rankNextEpisodeSources(
  List<StreamSource> ordered, {
  StreamSource? previous,
  LastSourceChoice? last,
  List<SourceCriterion> hierarchy = defaultSourceHierarchy,
  String? languagePrimary = 'pt',
  String? languageSecondary,
}) {
  // A referência é UMA fonte só: com [previous], [last] é
  // ignorado inteiro (misturar bingeGroup de um com extensão
  // do outro inventava uma fonte que nunca existiu).
  final addonId = previous?.addonId ?? last?.addonId;
  final bingeGroup = previous != null ? previous.bingeGroup : last?.bingeGroup;
  final quality = previous?.quality ?? last?.quality;
  int tier(StreamSource s) {
    final sameAddon = addonId != null && s.addonId == addonId;
    final sameGroup =
        bingeGroup != null &&
        bingeGroup.isNotEmpty &&
        s.bingeGroup == bingeGroup;
    if (sameGroup && sameAddon) return 0;
    if (sameGroup) return 1;
    if (sameAddon && quality != null) {
      final diff = (s.quality.rank - quality.rank).abs();
      if (diff == 0) return 2;
      if (diff == 1) return 3;
    }
    return 4;
  }

  final indexed = ordered.indexed.toList()
    ..sort((x, y) {
      final byHierarchy = compareSourcesByHierarchy(
        x.$2,
        y.$2,
        hierarchy: hierarchy,
        languagePrimary: languagePrimary,
        languageSecondary: languageSecondary,
      );
      if (byHierarchy != 0) return byHierarchy;
      final byTier = tier(x.$2).compareTo(tier(y.$2));
      return byTier != 0 ? byTier : x.$1.compareTo(y.$1);
    });
  return [for (final e in indexed) e.$2];
}

/// A fonte escolhida pro automático/próximo episódio: a
/// primeira de [rankNextEpisodeSources] — topo do grupo da
/// hierarquia, continuidade só desempatando. Null quando não
/// há fonte nenhuma.
StreamSource? pickNextEpisodeSource(
  List<StreamSource> ordered, {
  StreamSource? previous,
  LastSourceChoice? last,
  List<SourceCriterion> hierarchy = defaultSourceHierarchy,
  String? languagePrimary = 'pt',
  String? languageSecondary,
}) {
  if (ordered.isEmpty) return null;
  return rankNextEpisodeSources(
    ordered,
    previous: previous,
    last: last,
    hierarchy: hierarchy,
    languagePrimary: languagePrimary,
    languageSecondary: languageSecondary,
  ).first;
}

/// Retrato da última fonte tocada num título/episódio: o que
/// precisa pra (a) preferir a mesma fonte no próximo episódio
/// ([rankNextEpisodeSources]) e (b) reusar o último link no
/// mesmo episódio sem buscar de novo ([toSource]).
///
/// O endereço pode carregar token de curta duração: ele fica
/// só no aparelho (shared_preferences, como o token do
/// manifest da extensão) e nunca vai pra log. Antes de reusar
/// o link direto, confira [isFresh] e caia pra busca normal
/// se a reprodução falhar.
class LastSourceChoice {
  const LastSourceChoice({
    required this.addonId,
    required this.addonName,
    required this.quality,
    required this.savedAt,
    this.bingeGroup,
    this.name,
    this.title,
    this.url,
    this.infoHash,
    this.fileIdx,
    this.httpHeaders = const {},
    this.externalSubtitles = const [],
  });

  final String addonId;
  final String addonName;
  final String? bingeGroup;
  final SourceQuality quality;
  final String? name;
  final String? title;
  final String? url;
  final String? infoHash;
  final int? fileIdx;
  final Map<String, String> httpHeaders;
  final List<ExternalSubtitle> externalSubtitles;
  final DateTime savedAt;

  factory LastSourceChoice.fromSource(StreamSource source, {DateTime? now}) =>
      LastSourceChoice(
        addonId: source.addonId,
        addonName: source.addonName,
        bingeGroup: source.bingeGroup,
        quality: source.quality,
        name: source.name,
        title: source.title,
        url: source.url,
        infoHash: source.infoHash,
        fileIdx: source.fileIdx,
        httpHeaders: source.httpHeaders,
        externalSubtitles: source.externalSubtitles,
        savedAt: now ?? DateTime.now(),
      );

  bool get playable =>
      (url != null && url!.isNotEmpty) ||
      (infoHash != null && infoHash!.isNotEmpty);

  /// O link guardado ainda é recente o bastante pra tentar
  /// reusar direto? Quem chama escolhe o prazo.
  bool isFresh(Duration maxAge, {DateTime? now}) =>
      (now ?? DateTime.now()).difference(savedAt) <= maxAge;

  /// Esta fonte da lista é a última usada naquele episódio?
  /// Casa por extensão + endereço (sem query/token), ou
  /// torrent+arquivo, ou grupo de maratona+título — link
  /// assinado muda, a fonte continua a mesma.
  bool matches(StreamSource s) {
    if (s.addonId != addonId) return false;
    String clean(String? u) => (u ?? '').split('?').first;
    if (url != null && url!.isNotEmpty && clean(s.url) == clean(url)) {
      return true;
    }
    if (infoHash != null &&
        infoHash!.isNotEmpty &&
        s.infoHash == infoHash &&
        s.fileIdx == fileIdx) {
      return true;
    }
    return bingeGroup != null &&
        bingeGroup!.isNotEmpty &&
        s.bingeGroup == bingeGroup &&
        s.quality == quality;
  }

  /// A fonte de volta, pronta pra tocar (sem logo da extensão:
  /// quem mostra busca no manifest instalado pelo [addonId]).
  StreamSource toSource() => StreamSource(
    addonId: addonId,
    addonName: addonName,
    name: name,
    title: title,
    url: url,
    infoHash: infoHash,
    fileIdx: fileIdx,
    bingeGroup: bingeGroup,
    externalSubtitles: externalSubtitles,
    httpHeaders: httpHeaders,
  );

  Map<String, dynamic> toJson() => {
    'addonId': addonId,
    'addonName': addonName,
    'quality': quality.name,
    'savedAt': savedAt.millisecondsSinceEpoch,
    if (bingeGroup != null) 'bingeGroup': bingeGroup,
    if (name != null) 'name': name,
    if (title != null) 'title': title,
    if (url != null) 'url': url,
    if (infoHash != null) 'infoHash': infoHash,
    if (fileIdx != null) 'fileIdx': fileIdx,
    if (httpHeaders.isNotEmpty) 'httpHeaders': httpHeaders,
    if (externalSubtitles.isNotEmpty)
      'externalSubtitles': externalSubtitles.map((s) => s.toJson()).toList(),
  };

  /// Null quando o registro está corrompido/sem extensão —
  /// cache ruim nunca derruba o app.
  static LastSourceChoice? fromJson(Object? j) {
    if (j is! Map) return null;
    final m = j.cast<String, dynamic>();
    String? str(Object? v) {
      if (v is! String && v is! num) return null;
      final t = '$v'.trim();
      return t.isEmpty ? null : t;
    }

    final addonId = str(m['addonId']);
    if (addonId == null) return null;
    final rawHeaders = m['httpHeaders'];
    final rawSubs = m['externalSubtitles'];
    final savedMs = m['savedAt'];
    return LastSourceChoice(
      addonId: addonId,
      addonName: str(m['addonName']) ?? addonId,
      bingeGroup: str(m['bingeGroup']),
      quality: SourceQuality.values.firstWhere(
        (q) => q.name == m['quality'],
        orElse: () => SourceQuality.unknown,
      ),
      name: str(m['name']),
      title: str(m['title']),
      url: str(m['url']),
      infoHash: str(m['infoHash']),
      fileIdx: m['fileIdx'] is num
          ? (m['fileIdx'] as num).toInt()
          : int.tryParse('${m['fileIdx'] ?? ''}'),
      httpHeaders: rawHeaders is Map
          ? {
              for (final e in rawHeaders.entries)
                if (str(e.value) != null) '${e.key}': str(e.value)!,
            }
          : const {},
      externalSubtitles: rawSubs is List
          ? [for (final e in rawSubs) ?ExternalSubtitle.fromJson(e)]
          : const [],
      savedAt: savedMs is num
          ? DateTime.fromMillisecondsSinceEpoch(savedMs.toInt())
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Chave estável do título pro [LastSourceCache]: o ID mais
/// forte que o item tiver; sem ID nenhum, título+ano
/// normalizados (melhor que nada, pode colidir em remake).
String lastSourceTitleKey(MediaItem item) {
  if (item.simklId != null) return 'simkl:${item.simklId}';
  if (item.imdbId != null) return 'imdb:${item.imdbId}';
  if (item.kitsuId != null) return 'kitsu:${item.kitsuId}';
  if (item.malId != null) return 'mal:${item.malId}';
  if (item.sourceId != null) {
    return 'ext:${item.sourceType ?? ''}:${item.sourceId}';
  }
  final title = item.title.trim().toLowerCase();
  return 'titulo:$title:${item.year ?? ''}';
}

/// Última fonte por título/episódio, em memória +
/// shared_preferences (`last_source_v1`). Por título guarda a
/// escolha mais recente (referência pro próximo episódio) e
/// as últimas por episódio (reusar o link do mesmo episódio).
/// Teto de títulos/episódios pra não crescer sem fim na TV.
class LastSourceCache {
  LastSourceCache({this.maxTitles = 60, this.maxEpisodesPerTitle = 20});

  final int maxTitles;
  final int maxEpisodesPerTitle;

  /// titleKey -> (latest, episódios por episodeKey)
  final Map<
    String,
    ({LastSourceChoice latest, Map<String, LastSourceChoice> episodes})
  >
  _byTitle = {};
  Future<void>? _loading;

  int get length => _byTitle.length;

  Future<void> load({bool force = false}) {
    // Uma leitura só, mesmo com chamadas ao mesmo tempo:
    // lembrar durante o load não pode ser apagado por ele.
    if (_loading != null && !force) return _loading!;
    return _loading = _load();
  }

  Future<void> _load() async {
    _byTitle.clear();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('last_source_v1');
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        final latest = LastSourceChoice.fromJson(value['latest']);
        if (latest == null) continue;
        final episodes = <String, LastSourceChoice>{};
        final rawEpisodes = value['episodes'];
        if (rawEpisodes is Map) {
          for (final ep in rawEpisodes.entries) {
            final choice = LastSourceChoice.fromJson(ep.value);
            if (choice != null) episodes['${ep.key}'] = choice;
          }
        }
        _byTitle['${entry.key}'] = (latest: latest, episodes: episodes);
      }
      _prune();
    } catch (_) {
      // Cache corrompido não pode derrubar o app.
      _byTitle.clear();
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'last_source_v1',
      jsonEncode({
        for (final e in _byTitle.entries)
          e.key: {
            'latest': e.value.latest.toJson(),
            if (e.value.episodes.isNotEmpty)
              'episodes': {
                for (final ep in e.value.episodes.entries)
                  ep.key: ep.value.toJson(),
              },
          },
      }),
    );
  }

  void _prune() {
    for (final entry in _byTitle.values) {
      final episodes = entry.episodes;
      if (episodes.length > maxEpisodesPerTitle) {
        final oldestFirst = episodes.entries.toList()
          ..sort((a, b) => a.value.savedAt.compareTo(b.value.savedAt));
        for (final e in oldestFirst.take(
          episodes.length - maxEpisodesPerTitle,
        )) {
          episodes.remove(e.key);
        }
      }
    }
    if (_byTitle.length > maxTitles) {
      final oldestFirst = _byTitle.entries.toList()
        ..sort(
          (a, b) => a.value.latest.savedAt.compareTo(b.value.latest.savedAt),
        );
      for (final e in oldestFirst.take(_byTitle.length - maxTitles)) {
        _byTitle.remove(e.key);
      }
    }
  }

  /// Escolha guardada: a do episódio exato quando houver
  /// (reusar link), senão a mais recente do título
  /// (referência pro próximo episódio). Null = nunca tocou.
  /// Chame [load] antes (ou use [lookupFor] após o load do app).
  LastSourceChoice? lookup(String titleKey, {String? episodeKey}) {
    final entry = _byTitle[titleKey];
    if (entry == null) return null;
    if (episodeKey != null) {
      final exact = entry.episodes[episodeKey];
      if (exact != null) return exact;
    }
    return entry.latest;
  }

  LastSourceChoice? lookupFor(MediaItem item, {EpisodeItem? episode}) =>
      lookup(lastSourceTitleKey(item), episodeKey: episode?.key);

  /// Só o episódio exato (sem cair pra mais recente do título):
  /// reusar link direto exige isto — lookupFor devolve a do
  /// episódio anterior como referência e reusá-la tocava o
  /// vídeo velho com título novo (bug 20/12/2026).
  LastSourceChoice? lookupExact(MediaItem item, {EpisodeItem? episode}) {
    final entry = _byTitle[lastSourceTitleKey(item)];
    if (entry == null) return null;
    if (episode == null) return entry.latest;
    return entry.episodes[episode.key];
  }

  /// Guarda a fonte tocada como última do título (e do
  /// episódio, quando houver). Devolve o retrato guardado.
  Future<LastSourceChoice> remember(
    String titleKey,
    StreamSource source, {
    String? episodeKey,
    DateTime? now,
  }) async {
    await load();
    final choice = LastSourceChoice.fromSource(source, now: now);
    final episodes = _byTitle[titleKey]?.episodes ?? {};
    if (episodeKey != null) episodes[episodeKey] = choice;
    _byTitle[titleKey] = (latest: choice, episodes: episodes);
    _prune();
    await _save();
    return choice;
  }

  Future<LastSourceChoice> rememberFor(
    MediaItem item,
    StreamSource source, {
    EpisodeItem? episode,
    DateTime? now,
  }) => remember(
    lastSourceTitleKey(item),
    source,
    episodeKey: episode?.key,
    now: now,
  );

  Future<void> forget(String titleKey) async {
    await load();
    if (_byTitle.remove(titleKey) != null) await _save();
  }

  Future<void> clear() async {
    _loading = Future.value();
    _byTitle.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('last_source_v1');
  }
}

/// Identificação do arquivo que está tocando, pros extras do
/// recurso `subtitles` (videoHash/videoSize/filename). Só vai
/// o que é real: filename do behaviorHints ou nome de arquivo
/// de vídeo no fim da URL — nunca título/qualidade inventados,
/// que casariam a legenda errada.
Map<String, String> subtitleFileExtras(StreamSource? source) {
  if (source == null) return const {};
  final extras = <String, String>{};
  final hash = source.videoHash?.trim().toLowerCase();
  if (hash != null && RegExp(r'^[0-9a-f]{8,64}$').hasMatch(hash)) {
    extras['videoHash'] = hash;
  }
  final size = source.videoSizeBytes;
  if (size != null && size > 0) extras['videoSize'] = '$size';
  final filename = realVideoFilename(source);
  if (filename != null) extras['filename'] = filename;
  return extras;
}

/// Nome real do arquivo de vídeo da fonte, quando conhecido.
String? realVideoFilename(StreamSource source) {
  bool looksLikeVideo(String name) => RegExp(
    r'\.(mkv|mp4|m4v|avi|mov|webm|wmv|ts|m2ts|mpg|mpeg|flv|ogv)$',
    caseSensitive: false,
  ).hasMatch(name.trim());
  final hinted = source.filename?.trim();
  if (hinted != null && hinted.isNotEmpty && hinted.length <= 300) {
    final base = hinted.split(RegExp(r'[/\\]')).last.trim();
    if (base.isNotEmpty) return base;
  }
  final uri = Uri.tryParse(source.url ?? '');
  if (uri != null && uri.pathSegments.isNotEmpty) {
    final base = Uri.decodeComponent(uri.pathSegments.last).trim();
    if (base.length <= 300 && looksLikeVideo(base)) return base;
  }
  return null;
}

/// Cliente do protocolo Stremio. [client] injetável p/ teste com mock.
class StremioClient {
  StremioClient([this._injectedClient]);
  final http.Client? _injectedClient;

  static const _timeout = Duration(seconds: 12);

  /// Teto de bytes de uma resposta de extensão: manifest/stream
  /// legítimo é bem menor que isso; acima é extensão quebrada
  /// ou hostil tentando encher a memória da TV fraca.
  static const maxResponseBytes = 5 * 1024 * 1024;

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
    // Link de configuração colado de volta (.../configure ou
    // .../configure/): a instalação mora no manifest irmão,
    // com a mesma query (token da configuração) — reconhecer
    // a mesma extensão e perguntar se atualiza.
    if (path.endsWith('/configure') || path.endsWith('/configure/')) {
      path = path.substring(0, path.lastIndexOf('/configure') + 1);
    }
    if (!path.endsWith('manifest.json')) {
      if (!path.endsWith('/')) path = '$path/';
      path = '${path}manifest.json';
    }
    // Query preservada: extensão configurada guarda token nela
    // (manifest.json?token=...) e apagar quebrava a instalação.
    // Fragmento fora (replace(fragment: null) manteria).
    return Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
      query: uri.query.isEmpty ? null : uri.query,
    ).toString();
  }

  /// GET com teto de bytes, lendo em fluxo e abortando ao
  /// passar do teto (não espera baixar tudo pra descobrir).
  /// Erro nunca carrega a URL inteira: query pode ter token.
  Future<List<int>> getBytesCapped(String url, {Duration? timeout}) =>
      _getBytesCapped(url).timeout(timeout ?? _timeout);

  Future<List<int>> _getBytesCapped(String url) async {
    final uri = Uri.parse(url);
    final request = http.Request('GET', uri)
      ..headers['User-Agent'] = appUserAgent;
    // Cliente nasce por requisição (e fecha no fim): o
    // global criado na abertura guardava o HttpClient da
    // época e ignorava override posterior.
    final client = _injectedClient ?? http.Client();
    try {
      final res = await client.send(request);
      if (res.statusCode != 200) {
        throw Exception('Extensão respondeu ${res.statusCode} (${uri.host}).');
      }
      if (res.contentLength != null && res.contentLength! > maxResponseBytes) {
        throw const FormatException('Resposta da extensão grande demais.');
      }
      final bytes = <int>[];
      await for (final chunk in res.stream) {
        bytes.addAll(chunk);
        if (bytes.length > maxResponseBytes) {
          throw const FormatException('Resposta da extensão grande demais.');
        }
      }
      return bytes;
    } finally {
      if (_injectedClient == null) client.close();
    }
  }

  Future<Map<String, dynamic>> _getJson(String url, {Duration? timeout}) async {
    final body = jsonDecode(
      utf8.decode(await getBytesCapped(url, timeout: timeout)),
    );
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
      '${addon.baseUrl}catalog/$type/$id$extraPart.json${addon.querySuffix}',
    );
    final metas = j['metas'];
    if (metas is! List) return const [];
    return metas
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
      '${addon.baseUrl}meta/$type/${Uri.encodeComponent(id)}.json'
      '${addon.querySuffix}',
    );
    final meta = j['meta'];
    return meta is Map ? meta.cast<String, dynamic>() : null;
  }

  Future<List<StreamSource>> streams(
    InstalledAddon addon,
    String type,
    String id, {
    Duration? timeout,
  }) async {
    final j = await _getJson(
      '${addon.baseUrl}stream/$type/${Uri.encodeComponent(id)}.json'
      '${addon.querySuffix}',
      timeout: timeout,
    );
    final raw = j['streams'];
    if (raw is! List) return const [];
    final out = <StreamSource>[];
    for (final e in raw) {
      // Item ruim é pulado sozinho: uma fonte malformada não
      // derruba as outras nem a extensão inteira.
      if (e is! Map) continue;
      try {
        final source = StreamSource.fromJson(
          e.cast<String, dynamic>(),
          addonId: addon.manifest.id,
          addonName: addon.manifest.name,
          addonLogo: addon.manifest.logo,
        );
        if (source.playable) out.add(source);
        // Teto de fontes retidas por extensão: lista legítima
        // fica bem abaixo; acima é resposta quebrada enchendo
        // a RAM da TV fraca. Fontes manuais seguem fartas.
        if (out.length >= 200) break;
      } catch (_) {
        continue;
      }
    }
    return out;
  }

  /// Teto de legendas aceitas de uma extensão: lista legítima
  /// (todos os idiomas) fica bem abaixo; acima é resposta
  /// quebrada enchendo a memória da TV fraca.
  static const maxSubtitlesPerAddon = 1000;

  /// subtitles/{type}/{id}.json — id pode trazer
  /// `:temporada:episódio` (vai codificado no caminho, como em
  /// stream/meta). Mesmo teto de bytes/timeout dos streams,
  /// via [_getJson]. Item ruim é pulado sozinho.
  Future<List<ExternalSubtitle>> subtitles(
    InstalledAddon addon,
    String type,
    String id, {
    StreamSource? source,
  }) async {
    final extras = subtitleFileExtras(source);
    final extraPart = extras.isEmpty
        ? ''
        : '/${extras.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';
    final j = await _getJson(
      '${addon.baseUrl}subtitles/$type/${Uri.encodeComponent(id)}'
      '$extraPart.json${addon.querySuffix}',
    );
    final raw = j['subtitles'];
    if (raw is! List) return const [];
    final out = <ExternalSubtitle>[];
    for (final e in raw) {
      final sub = ExternalSubtitle.fromJson(
        e,
        addonId: addon.manifest.id,
        addonName: addon.manifest.name,
      );
      if (sub != null) out.add(sub);
      if (out.length >= maxSubtitlesPerAddon) break;
    }
    return out;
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
  if (episode?.sourceId != null) add(episode!.sourceId);
  if (episode == null && item.sourceId != null) add(item.sourceId);
  final imdb = item.imdbId;
  if (episode == null || stremioType(item) == 'movie') {
    add(imdb);
    if (item.kitsuId != null) add('kitsu:${item.kitsuId}');
    // Anime só AniList (sem imdb/kitsu): extensão que declara
    // prefixo anilist/anidb é perguntada direto pelo id dela.
    if (item.ids['anilist'] != null) add('anilist:${item.ids['anilist']}');
    if (item.anidbId != null) add('anidb:${item.anidbId}');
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
    if (item.ids['anilist'] != null) {
      add('anilist:${item.ids['anilist']}:${episode.number}');
    }
    if (item.anidbId != null) add('anidb:${item.anidbId}:${episode.number}');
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

/// Anime que só existe na AniList (sem imdb/kitsu e sem id de
/// extensão): nenhuma extensão comum sabe pedir fonte por
/// ele — a ponte é procurar o título nos catálogos das
/// extensões instaladas e casar título+ano pra descobrir o
/// id que elas entendem (Leandro, 01/01/2027).
bool needsExtensionBridge(MediaItem item) =>
    item.endpointType == 'anime' &&
    (item.imdbId ?? '').isEmpty &&
    (item.kitsuId ?? '').isEmpty &&
    (item.sourceId ?? '').isEmpty;

/// Título normalizado pra casar AniList × catálogo de
/// extensão: minúsculo, sem acento/pontuação e sem o ano ou
/// "(TV)" que catálogo costuma pendurar no nome.
String normalizeBridgeTitle(String value) {
  const accents = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };
  var out = value.toLowerCase().trim();
  out = out.replaceAll(RegExp(r'\(\s*(19|20)\d{2}\s*\)$'), '');
  out = out.replaceAll(RegExp(r'\(\s*tv\s*\)$'), '');
  final buffer = StringBuffer();
  for (final ch in out.split('')) {
    final plain = accents[ch] ?? ch;
    buffer.write(RegExp(r'[a-z0-9]').hasMatch(plain) ? plain : ' ');
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Variantes de título do item pra ponte (romaji, inglês e
/// sinônimos da AniList), sem repetir normalizado.
List<String> bridgeTitleVariants(MediaItem item) {
  final seen = <String>{};
  final out = <String>[];
  for (final title in [
    item.title,
    item.enTitle,
    for (final alt in item.altTitles) alt.name,
  ]) {
    final t = title?.trim() ?? '';
    if (t.isEmpty) continue;
    if (seen.add(normalizeBridgeTitle(t))) out.add(t);
  }
  return out;
}

/// Nota do casamento item × candidato do catálogo, ou null
/// se não casa: título normalizado IGUAL a alguma variante
/// (contém/parecido não basta — fonte do título errado é
/// pior que nenhuma) e ano compatível quando os dois lados
/// conhecem (diferença de 1 ano é fuso/estreia; mais que
/// isso é outra obra/temporada). Filme não casa com série
/// nem série com filme.
int? extensionBridgeScore(MediaItem item, MediaItem candidate) {
  if ((candidate.sourceId ?? '').isEmpty || candidate.isLive) return null;
  final itemIsMovie = stremioType(item) == 'movie';
  final candidateIsMovie =
      candidate.sourceType == 'movie' || candidate.endpointType == 'movies';
  if (itemIsMovie != candidateIsMovie) return null;
  final candidateTitle = normalizeBridgeTitle(candidate.title);
  if (candidateTitle.isEmpty) return null;
  final exact = bridgeTitleVariants(item)
      .any((t) => normalizeBridgeTitle(t) == candidateTitle);
  if (!exact) return null;
  var score = 100;
  if (item.year != null && candidate.year != null) {
    final diff = (item.year! - candidate.year!).abs();
    if (diff > 1) return null;
    score += diff == 0 ? 20 : 10;
  }
  // Id conhecido descoberto na ponte vale pra outras
  // extensões também, não só pra dona do catálogo.
  if ((candidate.imdbId ?? '').isNotEmpty ||
      (candidate.kitsuId ?? '').isNotEmpty) {
    score += 5;
  }
  return score;
}

/// Melhor candidato da ponte numa lista, ou null sem casamento.
MediaItem? bestExtensionBridgeMatch(
  MediaItem item,
  Iterable<MediaItem> candidates,
) {
  MediaItem? best;
  var bestScore = -1;
  for (final candidate in candidates) {
    final score = extensionBridgeScore(item, candidate);
    if (score != null && score > bestScore) {
      best = candidate;
      bestScore = score;
    }
  }
  return best;
}

/// IDs de stream a partir do item casado na ponte: o id do
/// catálogo (com episódio, no formato do prefixo) e os ids
/// conhecidos que ele declarou (imdb/kitsu/mal/anilist).
List<String> bridgeStreamIds(
  MediaItem item,
  MediaItem matched, [
  EpisodeItem? episode,
]) {
  final ids = <String>[];
  void add(String? id) {
    if (id != null && id.isNotEmpty && !ids.contains(id)) ids.add(id);
  }

  final sourceId = matched.sourceId;
  if (episode == null || stremioType(item) == 'movie') {
    add(sourceId);
  } else if (sourceId != null && sourceId.isNotEmpty) {
    if (sourceId.startsWith('tt')) {
      if (episode.tvdbSeason != null) {
        add(
          '$sourceId:${episode.tvdbSeason}:${episode.tvdbEpisode ?? episode.number}',
        );
      }
      add('$sourceId:1:${episode.number}');
    } else {
      add('$sourceId:${episode.number}');
    }
  }
  // Ids declarados pelo casado entram no formato corrido de
  // anime, reusando a mesma ordem dos candidatos diretos.
  final declared = MediaItem(
    title: matched.title,
    year: matched.year,
    endpointType: 'anime',
    animeType: item.animeType,
    ids: {...item.ids, ...matched.ids},
  );
  for (final id in streamIdCandidates(declared, episode)) {
    add(id);
  }
  return ids;
}

/// Candidatos (tipo, id) pra pedir o meta completo (episódios)
/// às extensões quando o Simkl devolve lista vazia. Anime é o
/// caso que quebrava: a reserva só tentava `series` + `mal:`,
/// mas extensão de anime costuma declarar tipo `anime` e
/// prefixo kitsu/anilist/anidb — nunca era perguntada do jeito
/// que ela entende (Muchuu no Tou, 22/12/2026). Quem chama
/// filtra por `manifest.supports('meta', tipo, id)`.
List<(String, String)> metaIdCandidates(MediaItem item) {
  final types = <String>[];
  void addType(String? t) {
    if (t != null && t.isNotEmpty && !types.contains(t)) types.add(t);
  }

  addType(item.sourceType);
  if (item.endpointType == 'anime') addType('anime');
  addType(stremioType(item));
  addType('series');

  final ids = <String>[];
  void addId(String? id) {
    if (id != null && id.isNotEmpty && !ids.contains(id)) ids.add(id);
  }

  addId(item.sourceId);
  addId(item.imdbId);
  if (item.kitsuId != null) addId('kitsu:${item.kitsuId}');
  if (item.malId != null) addId('mal:${item.malId}');
  final anilistId = item.ids['anilist'];
  if (anilistId != null) addId('anilist:$anilistId');
  if (item.anidbId != null) addId('anidb:${item.anidbId}');

  return [
    for (final id in ids)
      for (final type in types) (type, id),
  ];
}

/// Como perguntar às extensões: simultânea com concorrência
/// limitada (padrão; teto nas configurações, baixado pelo
/// aparelho/RAM) ou uma por vez. Simultânea nunca é todas
/// de uma vez. Nos dois modos cada resposta aparece assim
/// que chega, e a ORDENAÇÃO final é sempre a hierarquia
/// configurada — chegar antes não fura grupo nenhum.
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
    this.addonIndex = 0,
  });
  final InstalledAddon addon;
  final List<StreamSource> sources;
  final int done;
  final int total;
  final String? error;

  /// Posição na hierarquia das extensões: empate de fonte
  /// desempata por ela, não por quem respondeu primeiro.
  final int addonIndex;
}

/// Resultado da busca de fontes num título/episódio.
class SourcesResult {
  const SourcesResult({required this.sources, required this.errors});
  final List<StreamSource> sources;

  /// Erro por extensão (nome -> mensagem), pra mostrar sem esconder.
  final Map<String, String> errors;
}

/// Resultado da busca de legendas nas extensões.
class SubtitlesResult {
  const SubtitlesResult({required this.subtitles, required this.errors});
  final List<ExternalSubtitle> subtitles;

  /// Erro por extensão (nome -> mensagem): a falha de uma não
  /// esconde as legendas das outras.
  final Map<String, String> errors;
}

/// Um grupo da busca nos catálogos das extensões: os itens de
/// UM catálogo de UMA extensão (a tela mostra agrupado assim).
class AddonCatalogSearchGroup {
  const AddonCatalogSearchGroup({
    required this.addon,
    required this.catalog,
    required this.items,
  });
  final InstalledAddon addon;
  final AddonCatalog catalog;
  final List<MediaItem> items;

  String get addonName => addon.manifest.name;

  /// Rótulo do grupo: "Extensão · Catálogo".
  String get title => '${addon.manifest.name} · ${catalog.name ?? catalog.id}';
}

/// Resultado da busca nos catálogos das extensões.
class AddonCatalogSearchResult {
  const AddonCatalogSearchResult({required this.groups, required this.errors});

  /// Só grupos com item, na hierarquia das extensões.
  final List<AddonCatalogSearchGroup> groups;

  /// Erro por catálogo ("Extensão · Catálogo" -> mensagem):
  /// catálogo fora do ar não derruba a busca inteira.
  final Map<String, String> errors;

  bool get isEmpty => groups.isEmpty;
}

/// Roda [tasks] com no máximo [limit] ao mesmo tempo (TV fraca:
/// perguntar a 20 extensões de uma vez entope rede/memória),
/// devolvendo na ordem das tarefas, não na de chegada.
Future<List<T>> runLimitedTasks<T>(
  List<Future<T> Function()> tasks, {
  int limit = 4,
}) async {
  final results = List<T?>.filled(tasks.length, null);
  var next = 0;
  Future<void> worker() async {
    while (next < tasks.length) {
      final i = next++;
      results[i] = await tasks[i]();
    }
  }

  final capped = limit.clamp(1, 8);
  final workers = capped < tasks.length ? capped : tasks.length;
  await Future.wait([for (var i = 0; i < workers; i++) worker()]);
  return [for (final r in results) r as T];
}

/// Extensões instaladas, guardadas neste aparelho (global, não por
/// perfil: quem administra instala uma vez pra família toda).
/// Alvo de pergunta de fontes: uma extensão e os pares
/// (tipo, id) a tentar nela, em ordem.
class _BridgeTarget {
  _BridgeTarget(this.addon, this.pairs);
  final InstalledAddon addon;
  final List<(String, String)> pairs;
}

class AddonStore extends ChangeNotifier {
  AddonStore([StremioClient? client]) : client = client ?? StremioClient();
  final StremioClient client;
  final List<InstalledAddon> addons = [];
  final List<AddonRepository> repositories = [];

  /// Perfil ativo: manda no que é visível/usável aqui.
  String? activeProfileId;

  void setActiveProfile(String? id) {
    if (activeProfileId == id) return;
    activeProfileId = id;
    notifyListeners();
  }

  /// Extensões visíveis neste perfil (compartilhadas + minhas).
  List<InstalledAddon> get visible =>
      addons.where((a) => a.visibleFor(activeProfileId)).toList();

  List<InstalledAddon> get enabled => visible.where((a) => a.enabled).toList();

  /// Canais dos catálogos live/TV das extensões ligadas:
  /// (extensão, catálogo, item). Erro numa extensão não derruba
  /// as outras; teto por catálogo pra TV fraca.
  Future<List<({InstalledAddon addon, AddonCatalog catalog, MediaItem item})>>
  liveCatalogItems() async {
    final out =
        <({InstalledAddon addon, AddonCatalog catalog, MediaItem item})>[];
    for (final addon in enabled) {
      for (final catalog in addon.manifest.catalogs.where(isLiveCatalog)) {
        try {
          final metas = await client.catalog(addon, catalog.type, catalog.id);
          for (final meta in metas.take(300)) {
            final item = mediaItemFromMeta(meta, sports: true);
            if (item.sourceId != null && item.sourceId!.isNotEmpty) {
              out.add((addon: addon, catalog: catalog, item: item));
            }
          }
        } catch (_) {}
      }
    }
    return out;
  }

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
    final repo = parseRepository(
      url,
      utf8.decode(await client.getBytesCapped(url)),
    );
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
      final old = addons[existing];
      final addon = InstalledAddon(
        manifestUrl: url,
        manifest: manifest,
        ownerProfileId: old.ownerProfileId ?? activeProfileId,
        shared: old.shared,
        hiddenForProfiles: {...old.hiddenForProfiles}..remove(activeProfileId),
      )..enabled = old.enabled;
      addons[existing] = addon;
      await _save();
      return (addon: addon, updated: true);
    }
    final addon = InstalledAddon(
      manifestUrl: url,
      manifest: manifest,
      ownerProfileId: activeProfileId,
    );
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

  /// Remover: dono apaga de verdade; quem só recebeu
  /// compartilhada apaga só pra si (nunca pro dono).
  Future<void> remove(InstalledAddon addon) async {
    if (addon.ownedBy(activeProfileId)) {
      addons.remove(addon);
    } else if (activeProfileId != null) {
      addon.hiddenForProfiles.add(activeProfileId!);
    }
    await _save();
  }

  Future<void> setShared(InstalledAddon addon, bool value) async {
    addon.shared = value;
    if (value) addon.hiddenForProfiles.clear();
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
  /// Sequencial: uma por vez, na ordem da hierarquia das
  /// extensões. Simultânea: no máximo [concurrency] perguntas
  /// em voo (lote pequeno em aparelho fraco, teto maior em
  /// aparelho forte — quem chama passa o teto efetivo das
  /// configurações/RAM); vaga que libera chama a próxima da
  /// fila, na ordem da hierarquia.
  /// Ponte título+ano já resolvida nesta sessão (item ->
  /// alvos), pra não repagar busca de catálogo a cada
  /// abertura de Fontes do mesmo anime só-AniList. A chave
  /// inclui as extensões ligadas: instalou/desligou, refaz.
  final Map<String, List<_BridgeTarget>> _bridgeCache = {};

  /// Alvos da ponte: procura título (+ variantes) nos
  /// catálogos pesquisáveis das extensões ligadas, casa
  /// título+ano e monta (extensão, pares tipo/id) — a dona
  /// do catálogo pelo id dela e as outras pelos ids
  /// conhecidos descobertos (imdb/kitsu/...). Sem casamento,
  /// lista vazia honesta.
  Future<List<_BridgeTarget>> _extensionBridgeTargets(
    MediaItem item,
    EpisodeItem? episode,
    Duration? Function() remaining,
  ) async {
    // Episódio entra na chave: os pares guardados já levam o
    // número dele no id — cache sem episódio servia a fonte
    // do episódio anterior na abertura seguinte.
    final cacheKey =
        '${item.ids['anilist'] ?? item.title}|${item.year}|'
        '${episode?.season}:${episode?.number}:'
        '${episode?.tvdbSeason}:${episode?.tvdbEpisode}|'
        '${enabled.map((a) => a.manifest.id).join(',')}';
    final cached = _bridgeCache[cacheKey];
    if (cached != null) return cached;
    final byAddon = <String, _BridgeTarget>{};
    void addTarget(InstalledAddon addon, List<(String, String)> pairs) {
      if (pairs.isEmpty) return;
      final existing = byAddon[addon.manifest.id];
      if (existing == null) {
        byAddon[addon.manifest.id] = _BridgeTarget(addon, [...pairs]);
      } else {
        for (final pair in pairs) {
          if (!existing.pairs.contains(pair)) existing.pairs.add(pair);
        }
      }
    }

    // Título principal primeiro; variante só se ele não casar
    // em nenhuma extensão (catálogo costuma indexar romaji ou
    // inglês, nem sempre os dois).
    var hadCatalogError = false;
    for (final term in bridgeTitleVariants(item).take(3)) {
      if (remaining() == Duration.zero) break;
      final result = await searchCatalogs(term, limitPerCatalog: 30);
      if (result.errors.isNotEmpty) hadCatalogError = true;
      for (final group in result.groups) {
        final addon = group.addon;
        final matched = bestExtensionBridgeMatch(item, group.items);
        if (matched == null) continue;
        final ids = bridgeStreamIds(item, matched, episode);
        final matchedType = matched.sourceType ?? stremioType(item);
        // Dona do catálogo: pergunta pelo id dela mesmo se o
        // manifesto não declarar o prefixo (catálogo dela,
        // id dela); as outras só pelo que declaram suportar.
        addTarget(addon, [
          for (final id in ids)
            if (id.startsWith('${matched.sourceId}') ||
                addon.manifest.supports('stream', matchedType, id))
              (matchedType, id),
        ]);
        for (final other in enabled) {
          if (other.manifest.id == addon.manifest.id) continue;
          addTarget(other, [
            for (final id in ids)
              for (final type in const ['series', 'anime', 'movie'])
                if (other.manifest.supports('stream', type, id)) (type, id),
          ]);
        }
      }
      if (byAddon.isNotEmpty) break;
    }
    // Hierarquia das extensões manda na ordem dos alvos.
    final targets = [for (final addon in enabled) ?byAddon[addon.manifest.id]];
    // Vazio com erro de catálogo não cacheia: falha de rede
    // passageira não pode fechar a ponte pela sessão inteira.
    if (targets.isNotEmpty || !hadCatalogError) {
      _bridgeCache[cacheKey] = targets;
    }
    return targets;
  }

  Stream<SourceBatch> fetchSourcesStream(
    MediaItem item, [
    EpisodeItem? episode,
    SourceSearchMode mode = SourceSearchMode.simultaneous,
    int concurrency = 4,
    Duration? deadline,
  ]) async* {
    // Anime também é perguntado como tipo `anime`: extensão
    // de anime declara esse tipo, não `series` — só com
    // series ela nunca era perguntada.
    final types = {
      stremioType(item),
      if (item.endpointType == 'anime') ...['anime', 'series'],
    }.toList();
    final candidates = streamIdCandidates(item, episode);
    List<(String, String)> pairsFor(InstalledAddon addon) {
      final pairs = <(String, String)>[];
      for (final id in candidates) {
        for (final type in types) {
          if (addon.manifest.supports('stream', type, id)) {
            pairs.add((type, id));
            break; // um tipo por id nesta extensão
          }
        }
      }
      return pairs;
    }

    final targets = [
      for (final addon in enabled)
        if (pairsFor(addon).isNotEmpty) _BridgeTarget(addon, pairsFor(addon)),
    ];
    var done = 0;
    final startedAt = DateTime.now();
    Duration? remaining() {
      if (deadline == null) return null;
      final left = deadline - DateTime.now().difference(startedAt);
      return left <= Duration.zero ? Duration.zero : left;
    }

    Future<SourceBatch> ask(
      _BridgeTarget target,
      int addonIndex,
      int total,
    ) async {
      Object? lastError;
      final collected = <StreamSource>[];
      for (final (type, id) in target.pairs) {
        final left = remaining();
        if (left == Duration.zero) break;
        try {
          final found = await client.streams(
            target.addon,
            type,
            id,
            timeout: left == null || left > const Duration(seconds: 12)
                ? const Duration(seconds: 12)
                : left,
          );
          collected.addAll(found);
          // Primeiro ID com qualquer coisa não vence mais:
          // lote só P2P/morto/incompatível continua pro
          // próximo candidato (kitsu -> imdb etc.) até achar
          // HTTP tocável pro automático.
          if (found.any((s) => s.automaticPlayable && !isSourceDead(s))) {
            break;
          }
        } catch (e) {
          lastError = e;
        }
      }
      return SourceBatch(
        addon: target.addon,
        sources: collected,
        done: ++done,
        total: total,
        error: collected.isEmpty ? lastError?.toString() : null,
        addonIndex: addonIndex,
      );
    }

    final limit = mode == SourceSearchMode.sequential
        ? 1
        : concurrency.clamp(1, 8);
    Stream<SourceBatch> runTargets(List<_BridgeTarget> list, int total) async* {
      var next = 0;
      final pending = <Future<SourceBatch>>[];
      void fill() {
        while (pending.length < limit && next < list.length) {
          if (remaining() == Duration.zero) return;
          final index = next++;
          pending.add(
            ask(
              list[index],
              enabled.indexWhere(
                (a) => a.manifest.id == list[index].addon.manifest.id,
              ),
              total,
            ),
          );
        }
      }

      fill();
      while (pending.isNotEmpty) {
        final left = remaining();
        if (left == Duration.zero) break;
        final batchFuture = Future.any(
          pending.map((f) => f.then((b) => (future: f, batch: b))),
        );
        final batch = left == null
            ? await batchFuture
            : await batchFuture
                  .timeout(
                    left,
                    onTimeout: () => throw TimeoutException('prazo da busca'),
                  )
                  .catchError((Object e) {
                    if (e is TimeoutException) {
                      return (
                        future: pending.first,
                        batch: SourceBatch(
                          addon: list.first.addon,
                          sources: const [],
                          done: done,
                          total: total,
                          error: 'prazo da busca de fontes',
                        ),
                      );
                    }
                    throw e;
                  });
        if (batch.batch.error == 'prazo da busca de fontes') break;
        pending.remove(batch.future);
        fill();
        yield batch.batch;
      }
    }

    var foundPlayable = false;
    await for (final batch in runTargets(targets, targets.length)) {
      if (batch.sources.any((s) => s.automaticPlayable)) {
        foundPlayable = true;
      }
      yield batch;
    }
    // Anime só AniList sem imdb/kitsu e o caminho direto
    // (mal/anilist) não rendeu fonte tocável: ponte
    // título+ano nos catálogos das extensões. Pares já
    // perguntados não repetem.
    if (needsExtensionBridge(item) &&
        !foundPlayable &&
        remaining() != Duration.zero) {
      final asked = {
        for (final t in targets)
          for (final pair in t.pairs) '${t.addon.manifest.id}|$pair',
      };
      final bridge = [
        for (final t in await _extensionBridgeTargets(item, episode, remaining))
          _BridgeTarget(t.addon, [
            for (final pair in t.pairs)
              if (!asked.contains('${t.addon.manifest.id}|$pair')) pair,
          ]),
      ].where((t) => t.pairs.isNotEmpty).toList();
      yield* runTargets(bridge, targets.length + bridge.length);
    }
  }

  /// Versão coletada (Assistir automático): espera todas, mas as
  /// fontes voltam ordenadas pela hierarquia das extensões.
  Future<SourcesResult> fetchSources(
    MediaItem item, [
    EpisodeItem? episode,
    SourceSearchMode mode = SourceSearchMode.simultaneous,
    int concurrency = 4,
    Duration? deadline,
  ]) async {
    if (streamIdCandidates(item, episode).isEmpty &&
        !needsExtensionBridge(item)) {
      return const SourcesResult(
        sources: [],
        errors: {
          'PotePlay':
              'Este título não tem ID imdb/kitsu, '
              'então não dá pra pedir fontes às extensões.',
        },
      );
    }
    final byAddon = <String, List<StreamSource>>{};
    final errors = <String, String>{};
    await for (final batch in fetchSourcesStream(
      item,
      episode,
      mode,
      concurrency,
      deadline,
    )) {
      // Direto + ponte podem trazer lote da mesma extensão:
      // soma, nunca substitui o que já veio.
      byAddon
          .putIfAbsent(batch.addon.manifest.id, () => [])
          .addAll(batch.sources);
      if (batch.error != null) errors[batch.addon.manifest.name] = batch.error!;
    }
    final sources = [
      for (final addon in enabled) ...?byAddon[addon.manifest.id],
    ];
    if (sources.isEmpty && errors.isEmpty) {
      errors['PotePlay'] = needsExtensionBridge(item)
          ? 'Nenhuma extensão instalada reconheceu este anime '
                'pelo título+ano (ele só existe na AniList, sem '
                'ID imdb/kitsu).'
          : 'Nenhuma extensão instalada atende este título.';
    }
    return SourcesResult(sources: sources, errors: errors);
  }

  /// Legendas de um título/episódio em todas as extensões
  /// ligadas que declaram o recurso `subtitles` pra esse
  /// tipo/id (mesmos IDs candidatos das fontes: imdb com
  /// `:temporada:episódio`, kitsu, mal). A falha de uma
  /// extensão vira entrada em [SubtitlesResult.errors] e não
  /// derruba as outras. Resultado na hierarquia das extensões;
  /// ordenar por idioma preferido é da tela/player.
  Future<SubtitlesResult> fetchSubtitles(
    MediaItem item, [
    EpisodeItem? episode,
    StreamSource? source,
  ]) => _fetchSubtitles(
    stremioType(item),
    streamIdCandidates(item, episode),
    source: source,
  );

  /// Idem, pra quem já tem tipo/id Stremio na mão
  /// (ex.: `series`, `tt1234567:1:2`).
  Future<SubtitlesResult> fetchSubtitlesForId(
    String type,
    String id, {
    StreamSource? source,
  }) => _fetchSubtitles(type, [id], source: source);

  Future<SubtitlesResult> _fetchSubtitles(
    String type,
    List<String> candidates, {
    StreamSource? source,
  }) async {
    final targets = enabled
        .where(
          (a) => candidates.any(
            (id) => a.manifest.supports('subtitles', type, id),
          ),
        )
        .toList();
    final perAddon = await runLimitedTasks([
      for (final addon in targets)
        () async {
          Object? lastError;
          for (final id in candidates.where(
            (id) => addon.manifest.supports('subtitles', type, id),
          )) {
            try {
              final found = await client.subtitles(
                addon,
                type,
                id,
                source: source,
              );
              if (found.isNotEmpty) return (subs: found, error: null);
            } catch (e) {
              lastError = e;
            }
          }
          return (
            subs: const <ExternalSubtitle>[],
            error: lastError?.toString(),
          );
        },
    ]);
    final subtitles = <ExternalSubtitle>[];
    final seen = <String>{};
    final errors = <String, String>{};
    for (var i = 0; i < targets.length; i++) {
      final result = perAddon[i];
      if (result.error != null) {
        errors[targets[i].manifest.name] = result.error!;
      }
      for (final sub in result.subs) {
        // A mesma extensão repetindo a legenda sai uma vez;
        // a mesma legenda de OUTRA extensão fica (a origem
        // importa na lista e uma pode estar fora do ar).
        final key = '${sub.addonId}|${sub.id ?? sub.url}|${sub.lang}';
        if (seen.add(key)) subtitles.add(sub);
      }
    }
    return SubtitlesResult(subtitles: subtitles, errors: errors);
  }

  /// Busca [term] nos catálogos das extensões ligadas que
  /// declaram o extra `search` (extra=search=termo no caminho,
  /// via [StremioClient.catalog]). Catálogo de loja de
  /// extensões (tipo addon) fica fora: aquilo é a loja, não
  /// título. Grupo vazio não entra; catálogo que falha vira
  /// entrada em [AddonCatalogSearchResult.errors] sem derrubar
  /// os outros. Termo vazio não pergunta a ninguém.
  Future<AddonCatalogSearchResult> searchCatalogs(
    String term, {
    int limitPerCatalog = 30,
    Map<String, String> extraFilters = const {},
    String? addonName,
    String? categoryKey,
  }) async {
    final query = term.trim();
    if (query.isEmpty) {
      return const AddonCatalogSearchResult(groups: [], errors: {});
    }
    final targets = <(InstalledAddon, AddonCatalog)>[
      for (final addon in enabled)
        if (addonName == null || addon.manifest.name == addonName)
          for (final catalog in addon.manifest.catalogs)
            if (catalog.supportsSearch &&
                !catalogIsAddonStore(catalog) &&
                (categoryKey == null ||
                    catalogCategoryKey(catalog) == categoryKey))
              (addon, catalog),
    ];
    final perCatalog = await runLimitedTasks([
      for (final (addon, catalog) in targets)
        () async {
          try {
            final metas = await client.catalog(
              addon,
              catalog.type,
              catalog.id,
              extra: {
                'search': query,
                // Filtros próprios da extensão (extra com
                // opções) só entram se o catálogo os declara.
                for (final e in extraFilters.entries)
                  if (catalog.extra.any((x) => x.name == e.key)) e.key: e.value,
              },
            );
            final sports = isSportsCatalog(catalog);
            final items = <MediaItem>[];
            final seen = <String>{};
            for (final meta in metas) {
              // Meta sem nome nem id não vira card fantasma.
              final hasName = '${meta['name'] ?? meta['title'] ?? ''}'
                  .trim()
                  .isNotEmpty;
              final hasId = '${meta['id'] ?? ''}'.trim().isNotEmpty;
              if (!hasName && !hasId) continue;
              final item = mediaItemFromMeta(
                meta,
                sports: sports,
                liveCatalog: isLiveCatalog(catalog),
              ).withSources(const ['extension'], iconUrl: addon.manifest.logo);
              final key = '${item.sourceType}|${item.sourceId}';
              if (item.sourceId != null && !seen.add(key)) continue;
              items.add(item);
              if (items.length >= limitPerCatalog) break;
            }
            return (items: items, error: null);
          } catch (e) {
            return (items: const <MediaItem>[], error: e.toString());
          }
        },
    ]);
    final groups = <AddonCatalogSearchGroup>[];
    final errors = <String, String>{};
    for (var i = 0; i < targets.length; i++) {
      final (addon, catalog) = targets[i];
      final result = perCatalog[i];
      if (result.error != null) {
        errors['${addon.manifest.name} · ${catalog.name ?? catalog.id}'] =
            result.error!;
      } else if (result.items.isNotEmpty) {
        groups.add(
          AddonCatalogSearchGroup(
            addon: addon,
            catalog: catalog,
            items: result.items,
          ),
        );
      }
    }
    return AddonCatalogSearchResult(groups: groups, errors: errors);
  }

  /// Catálogos das extensões pro Descobrir sem texto
  /// (Leandro, 19/12/2026): app zerado, sem login Simkl e
  /// sem chave TMDB, ainda descobre pelo que instalou.
  /// Fora: loja de extensões e catálogo ao vivo/esporte
  /// (isso é Canais). Extra obrigatório sem opção escolhida
  /// pula o catálogo (não dá pra adivinhar o valor).
  Future<List<MediaItem>> discoverCatalogItems({
    String? addonName,
    Map<String, String> extraFilters = const {},
    int limitPerCatalog = 60,
    String? categoryKey,
    String? type,
  }) async {
    final targets = <(InstalledAddon, AddonCatalog)>[
      for (final addon in enabled)
        if (addonName == null || addon.manifest.name == addonName)
          for (final catalog in addon.manifest.catalogs)
            if (!catalogIsAddonStore(catalog) &&
                !isLiveCatalog(catalog) &&
                (categoryKey == null ||
                    catalogCategoryKey(catalog) == categoryKey) &&
                (type == null || unifiedCatalogType(catalog.type) == type))
              (addon, catalog),
    ];
    final perCatalog = await runLimitedTasks([
      for (final (addon, catalog) in targets)
        () async {
          final extra = <String, String>{
            for (final e in extraFilters.entries)
              if (catalog.extra.any((x) => x.name == e.key)) e.key: e.value,
          };
          final missingRequired = catalog.extra.any(
            (x) =>
                x.isRequired &&
                x.name != 'search' &&
                x.name != 'skip' &&
                !extra.containsKey(x.name),
          );
          if (missingRequired) return const <MediaItem>[];
          try {
            final metas = await client.catalog(
              addon,
              catalog.type,
              catalog.id,
              extra: extra,
            );
            final items = <MediaItem>[];
            final seen = <String>{};
            for (final meta in metas) {
              final hasName = '${meta['name'] ?? meta['title'] ?? ''}'
                  .trim()
                  .isNotEmpty;
              final hasId = '${meta['id'] ?? ''}'.trim().isNotEmpty;
              if (!hasName && !hasId) continue;
              final item = mediaItemFromMeta(
                meta,
                sports: isSportsCatalog(catalog),
              ).withSources(const ['extension'], iconUrl: addon.manifest.logo);
              final key = '${item.sourceType}|${item.sourceId}';
              if (item.sourceId != null && !seen.add(key)) continue;
              items.add(item);
              if (items.length >= limitPerCatalog) break;
            }
            return items;
          } catch (_) {
            return const <MediaItem>[];
          }
        },
    ]);
    final out = <MediaItem>[];
    final seen = <String>{};
    // Intercala catálogos pra grade não virar bloco de um só.
    var i = 0;
    var added = true;
    while (added) {
      added = false;
      for (final list in perCatalog) {
        if (i >= list.length) continue;
        added = true;
        final item = list[i];
        final key =
            '${item.ids['imdb'] ?? item.ids['kitsu'] ?? item.sourceId ?? item.title}|${item.year}';
        if (seen.add(key)) out.add(item);
      }
      i++;
    }
    return out;
  }
}

/// Dicionário de sinônimos de catálogo (Home inteligente,
/// 17/12/2026): "em alta", "trending", "populares", "top",
/// "novas séries", "lançamentos"... são o MESMO conceito que as
/// fileiras padrão do Simkl já mostram — catálogo de extensão
/// repetido é descartado, prioridade ao padrão do app.
/// Tipo de catálogo unificado por sinônimo/idioma (Leandro,
/// 19/12/2026): movie/movies/filme são o mesmo tipo, idem
/// series/tv/show/série — filtro de tipo do app vale pra
/// extensão sem duplicar opção. Tipo desconhecido fica ele
/// mesmo (conteúdo só da extensão não some).
String unifiedCatalogType(String raw) {
  final t = raw.trim().toLowerCase();
  return switch (t) {
    'movie' || 'movies' || 'filme' || 'filmes' || 'film' || 'films' => 'movie',
    'series' ||
    'serie' ||
    'série' ||
    'séries' ||
    'tv' ||
    'show' ||
    'shows' ||
    'tvshow' ||
    'tvshows' => 'tv',
    'anime' || 'animes' => 'anime',
    _ => t,
  };
}

/// Rótulo do tipo unificado pra categoria da extensão.
String unifiedCatalogTypeLabel(String raw) => switch (unifiedCatalogType(raw)) {
  'movie' => 'Filmes',
  'tv' => 'Séries',
  'anime' => 'Anime',
  final other => other.isEmpty ? 'Outros' : other,
};

/// Chave da categoria (catálogo) dentro da extensão: tipo
/// unificado + id. Selecionar categoria no Descobrir filtra
/// só aquele catálogo; Todos = sem chave.
String catalogCategoryKey(AddonCatalog c) =>
    '${unifiedCatalogType(c.type)}|${c.id}';

/// Nome de extra unificado: genre/gênero/categoria são o
/// mesmo filtro que o app já tem — não duplica no painel.
String unifiedExtraName(String raw) {
  final n = raw.trim().toLowerCase();
  return switch (n) {
    'genre' ||
    'genero' ||
    'gênero' ||
    'genres' ||
    'category' ||
    'categoria' ||
    'categories' => 'genre',
    _ => n,
  };
}

String? catalogConcept(AddonCatalog c) {
  final text = '${c.type} ${c.id} ${c.name ?? ''}'.toLowerCase();
  final type = c.type.toLowerCase();
  final kind = switch (type) {
    'movie' || 'movies' => 'movies',
    'anime' => 'anime',
    'series' || 'tv' || 'show' || 'shows' => 'tv',
    _ =>
      text.contains('anime')
          ? 'anime'
          : (text.contains('filme') || text.contains('movie'))
          ? 'movies'
          : (text.contains('serie') ||
                text.contains('série') ||
                text.contains('show'))
          ? 'tv'
          : null,
  };
  bool has(List<String> words) => words.any(text.contains);
  if (has(['calendar', 'calendario', 'calendário', 'semana', 'schedule'])) {
    return 'calendar';
  }
  if (has([
    'continue',
    'continuar',
    'history',
    'historico',
    'histórico',
    'assistindo',
    'watching',
  ])) {
    return 'history';
  }
  if (kind == null) return null;
  if (has([
    'trending',
    'em alta',
    'popular',
    'top',
    'destaque',
    'featured',
    'hot',
    'bombando',
    'mais assistid',
    'most watched',
    'best',
    'melhores',
  ])) {
    return 'trending:$kind';
  }
  if (has([
    'new',
    'nov',
    'lançamento',
    'lancamento',
    'release',
    'recent',
    'recente',
    'estreia',
    'latest',
    'fresh',
  ])) {
    return 'new:$kind';
  }
  return null;
}

/// Conceitos que as fileiras padrão do Simkl já cobrem.
const simklRowConcepts = {
  'simkl:history': 'history',
  'simkl:anime': 'trending:anime',
  'simkl:movies': 'trending:movies',
  'simkl:tv': 'trending:tv',
  'simkl:calendar': 'calendar',
};

/// Modalidade esportiva pelo texto (catálogo/canal): agrupa
/// as demais modalidades depois do ao vivo prioritário.
String? sportsModality(String text) {
  final t = text.toLowerCase();
  const map = {
    'Futebol': [
      'futebol',
      'football',
      'soccer',
      'brasileirao',
      'brasileirão',
      'libertadores',
      'champions',
    ],
    'Basquete': ['basquete', 'basketball', 'nba'],
    'Vôlei': ['volei', 'vôlei', 'volleyball'],
    'Tênis': ['tenis', 'tênis', 'tennis'],
    'Lutas': ['ufc', 'mma', 'boxe', 'boxing', 'luta'],
    'Corrida': ['formula', 'fórmula', 'motogp', 'corrida', 'racing', 'nascar'],
    'Futebol americano': ['nfl'],
    'Beisebol': ['beisebol', 'baseball', 'mlb'],
  };
  for (final entry in map.entries) {
    if (entry.value.any(t.contains)) return entry.key;
  }
  return null;
}

/// Catálogo é de canais ao vivo/TV (protocolo Stremio: tipo
/// tv/channel/live ou id/nome de canal)? Alimenta a área de
/// Canais mesclado com as listas próprias (17/12/2026).
bool isLiveCatalog(AddonCatalog c) {
  final type = c.type.toLowerCase();
  if (const {
    'tv',
    'channel',
    'channels',
    'live',
    'livetv',
    'iptv',
  }.contains(type)) {
    return true;
  }
  final t = '${c.id} ${c.name ?? ''}'.toLowerCase();
  return RegExp(r'channel|canal|canais|live.?tv|iptv|ao.?vivo').hasMatch(t);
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
/// Episódios do meta completo de uma extensão (videos[] do
/// protocolo Stremio): temporada/número/título/data/foto e o
/// id do episódio pra pedir a fonte direto.
List<EpisodeItem> episodesFromMeta(Map<String, dynamic> meta) {
  final videos = (meta['videos'] as List?) ?? const [];
  final out = <EpisodeItem>[];
  for (final v in videos.whereType<Map>()) {
    final j = v.cast<String, dynamic>();
    int? intOf(Object? x) => x is num ? x.toInt() : int.tryParse('${x ?? ''}');
    final season = intOf(j['season']);
    var episode = intOf(j['episode'] ?? j['number']);
    final id = j['id']?.toString();
    if (episode == null && id != null) {
      // id tipo tt123:1:5 / kitsu:123:5: último número é o episódio.
      final parts = id.split(':');
      episode = int.tryParse(parts.last);
    }
    if (episode == null) continue;
    final released = DateTime.tryParse('${j['released'] ?? ''}');
    out.add(
      EpisodeItem(
        number: episode,
        season: season ?? 1,
        title: (j['title'] ?? j['name'])?.toString(),
        description: (j['overview'] ?? j['description'])?.toString(),
        date: released?.toLocal(),
        imgPath: (j['thumbnail'] ?? j['poster'])?.toString(),
        isSpecial: season == 0,
        aired: released == null || !released.isAfter(DateTime.now()),
        sourceId: (id == null || id.isEmpty) ? null : id,
      ),
    );
  }
  out.sort((a, b) {
    final bySeason = (a.season ?? 1).compareTo(b.season ?? 1);
    return bySeason != 0 ? bySeason : a.number.compareTo(b.number);
  });
  return out;
}

MediaItem mediaItemFromMeta(
  Map<String, dynamic> meta, {
  bool sports = false,
  bool liveCatalog = false,
}) {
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
  // Canal ao vivo de extensão (17/12/2026): além do catálogo
  // live/esporte, o próprio meta denuncia — tipo do protocolo
  // (channel/tv/live = canal, não série), hint e nome de canal
  // 24h ("Desenhos 24h", "24/7"), que abria como episódio de
  // série no Detalhe. Nome com 24h/ao vivo/canal é canal mesmo
  // vindo de catálogo comum de série.
  final nameLower = '${meta['name'] ?? meta['title'] ?? ''}'.toLowerCase();
  final live =
      sports ||
      liveCatalog ||
      const {
        'tv',
        'channel',
        'channels',
        'live',
        'livetv',
        'iptv',
        'sports',
      }.contains(type.toLowerCase()) ||
      hints['live'] == true ||
      meta['isLive'] == true ||
      RegExp(r'ao vivo|24\s*h\b|24/7|24 horas|\bcanal\b|\blive\b')
          .hasMatch(nameLower);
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
    sources: const ['extension'],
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
