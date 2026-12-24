import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'profiles.dart';
import 'settings.dart';

/// Exportar/importar a configuração do PotePlay em JSON, SEM
/// segredos. O arquivo pode viajar (outro aparelho, backup,
/// mandar pra alguém) sem levar junto:
/// - token Simkl, chave TMDB, PIN (nem o hash);
/// - usuário/senha/MAC de Xtream/Stalker (a lista vai marcada
///   [TransferredChannelList.needsReauth] pra reautenticar);
/// - query/fragmento/usuário de URL (token de configuração de
///   extensão, token de lista M3U/EPG) — ver [sanitizeTransferUrl].
///
/// A importação é defensiva pelo mesmo caminho: mesmo que o
/// arquivo venha adulterado com segredos dentro, só campos da
/// allowlist são lidos e toda URL é re-sanitizada. Importar
/// nunca sobrescreve credencial que já existe no aparelho:
/// extensão/lista que já existe fica como está.
const configTransferFormat = 'poteplay-config';
const configTransferVersion = 1;

/// Teto do arquivo importado (configuração não é biblioteca;
/// 1 MB já é folga enorme e protege TV de 1 GB).
const maxConfigTransferBytes = 1 << 20;

class TransferredProfile {
  const TransferredProfile({
    required this.name,
    this.emoji = '🍺',
    this.kid = false,
    this.ageCeiling,
    this.hideAdult = true,
    this.settings = const {},
  });

  final String name;
  final String emoji;
  final bool kid;
  final int? ageCeiling;
  final bool hideAdult;

  /// Já sanitizado por [AppSettings.sanitizeTransferSettings].
  final Map<String, dynamic> settings;

  Map<String, dynamic> toJson() => {
    'name': name,
    'emoji': emoji,
    'kid': kid,
    'ageCeiling': ageCeiling,
    'hideAdult': hideAdult,
    'settings': settings,
  };
}

class TransferredExtension {
  const TransferredExtension({
    required this.manifestUrl,
    required this.manifest,
    this.enabled = true,
    this.needsReconfigure = false,
  });

  /// Sem query/fragmento/usuário (token não viaja).
  final String manifestUrl;

  /// Manifest sanitizado (allowlist de campos), pra extensão
  /// funcionar no destino sem precisar rebuscar na hora.
  final Map<String, dynamic> manifest;
  final bool enabled;

  /// A URL original tinha query/usuário (configuração com
  /// token): no destino a extensão pode pedir reconfigurar
  /// na página /configure dela.
  final bool needsReconfigure;

  String get name => '${manifest['name'] ?? manifestUrl}';
  String get id => '${manifest['id'] ?? ''}';

  Map<String, dynamic> toJson() => {
    'manifestUrl': manifestUrl,
    'manifest': manifest,
    'enabled': enabled,
    'needsReconfigure': needsReconfigure,
  };
}

class TransferredChannelList {
  const TransferredChannelList({
    required this.name,
    this.kind = 'm3u',
    this.sourceUrl,
    this.server,
    this.needsReauth = false,
  });

  final String name;

  /// 'm3u' | 'xtream' | 'stalker'.
  final String kind;

  /// M3U por URL, sanitizada. Os canais em si NÃO viajam (a
  /// URL de cada canal pode carregar token/credencial): no
  /// destino a lista é rebuscada desta origem.
  final String? sourceUrl;

  /// Servidor Xtream/Stalker sanitizado (sem usuário/senha/MAC).
  final String? server;

  /// Precisa digitar credencial de novo no destino (Xtream/
  /// Stalker sempre; M3U quando a URL tinha token ou a lista
  /// veio de arquivo, sem origem pra rebuscar).
  final bool needsReauth;

  Map<String, dynamic> toJson() => {
    'name': name,
    'kind': kind,
    if (sourceUrl != null) 'sourceUrl': sourceUrl,
    if (server != null) 'server': server,
    'needsReauth': needsReauth,
  };
}

class ConfigTransferBundle {
  const ConfigTransferBundle({
    this.profiles = const [],
    this.extensions = const [],
    this.channelLists = const [],
    this.overviewLang,
    this.discoverSource,
    this.epgUrl,
    this.diskCachePercent,
    this.diskCacheCapMb,
  });

