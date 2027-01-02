import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, GZipCodec, Platform;

import 'package:flutter/foundation.dart' show ValueListenable, compute;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'cast_ui.dart';
import 'extensions.dart';
import 'floating.dart';
import 'external_player.dart';
import 'player.dart';
import 'ram_brain.dart';
import 'settings.dart';
import 'settings/design_system.dart';
import 'simkl.dart';
import 'smart_logo.dart';
import 'text_context_menu.dart';

/// Canais ao vivo das listas do próprio usuário (M3U/M3U8).
/// O PotePlay não embute lista nenhuma: quem adiciona é o usuário,
/// por URL, arquivo local ou colando o conteúdo.

class Channel {
  const Channel({
    required this.name,
    required this.url,
    this.logo,
    this.group,
    this.tvgId,
    this.number,
    this.playlistId,
    this.cmd,
    this.streamId,
    this.httpHeaders = const {},
    this.catchupSource,
    this.catchupDays,
    this.catchupType,
    this.addonId,
    this.sourceType,
    this.sourceId,
    this.isSports = false,
    this.mergedVariants = const [],
    this.keyOverride,
  });
  final String name;
  final String url;
  final String? logo;
  final String? group;
  final String? tvgId;

  /// Número da lista (tvg-chno) ou posição; editável pelo usuário.
  final int? number;

  /// Lista de origem e dados pra resolver a URL na hora de abrir
  /// (Stalker: [cmd] vira link via create_link; Xtream: [streamId]
  /// serve pro EPG curto).
  final String? playlistId;
  final String? cmd;
  final String? streamId;

  /// Headers que o canal exige (#EXTVLCOPT ou sufixo |Header=valor
  /// na URL, comuns em listas IPTV): User-Agent, Referer etc.
  final Map<String, String> httpHeaders;

  /// Catch-up (voltar no tempo) declarado pela fonte, quando
  /// declara: template de URL do M3U (catchup-source, com
  /// placeholders tipo ${start}), janela em dias
  /// (catchup-days / tv_archive_duration do Xtream) e tipo
  /// (catchup/catchup-type: default, append, flussonic,
  /// xtream...). Tudo null = fonte não declarou arquivo; a
  /// URL de catch-up é montada por [catchupUrlFor].
  final String? catchupSource;
  final int? catchupDays;
  final String? catchupType;

  /// Canal de extensão (catálogo live/TV Stremio): a URL só
  /// existe na hora de abrir, resolvida via stream/{type}/{id}
  /// da extensão. Null = canal de lista própria.
  final String? addonId;
  final String? sourceType;
  final String? sourceId;
  bool get isExtension => addonId != null;

  /// Chave da fonte dona do canal pro filtro por fonte:
  /// extensão específica ou lista própria (M3U/Xtream/Stalker).
  String? get sourceKey => addonId != null
      ? 'addon:$addonId'
      : playlistId != null && !playlistId!.startsWith('ext:')
      ? 'playlist:$playlistId'
      : null;

  /// Veio de catálogo de esportes da extensão: cai na
  /// categoria Esportes mesmo sem palavra-chave no nome.
  final bool isSports;

  /// Mesmo canal em outras variantes (qualidade/codec/fonte),
  /// já na ordem de tentativa: este canal é o representante
  /// mesclado que a lista mostra um só, e as variantes viram
  /// a fila de fallback automática se a primeira cair
  /// (Leandro, 25/12/2026). Vazio = canal comum, sem mescla.
  /// Não persiste: a mescla é derivada das listas a cada vez.
  final List<Channel> mergedVariants;

  /// Chave estável herdada da variante representante: o nome
  /// exibido limpo (sem "Full HD"/"4K") não pode mudar a
  /// identidade de favorito/recente/numeração.
  final String? keyOverride;

  Channel withUrl(String newUrl) => Channel(
    name: name,
    url: newUrl,
    logo: logo,
    group: group,
    tvgId: tvgId,
    number: number,
    playlistId: playlistId,
    cmd: cmd,
    streamId: streamId,
    httpHeaders: httpHeaders,
    catchupSource: catchupSource,
    catchupDays: catchupDays,
    catchupType: catchupType,
    addonId: addonId,
    sourceType: sourceType,
    sourceId: sourceId,
    isSports: isSports,
    mergedVariants: mergedVariants,
    keyOverride: keyOverride,
  );

  Channel withPlaylistId(String id) => Channel(
    name: name,
    url: url,
    logo: logo,
    group: group,
    tvgId: tvgId,
    number: number,
    playlistId: id,
    cmd: cmd,
    streamId: streamId,
    httpHeaders: httpHeaders,
    catchupSource: catchupSource,
    catchupDays: catchupDays,
    catchupType: catchupType,
    addonId: addonId,
    sourceType: sourceType,
    sourceId: sourceId,
    isSports: isSports,
    mergedVariants: mergedVariants,
    keyOverride: keyOverride,
  );

  /// Identidade estável do canal: a URL NÃO serve — listas
  /// geradas (Pluto e afins) trocam o token da URL a cada
  /// atualização, e favorito/numeração sumiriam junto.
  String get key => keyOverride ?? (_channelKeyCache[this] ??= _computeKey());

  String _computeKey() {
    // Id do canal no caminho da URL (Pluto: /channel/<id>/)
    // desambigua tvg-id repetido na mesma lista.
    final pathId = RegExp(r'/channel/([^/]+)/').firstMatch(url)?.group(1);
    // Uma identidade só, por prioridade: compor tudo quebra o
    // casamento quando a lista muda grupo/nome entre gerações.
    final id = isExtension
        ? 'ext:$addonId|$sourceType|$sourceId'
        : (streamId != null && streamId!.isNotEmpty)
        ? 'stream:$streamId'
        : (cmd != null && cmd!.isNotEmpty)
        ? 'cmd:$cmd'
        : pathId != null
        ? 'path:$pathId'
        : (tvgId != null && tvgId!.isNotEmpty)
        ? 'id:$tvgId'
        : 'nome:${group ?? ''}|$name';
    return '${playlistId ?? ''}|$id';
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'url': url,
    if (logo != null) 'logo': logo,
    if (group != null) 'group': group,
    if (tvgId != null) 'tvgId': tvgId,
    if (number != null) 'number': number,
    if (playlistId != null) 'playlistId': playlistId,
    if (cmd != null) 'cmd': cmd,
    if (streamId != null) 'streamId': streamId,
    if (httpHeaders.isNotEmpty) 'httpHeaders': httpHeaders,
    if (catchupSource != null) 'catchupSource': catchupSource,
    if (catchupDays != null) 'catchupDays': catchupDays,
    if (catchupType != null) 'catchupType': catchupType,
  };

  factory Channel.fromJson(Map<String, dynamic> j) => Channel(
    name: '${j['name'] ?? 'Canal'}',
    url: '${j['url']}',
    logo: j['logo']?.toString(),
    group: j['group']?.toString(),
    tvgId: j['tvgId']?.toString(),
    number: (j['number'] as num?)?.toInt(),
    playlistId: j['playlistId']?.toString(),
    cmd: j['cmd']?.toString(),
    streamId: j['streamId']?.toString(),
    httpHeaders: ((j['httpHeaders'] as Map?) ?? const {}).map(
      (k, v) => MapEntry('$k', '$v'),
    ),
    catchupSource: j['catchupSource']?.toString(),
    catchupDays: (j['catchupDays'] as num?)?.toInt(),
    catchupType: j['catchupType']?.toString(),
  );
}

/// Chave/esporte cacheados por identidade: rebuild da lista
/// não remonta regex nem renormaliza nome de milhares de canais.
final _channelKeyCache = Expando<String>('channelKey');
final _channelSportsCache = Expando<bool>('channelSports');

/// Esportes é categoria agregadora automática (além de Todos/
/// Favoritos): junta canais de esporte espalhados pelas pastas
/// da lista, reconhecidos pelo grupo ou pelo nome — a lista do
/// usuário nem sempre tem uma pasta "Esportes" arrumada.
bool channelLooksSports(Channel c) =>
    _channelSportsCache[c] ??= _channelLooksSports(c);

bool _channelLooksSports(Channel c) {
  if (c.isSports) return true;
  String norm(String v) {
    const accents = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'é': 'e',
      'ê': 'e',
      'í': 'i',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ú': 'u',
      'ç': 'c',
    };
    final buf = StringBuffer(' ');
    for (final ch in v.toLowerCase().split('')) {
      final x = accents[ch] ?? ch;
      buf.write(RegExp(r'[a-z0-9]').hasMatch(x) ? x : ' ');
    }
    return '${buf.toString().replaceAll(RegExp(r'\s+'), ' ')} ';
  }

  final text = norm('${c.group ?? ''} ${c.name}');
  const words = [
    'esporte',
    'esportes',
    'sport',
    'sports',
    'futebol',
    'football',
    'soccer',
    'basquete',
    'basketball',
    'volei',
    'volleyball',
    'tenis',
    'tennis',
    'golfe',
    'golf',
    'corrida',
    'racing',
    'motorsport',
    'formula 1',
    'motogp',
    'moto gp',
    'ufc',
    'mma',
    'boxe',
    'boxing',
    'luta',
    'olimp',
    'olympic',
    'espn',
    'sportv',
    'premiere',
    'dazn',
    'bein',
    'nba',
    'nfl',
    'mlb',
    'nhl',
    'f1',
    'champions',
    'libertadores',
    'brasileirao',
  ];
  return words.any((w) => text.contains(' $w ') || text.contains(' $w'));
}

/// ---------- Mescla do mesmo canal (variantes) ----------
///
/// O mesmo canal aparece repetido nas listas/extensões como
/// variantes de qualidade, codec e fonte ("Pluto TV Esporte",
/// "Pluto TV Esporte Full HD", "Pluto TV Esporte 4K",
/// "Pluto TV Esporte H265", o mesmo canal de outra extensão).
/// Igual à página de mídia que mescla Simkl/TMDB/AniList, a
/// lista mostra UM canal só: as variantes viram a fila de
/// tentativa — se a primeira fonte cair, o player desce pra
/// próxima do mesmo canal sozinho. Resolução acima do teto
/// do aparelho fica fora da fila (e canal só com variante
/// acima do teto some da lista) enquanto as opções
/// avançadas estiverem desligadas; ligando o avançado, a
/// pessoa libera qualidade maior na mão, mesmo desenho do
/// teto das fontes de episódio (Leandro, 25/12/2026).

/// Tokens de variante que não fazem parte do nome do canal:
/// qualidade, codec e selos de lista. Número do canal NÃO é
/// token ("Esporte 2" é outro canal, não variante).
final _variantToken = RegExp(
  r'\b(2160p?|1440p?|1080[pi]?|720[pi]?|576[pi]?|540[pi]?|480[pi]?|'
  r'360[pi]?|270[pi]?|240[pi]?|4k|2k|uhd|qhd|fhd|full[ -]?hd|hd|sd|'
  r'ultra[ -]?hd|h\.?26[45]|x26[45]|hevc|avc|av1|vp9|vp8|10[ -]?bit|'
  r'hdr10\+?|hdr|dolby[ -]?vision|raw|backup|alternativo|alt)\b',
  caseSensitive: false,
);

String _stripAccentsLower(String v) {
  const accents = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };
  final buf = StringBuffer();
  for (final ch in v.toLowerCase().split('')) {
    buf.write(accents[ch] ?? ch);
  }
  return buf.toString();
}

/// Nome base normalizado do canal, sem os tokens de variante
/// nem selos entre colchetes/parênteses: é a identidade da
/// mescla entre listas e extensões.
String channelBaseName(String name) {
  var t = _stripAccentsLower(name);
  t = t.replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ');
  t = t.replaceAll(_variantToken, ' ');
  t = t.replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Nome exibido do canal mesclado: o nome da variante sem os
/// tokens de qualidade/codec, preservando a caixa original.
String channelDisplayName(String name) {
  var t = name.replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ');
  t = t.replaceAll(_variantToken, ' ');
  t = t.replaceAll(RegExp(r'[\s\-–—|:·]+$'), '');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.isEmpty ? name.trim() : t;
}

/// Altura declarada da variante pelo nome (0 = não declara).
int channelVariantHeight(Channel c) => detectSourceQuality(c.name).height;

/// Codec de vídeo declarado da variante como MIME (null =
/// não declara; desconhecido nunca condena).
String? channelVariantCodecMime(Channel c) {
  final t = _stripAccentsLower(c.name);
  if (RegExp(r'\b(h\.?265|x265|hevc)\b').hasMatch(t)) return 'video/hevc';
  if (RegExp(r'\bav1\b').hasMatch(t)) return 'video/av01';
  if (RegExp(r'\bvp9\b').hasMatch(t)) return 'video/x-vnd.on2.vp9';
  if (RegExp(r'\b(h\.?264|x264|avc)\b').hasMatch(t)) return 'video/avc';
  return null;
}

/// Selo de país/idioma do canal: `[BR]`/`(US)` no nome ou
/// sufixo do tvg-id (`.br`, `@US`, `-pt`). Sem isso
/// "HBO [BR]" e "HBO [US]" mesclavam e o fallback trocava
/// o conteúdo de país no meio do vídeo.
String? channelLocaleSeal(Channel c) {
  for (final m in RegExp(r'[\[\(]([^\]\)]+)[\]\)]').allMatches(c.name)) {
    final inside = _stripAccentsLower(m.group(1)!).trim();
    if (RegExp(r'^[a-z]{2,3}$').hasMatch(inside)) return inside;
    final named = RegExp(
      r'\b(brasil|brazil|portugal|espana|spain|mexico|argentina|usa|eua)\b',
    ).firstMatch(inside);
    if (named != null) return named.group(1);
  }
  final tvg = (c.tvgId ?? '').trim().toLowerCase();
  final suffix = RegExp(r'[.@_-]([a-z]{2,3})$').firstMatch(tvg);
  if (suffix != null) return suffix.group(1);
  return null;
}

/// Chave de mescla: nome base + selo de país/idioma quando
/// existe; tvg-id inteiro só desempata nome base vazio
/// (usar o id inteiro separaria a mesma variante com e sem
/// tvg-id em canais diferentes).
String channelMergeKey(Channel c) {
  final base = channelBaseName(c.name);
  if (base.isNotEmpty) {
    final seal = channelLocaleSeal(c);
    return seal == null ? 'nome:$base' : 'nome:$base|$seal';
  }
  final tvg = (c.tvgId ?? '').trim().toLowerCase();
  return tvg.isNotEmpty ? 'id:$tvg' : 'key:${c.key}';
}

/// Mescla [channels] em um representante por canal, com as
/// variantes utilizáveis em [Channel.mergedVariants] na
/// ordem de tentativa da hierarquia configurada
/// (agrupamento estrito idioma/qualidade/sinal pelo nome da
/// variante), codec pesado por último em TV por segurança e
/// ordem original da lista como desempate estável.
///
/// Teto: variante com altura conhecida acima de
/// [ceilingHeight] fica fora da fila enquanto
/// [advancedUnlocked] é falso; canal cujas variantes estão
/// TODAS acima do teto some da lista (avançado ligado
/// devolve). Altura desconhecida nunca é cortada. Codec sem
/// decoder no aparelho ([caps] conhecido) vai pro fim da
/// fila, não pra fora — se for a única variante, o erro do
/// player nomeia o problema em vez de o canal sumir calado.
List<Channel> mergeChannelVariants(
  List<Channel> channels, {
  int ceilingHeight = 0,
  bool advancedUnlocked = false,
  bool preferLightCodec = false,
  Set<String>? supportedCodecMimes,
  List<SourceCriterion> hierarchy = defaultSourceHierarchy,
  String? languagePrimary = 'pt',
  String? languageSecondary,
}) {
  final groups = <String, List<(int, Channel)>>{};
  for (var i = 0; i < channels.length; i++) {
    groups.putIfAbsent(channelMergeKey(channels[i]), () => []).add((
      i,
      channels[i],
    ));
  }
  bool aboveCeiling(Channel c) =>
      !advancedUnlocked &&
      ceilingHeight > 0 &&
      channelVariantHeight(c) > ceilingHeight;
  int codecRank(Channel c) {
    if (!preferLightCodec) return 0;
    return switch (channelVariantCodecMime(c)) {
      'video/avc' => 0,
      null => 1,
      'video/hevc' => 2,
      'video/x-vnd.on2.vp9' => 3,
      _ => 4,
    };
  }

  final out = <Channel>[];
  for (final group in groups.values) {
    final usable = [
      for (final e in group)
        if (!aboveCeiling(e.$2)) e,
    ];
    // Todas acima do teto: o canal some até o avançado liberar.
    if (usable.isEmpty) continue;
    bool unsupported(Channel c) {
      final mime = channelVariantCodecMime(c);
      return mime != null &&
          supportedCodecMimes != null &&
          supportedCodecMimes.isNotEmpty &&
          !supportedCodecMimes.contains(mime);
    }

    StreamSource asSource(Channel c) => StreamSource(
      addonId: c.addonId ?? c.playlistId ?? 'canais',
      addonName: c.group ?? 'Canais',
      name: c.name,
      title: c.group,
      url: c.url,
    );
    usable.sort((a, b) {
      final bySupport = (unsupported(a.$2) ? 1 : 0).compareTo(
        unsupported(b.$2) ? 1 : 0,
      );
      if (bySupport != 0) return bySupport;
      if (preferLightCodec) {
        final byHeavy = (codecRank(a.$2) >= 2 ? 1 : 0).compareTo(
          codecRank(b.$2) >= 2 ? 1 : 0,
        );
        if (byHeavy != 0) return byHeavy;
      }
      final byHierarchy = compareSourcesByHierarchy(
        asSource(a.$2),
        asSource(b.$2),
        hierarchy: hierarchy,
        languagePrimary: languagePrimary,
        languageSecondary: languageSecondary,
      );
      if (byHierarchy != 0) return byHierarchy;
      final byCodec = codecRank(a.$2).compareTo(codecRank(b.$2));
      if (byCodec != 0) return byCodec;
      return a.$1.compareTo(b.$1);
    });
    final variants = [for (final e in usable) e.$2];
    final rep = variants.first;
    if (variants.length == 1) {
      // Nome limpo também na variante única que sobrou do
      // teto, sem mudar a identidade (keyOverride).
      final display = channelDisplayName(rep.name);
      out.add(
        display == rep.name
            ? rep
            : Channel(
                name: display,
                url: rep.url,
                logo: rep.logo,
                group: rep.group,
                tvgId: rep.tvgId,
                number: rep.number,
                playlistId: rep.playlistId,
                cmd: rep.cmd,
                streamId: rep.streamId,
                httpHeaders: rep.httpHeaders,
                catchupSource: rep.catchupSource,
                catchupDays: rep.catchupDays,
                catchupType: rep.catchupType,
                addonId: rep.addonId,
                sourceType: rep.sourceType,
                sourceId: rep.sourceId,
                isSports: rep.isSports,
                mergedVariants: variants,
                keyOverride: rep.key,
              ),
      );
      continue;
    }
    String? firstLogo;
    String? firstTvg;
    int? firstNumber;
    for (final v in variants) {
      firstLogo ??= (v.logo?.isNotEmpty ?? false) ? v.logo : null;
      firstTvg ??= (v.tvgId?.isNotEmpty ?? false) ? v.tvgId : null;
      if (v.number != null &&
          (firstNumber == null || v.number! < firstNumber)) {
        firstNumber = v.number;
      }
    }
    out.add(
      Channel(
        name: channelDisplayName(rep.name),
        url: rep.url,
        logo: firstLogo,
        group: rep.group,
        tvgId: firstTvg,
        number: firstNumber,
        playlistId: rep.playlistId,
        cmd: rep.cmd,
        streamId: rep.streamId,
        httpHeaders: rep.httpHeaders,
        catchupSource: rep.catchupSource,
        catchupDays: rep.catchupDays,
        catchupType: rep.catchupType,
        addonId: rep.addonId,
        sourceType: rep.sourceType,
        sourceId: rep.sourceId,
        isSports: variants.any((v) => v.isSports),
        mergedVariants: variants,
        keyOverride: rep.key,
      ),
    );
  }
  return out;
}

/// ---------- Mescla de categorias equivalentes ----------
///
/// Cada lista/extensão nomeia a pasta do seu jeito:
/// "Esportes", "ESPORTES", "Esporte", "Sports", "[BR] Filmes",
/// "BR | Movies", "Filmes HD". Na tela é UMA categoria só,
/// igual ao canal mesclado (Leandro, 25/12/2026). A chave
/// normaliza caixa/acento/selo e traduz sinônimo conhecido;
/// categoria desconhecida mescla só com a grafia equivalente
/// dela mesma, sem inventar parentesco.

const _categorySynonyms = <String, String>{
  'esporte': 'esportes',
  'esportes': 'esportes',
  'sport': 'esportes',
  'sports': 'esportes',
  'futebol': 'esportes',
  'filme': 'filmes',
  'filmes': 'filmes',
  'movie': 'filmes',
  'movies': 'filmes',
  'cinema': 'filmes',
  'serie': 'series',
  'series': 'series',
  'tv shows': 'series',
  'shows': 'series',
  'infantil': 'infantil',
  'kids': 'infantil',
  'criancas': 'infantil',
  'desenho': 'desenhos',
  'desenhos': 'desenhos',
  'animacao': 'desenhos',
  'noticia': 'noticias',
  'noticias': 'noticias',
  'news': 'noticias',
  'jornalismo': 'noticias',
  'musica': 'musica',
  'music': 'musica',
  'documentario': 'documentarios',
  'documentarios': 'documentarios',
  'documentary': 'documentarios',
  'documentaries': 'documentarios',
  'aberto': 'abertos',
  'abertos': 'abertos',
  'variedade': 'variedades',
  'variedades': 'variedades',
  'variety': 'variedades',
  'religioso': 'religiosos',
  'religiosos': 'religiosos',
  'adulto': 'adultos',
  'adultos': 'adultos',
  'adult': 'adultos',
  'destaque': 'destaques',
  'destaques': 'destaques',
  'highlight': 'destaques',
  'highlights': 'destaques',
  'featured': 'destaques',
  'em alta': 'destaques',
  'humor': 'humor',
  'comedia': 'humor',
  'comedy': 'humor',
  'acao': 'acao',
  'action': 'acao',
  'terror': 'terror',
  'horror': 'terror',
  'romance': 'romance',
  'drama': 'drama',
  'anime': 'anime',
  'animes': 'anime',
  'cultura': 'cultura',
  'culture': 'cultura',
  'ciencia': 'ciencia',
  'science': 'ciencia',
  'natureza': 'natureza',
  'nature': 'natureza',
  'viagem': 'viagens',
  'viagens': 'viagens',
  'travel': 'viagens',
  'culinaria': 'culinaria',
  'cooking': 'culinaria',
  'food': 'culinaria',
  'children': 'infantil',
  'child': 'infantil',
  'geral': 'geral',
  'general': 'geral',
  'aberta': 'abertos',
  'broadcast': 'abertos',
  'news 24': 'noticias',
  '24h': 'noticias',
  '24 horas': 'noticias',
};

const _categoryLabels = <String, String>{
  'esportes': 'Esportes',
  'filmes': 'Filmes',
  'series': 'Séries',
  'infantil': 'Infantil',
  'desenhos': 'Desenhos',
  'noticias': 'Notícias',
  'musica': 'Música',
  'documentarios': 'Documentários',
  'abertos': 'Abertos',
  'variedades': 'Variedades',
  'religiosos': 'Religiosos',
  'adultos': 'Adultos',
  'destaques': 'Destaques',
  'humor': 'Humor',
  'acao': 'Ação',
  'terror': 'Terror',
  'romance': 'Romance',
  'drama': 'Drama',
  'anime': 'Anime',
  'cultura': 'Cultura',
  'ciencia': 'Ciência',
  'natureza': 'Natureza',
  'viagens': 'Viagens',
  'culinaria': 'Culinária',
  'geral': 'Geral',
};

/// Chave da categoria mesclada a partir do grupo cru da
/// lista/extensão. Vazia = sem categoria.
String channelCategoryKey(String? group) {
  if (group == null || group.trim().isEmpty) return '';
  var t = _stripAccentsLower(group);
  // Selo de país/fonte no começo: "[BR] Filmes", "BR | Filmes",
  // "PT - Filmes". Só prefixo curto conhecido, pra não comer
  // nome de verdade ("TV Filmes" continua tv filmes).
  t = t.replaceAll(RegExp(r'^\s*[\[\(][^\]\)]*[\]\)]\s*'), '');
  t = t.replaceAll(
    RegExp(r'^\s*(br|pt|us|uk|es|mx|ar|latam|brazil|brasil)\s*[-|:·]\s*'),
    '',
  );
  t = t.replaceAll(_variantToken, ' ');
  t = t.replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return '';
  final exact = _categorySynonyms[t];
  if (exact != null) return exact;
  // Dicionário dentro do nome da pasta: cada fonte organiza do
  // seu jeito ("FonteX Destaques", "Pluto TV Documentários",
  // "Movies", "Kids", "Music") e o intuito é o mesmo. A
  // categoria conhecida costuma vir no fim, depois do nome da
  // fonte; a palavra/frase conhecida no fim manda. Sem palavra
  // conhecida, a pasta mescla só com a grafia equivalente.
  final tokens = t.split(' ');
  // Só no fim: "Anime & Geek" é categoria própria, não vira
  // só Anime porque a primeira palavra é conhecida.
  if (tokens.length >= 2) {
    final phrase =
        _categorySynonyms['${tokens[tokens.length - 2]} ${tokens.last}'];
    if (phrase != null) return phrase;
  }
  return _categorySynonyms[tokens.last] ?? t;
}

/// Rótulo exibido da categoria mesclada.
String channelCategoryLabel(String key, {String? fallback}) =>
    _categoryLabels[key] ?? fallback ?? key;

/// Categorias mescladas presentes em [channels], na ordem
/// alfabética do rótulo, com contagem de canais (mesclado
/// conta uma vez, mesmo com variantes em pastas diferentes).
List<({String key, String label, int count})> mergedChannelCategories(
  List<Channel> channels,
) {
  final counts = <String, int>{};
  final labels = <String, String>{};
  for (final c in channels) {
    final keys = <String>{};
    for (final v in [c, ...c.mergedVariants]) {
      final key = channelCategoryKey(v.group);
      if (key.isEmpty) continue;
      keys.add(key);
      labels.putIfAbsent(
        key,
        () => channelCategoryLabel(key, fallback: v.group!.trim()),
      );
    }
    for (final key in keys) {
      counts[key] = (counts[key] ?? 0) + 1;
    }
  }
  final out = [
    for (final e in counts.entries)
      (key: e.key, label: labels[e.key]!, count: e.value),
  ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  return out;
}

/// O canal (ou qualquer variante dele) pertence à categoria?
bool channelInCategory(Channel c, String categoryKey) =>
    channelCategoryKey(c.group) == categoryKey ||
    c.mergedVariants.any((v) => channelCategoryKey(v.group) == categoryKey);

/// O canal mesclado visto de UMA fonte só: representante e
/// fila de fallback só com as variantes daquela fonte, e as
/// categorias dele são as pastas daquela fonte. Em Todos vale
/// o mesclado inteiro (fallback dança entre fontes); clicando
/// numa fonte, a pessoa vê os canais e as categorias só dela
/// (Leandro, 25/12/2026). Null = a fonte não tem esse canal.
Channel? channelForSource(Channel c, String sourceKey) {
  final variants = [
    for (final v in c.mergedVariants.isEmpty ? [c] : c.mergedVariants)
      if (v.sourceKey == sourceKey) v,
  ];
  if (variants.isEmpty) return null;
  if (variants.length == c.mergedVariants.length && c.sourceKey == sourceKey) {
    return c;
  }
  final rep = variants.first;
  return Channel(
    name: channelDisplayName(rep.name),
    url: rep.url,
    logo: (rep.logo?.isNotEmpty ?? false) ? rep.logo : c.logo,
    group: rep.group,
    tvgId: rep.tvgId ?? c.tvgId,
    number: rep.number ?? c.number,
    playlistId: rep.playlistId,
    cmd: rep.cmd,
    streamId: rep.streamId,
    httpHeaders: rep.httpHeaders,
    catchupSource: rep.catchupSource,
    catchupDays: rep.catchupDays,
    catchupType: rep.catchupType,
    addonId: rep.addonId,
    sourceType: rep.sourceType,
    sourceId: rep.sourceId,
    isSports: variants.any((v) => v.isSports),
    mergedVariants: variants,
    keyOverride: rep.key,
  );
}

Channel? _channelOrNull(Map<dynamic, dynamic> e) {
  try {
    return Channel.fromJson(e.cast<String, dynamic>());
  } catch (_) {
    return null;
  }
}

class ChannelPlaylist {
  const ChannelPlaylist({
    required this.id,
    required this.name,
    required this.channels,
    this.sourceUrl,
    this.kind = 'm3u',
    this.server,
    this.username,
    this.password,
    this.mac,
  });
  final String id;
  final String name;
  final List<Channel> channels;
  final String? sourceUrl;

  /// 'm3u' | 'xtream' | 'stalker'. Credenciais ficam SÓ no aparelho
  /// (shared_preferences local), nunca no Git nem em log.
  final String kind;
  final String? server;
  final String? username;
  final String? password;
  final String? mac;

  String get kindLabel => switch (kind) {
    'xtream' => 'Xtream',
    'stalker' => 'Stalker',
    _ => 'M3U',
  };

  /// Origem sem vazar credencial na tela.
  String get originLabel {
    if (kind == 'xtream') return '$kindLabel · ${server ?? ''}';
    if (kind == 'stalker') return '$kindLabel · ${server ?? ''}';
    return sourceUrl ?? kindLabel;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (sourceUrl != null) 'sourceUrl': sourceUrl,
    'kind': kind,
    if (server != null) 'server': server,
    if (username != null) 'username': username,
    if (password != null) 'password': password,
    if (mac != null) 'mac': mac,
    'channels': channels.map((c) => c.toJson()).toList(),
  };

  factory ChannelPlaylist.fromJson(Map<String, dynamic> j) => ChannelPlaylist(
    id: '${j['id']}',
    name: '${j['name'] ?? 'Lista'}',
    sourceUrl: j['sourceUrl']?.toString(),
    kind: '${j['kind'] ?? 'm3u'}',
    server: j['server']?.toString(),
    username: j['username']?.toString(),
    password: j['password']?.toString(),
    mac: j['mac']?.toString(),
    // Item a item: um canal malformado não derruba a lista toda.
    channels: [
      for (final e in ((j['channels'] as List?) ?? const []).whereType<Map>())
        ?_channelOrNull(e),
    ],
  );
}

/// URL de EPG declarada no cabeçalho da lista
/// (#EXTM3U x-tvg-url="..." / url-tvg / tvg-url): listas do
/// GitHub (Pluto e afins) já trazem o XMLTV ali — ignorar
/// isso deixava a grade vazia até o usuário colar na mão.
String? parseM3uEpgUrl(String body) {
  for (final raw in const LineSplitter().convert(body)) {
    final line = raw.trim();
    if (!line.startsWith('#EXTM3U')) continue;
    for (final m in RegExp(
      r"""([\w-]+)\s*=\s*"([^"]+)"|([\w-]+)\s*=\s*'([^']+)'""",
    ).allMatches(line)) {
      final key = (m.group(1) ?? m.group(3) ?? '').toLowerCase();
      if (key == 'x-tvg-url' || key == 'url-tvg' || key == 'tvg-url') {
        // Pode vir mais de uma separada por vírgula: a primeira.
        return (m.group(2) ?? m.group(4) ?? '').split(',').first.trim();
      }
    }
    return null;
  }
  return null;
}

/// Bytes -> texto, descompactando gzip quando é o caso: XMLTV
/// do GitHub costuma vir .xml.gz e lista M3U também aparece
/// como .m3u.gz; decodificar gzip como UTF-8 gerava lixo e
/// grade/lista vazia sem erro nenhum. Detecta pela assinatura
/// 1f 8b (não confia na extensão da URL).
String decodeGzipTextBytes(List<int> bytes) {
  final gzipped = bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;
  final raw = gzipped ? GZipCodec().decode(bytes) : bytes;
  return utf8.decode(raw, allowMalformed: true);
}

String decodeEpgBytes(List<int> bytes) => decodeGzipTextBytes(bytes);

/// Validade do token embutido na URL do canal (listas geradas
/// tipo Pluto: `...master.m3u8?...&jwt=...`, JWT com `exp` de
/// ~24 h). Sem token ou sem `exp` legível: null (não dá pra
/// saber — quem decide é a tentativa de tocar).
DateTime? channelTokenExpiry(String url) {
  final jwt = Uri.tryParse(url)?.queryParameters['jwt'];
  if (jwt == null) return null;
  final parts = jwt.split('.');
  if (parts.length < 2) return null;
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final exp = (jsonDecode(payload) as Map)['exp'];
    if (exp is num) {
      return DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
    }
  } catch (_) {}
  return null;
}

/// Token vencido ou vencendo (margem de 2 min): tocar assim é
/// 401 na certa — a lista precisa ser rebuscada antes.
bool channelTokenExpired(String url, {DateTime? now}) {
  final expiry = channelTokenExpiry(url);
  if (expiry == null) return false;
  return expiry.isBefore(
    (now ?? DateTime.now()).add(const Duration(minutes: 2)),
  );
}

/// ID do canal numa URL de stitcher da Pluto TV
/// (`.../stitch/hls/channel/<id>/master.m3u8?...`), ou null se
/// não for Pluto. Listas geradas (GitHub e afins) embutem UMA
/// sessão compartilhada pra todos os canais, gerada com IP de
/// outra cidade (o JWT carrega `clientIP`): tocar de outro IP/
/// aparelho invalida a sessão no meio (401 na recarga da
/// playlist, tela preta com spinner) — foi o canal do Leandro
/// que nunca abria, enquanto o EPG (arquivo estático) vinha.
String? plutoChannelId(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.host.endsWith('pluto.tv')) return null;
  final seg = uri.pathSegments;
  final i = seg.indexOf('channel');
  if (i < 0 || i + 1 >= seg.length || seg[i + 1].isEmpty) return null;
  if (!uri.path.endsWith('master.m3u8')) return null;
  return seg[i + 1];
}