  final List<TransferredProfile> profiles;
  final List<TransferredExtension> extensions;
  final List<TransferredChannelList> channelLists;

  /// Preferências globais sem segredo (a chave TMDB NÃO vai).
  final String? overviewLang; // 'pt' | 'en'
  final String? discoverSource; // 'auto' | 'simkl' | 'tmdb'
  final String? epgUrl; // sanitizada
  final int? diskCachePercent; // 0 | 2 | 5 | 10
  final int? diskCacheCapMb; // 10 | 25 | 50 | 100

  Map<String, dynamic> toJson() => {
    'format': configTransferFormat,
    'version': configTransferVersion,
    'app': {
      if (overviewLang != null) 'overviewLang': overviewLang,
      if (discoverSource != null) 'discoverSource': discoverSource,
      if (epgUrl != null) 'epgUrl': epgUrl,
      if (diskCachePercent != null) 'diskCachePercent': diskCachePercent,
      if (diskCacheCapMb != null) 'diskCacheCapMb': diskCacheCapMb,
    },
    'profiles': [for (final p in profiles) p.toJson()],
    'extensions': [for (final e in extensions) e.toJson()],
    'channelLists': [for (final c in channelLists) c.toJson()],
  };
}

/// Resultado da importação, pra tela contar o que aconteceu e
/// o que falta a pessoa fazer (reautenticar/reconfigurar).
class ConfigImportReport {
  int profilesCreated = 0;
  int profilesUpdated = 0;
  int extensionsAdded = 0;
  int extensionsSkipped = 0;
  int channelListsAdded = 0;
  int channelListsSkipped = 0;

  /// Nomes das listas que precisam de credencial no destino.
  final List<String> needsReauth = [];

  /// Nomes das extensões que podem pedir reconfiguração.
  final List<String> needsReconfigure = [];

  /// Extensões/listas/EPG foram gravados nas preferências;
  /// quem chama recarrega os stores (addonStore.load(),
  /// channelStore.load()) e os notifiers globais depois.
  bool get needsStoreReload => extensionsAdded > 0 || channelListsAdded > 0;

  String get summaryPtBr {
    final parts = <String>[
      if (profilesCreated > 0) '$profilesCreated perfil(is) criado(s)',
      if (profilesUpdated > 0) '$profilesUpdated perfil(is) atualizado(s)',
      if (extensionsAdded > 0) '$extensionsAdded extensão(ões) adicionada(s)',
      if (channelListsAdded > 0)
        '$channelListsAdded lista(s) de canais adicionada(s)',
      if (extensionsSkipped + channelListsSkipped > 0)
        '${extensionsSkipped + channelListsSkipped} já existia(m) e foi(ram) mantida(s)',
      if (needsReauth.isNotEmpty) 'reautenticar: ${needsReauth.join(', ')}',
      if (needsReconfigure.isNotEmpty)
        'reconfigurar extensão: ${needsReconfigure.join(', ')}',
    ];
    return parts.isEmpty
        ? 'Nada novo pra importar.'
        : 'Importado: ${parts.join(' · ')}.';
  }
}

/// URL segura pra viajar: só http/https, sem usuário/senha,
/// sem query e sem fragmento (é onde mora token). [stripped]
/// diz se algo foi removido (a origem pode precisar de
/// reautenticação/reconfiguração no destino).
({String? url, bool stripped}) sanitizeTransferUrl(Object? raw) {
  if (raw is! String) return (url: null, stripped: false);
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return (url: null, stripped: raw.trim().isNotEmpty);
  }
  final stripped =
      uri.userInfo.isNotEmpty ||
      uri.query.isNotEmpty ||
      uri.fragment.isNotEmpty;
  final clean = Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path,
  ).toString();
  return (url: clean, stripped: stripped);
}

String? _cappedString(Object? v, int max) {
  if (v is! String) return null;
  final t = v.trim();
  if (t.isEmpty) return null;
  return t.length > max ? t.substring(0, max) : t;
}

List<String> _cappedStringList(Object? v, {int maxItems = 50}) {
  if (v is! List) return const [];
  return [for (final e in v.take(maxItems)) ?_cappedString(e, 200)];
}

/// Manifest de extensão pela allowlist: id/nome/versão/
/// descrição/logo (sanitizada)/tipos/recursos/catálogos.
/// Qualquer campo extra (onde um token poderia se esconder)
/// fica de fora. Null = manifest inutilizável.
Map<String, dynamic>? sanitizeTransferManifest(Object? raw) {
  if (raw is! Map) return null;
  final id = _cappedString(raw['id'], 200);
  final name = _cappedString(raw['name'], 120);
  if (id == null || name == null) return null;
  final resources = <dynamic>[];
  if (raw['resources'] is List) {
    for (final r in (raw['resources'] as List).take(20)) {
      if (r is String) {
        final s = _cappedString(r, 60);
        if (s != null) resources.add(s);
      } else if (r is Map) {
        final rName = _cappedString(r['name'], 60);
        if (rName == null) continue;
        resources.add({
          'name': rName,
          if (r['types'] is List) 'types': _cappedStringList(r['types']),
          if (r['idPrefixes'] is List)
            'idPrefixes': _cappedStringList(r['idPrefixes']),
        });
      }
    }
  }
  final catalogs = <dynamic>[];
  if (raw['catalogs'] is List) {
    for (final c in (raw['catalogs'] as List).take(50)) {
      if (c is! Map) continue;
      final type = _cappedString(c['type'], 60);
      final catId = _cappedString(c['id'], 200);
      if (type == null || catId == null) continue;
      catalogs.add({
        'type': type,
        'id': catId,
        'name': ?_cappedString(c['name'], 120),
      });
    }
  }
  final hints = raw['behaviorHints'];
  return {
    'id': id,
    'name': name,
    'version': ?_cappedString(raw['version'], 40),
    'description': ?_cappedString(raw['description'], 500),
    'logo': ?sanitizeTransferUrl(raw['logo']).url,
    'types': _cappedStringList(raw['types']),
    'resources': resources,
    'catalogs': catalogs,
    'idPrefixes': _cappedStringList(raw['idPrefixes']),
    if (hints is Map && hints['configurable'] == true)
      'behaviorHints': {'configurable': true},
  };
}

TransferredProfile? _sanitizeProfile(Object? raw) {
  if (raw is! Map) return null;
  final name = _cappedString(raw['name'], 60);
  if (name == null) return null;
  final kid = raw['kid'] == true;
  final ceiling = (raw['ageCeiling'] as num?)?.toInt();
  final settings = raw['settings'];
  // Emoji: poucos runes, sem texto disfarçado de emoji.
  final emojiRaw = _cappedString(raw['emoji'], 16);
  return TransferredProfile(
    name: name,
    emoji: (emojiRaw == null || emojiRaw.runes.length > 4) ? '🍺' : emojiRaw,
    kid: kid,
    ageCeiling: !kid
        ? null
        : (const {0, 10, 12, 14, 16}.contains(ceiling) ? ceiling : 0),
    hideAdult: raw['hideAdult'] != false,
    settings: AppSettings.sanitizeTransferSettings(
      settings is Map ? settings.cast<String, dynamic>() : const {},
    ),
  );
}

TransferredExtension? _sanitizeExtension(Object? raw) {
  if (raw is! Map) return null;
  final url = sanitizeTransferUrl(raw['manifestUrl']);
  final manifest = sanitizeTransferManifest(raw['manifest']);
  if (url.url == null || manifest == null) return null;
  return TransferredExtension(
    manifestUrl: url.url!,
    manifest: manifest,
    enabled: raw['enabled'] != false,
    needsReconfigure: url.stripped || raw['needsReconfigure'] == true,
  );
}

TransferredChannelList? _sanitizeChannelList(Object? raw) {
  if (raw is! Map) return null;
  final name = _cappedString(raw['name'], 80);
  if (name == null) return null;
  final kind = switch (raw['kind']) {
    'xtream' => 'xtream',
    'stalker' => 'stalker',
    _ => 'm3u',
  };
  final source = sanitizeTransferUrl(raw['sourceUrl']);
  final server = sanitizeTransferUrl(raw['server']);
  return TransferredChannelList(
    name: name,
    kind: kind,
    sourceUrl: kind == 'm3u' ? source.url : null,
    server: kind == 'm3u' ? null : server.url,
    needsReauth:
        kind != 'm3u' ||
        source.url == null ||
        source.stripped ||
        raw['needsReauth'] == true,
  );
}