/// URL de reprodução Pluto com a sessão DO PRÓPRIO aparelho
/// (stitcherParams + token vindos do boot.pluto.tv, como o
/// player web oficial faz): IP/região reais do usuário, sessão
/// só dele. Nada de lista embutida — só reescreve a URL do
/// canal que o usuário já adicionou.
String buildPlutoStreamUrl(
  String channelId,
  String stitcherParams,
  String sessionToken,
) {
  return 'https://ipv4.pluto.tv/api/tn/video/playout/v2/stitch/hls/'
      'channel/$channelId/master.m3u8?$stitcherParams&jwt=$sessionToken'
      '&quality=720p&deviceMake=chrome&deviceType=web&deviceModel=web'
      '&deviceVersion=133.0.0&architecture=x86_64&buildVersion=1.0.0'
      '&includeExtendedEvents=true&masterJWTPassthrough=true';
}

int _firstCommaOutsideQuotes(String line) {
  String? quote;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quote != null) {
      if (ch == quote) quote = null;
    } else if (ch == '"' || ch == "'") {
      quote = ch;
    } else if (ch == ',') {
      return i;
    }
  }
  return -1;
}

/// Atributos de catch-up do #EXTINF, nos nomes que as listas
/// usam de verdade: catchup-source (template), catchup-days
/// (janela), catchup-type e o catchup= do Kodi — que ora é o
/// tipo ("default", "append", "flussonic", "xtream"), ora é o
/// número de dias ("7"). Apelidos defensivos: catchup_source/
/// catchup_days com underline, archive-days e tvg-rec (dias).
({String? source, int? days, String? type}) _catchupAttrs(
  Map<String, String> attrs,
) {
  String? text(String key) {
    final v = attrs[key]?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  var days = int.tryParse(
    text('catchup-days') ??
        text('catchup_days') ??
        text('archive-days') ??
        text('tvg-rec') ??
        '',
  );
  var type = text('catchup-type') ?? text('catchup_type');
  final catchup = text('catchup');
  if (catchup != null) {
    final asDays = int.tryParse(catchup);
    if (asDays != null) {
      days ??= asDays;
    } else {
      type ??= catchup;
    }
  }
  return (
    source: text('catchup-source') ?? text('catchup_source'),
    days: (days != null && days > 0) ? days : null,
    type: type?.toLowerCase(),
  );
}

/// Parse M3U/M3U8: #EXTINF com tvg-id, tvg-logo, group-title,
/// tvg-chno; nome depois da vírgula; URL na linha seguinte.
List<Channel> parseM3u(String body) {
  final channels = <Channel>[];
  Map<String, String> attrs = {};
  var headers = <String, String>{};
  var name = '';
  for (final raw in const LineSplitter().convert(body)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF')) {
      // Atributos com aspas duplas ou simples.
      attrs = {
        for (final m in RegExp(
          r"""([\w-]+)\s*=\s*"([^"]*)"|([\w-]+)\s*=\s*'([^']*)'""",
        ).allMatches(line))
          (m.group(1) ?? m.group(3))!.toLowerCase():
              m.group(2) ?? m.group(4) ?? '',
      };
      // Nome = depois da PRIMEIRA vírgula fora de aspas: vírgula
      // dentro de atributo não separa, e nome com vírgula
      // ("Filme, Parte 2") não é cortado.
      final comma = _firstCommaOutsideQuotes(line);
      name = comma >= 0 ? line.substring(comma + 1).trim() : '';
      if (name.isEmpty) name = attrs['tvg-name'] ?? 'Canal';
    } else if (line.startsWith('#EXTVLCOPT:')) {
      // #EXTVLCOPT:http-user-agent=... / http-referrer=...
      final opt = line.substring('#EXTVLCOPT:'.length);
      final eq = opt.indexOf('=');
      if (eq > 0) {
        final key = opt.substring(0, eq).trim().toLowerCase();
        final value = opt.substring(eq + 1).trim();
        if (key == 'http-user-agent') headers['User-Agent'] = value;
        if (key == 'http-referrer' || key == 'http-referer') {
          headers['Referer'] = value;
        }
      }
      continue;
    } else if (line.startsWith('#')) {
      continue;
    } else {
      // Sufixo comum em listas IPTV: url|User-Agent=...&Referer=...
      var url = line;
      final pipe = line.indexOf('|');
      if (pipe > 0) {
        url = line.substring(0, pipe);
        for (final part in line.substring(pipe + 1).split('&')) {
          final eq = part.indexOf('=');
          if (eq > 0) {
            final rawValue = part.substring(eq + 1).trim();
            try {
              headers[part.substring(0, eq).trim()] = Uri.decodeComponent(
                rawValue,
              );
            } catch (_) {
              // % inválido num canal não aborta a lista inteira.
              headers[part.substring(0, eq).trim()] = rawValue;
            }
          }
        }
      }
      final catchup = _catchupAttrs(attrs);
      channels.add(
        Channel(
          name: name.isEmpty ? 'Canal ${channels.length + 1}' : name,
          url: url,
          logo: attrs['tvg-logo'],
          group: attrs['group-title'],
          tvgId: attrs['tvg-id'],
          number: int.tryParse(
            attrs['tvg-chno'] ?? attrs['channel-number'] ?? '',
          ),
          httpHeaders: headers,
          catchupSource: catchup.source,
          catchupDays: catchup.days,
          catchupType: catchup.type,
        ),
      );
      attrs = {};
      headers = {};
      name = '';
    }
  }
  return channels;
}

class EpgProgramme {
  const EpgProgramme({
    required this.channelId,
    required this.start,
    required this.stop,
    required this.title,
  });
  final String channelId;
  final DateTime start;
  final DateTime stop;
  final String title;
}

/// EPG XMLTV opcional (URL do usuário). Parse enxuto por regex —
/// sem dependência de XML, pensando na TV de 1 GB.
class Epg {
  const Epg(this.byChannel);
  final Map<String, List<EpgProgramme>> byChannel;

  static DateTime? _date(String raw) {
    // 20261214203000 -0300 | 202612142030 (HHMM, sem segundos)
    // | sem fuso = horário LOCAL de quem gerou o arquivo (não
    // UTC: tratar como UTC deslocava a grade inteira).
    final m = RegExp(
      r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?'
      r'\s*([+-]\d{2}:?\d{2})?',
    ).firstMatch(raw.trim());
    if (m == null) return null;
    final parts = [
      for (var i = 1; i <= 5; i++) int.parse(m.group(i)!),
      int.parse(m.group(6) ?? '0'),
    ];
    final tz = m.group(7);
    if (tz == null) {
      return DateTime(
        parts[0],
        parts[1],
        parts[2],
        parts[3],
        parts[4],
        parts[5],
      );
    }
    final digits = tz.replaceAll(':', '');
    final sign = digits.startsWith('-') ? -1 : 1;
    final off = Duration(
      hours: int.parse(digits.substring(1, 3)),
      minutes: int.parse(digits.substring(3, 5)),
    );
    return DateTime.utc(
      parts[0],
      parts[1],
      parts[2],
      parts[3],
      parts[4],
      parts[5],
    ).subtract(off * sign).toLocal();
  }

  static String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .trim();

  /// Chave de casamento sem acento/caixa/pontuação:
  /// "Pluto TV Ação!" casa com "pluto tv acao".
  static String matchKey(String s) {
    const accents = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
      'ñ': 'n',
    };
    final lower = s.toLowerCase();
    final buf = StringBuffer();
    for (final ch in lower.split('')) {
      final c = accents[ch] ?? ch;
      if (RegExp(r'[a-z0-9]').hasMatch(c)) buf.write(c);
    }
    return buf.toString();
  }

  factory Epg.parse(String xml) {
    final byChannel = <String, List<EpgProgramme>>{};
    // Nome de exibição -> id, pra casar com tvg-id ou nome do canal.
    final aliases = <String, String>{};
    for (final m in RegExp(
      r"""<channel\s+id=(?:"([^"]+)"|'([^']+)')[^>]*>(.*?)</channel>""",
      dotAll: true,
    ).allMatches(xml)) {
      final id = (m.group(1) ?? m.group(2))!;
      aliases[id.toLowerCase()] = id;
      aliases[matchKey(id)] = id;
      for (final d in RegExp(
        r'<display-name[^>]*>([^<]*)</display-name>',
      ).allMatches(m.group(3)!)) {
        final name = _unescape(d.group(1)!);
        aliases[name.toLowerCase()] = id;
        aliases[matchKey(name)] = id;
      }
    }
    for (final m in RegExp(
      r'<programme\s+([^>]*)>(.*?)</programme>',
      dotAll: true,
    ).allMatches(xml)) {
      final attrs = {
        for (final a in RegExp(r'(\w+)="([^"]*)"').allMatches(m.group(1)!))
          a.group(1)!: a.group(2)!,
      };
      final start = _date(attrs['start'] ?? '');
      final stop = _date(attrs['stop'] ?? '');
      final channel = attrs['channel'];
      if (start == null || stop == null || channel == null) continue;
      final titleMatch = RegExp(
        r'<title[^>]*>(?:<!\[CDATA\[(.*?)\]\]>|([^<]*))</title>',
        dotAll: true,
      ).firstMatch(m.group(2)!);
      final title = titleMatch?.group(1) ?? titleMatch?.group(2);
      byChannel
          .putIfAbsent(channel, () => [])
          .add(
            EpgProgramme(
              channelId: channel,
              start: start,
              stop: stop,
              title: _unescape(title ?? ''),
            ),
          );
    }
    // Apelidos viram chaves apontando pra mesma lista.
    for (final e in aliases.entries) {
      final list = byChannel[e.value];
      if (list != null) byChannel.putIfAbsent(e.key, () => list);
    }
    for (final list in byChannel.values) {
      list.sort((a, b) => a.start.compareTo(b.start));
    }
    return Epg(byChannel);
  }

  List<EpgProgramme>? _listFor(Channel channel) =>
      byChannel[channel.tvgId] ??
      byChannel[channel.tvgId?.toLowerCase()] ??
      byChannel[channel.name.toLowerCase()] ??
      byChannel[matchKey(channel.tvgId ?? '')] ??
      byChannel[matchKey(channel.name)];

  /// Grade do canal de agora em diante (coluna de horários).
  List<EpgProgramme> programmesFor(Channel channel, {int limit = 30}) {
    final list = _listFor(channel);
    if (list == null) return const [];
    final now = DateTime.now();
    return [
      for (final p in list)
        if (p.stop.isAfter(now)) p,
    ].take(limit).toList();
  }

  /// Agora e a seguir de um canal (casa por tvg-id ou nome).
  ({EpgProgramme? now, EpgProgramme? next}) nowNext(Channel channel) {
    final list = _listFor(channel);
    if (list == null) return (now: null, next: null);
    final now = DateTime.now();
    EpgProgramme? current;
    EpgProgramme? next;
    for (final p in list) {
      if (!now.isBefore(p.start) && now.isBefore(p.stop)) current = p;
      if (p.start.isAfter(now)) {
        next = p;
        break;
      }
    }
    return (now: current, next: next);
  }

  /// Programas que já começaram (o de agora incluso, pra
  /// "voltar ao início"), do mais recente pro mais antigo —
  /// é a lista que alimenta o catch-up. [now] injetável pra
  /// teste; a janela de dias quem filtra é o catch-up.
  List<EpgProgramme> pastProgrammesFor(
    Channel channel, {
    int limit = 30,
    DateTime? now,
  }) {
    final list = _listFor(channel);
    if (list == null) return const [];
    final at = now ?? DateTime.now();
    return [
      for (final p in list.reversed)
        if (p.start.isBefore(at)) p,
    ].take(limit).toList();
  }
}