/// Monta o pacote a partir dos dados crus do aparelho (perfis,
/// configurações por id de perfil, addons_v1 e
/// channel_playlists_v1 já decodificados). Pura: tudo que é
/// segredo nos mapas de entrada é descartado aqui.
ConfigTransferBundle buildConfigTransfer({
  required List<Profile> profiles,
  required Map<String, Map<String, dynamic>> settingsByProfileId,
  List<dynamic> rawAddons = const [],
  List<dynamic> rawChannelPlaylists = const [],
  String? overviewLang,
  String? discoverSource,
  String? epgUrl,
  int? diskCachePercent,
  int? diskCacheCapMb,
}) {
  return ConfigTransferBundle(
    profiles: [
      for (final p in profiles.take(20))
        TransferredProfile(
          name: p.name,
          emoji: p.emoji,
          kid: p.kid,
          ageCeiling: p.ageCeiling,
          hideAdult: p.hideAdult,
          settings: AppSettings.sanitizeTransferSettings(
            settingsByProfileId[p.id] ?? const {},
          ),
        ),
    ],
    extensions: [for (final a in rawAddons.take(100)) ?_sanitizeExtension(a)],
    channelLists: [
      for (final c in rawChannelPlaylists.take(50)) ?_sanitizeChannelList(c),
    ],
    overviewLang: const {'pt', 'en'}.contains(overviewLang)
        ? overviewLang
        : null,
    discoverSource: const {'auto', 'simkl', 'tmdb'}.contains(discoverSource)
        ? discoverSource
        : null,
    epgUrl: sanitizeTransferUrl(epgUrl).url,
    diskCachePercent: const {0, 2, 5, 10}.contains(diskCachePercent)
        ? diskCachePercent
        : null,
    diskCacheCapMb: const {10, 25, 50, 100}.contains(diskCacheCapMb)
        ? diskCacheCapMb
        : null,
  );
}

String encodeConfigTransfer(ConfigTransferBundle bundle) =>
    const JsonEncoder.withIndent('  ').convert(bundle.toJson());

/// Lê e valida um arquivo de configuração. Formato/versão
/// errados ou arquivo gigante = [FormatException] com recado
/// em português pra tela mostrar. Itens individuais inválidos
/// são pulados; segredos embutidos são ignorados.
ConfigTransferBundle decodeConfigTransfer(String text) {
  if (text.length > maxConfigTransferBytes) {
    throw const FormatException(
      'Arquivo de configuração grande demais (máx. 1 MB).',
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    throw const FormatException(
      'Isso não parece um arquivo de configuração do PotePlay (JSON inválido).',
    );
  }
  if (decoded is! Map || decoded['format'] != configTransferFormat) {
    throw const FormatException(
      'Isso não parece um arquivo de configuração do PotePlay.',
    );
  }
  final root = decoded.cast<String, dynamic>();
  final version = root['version'];
  if (version is! num || version.toInt() != configTransferVersion) {
    throw FormatException(
      'Versão de configuração não suportada: $version '
      '(esta versão do PotePlay lê a $configTransferVersion).',
    );
  }
  final app = root['app'] is Map
      ? (root['app'] as Map).cast<String, dynamic>()
      : const <String, dynamic>{};
  List<dynamic> listOf(String key) =>
      root[key] is List ? root[key] as List : const [];
  // Reaproveita os mesmos sanitizadores da exportação: o que
  // entra é tratado com a mesma desconfiança do que sai.
  return buildConfigTransfer(
    profiles: const [],
    settingsByProfileId: const {},
    rawAddons: listOf('extensions'),
    rawChannelPlaylists: listOf('channelLists'),
    overviewLang: app['overviewLang']?.toString(),
    discoverSource: app['discoverSource']?.toString(),
    epgUrl: app['epgUrl']?.toString(),
    diskCachePercent: (app['diskCachePercent'] as num?)?.toInt(),
    diskCacheCapMb: (app['diskCacheCapMb'] as num?)?.toInt(),
  )._withProfiles([
    for (final p in listOf('profiles').take(20)) ?_sanitizeProfile(p),
  ]);
}

extension on ConfigTransferBundle {
  ConfigTransferBundle _withProfiles(List<TransferredProfile> profiles) =>
      ConfigTransferBundle(
        profiles: profiles,
        extensions: extensions,
        channelLists: channelLists,
        overviewLang: overviewLang,
        discoverSource: discoverSource,
        epgUrl: epgUrl,
        diskCachePercent: diskCachePercent,
        diskCacheCapMb: diskCacheCapMb,
      );
}

List<dynamic> _decodeRawList(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    return decoded is List ? decoded : const [];
  } catch (_) {
    return const [];
  }
}