/// ---------- Catch-up (voltar no tempo num programa passado) ----------
///
/// API pura, sem rede: monta a URL do arquivo a partir do que
/// a fonte declarou no canal. Sem declaração (catchup-source/
/// catchup-days/catchup-type no M3U, tv_archive no Xtream),
/// devolve null — URL com cara de Xtream sozinha não é promessa
/// de arquivo, e botão que sempre falha é pior que botão nenhum.
///
/// Formatos montados:
/// - Template M3U (catchup-source): substitui ${start}/${end}/
///   ${duration}/${timestamp} e as variantes {utc}/{utcend}/
///   {lutc}/{start}/{end}/{duration} por epoch em segundos
///   (lutc/now = agora; duration = segundos do programa, com
///   o fim cortado no agora se ainda está no ar). Também
///   ${start:FORMATO}/${end:FORMATO} com tokens Y m d H i s
///   (ou %Y %m %d %H %M %S) no horário LOCAL do programa.
/// - Xtream timeshift, o formato usual dos painéis:
///   {servidor}/timeshift/{usuário}/{senha}/{duraçãoMin}/
///   {início}/{streamId}.ts, com início "AAAA-MM-DD:HH-MM" no
///   horário local da grade e duração em minutos (arredondada
///   pra cima). Servidor em outro fuso desloca o início —
///   limitação conhecida, não há como saber o fuso do painel.
///   Usuário/senha/base saem da própria URL ao vivo
///   (.../live/{u}/{p}/{id}.m3u8 ou .../{u}/{p}/{id}.ts).
/// - flussonic: troca o nome do .m3u8 por nome-{inícioEpoch}-
///   {duraçãoSeg}.m3u8 (index.m3u8 vira index-...-....m3u8).
/// - append/shift/default/sem tipo mas com dias declarados:
///   tentativa genérica mais comum, ?utc={início}&lutc={agora}
///   na URL ao vivo.
/// - vod e Stalker: sem URL pura confiável (Stalker depende de
///   create_link do portal com cmd de arquivo) — null, honesto.
bool _catchupDeclared(Channel c) =>
    (c.catchupSource?.trim().isNotEmpty ?? false) ||
    (c.catchupType?.trim().isNotEmpty ?? false) ||
    (c.catchupDays ?? 0) > 0;

/// O canal declara catch-up utilizável? Com [program], também
/// confere se aquele programa cabe (já começou, dentro da
/// janela de dias quando ela é conhecida).
bool supportsCatchup(Channel channel, {EpgProgramme? program, DateTime? now}) {
  if (program != null) return catchupUrlFor(channel, program, now: now) != null;
  if (!_catchupDeclared(channel)) return false;
  final type = channel.catchupType?.trim().toLowerCase();
  if (type == 'vod') return false;
  // Xtream sem template precisa da URL ao vivo derivável.
  if (type == 'xtream' &&
      (channel.catchupSource?.trim().isEmpty ?? true) &&
      _xtreamParts(channel.url) == null) {
    return false;
  }
  return true;
}

/// URL de catch-up do [program] neste canal, ou null quando a
/// fonte não suporta, o programa ainda não começou ou caiu
/// fora da janela de dias declarada. Programa no ar vale
/// (voltar ao início): o fim é cortado no agora.
String? catchupUrlFor(Channel channel, EpgProgramme program, {DateTime? now}) {
  if (!_catchupDeclared(channel)) return null;
  final at = now ?? DateTime.now();
  if (!program.start.isBefore(at) || !program.stop.isAfter(program.start)) {
    return null;
  }
  final days = channel.catchupDays;
  if (days != null &&
      days > 0 &&
      program.start.isBefore(at.subtract(Duration(days: days)))) {
    return null;
  }
  final end = program.stop.isBefore(at) ? program.stop : at;
  final durationSec = end.difference(program.start).inSeconds;
  if (durationSec <= 0) return null;
  final source = channel.catchupSource?.trim();
  if (source != null && source.isNotEmpty) {
    return _fillCatchupTemplate(
      source,
      start: program.start,
      end: end,
      now: at,
      durationSec: durationSec,
    );
  }
  final type = channel.catchupType?.trim().toLowerCase();
  if (type == 'vod') return null;
  if (type == 'flussonic') {
    return _flussonicCatchupUrl(channel.url, program.start, durationSec);
  }
  // Xtream: tipo declarado ou URL ao vivo derivável (com
  // declaração de arquivo, senão nem chegava aqui).
  final parts = _xtreamParts(channel.url);
  if (parts != null &&
      (type == null || type == 'xtream' || type == 'default')) {
    return _xtreamTimeshiftUrl(
      base: parts.base,
      username: parts.username,
      password: parts.password,
      streamId: (channel.streamId?.isNotEmpty ?? false)
          ? channel.streamId!
          : parts.streamId,
      start: program.start,
      durationSec: durationSec,
    );
  }
  if (type == 'xtream') return null;
  // append/shift/default/tipo desconhecido/só dias: genérico.
  return _appendCatchupUrl(channel.url, program.start, at);
}

int _epochSec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

String _formatCatchupDate(String format, DateTime d) {
  String p(int v) => v.toString().padLeft(2, '0');
  final values = {
    'Y': '${d.year}',
    'm': p(d.month),
    'd': p(d.day),
    'H': p(d.hour),
    'i': p(d.minute),
    'M': p(d.minute),
    's': p(d.second),
    'S': p(d.second),
  };
  final buf = StringBuffer();
  for (var i = 0; i < format.length; i++) {
    final ch = format[i];
    if (ch == '%' &&
        i + 1 < format.length &&
        values.containsKey(format[i + 1])) {
      buf.write(values[format[i + 1]]);
      i++;
    } else if (values.containsKey(ch)) {
      buf.write(values[ch]);
    } else {
      buf.write(ch);
    }
  }
  return buf.toString();
}

String _fillCatchupTemplate(
  String template, {
  required DateTime start,
  required DateTime end,
  required DateTime now,
  required int durationSec,
}) {
  var out = template.replaceAllMapped(
    RegExp(r'\$\{(start|end):([^}]*)\}'),
    (m) => _formatCatchupDate(m.group(2)!, m.group(1) == 'start' ? start : end),
  );
  final values = <String, String>{
    'start': '${_epochSec(start)}',
    'timestamp': '${_epochSec(start)}',
    'utc': '${_epochSec(start)}',
    'end': '${_epochSec(end)}',
    'utcend': '${_epochSec(end)}',
    'lutc': '${_epochSec(now)}',
    'now': '${_epochSec(now)}',
    'duration': '$durationSec',
    'duration_minutes': '${(durationSec + 59) ~/ 60}',
  };
  // ${nome} e {nome}, sem tocar em placeholder desconhecido.
  out = out.replaceAllMapped(
    RegExp(r'\$\{(\w+)\}|\{(\w+)\}'),
    (m) => values[m.group(1) ?? m.group(2)] ?? m.group(0)!,
  );
  return out;
}

/// Base/usuário/senha/id de uma URL ao vivo Xtream:
/// .../live/{u}/{p}/{id}.m3u8 ou .../{u}/{p}/{id}.ts (a
/// segunda só com 3 segmentos e id numérico, pra não confundir
/// URL qualquer com credencial).
({String base, String username, String password, String streamId})?
_xtreamParts(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  String stripExt(String s) => s.replaceAll(RegExp(r'\.(m3u8|ts)$'), '');
  bool numericId(String s) => RegExp(r'^\d+$').hasMatch(stripExt(s));
  final liveAt = segments.indexOf('live');
  if (liveAt >= 0 && segments.length >= liveAt + 4) {
    final prefix = segments.sublist(0, liveAt);
    final base =
        '${uri.scheme}://${uri.authority}'
        '${prefix.isEmpty ? '' : '/${prefix.map(Uri.encodeComponent).join('/')}'}';
    return (
      base: base,
      username: segments[liveAt + 1],
      password: segments[liveAt + 2],
      streamId: stripExt(segments[liveAt + 3]),
    );
  }
  if (segments.length == 3 && numericId(segments[2])) {
    return (
      base: '${uri.scheme}://${uri.authority}',
      username: segments[0],
      password: segments[1],
      streamId: stripExt(segments[2]),
    );
  }
  return null;
}

String _xtreamTimeshiftUrl({
  required String base,
  required String username,
  required String password,
  required String streamId,
  required DateTime start,
  required int durationSec,
}) {
  String p(int v) => v.toString().padLeft(2, '0');
  final minutes = (durationSec + 59) ~/ 60;
  final startText =
      '${start.year}-${p(start.month)}-${p(start.day)}:'
      '${p(start.hour)}-${p(start.minute)}';
  final cleanBase = base.endsWith('/')
      ? base.substring(0, base.length - 1)
      : base;
  return '$cleanBase/timeshift/${Uri.encodeComponent(username)}/'
      '${Uri.encodeComponent(password)}/$minutes/$startText/'
      '${Uri.encodeComponent(streamId)}.ts';
}

String? _flussonicCatchupUrl(String url, DateTime start, int durationSec) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.pathSegments.isEmpty) return null;
  final segments = [...uri.pathSegments];
  final last = segments.last;
  final dot = last.lastIndexOf('.');
  final name = dot > 0 ? last.substring(0, dot) : last;
  final ext = dot > 0 ? last.substring(dot) : '.m3u8';
  segments[segments.length - 1] = '$name-${_epochSec(start)}-$durationSec$ext';
  return uri.replace(pathSegments: segments).toString();
}

String _appendCatchupUrl(String url, DateTime start, DateTime now) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) {
    final sep = url.contains('?') ? '&' : '?';
    return '$url${sep}utc=${_epochSec(start)}&lutc=${_epochSec(now)}';
  }
  return uri
      .replace(
        queryParameters: {
          ...uri.queryParameters,
          'utc': '${_epochSec(start)}',
          'lutc': '${_epochSec(now)}',
        },
      )
      .toString();
}

/// Impressão digital barata da lista de canais (ordem conta):
/// revalidação que volta igual NÃO troca a lista, não salva
/// tudo de novo e não notifica — abrir Canais não pisca nem
/// reconstrói a grade à toa na TV fraca. FNV-1a sobre os
/// campos que a tela/reprodução usam.
int channelListFingerprint(List<Channel> channels) {
  var hash = 0x811c9dc5;
  void mix(String? value) {
    final text = value ?? '';
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    hash = ((hash ^ 0xff) * 0x01000193) & 0xffffffff;
  }

  mix('${channels.length}');
  for (final c in channels) {
    mix(c.name);
    mix(c.url);
    mix(c.logo);
    mix(c.group);
    mix(c.tvgId);
    mix(c.number?.toString());
    mix(c.playlistId);
    mix(c.cmd);
    mix(c.streamId);
    mix(c.catchupSource);
    mix(c.catchupDays?.toString());
    mix(c.catchupType);
    mix(c.addonId);
    mix(c.sourceType);
    mix(c.sourceId);
    mix(c.isSports ? '1' : '0');
    final headerKeys = c.httpHeaders.keys.toList()..sort();
    for (final k in headerKeys) {
      mix(k);
      mix(c.httpHeaders[k]);
    }
  }
  return hash;
}

/// Acima disto, parse/decode de lista roda fora da thread da
/// tela (compute): lista de milhares de canais não congela a
/// abertura na TV de 1 GB. Abaixo, direto (isolate custaria
/// mais que o parse).
const channelLargeListChars = 256 * 1024;

List<ChannelPlaylist> _decodePlaylistsJson(String raw) {
  final out = <ChannelPlaylist>[];
  // Lista a lista: uma malformada não derruba as outras.
  for (final e in jsonDecode(raw) as List) {
    try {
      out.add(ChannelPlaylist.fromJson((e as Map).cast<String, dynamic>()));
    } catch (_) {}
  }
  return out;
}

Future<List<ChannelPlaylist>> decodeChannelPlaylists(String raw) =>
    raw.length > channelLargeListChars
    ? compute(_decodePlaylistsJson, raw)
    : Future.value(_decodePlaylistsJson(raw));

/// Parse M3U grande fora da thread da tela; pequeno, direto.
Future<List<Channel>> parseM3uMaybeIsolate(String body) =>
    body.length > channelLargeListChars
    ? compute(parseM3u, body)
    : Future.value(parseM3u(body));

/// Canal de extensão no cache persistente: SÓ identidade e
/// exibição (nome/logo/grupo/id da extensão). Sem URL de
/// reprodução (ela só existe ao abrir, via extensão), sem
/// endereço/config da extensão — nenhum segredo novo no
/// aparelho além do que já fica nas listas próprias.
Map<String, dynamic> extensionChannelToCacheJson(Channel c) => {
  'name': c.name,
  if (c.logo != null) 'logo': c.logo,
  if (c.group != null) 'group': c.group,
  'addonId': c.addonId,
  if (c.sourceType != null) 'sourceType': c.sourceType,
  if (c.sourceId != null) 'sourceId': c.sourceId,
  if (c.isSports) 'isSports': true,
};

Channel? extensionChannelFromCacheJson(Map<String, dynamic> j) {
  final addonId = j['addonId']?.toString();
  final sourceId = j['sourceId']?.toString();
  if (addonId == null || addonId.isEmpty) return null;
  if (sourceId == null || sourceId.isEmpty) return null;
  return Channel(
    name: '${j['name'] ?? 'Canal'}',
    url: '',
    logo: j['logo']?.toString(),
    group: j['group']?.toString(),
    playlistId: 'ext:$addonId',
    addonId: addonId,
    sourceType: j['sourceType']?.toString(),
    sourceId: sourceId,
    isSports: j['isSports'] == true,
  );
}

/// Uma sessão de canal aberta, pega em
/// [ChannelStore.tryAcquireChannelSession]. [release] é
/// idempotente: chamar duas vezes não rouba a vaga de outra
/// sessão nem deixa o contador negativo.
class ChannelSession {
  ChannelSession._(this._onRelease);
  final void Function() _onRelease;
  bool _released = false;

  bool get isActive => !_released;

  void release() {
    if (_released) return;
    _released = true;
    _onRelease();
  }
}