/// Exporta a configuração atual do aparelho como JSON pronto
/// pra salvar/compartilhar. O perfil ativo sai da memória
/// ([settings]); os outros, das preferências deles.
Future<String> exportConfigTransferJson({
  required ProfileStore profileStore,
  required AppSettings settings,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final settingsByProfileId = <String, Map<String, dynamic>>{
    for (final p in profileStore.profiles)
      p.id: p.id == profileStore.activeId
          ? settings.toTransferJson()
          : AppSettings.readTransferSettings(
              prefs,
              p.id == ProfileStore.defaultId ? '' : 'profile_${p.id}_',
            ),
  };
  final bundle = buildConfigTransfer(
    profiles: profileStore.profiles,
    settingsByProfileId: settingsByProfileId,
    rawAddons: _decodeRawList(prefs.getString('addons_v1')),
    rawChannelPlaylists: _decodeRawList(
      prefs.getString('channel_playlists_v1'),
    ),
    overviewLang: prefs.getString('overview_lang'),
    discoverSource: prefs.getString('discover_source'),
    epgUrl: prefs.getString('epg_url'),
    diskCachePercent: prefs.getInt('disk_cache_percent'),
    diskCacheCapMb: prefs.getInt('disk_cache_cap_mb'),
  );
  return encodeConfigTransfer(bundle);
}

/// Aplica um pacote importado:
/// - perfil com o mesmo nome (sem caixa) é atualizado no
///   lugar, preservando id e PIN; nome novo cria perfil sem
///   PIN. As configurações vão pro perfil correspondente
///   (o ativo, se for ele, recarrega na hora via [settings]);
/// - extensão/lista que já existe (mesma URL sanitizada ou
///   mesmo id de manifest) fica intacta — credencial local
///   nunca é sobrescrita por importação;
/// - extensão/lista nova entra sem segredo; lista Xtream/
///   Stalker entra vazia esperando reautenticação, M3U por
///   URL é rebuscada quando o ChannelStore recarregar.
/// Depois, quem chama recarrega addonStore/channelStore e os
/// notifiers globais (overview/discover) — ver
/// [ConfigImportReport.needsStoreReload].
Future<ConfigImportReport> applyConfigTransfer(
  ConfigTransferBundle bundle, {
  required ProfileStore profileStore,
  required AppSettings settings,
}) async {
  final report = ConfigImportReport();
  final prefs = await SharedPreferences.getInstance();
  final activeId = profileStore.activeId;
  // App zerado importando de outro aparelho: o primeiro perfil
  // importado ocupa o lugar do placeholder "Principal" e vira o
  // padrão ativo — nada de usuário fantasma sobrando nem de cair
  // num perfil vazio depois de pular a configuração inicial.
  var placeholderAvailable = profileStore.needsFirstProfile;

  for (final incoming in bundle.profiles) {
    Profile? existing;
    for (final p in profileStore.profiles) {
      if (p.name.trim().toLowerCase() == incoming.name.trim().toLowerCase()) {
        existing = p;
        break;
      }
    }
    if (existing == null && placeholderAvailable) {
      existing = profileStore.profiles.firstWhere(
        (p) => p.id == ProfileStore.defaultId,
        orElse: () => profileStore.profiles.first,
      );
    }
    placeholderAvailable = false;
    final Profile target;
    if (existing != null) {
      target = existing.copyWith(
        name: incoming.name,
        emoji: incoming.emoji,
        kid: incoming.kid,
        ageCeiling: incoming.ageCeiling,
        clearAgeCeiling: !incoming.kid,
        hideAdult: incoming.hideAdult,
      );
      await profileStore.update(target);
      report.profilesUpdated++;
    } else {
      target = await profileStore.create(
        name: incoming.name,
        emoji: incoming.emoji,
        kid: incoming.kid,
        ageCeiling: incoming.ageCeiling,
        hideAdult: incoming.hideAdult,
      );
      report.profilesCreated++;
    }
    if (target.id == activeId) {
      await settings.applyTransferSettings(incoming.settings);
    } else {
      await AppSettings.writeTransferSettings(
        prefs,
        target.id == ProfileStore.defaultId ? '' : 'profile_${target.id}_',
        incoming.settings,
      );
    }
  }

  if (bundle.extensions.isNotEmpty) {
    final current = _decodeRawList(prefs.getString('addons_v1')).toList();
    bool alreadyThere(TransferredExtension ext) {
      for (final raw in current) {
        if (raw is! Map) continue;
        final url = sanitizeTransferUrl(raw['manifestUrl']).url;
        final manifest = raw['manifest'];
        final id = manifest is Map ? '${manifest['id'] ?? ''}' : '';
        if (url == ext.manifestUrl || (ext.id.isNotEmpty && id == ext.id)) {
          return true;
        }
      }
      return false;
    }

    for (final ext in bundle.extensions) {
      if (alreadyThere(ext)) {
        report.extensionsSkipped++;
        continue;
      }
      current.add({
        'manifestUrl': ext.manifestUrl,
        'manifest': ext.manifest,
        'enabled': ext.enabled,
      });
      report.extensionsAdded++;
      if (ext.needsReconfigure) report.needsReconfigure.add(ext.name);
    }
    if (report.extensionsAdded > 0) {
      await prefs.setString('addons_v1', jsonEncode(current));
    }
  }

  if (bundle.channelLists.isNotEmpty) {
    final current = _decodeRawList(prefs.getString('channel_playlists_v1'))
        .toList();
    bool alreadyThere(TransferredChannelList list) {
      for (final raw in current) {
        if (raw is! Map) continue;
        final kind = '${raw['kind'] ?? 'm3u'}';
        if (kind != list.kind) continue;
        final origin = sanitizeTransferUrl(
          kind == 'm3u' ? raw['sourceUrl'] : raw['server'],
        ).url;
        final incomingOrigin = list.kind == 'm3u'
            ? list.sourceUrl
            : list.server;
        final sameName =
            '${raw['name'] ?? ''}'.trim().toLowerCase() ==
            list.name.trim().toLowerCase();
        if (incomingOrigin != null && origin == incomingOrigin) return true;
        if (incomingOrigin == null && sameName) return true;
      }
      return false;
    }

    var stamp = DateTime.now().millisecondsSinceEpoch;
    for (final list in bundle.channelLists) {
      if (alreadyThere(list)) {
        report.channelListsSkipped++;
        continue;
      }
      current.add({
        'id': 'pl${stamp++}',
        'name': list.name,
        'kind': list.kind,
        if (list.sourceUrl != null) 'sourceUrl': list.sourceUrl,
        if (list.server != null) 'server': list.server,
        'channels': const [],
      });
      report.channelListsAdded++;
      if (list.needsReauth) report.needsReauth.add(list.name);
    }
    if (report.channelListsAdded > 0) {
      await prefs.setString('channel_playlists_v1', jsonEncode(current));
    }
  }

  if (bundle.overviewLang != null) {
    await prefs.setString('overview_lang', bundle.overviewLang!);
  }
  if (bundle.discoverSource != null) {
    await prefs.setString('discover_source', bundle.discoverSource!);
  }
  if (bundle.epgUrl != null) {
    await prefs.setString('epg_url', bundle.epgUrl!);
  }
  if (bundle.diskCachePercent != null) {
    await prefs.setInt('disk_cache_percent', bundle.diskCachePercent!);
  }
  if (bundle.diskCacheCapMb != null) {
    await prefs.setInt('disk_cache_cap_mb', bundle.diskCacheCapMb!);
  }
  return report;
}

/// Atalho: texto do arquivo → validar → aplicar.
Future<ConfigImportReport> applyConfigTransferJson(
  String text, {
  required ProfileStore profileStore,
  required AppSettings settings,
}) => applyConfigTransfer(
  decodeConfigTransfer(text),
  profileStore: profileStore,
  settings: settings,
);