/// Listas, favoritos, numeração editável e EPG — tudo local/global.
class ChannelStore extends ChangeNotifier {
  ChannelStore([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;
  final List<ChannelPlaylist> playlists = [];
  final Set<String> favorites = {};
  final Map<String, int> customNumbers = {};
  String epgUrl = '';
  Epg? epg;

  /// Extensões instaladas (ligado pelo main): canais de
  /// catálogo live/TV mesclam com as listas próprias.
  AddonStore? addonStore;
  List<Channel> extensionChannels = const [];
  DateTime? _extensionChannelsAt;
  Future<void>? _extensionChannelsLoad;
  bool _extensionCacheRestored = false;

  // ----- Canais instantâneo: última lista boa no aparelho -----
  /// Revalidação por trás só quando vence o prazo (ou a lista
  /// muda): abrir Canais mostra o cache na hora e, dentro do
  /// prazo, nem toca na rede — economia de rede e da TV fraca.
  static const extensionChannelsTtl = Duration(minutes: 30);
  static const m3uPlaylistTtl = Duration(hours: 12);
  static const accountPlaylistTtl = Duration(hours: 24);
  static const epgTtl = Duration(minutes: 30);

  /// Tetos do cache de extensão (derivado, pode truncar):
  /// aparelho de ~1 GB RAM / ~2 GB de armazenamento não guarda
  /// catálogo infinito. Lista própria do usuário nunca trunca.
  static const maxCachedExtensionChannels = 2000;
  static const maxExtensionCacheBytes = 1536 * 1024;

  /// Quando cada lista foi buscada com sucesso (epoch ms),
  /// persistido em `channel_refresh_meta_v1` (pequeno). Sem
  /// registro (legado) = vencida, revalida na abertura.
  final Map<String, int> _playlistFetchedAt = {};
  final Map<String, DateTime> _playlistRefreshAttemptAt = {};
  Future<void>? _staleRefreshSweep;
  DateTime? _epgFetchedAt;
  String _epgFetchedUrl = '';
  Future<void>? _epgLoad;
  String _epgLoadUrl = '';

  // Derivados cacheados: digitar na busca reconstrói a tela,
  // não a lista inteira (dedupe/contagem/esporte). Qualquer
  // mutação da loja notifica e invalida; busca não notifica.
  List<Channel>? _allChannelsCache;
  List<({String key, String label, int count})>? _channelSourcesCache;
  Map<String, int>? _indexByKeyCache;
  int? _sportsCountCache;
  Map<String, int>? _groupCountsCache;

  @override
  void notifyListeners() {
    _allChannelsCache = null;
    _channelSourcesCache = null;
    _indexByKeyCache = null;
    _sportsCountCache = null;
    _groupCountsCache = null;
    _mergedChannelsCache = null;
    _mergedChannelsCacheKey = null;
    super.notifyListeners();
  }

  Map<String, int> get indexByKey => _indexByKeyCache ??= {
    for (var i = 0; i < allChannels.length; i++) allChannels[i].key: i,
  };

  int get sportsCount =>
      _sportsCountCache ??= mergedChannels.where(channelLooksSports).length;

  Map<String, int> groupCountsOf(List<Channel> channels) {
    if (identical(channels, allChannels)) {
      return _groupCountsCache ??= _countGroups(channels);
    }
    return _countGroups(channels);
  }

  Map<String, int> _countGroups(List<Channel> channels) => {
    for (final g in mergedChannelCategories(channels)) g.label: g.count,
  };

  /// Casa de 1 GB: EPG/derivados residentes saem durante o
  /// vídeo na TV fraca; listas/favoritos/recentes ficam (são o
  /// estado de retorno) e a grade recarrega sob demanda.
  void releaseResidentCaches() {
    epg = null;
    shortEpg.clear();
    _shortEpgAt.clear();
    _allChannelsCache = null;
    _channelSourcesCache = null;
    _indexByKeyCache = null;
    _sportsCountCache = null;
    _groupCountsCache = null;
    _mergedChannelsCache = null;
    _mergedChannelsCacheKey = null;
  }

  /// Todos os canais: listas próprias + extensões, sem duplicar
  /// (mesma chave estável fica a primeira).
  List<Channel> get allChannels => _allChannelsCache ??= () {
    final seen = <String>{};
    return [
      for (final ch in [
        for (final p in playlists) ...p.channels,
        ...extensionChannels,
      ])
        if (seen.add(ch.key)) ch,
    ];
  }();

  List<Channel>? _mergedChannelsCache;
  String? _mergedChannelsCacheKey;

  /// Canais mesclados pra exibição: um representante por
  /// canal, variantes de qualidade/codec/fonte na fila de
  /// fallback, teto de resolução do aparelho valendo com
  /// opções avançadas desligadas. A lista crua segue em
  /// [allChannels] (favorito/recente/EPG por variante).
  List<Channel> get mergedChannels {
    final ceiling = appSettings.deviceResolutionCeilingHeight;
    final advanced = appSettings.advancedSettingsVisible;
    final caps = AppSettings.deviceCapabilities;
    final cacheKey =
        '$ceiling|$advanced|${AppSettings.deviceIsTv}|'
        '${caps.videoCodecMaxHeight.length}|'
        '${appSettings.sourceHierarchy.map((c) => c.name).join(',')}|'
        '${appSettings.audioPrimary}|${appSettings.audioSecondary}';
    if (_mergedChannelsCache != null && _mergedChannelsCacheKey == cacheKey) {
      return _mergedChannelsCache!;
    }
    _mergedChannelsCacheKey = cacheKey;
    return _mergedChannelsCache = mergeChannelVariants(
      allChannels,
      ceilingHeight: ceiling,
      advancedUnlocked: advanced,
      preferLightCodec: AppSettings.deviceIsTv,
      supportedCodecMimes: caps.known
          ? caps.videoCodecMaxHeight.keys.toSet()
          : null,
      hierarchy: appSettings.sourceHierarchy,
      languagePrimary: appSettings.audioPrimary,
      languageSecondary: appSettings.audioSecondary ?? appSettings.subPrimary,
    );
  }

  /// Favorito vale pra qualquer variante do canal mesclado.
  bool isFavorite(Channel channel) =>
      favorites.contains(channel.key) ||
      channel.mergedVariants.any((v) => favorites.contains(v.key));

  /// Fontes disponíveis pro filtro: cada lista própria e cada
  /// extensão com canais, com contagem. Ordem: listas na ordem
  /// do usuário, extensões depois.
  List<({String key, String label, int count})> get channelSources =>
      _channelSourcesCache ??= _computeChannelSources();

  List<({String key, String label, int count})> _computeChannelSources() {
    final out = <({String key, String label, int count})>[];
    for (final p in playlists) {
      out.add((
        key: 'playlist:${p.id}',
        label: '${p.name} · ${p.kindLabel}',
        count: p.channels.length,
      ));
    }
    final byAddon = <String, int>{};
    for (final c in extensionChannels) {
      if (c.addonId != null) {
        byAddon[c.addonId!] = (byAddon[c.addonId!] ?? 0) + 1;
      }
    }
    for (final e in byAddon.entries) {
      var name = e.key;
      for (final a in addonStore?.addons ?? const []) {
        if (a.manifest.id == e.key) name = a.manifest.name;
      }
      out.add((
        key: 'addon:${e.key}',
        label: '$name · Extensão',
        count: e.value,
      ));
    }
    return out;
  }

  /// Restaura a última lista boa de canais de extensão do
  /// aparelho (mesmo shared_preferences local das listas
  /// próprias), pra Canais abrir mostrando na hora em vez de
  /// esperar cada catálogo responder. Canal de extensão
  /// removida/desligada/fora do perfil não volta do cache.
  Future<void> _restoreExtensionCache() async {
    if (_extensionCacheRestored) return;
    _extensionCacheRestored = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('channel_extension_cache_v1');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final savedAt = (decoded['savedAt'] as num?)?.toInt();
      final restored = <Channel>[
        for (final e
            in ((decoded['channels'] as List?) ?? const []).whereType<Map>())
          ?extensionChannelFromCacheJson(e.cast<String, dynamic>()),
      ].take(maxCachedExtensionChannels).toList();
      if (restored.isEmpty) return;
      // Só substitui se ainda não há lista viva (revalidação
      // pode ter pousado antes do restore terminar).
      if (extensionChannels.isEmpty) {
        extensionChannels = _prunedToEnabledAddons(restored);
      }
      if (savedAt != null) {
        _extensionChannelsAt ??= DateTime.fromMillisecondsSinceEpoch(savedAt);
      }
    } catch (_) {}
  }

  List<Channel> _prunedToEnabledAddons(List<Channel> channels) {
    final store = addonStore;
    if (store == null) return channels;
    final enabledIds = {for (final a in store.enabled) a.manifest.id};
    return [
      for (final c in channels)
        if (enabledIds.contains(c.addonId)) c,
    ];
  }

  /// Grava a última lista boa com teto de entradas e de
  /// tamanho: estourando, guarda o começo (a lista viva em
  /// memória continua inteira; só o cache trunca).
  Future<void> _saveExtensionCache() async {
    try {
      final capped = extensionChannels
          .take(maxCachedExtensionChannels)
          .toList();
      var encoded = jsonEncode({
        'savedAt': _extensionChannelsAt?.millisecondsSinceEpoch,
        'channels': [for (final c in capped) extensionChannelToCacheJson(c)],
      });
      var keep = capped.length;
      while (encoded.length > maxExtensionCacheBytes && keep > 0) {
        keep = (keep * 3) ~/ 4;
        encoded = jsonEncode({
          'savedAt': _extensionChannelsAt?.millisecondsSinceEpoch,
          'channels': [
            for (final c in capped.take(keep)) extensionChannelToCacheJson(c),
          ],
        });
      }
      final prefs = await SharedPreferences.getInstance();
      if (keep == 0) {
        await prefs.remove('channel_extension_cache_v1');
      } else {
        await prefs.setString('channel_extension_cache_v1', encoded);
      }
    } catch (_) {}
  }

  bool get _hasLiveExtensionCatalog =>
      addonStore?.enabled.any((a) => a.manifest.catalogs.any(isLiveCatalog)) ??
      false;

  /// Busca os canais das extensões por trás do cache: dentro
  /// do prazo nem toca na rede; vencido, revalida e só troca
  /// (uma notificação só) se a lista mudou. Erro ou resposta
  /// vazia com catálogo vivo mantém a última lista boa — ela
  /// nunca some porque uma extensão caiu. Chamado ao abrir
  /// Canais; a tela já nasceu com o cache restaurado.
  Future<void> loadExtensionChannels({bool force = false}) async {
    final store = addonStore;
    if (store == null) return;
    await _restoreExtensionCache();
    // Extensão desligada/removida desde o cache: poda na hora,
    // sem esperar a rede.
    final pruned = _prunedToEnabledAddons(extensionChannels);
    if (pruned.length != extensionChannels.length) {
      extensionChannels = pruned;
      notifyListeners();
    }
    if (!_hasLiveExtensionCatalog) {
      if (extensionChannels.isNotEmpty) {
        extensionChannels = const [];
        _extensionChannelsAt = null;
        notifyListeners();
        unawaited(_saveExtensionCache());
      }
      return;
    }
    if (!force &&
        _extensionChannelsAt != null &&
        DateTime.now().difference(_extensionChannelsAt!) <
            extensionChannelsTtl) {
      return;
    }
    return _extensionChannelsLoad ??= () async {
      try {
        final items = await store.liveCatalogItems();
        final fresh = [
          for (final e in items)
            Channel(
              name: e.item.title,
              url: '',
              logo: e.item.externalPosterUrl,
              group: isSportsCatalog(e.catalog)
                  ? (sportsModality(
                          '${e.catalog.id} ${e.catalog.name ?? ''} ${e.item.title}',
                        ) ??
                        e.catalog.name ??
                        'Esportes')
                  : (e.catalog.name ?? e.addon.manifest.name),
              playlistId: 'ext:${e.addon.manifest.id}',
              addonId: e.addon.manifest.id,
              sourceType: e.item.sourceType ?? e.catalog.type,
              sourceId: e.item.sourceId,
              isSports: isSportsCatalog(e.catalog),
            ),
        ];
        if (fresh.isEmpty && extensionChannels.isNotEmpty) {
          // Última lista boa fica; sem marcar como fresca, a
          // próxima abertura tenta de novo.
          return;
        }
        _extensionChannelsAt = DateTime.now();
        if (channelListFingerprint(fresh) ==
            channelListFingerprint(extensionChannels)) {
          // Igual: só renova o prazo no cache, sem trocar a
          // lista nem reconstruir a tela.
          unawaited(_saveExtensionCache());
          return;
        }
        extensionChannels = fresh;
        notifyListeners();
        unawaited(_saveExtensionCache());
      } catch (_) {
      } finally {
        _extensionChannelsLoad = null;
      }
    }();
  }

  /// A lista precisa revalidar por trás? Sem origem (arquivo/
  /// colada) nunca; sem registro de busca (legado) sim; M3U
  /// por URL vence em [m3uPlaylistTtl] ou quando o token dos
  /// canais está vencendo (Pluto ~24 h — amostra o primeiro
  /// token, são da mesma geração); Xtream/Stalker em
  /// [accountPlaylistTtl].
  bool playlistNeedsRefresh(ChannelPlaylist p, {DateTime? now}) {
    if (p.kind == 'm3u' && (p.sourceUrl ?? '').isEmpty) return false;
    final at = now ?? DateTime.now();
    if (p.kind == 'm3u') {
      var scanned = 0;
      for (final c in p.channels) {
        if (++scanned > 100) break;
        final expiry = channelTokenExpiry(c.url);
        if (expiry != null) {
          if (expiry.isBefore(at.add(const Duration(hours: 2)))) {
            return true;
          }
          break;
        }
      }
    }
    final fetchedAt = _playlistFetchedAt[p.id];
    if (fetchedAt == null) return true;
    final ttl = p.kind == 'm3u' ? m3uPlaylistTtl : accountPlaylistTtl;
    return at.millisecondsSinceEpoch - fetchedAt >= ttl.inMilliseconds;
  }

  /// Abertura de Canais: a tela já mostra a última lista boa;
  /// isto revalida por trás só o que venceu — extensão, uma
  /// lista própria por vez (progressivo, cada troca pousa
  /// sozinha sem piscar o resto) e o EPG. Falha mantém a
  /// cópia salva e não tenta de novo por 5 min nesta sessão.
  void ensureChannelsFresh({bool force = false}) {
    unawaited(loadExtensionChannels(force: force).catchError((_) {}));
    if (epgUrl.isNotEmpty &&
        (force ||
            epg == null ||
            _epgFetchedUrl != epgUrl ||
            _epgFetchedAt == null ||
            DateTime.now().difference(_epgFetchedAt!) >= epgTtl)) {
      unawaited(refreshEpg().catchError((_) {}));
    }
    _staleRefreshSweep ??= () async {
      try {
        for (final p in List.of(playlists)) {
          if (!force && !playlistNeedsRefresh(p)) continue;
          if (p.kind == 'm3u' && (p.sourceUrl ?? '').isEmpty) continue;
          final attempted = _playlistRefreshAttemptAt[p.id];
          if (!force &&
              attempted != null &&
              DateTime.now().difference(attempted) <
                  const Duration(minutes: 5)) {
            continue;
          }
          _playlistRefreshAttemptAt[p.id] = DateTime.now();
          try {
            await refreshPlaylist(p);
          } catch (_) {}
        }
      } finally {
        _staleRefreshSweep = null;
      }
    }();
  }

  // ----- Canais recentes -----
  /// Teto de recentes guardados (chave estável, mais novo
  /// primeiro): lista curta pra TV fraca e pra categoria não
  /// virar outra lista infinita.
  static const maxRecentChannels = 20;
  final List<String> _recentKeys = [];

  /// Chaves estáveis dos recentes, do mais novo pro mais antigo.
  List<String> get recentChannelKeys => List.unmodifiable(_recentKeys);

  /// Recentes resolvidos nas listas atuais, na ordem assistida.
  /// Canal de lista removida/atualizada sem ele some daqui
  /// (a chave fica guardada até sair pelo teto ou pela remoção
  /// da lista).
  List<Channel> get recentChannels {
    if (_recentKeys.isEmpty) return const [];
    final byKey = <String, Channel>{};
    for (final c in allChannels) {
      byKey.putIfAbsent(c.key, () => c);
    }
    return [
      for (final k in _recentKeys)
        if (byKey[k] != null) byKey[k]!,
    ];
  }

  /// Registra o canal como assistido agora (sobe pro topo,
  /// sem duplicar, teto de [maxRecentChannels]). A página de
  /// canais já chama ao abrir/trocar; main/player podem chamar
  /// de novo sem efeito colateral. Persistência é best-effort:
  /// falhar ao gravar nunca impede abrir o canal.
  Future<void> recordRecentChannel(Channel channel) async {
    if (_recentKeys.isNotEmpty && _recentKeys.first == channel.key) return;
    _recentKeys
      ..remove(channel.key)
      ..insert(0, channel.key);
    if (_recentKeys.length > maxRecentChannels) {
      _recentKeys.removeRange(maxRecentChannels, _recentKeys.length);
    }
    notifyListeners();
    await _saveRecents();
  }

  Future<void> clearRecentChannels() async {
    if (_recentKeys.isEmpty) return;
    _recentKeys.clear();
    notifyListeners();
    await _saveRecents();
  }

  Future<void> _saveRecents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('channel_recents_v1', _recentKeys);
    } catch (_) {}
  }

  // ----- Limite de conexões (local do app) -----
  /// Quantas sessões de canal o app deixa abertas ao mesmo
  /// tempo NESTE aparelho (1–4, padrão 1: conta IPTV comum é
  /// de 1 conexão e estourar pode derrubar/banir). É limite
  /// local do app — não muda o plano do provedor nem conta
  /// outros aparelhos/apps.
  int connectionLimit = 1;
  int _activeChannelSessions = 0;

  int get activeChannelSessions => _activeChannelSessions;
  bool get hasFreeChannelSession => _activeChannelSessions < connectionLimit;

  Future<void> setConnectionLimit(int value) async {
    final clamped = value.clamp(1, 4);
    if (clamped == connectionLimit) return;
    connectionLimit = clamped;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('channel_connection_limit_v1', clamped);
    } catch (_) {}
  }

  /// Pega uma vaga de sessão de canal, ou null se já bateu o
  /// [connectionLimit]. Quem pega devolve com
  /// [ChannelSession.release] ao fechar o player. Chamar fora
  /// do build (notifica ouvintes). Baixar o limite com sessões
  /// abertas não fecha ninguém: só bloqueia as próximas até o
  /// contador cair abaixo do novo limite.
  ChannelSession? tryAcquireChannelSession() {
    if (!hasFreeChannelSession) return null;
    _activeChannelSessions++;
    notifyListeners();
    return ChannelSession._(() {
      if (_activeChannelSessions > 0) _activeChannelSessions--;
      notifyListeners();
    });
  }

  // ----- Catch-up com a lista dona -----
  /// Como [catchupUrlFor], mas com a lista dona na mão: canal
  /// Xtream cuja URL ao vivo não é derivável ainda monta o
  /// timeshift pelo servidor/usuário/senha da lista. Stalker
  /// continua null (depende de create_link do portal).
  String? catchupUrlForChannel(
    Channel channel,
    EpgProgramme program, {
    DateTime? now,
  }) {
    final pure = catchupUrlFor(channel, program, now: now);
    if (pure != null) return pure;
    final p = _playlistOf(channel);
    if (p == null ||
        p.kind != 'xtream' ||
        !_catchupDeclared(channel) ||
        channel.catchupType?.trim().toLowerCase() == 'vod') {
      return null;
    }
    final at = now ?? DateTime.now();
    final streamId = channel.streamId ?? '';
    if (streamId.isEmpty ||
        !program.start.isBefore(at) ||
        !program.stop.isAfter(program.start)) {
      return null;
    }
    final days = channel.catchupDays;
    if (days != null &&
        days > 0 &&
        program.start.isBefore(at.subtract(Duration(days: days)))) {
      return null;
    }
    final end = program.stop.isBefore(at) ? program.stop : at;
    final durationSec = end.difference(program.start).inSeconds;
    if (durationSec <= 0) return null;
    return _xtreamTimeshiftUrl(
      base: p.server ?? '',
      username: p.username ?? '',
      password: p.password ?? '',
      streamId: streamId,
      start: program.start,
      durationSec: durationSec,
    );
  }

  bool supportsCatchupForChannel(
    Channel channel, {
    EpgProgramme? program,
    DateTime? now,
  }) {
    if (program != null) {
      return catchupUrlForChannel(channel, program, now: now) != null;
    }
    if (supportsCatchup(channel)) return true;
    final p = _playlistOf(channel);
    return p?.kind == 'xtream' &&
        _catchupDeclared(channel) &&
        (channel.streamId?.isNotEmpty ?? false);
  }

  int numberOf(Channel c, int index) =>
      customNumbers[c.key] ?? c.number ?? index + 1;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    playlists.clear();
    try {
      final raw = prefs.getString('channel_playlists_v1');
      if (raw != null && raw.isNotEmpty) {
        // Última lista boa já está no aparelho: decode grande
        // fora da thread da tela, abertura não espera rede.
        playlists.addAll(await decodeChannelPlaylists(raw));
      }
    } catch (_) {}
    // Canal salvo antigo pode não ter playlistId: amarra na
    // lista dona (a chave estável depende disso).
    for (var i = 0; i < playlists.length; i++) {
      final p = playlists[i];
      if (p.channels.any((c) => c.playlistId == null)) {
        playlists[i] = ChannelPlaylist(
          id: p.id,
          name: p.name,
          channels: [for (final c in p.channels) c.withPlaylistId(p.id)],
          sourceUrl: p.sourceUrl,
          kind: p.kind,
          server: p.server,
          username: p.username,
          password: p.password,
          mac: p.mac,
        );
      }
    }
    // Favoritos/numeração antigos eram chaveados pela URL:
    // migra pra chave estável casando pela URL salva.
    final byOldKey = {for (final c in allChannels) c.url: c.key};
    favorites
      ..clear()
      ..addAll(
        (prefs.getStringList('channel_favorites') ?? const []).map(
          (k) => byOldKey[k] ?? k,
        ),
      );
    customNumbers.clear();
    try {
      final raw = prefs.getString('channel_numbers');
      if (raw != null) {
        (jsonDecode(raw) as Map).forEach(
          (k, v) => customNumbers[byOldKey['$k'] ?? '$k'] = (v as num).toInt(),
        );
      }
    } catch (_) {}
    _recentKeys
      ..clear()
      ..addAll(
        (prefs.getStringList('channel_recents_v1') ?? const [])
            .where((k) => k.isNotEmpty)
            .toSet()
            .take(maxRecentChannels),
      );
    connectionLimit = (prefs.getInt('channel_connection_limit_v1') ?? 1).clamp(
      1,
      4,
    );
    epgUrl = prefs.getString('epg_url') ?? '';
    _playlistFetchedAt.clear();
    try {
      final raw = prefs.getString('channel_refresh_meta_v1');
      if (raw != null && raw.isNotEmpty) {
        (jsonDecode(raw) as Map).forEach((k, v) {
          if (v is num) _playlistFetchedAt['$k'] = v.toInt();
        });
      }
    } catch (_) {}
    // Meta de lista que não existe mais não acumula.
    final playlistIds = {for (final p in playlists) p.id};
    _playlistFetchedAt.removeWhere((id, _) => !playlistIds.contains(id));
    // Canais de extensão da última lista boa entram junto,
    // na mesma notificação: Canais abre completo, sem piscar
    // uma segunda vez quando o cache pousa.
    _extensionCacheRestored = false;
    await _restoreExtensionCache();
    extensionChannels = _prunedToEnabledAddons(extensionChannels);
    notifyListeners();
    // Rede só ao abrir Canais ([ensureChannelsFresh]): abrir
    // o app pra outra aba não rebaixa lista nem EPG à toa.
    // Token vencido ao tocar continua rebuscando na hora
    // ([resolveUrl]).
  }

  /// Salva o estado local. [playlistsChanged] falso (favorito,
  /// número, EPG) não re-codifica todas as listas — milhares
  /// de canais em JSON a cada toque pesava na TV fraca.
  Future<void> _save({bool playlistsChanged = true, bool notify = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (playlistsChanged) {
      await prefs.setString(
        'channel_playlists_v1',
        jsonEncode(playlists.map((p) => p.toJson()).toList()),
      );
    }
    await prefs.setStringList('channel_favorites', favorites.toList());
    await prefs.setString('channel_numbers', jsonEncode(customNumbers));
    await prefs.setString('epg_url', epgUrl);
    await prefs.setString(
      'channel_refresh_meta_v1',
      jsonEncode(_playlistFetchedAt),
    );
    if (notify) notifyListeners();
  }

  void _markPlaylistFetched(String id) {
    _playlistFetchedAt[id] = DateTime.now().millisecondsSinceEpoch;
  }

  Future<ChannelPlaylist> _add(String name, String body, String? url) async {
    final channels = await parseM3uMaybeIsolate(body);
    if (channels.isEmpty) {
      throw const FormatException(
        'Nenhum canal encontrado — isso parece uma lista M3U?',
      );
    }
    final id = 'pl${DateTime.now().millisecondsSinceEpoch}';
    final playlist = ChannelPlaylist(
      id: id,
      name: name.trim().isEmpty ? 'Minha lista' : name.trim(),
      channels: [for (final c in channels) c.withPlaylistId(id)],
      sourceUrl: url,
    );
    playlists.add(playlist);
    _markPlaylistFetched(playlist.id);
    // EPG declarado na lista entra sozinho se o usuário ainda
    // não configurou um (o dele sempre vence).
    final declared = parseM3uEpgUrl(body);
    if (epgUrl.isEmpty && declared != null && declared.isNotEmpty) {
      epgUrl = declared;
      unawaited(refreshEpg().catchError((_) {}));
    }
    await _save();
    return playlist;
  }

  Future<ChannelPlaylist> addFromUrl(String name, String rawUrl) async {
    var url = rawUrl.trim();
    if (!url.contains('://')) url = 'https://$url';
    final res = await _client
        .get(Uri.parse(url), headers: {'User-Agent': appUserAgent})
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('A lista respondeu ${res.statusCode}.');
    }
    return _add(name, decodeGzipTextBytes(res.bodyBytes), url);
  }

  Future<ChannelPlaylist> addFromFile(String name, String path) async {
    // .m3u.gz local também: lê bytes e descompacta se for gzip.
    final body = decodeGzipTextBytes(await File(path.trim()).readAsBytes());
    return _add(name, body, null);
  }

  Future<ChannelPlaylist> addFromText(String name, String body) =>
      _add(name, body, null);

  /// Edição completa da lista (mesmo formulário da criação):
  /// troca nome/tipo/origem/credenciais e rebusca os canais,
  /// mantendo id e posição — favoritos/numeração sobrevivem.
  /// Falhou a busca, a lista antiga fica intacta.
  Future<ChannelPlaylist> updatePlaylist(
    ChannelPlaylist old, {
    required String name,
    required String kind,
    required String source,
    String mode = 'url',
    String username = '',
    String password = '',
  }) async {
    final i = playlists.indexWhere((e) => e.id == old.id);
    if (i < 0) throw StateError('Lista não encontrada.');
    final cleanName = name.trim().isEmpty ? old.name : name.trim();
    late final ChannelPlaylist updated;
    switch (kind) {
      case 'xtream':
        final temp = ChannelPlaylist(
          id: old.id,
          name: cleanName,
          channels: const [],
          kind: 'xtream',
          server: normalizeServer(source),
          username: username.trim(),
          password: password,
        );
        final channels = await _fetchXtream(temp);
        if (channels.isEmpty) {
          throw const FormatException(
            'Nenhum canal ao vivo nessa conta Xtream.',
          );
        }
        updated = ChannelPlaylist(
          id: old.id,
          name: cleanName,
          channels: channels,
          kind: 'xtream',
          server: temp.server,
          username: temp.username,
          password: temp.password,
        );
      case 'stalker':
        final temp = ChannelPlaylist(
          id: old.id,
          name: cleanName,
          channels: const [],
          kind: 'stalker',
          server: normalizePortal(source),
          mac: username.trim().toUpperCase(),
        );
        final channels = await _fetchStalker(temp);
        if (channels.isEmpty) {
          throw const FormatException('Nenhum canal nesse portal Stalker.');
        }
        updated = ChannelPlaylist(
          id: old.id,
          name: cleanName,
          channels: channels,
          kind: 'stalker',
          server: temp.server,
          mac: temp.mac,
        );
      default:
        String body;
        String? url;
        switch (mode) {
          case 'file':
            body = decodeGzipTextBytes(await File(source.trim()).readAsBytes());
          case 'text':
            body = source;
          default:
            url = source.trim();
            if (!url.contains('://')) url = 'https://$url';
            final res = await _client
                .get(Uri.parse(url), headers: {'User-Agent': appUserAgent})
                .timeout(const Duration(seconds: 20));
            if (res.statusCode != 200) {
              throw Exception('A lista respondeu ${res.statusCode}.');
            }
            body = decodeGzipTextBytes(res.bodyBytes);
        }
        final channels = await parseM3uMaybeIsolate(body);
        if (channels.isEmpty) {
          throw const FormatException(
            'Nenhum canal encontrado — isso parece uma lista M3U?',
          );
        }
        updated = ChannelPlaylist(
          id: old.id,
          name: cleanName,
          channels: [for (final c in channels) c.withPlaylistId(old.id)],
          sourceUrl: url,
        );
        final declared = parseM3uEpgUrl(body);
        if (epgUrl.isEmpty && declared != null && declared.isNotEmpty) {
          epgUrl = declared;
          unawaited(refreshEpg().catchError((_) {}));
        }
    }
    playlists[i] = updated;
    _markPlaylistFetched(updated.id);
    await _save();
    return updated;
  }

  Future<void> removePlaylist(ChannelPlaylist playlist) async {
    playlists.remove(playlist);
    // Favoritos/numeração/EPG curto da lista saem junto: órfãos
    // acumulavam pra sempre e ressuscitariam numa lista nova
    // que reusasse o id.
    final prefix = '${playlist.id}|';
    favorites.removeWhere((k) => k.startsWith(prefix));
    customNumbers.removeWhere((k, _) => k.startsWith(prefix));
    final recentsBefore = _recentKeys.length;
    _recentKeys.removeWhere((k) => k.startsWith(prefix));
    if (_recentKeys.length != recentsBefore) await _saveRecents();
    shortEpg.removeWhere((k, _) => k.startsWith(prefix));
    _shortEpgAt.removeWhere((k, _) => k.startsWith(prefix));
    _stalkerTokens.remove(playlist.id);
    _playlistFetchedAt.remove(playlist.id);
    _playlistRefreshAttemptAt.remove(playlist.id);
    await _save();
  }

  Future<void> renamePlaylist(ChannelPlaylist playlist, String name) async {
    final i = playlists.indexOf(playlist);
    if (i < 0 || name.trim().isEmpty) return;
    playlists[i] = ChannelPlaylist(
      id: playlist.id,
      name: name.trim(),
      channels: playlist.channels,
      sourceUrl: playlist.sourceUrl,
      kind: playlist.kind,
      server: playlist.server,
      username: playlist.username,
      password: playlist.password,
      mac: playlist.mac,
    );
    await _save();
  }

  Future<void> movePlaylist(int index, int delta) async {
    final target = index + delta;
    if (target < 0 || target >= playlists.length) return;
    final p = playlists.removeAt(index);
    playlists.insert(target, p);
    await _save();
  }

  Future<void> toggleFavorite(Channel channel) async {
    if (isFavorite(channel)) {
      favorites.remove(channel.key);
      for (final v in channel.mergedVariants) {
        favorites.remove(v.key);
      }
    } else {
      favorites.add(channel.key);
    }
    await _save(playlistsChanged: false);
  }

  Future<void> setNumber(Channel channel, int? number) async {
    if (number == null) {
      customNumbers.remove(channel.key);
    } else {
      customNumbers[channel.key] = number;
    }
    await _save(playlistsChanged: false);
  }

  Future<void> setEpgUrl(String url) async {
    epgUrl = url.trim();
    // Apagar a URL apaga a grade carregada junto (senão o EPG
    // velho continuava aparecendo sem fonte configurada).
    if (epgUrl.isEmpty) {
      epg = null;
      _epgFetchedAt = null;
      _epgFetchedUrl = '';
    }
    await _save(playlistsChanged: false);
    if (epgUrl.isNotEmpty) await refreshEpg();
  }

  // ----- Xtream / Stalker -----
  final Map<String, ({String? now, String? next})> shortEpg = {};
  final Map<String, DateTime> _shortEpgAt = {};

  /// Validade do EPG curto: agora/a seguir muda com o relógio —
  /// sem TTL, a grade da manhã ficava até fechar o app.
  static const shortEpgTtl = Duration(minutes: 10);
  final Map<String, String> _stalkerTokens = {};

  Future<dynamic> _getJson(Uri uri, {Map<String, String>? headers}) async {
    final res = await _client
        .get(uri, headers: {'User-Agent': appUserAgent, ...?headers})
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw Exception('O servidor respondeu ${res.statusCode}.');
    }
    return jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
  }

  Uri _xtreamUri(
    ChannelPlaylist p,
    String action, [
    Map<String, String>? extra,
  ]) => Uri.parse('${p.server}/player_api.php').replace(
    queryParameters: {
      'username': p.username ?? '',
      'password': p.password ?? '',
      'action': action,
      ...?extra,
    },
  );

  Future<List<Channel>> _fetchXtream(ChannelPlaylist p) async {
    final auth = await _getJson(
      Uri.parse('${p.server}/player_api.php').replace(
        queryParameters: {
          'username': p.username ?? '',
          'password': p.password ?? '',
        },
      ),
    );
    final userInfo = (auth as Map?)?['user_info'] as Map?;
    if (userInfo == null || '${userInfo['auth']}' != '1') {
      throw Exception('Xtream recusou o login — confira usuário e senha.');
    }
    final cats = await _getJson(_xtreamUri(p, 'get_live_categories'));
    final categories = <String, String>{
      for (final e in (cats as List? ?? const []).whereType<Map>())
        '${e['category_id']}': '${e['category_name'] ?? ''}',
    };
    final streams = await _getJson(_xtreamUri(p, 'get_live_streams'));
    return parseXtreamStreams(
      (streams as List?) ?? const [],
      categories,
      server: p.server!,
      username: p.username!,
      password: p.password!,
      playlistId: p.id,
    );
  }

  Future<ChannelPlaylist> addXtream(
    String name,
    String server,
    String username,
    String password,
  ) async {
    final playlist = ChannelPlaylist(
      id: 'pl${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Xtream' : name.trim(),
      channels: const [],
      kind: 'xtream',
      server: normalizeServer(server),
      username: username.trim(),
      password: password.trim(),
    );
    final channels = await _fetchXtream(playlist);
    if (channels.isEmpty) {
      throw const FormatException('Nenhum canal ao vivo nessa conta Xtream.');
    }
    final full = ChannelPlaylist(
      id: playlist.id,
      name: playlist.name,
      channels: channels,
      kind: 'xtream',
      server: playlist.server,
      username: playlist.username,
      password: playlist.password,
    );
    playlists.add(full);
    _markPlaylistFetched(full.id);
    await _save();
    return full;
  }

  Map<String, String> _stalkerHeaders(ChannelPlaylist p, [String? token]) => {
    'User-Agent':
        'Mozilla/5.0 (QtEmbedded; U; Linux; C) AppleWebKit/533.3 '
        '(KHTML, like Gecko) MAG200 stbapp ver: 2 rev: 250 Safari/533.3',
    'X-User-Agent': 'Model: MAG250; Link: WiFi',
    'Cookie': 'mac=${p.mac}; stb_lang=pt; timezone=America/Fortaleza',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Uri _stalkerUri(ChannelPlaylist p, Map<String, String> params) =>
      Uri.parse('${p.server}/server/load.php')
          .replace(queryParameters: {'JsHttpRequest': '1-xml', ...params});

  Future<String> _stalkerToken(ChannelPlaylist p) async {
    final cached = _stalkerTokens[p.id];
    if (cached != null) return cached;
    final hs = await _getJson(
      _stalkerUri(p, {'type': 'stb', 'action': 'handshake', 'token': ''}),
      headers: _stalkerHeaders(p),
    );
    final token = '${((hs as Map?)?['js'] as Map?)?['token'] ?? ''}';
    if (token.isEmpty) {
      throw Exception('Stalker recusou o handshake — confira portal e MAC.');
    }
    _stalkerTokens[p.id] = token;
    // get_profile ativa a sessão em muitos portais.
    try {
      await _getJson(
        _stalkerUri(p, {'type': 'stb', 'action': 'get_profile'}),
        headers: _stalkerHeaders(p, token),
      );
    } catch (_) {}
    return token;
  }

  /// Erro de autenticação do portal: HTTP 401/403 ou js.error
  /// falando de auth/token (o token guardado venceu).
  static bool _isStalkerAuthError(Object e) {
    final msg = '$e'.toLowerCase();
    return msg.contains('respondeu 401') ||
        msg.contains('respondeu 403') ||
        msg.contains('authorization failed') ||
        msg.contains('auth failed') ||
        msg.contains('invalid token') ||
        msg.contains('token expired');
  }

  static void _throwIfStalkerAuthFailed(dynamic res) {
    final js = (res as Map?)?['js'];
    final error = js is Map ? js['error']?.toString() : null;
    if (error != null && error.isNotEmpty && _isStalkerAuthError(error)) {
      throw Exception(error);
    }
  }

  /// Chamada Stalker com token: erro de auth invalida o token
  /// guardado, refaz o handshake e tenta UMA vez de novo (antes,
  /// token vencido = lista eternamente quebrada até fechar o app).
  Future<dynamic> _stalkerCall(
    ChannelPlaylist p,
    Map<String, String> params,
  ) async {
    final token = await _stalkerToken(p);
    try {
      final res = await _getJson(
        _stalkerUri(p, params),
        headers: _stalkerHeaders(p, token),
      );
      _throwIfStalkerAuthFailed(res);
      return res;
    } catch (e) {
      if (!_isStalkerAuthError(e)) rethrow;
      _stalkerTokens.remove(p.id);
      final fresh = await _stalkerToken(p);
      final res = await _getJson(
        _stalkerUri(p, params),
        headers: _stalkerHeaders(p, fresh),
      );
      _throwIfStalkerAuthFailed(res);
      return res;
    }
  }

  /// get_ordered_list paginado: portal grande devolve 14 por
  /// página — ler só a página 1 cortava a lista sem aviso.
  Future<List<dynamic>> _stalkerOrderedList(ChannelPlaylist p) async {
    final data = <dynamic>[];
    for (var page = 1; page <= 100; page++) {
      final res = await _stalkerCall(p, {
        'type': 'itv',
        'action': 'get_ordered_list',
        'genre': '*',
        'force_ch_link_check': '',
        'fav': '0',
        'sortby': 'number',
        'hd': '0',
        'p': '$page',
      });
      final js = (res as Map?)?['js'] as Map?;
      final items = (js?['data'] as List?) ?? const [];
      data.addAll(items);
      if (items.isEmpty) break;
      final total = int.tryParse('${js?['total_items'] ?? ''}');
      if (total != null) {
        if (data.length >= total) break;
        continue;
      }
      final maxPage = int.tryParse('${js?['max_page_items'] ?? ''}');
      // Sem metadado de paginação: uma página só (como antes).
      if (maxPage == null || items.length < maxPage) break;
    }
    return data;
  }

  Future<List<Channel>> _fetchStalker(ChannelPlaylist p) async {
    final genres = <String, String>{};
    try {
      final g = await _stalkerCall(p, {'type': 'itv', 'action': 'get_genres'});
      for (final e
          in (((g as Map?)?['js'] as List?) ?? const []).whereType<Map>()) {
        genres['${e['id']}'] = '${e['title'] ?? ''}';
      }
    } catch (_) {}
    var data = const <dynamic>[];
    try {
      final all = await _stalkerCall(p, {
        'type': 'itv',
        'action': 'get_all_channels',
      });
      data = (((all as Map?)?['js'] as Map?)?['data'] as List?) ?? const [];
    } catch (_) {}
    if (data.isEmpty) {
      data = await _stalkerOrderedList(p);
    }
    return parseStalkerChannels(data, playlistId: p.id, genres: genres);
  }

  Future<ChannelPlaylist> addStalker(
    String name,
    String portal,
    String mac,
  ) async {
    final playlist = ChannelPlaylist(
      id: 'pl${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Stalker' : name.trim(),
      channels: const [],
      kind: 'stalker',
      server: normalizePortal(portal),
      mac: mac.trim().toUpperCase(),
    );
    final channels = await _fetchStalker(playlist);
    if (channels.isEmpty) {
      throw const FormatException('Nenhum canal nesse portal Stalker.');
    }
    final full = ChannelPlaylist(
      id: playlist.id,
      name: playlist.name,
      channels: channels,
      kind: 'stalker',
      server: playlist.server,
      mac: playlist.mac,
    );
    playlists.add(full);
    _markPlaylistFetched(full.id);
    await _save();
    return full;
  }

  /// Rebusca os canais da lista na origem. M3U por URL também:
  /// antes ela nunca era rebuscada e o token da URL de cada
  /// canal (Pluto: JWT de ~24 h) vencia na cópia salva —
  /// canal eternamente carregando/401, enquanto o EPG (que
  /// era rebuscado) aparecia normal. M3U de arquivo/texto não
  /// tem origem pra rebuscar: mantém como está.
  Future<void> refreshPlaylist(ChannelPlaylist p) async {
    final List<Channel> channels;
    switch (p.kind) {
      case 'xtream':
        channels = await _fetchXtream(p);
      case 'stalker':
        channels = await _fetchStalker(p);
      default:
        final source = p.sourceUrl ?? '';
        if (source.isEmpty) return;
        final res = await _client
            .get(Uri.parse(source), headers: {'User-Agent': appUserAgent})
            .timeout(const Duration(seconds: 20));
        if (res.statusCode != 200) {
          throw Exception('A lista respondeu ${res.statusCode}.');
        }
        final body = decodeGzipTextBytes(res.bodyBytes);
        channels = [
          for (final c in await parseM3uMaybeIsolate(body))
            c.withPlaylistId(p.id),
        ];
        final declared = parseM3uEpgUrl(body);
        if (epgUrl.isEmpty && declared != null && declared.isNotEmpty) {
          epgUrl = declared;
          unawaited(refreshEpg().catchError((_) {}));
        }
    }
    // Resposta vazia não apaga a última lista boa.
    if (channels.isEmpty) return;
    final i = playlists.indexWhere((e) => e.id == p.id);
    if (i < 0) return;
    _markPlaylistFetched(p.id);
    if (channelListFingerprint(channels) ==
        channelListFingerprint(playlists[i].channels)) {
      // Igual à salva: só renova o prazo (meta pequena), sem
      // trocar a lista, re-salvar tudo nem reconstruir a tela.
      await _save(playlistsChanged: false, notify: false);
      return;
    }
    final current = playlists[i];
    playlists[i] = ChannelPlaylist(
      id: current.id,
      name: current.name,
      channels: channels,
      sourceUrl: current.sourceUrl,
      kind: current.kind,
      server: current.server,
      username: current.username,
      password: current.password,
      mac: current.mac,
    );
    await _save();
  }

  ChannelPlaylist? _playlistOf(Channel c) {
    for (final p in playlists) {
      if (p.id == c.playlistId) return p;
    }
    return null;
  }

  /// URL final pra tocar: Stalker resolve o cmd via create_link;
  /// M3U com token vencido rebusca a lista e devolve a URL
  /// fresca do mesmo canal (app aberto por dias, token de
  /// ~24 h — sem isso é 401 mesmo com a lista atualizada na
  /// abertura). Rebusca falhou: devolve a salva e o player
  /// mostra o erro de verdade.
  // Sessão Pluto do próprio aparelho (cache em memória):
  // token + stitcherParams do boot.pluto.tv, validade curta.
  String? _plutoToken;
  String? _plutoStitcher;
  DateTime? _plutoSessionAt;
  String? _plutoClientId;

  Future<({String token, String stitcher})?> _plutoSession({
    bool force = false,
  }) async {
    final at = _plutoSessionAt;
    if (!force &&
        _plutoToken != null &&
        _plutoStitcher != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(hours: 3)) {
      return (token: _plutoToken!, stitcher: _plutoStitcher!);
    }
    // clientID novo a cada sessão forçada: sessão invalidada
    // não volta com o mesmo aparelho fingindo ser o mesmo.
    if (force || _plutoClientId == null) {
      final now = DateTime.now().microsecondsSinceEpoch;
      _plutoClientId =
          '${now.toRadixString(16).padLeft(8, '0')}-'
          '${(now >> 16).toRadixString(16).padLeft(4, '0')}-'
          '11f1-8000-6045bd35f6ec';
    }
    try {
      final uri = Uri.https('boot.pluto.tv', '/v4/start', {
        'appName': 'web',
        'appVersion': '8.1.0',
        'deviceVersion': '133.0.0',
        'deviceModel': 'web',
        'deviceMake': 'chrome',
        'deviceType': 'web',
        'clientID': _plutoClientId!,
        'clientModelNumber': '1.0.0',
        'serverSideAds': 'false',
        'architecture': 'x86_64',
        'buildVersion': '1.0.0',
        'drmCapabilities': 'widevine:L3',
      });
      final res = await _client
          .get(
            uri,
            headers: const {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/133.0.0.0 Safari/537.36',
              'Origin': 'https://pluto.tv',
              'Referer': 'https://pluto.tv/',
            },
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(res.body) as Map;
      final token = '${j['sessionToken'] ?? ''}';
      final stitcher = '${j['stitcherParams'] ?? ''}';
      if (token.isEmpty || stitcher.isEmpty) return null;
      _plutoToken = token;
      _plutoStitcher = stitcher;
      _plutoSessionAt = DateTime.now();
      return (token: token, stitcher: stitcher);
    } catch (_) {
      return null;
    }
  }

  /// URL Pluto com sessão própria; null se não for Pluto ou a
  /// sessão não veio (quem chama cai pra URL da lista).
  Future<String?> plutoOwnSessionUrl(String url, {bool force = false}) async {
    final id = plutoChannelId(url);
    if (id == null) return null;
    final s = await _plutoSession(force: force);
    if (s == null) return null;
    return buildPlutoStreamUrl(id, s.stitcher, s.token);
  }

  /// Fontes do canal já na ordem de tentativa por pontos da
  /// hierarquia (item 3 da 0.0.51): canal de extensão
  /// multi-fonte desce pra próxima sozinho se a primeira cair.
  /// Lista própria tem uma URL só — fila de um item.
  Future<List<StreamSource>> resolveSources(Channel channel) async {
    // Canal mesclado: resolve cada variante na ordem da fila
    // e concatena — o player desce pra próxima fonte do
    // MESMO canal sozinho se a primeira cair. Variante que
    // falha ao resolver (sessão/link) é pulada, não derruba
    // as outras; teto de variantes resolvidas pra lista
    // gigante não virar enxurrada de create_link.
    if (channel.mergedVariants.length > 1) {
      final out = <StreamSource>[];
      final seenUrls = <String>{};
      Object? firstError;
      // Resolver variantes também respeita o teto de
      // concorrência (lote pequeno em aparelho fraco).
      final resolved = await runLimitedTasks([
        for (final variant in channel.mergedVariants.take(5))
          () async {
            try {
              return await resolveSources(variant);
            } catch (e) {
              firstError ??= e;
              return const <StreamSource>[];
            }
          },
      ], limit: appSettings.effectiveSourceSearchConcurrency);
      for (final sources in resolved) {
        for (final source in sources) {
          final url = source.url ?? '';
          if (url.isNotEmpty && seenUrls.add(url)) out.add(source);
        }
      }
      if (out.isEmpty && firstError != null) throw firstError!;
      // Fontes resolvidas das variantes seguem a mesma
      // hierarquia estrita (chegar de outra variante antes
      // não fura grupo), com codec pesado por último na TV.
      final alive = out
          .where(
            (src) =>
                src.automaticPlayable &&
                !isSourceDead(src) &&
                !sourceHostCoolingDown(src),
          )
          .toList();
      return orderSourceAttempts(
        AppSettings.deviceIsTv
            ? capSourcesForWeakTv(
                alive,
                availableMemoryMb: AppSettings.deviceAvailableMemoryMb,
                preferredMaxHeight: ramBrain.plan?.preferredMaxHeight,
                caps: AppSettings.deviceCapabilities,
                weakContainment: AppSettings.weakTv,
                hierarchy: appSettings.sourceHierarchy,
                languagePrimary: appSettings.audioPrimary,
                languageSecondary:
                    appSettings.audioSecondary ?? appSettings.subPrimary,
              )
            : alive,
        hierarchy: appSettings.sourceHierarchy,
        heavyCodecLast: AppSettings.weakTv,
        languagePrimary: appSettings.audioPrimary,
        languageSecondary: appSettings.audioSecondary ?? appSettings.subPrimary,
        maxAttempts: 5,
      );
    }
    if (channel.isExtension && addonStore != null) {
      final addon = addonStore!.enabled
          .where((a) => a.manifest.id == channel.addonId)
          .firstOrNull;
      if (addon != null) {
        final sources = await addonStore!.client.streams(
          addon,
          channel.sourceType ?? 'tv',
          channel.sourceId ?? '',
        );
        final http = sources
            .where(
              (s) =>
                  s.automaticPlayable &&
                  !isSourceDead(s) &&
                  !sourceHostCoolingDown(s),
            )
            .toList();
        if (http.isNotEmpty) {
          final ordered = filterAndSortSources(
            http,
            allowed: appSettings.effectiveAllowedQualities,
            hierarchy: appSettings.sourceHierarchy,
            languagePrimary: appSettings.audioPrimary,
            languageSecondary:
                appSettings.audioSecondary ?? appSettings.subPrimary,
          );
          return orderSourceAttempts(
            AppSettings.deviceIsTv
                ? capSourcesForWeakTv(
                    ordered.visible,
                    availableMemoryMb: AppSettings.deviceAvailableMemoryMb,
                    preferredMaxHeight: ramBrain.plan?.preferredMaxHeight,
                    caps: AppSettings.deviceCapabilities,
                    weakContainment: AppSettings.weakTv,
                    hierarchy: appSettings.sourceHierarchy,
                    languagePrimary: appSettings.audioPrimary,
                    languageSecondary:
                        appSettings.audioSecondary ?? appSettings.subPrimary,
                  )
                : ordered.visible,
            hierarchy: appSettings.sourceHierarchy,
            heavyCodecLast: AppSettings.weakTv,
            languagePrimary: appSettings.audioPrimary,
            languageSecondary:
                appSettings.audioSecondary ?? appSettings.subPrimary,
            maxAttempts: 5,
          );
        }
      }
      return const [];
    }
    final url = await resolveUrl(channel);
    return [
      StreamSource(
        addonId: 'canais',
        addonName: channel.group ?? 'Canais',
        name: channel.name,
        url: url,
        httpHeaders: playbackHeaders(channel.httpHeaders, isLive: true),
      ),
    ];
  }

  Future<String> resolveUrl(Channel channel) async {
    // Canal de extensão: stream/{type}/{id} na hora de abrir,
    // melhor fonte pela hierarquia estrita.
    if (channel.isExtension && addonStore != null) {
      final sources = await resolveSources(channel);
      return sources.isEmpty ? channel.url : sources.first.url!;
    }
    // Pluto: sessão do próprio aparelho vence a compartilhada
    // da lista (IP de outra cidade no JWT = sessão invalidada
    // no meio, tela preta). Sem sessão, segue o caminho normal.
    final own = await plutoOwnSessionUrl(channel.url);
    if (own != null) return own;
    final p = _playlistOf(channel);
    if (p != null &&
        p.kind == 'm3u' &&
        (p.sourceUrl ?? '').isNotEmpty &&
        channelTokenExpired(channel.url)) {
      try {
        await refreshPlaylist(p);
        final fresh = _playlistOf(channel)?.channels
            .where((c) => c.key == channel.key);
        if (fresh != null && fresh.isNotEmpty) return fresh.first.url;
      } catch (_) {}
      return channel.url;
    }
    if (p == null || p.kind != 'stalker' || channel.cmd == null) {
      return channel.url;
    }
    final res = await _stalkerCall(p, {
      'type': 'itv',
      'action': 'create_link',
      'cmd': channel.cmd!,
      'series': '0',
      'forced_storage': '0',
      'disable_ad': '0',
      'download': '0',
      'force_ch_link_check': '0',
    });
    final cmd = stripStalkerCmd(
      '${(((res as Map?)?['js'] as Map?)?['cmd'] ?? '')}',
    );
    return cmd.isEmpty ? channel.url : cmd;
  }

  /// EPG curto do Xtream pro canal selecionado (cache em memória).
  Future<void> loadShortEpg(Channel channel) async {
    final p = _playlistOf(channel);
    if (p == null || p.kind != 'xtream' || channel.streamId == null) return;
    final at = _shortEpgAt[channel.key];
    if (shortEpg.containsKey(channel.key) &&
        at != null &&
        DateTime.now().difference(at) < shortEpgTtl) {
      return;
    }
    try {
      final j = await _getJson(
        _xtreamUri(p, 'get_short_epg', {
          'stream_id': channel.streamId!,
          'limit': '2',
        }),
      );
      shortEpg[channel.key] = parseXtreamShortEpg(
        (j as Map).cast<String, dynamic>(),
      );
      _shortEpgAt[channel.key] = DateTime.now();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> refreshEpg() {
    if (epgUrl.isEmpty) return Future.value();
    // Abertura chama de mais de um ponto: uma busca só.
    if (_epgLoad != null && _epgLoadUrl == epgUrl) return _epgLoad!;
    _epgLoadUrl = epgUrl;
    return _epgLoad = () async {
      try {
        final res = await _client
            .get(Uri.parse(epgUrl), headers: {'User-Agent': appUserAgent})
            .timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) {
          throw Exception('O EPG respondeu ${res.statusCode}.');
        }
        epg = Epg.parse(decodeEpgBytes(res.bodyBytes));
        _epgFetchedAt = DateTime.now();
        _epgFetchedUrl = epgUrl;
        notifyListeners();
      } finally {
        _epgLoad = null;
      }
    }();
  }
}

/// ---------- Xtream Codes (servidor/usuário/senha do usuário) ----------

String normalizeServer(String raw) {
  var s = raw.trim();
  if (!s.contains('://')) s = 'http://$s';
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

String _b64(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  try {
    // Título do Xtream vem em base64 muitas vezes SEM o padding
    // final (e às vezes url-safe): normaliza antes de decodificar,
    // senão o título cru em base64 ia pra tela.
    var normalized = raw.trim().replaceAll('-', '+').replaceAll('_', '/');
    final remainder = normalized.length % 4;
    if (remainder != 0) normalized += '=' * (4 - remainder);
    return utf8.decode(base64.decode(normalized));
  } catch (_) {
    return raw;
  }
}

/// Canais ao vivo do Xtream a partir das respostas JSON da API.
List<Channel> parseXtreamStreams(
  List<dynamic> streams,
  Map<String, String> categories, {
  required String server,
  required String username,
  required String password,
  required String playlistId,
}) {
  final out = <Channel>[];
  for (final e in streams.whereType<Map>()) {
    // Item a item: stream malformado não derruba a lista toda.
    try {
      final j = e.cast<String, dynamic>();
      final id = '${j['stream_id'] ?? ''}';
      if (id.isEmpty) continue;
      String? text(dynamic v) {
        final t = v?.toString() ?? '';
        return t.isEmpty ? null : t;
      }

      // Arquivo do painel: tv_archive=1 liga o catch-up e
      // tv_archive_duration é a janela em dias (pode vir 0/
      // ausente com arquivo ligado — aí o tipo marca e a
      // janela fica desconhecida).
      final hasArchive = '${j['tv_archive'] ?? ''}' == '1';
      final archiveDays = int.tryParse('${j['tv_archive_duration'] ?? ''}');
      out.add(
        Channel(
          name: '${j['name'] ?? 'Canal'}',
          url: '$server/live/$username/$password/$id.m3u8',
          logo: text(j['stream_icon']),
          group: categories['${j['category_id']}'],
          tvgId: text(j['epg_channel_id']),
          number: int.tryParse('${j['num'] ?? ''}'),
          playlistId: playlistId,
          streamId: id,
          catchupDays: hasArchive && (archiveDays ?? 0) > 0
              ? archiveDays
              : null,
          catchupType: hasArchive ? 'xtream' : null,
        ),
      );
    } catch (_) {}
  }
  return out;
}

/// EPG curto do Xtream: agora/a seguir (títulos vêm em base64).
({String? now, String? next}) parseXtreamShortEpg(Map<String, dynamic> j) {
  final list = (j['epg_listings'] as List?) ?? const [];
  final titles = [
    for (final e in list.whereType<Map>())
      _b64((e.cast<String, dynamic>())['title']?.toString()),
  ];
  return (
    now: titles.isNotEmpty && titles.first.isNotEmpty ? titles.first : null,
    next: titles.length > 1 && titles[1].isNotEmpty ? titles[1] : null,
  );
}

/// ---------- Stalker / MAG (portal + MAC do usuário) ----------

/// Aceita portal com ou sem /c/ no fim; devolve a base sem barra.
String normalizePortal(String raw) {
  var s = normalizeServer(raw);
  if (s.endsWith('/c')) s = s.substring(0, s.length - 2);
  return s;
}

/// cmd do Stalker costuma vir "ffmpeg http://..." — tira o prefixo.
String stripStalkerCmd(String cmd) {
  var c = cmd.trim();
  for (final prefix in ['ffmpeg ', 'ffrt ', 'ffrt2 ', 'ffrt3 ', 'auto ']) {
    if (c.toLowerCase().startsWith(prefix)) c = c.substring(prefix.length);
  }
  return c.trim();
}

/// Canais do get_all_channels/get_ordered_list (js.data).
List<Channel> parseStalkerChannels(
  List<dynamic> data, {
  required String playlistId,
  Map<String, String> genres = const {},
}) {
  final out = <Channel>[];
  for (final e in data.whereType<Map>()) {
    // Item a item: canal malformado não derruba a lista toda.
    try {
      final j = e.cast<String, dynamic>();
      final cmd = stripStalkerCmd('${j['cmd'] ?? ''}');
      if (cmd.isEmpty) continue;
      String? text(dynamic v) {
        final t = v?.toString() ?? '';
        return t.isEmpty ? null : t;
      }

      out.add(
        Channel(
          name: '${j['name'] ?? 'Canal'}',
          url: cmd,
          logo: text(j['logo']),
          group:
              genres['${j['tv_genre_id']}'] ??
              text(j['genre']) ??
              text(j['tv_genre']),
          number: int.tryParse('${j['number'] ?? ''}'),
          playlistId: playlistId,
          cmd: cmd,
          streamId: '${j['id'] ?? ''}',
        ),
      );
    } catch (_) {}
  }
  return out;
}

/// Formulário único de lista IPTV (criação e edição completa,
/// item 5 da 0.0.51): mesmo formulário na aba Canais e nas
/// Configurações — M3U (URL/arquivo/colar), Xtream e Stalker,
/// com credenciais. Editando, vem preenchido e mantém a lista.
Future<void> showPlaylistForm(
  BuildContext context,
  ChannelStore store, {
  ChannelPlaylist? existing,
}) async {
  final name = TextEditingController(text: existing?.name ?? '');
  final source = TextEditingController(
    text: existing == null
        ? ''
        : existing.kind == 'm3u'
        ? (existing.sourceUrl ?? '')
        : (existing.server ?? ''),
  );
  final user = TextEditingController(
    text: existing?.kind == 'stalker'
        ? (existing?.mac ?? '')
        : (existing?.username ?? ''),
  );
  final pass = TextEditingController(text: existing?.password ?? '');
  var kind = existing?.kind ?? 'm3u';
  var mode = 'url';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text(
          existing == null ? 'Adicionar lista de canais' : 'Editar lista',
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'm3u', label: Text('M3U')),
                    ButtonSegment(value: 'xtream', label: Text('Xtream')),
                    ButtonSegment(value: 'stalker', label: Text('Stalker')),
                  ],
                  selected: {kind},
                  onSelectionChanged: (v) => setLocal(() => kind = v.first),
                ),
                const SizedBox(height: PoteSpace.sm),
                TextField(
                  contextMenuBuilder: poteTextContextMenu(),
                  controller: name,
                  decoration: const InputDecoration(
                    labelText: 'Nome da lista',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: PoteSpace.sm),
                if (kind == 'm3u') ...[
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'url', label: Text('URL')),
                      ButtonSegment(value: 'file', label: Text('Arquivo')),
                      ButtonSegment(value: 'text', label: Text('Colar')),
                    ],
                    selected: {mode},
                    onSelectionChanged: (v) => setLocal(() => mode = v.first),
                  ),
                  const SizedBox(height: PoteSpace.sm),
                  TextField(
                    contextMenuBuilder: poteTextContextMenu(),
                    controller: source,
                    minLines: mode == 'text' ? 5 : 1,
                    maxLines: mode == 'text' ? 8 : 1,
                    decoration: InputDecoration(
                      labelText: switch (mode) {
                        'url' => 'URL da lista .m3u/.m3u8',
                        'file' => 'Caminho do arquivo neste aparelho',
                        _ => 'Conteúdo da lista',
                      },
                      isDense: true,
                    ),
                  ),
                ] else if (kind == 'xtream') ...[
                  TextField(
                    contextMenuBuilder: poteTextContextMenu(),
                    controller: source,
                    decoration: const InputDecoration(
                      labelText: 'Servidor (ex.: http://servidor:8080)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: PoteSpace.sm),
                  TextField(
                    contextMenuBuilder: poteTextContextMenu(),
                    controller: user,
                    decoration: const InputDecoration(
                      labelText: 'Usuário',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: PoteSpace.sm),
                  TextField(
                    contextMenuBuilder: poteTextContextMenu(obscureText: true),
                    controller: pass,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Senha',
                      isDense: true,
                    ),
                  ),
                ] else ...[
                  TextField(
                    contextMenuBuilder: poteTextContextMenu(),
                    controller: source,
                    decoration: const InputDecoration(
                      labelText: 'Portal (ex.: http://portal/c/)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: PoteSpace.sm),
                  TextField(
                    contextMenuBuilder: poteTextContextMenu(),
                    controller: user,
                    decoration: const InputDecoration(
                      labelText: 'MAC (ex.: 00:1A:79:XX:XX:XX)',
                      isDense: true,
                    ),
                  ),
                ],
                if (kind != 'm3u') ...[
                  const SizedBox(height: PoteSpace.xs),
                  Text(
                    'As credenciais ficam só neste aparelho.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.62),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(existing == null ? 'Adicionar' : 'Salvar'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    final playlist = existing != null
        ? await store.updatePlaylist(
            existing,
            name: name.text,
            kind: kind,
            source: source.text,
            mode: mode,
            username: user.text,
            password: pass.text,
          )
        : switch (kind) {
            'xtream' => await store.addXtream(
              name.text,
              source.text,
              user.text,
              pass.text,
            ),
            'stalker' => await store.addStalker(
              name.text,
              source.text,
              user.text,
            ),
            _ => switch (mode) {
              'file' => await store.addFromFile(name.text, source.text),
              'text' => await store.addFromText(name.text, source.text),
              _ => await store.addFromUrl(name.text, source.text),
            },
          };
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${playlist.name}: ${playlist.channels.length} canais.',
          ),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }
}

/// Aba Canais: grade com número/logo/nome, busca, favoritos, grupos,
/// agora/a seguir do EPG e prévia opcional (desligada por padrão).
class ChannelsPage extends StatefulWidget {
  const ChannelsPage({
    super.key,
    required this.store,
    required this.settings,
    required this.openChannel,
    this.openChannelInList,
    this.embeddedPlayerBuilder,
    this.retapTick,
  });
  final ChannelStore store;
  final AppSettings settings;

  /// Abre o canal no player (injetado pra não acoplar navegação).
  final Future<void> Function(BuildContext, Channel) openChannel;

  /// Igual, levando a lista do contexto (categoria/fonte/busca
  /// atual) pra navegação rápida lateral dentro do player.
  final Future<void> Function(BuildContext, Channel, List<Channel>, String)?
  openChannelInList;

  /// Player embutido da página de assistir no celular (vídeo no
  /// topo, EPG embaixo). Null = PlayerPage ao vivo de verdade;
  /// injetável pra teste não subir libmpv.
  final Widget Function(BuildContext, Channel)? embeddedPlayerBuilder;

  /// Toque repetido na aba Canais (Shell): volta pra Todos.
  final ValueListenable<(int, int)>? retapTick;

  @override
  State<ChannelsPage> createState() => _ChannelsPageState();
}

class _ChannelsPageState extends State<ChannelsPage> {
  String _query = '';
  String? _group;
  bool _onlyFavorites = false;
  bool _onlySports = false;
  bool _onlyRecents = false;
  Channel? _selected;
  final _searchController = TextEditingController();

  /// Abertura de canal em andamento (resolvendo/tocando):
  /// clique repetido em canal — lista, Esportes, recentes,
  /// extensão — não dispara outra resolução nem empilha
  /// player, igual ao _busyPlay do Assistir (bug dos episódios
  /// de 16/12/2026, agora no canal). Solta quando o player
  /// fecha; a troca de canal DENTRO do player não passa aqui.
  bool _openingChannel = false;

  @override
  void initState() {
    super.initState();
    widget.retapTick?.addListener(_onRetap);
    // Abre com a última lista boa já restaurada; revalida
    // por trás só o que venceu o prazo.
    widget.store.ensureChannelsFresh();
  }

  void _onRetap() {
    if (!mounted || widget.retapTick?.value.$1 != 4) return;
    _selectCategory();
    widget.store.ensureChannelsFresh();
  }

  @override
  void dispose() {
    widget.retapTick?.removeListener(_onRetap);
    _searchController.dispose();
    super.dispose();
  }

  /// Categoria é escolha única: selecionar Esportes/Favoritos/
  /// uma pasta limpa as outras (e a busca). Antes os filtros
  /// compunham em E — pasta "Filmes" selecionada + Esportes
  /// dava interseção vazia, mas a contagem ao lado do nome é
  /// global: "Esportes 12" com lista vazia ao clicar.
  void _selectCategory({
    String? group,
    bool favorites = false,
    bool sports = false,
    bool recents = false,
  }) {
    setState(() {
      _group = group;
      _onlyFavorites = favorites;
      _onlySports = sports;
      _onlyRecents = recents;
      _query = '';
      _searchController.clear();
    });
  }

  /// Recentes na ordem assistida, já como canal mesclado:
  /// recente gravado numa variante abre o representante, e
  /// duas variantes do mesmo canal viram um recente só.
  List<Channel> _mergedRecents(ChannelStore store, List<Channel> merged) {
    final byAnyKey = <String, Channel>{};
    for (final c in merged) {
      byAnyKey[c.key] = c;
      for (final v in c.mergedVariants) {
        byAnyKey[v.key] = c;
      }
    }
    final seen = <String>{};
    return [
      for (final raw in store.recentChannels)
        if (byAnyKey[raw.key] != null && seen.add(byAnyKey[raw.key]!.key))
          byAnyKey[raw.key]!,
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Canais'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_input_antenna_outlined),
            tooltip: 'TV aberta',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const OpenTvPage())),
          ),
          IconButton(
            icon: const Icon(Icons.playlist_add),
            tooltip: 'Adicionar lista (M3U, Xtream ou Stalker)',
            onPressed: _addPlaylist,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Listas e EPG',
            onPressed: _manage,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([widget.store, widget.settings]),
        builder: (context, _) {
          final store = widget.store;
          if (store.playlists.isEmpty && store.extensionChannels.isEmpty) {
            return _empty(
              'Nenhuma lista ainda.\n'
              'O PotePlay não traz lista embutida: adicione a sua '
              'M3U/M3U8, Xtream Codes ou Stalker/MAG — ou instale '
              'uma extensão com catálogo de canais ao vivo, que '
              'eles aparecem aqui mesclados. '
              'Credenciais ficam só neste aparelho.',
              FilledButton.icon(
                onPressed: _addPlaylist,
                icon: const Icon(Icons.playlist_add, size: 18),
                label: const Text('Adicionar lista'),
              ),
            );
          }
          // Um canal só por mescla de variantes (qualidade/
          // codec/fonte); teto do aparelho já aplicado.
          final all = store.mergedChannels;
          // Filtro por fonte (item 6): combina com categoria,
          // busca, favoritos, esportes e recentes; última fonte
          // lembrada por perfil. Fonte que sumiu = todas.
          final sourceKeys = {for (final src in store.channelSources) src.key};
          final sourceFilter =
              sourceKeys.contains(widget.settings.channelsSourceFilter)
              ? widget.settings.channelsSourceFilter
              : null;
          bool inSource(Channel c) =>
              sourceFilter == null || channelForSource(c, sourceFilter) != null;
          bool matchesQuery(Channel c) =>
              _query.isEmpty ||
              c.name.toLowerCase().contains(_query.toLowerCase()) ||
              c.mergedVariants.any(
                (v) => v.name.toLowerCase().contains(_query.toLowerCase()),
              );
          // Todos: mesclado inteiro, categorias mescladas pelo
          // dicionário e fallback entre fontes. Fonte clicada:
          // só os canais/categorias/variantes daquela fonte.
          final baseAll = sourceFilter == null
              ? all
              : [for (final c in all) ?channelForSource(c, sourceFilter)];
          // Categorias equivalentes mescladas; Esportes sai
          // daqui porque a linha agregadora Esportes já cobre
          // (grupo + nome), sem duplicar na tela.
          final groups = [
            for (final g in mergedChannelCategories(baseAll))
              if (g.key != 'esportes') g,
          ];
          // Índice de cada chave na lista inteira, só pros
          // recentes (a chave monta regex: nada de indexWhere
          // por canal numa lista grande de TV fraca).
          final indexByKey = store.indexByKey;
          final filtered = _onlyRecents
              ? [
                  // Recentes na ordem assistida (mais novo
                  // primeiro); o índice segue sendo o da lista
                  // inteira, pra numeração não mudar.
                  for (final c in _mergedRecents(store, all))
                    if (inSource(c) && matchesQuery(c))
                      (
                        index: indexByKey[c.key] ?? 0,
                        channel: sourceFilter == null
                            ? c
                            : channelForSource(c, sourceFilter)!,
                      ),
                ]
              : [
                  for (final c in baseAll)
                    if ((_group == null || channelInCategory(c, _group!)) &&
                        (!_onlyFavorites || store.isFavorite(c)) &&
                        (!_onlySports || channelLooksSports(c)) &&
                        matchesQuery(c))
                      (index: indexByKey[c.key] ?? 0, channel: c),
                ];
          // Tela inteira em colunas: categorias | canais | grade.
          // Sem reprodução na lista: vídeo só no player.
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1000;
              final medium = constraints.maxWidth >= 680;
              final channelsCol = Column(
                children: [
                  _searchBar(),
                  Expanded(child: _channelList(filtered, mobile: !medium)),
                ],
              );
              if (!medium) return _mobileHome(groups, baseAll, filtered, all);
              // Organização da referência (TV/PC): categorias 1/4
              // e, no restante, cada linha é o botão do canal
              // (1/4 da tela) com o EPG dele como continuação da
              // própria linha — não é coluna separada de grade.
              // Médio: categorias 1/3 + canais 2/3, sem EPG largo.
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 1,
                      child: _categoryColumn(groups, baseAll, all),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 3, child: _wideChannels(filtered)),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 1,
                    child: _categoryColumn(groups, baseAll, all),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(flex: 2, child: channelsCol),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Celular: categorias (Todos, Favoritos e as pastas da lista
  /// IPTV/extensão) com busca no topo. Tocar numa categoria vai
  /// direto pro player no topo (primeiro canal dela), estilo
  /// YouTube — sem lista intermediária; embaixo do player fica a
  /// lista rolável dos canais da categoria com EPG por linha.
  /// Buscando, os resultados aparecem aqui e tocar abre igual.
  /// Busca + estilo de visualização (lista com EPG, grade de
  /// quadradinhos, lista compacta — item 7, lembrado por perfil).
  Widget _searchBar() {
    final mode = widget.settings.channelsViewMode;
    final margin = PoteSpace.pageMargin(
      width: MediaQuery.sizeOf(context).width,
      tv: widget.settings.isTvLayout,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(margin, 10, margin, 6),
      child: Row(
        children: [
          Expanded(
            child: FakeGlassSurface(
              radius: PoteRadius.field(context.geometry.radii),
              child: TextField(
                contextMenuBuilder: poteTextContextMenu(),
                controller: _searchController,
                decoration: const InputDecoration(
                  labelText: 'Buscar canal',
                  prefixIcon: Icon(Icons.search, size: 18),
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ),
          PopupMenuButton<ChannelsViewMode>(
            icon: Icon(switch (mode) {
              ChannelsViewMode.grid => Icons.grid_view_outlined,
              ChannelsViewMode.compact => Icons.view_list_outlined,
              ChannelsViewMode.list => Icons.view_agenda_outlined,
            }),
            tooltip: 'Estilo de visualização: ${mode.label}',
            initialValue: mode,
            onSelected: widget.settings.setChannelsViewMode,
            itemBuilder: (_) => [
              for (final m in ChannelsViewMode.values)
                PopupMenuItem(
                  value: m,
                  child: Row(
                    children: [
                      Icon(switch (m) {
                        ChannelsViewMode.grid => Icons.grid_view_outlined,
                        ChannelsViewMode.compact => Icons.view_list_outlined,
                        ChannelsViewMode.list => Icons.view_agenda_outlined,
                      }, size: 18),
                      const SizedBox(width: PoteSpace.sm),
                      Text(m.label),
                      if (m == mode) ...[
                        const SizedBox(width: PoteSpace.xs),
                        const Icon(Icons.check, size: 16),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _openTile(
    Channel channel, {
    bool mobile = false,
    List<Channel> mobileChannels = const [],
    String mobileTitle = 'Canais',
  }) {
    setState(() => _selected = channel);
    widget.store.loadShortEpg(channel);
    if (mobile) {
      _watchMobile(
        channel,
        channels: mobileChannels.isEmpty ? [channel] : mobileChannels,
        title: mobileTitle,
      );
    } else {
      _open(channel, channels: mobileChannels, title: mobileTitle);
    }
  }

  /// Lista nos estilos grade/compacta (e lista simples no médio).
  Widget _channelList(
    List<({int index, Channel channel})> filtered, {
    bool mobile = false,
    String mobileTitle = 'Canais',
  }) {
    if (filtered.isEmpty) return _empty('Nenhum canal com esse filtro.', null);
    final mobileChannels = [for (final f in filtered) f.channel];
    return switch (widget.settings.channelsViewMode) {
      ChannelsViewMode.grid => GridView.builder(
        padding: const EdgeInsets.all(PoteSpace.md),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 156,
          mainAxisSpacing: PoteSpace.sm,
          crossAxisSpacing: PoteSpace.sm,
          childAspectRatio: 0.86,
        ),
        itemCount: filtered.length,
        itemBuilder: (context, i) => _gridTile(
          filtered[i].channel,
          filtered[i].index,
          mobile: mobile,
          mobileChannels: mobileChannels,
          mobileTitle: mobileTitle,
        ),
      ),
      ChannelsViewMode.compact => ListView.builder(
        itemCount: filtered.length,
        itemBuilder: (context, i) => _compactTile(
          filtered[i].channel,
          filtered[i].index,
          mobile: mobile,
          mobileChannels: mobileChannels,
          mobileTitle: mobileTitle,
        ),
      ),
      ChannelsViewMode.list => ListView.builder(
        itemCount: filtered.length,
        itemBuilder: (context, i) => _tile(
          filtered[i].channel,
          filtered[i].index,
          mobile: mobile,
          mobileChannels: mobileChannels,
          mobileTitle: mobileTitle,
        ),
      ),
    };
  }

  /// Largo: lista com EPG é o padrão; grade/compacta trocam o
  /// corpo mantendo busca e categorias.
  Widget _wideChannels(List<({int index, Channel channel})> filtered) {
    if (widget.settings.channelsViewMode == ChannelsViewMode.list) {
      return _channelRows(filtered);
    }
    return Column(
      children: [
        _searchBar(),
        Expanded(child: _channelList(filtered)),
      ],
    );
  }

  Widget _gridTile(
    Channel channel,
    int index, {
    bool mobile = false,
    List<Channel> mobileChannels = const [],
    String mobileTitle = 'Canais',
  }) {
    final store = widget.store;
    final favorite = store.isFavorite(channel);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: _selected?.key == channel.key
          ? scheme.primaryContainer
          : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
        onTap: () => _openTile(
          channel,
          mobile: mobile,
          mobileChannels: mobileChannels,
          mobileTitle: mobileTitle,
        ),
        onLongPress: () => _open(channel),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Center(
                      child: SmartLogo(
                        url: channel.logo,
                        width: 84,
                        height: 84,
                        radius: appSettings.geoRadius(10),
                        fallback: const Icon(Icons.live_tv_outlined, size: 34),
                      ),
                    ),
                    if (favorite)
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Icon(
                          Icons.star,
                          size: 16,
                          color: scheme.tertiary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: PoteSpace.xs),
              Text(
                '${store.numberOf(channel, index)} · ${channel.name}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _compactTile(
    Channel channel,
    int index, {
    bool mobile = false,
    List<Channel> mobileChannels = const [],
    String mobileTitle = 'Canais',
  }) {
    final store = widget.store;
    final favorite = store.isFavorite(channel);
    final epg = store.epg?.nowNext(channel);
    final short = store.shortEpg[channel.key];
    final nowLabel = epg?.now?.title ?? short?.now ?? channel.group;
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -2),
      selected: _selected?.key == channel.key,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${store.numberOf(channel, index)}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
          ),
          const SizedBox(width: PoteSpace.xs),
          SmartLogo(
            url: channel.logo,
            width: 38,
            height: 38,
            radius: appSettings.geoRadius(6),
            padding: 3,
            fallback: const Icon(Icons.live_tv_outlined, size: 16),
          ),
        ],
      ),
      title: Text(channel.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: nowLabel == null
          ? null
          : Text(
              nowLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
      trailing: IconButton(
        icon: Icon(
          favorite ? Icons.star : Icons.star_border,
          size: 18,
          color: favorite ? Theme.of(context).colorScheme.tertiary : null,
        ),
        tooltip: favorite ? 'Desfavoritar' : 'Favoritar',
        onPressed: () => store.toggleFavorite(channel),
      ),
      onTap: () => _openTile(
        channel,
        mobile: mobile,
        mobileChannels: mobileChannels,
        mobileTitle: mobileTitle,
      ),
      onLongPress: () => _open(channel),
    );
  }

  Widget _mobileHome(
    List<({String key, String label, int count})> groups,
    List<Channel> all,
    List<({int index, Channel channel})> filtered,
    List<Channel> allMerged,
  ) {
    void openCategory(String title, List<Channel> channels) {
      if (channels.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Nenhum canal em $title ainda.')),
        );
        return;
      }
      _watchMobile(channels.first, channels: channels, title: title);
    }

    Widget row(String label, int count, IconData icon, VoidCallback onTap) =>
        ListTile(
          leading: Icon(icon),
          title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(count == 1 ? '1 canal' : '$count canais'),
          trailing: Icon(
            Icons.play_circle_fill,
            color: Theme.of(context).colorScheme.primary,
          ),
          onTap: onTap,
        );
    final sources = widget.store.channelSources;
    return Column(
      children: [
        _searchBar(),
        if (sources.length > 1)
          SizedBox(
            height: PoteSpace.visualControlHeight,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(
                horizontal: PoteSpace.pageMargin(
                  width: MediaQuery.sizeOf(context).width,
                  tv: widget.settings.isTvLayout,
                ),
              ),
              children: [
                // Sem chip "Todas as fontes": a categoria Todos
                // já é isso (e limpa o filtro de fonte).
                for (final src in sources) ...[
                  const SizedBox(width: PoteSpace.xs),
                  ChoiceChip(
                    label: Text('${src.label} (${src.count})'),
                    selected: widget.settings.channelsSourceFilter == src.key,
                    onSelected: (v) => widget.settings.setChannelsSourceFilter(
                      v ? src.key : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
        Expanded(
          child: _query.isNotEmpty
              ? _channelList(filtered, mobile: true, mobileTitle: 'Busca')
              : ListView(
                  padding: const EdgeInsets.symmetric(vertical: PoteSpace.xs),
                  children: [
                    row('Todos', allMerged.length, Icons.live_tv_outlined, () {
                      widget.settings.setChannelsSourceFilter(null);
                      openCategory('Todos', allMerged);
                    }),
                    if (_mergedRecents(widget.store, all).isNotEmpty)
                      row(
                        'Recentes',
                        _mergedRecents(widget.store, all).length,
                        Icons.history,
                        () => openCategory(
                          'Recentes',
                          _mergedRecents(widget.store, all),
                        ),
                      ),
                    row(
                      'Favoritos',
                      all.where((c) => widget.store.isFavorite(c)).length,
                      Icons.star_border,
                      () => openCategory('Favoritos', [
                        for (final c in all)
                          if (widget.store.isFavorite(c)) c,
                      ]),
                    ),
                    if (all.any(channelLooksSports))
                      row(
                        'Esportes',
                        all.where(channelLooksSports).length,
                        Icons.sports_soccer_outlined,
                        () => openCategory('Esportes', [
                          for (final c in all)
                            if (channelLooksSports(c)) c,
                        ]),
                      ),
                    if (groups.isNotEmpty) const Divider(height: 16),
                    for (final g in groups)
                      row(
                        g.label,
                        g.count,
                        Icons.folder_outlined,
                        () => openCategory(g.label, [
                          for (final c in all)
                            if (channelInCategory(c, g.key)) c,
                        ]),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _categoryColumn(
    List<({String key, String label, int count})> groups,
    List<Channel> all,
    List<Channel> allMerged,
  ) {
    Widget row(
      String label,
      int count,
      bool selected,
      VoidCallback onTap, {
      IconData? icon,
    }) => ListTile(
      dense: true,
      selected: selected,
      leading: icon == null ? null : Icon(icon, size: 18),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(
        '$count',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: onTap,
    );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: PoteSpace.xs),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(
            PoteSpace.md,
            PoteSpace.xxs,
            PoteSpace.md,
            PoteSpace.xs,
          ),
          child: Text(
            'Categorias',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
        row(
          'Todos',
          allMerged.length,
          _group == null &&
              !_onlyFavorites &&
              !_onlySports &&
              !_onlyRecents &&
              widget.settings.channelsSourceFilter == null,
          () {
            // Todos = todas as fontes também; sem linha
            // duplicada "Todas as fontes" na coluna.
            widget.settings.setChannelsSourceFilter(null);
            _selectCategory();
          },
          icon: Icons.live_tv_outlined,
        ),
        if (_mergedRecents(widget.store, all).isNotEmpty)
          row(
            'Recentes',
            _mergedRecents(widget.store, all).length,
            _onlyRecents,
            () => _onlyRecents
                ? _selectCategory()
                : _selectCategory(recents: true),
            icon: Icons.history,
          ),
        row(
          'Favoritos',
          // Contagem = canais que a lista mostra (favorito de
          // lista removida não conta).
          all.where((c) => widget.store.isFavorite(c)).length,
          _onlyFavorites,
          () => _onlyFavorites
              ? _selectCategory()
              : _selectCategory(favorites: true),
          icon: Icons.star_border,
        ),
        if (all.any(channelLooksSports))
          row(
            'Esportes',
            all.where(channelLooksSports).length,
            _onlySports,
            () =>
                _onlySports ? _selectCategory() : _selectCategory(sports: true),
            icon: Icons.sports_soccer_outlined,
          ),
        if (widget.store.channelSources.length > 1) ...[
          const Divider(height: 16),
          const Padding(
            padding: EdgeInsets.fromLTRB(
              PoteSpace.md,
              PoteSpace.xxs,
              PoteSpace.md,
              PoteSpace.xs,
            ),
            child: Text(
              'Fontes',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          for (final src in widget.store.channelSources)
            row(
              src.label,
              src.count,
              widget.settings.channelsSourceFilter == src.key,
              () => widget.settings.setChannelsSourceFilter(
                widget.settings.channelsSourceFilter == src.key
                    ? null
                    : src.key,
              ),
              icon: src.key.startsWith('addon:')
                  ? Icons.extension_outlined
                  : Icons.playlist_play_outlined,
            ),
        ],
        const Divider(height: 16),
        for (final g in groups)
          row(
            g.label,
            g.count,
            _group == g.key,
            () => _group == g.key
                ? _selectCategory()
                : _selectCategory(group: g.key),
          ),
      ],
    );
  }

  /// TV/PC largo: busca + régua de horas e, abaixo, uma linha
  /// por canal — botão do canal (1/4 da tela) e o EPG dele no
  /// restante da linha, como na referência. Tocar/OK no canal
  /// abre o player; o EPG é só leitura (sem parada de foco).
  Widget _channelRows(List<({int index, Channel channel})> filtered) {
    final now = DateTime.now();
    final windowStart = DateTime(now.year, now.month, now.day, now.hour);
    final windowEnd = windowStart.add(const Duration(hours: 4));
    String hhmm(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return Column(
      children: [
        _searchBar(),
        // Régua alinhada com as faixas de EPG das linhas:
        // mesmo flex do botão do canal à esquerda.
        Row(
          children: [
            const Expanded(flex: 1, child: SizedBox.shrink()),
            Expanded(
              flex: 2,
              child: _epgRuler(windowStart, windowEnd, now, hhmm),
            ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: filtered.isEmpty
              ? _empty('Nenhum canal com esse filtro.', null)
              : ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final channel = filtered[i].channel;
                    final selected = _selected?.key == channel.key;
                    return Material(
                      color: selected
                          ? Theme.of(context).colorScheme.primaryContainer
                                .withValues(alpha: 0.35)
                          : Colors.transparent,
                      child: SizedBox(
                        height: 78,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 1,
                              child: _tile(
                                channel,
                                filtered[i].index,
                                inRow: true,
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: _epgStrip(
                                channel,
                                windowStart,
                                windowEnd,
                                now,
                                hhmm,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Régua de horas compartilhada pelas linhas (marca de hora
  /// cheia, meia hora discreta, linha do agora com o horário).
  Widget _epgRuler(
    DateTime windowStart,
    DateTime windowEnd,
    DateTime now,
    String Function(DateTime) hhmm,
  ) {
    final scheme = Theme.of(context).colorScheme;
    const rulerHeight = 26.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PoteSpace.xs,
        PoteSpace.xxs,
        PoteSpace.xs,
        0,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final totalMinutes = windowEnd.difference(windowStart).inMinutes;
          double x(DateTime t) =>
              (t.difference(windowStart).inMinutes / totalMinutes * width)
                  .clamp(0, width);
          final nowX = x(now);
          return SizedBox(
            height: rulerHeight,
            child: Stack(
              children: [
                for (var h = 0; h <= 4; h++) ...[
                  Positioned(
                    left: (x(windowStart.add(Duration(hours: h))) - 20).clamp(
                      0,
                      width - 40,
                    ),
                    top: 8,
                    width: 40,
                    child: Text(
                      hhmm(windowStart.add(Duration(hours: h))),
                      textAlign: h == 0
                          ? TextAlign.left
                          : h == 4
                          ? TextAlign.right
                          : TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (h < 4)
                    Positioned(
                      left: x(windowStart.add(Duration(hours: h, minutes: 30))),
                      top: rulerHeight - 8,
                      child: Container(
                        width: 1,
                        height: 8,
                        color: scheme.outlineVariant,
                      ),
                    ),
                ],
                Positioned(
                  left: (nowX - 26).clamp(0, width - 52),
                  top: 0,
                  width: 52,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(
                        appSettings.geoRadius(8),
                      ),
                    ),
                    child: Text(
                      hhmm(now),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Faixa de EPG de um canal na própria linha: blocos
  /// proporcionais à duração na janela da régua, linha do
  /// agora cruzando. Sem grade, agora/a seguir curto ou o
  /// aviso discreto — nunca uma coluna separada.
  Widget _epgStrip(
    Channel channel,
    DateTime windowStart,
    DateTime windowEnd,
    DateTime now,
    String Function(DateTime) hhmm,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final programmes = [
      for (final p in widget.store.epg?.programmesFor(channel) ?? const [])
        if (p.start.isBefore(windowEnd) && p.stop.isAfter(windowStart)) p,
    ];
    if (programmes.isEmpty) {
      final short = widget.store.shortEpg[channel.key];
      final text = [
        if (short?.now != null) 'Agora · ${short!.now}',
        if (short?.next != null) 'A seguir · ${short!.next}',
      ].join('   ');
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          PoteSpace.sm,
          PoteSpace.xs,
          PoteSpace.sm,
          PoteSpace.xs,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text.isEmpty ? 'Sem grade pra este canal' : text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(PoteSpace.xs, 6, PoteSpace.xs, 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final totalMinutes = windowEnd.difference(windowStart).inMinutes;
          double x(DateTime t) =>
              (t.difference(windowStart).inMinutes / totalMinutes * width)
                  .clamp(0, width);
          return Stack(
            children: [
              for (final p in programmes)
                Positioned(
                  left: x(p.start) + 1,
                  top: 0,
                  width: (x(p.stop) - x(p.start) - 2).clamp(
                    28,
                    width - x(p.start),
                  ),
                  height: height,
                  child: _epgBlock(channel, p, now, hhmm),
                ),
              Positioned(
                left: x(now) - 1,
                top: 0,
                bottom: 0,
                child: Container(width: 2, color: scheme.primary),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _epgBlock(
    Channel channel,
    EpgProgramme p,
    DateTime now,
    String Function(DateTime) hhmm,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isNow = !now.isBefore(p.start) && now.isBefore(p.stop);
    final progress = isNow
        ? now.difference(p.start).inSeconds /
              p.stop.difference(p.start).inSeconds.clamp(1, 1 << 31)
        : 0.0;
    final catchupUrl = p.stop.isBefore(now)
        ? widget.store.catchupUrlForChannel(channel, p, now: now)
        : null;
    final block = Container(
      padding: const EdgeInsets.fromLTRB(PoteSpace.xs, 6, PoteSpace.xs, 6),
      decoration: BoxDecoration(
        color: isNow
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(appSettings.geoRadius(8)),
        border: Border.all(
          color: isNow ? scheme.primary : scheme.outlineVariant,
          width: isNow ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${hhmm(p.start)}–${hhmm(p.stop)}${isNow ? ' · Agora' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isNow ? FontWeight.w700 : FontWeight.w400,
              color: isNow
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: PoteSpace.xxs),
          Expanded(
            child: Text(
              p.title.isEmpty ? 'Sem título' : p.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isNow ? FontWeight.w700 : FontWeight.w400,
                color: isNow ? scheme.onPrimaryContainer : scheme.onSurface,
              ),
            ),
          ),
          if (isNow)
            LinearProgressIndicator(
              value: progress.clamp(0, 1),
              minHeight: 3,
              backgroundColor: scheme.primary.withValues(
                alpha: PoteAlpha.selected,
              ),
            ),
          if (catchupUrl != null)
            Text(
              '↩ voltar no tempo',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
        ],
      ),
    );
    if (catchupUrl == null) return block;
    return Semantics(
      button: true,
      label: 'Voltar no tempo: ${p.title}',
      child: InkWell(
        borderRadius: BorderRadius.circular(appSettings.geoRadius(8)),
        onTap: () => openChannelPlayer(
          context,
          channel.withUrl(catchupUrl),
          store: widget.store,
        ),
        child: block,
      ),
    );
  }

  Widget _empty(String text, Widget? action) => action == null
      ? PoteStateView.empty(message: text, icon: Icons.live_tv_outlined)
      : Center(
          child: Padding(
            padding: const EdgeInsets.all(PoteSpace.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PoteStateView.empty(
                  message: text,
                  icon: Icons.live_tv_outlined,
                ),
                action,
              ],
            ),
          ),
        );

  Widget _tile(
    Channel channel,
    int index, {
    bool inRow = false,
    bool mobile = false,
    List<Channel> mobileChannels = const [],
    String mobileTitle = 'Canais',
  }) {
    final store = widget.store;
    final favorite = store.isFavorite(channel);
    final epg = store.epg?.nowNext(channel);
    final short = store.shortEpg[channel.key];
    String hhmm(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return ListTile(
      dense: true,
      selected: _selected?.key == channel.key,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${store.numberOf(channel, index)}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
          ),
          const SizedBox(width: PoteSpace.sm),
          SmartLogo(
            url: channel.logo,
            width: 46,
            height: 46,
            radius: appSettings.geoRadius(6),
            padding: 3,
            fallback: const Icon(Icons.live_tv_outlined, size: 18),
          ),
        ],
      ),
      title: Text(channel.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: inRow
          ? null
          : Text(
              [
                if (epg?.now != null)
                  'Agora ${hhmm(epg!.now!.start)} · ${epg.now!.title}',
                if (epg?.next != null)
                  'A seguir ${hhmm(epg!.next!.start)} · ${epg.next!.title}',
                if (epg?.now == null && short?.now != null)
                  'Agora · ${short!.now}',
                if (epg?.now == null && short?.next != null)
                  'A seguir · ${short!.next}',
                if (epg?.now == null &&
                    short?.now == null &&
                    channel.group != null)
                  channel.group!,
              ].join('\n'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
      // Botão do canal é 1/4 da tela: estrela + opções
      // compactas; tocar/OK abre o player.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(
              favorite ? Icons.star : Icons.star_border,
              size: 19,
              color: favorite ? Theme.of(context).colorScheme.tertiary : null,
            ),
            tooltip: favorite ? 'Desfavoritar' : 'Favoritar',
            onPressed: () => store.toggleFavorite(channel),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, size: 19),
            onSelected: (v) {
              if (v == 'number') _editNumber(channel, index);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'number',
                child: Text('Editar número do canal'),
              ),
            ],
          ),
        ],
      ),
      // Largo: o botão do canal abre o player (o EPG ao lado
      // é só leitura). Celular: página de assistir (player
      // no topo, EPG embaixo). Médio: player cheio.
      onTap: () => _openTile(
        channel,
        mobile: mobile,
        mobileChannels: mobileChannels,
        mobileTitle: mobileTitle,
      ),
      onLongPress: () => _open(channel),
    );
  }

  Future<void> _open(
    Channel channel, {
    List<Channel> channels = const [],
    String title = 'Canais',
  }) async {
    if (_openingChannel) return;
    _openingChannel = true;
    try {
      // Gate + tela de carregamento + resolução moram no
      // openChannelPlayer: aqui só a trava de reentrada, pra
      // clique repetido nem começar outra abertura.
      final inList = widget.openChannelInList;
      if (inList != null && channels.length > 1) {
        await inList(context, channel, channels, title);
      } else {
        await widget.openChannel(context, channel);
      }
    } finally {
      _openingChannel = false;
    }
  }

  /// Celular: assistir com player no topo e EPG/lista embaixo.
  /// Player externo continua abrindo fora, como antes.
  Future<void> _watchMobile(
    Channel channel, {
    required List<Channel> channels,
    required String title,
  }) async {
    if (_openingChannel) return;
    if (appSettings.playerEngine != PlayerEngine.internal) {
      await _open(channel);
      return;
    }
    if (!PlayerGate.tryEnter()) return;
    _openingChannel = true;
    try {
      final resolvedAll = await resolveChannelSourcesWithLoading(
        context,
        channel,
        widget.store,
      );
      if (!mounted || resolvedAll == null) return;
      final resolved = resolvedAll.channel;
      unawaited(widget.store.recordRecentChannel(channel));
      await playerHouseCoordinator.run(
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChannelWatchPage(
              store: widget.store,
              initial: resolved,
              channels: channels,
              title: title,
              playerBuilder:
                  widget.embeddedPlayerBuilder ??
                  (context, ch) =>
                      _livePlayer(ch, embedded: true, store: widget.store),
              initialFallbackSources: resolvedAll.sources.skip(1).toList(),
              initialSources: resolvedAll.sources,
              playerWithFallbackBuilder: widget.embeddedPlayerBuilder == null
                  ? (context, ch, fallbacks) => _livePlayer(
                      ch,
                      embedded: true,
                      store: widget.store,
                      fallbackSources: fallbacks,
                      sources: [
                        StreamSource(
                          addonId: 'canais',
                          addonName: ch.group ?? 'Canais',
                          name: ch.name,
                          url: ch.url,
                          httpHeaders: playbackHeaders(
                            ch.httpHeaders,
                            isLive: true,
                          ),
                        ),
                        ...fallbacks,
                      ],
                    )
                  : null,
              onEditNumber: (ch) =>
                  _editNumber(ch, widget.store.indexByKey[ch.key] ?? 0),
            ),
          ),
        ),
        weakTv: AppSettings.weakTv,
        performanceMode: appSettings.performanceMode,
        embedded: true,
      );
    } finally {
      _openingChannel = false;
      PlayerGate.leave();
    }
  }

  Future<void> _editNumber(Channel channel, int index) async {
    final controller = TextEditingController(
      text: '${widget.store.numberOf(channel, index)}',
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Número de ${channel.name}'),
        content: TextField(
          contextMenuBuilder: poteTextContextMenu(),
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Número (vazio = voltar ao da lista)',
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (value == null) return;
    await widget.store.setNumber(
      channel,
      value.trim().isEmpty ? null : int.tryParse(value.trim()),
    );
  }

  Future<void> _addPlaylist() => showPlaylistForm(context, widget.store);

  Future<void> _manage() async {
    final epgController = TextEditingController(text: widget.store.epgUrl);
    await showCenteredFloating<void>(
      context,
      maxWidth: 640,
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([widget.store, widget.settings]),
        builder: (context, _) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              PoteSpace.md,
              PoteSpace.md,
              PoteSpace.md,
              20,
            ),
            children: [
              const Text(
                'Listas e EPG',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              for (final playlist in widget.store.playlists)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.playlist_play_outlined),
                  title: Text(playlist.name),
                  subtitle: Text(
                    '${playlist.channels.length} canais · '
                    '${playlist.originLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (playlist.kind != 'm3u' ||
                          (playlist.sourceUrl ?? '').isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.refresh),
                          tooltip: 'Atualizar canais',
                          onPressed: () async {
                            try {
                              await widget.store.refreshPlaylist(playlist);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(e.toString())),
                                );
                              }
                            }
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Editar lista',
                        onPressed: () => showPlaylistForm(
                          context,
                          widget.store,
                          existing: playlist,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Remover lista',
                        onPressed: () => widget.store.removePlaylist(playlist),
                      ),
                    ],
                  ),
                ),
              const Divider(),
              const Text('Guia de programação (EPG XMLTV, opcional)'),
              const SizedBox(height: PoteSpace.xs),
              TextField(
                contextMenuBuilder: poteTextContextMenu(),
                controller: epgController,
                decoration: const InputDecoration(
                  labelText: 'URL do EPG (.xml)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: PoteSpace.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonal(
                  onPressed: () async {
                    try {
                      await widget.store.setEpgUrl(epgController.text);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('EPG atualizado.')),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(e.toString())));
                      }
                    }
                  },
                  child: const Text('Salvar e atualizar EPG'),
                ),
              ),
              const Divider(height: 28),
              const Text('Limite de conexões'),
              const SizedBox(height: PoteSpace.xxs),
              Text(
                'Quantas sessões de canal o PotePlay deixa abertas '
                'ao mesmo tempo neste aparelho. É um limite local '
                'do app: não muda o plano do provedor nem conta '
                'outros aparelhos. Conta comum é de 1 conexão.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: PoteSpace.xs),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('1')),
                  ButtonSegment(value: 2, label: Text('2')),
                  ButtonSegment(value: 3, label: Text('3')),
                  ButtonSegment(value: 4, label: Text('4')),
                ],
                selected: {widget.store.connectionLimit},
                onSelectionChanged: (v) =>
                    widget.store.setConnectionLimit(v.first),
              ),
              if (widget.store.activeChannelSessions > 0) ...[
                const SizedBox(height: PoteSpace.xs),
                Text(
                  'Sessões de canal abertas agora: '
                  '${widget.store.activeChannelSessions}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Abre um canal no player do PotePlay. Um player por vez
/// (PlayerGate): toque repetido não empilha players.
/// Player ao vivo (interno) de um canal, cheio ou embutido.
Widget _livePlayer(
  Channel channel, {
  bool embedded = false,
  ChannelStore? store,
  List<StreamSource> fallbackSources = const [],
  List<StreamSource> sources = const [],
  Widget Function(BuildContext, VoidCallback)? channelListPanelBuilder,
}) {
  final allSources = sources.isNotEmpty
      ? sources
      : [
          StreamSource(
            addonId: 'canais',
            addonName: channel.group ?? 'Canais',
            name: channel.name,
            url: channel.url,
            httpHeaders: playbackHeaders(channel.httpHeaders, isLive: true),
          ),
          ...fallbackSources,
        ];
  return PlayerPage(
    item: MediaItem(
      title: channel.name,
      endpointType: 'tv',
      externalPosterUrl: channel.logo,
      isLive: true,
    ),
    source: allSources.first,
    embedded: embedded,
    fallbackSources: allSources.skip(1).toList(),
    // Fontes do canal na barra (Leandro, 25/12/2026): as
    // variantes mescladas do mesmo canal, trocar na mão sem
    // sair do vídeo; o automático continua descendo sozinho.
    sourcesPanelBuilder: (context, current, onChosen, onClose) =>
        _ChannelSourcesPanel(
          sources: allSources,
          current: current,
          onChosen: onChosen,
          onClose: onClose,
        ),
    channelListPanelBuilder: channelListPanelBuilder,
    // Reconexão live pede sessão Pluto nova (a invalidada
    // não volta na mesma URL).
    liveUrlRefresher: store == null
        ? null
        : () => store.plutoOwnSessionUrl(channel.url, force: true),
  );
}

/// Painel Fontes do canal: uma linha por variante/fonte do
/// mesmo canal (nome limpo + origem), a tocando marcada.
/// Fonte única diz isso em vez de fingir escolha.
class _ChannelSourcesPanel extends StatelessWidget {
  const _ChannelSourcesPanel({
    required this.sources,
    required this.current,
    required this.onChosen,
    required this.onClose,
  });
  final List<StreamSource> sources;
  final StreamSource current;
  final void Function(StreamSource) onChosen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Fontes deste canal',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                tooltip: 'Fechar',
                onPressed: onClose,
              ),
            ],
          ),
        ),
        if (sources.length <= 1)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Text(
              'Este canal tem uma fonte só nesta lista. '
              'Quando o mesmo canal existir em outra fonte ou '
              'qualidade, as variantes aparecem aqui.',
            ),
          )
        else
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: sources.length,
              itemBuilder: (context, i) {
                final source = sources[i];
                final selected = source.url == current.url;
                return ListTile(
                  selected: selected,
                  autofocus: selected,
                  leading: Icon(
                    selected ? Icons.graphic_eq : Icons.live_tv_outlined,
                    size: 20,
                  ),
                  title: Text(
                    source.name ?? source.title ?? 'Fonte ${i + 1}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    source.addonName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: selected ? const Icon(Icons.check) : null,
                  onTap: () {
                    onClose();
                    if (!selected) onChosen(source);
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Player de canal cheio com navegação rápida lateral
/// (estudo Leandro, 25/12/2026, modelo Pluto TV/IPTV): botão
/// Canais (tecla G) abre painel lateral com os canais do
/// contexto de onde a pessoa veio (categoria/fonte/busca),
/// EPG de agora em cada linha e o tocando marcado; tocar
/// troca de canal sem sair do player nem voltar pra grade.
/// Voltar fecha o painel antes de sair (camadas do player).
/// Na TV fraca a lista é a mesma já mesclada em memória —
/// nada de prévia de vídeo nem imagem grande por linha.
class ChannelPlayerPage extends StatefulWidget {
  const ChannelPlayerPage({
    super.key,
    required this.store,
    required this.initial,
    required this.initialSources,
    required this.channels,
    required this.title,
  });
  final ChannelStore? store;
  final Channel initial;
  final List<StreamSource> initialSources;
  final List<Channel> channels;
  final String title;

  @override
  State<ChannelPlayerPage> createState() => _ChannelPlayerPageState();
}

class _ChannelPlayerPageState extends State<ChannelPlayerPage> {
  late Channel _current = widget.initial;
  late List<StreamSource> _sources = widget.initialSources;
  bool _switching = false;

  Future<void> _switch(Channel channel) async {
    if (channel.key == _current.key || _switching) return;
    final store = widget.store;
    if (store == null) return;
    setState(() => _switching = true);
    try {
      final sources = await store.resolveSources(channel);
      if (!mounted) return;
      if (sources.isEmpty) {
        throw Exception('Nenhuma fonte respondeu pra ${channel.name}.');
      }
      setState(() {
        _current = channel.withUrl(sources.first.url!);
        _sources = sources;
      });
      unawaited(store.recordRecentChannel(channel));
      store.loadShortEpg(_current);
      appSettings.recordWatchedType(channel.isSports ? 'sports' : 'live');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Widget _channelListPanel(BuildContext context, VoidCallback onClose) {
    final store = widget.store;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${widget.title} · ${widget.channels.length} canais',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                tooltip: 'Fechar',
                onPressed: onClose,
              ),
            ],
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: widget.channels.length,
            itemBuilder: (context, i) {
              final channel = widget.channels[i];
              final selected = channel.key == _current.key;
              final epg = store?.epg?.nowNext(channel);
              final short = store?.shortEpg[channel.key];
              final nowTitle = epg?.now?.title ?? short?.now;
              return ListTile(
                selected: selected,
                autofocus: selected,
                leading: SmartLogo(
                  url: channel.logo,
                  width: 44,
                  height: 44,
                  radius: appSettings.geoRadius(6),
                  padding: 3,
                  fallback: const Icon(Icons.live_tv_outlined, size: 18),
                ),
                title: Text(
                  channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: nowTitle == null
                    ? null
                    : Text(
                        'Agora · $nowTitle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: selected
                    ? const Icon(Icons.graphic_eq, size: 20)
                    : null,
                onTap: () {
                  onClose();
                  unawaited(_switch(channel));
                },
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Sem KeyedSubtree por canal: zap reusa o mesmo
        // PlayerPage/PlatformView/ExoPlayer (didUpdateWidget
        // troca a fonte), como SmartTube/Arvio. Recriar
        // decoder+surface a cada zap na TCL de 917 MB era
        // candidato a tela preta/reinício.
        _livePlayer(
          _current,
          store: widget.store,
          sources: _sources,
          channelListPanelBuilder: widget.channels.length > 1
              ? _channelListPanel
              : null,
        ),
        if (_switching)
          Positioned.fill(
            child: ColoredBox(
              color: context.tokens.scrim.withValues(alpha: 0.45),
              child: const PoteStateView.loading(),
            ),
          ),
      ],
    );
  }
}

/// Celular: assistir estilo YouTube — player no topo (16:9,
/// ~1/4+ da tela), voltar fixo no topo esquerdo, favorito e
/// opções logo abaixo do vídeo e, ocupando a metade de baixo,
/// a lista rolável com o dedo dos canais da categoria, uma
/// linha por canal com o EPG de agora. Tocar troca o canal
/// sem sair da página.
class ChannelWatchPage extends StatefulWidget {
  const ChannelWatchPage({
    super.key,
    required this.store,
    required this.initial,
    required this.channels,
    required this.title,
    required this.playerBuilder,
    required this.onEditNumber,
    this.initialFallbackSources = const [],
    this.initialSources = const [],
    this.playerWithFallbackBuilder,
  });
  final ChannelStore store;
  final Channel initial;
  final List<Channel> channels;
  final String title;
  final Widget Function(BuildContext, Channel) playerBuilder;

  /// Fila de fallback do canal inicial e builder que a
  /// recebe: trocar de canal dentro da página resolve as
  /// variantes do novo canal e a fila acompanha.
  final List<StreamSource> initialFallbackSources;
  final List<StreamSource> initialSources;
  final Widget Function(BuildContext, Channel, List<StreamSource>)?
  playerWithFallbackBuilder;
  final void Function(Channel) onEditNumber;

  @override
  State<ChannelWatchPage> createState() => _ChannelWatchPageState();
}

class _ChannelWatchPageState extends State<ChannelWatchPage> {
  late Channel _current = widget.initial;
  late List<StreamSource> _fallbacks = widget.initialFallbackSources.isNotEmpty
      ? widget.initialFallbackSources
      : widget.initialSources.skip(1).toList();
  final _scroll = ScrollController();
  bool _switching = false;

  @override
  void initState() {
    super.initState();
    widget.store.loadShortEpg(_current);
    // Lista já nasce rolada até o canal tocando.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Pós-frame: registrar notifica ouvintes e initState é
      // durante o build da rota.
      unawaited(widget.store.recordRecentChannel(_current));
      final i = widget.channels.indexWhere((c) => c.key == _current.key);
      if (i > 2 && _scroll.hasClients) {
        _scroll.jumpTo((i * 72.0).clamp(0, _scroll.position.maxScrollExtent));
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _switch(Channel channel) async {
    if (channel.key == _current.key || _switching) return;
    setState(() => _switching = true);
    try {
      final sources = await widget.store.resolveSources(channel);
      if (!mounted) return;
      if (sources.isEmpty) {
        throw Exception('Nenhuma fonte respondeu pra ${channel.name}.');
      }
      setState(() {
        _current = channel.withUrl(sources.first.url!);
        _fallbacks = sources.skip(1).toList();
      });
      unawaited(widget.store.recordRecentChannel(channel));
      widget.store.loadShortEpg(_current);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child:
                      widget.playerWithFallbackBuilder?.call(
                        context,
                        _current,
                        _fallbacks,
                      ) ??
                      widget.playerBuilder(context, _current),
                ),
                Positioned(
                  left: 4,
                  top: 4,
                  child: IconButton(
                    icon: Icon(
                      Icons.arrow_back,
                      color: context.tokens.onScrim,
                      size: 20,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: context.tokens.scrim.withValues(
                        alpha: 0.58,
                      ),
                    ),
                    tooltip: 'Voltar',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                if (_switching)
                  Positioned.fill(
                    child: ColoredBox(
                      color: context.tokens.scrim.withValues(alpha: 0.45),
                      child: const PoteStateView.loading(),
                    ),
                  ),
              ],
            ),
            ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) {
                final favorite = widget.store.isFavorite(_current);
                final epg = widget.store.epg?.nowNext(_current);
                final short = widget.store.shortEpg[_current.key];
                return Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PoteSpace.md,
                    10,
                    PoteSpace.xxs,
                    6,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _current.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              [
                                if (epg?.now != null) epg!.now!.title,
                                if (epg?.now == null && short?.now != null)
                                  short!.now!,
                                if (_current.group != null) _current.group!,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          favorite ? Icons.star : Icons.star_border,
                          color: favorite
                              ? Theme.of(context).colorScheme.tertiary
                              : null,
                        ),
                        tooltip: favorite ? 'Desfavoritar' : 'Favoritar',
                        onPressed: () => widget.store.toggleFavorite(_current),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert),
                        tooltip: 'Opções do canal',
                        onSelected: (v) {
                          if (v == 'number') {
                            widget.onEditNumber(_current);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'number',
                            child: Text('Editar número do canal'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PoteSpace.md,
                10,
                PoteSpace.md,
                PoteSpace.xxs,
              ),
              child: Text(
                '${widget.title} · ${widget.channels.length} canais',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: widget.store,
                builder: (context, _) => ListView.builder(
                  controller: _scroll,
                  itemCount: widget.channels.length,
                  itemBuilder: (context, i) =>
                      _channelLine(widget.channels[i], i),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Uma linha por canal: número, logo, nome e o programa de
  /// agora do EPG (com horário); o tocando fica destacado.
  Widget _channelLine(Channel channel, int index) {
    final store = widget.store;
    final selected = channel.key == _current.key;
    final epg = store.epg?.nowNext(channel);
    final short = store.shortEpg[channel.key];
    String hhmm(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now();
    final progress = epg?.now == null
        ? null
        : (now.difference(epg!.now!.start).inSeconds /
                  epg.now!.stop
                      .difference(epg.now!.start)
                      .inSeconds
                      .clamp(1, 1 << 31))
              .clamp(0.0, 1.0);
    return ListTile(
      selected: selected,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${store.numberOf(channel, store.allChannels.indexWhere((c) => c.key == channel.key))}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
          ),
          const SizedBox(width: PoteSpace.sm),
          SmartLogo(
            url: channel.logo,
            width: 52,
            height: 52,
            radius: appSettings.geoRadius(6),
            padding: 3,
            fallback: const Icon(Icons.live_tv_outlined, size: 18),
          ),
        ],
      ),
      title: Text(channel.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (epg?.now != null)
                '${hhmm(epg!.now!.start)}–${hhmm(epg.now!.stop)} · ${epg.now!.title}',
              if (epg?.now == null && short?.now != null)
                'Agora · ${short!.now}',
              if (epg?.next != null)
                'A seguir ${hhmm(epg!.next!.start)} · ${epg.next!.title}',
              if (epg?.now == null &&
                  short?.now == null &&
                  channel.group != null)
                channel.group!,
            ].join('\n'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
          if (progress != null) ...[
            const SizedBox(height: PoteSpace.xxs),
            LinearProgressIndicator(value: progress, minHeight: 3),
          ],
        ],
      ),
      trailing: selected
          ? Icon(
              Icons.graphic_eq,
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            )
          : null,
      onTap: () => _switch(channel),
    );
  }
}

/// Resolve a URL do canal atrás da MESMA tela de carregamento
/// do Assistir (PlayLoadingPage), com o PlayerGate já pego por
/// quem chamou: clique repetido não resolve de novo, e
/// Voltar/Cancelar desiste — a resolução termina atrás, mas o
/// resultado é descartado e nenhum player abre depois. Null =
/// cancelado ou erro (erro já avisado). Sem store, o canal já
/// vem resolvido e passa direto, sem piscar a tela.
Future<Channel?> resolveChannelWithLoading(
  BuildContext context,
  Channel channel,
  ChannelStore? store,
) async {
  final resolved = await resolveChannelSourcesWithLoading(
    context,
    channel,
    store,
  );
  return resolved?.channel;
}

/// Igual, devolvendo também a fila de tentativas por pontos
/// (canal de extensão multi-fonte desce sozinho se cair).
Future<({Channel channel, List<StreamSource> sources})?>
resolveChannelSourcesWithLoading(
  BuildContext context,
  Channel channel,
  ChannelStore? store,
) async {
  if (store == null) {
    return (channel: channel, sources: const <StreamSource>[]);
  }
  final navigator = Navigator.of(context);
  final loadingRoute = MaterialPageRoute<void>(
    builder: (_) => PlayLoadingPage(
      item: MediaItem(
        title: channel.name,
        endpointType: 'tv',
        externalPosterUrl: channel.logo,
        isLive: true,
      ),
      message: 'Abrindo o canal…',
    ),
  );
  var userCancelled = false;
  var settledByUs = false;
  unawaited(
    navigator.push(loadingRoute).then((_) {
      if (!settledByUs) userCancelled = true;
    }),
  );
  void closeLoading() {
    settledByUs = true;
    if (loadingRoute.isActive) navigator.removeRoute(loadingRoute);
  }

  try {
    final sources = await store.resolveSources(channel);
    closeLoading();
    if (userCancelled || !context.mounted) return null;
    final first = sources.isEmpty ? channel.url : sources.first.url!;
    return (channel: channel.withUrl(first), sources: sources);
  } catch (e) {
    closeLoading();
    if (!userCancelled && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
    return null;
  }
}

/// Canal ao vivo como item de transmissão: live de verdade
/// (sem progresso/rastreio), logo vira capa do botão da
/// dock e do controle. Headers do canal não atravessam pro
/// receiver — o aviso honesto sai de castWarningsForSource.
CastMediaItem castItemForChannel(Channel channel, StreamSource source) {
  return CastMediaItem(
    url: source.url ?? channel.url,
    title: channel.name,
    subtitle: channel.group ?? 'Ao vivo',
    posterUrl: channel.logo,
    contentType: castContentType(
      source.url ?? channel.url,
      filename: source.filename,
    ),
    live: true,
  );
}

Future<void> openChannelPlayer(
  BuildContext context,
  Channel channel, {
  ChannelStore? store,
  List<Channel> channels = const [],
  String title = 'Canais',
}) async {
  if (!PlayerGate.tryEnter()) return;
  // Limite de conexões (local, honesto): sem sessão livre, avisa
  // em vez de abrir outra e derrubar a primeira no provedor.
  final session = store?.tryAcquireChannelSession();
  if (store != null && session == null) {
    PlayerGate.leave();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Limite de ${store.connectionLimit} '
            '${store.connectionLimit == 1 ? 'conexão' : 'conexões'} '
            'de canal atingido neste aparelho. Feche o canal '
            'aberto ou aumente o limite em Listas e EPG.',
          ),
        ),
      );
    }
    return;
  }
  try {
    // Resolução DENTRO do gate e atrás da tela de carregamento:
    // antes ela rodava antes do gate, então clique repetido
    // resolvia várias vezes e a resolução atrasada abria player
    // depois que o primeiro fechava (empilhando).
    final resolved = await resolveChannelSourcesWithLoading(
      context,
      channel,
      store,
    );
    if (resolved == null || !context.mounted) return;
    if (store != null) unawaited(store.recordRecentChannel(channel));
    // Treina a relevância dinâmica: canal ao vivo/esporte
    // sobe fileiras ao vivo/esporte na próxima volta à Home.
    appSettings.recordWatchedType(channel.isSports ? 'sports' : 'live');
    await _openChannelPlayerInner(
      context,
      resolved.channel,
      store: store,
      sources: resolved.sources,
      channels: channels,
      title: title,
    );
  } finally {
    session?.release();
    PlayerGate.leave();
  }
}

Future<void> _openChannelPlayerInner(
  BuildContext context,
  Channel channel, {
  ChannelStore? store,
  List<StreamSource> sources = const [],
  List<Channel> channels = const [],
  String title = 'Canais',
}) async {
  final source = sources.isNotEmpty
      ? sources.first
      : StreamSource(
          addonId: 'canais',
          addonName: channel.group ?? 'Canais',
          name: channel.name,
          url: channel.url,
          httpHeaders: playbackHeaders(channel.httpHeaders, isLive: true),
        );
  // Conectado na TV, canal vai direto pra ela (mesma regra
  // de episódio/filme, Leandro 31/12/2026): sem abrir o
  // player do celular. Desconectado, toca aqui como sempre.
  if (castDirectPlatform &&
      !AppSettings.deviceIsTv &&
      CastSession.instance.connected) {
    await showCastDirectFlow(
      context,
      item: castItemForChannel(channel, source),
      warnings: castWarningsForSource(source),
      source: source,
      fallbackSources: sources,
    );
    return;
  }
  // Player externo também vale pra live (sem progresso pra salvar).
  if (appSettings.playerEngine != PlayerEngine.internal) {
    final session = await launchExternalPlayer(
      engine: appSettings.playerEngine,
      source: source,
      title: channel.name,
    );
    if (session.error != null && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(session.error!)));
    }
    return;
  }
  if (!context.mounted) return;
  await playerHouseCoordinator.run(
    () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChannelPlayerPage(
          store: store,
          initial: channel,
          initialSources: sources,
          // Sem contexto (atalho/Home): a lista mesclada
          // inteira é o contexto da navegação rápida.
          channels: channels.length > 1
              ? channels
              : (store?.mergedChannels ?? const []),
          title: channels.length > 1 ? title : 'Todos',
        ),
      ),
    ),
    weakTv: AppSettings.weakTv,
    performanceMode: appSettings.performanceMode,
  );
}

/// TV aberta como ponte: o Android não deixa app de terceiro usar o
/// sintonizador embutido nem ler a grade dele. No Android/TV, abre o
/// app de TV do sistema; no PC, explica o caminho.
class OpenTvPage extends StatefulWidget {
  const OpenTvPage({super.key});
  @override
  State<OpenTvPage> createState() => _OpenTvPageState();
}

class _OpenTvPageState extends State<OpenTvPage> {
  String? _error;

  Future<void> _openSystemTv() async {
    try {
      final ok = await const MethodChannel('poteplay/tv')
          .invokeMethod<bool>('openTvApp');
      if (ok != true && mounted) {
        setState(
          () => _error =
              'Não achei o app de TV do sistema neste aparelho. '
              'Abra ele pelo menu da TV — o PotePlay continua aqui '
              'quando você voltar.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = Platform.isAndroid;
    return Scaffold(
      appBar: AppBar(title: const Text('TV aberta')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(PoteSpace.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.settings_input_antenna_outlined,
                  size: 52,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.38),
                ),
                const SizedBox(height: PoteSpace.md),
                const Text(
                  'Os canais abertos da antena vivem no app de TV do '
                  'sistema: o Android não permite que outro app use o '
                  'sintonizador embutido nem leia a grade dele.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: PoteSpace.sm),
                Text(
                  isAndroid
                      ? 'Toque abaixo pra abrir o app de TV daqui. '
                            'Pra voltar, é só trocar de app.'
                      : 'No PC não há sintonizador: esta ponte funciona '
                            'na TV/celular Android, abrindo o app de TV '
                            'do sistema.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.6),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: PoteSpace.sm),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (isAndroid) ...[
                  const SizedBox(height: PoteSpace.md),
                  FilledButton.icon(
                    onPressed: _openSystemTv,
                    icon: const Icon(Icons.live_tv_outlined, size: 18),
                    label: const Text('Abrir app de TV do sistema'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
