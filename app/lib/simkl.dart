import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'auth.dart';
import 'disk_cache.dart';

/// client_id público do PotePlay no Simkl (doc oficial: seguro embutir;
/// sozinho ele não abre nada — busca exige login do usuário no AUTH V2).
/// Pode ser trocado em Configurações.
const defaultClientId =
    '73af03f31353f43554764d4fd92553114dfcc9f4a604a7a143e547c356ce0e13';

/// Parse defensivo: o CDN manda tipos diferentes da API
/// (ex.: runtime "25m"/"2h 9m" em texto — cast pra num
/// lançava e derrubava a Home inteira, bug 0.0.31-0.0.33).
Map<String, dynamic> asMap(dynamic v) =>
    v is Map ? v.cast<String, dynamic>() : const {};
List<dynamic> asList(dynamic v) => v is List ? v : const [];
int? asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v');
int? runtimeOf(dynamic v) {
  if (v is num) return v.toInt();
  if (v is! String) return null;
  final h = RegExp(r'(\d+)\s*h').firstMatch(v);
  final m = RegExp(r'(\d+)\s*m').firstMatch(v);
  if (h == null && m == null) return int.tryParse(v.trim());
  return (int.tryParse(h?.group(1) ?? '0') ?? 0) * 60 +
      (int.tryParse(m?.group(1) ?? '0') ?? 0);
}

/// Nota de uma fonte (Simkl/IMDb/MAL) com votos.
class RatingInfo {
  const RatingInfo({required this.rating, this.votes});
  final double rating;
  final int? votes;
}

/// Trailer/vídeo do YouTube entregue pelo Simkl.
class TrailerInfo {
  const TrailerInfo({
    required this.name,
    required this.youtubeId,
    this.type,
    this.size,
  });
  final String name;
  final String youtubeId;
  final String? type;
  final int? size;
  String get url => 'https://www.youtube.com/watch?v=$youtubeId';
  String get thumbUrl => 'https://i.ytimg.com/vi/$youtubeId/mqdefault.jpg';
}

/// Título alternativo (romaji, original, oficial...).
class AltTitle {
  const AltTitle({required this.name, this.type});
  final String name;
  final String? type;
}

/// Data de lançamento por região/tipo (filme).
class ReleaseDateInfo {
  const ReleaseDateInfo({required this.country, required this.date, this.type});
  final String country;
  final DateTime date;
  final int? type;
  String get typeLabel => switch (type) {
    1 => 'Pré-estreia',
    2 => 'Cinema (limitado)',
    3 => 'Cinema',
    4 => 'Digital',
    5 => 'Mídia física',
    6 => 'TV',
    _ => 'Lançamento',
  };
}

/// Sinopse mais completa entre duas fontes cruzadas, sem
/// rebaixar a que já estava na tela (Leandro, 25/12/2026:
/// Detalhe abria com sinopse longa e detalhada e, ao terminar
/// de carregar, outra fonte trocava por uma bem encurtada —
/// mesmo defeito do outdoor AniList).
///
/// Regra: idioma preferido manda (pt-BR curto vence inglês
/// longo); dentro do mesmo idioma, a mais completa vence,
/// venha ela da fonte prioritária ou da reserva. Sem
/// preferência declarada, português detectado vence inglês.
/// Texto truncado (termina em …/...) perde pra texto inteiro
/// de tamanho parecido. Empate fica com [current] (quem já
/// estava exibido/prioritário), pra página não trocar à toa.
String? betterOverview(
  String? current,
  String? candidate, {
  String? preferredLanguage,
  String? currentLanguage,
  String? candidateLanguage,
}) {
  final a = current?.trim();
  final b = candidate?.trim();
  if (a == null || a.isEmpty) return (b == null || b.isEmpty) ? null : b;
  if (b == null || b.isEmpty) return a;
  if (a == b) return a;
  final preferred = _overviewLangCode(preferredLanguage) ?? 'pt';
  final rankA = _overviewLangRank(a, currentLanguage, preferred);
  final rankB = _overviewLangRank(b, candidateLanguage, preferred);
  if (rankB != rankA) return rankB > rankA ? b : a;
  final scoreA = _overviewCompleteness(a);
  final scoreB = _overviewCompleteness(b);
  // Só troca por ganho real de conteúdo: diferença mínima
  // é ruído de fonte (espaço/entidade), fica a atual.
  return scoreB > scoreA * 1.05 + 12 ? b : a;
}

String? _overviewLangCode(String? tag) {
  if (tag == null || tag.trim().isEmpty) return null;
  return tag.trim().toLowerCase().split(RegExp(r'[-_]')).first;
}

/// 3 = idioma preferido, 2 = idioma não detectado (pode ser
/// o preferido sem palavra-marcador), 1 = outro idioma
/// detectado (inglês quando o preferido é pt, e vice-versa).
int _overviewLangRank(String text, String? declared, String preferred) {
  // Texto claramente em outro idioma vence o declarado:
  // fonte pedida em pt que devolveu inglês não vira "pt".
  final lang = detectOverviewLanguage(text) ?? _overviewLangCode(declared);
  if (lang == null) return 2;
  return lang == preferred ? 3 : 1;
}

/// Detecção leve pt × en por palavras-marcador e acentos —
/// só pra não trocar sinopse no idioma da pessoa por outra
/// em inglês (ou o contrário) na mescla de fontes. Null =
/// sem sinal suficiente (texto curto/terceiro idioma).
String? detectOverviewLanguage(String text) {
  final words = text
      .toLowerCase()
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .split(RegExp(r'[^a-zà-ÿ]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.length < 4) return null;
  const ptWords = {
    'de',
    'da',
    'do',
    'das',
    'dos',
    'que',
    'uma',
    'um',
    'para',
    'com',
    'em',
    'os',
    'as',
    'ao',
    'aos',
    'é',
    'são',
    'foi',
    'mais',
    'como',
    'quando',
    'sua',
    'seu',
    'suas',
    'seus',
    'ele',
    'ela',
    'eles',
    'elas',
    'mas',
    'por',
    'pelo',
    'pela',
    'não',
    'também',
    'após',
    'sobre',
    'entre',
    'onde',
    'isso',
  };
  const enWords = {
    'the',
    'of',
    'and',
    'to',
    'in',
    'is',
    'for',
    'with',
    'as',
    'by',
    'an',
    'be',
    'this',
    'that',
    'from',
    'or',
    'at',
    'on',
    'are',
    'was',
    'were',
    'his',
    'her',
    'their',
    'he',
    'she',
    'they',
    'but',
    'after',
    'when',
    'who',
    'into',
    'about',
  };
  var pt = 0;
  var en = 0;
  for (final w in words) {
    if (ptWords.contains(w)) pt++;
    if (enWords.contains(w)) en++;
    if (RegExp(r'[ãõçáéíóúâêôà]').hasMatch(w)) pt++;
  }
  if (pt == en) return null;
  // Exige margem: nome próprio/termo solto não decide idioma.
  if ((pt - en).abs() < 2 && words.length > 12) return null;
  return pt > en ? 'pt' : 'en';
}

/// Tamanho útil da sinopse: sem HTML/entidade, truncada
/// vale menos que inteira do mesmo tamanho.
double _overviewCompleteness(String text) {
  final clean = text
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll(RegExp(r'&[a-z#0-9]+;'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  var score = clean.length.toDouble();
  if (clean.endsWith('…') || clean.endsWith('...')) score *= 0.6;
  return score;
}

/// Nota de uma candidata a outdoor: largura útil no molde
/// ~16:9. TMDB declara o tamanho no caminho (w780/w1280),
/// Simkl via wsrv declara o pedido (w=960); faixa AniList
/// (~1900x400) no molde 16:9 aproveita 400*16/9 ≈ 711px —
/// resolução alta com proporção errada não é outdoor
/// melhor. URL desconhecida vale o meio-termo (800).
int backdropCandidateScore(String url) {
  final u = url.toLowerCase();
  if (u.contains('anilist.co')) return 711;
  final tmdb = RegExp(r'image\.tmdb\.org/t/p/w(\d+)/').firstMatch(u);
  if (tmdb != null) return int.parse(tmdb.group(1)!);
  if (u.contains('image.tmdb.org/t/p/original/')) return 1920;
  final wsrv = RegExp(r'[?&]w=(\d+)').firstMatch(u);
  if (wsrv != null) return int.parse(wsrv.group(1)!);
  return 800;
}

/// A melhor de duas candidatas a outdoor (null perde).
String? betterBackdropUrl(String? a, String? b) {
  if (a == null || a.isEmpty) return b;
  if (b == null || b.isEmpty) return a;
  return backdropCandidateScore(b) > backdropCandidateScore(a) ? b : a;
}

/// Rótulo de gênero/tag que sinaliza conteúdo adulto.
///
/// "Adult Cast"/"Primarily Adult Cast"/"Adult Protagonist" do
/// AniList são demografia (personagens adultos), não conteúdo
/// adulto — pelo "adult" no nome, borravam capa de anime
/// PG-13 (Me and the Alien MuMu, relato Leandro 28/12/2026).
/// [broad] soma os temas adultos que só valem como opt-in de
/// busca (tag escolhida na mão), não como sinal da obra.
bool isAdultContentLabel(String label, {bool broad = false}) {
  final x = label.trim().toLowerCase();
  if (x.contains('adult cast') || x.contains('adult protagonist')) {
    return false;
  }
  if (RegExp(r'hentai|ecchi|erotic|adult|18 restricted').hasMatch(x)) {
    return true;
  }
  return broad &&
      RegExp(
        r'nudity|hypersexual|sexual|fetish|bondage|masturbation|'
        r'prostitution|striptease|incest|rape',
      ).hasMatch(x);
}

/// Um item de catálogo (filme, série ou anime) vindo do Simkl.
class MediaItem {
  const MediaItem({
    required this.title,
    this.simklId,
    this.year,
    this.endpointType = 'movies', // movies | tv | anime
    this.animeType,
    this.posterPath,
    this.rating,
    this.overview,
    this.genres = const [],
    this.epCount,
    this.status,
    this.isSample = false,
    this.ids = const {},
    this.airDate,
    this.episodeLabel,
    this.fanartPath,
    this.network,
    this.studios = const [],
    this.director,
    this.certification,
    this.externalPosterUrl,
    this.posterAlternatives = const [],
    this.externalFanartUrl,
    this.sourceType,
    this.sourceId,
    this.isLive = false,
    this.liveScore,
    this.homeCrest,
    this.awayCrest,
    this.homeColor,
    this.awayColor,
    this.ratings = const {},
    this.runtime,
    this.country,
    this.originalLanguage,
    this.rank,
    this.droprate,
    this.enTitle,
    this.localizedTitle,
    this.localizedTitleLanguage,
    this.localizedSignalLanguages = const {},
    this.altTitles = const [],
    this.trailers = const [],
    this.firstAired,
    this.lastAired,
    this.released,
    this.airsDay,
    this.airsTime,
    this.airsTimezone,
    this.seasonNameYear,
    this.yearStartEnd,
    this.statusAdditional,
    this.budget,
    this.revenue,
    this.releaseDates = const [],
    this.usersStats = const {},
    this.recommendations = const [],
    this.relations = const [],
    this.similar = const [],
    this.relationType,
    this.usersPercent,
    this.usersCount,
    this.userRating,
    this.tags = const [],
    this.sources = const [],
    this.extensionIconUrl,
    this.lastWatchedAt,
    this.watchedEpisodeCount,
    this.unairedEpisodeCount,
    this.hasNextEpisode,
    this.libraryAt,
    this.releaseStatus,
  });

  final String title;
  final int? simklId;
  final int? year;
  final String endpointType;
  final String? animeType;
  final String? posterPath;
  final double? rating;
  final String? overview;
  final List<String> genres;
  final int? epCount;
  final String? status;
  final bool isSample;

  /// Todos os IDs externos que o Simkl devolve em `ids{}` (imdb, tmdb,
  /// mal, anidb, kitsu, tvdb, slug...), normalizados para texto.
  /// É a ponte futura com extensões Stremio, que pedem imdb/kitsu —
  /// o Simkl é o centro, mas nenhum ID é descartado.
  final Map<String, String> ids;

  /// Calendário: quando o próximo episódio/estreia sai (UTC do Simkl).
  final DateTime? airDate;
  final String? episodeLabel;
  final String? fanartPath;

  /// Rede/plataforma onde sai (campo `network` do Simkl: HBO, Fuji TV...).
  final String? network;

  /// Estúdios (anime: lista {id,name} do Simkl) e diretor (filme).
  final List<String> studios;
  final String? director;

  /// Classificação indicativa bruta do Simkl (ex.: 'TV-MA', 'PG-13', '18').
  final String? certification;

  /// Item vindo de catálogo de extensão (fora do Simkl): pôster/fanart
  /// já são URLs completas e a fonte se pede pelo tipo/id da extensão.
  final String? externalPosterUrl;

  /// Capas reserva de outras fontes (MAL etc.), na ordem de
  /// tentativa: a principal pode vir em formato que não cabe
  /// no molde pôster (horizontal/quadrada cortada no card,
  /// print Descobrir Anime 26/12/2026) e aí o card desce
  /// pras alternativas antes de adaptar a inadequada.
  final List<String> posterAlternatives;
  final String? externalFanartUrl;
  final String? sourceType; // tipo Stremio: movie/series/tv/sports...
  final String? sourceId;

  /// Esporte ao vivo via extensão: placar e escudos só se ela entregar.
  final bool isLive;
  final String? liveScore;
  final String? homeCrest;
  final String? awayCrest;
  final int? homeColor; // ARGB
  final int? awayColor;

  /// Detalhe completo do Simkl (tudo que a API entrega).
  final Map<String, RatingInfo> ratings;
  final int? runtime; // minutos (filme: total; série/anime: por episódio)
  final String? country;
  final String? originalLanguage;
  final int? rank;
  final String? droprate;
  final String? enTitle;

  /// Título de exibição no idioma configurado (ex.: pt-BR),
  /// vindo do TMDB. Separado de [title] (nome do Simkl/original)
  /// e dos alternativos: buscar por "Nine to Six" acha a obra,
  /// mas o card mostra "Das Nove às Seis" se o idioma é pt.
  /// [localizedTitleLanguage] guarda em que idioma ele está —
  /// trocou a configuração, o título velho não é exibido.
  final String? localizedTitle;
  final String? localizedTitleLanguage;

  /// Idiomas em que uma fonte confirmou existir tradução de
  /// nome (ex.: TMDB with_name_translation), mesmo sem trazer
  /// o nome traduzido. Sinal conhecido pro filtro Localizado;
  /// nunca é promessa de dublagem/legenda.
  final Set<String> localizedSignalLanguages;
  final List<AltTitle> altTitles;
  final List<TrailerInfo> trailers;
  final DateTime? firstAired;
  final DateTime? lastAired;
  final DateTime? released;
  final String? airsDay;
  final String? airsTime;
  final String? airsTimezone;
  final String? seasonNameYear;
  final String? yearStartEnd;
  final String? statusAdditional;
  final int? budget;
  final int? revenue;
  final List<ReleaseDateInfo> releaseDates;
  final Map<String, int> usersStats;
  final List<MediaItem> recommendations;
  final List<MediaItem> relations;
  final List<MediaItem> similar;

  /// Quando este item vem dentro de relations/recommendations.
  final String? relationType;
  final String? usersPercent;
  final int? usersCount;

  /// Nota que O USUÁRIO deu (1–10, `user_rating` do Simkl ou
  /// biblioteca local sem login). Null = sem nota conhecida.
  /// Dado pessoal: não vai pra base local compartilhada
  /// ([withoutStatus] tira junto com o status).
  final int? userRating;

  /// Tags do Simkl (anime): campo `tags` se a API entregar;
  /// senão os gêneros de anime fazem esse papel no Detalhe.
  final List<String> tags;

  /// Fontes que conhecem este título, frente = quem fornece
  /// o metadado exibido ('tmdb'|'simkl'|'extension', hierarquia
  /// TMDB→Simkl→extensão; anime Simkl na frente). Vazio =
  /// inferir dos ids. Selo na capa (cartas sobrepostas).
  final List<String> sources;
  final String? extensionIconUrl;

  /// Último episódio/progresso assistido de verdade — nunca
  /// data de adicionar/editar. Null = só adicionado.
  final DateTime? lastWatchedAt;

  /// Progresso pessoal vindo da biblioteca (Simkl all-items):
  /// episódios assistidos / ainda não lançados e se existe
  /// próximo episódio esperando. Null = desconhecido (catálogo
  /// público não traz). Dado pessoal: [withoutStatus] descarta.
  final int? watchedEpisodeCount;
  final int? unairedEpisodeCount;
  final bool? hasNextEpisode;

  /// Quando o título entrou ou foi editado na biblioteca
  /// (added_at/last_watched_at do Simkl, updatedAt local):
  /// ordem "Atualizado recentemente" da Minha Lista — título
  /// recém-adicionado/editado sobe (Leandro, 27/12/2026).
  /// Dado pessoal: [withoutStatus] descarta.
  final DateTime? libraryAt;

  /// Estado da OBRA (airing/releasing/ended/finished...),
  /// separado do [status] pessoal da biblioteca
  /// (watching/completed/...): os dois moravam no mesmo
  /// campo e o da biblioteca apagava o da obra — sem ele
  /// não dá pra saber se a série ainda está lançando
  /// (selo Episódio novo, 01/01/2027). Null = desconhecido.
  final String? releaseStatus;

  List<String> get effectiveSources {
    if (sources.isNotEmpty) return sources.take(3).toList();
    if (endpointType == 'anime' && simklId != null) return const ['simkl'];
    if (tmdbId != null && simklId == null && sourceId == null) {
      return const ['tmdb'];
    }
    if (simklId != null) return const ['simkl'];
    if (sourceId != null) return const ['extension'];
    return const [];
  }

  MediaItem withIds(Map<String, String> extra) => MediaItem.fromCacheJson({
    ...toCacheJson(full: true),
    'ids': {...ids, ...extra},
  });

  MediaItem withSources(List<String> newSources, {String? iconUrl}) =>
      MediaItem.fromCacheJson({
        ...toCacheJson(full: true),
        'sources': newSources,
        'extension_icon': iconUrl ?? extensionIconUrl,
      });

  /// Cópia com uma tag a mais (palavra-chave do TMDB que
  /// trouxe o título pra grade mesclada: o corte local de
  /// gênero/tag reconhece o título pela palavra que o
  /// achou, sem fingir que a fonte declarou a tag).
  MediaItem withTag(String tag) => tags.contains(tag)
      ? this
      : MediaItem.fromCacheJson({
          ...toCacheJson(full: true),
          'tags': [...tags, tag],
        });

  /// Parse defensivo de `user_rating`: número ou texto,
  /// só 1–10 vale (0/fora da faixa = sem nota).
  static int? parseUserRating(dynamic v) {
    final n = switch (v) {
      final num x => x.toDouble(),
      final String s => double.tryParse(s.trim()),
      _ => null,
    };
    if (n == null || n < 1 || n > 10) return null;
    return n.round();
  }

  /// Idade mínima aproximada da classificação, quando reconhecível.
  int? get certificationAge {
    final raw = certification?.toUpperCase().trim();
    if (raw == null || raw.isEmpty) return null;
    // Forma longa do MAL ("R+ - Mild Nudity", "PG-13 - Teens
    // 13 or older") e código da API (pg_13): normaliza pro
    // código curto antes do mapa. R+ não tem número — sem
    // isto caía em null e escapava da trava adulta.
    final c = raw.replaceAll('_', '-').split(' - ').first.trim();
    const map = {
      'L': 0,
      'LIVRE': 0,
      'G': 0,
      'TV-Y': 0,
      'TV-Y7': 7,
      'TV-G': 0,
      'PG': 10,
      'TV-PG': 10,
      'PG-13': 13,
      'TV-14': 14,
      'R': 17, // MAL/US R = 17+ (faixa BR 18, bloqueia teto 16)
      'R+': 18, // MAL: nudez leve, acima do R
      'R17': 17,
      'TV-MA': 18,
      'NC-17': 18,
      'RX': 18,
      'R18': 18,
      '18+': 18,
      '18': 18,
      '16': 16,
      '14': 14,
      '12': 12,
      '10': 10,
    };
    if (map.containsKey(c)) return map[c];
    return int.tryParse(c.replaceAll(RegExp(r'[^0-9]'), ''));
  }

  /// Sinal CONHECIDO de título localizado pra [language]
  /// (ex.: 'pt' ou 'pt-BR') — filtro "Localizado" do Descobrir.
  /// Só afirma com dado: título localizado do TMDB naquele
  /// idioma, alternativo com tag daquele idioma, ou en_title
  /// quando o alvo é inglês. Sem sinal, false — nunca inventa
  /// (Simkl não entrega tag de idioma confiável em tudo).
  bool hasLocalizedTitleFor(String language) {
    final lang = language.toLowerCase().split('-').first;
    if (lang.isEmpty) return false;
    if (localizedSignalLanguages.any(
      (e) => e.toLowerCase().split('-').first == lang,
    )) {
      return true;
    }
    final loc = localizedTitle?.trim();
    if (loc != null &&
        loc.isNotEmpty &&
        (localizedTitleLanguage?.toLowerCase().split('-').first == lang)) {
      return true;
    }
    if (lang == 'en' && (enTitle?.trim().isNotEmpty ?? false)) return true;
    for (final alt in altTitles) {
      final type = alt.type?.toLowerCase().split('-').first;
      if (type == lang && alt.name.trim().isNotEmpty) return true;
    }
    return false;
  }

  /// Sinal adulto óbvio p/ filtro de perfil: gênero, tag ou
  /// classificação Rx/R18. Tag importa porque o Simkl entrega
  /// Hentai como gênero no detalhe, mas temas adultos também
  /// podem vir só em `tags`; sem olhar os dois, vazava.
  ///
  /// Classificação conhecida abaixo de 18 (PG-13, TV-14...)
  /// vence sinal fraco de gênero/tag: ecchi/erótico numa obra
  /// PG-13 não é conteúdo adulto e não borra a capa (relato
  /// Leandro, 28/12/2026 — Me and the Alien MuMu, PG-13, com a
  /// capa borrada no Continuar). Hentai e "18 restricted"
  /// continuam adultos mesmo com classificação errada. E tag
  /// demográfica do AniList ("Primarily Adult Cast" = elenco
  /// adulto, não conteúdo adulto) nunca conta: era ela, pelo
  /// "adult" no nome, que borrava o MuMu mesmo sem
  /// classificação no card.
  bool get looksAdult {
    final age = certificationAge;
    if ((age ?? 0) >= 18) return true;
    final labels = [...genres, ...tags];
    if (labels.any((g) {
      final x = g.toLowerCase();
      return x.contains('hentai') || x.contains('18 restricted');
    })) {
      return true;
    }
    if (age != null) return false;
    return labels.any(isAdultContentLabel);
  }

  /// Adulto EXPLÍCITO, só pro borrão de capa: hentai,
  /// "18 restricted", label adulto forte (adult, temas
  /// sexuais explícitos) ou código de classificação que por
  /// si só denota pornografia (Rx/R18 do MAL/AniList —
  /// é o isAdult da AniList virando Rx).
  ///
  /// Ecchi/erótico sozinho NÃO borra (Leandro, 31/12/2026):
  /// ecchi leve (Even the Student Council...) não é anime
  /// adulto; o adulto de verdade (I'm Dating a Dark
  /// Summoner) chega com Rx/isAdult e borra por esse sinal.
  /// Pra esconder do perfil, ecchi continua em [looksAdult].
  ///
  /// Idade 18 sozinha NÃO borra: 18 comum (BR 18, TV-MA,
  /// NC-17, R+) é obra adulta comum — Nosso Destino,
  /// Fallout — e a capa fica visível (Leandro, 31/12/2026).
  /// Pra esconder do perfil/infantil e pra trava de
  /// registro continua valendo [looksAdult], que inclui o
  /// 18. Como lá, classificação conhecida abaixo de 18
  /// vence label fraco (ecchi PG-13 não borra); hentai e
  /// "18 restricted" borram mesmo com classificação errada.
  bool get explicitAdult {
    final labels = [...genres, ...tags];
    if (labels.any((g) {
      final x = g.toLowerCase();
      return x.contains('hentai') || x.contains('18 restricted');
    })) {
      return true;
    }
    final cert = certification
        ?.toUpperCase()
        .trim()
        .replaceAll('_', '-')
        .split(' - ')
        .first
        .trim();
    if (cert == 'RX' || cert == 'R18') return true;
    final age = certificationAge;
    if (age != null && age < 18) return false;
    return labels.any((g) {
      final x = g.trim().toLowerCase();
      if (x.contains('adult cast') || x.contains('adult protagonist')) {
        return false;
      }
      return RegExp(
        r'hentai|18 restricted|adult|nudity|hypersexual|sexual|'
        r'fetish|bondage|masturbation|prostitution|striptease|'
        r'incest|rape',
      ).hasMatch(x);
    });
  }

  /// Outdoor do Simkl (fanart ~16:9) no tamanho pedido.
  String? simklFanartUrl({int width = 960, int quality = 75}) =>
      fanartPath == null
      ? null
      : 'https://wsrv.nl/?url=simkl.in/fanart/${fanartPath}_medium.webp&w=$width&q=$quality';

  /// Melhor outdoor entre as fontes conhecidas, por
  /// proporção útil + resolução ([backdropCandidateScore]):
  /// fanart 16:9 do Simkl/TMDB vence a faixa AniList
  /// (~1900x400, que no molde 16:9 aproveita só ~711px de
  /// largura) mesmo ela sendo "maior" no papel — outdoor
  /// borrado/cortado só quando nenhuma fonte tem melhor
  /// (Leandro, 26/12/2026).
  String? get fanartUrl {
    final simkl = simklFanartUrl();
    final external = externalFanartUrl;
    if (external == null) return simkl;
    if (simkl == null) return external;
    return backdropCandidateScore(external) >= backdropCandidateScore(simkl)
        ? external
        : simkl;
  }

  /// Variante pequena pro fundo do Detalhe no celular:
  /// mesma escolha de fonte do [fanartUrl], só menor.
  String? get fanartThumbUrl {
    final url = fanartUrl;
    if (url == null || !url.contains('wsrv.nl')) return url;
    return url
        .replaceFirstMapped(RegExp(r'([?&])w=\d+'), (m) => '${m[1]}w=640')
        .replaceFirstMapped(RegExp(r'([?&])q=\d+'), (m) => '${m[1]}q=70');
  }

  String? get imdbId => ids['imdb'];
  String? get tmdbId => ids['tmdb'];
  String? get malId => ids['mal'];
  String? get anidbId => ids['anidb'];
  String? get kitsuId => ids['kitsu'];
  String? get tvdbId => ids['tvdb'];
  String? get slug => ids['slug'];

  String get typeLabel => switch (endpointType) {
    'tv' => 'Série',
    'anime' =>
      animeType == null ? 'Anime' : 'Anime · ${animeType!.toUpperCase()}',
    _ => 'Filme',
  };

  /// Pôster pequeno de propósito: a TV alvo tem 1 GB de RAM.
  /// Capa do Simkl (caminho próprio), mesmo quando a
  /// principal é de outra fonte: é a primeira reserva.
  String? get simklPosterUrl => posterPath == null
      ? null
      : 'https://wsrv.nl/?url=simkl.in/posters/${posterPath}_m.webp&w=240&q=80';

  String? get posterUrl => externalPosterUrl ?? simklPosterUrl;

  /// Candidatas a capa do card, em ordem: principal,
  /// Simkl, reservas (MAL...). Sem repetir URL.
  List<String> get posterCandidates {
    final seen = <String>{};
    return [
      for (final u in [
        externalPosterUrl,
        simklPosterUrl,
        ...posterAlternatives,
      ])
        if (u != null && u.isNotEmpty && seen.add(u)) u,
    ];
  }

  factory MediaItem.fromSimkl(Map<String, dynamic> j, {String? fallbackType}) {
    final ids = asMap(j['ids']);
    final ratings = asMap(j['ratings']);
    double? rating;
    final parsedRatings = <String, RatingInfo>{};
    for (final e in ratings.entries) {
      final r = asMap(e.value);
      final v = r['rating'];
      if (v is num) {
        parsedRatings[e.key] = RatingInfo(
          rating: v.toDouble(),
          votes: asInt(r['votes']),
        );
      }
    }
    for (final key in ['simkl', 'imdb', 'mal']) {
      if (parsedRatings.containsKey(key)) {
        rating = parsedRatings[key]!.rating;
        break;
      }
    }
    DateTime? dateOf(dynamic v) =>
        v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
    final airs = asMap(j['airs']);
    List<MediaItem> relatedList(dynamic list) =>
        asList(list)
            .whereType<Map>()
            .map((e) {
              final m = e.cast<String, dynamic>();
              final base = MediaItem.fromSimkl(m, fallbackType: fallbackType);
              return base.withRelation(
                relationType: m['relation_type']?.toString(),
                usersPercent: m['users_percent']?.toString(),
                usersCount: asInt(m['users_count']),
              );
            })
            .where((e) => e.title != 'Sem título')
            .take(24)
            .toList();
    return MediaItem(
      title: (j['title'] ?? j['en_title'] ?? 'Sem título').toString(),
      simklId: asInt(ids['simkl_id'] ?? ids['simkl']) ?? asInt(j['simkl_id']),
      year:
          asInt(j['year']) ??
          DateTime.tryParse(j['release_date']?.toString() ?? '')?.year,
      endpointType: (j['endpoint_type'] ?? fallbackType ?? 'movies').toString(),
      animeType: (j['anime_type'] ?? j['type'])?.toString(),
      posterPath: j['poster']?.toString(),
      fanartPath: j['fanart']?.toString(),
      network: j['network']?.toString(),
      studios: asList(j['studios'])
          .map((e) => e is Map ? '${e['name'] ?? ''}' : '$e')
          .where((n) => n.isNotEmpty)
          .toList(),
      director: j['director']?.toString(),
      certification: (j['certification'] ?? j['age_rating'])?.toString(),
      rating: rating,
      overview: j['overview']?.toString(),
      genres: asList(j['genres']).map((e) => e.toString()).toList(),
      tags: asList(j['tags'])
          .map((e) => e is Map ? '${e['name'] ?? e['title'] ?? ''}' : '$e')
          .where((t) => t.isNotEmpty)
          .toList(),
      sources: const ['simkl'],
      epCount: asInt(j['ep_count']) ?? asInt(j['total_episodes']),
      status: j['status']?.toString(),
      releaseStatus: j['status']?.toString(),
      ids: {
        for (final e in ids.entries)
          if (e.value != null && e.value.toString().isNotEmpty)
            e.key: e.value.toString(),
        if (ids['simkl_id'] == null && j['simkl_id'] != null)
          'simkl_id': j['simkl_id'].toString(),
      },
      ratings: parsedRatings,
      runtime: runtimeOf(j['runtime']),
      country: j['country']?.toString(),
      originalLanguage: (j['original_language'] ?? j['language'])?.toString(),
      rank: asInt(j['rank']),
      droprate: (j['droprate'] ?? j['drop_rate'])?.toString(),
      enTitle: (j['en_title'] ?? j['title_en'])?.toString(),
      altTitles: asList(j['alt_titles'])
          .whereType<Map>()
          .map(
            (e) => AltTitle(
              name: '${e['name'] ?? ''}',
              type: e['type']?.toString(),
            ),
          )
          .where((e) => e.name.isNotEmpty)
          .toList(),
      trailers: asList(j['trailers'])
          .whereType<Map>()
          .map(
            (e) => TrailerInfo(
              name: '${e['name'] ?? 'Trailer'}',
              youtubeId: '${e['youtube'] ?? ''}',
              type: e['type']?.toString(),
              size: asInt(e['size']),
            ),
          )
          .where((e) => e.youtubeId.isNotEmpty)
          .toList(),
      firstAired: dateOf(j['first_aired']),
      lastAired: dateOf(j['last_aired']),
      released: dateOf(j['released'] ?? j['release_date']),
      airsDay: airs['day']?.toString(),
      airsTime: airs['time']?.toString(),
      airsTimezone: airs['timezone']?.toString(),
      seasonNameYear: j['season_name_year']?.toString(),
      yearStartEnd: j['year_start_end']?.toString(),
      statusAdditional: j['status_additional']?.toString(),
      budget: (asInt(j['budget']) ?? 0) > 0 ? asInt(j['budget']) : null,
      revenue: (asInt(j['revenue']) ?? 0) > 0 ? asInt(j['revenue']) : null,
      releaseDates: [
        for (final r in asList(j['release_dates']).whereType<Map>())
          for (final d in asList(r['results']).whereType<Map>())
            if (dateOf(d['release_date']) != null)
              ReleaseDateInfo(
                country: '${r['iso_3166_1'] ?? ''}',
                date: dateOf(d['release_date'])!,
                type: asInt(d['type']),
              ),
      ],
      usersStats: {
        for (final e in asMap(j['users_stats']).entries)
          if (e.value is num) e.key: (e.value as num).toInt(),
      },
      recommendations: relatedList(j['users_recommendations']),
      relations: relatedList(j['relations']),
      similar: relatedList(j['similar']),
      userRating: parseUserRating(j['user_rating'] ?? j['userRating']),
    );
  }

  MediaItem withRelation({
    String? relationType,
    String? usersPercent,
    int? usersCount,
  }) => MediaItem(
    title: title,
    simklId: simklId,
    year: year,
    endpointType: endpointType,
    animeType: animeType,
    posterPath: posterPath,
    rating: rating,
    overview: overview,
    genres: genres,
    epCount: epCount,
    status: status,
    ids: ids,
    fanartPath: fanartPath,
    network: network,
    studios: studios,
    director: director,
    certification: certification,
    externalPosterUrl: externalPosterUrl,
    posterAlternatives: posterAlternatives,
    ratings: ratings,
    runtime: runtime,
    country: country,
    originalLanguage: originalLanguage,
    rank: rank,
    droprate: droprate,
    enTitle: enTitle,
    localizedTitle: localizedTitle,
    localizedTitleLanguage: localizedTitleLanguage,
    altTitles: altTitles,
    relationType: relationType ?? this.relationType,
    usersPercent: usersPercent ?? this.usersPercent,
    usersCount: usersCount ?? this.usersCount,
    userRating: userRating,
    releaseStatus: releaseStatus,
  );

  static List<AltTitle> _unionAltTitles(MediaItem a, MediaItem b) {
    final seen = <String>{};
    final out = <AltTitle>[];
    void add(String? name, [String? type]) {
      final n = name?.trim() ?? '';
      if (n.isEmpty || n == 'Sem título') return;
      if (seen.add(n.toLowerCase())) out.add(AltTitle(name: n, type: type));
    }

    for (final t in a.altTitles) {
      add(t.name, t.type);
    }
    for (final t in b.altTitles) {
      add(t.name, t.type);
    }
    add(a.title);
    add(b.title);
    add(a.enTitle, 'en');
    add(b.enTitle, 'en');
    add(a.localizedTitle);
    add(b.localizedTitle);
    return out;
  }

  /// Cópia com o título localizado (idioma configurado),
  /// preservando o nome atual como alternativo pesquisável.
  MediaItem withLocalizedTitle(String localized, String language) {
    final name = localized.trim();
    if (name.isEmpty) return this;
    final alts = [...altTitles];
    void keep(String? n, [String? type]) {
      final v = n?.trim() ?? '';
      if (v.isEmpty || v.toLowerCase() == name.toLowerCase()) return;
      if (!alts.any((a) => a.name.toLowerCase() == v.toLowerCase())) {
        alts.add(AltTitle(name: v, type: type));
      }
    }

    keep(title);
    keep(enTitle, 'en');
    return MediaItem(
      title: title,
      simklId: simklId,
      year: year,
      endpointType: endpointType,
      animeType: animeType,
      posterPath: posterPath,
      rating: rating,
      overview: overview,
      genres: genres,
      epCount: epCount,
      status: status,
      isSample: isSample,
      ids: ids,
      airDate: airDate,
      episodeLabel: episodeLabel,
      fanartPath: fanartPath,
      network: network,
      studios: studios,
      director: director,
      certification: certification,
      externalPosterUrl: externalPosterUrl,
      posterAlternatives: posterAlternatives,
      externalFanartUrl: externalFanartUrl,
      sourceType: sourceType,
      sourceId: sourceId,
      isLive: isLive,
      liveScore: liveScore,
      homeCrest: homeCrest,
      awayCrest: awayCrest,
      homeColor: homeColor,
      awayColor: awayColor,
      ratings: ratings,
      runtime: runtime,
      country: country,
      originalLanguage: originalLanguage,
      rank: rank,
      droprate: droprate,
      enTitle: enTitle,
      localizedTitle: name,
      localizedTitleLanguage: language,
      localizedSignalLanguages: {
        ...localizedSignalLanguages,
        language.toLowerCase().split('-').first,
      },
      altTitles: alts,
      trailers: trailers,
      firstAired: firstAired,
      lastAired: lastAired,
      released: released,
      airsDay: airsDay,
      airsTime: airsTime,
      airsTimezone: airsTimezone,
      seasonNameYear: seasonNameYear,
      yearStartEnd: yearStartEnd,
      statusAdditional: statusAdditional,
      budget: budget,
      revenue: revenue,
      releaseDates: releaseDates,
      usersStats: usersStats,
      recommendations: recommendations,
      relations: relations,
      similar: similar,
      relationType: relationType,
      usersPercent: usersPercent,
      usersCount: usersCount,
      userRating: userRating,
      lastWatchedAt: lastWatchedAt,
      watchedEpisodeCount: watchedEpisodeCount,
      unairedEpisodeCount: unairedEpisodeCount,
      hasNextEpisode: hasNextEpisode,
      libraryAt: libraryAt,
      releaseStatus: releaseStatus,
    );
  }

  /// Cópia só com o sinal de que existe nome localizado em
  /// [language] (a fonte filtrou por tradução, mas não trouxe
  /// o nome). Não muda o título exibido.
  MediaItem withLocalizedSignal(String language) {
    final lang = language.toLowerCase().split('-').first;
    if (lang.isEmpty || hasLocalizedTitleFor(lang)) return this;
    // Reaproveita a cópia completa de withLocalizedTitle sem
    // trocar o nome exibido: mantém título/localizado atuais e
    // só acrescenta o idioma ao conjunto de sinais.
    final base = withLocalizedTitle(
      localizedTitle ?? title,
      localizedTitleLanguage ?? language,
    );
    return MediaItem(
      title: base.title,
      simklId: base.simklId,
      year: base.year,
      endpointType: base.endpointType,
      animeType: base.animeType,
      posterPath: base.posterPath,
      rating: base.rating,
      overview: base.overview,
      genres: base.genres,
      epCount: base.epCount,
      status: base.status,
      isSample: base.isSample,
      ids: base.ids,
      airDate: base.airDate,
      episodeLabel: base.episodeLabel,
      fanartPath: base.fanartPath,
      network: base.network,
      studios: base.studios,
      director: base.director,
      certification: base.certification,
      externalPosterUrl: base.externalPosterUrl,
      posterAlternatives: base.posterAlternatives,
      externalFanartUrl: base.externalFanartUrl,
      sourceType: base.sourceType,
      sourceId: base.sourceId,
      isLive: base.isLive,
      liveScore: base.liveScore,
      homeCrest: base.homeCrest,
      awayCrest: base.awayCrest,
      homeColor: base.homeColor,
      awayColor: base.awayColor,
      ratings: base.ratings,
      runtime: base.runtime,
      country: base.country,
      originalLanguage: base.originalLanguage,
      rank: base.rank,
      droprate: base.droprate,
      enTitle: base.enTitle,
      localizedTitle: localizedTitle,
      localizedTitleLanguage: localizedTitleLanguage,
      localizedSignalLanguages: {...base.localizedSignalLanguages, lang},
      altTitles: base.altTitles,
      trailers: base.trailers,
      firstAired: base.firstAired,
      lastAired: base.lastAired,
      released: base.released,
      airsDay: base.airsDay,
      airsTime: base.airsTime,
      airsTimezone: base.airsTimezone,
      seasonNameYear: base.seasonNameYear,
      yearStartEnd: base.yearStartEnd,
      statusAdditional: base.statusAdditional,
      budget: base.budget,
      revenue: base.revenue,
      releaseDates: base.releaseDates,
      usersStats: base.usersStats,
      recommendations: base.recommendations,
      relations: base.relations,
      similar: base.similar,
      relationType: base.relationType,
      usersPercent: base.usersPercent,
      usersCount: base.usersCount,
      userRating: base.userRating,
      lastWatchedAt: base.lastWatchedAt,
      watchedEpisodeCount: base.watchedEpisodeCount,
      unairedEpisodeCount: base.unairedEpisodeCount,
      hasNextEpisode: base.hasNextEpisode,
      libraryAt: base.libraryAt,
      releaseStatus: base.releaseStatus,
    );
  }

  /// Fusão com uma versão mais nova do mesmo título: campo
  /// mutável (ano corrigido, capa, nota, nº de episódios,
  /// status, data de estreia...) vale o do item novo quando ele
  /// traz valor; campo ausente no novo mantém o conhecido.
  MediaItem mergedWith(
    MediaItem other, {
    String? preferredOverviewLanguage,
  }) => MediaItem(
    title: other.title,
    simklId: simklId ?? other.simklId,
    year: other.year ?? year,
    // Item nascido no TMDB (sem id Simkl) resolvido p/ uma
    // entrada anime do Simkl adota o tipo dela: episódio e
    // marcação de anime são numeração corrida, sem temporada —
    // manter 'tv' marcaria errado.
    endpointType: simklId == null && other.simklId != null
        ? other.endpointType
        : endpointType,
    animeType: other.animeType ?? animeType,
    posterPath: other.posterPath ?? posterPath,
    rating: other.rating ?? rating,
    // Sinopse nunca rebaixa na fusão: fonte que chega depois
    // com texto encurtado (ou em outro idioma) não apaga a
    // completa que já existia — ver betterOverview.
    overview: betterOverview(
      overview,
      other.overview,
      preferredLanguage: preferredOverviewLanguage,
    ),
    // União: gênero adulto conhecido não some numa fusão
    // com versão enxuta da lista (trava de perfil).
    genres: {...genres, ...other.genres}.toList(),
    epCount: other.epCount ?? epCount,
    status: other.status ?? status,
    lastWatchedAt:
        (other.lastWatchedAt?.isAfter(
              lastWatchedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
            ) ??
            false)
        ? other.lastWatchedAt
        : lastWatchedAt,
    libraryAt:
        (other.libraryAt?.isAfter(
              libraryAt ?? DateTime.fromMillisecondsSinceEpoch(0),
            ) ??
            false)
        ? other.libraryAt
        : libraryAt,
    isSample: isSample,
    // União: detalhe costuma trazer mais IDs; nenhum dos dois perde.
    ids: {...ids, ...other.ids},
    fanartPath: other.fanartPath ?? fanartPath,
    network: other.network ?? network,
    studios: other.studios.isNotEmpty ? other.studios : studios,
    director: other.director ?? director,
    // Classificação: a mais restritiva vence — fusão nunca
    // afrouxa Rx/18 conhecido pra faixa menor (AniList
    // isAdult entrando/saindo da base local).
    certification: (other.certificationAge ?? -1) >= (certificationAge ?? -1)
        ? (other.certification ?? certification)
        : certification,
    airDate: other.airDate ?? airDate,
    episodeLabel: other.episodeLabel ?? episodeLabel,
    externalPosterUrl: other.externalPosterUrl ?? externalPosterUrl,
    // Reservas somam (nunca somem numa fusão enxuta): capa
    // principal de uma fonte vira reserva quando a outra
    // fonte assume a principal.
    posterAlternatives: {
      ...posterAlternatives,
      ...other.posterAlternatives,
      if (externalPosterUrl != null &&
          externalPosterUrl != (other.externalPosterUrl ?? externalPosterUrl))
        externalPosterUrl!,
      if (other.externalPosterUrl != null &&
          other.externalPosterUrl !=
              (other.externalPosterUrl ?? externalPosterUrl))
        other.externalPosterUrl!,
    }.toList(),
    // Outdoor: fica o de melhor proporção/resolução, não o
    // último que chegou — faixa AniList não rebaixa fanart
    // 16:9 do TMDB/Simkl na mescla (26/12/2026).
    externalFanartUrl: betterBackdropUrl(
      externalFanartUrl,
      other.externalFanartUrl,
    ),
    sourceType: sourceType ?? other.sourceType,
    sourceId: sourceId ?? other.sourceId,
    isLive: isLive || other.isLive,
    liveScore: liveScore ?? other.liveScore,
    homeCrest: homeCrest ?? other.homeCrest,
    awayCrest: awayCrest ?? other.awayCrest,
    homeColor: homeColor ?? other.homeColor,
    awayColor: awayColor ?? other.awayColor,
    ratings: other.ratings.isNotEmpty ? other.ratings : ratings,
    runtime: other.runtime ?? runtime,
    country: other.country ?? country,
    originalLanguage: other.originalLanguage ?? originalLanguage,
    rank: other.rank ?? rank,
    droprate: other.droprate ?? droprate,
    enTitle: other.enTitle ?? enTitle,
    localizedTitle: other.localizedTitle ?? localizedTitle,
    localizedTitleLanguage:
        other.localizedTitleLanguage ?? localizedTitleLanguage,
    localizedSignalLanguages: {
      ...localizedSignalLanguages,
      ...other.localizedSignalLanguages,
    },
    // União de nomes: título principal dos dois lados e
    // alternativos sobrevivem ao merge — é o que mantém a
    // busca local achando a obra pelo nome em outro idioma.
    altTitles: _unionAltTitles(this, other),
    trailers: other.trailers.isNotEmpty ? other.trailers : trailers,
    firstAired: other.firstAired ?? firstAired,
    lastAired: other.lastAired ?? lastAired,
    released: other.released ?? released,
    airsDay: other.airsDay ?? airsDay,
    airsTime: other.airsTime ?? airsTime,
    airsTimezone: other.airsTimezone ?? airsTimezone,
    seasonNameYear: other.seasonNameYear ?? seasonNameYear,
    yearStartEnd: other.yearStartEnd ?? yearStartEnd,
    statusAdditional: other.statusAdditional ?? statusAdditional,
    budget: other.budget ?? budget,
    revenue: other.revenue ?? revenue,
    releaseDates: other.releaseDates.isNotEmpty
        ? other.releaseDates
        : releaseDates,
    usersStats: other.usersStats.isNotEmpty ? other.usersStats : usersStats,
    recommendations: other.recommendations.isNotEmpty
        ? other.recommendations
        : recommendations,
    relations: other.relations.isNotEmpty ? other.relations : relations,
    similar: other.similar.isNotEmpty ? other.similar : similar,
    relationType: relationType ?? other.relationType,
    usersPercent: other.usersPercent ?? usersPercent,
    usersCount: other.usersCount ?? usersCount,
    userRating: other.userRating ?? userRating,
    tags: {...tags, ...other.tags}.toList(),
    sources: {...sources, ...other.sources}.toList(),
    extensionIconUrl: other.extensionIconUrl ?? extensionIconUrl,
    watchedEpisodeCount:
        (other.watchedEpisodeCount ?? 0) > (watchedEpisodeCount ?? 0)
        ? other.watchedEpisodeCount
        : watchedEpisodeCount,
    unairedEpisodeCount: other.unairedEpisodeCount ?? unairedEpisodeCount,
    hasNextEpisode: other.hasNextEpisode ?? hasNextEpisode,
    releaseStatus: other.releaseStatus ?? releaseStatus,
  );

  /// Cópia sem o status pessoal da lista (assistindo/quero
  /// assistir...) e sem a nota do usuário: a base local é do
  /// aparelho, compartilhada entre perfis/contas — dado
  /// pessoal de um não pode vazar pro outro.
  MediaItem withoutStatus() => status == null && userRating == null
      ? this
      : MediaItem(
          title: title,
          simklId: simklId,
          year: year,
          endpointType: endpointType,
          animeType: animeType,
          posterPath: posterPath,
          rating: rating,
          overview: overview,
          genres: genres,
          epCount: epCount,
          isSample: isSample,
          ids: ids,
          airDate: airDate,
          episodeLabel: episodeLabel,
          fanartPath: fanartPath,
          network: network,
          studios: studios,
          director: director,
          certification: certification,
          externalPosterUrl: externalPosterUrl,
          posterAlternatives: posterAlternatives,
          externalFanartUrl: externalFanartUrl,
          sourceType: sourceType,
          sourceId: sourceId,
          isLive: isLive,
          liveScore: liveScore,
          homeCrest: homeCrest,
          awayCrest: awayCrest,
          homeColor: homeColor,
          awayColor: awayColor,
          ratings: ratings,
          runtime: runtime,
          country: country,
          originalLanguage: originalLanguage,
          rank: rank,
          droprate: droprate,
          enTitle: enTitle,
          localizedTitle: localizedTitle,
          localizedTitleLanguage: localizedTitleLanguage,
          altTitles: altTitles,
          trailers: trailers,
          firstAired: firstAired,
          lastAired: lastAired,
          released: released,
          airsDay: airsDay,
          airsTime: airsTime,
          airsTimezone: airsTimezone,
          seasonNameYear: seasonNameYear,
          yearStartEnd: yearStartEnd,
          statusAdditional: statusAdditional,
          budget: budget,
          revenue: revenue,
          releaseDates: releaseDates,
          usersStats: usersStats,
          recommendations: recommendations,
          relations: relations,
          similar: similar,
          relationType: relationType,
          usersPercent: usersPercent,
          usersCount: usersCount,
          tags: tags,
          sources: sources,
          extensionIconUrl: extensionIconUrl,
          releaseStatus: releaseStatus,
        );

  /// Cópia com outro status pessoal (biblioteca local por cima
  /// da cópia do Simkl na união).
  MediaItem withStatus(String? newStatus) => newStatus == status
      ? this
      : MediaItem.fromCacheJson({
          ...toCacheJson(full: true),
          'status': newStatus,
        });

  /// Cópia com outra nota do usuário (null = sem nota).
  /// Fora de 1–10 é erro de quem chama, não dado pra guardar.
  MediaItem withUserRating(int? newRating) {
    if (newRating != null && (newRating < 1 || newRating > 10)) {
      throw ArgumentError.value(newRating, 'newRating', 'nota é de 1 a 10');
    }
    if (newRating == userRating) return this;
    return MediaItem.fromCacheJson({
      ...toCacheJson(full: true),
      'userRating': newRating,
    });
  }

  /// Forma de texto p/ caches e base local: metadado completo o
  /// bastante pra tela funcionar sem rede (sinopse inclusa); capa
  /// vai só como caminho/URL — imagem carrega sob demanda.
  ///
  /// [full] (cache do Detalhe) guarda também relacionados/
  /// recomendados/similares: sem eles, a segunda visita servia
  /// o cache fresco de 72 h sem essas seções e elas "sumiam"
  /// da tela (bug visto pelo Leandro no modo TV, 16/12/2026).
  /// A base local/busca usa a forma enxuta — 6000 títulos com
  /// listas aninhadas inchariam o aparelho à toa.
  Map<String, dynamic> toCacheJson({bool full = false}) => {
    'title': title,
    'simklId': simklId,
    'year': year,
    'endpointType': endpointType,
    'animeType': animeType,
    'posterPath': posterPath,
    'rating': rating,
    'genres': genres,
    'tags': tags,
    'sources': sources,
    'extension_icon': extensionIconUrl,
    'epCount': epCount,
    'status': status,
    'ids': ids,
    'fanartPath': fanartPath,
    'network': network,
    'studios': studios,
    'director': director,
    'certification': certification,
    'runtime': runtime,
    'country': country,
    'airDate': airDate?.toIso8601String(),
    'episodeLabel': episodeLabel,
    'overview': overview,
    'enTitle': enTitle,
    'localizedTitle': localizedTitle,
    'localizedTitleLanguage': localizedTitleLanguage,
    'altTitles': [
      for (final a in altTitles) {'name': a.name, 'type': a.type},
    ],
    'externalPosterUrl': externalPosterUrl,
    'posterAlternatives': posterAlternatives,
    'externalFanartUrl': externalFanartUrl,
    'sourceType': sourceType,
    'sourceId': sourceId,
    'isLive': isLive,
    'liveScore': liveScore,
    'homeCrest': homeCrest,
    'awayCrest': awayCrest,
    'homeColor': homeColor,
    'awayColor': awayColor,
    'originalLanguage': originalLanguage,
    'rank': rank,
    'droprate': droprate,
    'ratings': {
      for (final e in ratings.entries)
        e.key: {'rating': e.value.rating, 'votes': e.value.votes},
    },
    'usersStats': usersStats,
    'trailers': [
      for (final t in trailers)
        {
          'name': t.name,
          'youtubeId': t.youtubeId,
          'type': t.type,
          'size': t.size,
        },
    ],
    'firstAired': firstAired?.toIso8601String(),
    'lastAired': lastAired?.toIso8601String(),
    'released': released?.toIso8601String(),
    'airsDay': airsDay,
    'airsTime': airsTime,
    'airsTimezone': airsTimezone,
    'seasonNameYear': seasonNameYear,
    'yearStartEnd': yearStartEnd,
    'statusAdditional': statusAdditional,
    'budget': budget,
    'revenue': revenue,
    'releaseDates': [
      for (final d in releaseDates)
        {
          'country': d.country,
          'date': d.date.toIso8601String(),
          'type': d.type,
        },
    ],
    'relationType': relationType,
    'usersPercent': usersPercent,
    'usersCount': usersCount,
    'userRating': userRating,
    'lastWatchedAt': lastWatchedAt?.toIso8601String(),
    'watchedEpisodeCount': watchedEpisodeCount,
    'unairedEpisodeCount': unairedEpisodeCount,
    'hasNextEpisode': hasNextEpisode,
    'libraryAt': libraryAt?.toIso8601String(),
    'releaseStatus': releaseStatus,
    'localizedSignalLanguages': localizedSignalLanguages.toList(),
    if (full) ...{
      'relations': [for (final m in relations) m.toCacheJson()],
      'recommendations': [for (final m in recommendations) m.toCacheJson()],
      'similar': [for (final m in similar) m.toCacheJson()],
    },
  };

  factory MediaItem.fromCacheJson(Map<String, dynamic> j) {
    List<MediaItem> items(String key) => [
      for (final e in asList(j[key]).whereType<Map>())
        MediaItem.fromCacheJson(e.cast<String, dynamic>()),
    ];
    DateTime? date(String key) => DateTime.tryParse(j[key]?.toString() ?? '');
    return MediaItem(
      title: j['title']?.toString() ?? 'Sem título',
      simklId: (j['simklId'] as num?)?.toInt(),
      year: (j['year'] as num?)?.toInt(),
      endpointType: j['endpointType']?.toString() ?? 'movies',
      animeType: j['animeType']?.toString(),
      posterPath: j['posterPath']?.toString(),
      rating: (j['rating'] as num?)?.toDouble(),
      genres: asList(j['genres']).map((e) => '$e').toList(),
      tags: asList(j['tags']).map((e) => '$e').toList(),
      sources: asList(j['sources']).map((e) => '$e').toList(),
      extensionIconUrl: j['extension_icon']?.toString(),
      epCount: (j['epCount'] as num?)?.toInt(),
      status: j['status']?.toString(),
      ids: ((j['ids'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
      fanartPath: j['fanartPath']?.toString(),
      network: j['network']?.toString(),
      studios: asList(j['studios']).map((e) => '$e').toList(),
      director: j['director']?.toString(),
      certification: j['certification']?.toString(),
      runtime: asInt(j['runtime']),
      country: j['country']?.toString(),
      airDate: date('airDate'),
      episodeLabel: j['episodeLabel']?.toString(),
      overview: j['overview']?.toString(),
      enTitle: j['enTitle']?.toString(),
      localizedTitle: j['localizedTitle']?.toString(),
      localizedTitleLanguage: j['localizedTitleLanguage']?.toString(),
      localizedSignalLanguages: asList(j['localizedSignalLanguages'])
          .map((e) => '$e')
          .toSet(),
      altTitles: [
        for (final e in asList(j['altTitles']))
          if (e is Map)
            AltTitle(name: '${e['name'] ?? ''}', type: e['type']?.toString())
          else
            AltTitle(name: '$e'),
      ],
      externalPosterUrl: j['externalPosterUrl']?.toString(),
      posterAlternatives: asList(j['posterAlternatives'])
          .map((e) => '$e')
          .where((e) => e.isNotEmpty)
          .toList(),
      externalFanartUrl: j['externalFanartUrl']?.toString(),
      sourceType: j['sourceType']?.toString(),
      sourceId: j['sourceId']?.toString(),
      isLive: j['isLive'] == true,
      liveScore: j['liveScore']?.toString(),
      homeCrest: j['homeCrest']?.toString(),
      awayCrest: j['awayCrest']?.toString(),
      homeColor: (j['homeColor'] as num?)?.toInt(),
      awayColor: (j['awayColor'] as num?)?.toInt(),
      originalLanguage: j['originalLanguage']?.toString(),
      rank: (j['rank'] as num?)?.toInt(),
      droprate: j['droprate']?.toString(),
      ratings: {
        for (final e in ((j['ratings'] as Map?) ?? const {}).entries)
          if (e.value is Map && (e.value as Map)['rating'] is num)
            '${e.key}': RatingInfo(
              rating: ((e.value as Map)['rating'] as num).toDouble(),
              votes: ((e.value as Map)['votes'] as num?)?.toInt(),
            ),
      },
      usersStats: {
        for (final e in ((j['usersStats'] as Map?) ?? const {}).entries)
          if (e.value is num) '${e.key}': (e.value as num).toInt(),
      },
      trailers: [
        for (final e in asList(j['trailers']).whereType<Map>())
          TrailerInfo(
            name: '${e['name'] ?? ''}',
            youtubeId: '${e['youtubeId'] ?? ''}',
            type: e['type']?.toString(),
            size: (e['size'] as num?)?.toInt(),
          ),
      ],
      firstAired: date('firstAired'),
      lastAired: date('lastAired'),
      released: date('released'),
      airsDay: j['airsDay']?.toString(),
      airsTime: j['airsTime']?.toString(),
      airsTimezone: j['airsTimezone']?.toString(),
      seasonNameYear: j['seasonNameYear']?.toString(),
      yearStartEnd: j['yearStartEnd']?.toString(),
      statusAdditional: j['statusAdditional']?.toString(),
      budget: (j['budget'] as num?)?.toInt(),
      revenue: (j['revenue'] as num?)?.toInt(),
      releaseDates: [
        for (final e in asList(j['releaseDates']).whereType<Map>())
          if (DateTime.tryParse('${e['date'] ?? ''}') != null)
            ReleaseDateInfo(
              country: '${e['country'] ?? ''}',
              date: DateTime.parse('${e['date']}'),
              type: (e['type'] as num?)?.toInt(),
            ),
      ],
      relations: items('relations'),
      recommendations: items('recommendations'),
      similar: items('similar'),
      relationType: j['relationType']?.toString(),
      usersPercent: j['usersPercent']?.toString(),
      usersCount: (j['usersCount'] as num?)?.toInt(),
      userRating: parseUserRating(j['userRating'] ?? j['user_rating']),
      lastWatchedAt: date('lastWatchedAt'),
      watchedEpisodeCount: (j['watchedEpisodeCount'] as num?)?.toInt(),
      unairedEpisodeCount: (j['unairedEpisodeCount'] as num?)?.toInt(),
      hasNextEpisode: j['hasNextEpisode'] as bool?,
      libraryAt: date('libraryAt'),
      releaseStatus: j['releaseStatus']?.toString(),
    );
  }
}

/// Um episódio de série/anime (GET /tv|anime/episodes/{id}, público).
class EpisodeItem {
  const EpisodeItem({
    required this.number,
    this.season,
    this.title,
    this.description,
    this.runtime,
    this.date,
    this.imgPath,
    this.isSpecial = false,
    this.aired = true,
    this.tvdbSeason,
    this.tvdbEpisode,
    this.sourceId,
  });

  final int number;
  final int? season; // anime: null nos regulares, 0 nos especiais
  final String? title;
  final String? description;
  final int? runtime;
  final DateTime? date;
  final String? imgPath;
  final bool isSpecial;
  final bool aired;
  final int? tvdbSeason;
  final int? tvdbEpisode;

  /// Id do episódio na extensão de origem (videos[].id do
  /// protocolo): fonte pede direto por ele.
  final String? sourceId;

  /// Chave estável p/ estado assistido: temporada (1 p/ anime) + número.
  String get key => '${season ?? 1}:$number';

  /// Still pequeno (_c = 210x118) por leveza na TV de 1 GB.
  String? get imgUrl {
    final img = imgPath;
    if (img == null || img.isEmpty) return null;
    if (img.startsWith('http')) return img;
    return 'https://wsrv.nl/?url=simkl.in/episodes/${img}_c.webp&q=80';
  }

  factory EpisodeItem.fromSimkl(Map<String, dynamic> j) {
    final tvdb = (j['tvdb'] as Map?)?.cast<String, dynamic>();
    return EpisodeItem(
      number: (j['episode'] as num?)?.toInt() ?? 0,
      season: (j['season'] as num?)?.toInt(),
      title: j['title']?.toString(),
      description: j['description']?.toString(),
      runtime: runtimeOf(j['runtime']),
      date: DateTime.tryParse(j['date']?.toString() ?? '')?.toLocal(),
      imgPath: j['img']?.toString(),
      isSpecial: j['type']?.toString() == 'special',
      aired: j['aired'] != false,
      tvdbSeason: (tvdb?['season'] as num?)?.toInt(),
      tvdbEpisode: (tvdb?['episode'] as num?)?.toInt(),
    );
  }
}

/// Episódio alvo do Continuar: progresso real primeiro; senão o
/// próximo regular não assistido, mesmo ainda não lançado (11/12
/// assistidos aponta T1:E12, nunca volta pro E1). Tudo assistido
/// volta ao primeiro pra reassistir.
EpisodeItem? continueTargetEpisode(
  List<EpisodeItem> episodes,
  Set<String> watched,
  Map<String, double> fractions,
) {
  if (episodes.isEmpty) return null;
  for (final ep in episodes) {
    if (!ep.isSpecial &&
        !watched.contains(ep.key) &&
        (fractions[ep.key] ?? 0) > 0) {
      return ep;
    }
  }
  for (final ep in episodes) {
    if (!ep.isSpecial && !watched.contains(ep.key)) return ep;
  }
  return episodes.first;
}

/// Estado do usuário num título (POST /sync/watched, exige login).
class WatchState {
  const WatchState({
    this.list,
    this.watchedEpisodes = const {},
    this.userRating,
  });
  final String? list; // watching|plantowatch|completed|hold|dropped
  final Set<String> watchedEpisodes; // chaves "temporada:numero"

  /// Nota do usuário conhecida (1–10) ou null sem nota.
  final int? userRating;
}

/// Dados da Home: em alta + calendário (arquivos públicos do CDN).
class HomeData {
  const HomeData({
    this.trendingMovies = const [],
    this.trendingTv = const [],
    this.trendingAnime = const [],
    this.calendarAnime = const [],
  });
  final List<MediaItem> trendingMovies;
  final List<MediaItem> trendingTv;
  final List<MediaItem> trendingAnime;
  final List<MediaItem> calendarAnime;
  bool get isEmpty =>
      trendingMovies.isEmpty &&
      trendingTv.isEmpty &&
      trendingAnime.isEmpty &&
      calendarAnime.isEmpty;
}

/// Filtros do Descobrir (endpoints /{tipo}/genres/... do Simkl).
class DiscoverFilters {
  const DiscoverFilters({
    this.type = 'anime', // movie | tv | anime
    this.genre = 'all',
    this.extraGenres = const [],
    this.year, // null = qualquer; com yearIsDecade, início da década
    this.yearIsDecade = false,
    this.country = 'all', // país principal; 'all' = qualquer
    this.extraCountries = const [],
    this.network = 'all', // série/anime: slug da emissora/plataforma
    this.animeType = 'all', // all|tv|movies|ovas|onas|specials|music
    this.tvType = 'all', // all|series|mini-series|specials
    this.sort = 'popular-this-month',
    this.minRating, // filtro local: a API de navegação não filtra nota
    this.hideInLibrary = false, // filtro local: oculta a biblioteca
    this.localizedOnly = false, // só com título localizado (pista)
    this.tag = '', // tema/tag do Detalhe fora do vocabulário de gênero
    this.keywordId, // palavra-chave TMDB mesclada ao tema
    this.keywordName = '',
    this.ageRating, // null=todas; 0=Livre, 10, 12, 14, 16, 18
  });
  final String type;
  final String genre;

  /// Gêneros somados ao principal (Romance + Comédia):
  /// a obra precisa ter TODOS (E, não OU). O principal
  /// vai no caminho da API; os extras vão junto onde a
  /// fonte aceita vários (TMDB/AniList/Trakt) e cortam
  /// localmente onde não aceita (Simkl/extensão/busca).
  final List<String> extraGenres;
  final int? year;
  final bool yearIsDecade;
  final String country;

  /// Países somados ao principal (Coreia do Sul + Japão):
  /// entra obra de QUALQUER um deles (OU, não E — obra não
  /// nasce em dois países ao mesmo tempo como tem dois
  /// gêneros). TMDB/Trakt aceitam vários na consulta;
  /// AniList/Simkl só um por vez, então o app junta uma
  /// consulta por país; busca/base local cortam por OU.
  final List<String> extraCountries;
  final String network;
  final String animeType;
  final String tvType;
  final String sort;
  final double? minRating;

  /// Ocultar o que já está na biblioteca do perfil (união
  /// local+Simkl, o mesmo selo da capa). Filtro LOCAL aplicado
  /// na exibição (busca, Descobrir e base local): não entra no
  /// caminho da API nem na chave de cache, então ligar/desligar
  /// não repaga consulta nem gasta cota.
  final bool hideInLibrary;

  /// Filtro "Localizado": só títulos com sinal conhecido de
  /// localização pro país/idioma da pessoa. Pista forte de
  /// obra localizada — NÃO garante dublagem/legenda (quem
  /// entrega áudio/legenda é a extensão). No TMDB vira
  /// with_name_translation; no Simkl/base local, corte local
  /// pelo sinal conhecido (hasLocalizedTitleFor).
  final bool localizedOnly;

  /// Tag/tema clicado no Detalhe (ex.: Hentai). Separado de
  /// [genre] porque o endpoint de gêneros do Simkl NÃO aceita
  /// todo rótulo do detalhe: slug desconhecido volta `null` e
  /// a grade ficava vazia (Hentai, 21/12/2026). Tag busca na
  /// base local + AniList (anime), nunca nesse endpoint.
  final String tag;

  /// Palavra-chave do TMDB escolhida na MESMA lista de
  /// gêneros/tags (Leandro, 30/12/2026): nome igual a um
  /// gênero/tag não duplica — um item só, mesclado, que
  /// busca nas duas fontes e junta o resultado na grade
  /// (ex.: "Hentai" tag + "hentai" palavra-chave). Sem
  /// gênero/tag junto, a grade é só a da palavra-chave;
  /// com, é a união das duas pernas, sem duplicar título.
  final int? keywordId;
  final String keywordName;

  bool get hasKeyword => keywordId != null;

  /// Faixa etária exata (Livre/10/12/14/16/18), filtro local
  /// sobre a classificação conhecida: sem classificação, fora
  /// (nunca inventa faixa). Escolher 18 é opt-in adulto da
  /// página, igual clicar tag adulta; infantil nem oferece
  /// faixa acima do teto do perfil.
  final int? ageRating;

  bool get hasTag => tag.trim().isNotEmpty;

  /// Todos os gêneros exigidos, principal primeiro.
  List<String> get allGenres => [
    if (genre != 'all') genre,
    for (final g in extraGenres)
      if (g != 'all' && g != genre) g,
  ];

  /// Todos os países aceitos, principal primeiro.
  List<String> get allCountries => [
    if (country != 'all') country,
    for (final c in extraCountries)
      if (c != 'all' && c != country) c,
  ];

  /// Liga/desliga um país somando: escolher outro com um
  /// já ativo ADICIONA (não troca); escolher um ativo tira
  /// ele (o próximo vira principal); 'all' limpa tudo.
  DiscoverFilters toggleCountry(String c) {
    if (c == 'all') {
      return copyWith(country: 'all', extraCountries: const []);
    }
    final current = allCountries;
    final next = current.contains(c)
        ? [
            for (final x in current)
              if (x != c) x,
          ]
        : [...current, c];
    return copyWith(
      country: next.isEmpty ? 'all' : next.first,
      extraCountries: next.length < 2 ? const [] : next.sublist(1),
    );
  }

  /// Liga/desliga um gênero somando: escolher outro com um
  /// já ativo ADICIONA (não troca); escolher um ativo tira
  /// ele (o próximo vira principal); 'all' limpa tudo.
  DiscoverFilters toggleGenre(String g) {
    if (g == 'all') {
      return copyWith(
        genre: 'all',
        extraGenres: const [],
        clearTag: true,
        clearKeyword: true,
      );
    }
    final current = allGenres;
    final next = current.contains(g)
        ? [
            for (final x in current)
              if (x != g) x,
          ]
        : [...current, g];
    return copyWith(
      genre: next.isEmpty ? 'all' : next.first,
      extraGenres: next.length < 2 ? const [] : next.sublist(1),
      clearTag: true,
    );
  }

  /// Tag adulta explícita: clique nela é opt-in do perfil
  /// adulto pra ESTA página; perfil infantil nunca vê.
  bool get isAdultTag => isAdultContentLabel(tag, broad: true);

  /// Opt-in adulto explícito desta página (tag adulta ou
  /// faixa 18 escolhida): só vale em perfil adulto.
  bool get isAdultKeyword =>
      hasKeyword && isAdultContentLabel(keywordName, broad: true);

  bool get isAdultOptIn => isAdultTag || isAdultKeyword || ageRating == 18;

  String? get ageRatingLabel => ageRating == null
      ? null
      : ageRating == 0
      ? 'Livre'
      : '$ageRating anos';

  /// Faixa brasileira do item a partir da classificação
  /// conhecida (PG→10, PG-13→14, R 17+→18, R+/Rx→18...).
  static int? ageBandOf(MediaItem item) {
    final age = item.certificationAge;
    if (age == null) return null;
    return switch (age) {
      <= 0 => 0,
      <= 10 => 10,
      <= 12 => 12,
      <= 14 => 14,
      <= 16 => 16,
      _ => 18,
    };
  }

  bool ageMatches(MediaItem item) =>
      ageRating == null || ageBandOf(item) == ageRating;

  @override
  bool operator ==(Object other) =>
      other is DiscoverFilters &&
      other.type == type &&
      other.genre == genre &&
      other.extraGenres.join(',') == extraGenres.join(',') &&
      other.year == year &&
      other.yearIsDecade == yearIsDecade &&
      other.country == country &&
      other.extraCountries.join(',') == extraCountries.join(',') &&
      other.network == network &&
      other.animeType == animeType &&
      other.tvType == tvType &&
      other.sort == sort &&
      other.minRating == minRating &&
      other.hideInLibrary == hideInLibrary &&
      other.localizedOnly == localizedOnly &&
      other.tag == tag &&
      other.keywordId == keywordId &&
      other.keywordName == keywordName &&
      other.ageRating == ageRating;

  @override
  int get hashCode => Object.hash(
    type,
    genre,
    Object.hashAll(extraGenres),
    year,
    yearIsDecade,
    country,
    Object.hashAll(extraCountries),
    network,
    animeType,
    tvType,
    sort,
    minRating,
    hideInLibrary,
    localizedOnly,
    tag,
    keywordId,
    keywordName,
    ageRating,
  );

  bool get isDefault =>
      genre == 'all' &&
      extraGenres.isEmpty &&
      year == null &&
      country == 'all' &&
      extraCountries.isEmpty &&
      network == 'all' &&
      animeType == 'all' &&
      tvType == 'all' &&
      sort == 'popular-this-month' &&
      minRating == null &&
      !hideInLibrary &&
      !localizedOnly &&
      tag.isEmpty &&
      keywordId == null &&
      ageRating == null;

  DiscoverFilters copyWith({
    String? type,
    String? genre,
    List<String>? extraGenres,
    int? year,
    bool? yearIsDecade,
    bool clearYear = false,
    String? country,
    List<String>? extraCountries,
    String? network,
    String? animeType,
    String? tvType,
    String? sort,
    double? minRating,
    bool clearRating = false,
    bool? hideInLibrary,
    bool? localizedOnly,
    String? tag,
    bool clearTag = false,
    int? keywordId,
    String? keywordName,
    bool clearKeyword = false,
    int? ageRating,
    bool clearAgeRating = false,
  }) => DiscoverFilters(
    type: type ?? this.type,
    genre: genre ?? this.genre,
    extraGenres: extraGenres ?? this.extraGenres,
    year: clearYear ? null : (year ?? this.year),
    yearIsDecade: clearYear ? false : (yearIsDecade ?? this.yearIsDecade),
    country: country ?? this.country,
    extraCountries: extraCountries ?? this.extraCountries,
    network: network ?? this.network,
    animeType: animeType ?? this.animeType,
    tvType: tvType ?? this.tvType,
    sort: sort ?? this.sort,
    minRating: clearRating ? null : (minRating ?? this.minRating),
    hideInLibrary: hideInLibrary ?? this.hideInLibrary,
    localizedOnly: localizedOnly ?? this.localizedOnly,
    tag: clearTag ? '' : (tag ?? this.tag),
    keywordId: clearKeyword ? null : (keywordId ?? this.keywordId),
    keywordName: clearKeyword ? '' : (keywordName ?? this.keywordName),
    ageRating: clearAgeRating ? null : (ageRating ?? this.ageRating),
  );

  /// O ano do título casa com o filtro (ano exato ou década)?
  bool yearMatches(int? itemYear) {
    if (year == null) return true;
    if (itemYear == null) return false;
    return yearIsDecade
        ? itemYear >= year! && itemYear <= year! + 9
        : itemYear == year;
  }

  /// Caminho do endpoint de navegação (segmentos obrigatórios, `all`
  /// é o coringa). Ex.: anime 2026 por data =
  /// /anime/genres/all/all/all/2026/release-date
  String get path {
    final y = year == null ? 'all' : (yearIsDecade ? '${year}s' : '$year');
    return switch (type) {
      // Simkl não tem antigo→novo: pede por data e o app
      // inverte localmente o que carregou.
      'tv' =>
        '/tv/genres/$genre/$tvType/$country/$network/$y/${sort == 'release-date-asc' ? 'release-date' : sort}',
      'anime' =>
        '/anime/genres/$genre/$animeType/$network/$y/${sort == 'release-date-asc' ? 'release-date' : sort}',
      _ =>
        '/movies/genres/$genre/movies/$country/$y/${sort == 'release-date-asc' ? 'release-date' : sort}',
    };
  }
}

/// Uma página do Descobrir com a contagem total do servidor
/// (cabeçalhos X-Pagination-*; teto da API: 20 páginas × 60).
class DiscoverResult {
  const DiscoverResult({
    required this.items,
    required this.page,
    this.totalItems,
    this.pageCount,
    this.warning,
    this.rawHasMore,
  });
  final List<MediaItem> items;
  final int page;
  final int? totalItems;
  final int? pageCount;

  /// Página cheia ANTES do filtro local de nota: sem isso, nota
  /// mínima encolhia a página pra menos de 60 e a grade parava
  /// de paginar achando que tinha acabado.
  final bool? rawHasMore;

  /// Aviso amigável quando o resultado veio do cache porque o
  /// Simkl limitou as consultas (429).
  final String? warning;
  bool get hasMore => pageCount != null
      ? page < pageCount!
      : (rawHasMore ?? items.length >= 60);
}

class SimklException implements Exception {
  SimklException(
    this.message, {
    this.permanent = false,
    this.session = false,
    this.unpairedTitle = false,
  });
  final String message;

  /// Erro que repetir agora não resolve (título não reconhecido,
  /// sessão expirada, identificação recusada). Numa escrita de
  /// rastreio ele NUNCA derruba a edição: o Local já gravou, os
  /// outros destinos seguem e esta alteração espera na fila —
  /// o título pode entrar no Simkl depois, o servidor voltar ou
  /// uma atualização corrigir o pareamento (Leandro, 27/12/2026).
  final bool permanent;

  /// Sessão expirada/deslogada: a fila de pendentes PAUSA e
  /// mantém tudo (nunca descarta edição do usuário por login).
  final bool session;

  /// O Simkl não reconheceu o título (not_found): pareamento
  /// pendente. A fila guarda e pula pra próxima alteração em vez
  /// de travar nela ou descartar a edição do usuário.
  final bool unpairedTitle;
  @override
  String toString() => message;
}

/// Uma alteração do usuário aguardando subir pro Simkl (fila local
/// persistida): estado da lista, episódio marcado, remoção etc.
/// [path]/[body] são exatamente o POST que faltou; [description] é
/// o texto humano mostrado em Contas → Simkl.
class PendingSyncChange {
  const PendingSyncChange({
    required this.dedupeKey,
    required this.path,
    required this.body,
    required this.title,
    required this.description,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
  });
  final String dedupeKey;
  final String path;
  final Map<String, dynamic> body;
  final String title;
  final String description;
  final DateTime createdAt;
  final int attempts;
  final String? lastError;

  PendingSyncChange retried(String error) => PendingSyncChange(
    dedupeKey: dedupeKey,
    path: path,
    body: body,
    title: title,
    description: description,
    createdAt: createdAt,
    attempts: attempts + 1,
    lastError: error,
  );

  Map<String, dynamic> toJson() => {
    'key': dedupeKey,
    'path': path,
    'body': body,
    'title': title,
    'description': description,
    'at': createdAt.millisecondsSinceEpoch,
    'attempts': attempts,
    'error': lastError,
  };

  static PendingSyncChange? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final j = raw.cast<String, dynamic>();
    final key = j['key']?.toString();
    final path = j['path']?.toString();
    if (key == null || path == null || j['body'] is! Map) return null;
    return PendingSyncChange(
      dedupeKey: key,
      path: path,
      body: (j['body'] as Map).cast<String, dynamic>(),
      title: j['title']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (j['at'] as num?)?.toInt() ?? 0,
      ),
      attempts: (j['attempts'] as num?)?.toInt() ?? 0,
      lastError: j['error']?.toString(),
    );
  }
}

/// Espera em formato humano: "45 s", "3 min", "11h16".
String formatRetryWait(Duration wait) {
  if (wait.inSeconds < 60) return '${wait.inSeconds} s';
  final totalMin = (wait.inSeconds / 60).round();
  if (totalMin < 60) return '$totalMin min';
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  return m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
}

/// 429 do Simkl: limite de consultas. Mensagem amigável e, quando o
/// servidor informa, quanto esperar (Retry-After). Retry-After longo
/// é a cota DIÁRIA (segundos até o reset à meia-noite do leste dos
/// EUA — ex.: 40550 ≈ 11h16), não pausa de segundos.
class SimklRateLimitException extends SimklException {
  SimklRateLimitException({this.retryAfter})
    : super(
        retryAfter == null
            ? 'O Simkl pediu uma pausa: muitas consultas seguidas. '
                  'Aguarde alguns segundos e tente de novo.'
            : retryAfter >= const Duration(minutes: 30)
            ? 'A cota diária de consultas do Simkl acabou por hoje. '
                  'Ela libera em cerca de ${formatRetryWait(retryAfter)} '
                  '(meia-noite no horário do leste dos EUA). O que '
                  'estiver salvo no aparelho continua aparecendo.'
            : 'O Simkl pediu uma pausa: muitas consultas seguidas. '
                  'Aguarde cerca de ${formatRetryWait(retryAfter)} '
                  'e tente de novo.',
      );
  final Duration? retryAfter;
}

/// Cópia local da biblioteca do usuário: entradas (quando, item com
/// status no próprio item), o snapshot de /sync/activities que a
/// ancora e quando o portão foi checado pela última vez.
class _PersonalLibrary {
  _PersonalLibrary();
  List<(DateTime, MediaItem)> entries = const [];
  Map<String, dynamic>? snapshot;
  DateTime? checkedAt;

  String get _all => snapshot?['all']?.toString() ?? '';
}

/// Entrada da biblioteca LOCAL do perfil (funciona sem login no
/// Simkl — Leandro, 17/12/2026): status + episódios assistidos
/// guardados no aparelho, em SharedPreferences (nunca no cache em
/// disco, que pode estar desligado ou ser despejado — era assim
/// que "Quero assistir" voltava pra "Não adicionado"). Ao conectar
/// o Simkl, pareia automático: o que falta lá sobe pela fila e o
/// Simkl vira backup/cópia. [pairedScope] é a conta com a qual já
/// pareou; diferente da conta atual = não pareado.
class LocalLibraryEntry {
  LocalLibraryEntry({
    required this.item,
    this.status,
    Set<String>? watched,
    required this.updatedAt,
    this.lastWatchedAt,
    List<(String, DateTime)>? history,
    this.pairedScope,
    int? userRating,
    bool userRatingKnown = false,
  }) : watched = watched ?? {},
       history = history ?? [],
       userRating = userRating ?? item.userRating,
       // Nota presente = conhecida; nota apagada de propósito
       // também é conhecida (null sabido ≠ nunca mexeu) — é o
       // que impede a cópia velha do Simkl de ressuscitar a
       // nota apagada e o pareamento de apagar nota alheia.
       userRatingKnown =
           userRatingKnown || userRating != null || item.userRating != null;
  MediaItem item;
  String? status;
  Set<String> watched;
  DateTime updatedAt;
  DateTime? lastWatchedAt;
  List<(String, DateTime)> history;
  String? pairedScope;

  /// Nota do usuário guardada no aparelho (vale sem login;
  /// pareia com o Simkl ao conectar). Ver [userRatingKnown].
  int? userRating;
  bool userRatingKnown;

  String get key => SimklApi.libraryKeyOf(item);

  Map<String, dynamic> toJson() => {
    'item': item.toCacheJson(),
    'status': status,
    'watched': watched.toList(),
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    'lastWatchedAt': lastWatchedAt?.millisecondsSinceEpoch,
    'history': [
      for (final h in history) {'ep': h.$1, 'at': h.$2.millisecondsSinceEpoch},
    ],
    'pairedScope': pairedScope,
    'userRating': userRating,
    'userRatingKnown': userRatingKnown,
  };

  static LocalLibraryEntry? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final j = raw.cast<String, dynamic>();
    final itemRaw = j['item'];
    if (itemRaw is! Map) return null;
    final item = MediaItem.fromCacheJson(itemRaw.cast<String, dynamic>());
    return LocalLibraryEntry(
      item: item,
      status: j['status']?.toString(),
      watched: asList(j['watched']).map((e) => '$e').toSet(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (j['updatedAt'] as num?)?.toInt() ?? 0,
      ),
      lastWatchedAt: (j['lastWatchedAt'] as num?) == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              (j['lastWatchedAt'] as num).toInt(),
            ),
      history: [
        for (final h in asList(j['history']).whereType<Map>())
          (
            '${h['ep'] ?? ''}',
            DateTime.fromMillisecondsSinceEpoch(
              (h['at'] as num?)?.toInt() ?? 0,
            ),
          ),
      ],
      pairedScope: j['pairedScope']?.toString(),
      userRating: MediaItem.parseUserRating(j['userRating']),
      userRatingKnown: j['userRatingKnown'] == true,
    );
  }
}

class WatchHistoryEntry {
  const WatchHistoryEntry({
    required this.item,
    required this.episodeKey,
    required this.at,
  });
  final MediaItem item;
  final String episodeKey; // 'temporada:episódio', 'filme' ou ''
  final DateTime at;

  /// Rótulo neutro do que mudou (01/01/2027): o registro
  /// não distingue assistir de verdade de só marcar como
  /// assistido — os dois gravam o mesmo carimbo — então a
  /// Atividade nomeia o episódio/filme e a data, sem
  /// afirmar como ele foi parar ali.
  String get episodeLabel {
    if (episodeKey.isEmpty) return 'Atualização registrada';
    if (episodeKey == 'filme') return 'Filme';
    final parts = episodeKey.split(':');
    return parts.length == 2
        ? 'Temporada ${parts[0]} · Episódio ${parts[1]}'
        : 'Episódio $episodeKey';
  }
}

/// Um card do Histórico agrupado por mídia (Leandro,
/// 27/12/2026, referência Tachiyomi): 10 episódios seguidos
/// da mesma série viram um card só, com os episódios listados
/// dentro — em vez de 10 linhas repetindo a mesma capa.
class WatchHistoryGroup {
  const WatchHistoryGroup({required this.item, required this.entries});
  final MediaItem item;
  final List<WatchHistoryEntry> entries;
  DateTime get latest => entries.first.at;
}

/// Agrupa mantendo a ordem recente: o grupo nasce na posição
/// do registro mais novo da mídia e os episódios ficam do
/// mais novo pro mais velho dentro dele.
List<WatchHistoryGroup> groupWatchHistory(List<WatchHistoryEntry> entries) {
  final sorted = [...entries]..sort((a, b) => b.at.compareTo(a.at));
  final groups = <String, List<WatchHistoryEntry>>{};
  final order = <String>[];
  for (final e in sorted) {
    final key = SimklApi.libraryKeyOf(e.item);
    if (!groups.containsKey(key)) order.add(key);
    groups.putIfAbsent(key, () => []).add(e);
  }
  return [
    for (final key in order)
      WatchHistoryGroup(item: groups[key]!.first.item, entries: groups[key]!),
  ];
}

/// Estado da obra normalizado: [MediaItem.releaseStatus]
/// manda; sem ele, o [MediaItem.status] só vale quando é
/// vocabulário de obra (catálogo AniList/Simkl sem
/// biblioteca) — status pessoal (watching/completed...)
/// nunca vira estado da obra.
String? normalizedReleaseStatus(MediaItem item) {
  String? norm(String? v) {
    final x = v?.trim().toLowerCase().replaceAll(' ', '_');
    return (x == null || x.isEmpty) ? null : x;
  }

  final own = norm(item.releaseStatus);
  if (own != null) return own;
  const workStates = {
    'airing',
    'releasing',
    'returning_series',
    'ongoing',
    'in_production',
    'ended',
    'finished',
    'cancelled',
    'canceled',
    'not_yet_released',
    'upcoming',
    'unreleased',
  };
  final fallback = norm(item.status);
  return workStates.contains(fallback) ? fallback : null;
}

/// A obra ainda está lançando episódio? Só com evidência:
/// estado de obra em exibição, próximo episódio esperando
/// conhecido, episódio ainda não lançado na contagem ou
/// data futura agendada. Desconhecido não afirma — série
/// antiga completa sem estado conhecido não ganha selo.
bool isStillReleasing(MediaItem item, {DateTime? now}) {
  final state = normalizedReleaseStatus(item);
  if (const {
    'ended',
    'finished',
    'cancelled',
    'canceled',
    'not_yet_released',
    'upcoming',
    'unreleased',
  }.contains(state)) {
    return false;
  }
  if (const {
    'airing',
    'releasing',
    'returning_series',
    'ongoing',
    'in_production',
  }.contains(state)) {
    return true;
  }
  if (item.hasNextEpisode == true) return true;
  if ((item.unairedEpisodeCount ?? 0) > 0) return true;
  final at = item.airDate;
  return at != null && at.isAfter(now ?? DateTime.now());
}

/// Obra encerrada conhecida (ended/finished/cancelada).
bool isEndedRelease(MediaItem item) => const {
  'ended',
  'finished',
  'cancelled',
  'canceled',
}.contains(normalizedReleaseStatus(item));

/// Episódios já lançados conhecidos: total menos os ainda
/// não lançados. Null = contagem desconhecida.
int? airedEpisodeCountOf(MediaItem item) {
  final total = item.epCount;
  if (total == null || total <= 0) return null;
  return total - (item.unairedEpisodeCount ?? 0);
}

/// Existe episódio lançado esperando pra ver? Falso só
/// com prova de em-dia/terminado (sem próximo, assistiu
/// tudo que saiu, ou nada saiu ainda); desconhecido não
/// condena quem está em Assistindo.
bool hasUnwatchedAiredEpisode(MediaItem item, {int? localWatchedCount}) {
  if (item.endpointType == 'movies') return false;
  if (item.hasNextEpisode == false) return false;
  final aired = airedEpisodeCountOf(item);
  if (aired != null) {
    if (aired <= 0) return false;
    final watched = [
      item.watchedEpisodeCount ?? 0,
      localWatchedCount ?? 0,
    ].reduce((a, b) => a > b ? a : b);
    if (watched >= aired) return false;
  }
  return true;
}

/// Selo "Episódio novo" (Leandro, 01/01/2027): só episódio
/// JÁ lançado (últimos 30 dias), ainda não assistido, de
/// série/anime que AINDA está lançando. Série antiga
/// completa/encerrada nunca ganha o selo, nem episódio já
/// assistido/em dia, nem estreia futura.
bool hasNewEpisodeBadge(MediaItem item, {DateTime? now}) {
  if (item.endpointType == 'movies' || item.isLive) return false;
  if (item.status == 'completed' || item.status == 'dropped') {
    return false;
  }
  if (!isStillReleasing(item, now: now)) return false;
  if (!hasUnwatchedAiredEpisode(item)) return false;
  final today = now ?? DateTime.now();
  // Lançado de verdade: data passada/recente. airDate só
  // conta quando já passou (calendário de episódio que
  // saiu); airDate futura é agendamento, não lançamento.
  DateTime? releasedAt;
  for (final d in [item.lastAired, item.airDate]) {
    if (d != null &&
        !d.isAfter(today) &&
        (releasedAt == null || d.isAfter(releasedAt))) {
      releasedAt = d;
    }
  }
  if (releasedAt == null) return false;
  if (today.difference(releasedAt).inDays > 30) return false;
  // Assistiu depois que ele saiu: não é novo pra pessoa.
  final watchedAt = item.lastWatchedAt;
  if (watchedAt != null && !watchedAt.isBefore(releasedAt)) {
    return false;
  }
  return true;
}

/// Quem mora no Continuar assistindo (Leandro, 26-27/12/2026):
/// só Assistindo com algo pra continuar, ou progresso local
/// retomável de título ainda não concluído (começado em Quero
/// assistir entra). Assistido NUNCA entra — nem reassistindo:
/// a fileira chegou a 210 itens com séries já terminadas
/// (27/12/2026). Série/anime que o Simkl mantém em Assistindo
/// mas sem próximo episódio esperando (terminado ou em dia)
/// também sai: não há o que continuar agora; episódio novo
/// aparece pelo calendário/alerta. Sem contagem conhecida,
/// Assistindo continua entrando (desconhecido não condena).
/// Filme completo (progresso no finzinho/marcado) sai mesmo
/// em Assistindo; série só fica com episódio lançado
/// esperando — nada lançado ainda também sai (01/01/2027).
bool belongsInContinueWatching(
  MediaItem item, {
  required bool hasResumableProgress,
  int? localWatchedCount,
  bool completedPlayback = false,
}) {
  if (item.status == 'completed' || completedPlayback) return false;
  // Terminado/em dia sai antes do progresso: posição salva em
  // episódio já assistido é resto, não retomada.
  if (item.endpointType != 'movies' &&
      !hasUnwatchedAiredEpisode(item, localWatchedCount: localWatchedCount)) {
    return false;
  }
  if (hasResumableProgress) return true;
  return item.status == 'watching';
}

/// Posição salva é retomável de verdade? Mesma régua do
/// player: passou de 30s e não está no finzinho (>95% da
/// duração conhecida; sem duração, o runtime do título
/// estima; sem nenhum dos dois, a posição salva vale —
/// o save já limpa perto do fim quando conhece a duração).
bool isResumableProgress(int seconds, int? durationSeconds) {
  if (seconds < 30) return false;
  if (durationSeconds != null && durationSeconds > 0) {
    return seconds <= durationSeconds * 0.95;
  }
  return true;
}

/// Chave (com prefixo do perfil na frente) do mapa JSON de
/// progresso do player: uma escrita só por save, em vez das
/// 3 chaves legadas (`progress_...`, `_dur`, `_at`) que
/// reescreviam o XML inteiro + fsync 3× a cada save
/// periódico na TCL fraca (31/12/2026). Dentro do mapa, a
/// chave de cada entrada continua sendo a chave legada
/// completa, pra fundir com o legado sem traduzir nada.
const playbackProgressMapSuffix = 'playback_progress_v1';

/// Decodifica o mapa JSON de progresso:
/// `{chaveLegada: {"p": segundos, "d": duraçãoSeg, "at": ms}}`
/// (`d`/`at` opcionais). Defensivo: lixo volta mapa vazio,
/// entrada quebrada é pulada — progresso nunca derruba tela.
Map<String, ({int secs, int? dur, int? at})> decodePlaybackProgressMap(
  String? raw,
) {
  if (raw == null || raw.isEmpty) return {};
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return {};
  }
  if (decoded is! Map) return {};
  final out = <String, ({int secs, int? dur, int? at})>{};
  for (final e in decoded.entries) {
    final v = e.value;
    if (v is! Map) continue;
    final secs = (v['p'] as num?)?.toInt();
    if (secs == null) continue;
    out[e.key.toString()] = (
      secs: secs,
      dur: (v['d'] as num?)?.toInt(),
      at: (v['at'] as num?)?.toInt(),
    );
  }
  return out;
}

/// Ordem Continuar assistindo/Atualizado recentemente:
/// último assistido primeiro, sem assistir por último.
int compareLastWatched(MediaItem a, MediaItem b) {
  final aw = a.lastWatchedAt;
  final bw = b.lastWatchedAt;
  if (aw == null && bw == null) return 0;
  if (aw == null) return 1;
  if (bw == null) return -1;
  return bw.compareTo(aw);
}

/// Atividade que manda na ordem do Continuar assistindo:
/// a ÚLTIMA ATUALIZAÇÃO REAL do título (Leandro,
/// 01/01/2027) — o instante mais recente entre assistir/
/// progredir, entrar/ser editado na biblioteca
/// ([MediaItem.libraryAt]: added_at do Simkl, updatedAt/
/// createdAt da AniList, edição local) e um episódio novo
/// ter ficado disponível depois disso. Lançamento futuro,
/// de obra encerrada ou já assistido/em dia não inventa
/// atividade.
DateTime? continueWatchingActivityAt(
  MediaItem item, {
  DateTime? progressAt,
  DateTime? localHistoryAt,
  DateTime? latestReleaseAt,
  DateTime? now,
}) {
  DateTime? latestOf(Iterable<DateTime?> dates) {
    DateTime? latest;
    for (final date in dates) {
      if (date != null && (latest == null || date.isAfter(latest))) {
        latest = date;
      }
    }
    return latest;
  }

  final limit = now ?? DateTime.now();
  bool real(DateTime? d) => d != null && !d.isAfter(limit);
  final updatedAt = latestOf(
    [
      item.lastWatchedAt,
      progressAt,
      localHistoryAt,
      item.libraryAt,
    ].where(real),
  );
  // Episódio lançado só é atualização se ainda espera pra
  // ver: encerrada/em dia/já assistido não destaca.
  final releaseCounts =
      item.endpointType != 'movies' &&
      item.status != 'completed' &&
      !isEndedRelease(item) &&
      hasUnwatchedAiredEpisode(item);
  final releasedAt = releaseCounts
      ? latestOf([item.lastAired, item.airDate, latestReleaseAt].where(real))
      : null;
  if (releasedAt != null &&
      (updatedAt == null || releasedAt.isAfter(updatedAt))) {
    // Assistiu depois do lançamento: o carimbo de assistir
    // (já em updatedAt) é o mais recente e manda.
    return releasedAt;
  }
  return updatedAt;
}

/// Um título do Continuar com sua atividade já resolvida
/// (assistido/progresso/histórico local/lançamento).
typedef ContinueWatchingEntry = ({MediaItem item, DateTime? activityAt});

/// Mais atividade recente primeiro; sem atividade, o
/// adicionado/editado mais recente primeiro. Desempate
/// determinístico por título/id — a ordenação do Dart não
/// é estável e dezenas de Assistindo antigos sem carimbo
/// apareciam em ordem arbitrária.
int compareContinueWatchingActivity(
  ContinueWatchingEntry a,
  ContinueWatchingEntry b,
) {
  final aa = a.activityAt;
  final ba = b.activityAt;
  if (aa == null && ba != null) return 1;
  if (aa != null && ba == null) return -1;
  if (aa != null && ba != null) {
    final byActivity = ba.compareTo(aa);
    if (byActivity != 0) return byActivity;
  }
  final byLibrary = compareLibraryRecent(a.item, b.item);
  if (byLibrary != 0) return byLibrary;
  final byTitle = a.item.title.toLowerCase().compareTo(
    b.item.title.toLowerCase(),
  );
  if (byTitle != 0) return byTitle;
  final byType = a.item.endpointType.compareTo(b.item.endpointType);
  if (byType != 0) return byType;
  return (a.item.simklId ?? 0).compareTo(b.item.simklId ?? 0);
}

/// Ordem da Minha Lista (Todos e demais status) em
/// "Atualizado recentemente": adicionado/editado mais recente
/// primeiro; sem carimbo de biblioteca, último assistido
/// estima; sem nenhum, por último (Leandro, 27/12/2026).
int compareLibraryRecent(MediaItem a, MediaItem b) {
  final at = a.libraryAt ?? a.lastWatchedAt;
  final bt = b.libraryAt ?? b.lastWatchedAt;
  if (at == null && bt == null) return compareLastWatched(a, b);
  if (at == null) return 1;
  if (bt == null) return -1;
  final byRecent = bt.compareTo(at);
  return byRecent != 0 ? byRecent : compareLastWatched(a, b);
}

/// Lista personalizada do Simkl (Custom Lists, beta).
/// A API NÃO tem busca global de listas: só lê uma lista pelo
/// id (`GET /lists/{id}`) ou as listas de um usuário pelo id
/// dele (`GET /lists/user/ID`), e só pra conta PRO/VIP
/// do chamador — conta gratuita recebe HTTP 200 com
/// `premium_only` no corpo, sem itens (doc oficial
/// api.simkl.org/guides/custom-lists, conferida 22/12/2026).
/// Raspar simkl.com/lists é proibido pelo Simkl.
class SimklCustomList {
  const SimklCustomList({
    required this.id,
    required this.name,
    this.description,
    this.mediaType,
    this.itemCount,
    this.items = const [],
    this.totalPages = 1,
  });
  final int id;
  final String name;
  final String? description;
  final String? mediaType;
  final int? itemCount;
  final List<MediaItem> items;
  final int totalPages;

  static bool isPremiumOnly(Object? data) =>
      data is Map && data['error']?.toString() == 'premium_only';

  static SimklCustomList? fromJson(Map<String, dynamic> j) {
    final id = asInt(j['id']);
    final name = (j['name'] ?? '').toString().trim();
    if (id == null || name.isEmpty) return null;
    final mediaType = j['media_type']?.toString();
    final fallback = switch (mediaType) {
      'movies' => 'movies',
      'tv' => 'tv',
      'anime' => 'anime',
      _ => null,
    };
    final pagination = asMap(j['pagination']);
    return SimklCustomList(
      id: id,
      name: name,
      description: j['description']?.toString(),
      mediaType: mediaType,
      itemCount: asInt(asMap(j['counts'])['items']),
      items: asList(j['items'])
          .whereType<Map>()
          .map(
            (e) => MediaItem.fromSimkl(
              e.cast<String, dynamic>(),
              fallbackType: fallback,
            ),
          )
          .where((e) => e.title != 'Sem título')
          .toList(),
      totalPages: asInt(pagination['total_pages']) ?? 1,
    );
  }

  /// ID de lista a partir do que a pessoa colou: número puro
  /// ou link do Simkl com /lists/ID no caminho. Texto livre
  /// ("anime") devolve null — não é busca, e fingir que é
  /// gerava "Nada encontrado" pra lista que existe no site.
  static int? extractListId(String query) {
    final q = query.trim();
    if (RegExp(r'^\d+$').hasMatch(q)) return int.tryParse(q);
    final m = RegExp(r'simkl\.com/lists/(\d+)').firstMatch(q);
    return m == null ? null : int.tryParse(m.group(1)!);
  }
}

/// Cliente da API do Simkl (AUTH V2): busca/descobrir exigem login
/// (Bearer); detalhe por ID é público, sem token (não gasta cota).
class SimklApi {
  SimklApi(
    this.clientId, {
    http.Client? client,
    this.auth,
    Future<void> Function(Duration)? delay,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _delay = delay ?? Future.delayed,
       _clock = clock ?? DateTime.now;

  final String clientId;
  final SimklAuth? auth;
  final http.Client _client;
  final Future<void> Function(Duration) _delay;
  final DateTime Function() _clock;

  // Cache de busca/descobrir (catálogo, não pessoal), memória+disco.
  // Busca por título muda devagar: fresco por 24 h. Descobrir
  // (popularidade) gira mais: fresco por 6 h, igual à Home. Passado
  // o fresco, o velho (até 7 dias) ainda segura a tela se o Simkl
  // limitar/cair — melhor resultado de ontem que erro hoje.
  static final _searchCache = <String, (DateTime, List<MediaItem>)>{};
  static final _discoverCache = <String, (DateTime, DiscoverResult)>{};
  static const _searchFreshFor = Duration(hours: 24);
  static const _discoverFreshFor = Duration(hours: 6);
  static const _staleFor = Duration(days: 7);

  /// Aviso quando a busca serviu cache por causa do 429.
  static String? lastSearchWarning;

  // Biblioteca pessoal LOCAL (o coração da economia de cota):
  // uma cópia completa no aparelho, sincronizada pelo modelo
  // oficial de duas fases — /sync/activities é o portão (1 chamada
  // barata, no máximo 1×/15 min) e /sync/all-items só volta como
  // delta (date_from) quando algum balde mexeu. Minha Lista e
  // histórico leem da cópia local: trocar status/tipo = 0 chamadas.
  static final _libraries = <String, _PersonalLibrary>{};
  static final _librarySyncs = <String, Future<_PersonalLibrary>>{};

  /// Escopos já conferidos NESTA abertura do app: o portão de
  /// 15 min vale dentro da sessão, mas reabrir o app sempre
  /// confere o Simkl uma vez (Leandro, 25/12/2026: episódio
  /// marcado no celular ontem tem que aparecer na TV ao abrir).
  static final _sessionSyncedScopes = <String>{};

  /// Casa do player ativa (main liga/desliga): sincronização
  /// de biblioteca não NASCE durante o vídeo — rede + parse do
  /// delta disputando com decoder/buffer na TV fraca era parte
  /// da regressão 0.2.4/0.2.5. A cópia local segura as telas e
  /// a conferência acontece na próxima chamada fora do player
  /// (o portão da sessão não é marcado, nada se perde).
  static bool playbackActive = false;

  // Fila local de alterações pendentes (por conta/perfil): toda
  // edição do usuário vale na hora no aparelho (cópia local +
  // estado salvo) e, se o Simkl estiver indisponível (cota, rede,
  // 5xx), o POST fica guardado aqui — persistido em
  // SharedPreferences, não no cache em disco (que pode estar
  // desligado) — e sobe sozinho na próxima sincronização ou pelo
  // botão em Contas → Simkl. O usuário não precisa se preocupar.
  static final _pendingQueues = <String, List<PendingSyncChange>>{};

  /// Carga da fila em andamento por escopo: chamadas simultâneas
  /// dividem o mesmo Future (antes, a segunda via "já carregando"
  /// e lia a fila vazia/inexistente — edição sumia da tela e um
  /// enqueue simultâneo podia sobrescrever a fila do disco).
  static final _pendingLoads = <String, Future<List<PendingSyncChange>>>{};
  static final pendingNotifier = ValueNotifier<List<PendingSyncChange>>(
    const [],
  );

  /// Envio em andamento por escopo: escopos diferentes não se
  /// bloqueiam; mesmo escopo divide o mesmo envio.
  static final _pendingFlushes = <String, Future<int>>{};

  // Biblioteca local por perfil (prefixo) + chaves da união
  // local+Simkl pro selo redondo na capa (PosterCard escuta).
  static final _localLibraries = <String, Map<String, LocalLibraryEntry>>{};
  static final _localLoads = <String, Future<Map<String, LocalLibraryEntry>>>{};
  static final libraryKeysNotifier = ValueNotifier<Set<String>>(const {});

  /// Status por chave da biblioteca (Leandro, 26/12/2026): o
  /// selo do card mostra o desenho do estado (assistindo,
  /// abandonado...), não bandeirinha genérica. Local vence a
  /// cópia Simkl, como no resto do rastreio.
  static final libraryStatusNotifier = ValueNotifier<Map<String, String>>(
    const {},
  );

  static String? libraryStatusOf(MediaItem item, Map<String, String> statuses) {
    for (final k in libraryKeysOf(item)) {
      final v = statuses[k];
      if (v != null) return v;
    }
    return item.status;
  }

  /// Identidade local de QUALQUER origem (Leandro, 19/12/2026):
  /// salvar local primeiro sempre — TMDB/extensão sem ponte
  /// Simkl também persistem status/episódios/nota. Prioridade
  /// de IDs estáveis; título+ano só como último recurso.
  static Set<String> libraryKeysOf(MediaItem item) {
    final t = item.endpointType;
    String norm(String v) => v.trim().toLowerCase();
    return {
      if (item.simklId != null) '$t|${item.simklId}',
      if (item.tmdbId != null) 'tmdb|$t|${item.tmdbId}',
      if (item.imdbId != null) 'imdb|$t|${norm(item.imdbId!)}',
      for (final k in ['kitsu', 'mal', 'anidb', 'anilist', 'tvdb'])
        if (item.ids[k] != null) '$k|$t|${norm(item.ids[k]!)}',
      if (item.sourceId != null)
        'source|${item.sourceType ?? t}|${norm(item.sourceId!)}',
      'title|$t|${norm(item.title)}|${item.year ?? ''}',
    };
  }

  static String libraryKeyOf(MediaItem item) => libraryKeysOf(item).first;

  /// Entrada local da mesma obra por qualquer ID conhecido:
  /// TMDB e extensão da mesma série caem na mesma entrada.
  static LocalLibraryEntry? findLocalEntry(
    Map<String, LocalLibraryEntry> local,
    MediaItem item,
  ) {
    final keys = libraryKeysOf(item);
    for (final e in local.values) {
      if (libraryKeysOf(e.item).intersection(keys).isNotEmpty) return e;
    }
    return null;
  }

  /// Chave TMDB da biblioteca: resultado da busca híbrida vem do
  /// TMDB sem simklId, mas a obra na biblioteca guarda o id TMDB
  /// — sem esta chave o selo/filtro "ocultar biblioteca" vazava
  /// justamente nos resultados TMDB. Tipo junto: filme e série
  /// repetem número no TMDB.
  static String? libraryTmdbKeyOf(MediaItem item) =>
      item.tmdbId == null ? null : 'tmdb|${item.endpointType}|${item.tmdbId}';

  /// Está na biblioteca (união local+Simkl)? Mesma fonte do selo
  /// redondo da capa ([libraryKeysNotifier]).
  static bool isInLibrary(MediaItem item, Set<String> keys) =>
      libraryKeysOf(item).intersection(keys).isNotEmpty;

  /// Remove da lista o que já está na biblioteca (filtro do
  /// Descobrir/busca). Pura: quem chama decide quando aplicar.
  static List<MediaItem> withoutLibraryItems(
    List<MediaItem> items,
    Set<String> keys,
  ) => [
    for (final item in items)
      if (!isInLibrary(item, keys)) item,
  ];
  static const _activitiesGateFor = Duration(minutes: 15);

  static final _episodesCache = <String, (DateTime, List<EpisodeItem>)>{};
  static final _detailCache = <String, (DateTime, MediaItem)>{};
  // Estado assistido por título: memória+disco, fresco por 24 h e
  // atualizado na hora nas escritas próprias; delta da biblioteca
  // que traz o título derruba o estado salvo dele.
  static final _watchStateCache = <String, (DateTime, WatchState)>{};
  static const _watchStateFreshFor = Duration(hours: 24);
  // Arquivos do CDN (trending/calendário) e ponte TMDB→Simkl:
  // o mesmo arquivo não se baixa duas vezes em 6 h, e o mapa de
  // ids não muda nunca.
  static final _cdnCache = <String, (DateTime, dynamic)>{};
  static final _cdnInflight = <String, Future<dynamic>>{};
  static final _byTmdbCache = <String, MediaItem>{};

  /// Quanto resta da cota diária (headers X-RateLimit-* das chamadas
  /// autenticadas), persistido p/ o Sobre mostrar mesmo sem chamada
  /// nesta sessão. (restantes, limite, quando foi lido)
  /// POR ESCOPO (perfil+conta): trocar de conta não mostra a cota
  /// da outra, e leitura de outro dia (reset à meia-noite do leste
  /// dos EUA) é descartada em vez de exibida como se fosse hoje.
  static int? rateLimitRemaining;
  static int? rateLimitLimit;
  static DateTime? rateLimitAt;
  static String? _quotaScope;
  static final rateLimitNotifier = ValueNotifier<(int?, int?, DateTime?)>((
    null,
    null,
    null,
  ));

  /// Dia no leste dos EUA (reset da cota): EDT (UTC-4) do 2º
  /// domingo de março ao 1º domingo de novembro, EST (UTC-5) fora.
  static String _easternDayKey(DateTime instant) {
    final utc = instant.toUtc();
    DateTime nthSunday(int year, int month, int n) {
      final first = DateTime.utc(year, month, 1);
      final offset = (7 - first.weekday) % 7; // domingo = weekday 7
      return DateTime.utc(year, month, 1 + offset + 7 * (n - 1));
    }

    final dstStart = nthSunday(utc.year, 3, 2).add(const Duration(hours: 7));
    final dstEnd = nthSunday(utc.year, 11, 1).add(const Duration(hours: 6));
    final offset = utc.isAfter(dstStart) && utc.isBefore(dstEnd) ? -4 : -5;
    final eastern = utc.add(Duration(hours: offset));
    return '${eastern.year}-${eastern.month}-${eastern.day}';
  }

  /// Leitura de cota ainda vale? Só se foi no mesmo dia do leste
  /// dos EUA que [now] — depois do reset ela não diz nada.
  static bool quotaReadingIsCurrent(DateTime at, DateTime now) =>
      _easternDayKey(at) == _easternDayKey(now);

  static void _resetQuota(String scope) {
    _quotaScope = scope;
    rateLimitRemaining = null;
    rateLimitLimit = null;
    rateLimitAt = null;
    rateLimitNotifier.value = (null, null, null);
  }

  /// Chamada autenticada deste escopo vai acontecer: se o escopo
  /// mudou (troca de perfil/conta), zera o contador exibido e
  /// relê o persistido DESTE escopo.
  void _noteQuotaScope() {
    final scope = _scope;
    if (_quotaScope == scope) return;
    _resetQuota(scope);
    loadPersistedRateLimit(scope);
  }

  void _noteRateLimit(http.Response res) {
    final remaining = int.tryParse(res.headers['x-ratelimit-remaining'] ?? '');
    final limit = int.tryParse(res.headers['x-ratelimit-limit'] ?? '');
    if (remaining == null && limit == null) return;
    final scope = _scope;
    if (_quotaScope != scope) _resetQuota(scope);
    rateLimitRemaining = remaining ?? rateLimitRemaining;
    rateLimitLimit = limit ?? rateLimitLimit;
    rateLimitAt = _clock();
    rateLimitNotifier.value = (rateLimitRemaining, rateLimitLimit, rateLimitAt);
    final savedRemaining = rateLimitRemaining;
    final savedLimit = rateLimitLimit;
    final savedAt = rateLimitAt!;
    // Persiste sem travar a chamada (fire-and-forget), na chave
    // do escopo capturado — não na de quem logar depois.
    () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (savedRemaining != null) {
          await prefs.setInt('simkl_quota_${scope}_remaining', savedRemaining);
        }
        if (savedLimit != null) {
          await prefs.setInt('simkl_quota_${scope}_limit', savedLimit);
        }
        await prefs.setInt(
          'simkl_quota_${scope}_at',
          savedAt.millisecondsSinceEpoch,
        );
      } catch (_) {}
    }();
  }

  /// Lê a cota persistida do escopo (Sobre, antes de qualquer
  /// chamada). Sem escopo conhecido nesta sessão, nada é lido —
  /// melhor "ainda sem leitura" que a cota de outra conta.
  /// Leitura de outro dia é descartada (e apagada).
  static Future<void> loadPersistedRateLimit([String? scope]) async {
    final effective = scope ?? _quotaScope;
    if (effective == null) return;
    if (_quotaScope != effective) _resetQuota(effective);
    if (rateLimitAt != null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final at = prefs.getInt('simkl_quota_${effective}_at');
      final readAt = at == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(at);
      if (readAt == null || !quotaReadingIsCurrent(readAt, DateTime.now())) {
        // Leitura fresca chegou durante o await: não apaga o que
        // ela acabou de persistir.
        if (_quotaScope == effective && rateLimitAt != null) return;
        await prefs.remove('simkl_quota_${effective}_remaining');
        await prefs.remove('simkl_quota_${effective}_limit');
        await prefs.remove('simkl_quota_${effective}_at');
        return;
      }
      // Escopo pode ter mudado durante o await: não sobrescreve.
      if (_quotaScope != effective || rateLimitAt != null) return;
      rateLimitRemaining = prefs.getInt('simkl_quota_${effective}_remaining');
      rateLimitLimit = prefs.getInt('simkl_quota_${effective}_limit');
      rateLimitAt = readAt;
      rateLimitNotifier.value = (
        rateLimitRemaining,
        rateLimitLimit,
        rateLimitAt,
      );
    } catch (_) {}
  }

  /// Limpeza leve de sessão ociosa (TV): só caches de leitura
  /// em memória. Não toca biblioteca, fila pendente, login
  /// nem cache em disco — reabrir continua rápido e seguro.
  static void clearLightMemoryCaches() {
    _searchCache.clear();
    _discoverCache.clear();
    _episodesCache.clear();
    _detailCache.clear();
    _watchStateCache.clear();
    _cdnCache.clear();
    _byTmdbCache.clear();
    _homeMemory = null;
    _homeMemoryAt = null;
  }

  static void clearCachesForTest() {
    _searchCache.clear();
    _discoverCache.clear();
    _libraries.clear();
    _librarySyncs.clear();
    _sessionSyncedScopes.clear();
    _pendingQueues.clear();
    _pendingLoads.clear();
    _pendingFlushes.clear();
    _localLibraries.clear();
    _localLoads.clear();
    libraryKeysNotifier.value = const {};
    libraryStatusNotifier.value = const {};
    _playbackCache = null;
    _playbackCacheAt = null;
    _lastScrobbleAt.clear();
    pendingNotifier.value = const [];
    _episodesCache.clear();
    _detailCache.clear();
    _watchStateCache.clear();
    _cdnCache.clear();
    _cdnInflight.clear();
    _byTmdbCache.clear();
    _homeMemory = null;
    _homeMemoryAt = null;
    lastHomeError = null;
    rateLimitRemaining = null;
    rateLimitLimit = null;
    rateLimitAt = null;
    _quotaScope = null;
    rateLimitNotifier.value = (null, null, null);
    _inflightGet.clear();
    // Fila de ritmo de teste anterior não vaza pro próximo
    // (golden do Descobrir saía com/sem Erro conforme a suíte).
    _queue = Future.value();
    _lastStart = null;
    _cooldownUntil = null;
    lastSearchWarning = null;
    diskCache.resetForTest();
  }

  // Fila serializada global: NUNCA duas chamadas à API do Simkl ao
  // mesmo tempo (biblioteca/histórico/detalhe pediam em paralelo e
  // o 429 vinha frequente — outros apps não fazem isso). Começos
  // espaçados de 350 ms e, num 429, cooldown global: ninguém mais
  // bate na API até a pausa acabar.
  static Future<void> _queue = Future.value();
  static DateTime? _lastStart;
  static DateTime? _cooldownUntil;
  static final _inflightGet = <String, Future<http.Response>>{};
  static const _minInterval = Duration(milliseconds: 350);

  Future<T> _enqueue<T>(Future<T> Function() task) {
    final run = _queue.then((_) => task());
    // A fila anda mesmo se uma tarefa falhar.
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Espera o cooldown do 429 e o espaçamento mínimo entre começos.
  /// Cooldown (cota do usuário) só segura chamada autenticada:
  /// endpoint público (episódios, detalhe) não gasta a cota e não
  /// pode ficar bloqueado por ela.
  Future<void> _pace({required bool needsAuth}) async {
    final now = _clock();
    final cooldown = needsAuth ? _cooldownUntil : null;
    if (cooldown != null && cooldown.isAfter(now)) {
      final remaining = cooldown.difference(now);
      if (remaining > const Duration(seconds: 8)) {
        throw SimklRateLimitException(retryAfter: remaining);
      }
      await _delay(remaining);
    }
    final last = _lastStart;
    if (last != null) {
      final elapsed = _clock().difference(last);
      if (elapsed < _minInterval) await _delay(_minInterval - elapsed);
    }
    _lastStart = _clock();
  }

  static const _staleWarning =
      'Mostrando resultados salvos: o Simkl limitou as consultas '
      'agora. Tente atualizar em instantes.';

  static const _base = 'https://api.simkl.com';

  Uri _uri(String path, [Map<String, String> extra = const {}]) =>
      Uri.parse('$_base$path').replace(
        queryParameters: {
          'client_id': clientId,
          'app-name': 'PotePlay',
          'app-version': appVersion,
          ...extra,
        },
      );

  Future<Map<String, String>> _headers({required bool needsAuth}) async {
    // Token só onde é exigido: mandar Bearer em endpoint público
    // faz a consulta contar na cota diária do usuário à toa.
    final token = needsAuth ? await auth?.validAccessToken(clientId) : null;
    if (needsAuth && token == null) {
      throw SimklException(
        'No Simkl atual, buscar exige login. Entre com sua conta do '
        'Simkl em Configurações.',
        permanent: true,
        session: true,
      );
    }
    return {
      'User-Agent': appUserAgent,
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Retry-After do Simkl: segundos até liberar (na cota diária,
  /// até o reset — pode passar de 40000) ou data HTTP. Teto de
  /// 24 h: acima disso é valor inválido, ignora.
  Duration? _parseRetryAfter(http.Response res) {
    final raw = res.headers['retry-after']?.trim();
    if (raw == null || raw.isEmpty) return null;
    Duration? wait;
    final secs = int.tryParse(raw);
    if (secs != null) {
      wait = Duration(seconds: secs);
    } else {
      final when = DateTime.tryParse(raw);
      if (when != null) wait = when.difference(_clock());
    }
    if (wait == null || wait <= Duration.zero) return null;
    return wait > const Duration(hours: 24) ? null : wait;
  }

  /// Quanto esperar num 429 antes de tentar de novo na hora:
  /// Retry-After curto, senão espera crescente. Null = pausa longa
  /// (cota diária), não se espera com a tela travada.
  Duration? _retryAfter(http.Response res, int attempt) {
    final wait =
        _parseRetryAfter(res) ?? Duration(seconds: 2 << attempt); // 2s, 4s
    return wait > const Duration(seconds: 8) ? null : wait;
  }

  /// Executa [send] com Bearer; em 401, renova o token e tenta uma
  /// vez; em 429, espera (Retry-After, teto 8 s) e tenta até 2 vezes
  /// antes de desistir com mensagem amigável.
  Future<http.Response> _send(
    Future<http.Response> Function(Map<String, String> headers) send, {
    required bool needsAuth,
  }) => _enqueue(() => _sendQueued(send, needsAuth: needsAuth));

  Future<http.Response> _sendQueued(
    Future<http.Response> Function(Map<String, String> headers) send, {
    required bool needsAuth,
  }) async {
    if (needsAuth) _noteQuotaScope();
    await _pace(needsAuth: needsAuth);
    var headers = await _headers(needsAuth: needsAuth);
    var refreshed = false;
    for (var attempt = 0; ; attempt++) {
      final res = await send(headers).timeout(const Duration(seconds: 20));
      // Só chamada autenticada conta na cota do usuário; header de
      // endpoint público não entra no contador.
      if (needsAuth) _noteRateLimit(res);
      if (res.statusCode == 429) {
        final wait = _retryAfter(res, attempt);
        final pause = _parseRetryAfter(res);
        // Cooldown: as próximas chamadas autenticadas esperam a
        // pausa em vez de empilhar mais 429 (teto 24 h no parse).
        if (needsAuth) {
          _cooldownUntil = _clock().add(
            pause ?? wait ?? const Duration(seconds: 30),
          );
        }
        if (wait != null && attempt < 2) {
          await _delay(wait);
          _lastStart = _clock();
          continue;
        }
        throw SimklRateLimitException(retryAfter: pause);
      }
      if (res.statusCode == 401 && auth != null && !refreshed) {
        refreshed = true;
        final token = await auth!.refresh(clientId);
        if (token != null) {
          headers = {
            'User-Agent': appUserAgent,
            'Authorization': 'Bearer $token',
          };
          continue;
        }
      }
      if (res.statusCode == 401) {
        throw SimklException(
          'Sessão do Simkl expirada. Entre de novo em Configurações.',
          permanent: true,
          session: true,
        );
      }
      if (res.statusCode == 412) {
        throw SimklException(
          'O Simkl recusou a identificação do aplicativo.',
          permanent: true,
        );
      }
      if (res.statusCode != 200 && res.statusCode != 201) {
        throw SimklException(
          'Simkl respondeu ${res.statusCode}. Tente de novo.',
        );
      }
      return res;
    }
  }

  /// GET idêntico já em andamento é reaproveitado (coalescência):
  /// duas telas pedindo a mesma coisa = uma consulta só.
  Future<http.Response> _getResponse(Uri uri, {bool needsAuth = false}) {
    final key = '${identityHashCode(auth)}|$needsAuth|$uri';
    final pending = _inflightGet[key];
    if (pending != null) return pending;
    final future = _send(
      (h) => _client.get(uri, headers: h),
      needsAuth: needsAuth,
    );
    _inflightGet[key] = future;
    future.then(
      (_) {
        _inflightGet.remove(key);
      },
      onError: (_) {
        _inflightGet.remove(key);
      },
    );
    return future;
  }

  Future<dynamic> _get(Uri uri, {bool needsAuth = false}) async {
    final res = await _getResponse(uri, needsAuth: needsAuth);
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  /// Busca por texto. [type]: all | movie | tv | anime.
  /// Fresco por 24 h; em erro, o salvo (até 7 dias) segura a tela
  /// (aviso em [lastSearchWarning]).
  Future<List<MediaItem>> search(
    String type,
    String query, {
    int page = 1,
  }) async {
    final key = '$type|${query.trim().toLowerCase()}|$page';
    var hit = _searchCache[key];
    if (hit != null && _clock().difference(hit.$1) < _searchFreshFor) {
      lastSearchWarning = null;
      return hit.$2;
    }
    // Cache em disco: fresco dispensa a rede; velho segura no 429.
    final disk = await diskCache.get('search|$key');
    if (disk != null) {
      try {
        final items = (jsonDecode(disk.$1) as List)
            .whereType<Map>()
            .map((e) => MediaItem.fromCacheJson(e.cast<String, dynamic>()))
            .toList();
        hit = (disk.$2, items);
        _searchCache[key] = hit;
        if (_clock().difference(disk.$2) < _searchFreshFor) {
          lastSearchWarning = null;
          return items;
        }
      } catch (_) {}
    }
    try {
      final data = await _get(
        _uri('/search/$type', {
          'q': query,
          'page': '$page',
          'limit': '50',
          'extended': 'full',
        }),
        needsAuth: true,
      );
      if (data is! List) return const [];
      final fallback = type == 'movie' ? 'movies' : type;
      final items = data
          .whereType<Map>()
          .map(
            (e) => MediaItem.fromSimkl(
              e.cast<String, dynamic>(),
              fallbackType: fallback == 'all' ? null : fallback,
            ),
          )
          .toList();
      _searchCache[key] = (_clock(), items);
      await diskCache.put(
        'search|$key',
        jsonEncode(items.map((e) => e.toCacheJson()).toList()),
        storedAt: _clock(),
      );
      lastSearchWarning = null;
      return items;
    } catch (_) {
      if (hit != null && _clock().difference(hit.$1) < _staleFor) {
        lastSearchWarning = _staleWarning;
        return hit.$2;
      }
      rethrow;
    }
  }

  static const _premiumListsMessage =
      'Listas do Simkl pela API são só pra contas PRO/VIP '
      '(a sua é gratuita ou a lista não existe — a API não '
      'distingue os dois casos). No site do Simkl a lista '
      'continua visível; aqui dentro, sem PRO/VIP, ela não '
      'abre.';

  /// Uma lista personalizada pelo id (colar link/ID na busca
  /// de Listas). Sem busca global na API — ver
  /// [SimklCustomList].
  Future<SimklCustomList> customList(int id, {int page = 1}) async {
    final data = await _get(
      _uri('/lists/$id', {'page': '$page', 'limit': '100'}),
      needsAuth: true,
    );
    if (SimklCustomList.isPremiumOnly(data)) {
      throw SimklException(_premiumListsMessage, permanent: true);
    }
    final list = data is Map
        ? SimklCustomList.fromJson(data.cast<String, dynamic>())
        : null;
    if (list == null) {
      throw SimklException('O Simkl não devolveu essa lista.', permanent: true);
    }
    return list;
  }

  /// Listas públicas de um usuário pelo id dele (PRO/VIP).
  Future<List<SimklCustomList>> userCustomLists(int userId) async {
    final data = await _get(
      _uri('/lists/user/$userId', {'limit': '100'}),
      needsAuth: true,
    );
    if (SimklCustomList.isPremiumOnly(data)) {
      throw SimklException(_premiumListsMessage, permanent: true);
    }
    return asList(asMap(data)['lists'])
        .whereType<Map>()
        .map((e) => SimklCustomList.fromJson(e.cast<String, dynamic>()))
        .whereType<SimklCustomList>()
        .toList();
  }

  /// O candidato da ponte TMDB→Simkl é a MESMA obra?
  /// Id TMDB não é único: filme e série têm sequências
  /// separadas e o mesmo número existe nos dois (doc do
  /// Simkl exige `type` junto do `tmdb`). Sem conferir,
  /// abrir a série "As Células de Yumi" (2021) resolvia pro
  /// filme de mesmo id TMDB "¡Olé torero!" com a capa da
  /// série (teste do Leandro, 17/12/2026). Tipo tem de
  /// bater (série TMDB pode ser anime no Simkl) e ano, quando
  /// os dois lados têm, não pode divergir além de 1 (estreia
  /// festival × lançamento). Não bateu = sem rastreio, nunca
  /// a obra errada.
  static bool tmdbBridgeMatches(
    MediaItem candidate, {
    required String tmdbId,
    required String endpointType,
    int? year,
  }) {
    if (candidate.simklId == null) return false;
    final echoed = candidate.tmdbId;
    if (echoed != null && echoed != tmdbId) return false;
    final typeOk = switch (endpointType) {
      'movies' => candidate.endpointType == 'movies',
      // TMDB não tem tipo anime: anime mora em tv lá e pode
      // voltar como anime ou tv do Simkl.
      _ => candidate.endpointType == 'tv' || candidate.endpointType == 'anime',
    };
    if (!typeOk) return false;
    if (year != null &&
        candidate.year != null &&
        (candidate.year! - year).abs() > 1) {
      return false;
    }
    return true;
  }

  /// Nome do usuário da conta conectada (criar perfil já
  /// conectando o Simkl puxa o nome — Leandro, 19/12/2026).
  /// Parse defensivo: formato varia (user/account/name).
  static String? parseUserDisplayName(Object? j) {
    if (j is! Map) return null;
    String? pick(Object? v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    for (final key in ['user', 'account', 'profile']) {
      final inner = j[key];
      if (inner is Map) {
        final name =
            pick(inner['name']) ??
            pick(inner['username']) ??
            pick(inner['display_name']);
        if (name != null) return name;
      }
    }
    return pick(j['name']) ?? pick(j['username']) ?? pick(j['display_name']);
  }

  Future<String?> userDisplayName() async => (await userAccountInfo())?.name;

  /// Nome + maioridade da conta (criar usuário conectando o
  /// Simkl já aplica os dois — Leandro, 19/12/2026). Parse
  /// defensivo: idade/data de nascimento/adulto em formatos
  /// variados; sem sinal conhecido, maioridade fica null e
  /// nada é inventado.
  static ({String? name, bool? adult, int? age})? parseUserAccountInfo(
    Object? j, {
    DateTime? now,
  }) {
    if (j is! Map) return null;
    final maps = <Map>[
      j,
      for (final k in ['user', 'account', 'profile'])
        if (j[k] is Map) j[k] as Map,
    ];
    int? age;
    bool? adult;
    for (final m in maps) {
      for (final k in ['age', 'idade']) {
        final v = m[k];
        age ??= v is num ? v.toInt() : int.tryParse('${v ?? ''}');
      }
      for (final k in [
        'birthdate',
        'birthday',
        'date_of_birth',
        'birth_date',
        'dob',
      ]) {
        final v = m[k]?.toString();
        if (v == null || age != null) continue;
        final born = DateTime.tryParse(v);
        if (born == null) continue;
        final today = now ?? DateTime.now();
        var years = today.year - born.year;
        if (today.month < born.month ||
            (today.month == born.month && today.day < born.day)) {
          years--;
        }
        if (years >= 0 && years < 130) age = years;
      }
      for (final k in ['adult', 'is_adult', 'over_18', 'maior_de_idade']) {
        final v = m[k];
        if (v is bool) adult ??= v;
      }
    }
    if (age != null) adult = age >= 18;
    return (name: parseUserDisplayName(j), adult: adult, age: age);
  }

  Future<({String? name, bool? adult, int? age})?> userAccountInfo() async {
    final res = await _send(
      (headers) => _client.get(_uri('/users/settings'), headers: headers),
      needsAuth: true,
    );
    if (res.statusCode != 200) return null;
    try {
      return parseUserAccountInfo(jsonDecode(res.body));
    } catch (_) {
      return null;
    }
  }

  /// Resolve um título pelo id TMDB (/search/id) — ponte da
  /// busca/filmografia do TMDB de volta pro catálogo Simkl.
  /// [endpointType] (movies|tv|anime) é obrigatório porque o
  /// id TMDB sozinho é ambíguo entre filme e série; [year]
  /// valida o candidato antes de aceitar.
  Future<MediaItem?> byTmdbId(
    String tmdbId, {
    required String endpointType,
    int? year,
  }) async {
    final tmdbKind = endpointType == 'movies' ? 'movie' : 'tv';
    // v2: a chave antiga era só o id (sem tipo) e guardava a
    // obra errada pra sempre — abandonada, nunca lida.
    final cacheKey = 'bytmdb-v2|$tmdbKind|$tmdbId';
    bool ok(MediaItem item) => tmdbBridgeMatches(
      item,
      tmdbId: tmdbId,
      endpointType: endpointType,
      year: year,
    );
    // Mapa TMDB→Simkl não muda: memória+disco sem validade, a
    // filmografia não repaga a ponte a cada título aberto.
    final mem = _byTmdbCache[cacheKey];
    if (mem != null && ok(mem)) return mem;
    final disk = await diskCache.get(cacheKey);
    if (disk != null) {
      try {
        final item = MediaItem.fromCacheJson(
          (jsonDecode(disk.$1) as Map).cast<String, dynamic>(),
        );
        if (ok(item)) {
          _byTmdbCache[cacheKey] = item;
          return item;
        }
      } catch (_) {}
    }
    try {
      final data = await _get(
        _uri('/search/id', {'tmdb': tmdbId, 'type': tmdbKind}),
      );
      final list = data is List ? data : (data is Map ? [data] : const []);
      final candidates = [
        for (final e in list.whereType<Map>())
          MediaItem.fromSimkl(e.cast<String, dynamic>()),
      ].where(ok).toList();
      if (candidates.isEmpty) return null;
      // Melhor candidato: tipo exato primeiro, ano mais perto
      // depois — nunca "o primeiro da lista" (era o bug).
      candidates.sort((a, b) {
        final exactA = a.endpointType == endpointType ? 0 : 1;
        final exactB = b.endpointType == endpointType ? 0 : 1;
        if (exactA != exactB) return exactA - exactB;
        int yearDiff(MediaItem e) =>
            year == null || e.year == null ? 99 : (e.year! - year).abs();
        return yearDiff(a) - yearDiff(b);
      });
      final item = candidates.first;
      _byTmdbCache[cacheKey] = item;
      await diskCache.put(
        cacheKey,
        jsonEncode(item.toCacheJson()),
        storedAt: _clock(),
      );
      return item;
    } catch (_) {}
    return null;
  }

  /// Resolve pelo ID externo exato (`mal`, `anilist`,
  /// `anidb`, `kitsu`) via /search/id. Ponte do item AniList
  /// (base de anime) pro Simkl do rastreio: episódios e
  /// marcação continuam nele. Só aceita candidato anime com
  /// o mesmo ID ecoado ou sem eco contraditório; falha
  /// devolve null, sem inventar obra.
  Future<MediaItem?> byExternalId(String kind, String id) async {
    if (!const {'mal', 'anilist', 'anidb', 'kitsu'}.contains(kind) ||
        id.isEmpty) {
      return null;
    }
    try {
      final data = await _get(_uri('/search/id', {kind: id}));
      final list = data is List ? data : (data is Map ? [data] : const []);
      for (final e in list.whereType<Map>()) {
        final item = MediaItem.fromSimkl(
          e.cast<String, dynamic>(),
          fallbackType: 'anime',
        );
        if (item.simklId == null || item.endpointType != 'anime') continue;
        final echoed = item.ids[kind];
        if (echoed != null && echoed.isNotEmpty && echoed != id) continue;
        return item;
      }
    } catch (_) {}
    return null;
  }

  /// Candidato da busca título+ano é a mesma obra? Título
  /// normalizado igual (principal ou alternativo) e ano a no
  /// máximo 1 de distância quando os dois lados têm ano.
  static bool titleYearMatches(
    MediaItem candidate, {
    required String title,
    int? year,
    required String endpointType,
  }) {
    if (candidate.simklId == null) return false;
    final typeOk = switch (endpointType) {
      'movies' => candidate.endpointType == 'movies',
      'anime' => candidate.endpointType == 'anime',
      _ => candidate.endpointType == 'tv' || candidate.endpointType == 'anime',
    };
    if (!typeOk) return false;
    if (year != null &&
        candidate.year != null &&
        (candidate.year! - year).abs() > 1) {
      return false;
    }
    String norm(String v) =>
        v.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final wanted = norm(title);
    if (wanted.isEmpty) return false;
    final names = [
      candidate.title,
      candidate.enTitle ?? '',
      for (final a in candidate.altTitles) a.name,
    ];
    return names.any((n) => norm(n) == wanted);
  }

  bool _hasSourceIds(MediaItem item) =>
      (item.imdbId?.isNotEmpty ?? false) ||
      (item.kitsuId?.isNotEmpty ?? false) ||
      (item.malId?.isNotEmpty ?? false);

  /// Resolve os IDs que as extensões pedem (imdb/kitsu/mal)
  /// antes de buscar fontes (Leandro, 19/12/2026): página
  /// nascida do TMDB (ex.: JoJo pela Crunchyroll) chegava sem
  /// o mapa de IDs do Simkl e a folha dizia "não tem ID".
  /// Ponte TMDB→Simkl primeiro, detalhe completo depois;
  /// reserva é busca título+ano validada. Falha devolve o
  /// item como estava, sem inventar ID.
  Future<MediaItem> resolveIdsForSources(MediaItem item) async {
    if (_hasSourceIds(item)) return item;
    var current = item;
    try {
      if (current.simklId == null && current.tmdbId != null) {
        final resolved = await byTmdbId(
          current.tmdbId!,
          endpointType: current.endpointType,
          year: current.year,
        );
        if (resolved != null) current = current.mergedWith(resolved);
      }
      if (!_hasSourceIds(current) && current.simklId != null) {
        final full = await detail(current);
        if (full != null) current = current.mergedWith(full);
      }
      if (_hasSourceIds(current)) return current;
      final type = switch (current.endpointType) {
        'movies' => 'movie',
        'anime' => 'anime',
        _ => 'tv',
      };
      final results = await search(type, current.title);
      for (final candidate in results) {
        if (!titleYearMatches(
          candidate,
          title: current.title,
          year: current.year,
          endpointType: current.endpointType,
        )) {
          continue;
        }
        var merged = current.mergedWith(candidate);
        if (!_hasSourceIds(merged)) {
          final full = await detail(merged);
          if (full != null) merged = merged.mergedWith(full);
        }
        if (_hasSourceIds(merged)) return merged;
      }
    } catch (_) {}
    return current;
  }

  /// Sobrepõe a nota conhecida localmente (biblioteca do
  /// aparelho) num item: o detalhe público do Simkl não traz
  /// `user_rating`, mas a tela do título mostra a nota sem
  /// chamada extra. Nota apagada conhecida também sobrepõe
  /// (apaga a velha que o item carregava).
  Future<MediaItem> _withKnownRating(MediaItem item) async {
    final local = await _loadLocal();
    final entry = findLocalEntry(local, item);
    if (entry == null || !entry.userRatingKnown) return item;
    return item.withUserRating(entry.userRating);
  }

  /// Detalhe completo (sinopse, gêneros...) pelo ID do Simkl.
  /// Isento da cota diária, mas cacheado 72 h (memória+disco):
  /// reabrir o mesmo título não volta à rede; em erro, o salvo
  /// de qualquer idade segura a tela.
  Future<MediaItem?> detail(MediaItem item) async {
    if (item.simklId == null) return null;
    // v2: entradas v1 não guardavam relacionados/recomendados/
    // similares e serviam o Detalhe sem essas seções por 72 h.
    final key = 'detail-v2|${item.endpointType}|${item.simklId}';
    final mem = _detailCache[key];
    if (mem != null &&
        _clock().difference(mem.$1) < const Duration(hours: 72)) {
      return _withKnownRating(item.mergedWith(mem.$2));
    }
    MediaItem? stale = mem?.$2;
    final disk = await diskCache.get(key);
    if (disk != null) {
      try {
        final cached = MediaItem.fromCacheJson(
          (jsonDecode(disk.$1) as Map).cast<String, dynamic>(),
        );
        _detailCache[key] = (disk.$2, cached);
        stale = cached;
        if (_clock().difference(disk.$2) < const Duration(hours: 72)) {
          return await _withKnownRating(item.mergedWith(cached));
        }
      } catch (_) {}
    }
    final path = switch (item.endpointType) {
      'tv' => '/tv/${item.simklId}',
      'anime' => '/anime/${item.simklId}',
      _ => '/movies/${item.simklId}',
    };
    dynamic data;
    try {
      data = await _get(_uri(path));
    } catch (_) {
      if (stale != null) {
        return _withKnownRating(item.mergedWith(stale));
      }
      rethrow;
    }
    if (data is! Map) {
      return stale == null ? null : _withKnownRating(item.mergedWith(stale));
    }
    final full = MediaItem.fromSimkl(
      data.cast<String, dynamic>(),
      fallbackType: item.endpointType,
    );
    _detailCache[key] = (_clock(), full);
    await diskCache.put(
      key,
      jsonEncode(full.toCacheJson(full: true)),
      storedAt: _clock(),
    );
    return _withKnownRating(item.mergedWith(full));
  }

  // --- Home: arquivos públicos data.simkl.in (sem token, mesmo no V2) ---

  /// Último erro real da Home (diagnóstico visível na tela).
  static String? lastHomeError;

  static HomeData? _homeMemory;
  static DateTime? _homeMemoryAt;

  Uri _cdn(String path) => Uri.parse('https://data.simkl.in$path').replace(
    queryParameters: {
      'client_id': clientId,
      'app-name': 'PotePlay',
      'app-version': appVersion,
    },
  );

  /// Arquivo do CDN com cache memória+disco de 6 h: Home e
  /// Calendário leem o MESMO anime.json — antes cada tela baixava
  /// o arquivo de novo. [force] (atualizar explícito) fura o fresco,
  /// mas em erro o salvo ainda segura.
  Future<dynamic> _getCdn(String path, {bool force = false}) {
    // Coalescência: Home e Calendário pedindo o mesmo arquivo ao
    // mesmo tempo = um download só (force e normal não se misturam).
    final key = '$path|$force';
    final running = _cdnInflight[key];
    if (running != null) return running;
    final future = _getCdnUncached(path, force: force);
    _cdnInflight[key] = future;
    future.then(
      (_) {
        _cdnInflight.remove(key);
      },
      onError: (_) {
        _cdnInflight.remove(key);
      },
    );
    return future;
  }

  Future<dynamic> _getCdnUncached(String path, {bool force = false}) async {
    final mem = _cdnCache[path];
    if (!force &&
        mem != null &&
        _clock().difference(mem.$1) < const Duration(hours: 6)) {
      return mem.$2;
    }
    dynamic stale = mem?.$2;
    if (!force) {
      final disk = await diskCache.get('cdn|$path');
      if (disk != null) {
        try {
          final data = jsonDecode(disk.$1);
          _cdnCache[path] = (disk.$2, data);
          stale = data;
          if (_clock().difference(disk.$2) < const Duration(hours: 6)) {
            return data;
          }
        } catch (_) {}
      }
    }
    try {
      for (var attempt = 0; ; attempt++) {
        final res = await _client
            .get(_cdn(path), headers: {'User-Agent': appUserAgent})
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 429) {
          final wait = _retryAfter(res, attempt);
          if (wait != null && attempt < 1) {
            await _delay(wait);
            continue;
          }
          throw SimklRateLimitException();
        }
        if (res.statusCode != 200 && res.statusCode != 201) {
          throw SimklException(
            'CDN do Simkl respondeu ${res.statusCode} em $path.',
          );
        }
        final body = utf8.decode(res.bodyBytes);
        final data = jsonDecode(body);
        _cdnCache[path] = (_clock(), data);
        await diskCache.put('cdn|$path', body, storedAt: _clock());
        return data;
      }
    } catch (_) {
      if (stale != null) return stale;
      rethrow;
    }
  }

  static List<MediaItem> _parseList(dynamic list, String type, int take) {
    final out = <MediaItem>[];
    for (final e in (list is List ? list : const []).whereType<Map>()) {
      if (out.length >= take) break;
      try {
        out.add(
          MediaItem.fromSimkl(e.cast<String, dynamic>(), fallbackType: type),
        );
      } catch (e) {
        // Item malformado é pulado; nunca derruba a Home.
        lastHomeError ??= 'item ignorado: $e';
      }
    }
    return out;
  }

  /// Em alta de hoje (filmes/séries/anime num arquivo só) + calendário
  /// de anime dos próximos 7 dias. Cache enxuto de 6 h (os arquivos do
  /// CDN regeneram nesse ritmo); o de séries do calendário tem 2 MB e
  /// fica de fora por leveza na TV de 1 GB.
  Future<HomeData> home({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _homeMemory != null &&
        _homeMemoryAt != null &&
        now.difference(_homeMemoryAt!) < const Duration(hours: 6)) {
      return _homeMemory!;
    }
    if (!force) {
      final cached = await _homeFromCache(now);
      if (cached != null) {
        _homeMemory = cached;
        _homeMemoryAt = now;
        return cached;
      }
    }
    // Cada arquivo por si: um falhar não derruba o outro
    // (antes, Future.wait fazia a Home inteira dar erro —
    // bug relatado na 0.0.32, nem catálogo de extensão
    // aparecia). Só erro se os dois falharem e não houver
    // cache, mesmo velho.
    dynamic trendRaw;
    dynamic calendarRaw;
    Object? firstError;
    await Future.wait([
      () async {
        try {
          trendRaw = await _getCdn(
            '/discover/trending/today_100.json',
            force: force,
          );
        } catch (e) {
          firstError ??= e;
        }
      }(),
      () async {
        try {
          calendarRaw = await _getCdn('/calendar/v2/anime.json', force: force);
        } catch (e) {
          firstError ??= e;
        }
      }(),
    ]);
    final trend = trendRaw is Map
        ? trendRaw.cast<String, dynamic>()
        : const <String, dynamic>{};
    List<MediaItem> safeParse(List<MediaItem> Function() f) {
      try {
        return f();
      } catch (e) {
        firstError ??= e;
        return const [];
      }
    }

    final data = HomeData(
      trendingMovies: safeParse(
        () => _parseList(trend['movies'], 'movies', 60),
      ),
      trendingTv: safeParse(() => _parseList(trend['tv'], 'tv', 60)),
      trendingAnime: safeParse(() => _parseList(trend['anime'], 'anime', 60)),
      calendarAnime: safeParse(() => _parseCalendar(calendarRaw, 'anime', now)),
    );
    if (data.isEmpty) lastHomeError ??= firstError?.toString();
    if (data.isEmpty) {
      final stale = await _homeFromCache(now, ignoreAge: true);
      if (stale != null && !stale.isEmpty) return stale;
      if (firstError != null) throw firstError!;
      return data;
    }
    _homeMemory = data;
    _homeMemoryAt = now;
    await _homeToCache(data, now);
    return data;
  }

  /// Calendário da semana (anime, CDN público, sem login): todos os
  /// episódios de hoje até daqui a 7 dias, ordenados por data/hora.
  /// O arquivo de séries tem ~2 MB e fica de fora por leveza (TV 1 GB).
  Future<List<MediaItem>> calendarWeek({bool force = false}) async {
    final data = await _getCdn('/calendar/v2/anime.json', force: force);
    return parseCalendarWeek(data, DateTime.now());
  }

  /// Parse testável do calendário da semana: sem dedupe (o mesmo anime
  /// pode sair mais de uma vez na semana), janela [hoje, hoje+7d).
  /// Mês inteiro do mesmo arquivo do CDN (carregado só ao abrir o
  /// modo mês; nada de arquivo maior).
  /// Semana atual domingo→sábado (mesmo arquivo do CDN).
  Future<List<MediaItem>> calendarCurrentWeek({bool force = false}) async {
    final data = await _getCdn('/calendar/v2/anime.json', force: force);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sunday = today.subtract(Duration(days: today.weekday % 7));
    return _parseCalendar(
      data,
      'anime',
      sunday,
      dedupe: false,
      limit: 1000,
      window: const Duration(days: 7),
    );
  }

  Future<List<MediaItem>> calendarMonth({bool force = false}) async {
    final data = await _getCdn('/calendar/v2/anime.json', force: force);
    return parseCalendarMonth(data, DateTime.now());
  }

  /// Calendário pessoal: SÓ o que a pessoa acompanha
  /// (assistindo/quero assistir/em pausa na biblioteca local),
  /// anime + série + filme. Arquivos CDN públicos cruzados com
  /// a cópia local — 0 cota; só baixa o arquivo dos tipos que a
  /// pessoa segue. Semana = arquivo rolante; mês = arquivo do
  /// mês. Capas vêm do item da biblioteca (cache local).
  Future<List<MediaItem>> personalCalendar({
    bool month = false,
    bool force = false,
    DateTime? monthStart,
  }) async {
    // force é só dos arquivos CDN do calendário: forçar a
    // biblioteca junto gastaria o portão de activities à toa.
    final lib = await _ensureLibrary();
    const followedStatuses = {'watching', 'plantowatch', 'hold'};
    final followed = <String, Set<int>>{};
    final libraryItems = <String, MediaItem>{};
    for (final e in lib.entries) {
      final item = e.$2;
      if (!followedStatuses.contains(item.status) || item.simklId == null) {
        continue;
      }
      followed.putIfAbsent(item.endpointType, () => {}).add(item.simklId!);
      libraryItems['${item.endpointType}|${item.simklId}'] = item;
    }
    if (followed.isEmpty) return const [];
    final now = DateTime.now();
    final DateTime start;
    final Duration window;
    if (month) {
      final base = monthStart ?? now;
      start = DateTime(base.year, base.month, 1);
      window = DateTime(base.year, base.month + 1, 1).difference(start);
    } else {
      final today = DateTime(now.year, now.month, now.day);
      start = today.subtract(Duration(days: today.weekday % 7));
      window = const Duration(days: 7);
    }
    const files = {
      'anime': 'anime.json',
      'tv': 'tv.json',
      'movies': 'movie_release.json',
    };
    final dataByType = <String, dynamic>{};
    await Future.wait([
      for (final type in followed.keys)
        if (files.containsKey(type))
          () async {
            final path = month
                ? '/calendar/v2/${start.year}/${start.month}/${files[type]}'
                : '/calendar/v2/${files[type]}';
            try {
              dataByType[type] = await _getCdn(path, force: force);
            } catch (_) {
              // Um arquivo fora não derruba os outros tipos.
            }
          }(),
    ]);
    final out = parsePersonalCalendar(
      dataByType,
      followed,
      start,
      window,
      libraryItems: libraryItems,
    );
    // Guarda só a data do lançamento mais recente de cada
    // título acompanhado: o Continuar assistindo usa isso
    // pra destacar episódio novo sem baixar o calendário
    // de novo (inclusive em economia de rede, depois que
    // Calendário/Atividade já passaram por aqui).
    await _recordContinueReleaseDates(out);
    return out;
  }

  String get _continueReleaseDatesKey =>
      '${auth?.keyPrefix ?? ''}continue_release_dates';

  static String continueReleaseKey(MediaItem item) =>
      '${item.endpointType}|${item.simklId}';

  Future<Map<String, DateTime>> _loadContinueReleaseDates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_continueReleaseDatesKey);
      if (raw == null) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final since = _clock().subtract(const Duration(days: 45));
      return {
        for (final e in decoded.entries)
          if (e.value is num &&
              !DateTime.fromMillisecondsSinceEpoch((e.value as num).toInt())
                  .isBefore(since))
            '${e.key}': DateTime.fromMillisecondsSinceEpoch(
              (e.value as num).toInt(),
            ),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> _recordContinueReleaseDates(Iterable<MediaItem> items) async {
    final now = _clock();
    final since = now.subtract(const Duration(days: 45));
    final dates = {...await _loadContinueReleaseDates()};
    var changed = false;
    for (final item in items) {
      final at = item.airDate;
      if (item.simklId == null ||
          at == null ||
          at.isAfter(now) ||
          at.isBefore(since)) {
        continue;
      }
      final key = continueReleaseKey(item);
      if (dates[key] == null || at.isAfter(dates[key]!)) {
        dates[key] = at;
        changed = true;
      }
    }
    if (!changed) return;
    // Teto pequeno: só o lançamento recente importa pra ordem.
    final kept = dates.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _continueReleaseDatesKey,
        jsonEncode({
          for (final e in kept.take(500)) e.key: e.value.millisecondsSinceEpoch,
        }),
      );
    } catch (_) {
      // Ordem é otimização; falhar aqui não derruba o calendário.
    }
  }

  /// Lançamentos recentes do que a pessoa acompanha
  /// (Leandro, 27/12/2026, referência Tachiyomi): episódios
  /// e filmes que saíram nos últimos 30 dias, mais novo
  /// primeiro. Reusa o calendário pessoal (CDN público,
  /// 0 cota) do mês atual e do anterior — no começo do mês
  /// a janela de 30 dias atravessa a virada.
  Future<List<MediaItem>> recentReleases({bool force = false}) async {
    final now = DateTime.now();
    final months = await Future.wait([
      personalCalendar(month: true, force: force),
      personalCalendar(
        month: true,
        force: force,
        monthStart: DateTime(now.year, now.month - 1, 1),
      ),
    ]);
    return filterRecentReleases([...months[0], ...months[1]], now);
  }

  /// Janela dos lançamentos recentes: já saiu, até 30 dias
  /// atrás, sem repetir o mesmo episódio/filme.
  static List<MediaItem> filterRecentReleases(
    List<MediaItem> items,
    DateTime now,
  ) {
    final since = now.subtract(const Duration(days: 30));
    final seen = <String>{};
    final out = <MediaItem>[];
    for (final item in items) {
      final at = item.airDate;
      if (at == null || at.isAfter(now) || at.isBefore(since)) continue;
      final key =
          '${item.endpointType}|${item.simklId}|'
          '${at.toIso8601String()}|${item.episodeLabel}';
      if (seen.add(key)) out.add(item);
    }
    out.sort((a, b) => b.airDate!.compareTo(a.airDate!));
    return out;
  }

  /// Parse testável do calendário pessoal.
  static List<MediaItem> parsePersonalCalendar(
    Map<String, dynamic> dataByType,
    Map<String, Set<int>> followed,
    DateTime start,
    Duration window, {
    Map<String, MediaItem> libraryItems = const {},
  }) {
    final out = <MediaItem>[];
    final seen = <String>{};
    for (final e in dataByType.entries) {
      final ids = followed[e.key] ?? const <int>{};
      if (ids.isEmpty) continue;
      for (final item in _parseCalendar(
        e.value,
        e.key,
        start,
        dedupe: false,
        limit: 3000,
        window: window,
        onlyIds: ids,
      )) {
        final key =
            '${item.simklId}|${item.airDate?.toIso8601String()}|'
            '${item.episodeLabel}';
        if (!seen.add(key)) continue;
        final lib = libraryItems['${e.key}|${item.simklId}'];
        out.add(
          lib == null
              ? item
              : MediaItem(
                  title: item.title,
                  simklId: item.simklId,
                  year: item.year ?? lib.year,
                  endpointType: item.endpointType,
                  animeType: item.animeType ?? lib.animeType,
                  // Capa da biblioteca local primeiro.
                  posterPath: lib.posterPath ?? item.posterPath,
                  externalPosterUrl: lib.externalPosterUrl,
                  fanartPath: item.fanartPath ?? lib.fanartPath,
                  rating: item.rating ?? lib.rating,
                  genres: item.genres.isEmpty ? lib.genres : item.genres,
                  epCount: item.epCount ?? lib.epCount,
                  status: lib.status,
                  ids: item.ids.isEmpty ? lib.ids : item.ids,
                  network: item.network ?? lib.network,
                  studios: item.studios,
                  airDate: item.airDate,
                  episodeLabel: item.episodeLabel,
                  userRating: lib.userRating ?? item.userRating,
                  releaseStatus: lib.releaseStatus ?? item.releaseStatus,
                  lastWatchedAt: lib.lastWatchedAt,
                  watchedEpisodeCount: lib.watchedEpisodeCount,
                  unairedEpisodeCount: lib.unairedEpisodeCount,
                  hasNextEpisode: lib.hasNextEpisode,
                  libraryAt: lib.libraryAt,
                  firstAired: item.firstAired ?? lib.firstAired,
                  lastAired: item.lastAired ?? lib.lastAired,
                ),
        );
      }
    }
    out.sort((a, b) => (a.airDate ?? start).compareTo(b.airDate ?? start));
    return out;
  }

  static List<MediaItem> parseCalendarMonth(dynamic data, DateTime now) {
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 1);
    return _parseCalendar(
      data,
      'anime',
      start,
      dedupe: false,
      limit: 3000,
      window: end.difference(start),
    );
  }

  static List<MediaItem> parseCalendarWeek(dynamic data, DateTime now) {
    final start = DateTime(now.year, now.month, now.day);
    return _parseCalendar(
      data,
      'anime',
      start,
      dedupe: false,
      limit: 400,
      window: const Duration(days: 7),
    );
  }

  /// Calendário v2: {calendar:[{simkl_id,date,episode}], metadata:{id:{...}}}
  /// Home: próximo episódio de cada anime nos próximos 7 dias (dedupe).
  static List<MediaItem> _parseCalendar(
    dynamic data,
    String type,
    DateTime now, {
    bool dedupe = true,
    int limit = 60,
    Duration window = const Duration(days: 7),
    Set<int>? onlyIds,
  }) {
    if (data is! Map) return const [];
    final meta = data['metadata'] is Map ? data['metadata'] as Map : const {};
    final entries =
        (data['calendar'] is List ? data['calendar'] as List : const [])
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList()
          ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    final seen = <String>{};
    final out = <MediaItem>[];
    final end = now.add(window);
    for (final e in entries) {
      final date = DateTime.tryParse('${e['date']}')?.toLocal();
      // Fim EXCLUSIVO: episódio exatamente no fim da janela
      // (ex.: domingo 00:00 da semana seguinte) é da próxima.
      if (date == null || !date.isBefore(end)) continue;
      // Home: a partir de agora. Semana: [now] já é o início de hoje,
      // então episódios de mais cedo hoje também entram.
      if (date.isBefore(now)) continue;
      final id = '${e['simkl_id']}';
      if (onlyIds != null && !onlyIds.contains(int.tryParse(id))) continue;
      if (dedupe && !seen.add(id)) continue;
      final m = meta[id];
      if (m is! Map) continue;
      final ep = e['episode'] is Map
          ? (e['episode'] as Map).cast<String, dynamic>()
          : null;
      final epNum = ep?['episode'];
      final season = ep?['season'];
      MediaItem base;
      try {
        base = MediaItem.fromSimkl(
          m.cast<String, dynamic>(),
          fallbackType: type,
        );
      } catch (_) {
        continue;
      }
      out.add(
        MediaItem(
          title: base.title,
          simklId: base.simklId,
          year: base.year,
          endpointType: base.endpointType,
          animeType: base.animeType,
          posterPath: base.posterPath,
          rating: base.rating,
          overview: base.overview,
          genres: base.genres,
          epCount: base.epCount,
          status: base.status,
          ids: base.ids,
          fanartPath: base.fanartPath,
          network: base.network,
          studios: base.studios,
          airDate: date,
          episodeLabel: epNum == null
              ? (type == 'movies' ? 'Estreia' : null)
              : (season == null ? 'Ep. $epNum' : 'T$season E$epNum'),
          userRating: base.userRating,
        ),
      );
      if (out.length >= limit) break;
    }
    return out;
  }

  Future<HomeData?> _homeFromCache(
    DateTime now, {
    bool ignoreAge = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final at = prefs.getInt('home_cache_at');
      final raw = prefs.getString('home_cache_json');
      if (at == null || raw == null) return null;
      if (!ignoreAge &&
          now.millisecondsSinceEpoch - at >
              const Duration(hours: 6).inMilliseconds) {
        return null;
      }
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      List<MediaItem> row(String k) => ((j[k] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => MediaItem.fromCacheJson(e.cast<String, dynamic>()))
          .toList();
      return HomeData(
        trendingMovies: row('movies'),
        trendingTv: row('tv'),
        trendingAnime: row('anime'),
        calendarAnime: row('calendar'),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _homeToCache(HomeData d, DateTime now) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('home_cache_at', now.millisecondsSinceEpoch);
      await prefs.setString(
        'home_cache_json',
        jsonEncode({
          'movies': d.trendingMovies.map((e) => e.toCacheJson()).toList(),
          'tv': d.trendingTv.map((e) => e.toCacheJson()).toList(),
          'anime': d.trendingAnime.map((e) => e.toCacheJson()).toList(),
          'calendar': d.calendarAnime.map((e) => e.toCacheJson()).toList(),
        }),
      );
    } catch (_) {
      // Cache é otimização; falhar aqui não quebra a Home.
    }
  }

  /// Parse de um balde do sync (GET /sync/all-items/{tipo}/{status}):
  /// {shows|anime|movies:[{status,last_watched_at,next_to_watch,
  /// show|anime|movie:{...}}]}. Devolve (quando, item) p/ ordenar.
  static List<(DateTime, MediaItem)> parseLibraryBucket(
    dynamic data,
    String type,
  ) {
    const keys = {'tv': 'shows', 'anime': 'anime', 'movies': 'movies'};
    // Sem o balde deste tipo = vazio (resposta parcial do delta não
    // pode duplicar o balde de outro tipo aqui). O fallback de
    // primeiro valor só vale p/ formato sem nenhum balde conhecido.
    final list = data is Map
        ? (data[keys[type]] ??
              data[type] ??
              (keys.values.any(data.containsKey)
                  ? null
                  : data.values.firstOrNull))
        : data;
    final out = <(DateTime, MediaItem)>[];
    for (final e in (list is List ? list : const []).whereType<Map>()) {
      final entry = e.cast<String, dynamic>();
      final block =
          (entry['show'] ?? entry['movie'] ?? entry['anime'] ?? entry) as Map;
      final item = MediaItem.fromSimkl(
        block.cast<String, dynamic>(),
        fallbackType: type,
      );
      final addedAt = DateTime.tryParse('${entry['added_at']}');
      final lastWatched = DateTime.tryParse('${entry['last_watched_at']}');
      // Adicionado/editado mais recente manda na ordem da
      // Minha Lista: só assistido escondia o recém-adicionado.
      final when = [?addedAt, ?lastWatched].fold<DateTime>(
        DateTime.fromMillisecondsSinceEpoch(0),
        (a, b) => b.isAfter(a) ? b : a,
      );
      final next = entry['next_to_watch'];
      out.add((
        when,
        MediaItem(
          title: item.title,
          simklId: item.simklId,
          year: item.year,
          endpointType: item.endpointType,
          animeType: item.animeType,
          posterPath: item.posterPath,
          fanartPath: item.fanartPath,
          rating: item.rating,
          overview: item.overview,
          genres: item.genres,
          epCount: item.epCount ?? asInt(entry['total_episodes_count']),
          status: entry['status']?.toString() ?? item.status,
          // Estado da obra vem do bloco do título; o status
          // da entrada é o pessoal e não pode apagá-lo.
          releaseStatus: item.releaseStatus,
          firstAired: item.firstAired,
          lastWatchedAt: lastWatched,
          // Se o bloco trouxer o último episódio lançado, ele
          // alimenta a atividade do Continuar assistindo.
          lastAired: item.lastAired,
          libraryAt: when.millisecondsSinceEpoch == 0 ? null : when,
          ids: item.ids,
          network: item.network,
          studios: item.studios,
          episodeLabel: next is Map
              ? 'Próximo: T${next['season']} E${next['episode']}'
              : null,
          // Contagens da entrada (all-items): é o que separa
          // "assistindo com episódio esperando" de série/anime
          // terminado que o Simkl mantém em watching.
          watchedEpisodeCount: asInt(
            entry['watched_episodes_count'] ?? entry['watched_episode_count'],
          ),
          unairedEpisodeCount: asInt(
            entry['not_aired_episodes_count'] ??
                entry['unaired_episodes_count'],
          ),
          hasNextEpisode: entry.containsKey('next_to_watch')
              ? next is Map
              : null,
          // user_rating mora na ENTRADA do all-items (ao lado
          // de status), não dentro do bloco do título.
          userRating:
              MediaItem.parseUserRating(
                entry['user_rating'] ?? entry['userRating'],
              ) ??
              item.userRating,
        ),
      ));
    }
    return out;
  }

  // --- Biblioteca pessoal local (modelo oficial de duas fases) ---
  //
  // Fase 1 (uma vez): /sync/activities + UMA chamada
  // /sync/all-items (todos os tipos/status) viram a cópia local
  // completa, salva em disco. Fase 2 (sempre): /sync/activities
  // no máximo 1×/15 min; se nenhum balde de lista mexeu, para aí
  // (1 chamada barata); se mexeu, UMA chamada delta com
  // date_from=<all do snapshot salvo> e merge local. Remoção não
  // aparece no delta: só quando removed_from_list mexe é que vai
  // a chamada de ids (extended=simkl_ids_only) pra diff.
  // Minha Lista/histórico leem da cópia: 0 chamadas por troca de
  // status/tipo. Em erro/cota, a cópia local segura as telas.

  String get _scope => auth?.accountScope ?? 'anon';

  Future<_PersonalLibrary> _loadLibrary() async {
    final mem = _libraries[_scope];
    if (mem != null) return mem;
    final lib = _PersonalLibrary();
    // Dados pessoais em SharedPreferences: o cache em disco pode
    // estar desligado (0%) ou despejar a cópia — biblioteca não
    // é cache. Fallback lê o formato antigo do cache uma vez.
    String? raw;
    try {
      final prefs = await SharedPreferences.getInstance();
      raw = prefs.getString('personal_library|$_scope');
    } catch (_) {}
    raw ??= (await diskCache.get('personal|v1|$_scope'))?.$1;
    if (raw != null) {
      try {
        final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
        lib.snapshot = (j['snapshot'] as Map?)?.cast<String, dynamic>();
        final checked = j['checkedAt'] as num?;
        lib.checkedAt = checked == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(checked.toInt());
        lib.entries = [
          for (final e in asList(j['entries']).whereType<Map>())
            (
              DateTime.fromMillisecondsSinceEpoch(
                (e['when'] as num?)?.toInt() ?? 0,
              ),
              MediaItem.fromCacheJson(
                (e['item'] as Map).cast<String, dynamic>(),
              ),
            ),
        ];
      } catch (_) {}
    }
    _libraries[_scope] = lib;
    return lib;
  }

  Future<void> _saveLibrary(_PersonalLibrary lib) async {
    lib.entries.sort((a, b) => b.$1.compareTo(a.$1));
    _publishLibraryKeys(simklEntries: lib.entries);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'personal_library|$_scope',
        jsonEncode({
          'snapshot': lib.snapshot,
          'checkedAt': lib.checkedAt?.millisecondsSinceEpoch,
          'entries': [
            for (final e in lib.entries)
              {'when': e.$1.millisecondsSinceEpoch, 'item': e.$2.toCacheJson()},
          ],
        }),
      );
    } catch (_) {}
  }

  // --- Biblioteca local híbrida (local + Simkl, lista única) ---

  String get _profilePrefix => auth?.keyPrefix ?? '';
  bool get _loggedIn => auth?.isLoggedIn ?? false;

  Future<Map<String, LocalLibraryEntry>> _loadLocal() {
    final prefix = _profilePrefix;
    final loaded = _localLibraries[prefix];
    if (loaded != null) return Future.value(loaded);
    return _localLoads[prefix] ??= () async {
      var map = <String, LocalLibraryEntry>{};
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('${prefix}local_library_v1');
        if (raw != null) {
          for (final e in asList(jsonDecode(raw))) {
            final entry = LocalLibraryEntry.fromJson(e);
            if (entry != null) map[entry.key] = entry;
          }
        }
      } catch (_) {}
      _localLibraries[prefix] = map;
      _localLoads.remove(prefix);
      _publishLibraryKeys();
      return map;
    }();
  }

  Future<void> _saveLocal() async {
    final prefix = _profilePrefix;
    final map = _localLibraries[prefix] ?? const {};
    _publishLibraryKeys();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '${prefix}local_library_v1',
        jsonEncode([for (final e in map.values) e.toJson()]),
      );
    } catch (_) {}
  }

  /// Chaves da união (local do perfil ativo + cópia Simkl da
  /// conta ativa) pro selo na capa. Sem simklId não entra.
  void _publishLibraryKeys({List<(DateTime, MediaItem)>? simklEntries}) {
    final local =
        _localLibraries[_profilePrefix] ?? const <String, LocalLibraryEntry>{};
    final remote = simklEntries ?? _libraries[_scope]?.entries ?? const [];
    final keys = <String>{
      for (final e in local.values)
        if (e.status != null || e.watched.isNotEmpty) ...libraryKeysOf(e.item),
      for (final e in remote) ...libraryKeysOf(e.$2),
    };
    final statuses = <String, String>{
      for (final e in remote)
        if (e.$2.status != null)
          for (final k in libraryKeysOf(e.$2)) k: e.$2.status!,
      for (final e in local.values)
        if (e.status != null)
          for (final k in libraryKeysOf(e.item)) k: e.status!,
    };
    // Status antes das chaves: quem escuta as chaves (selo do
    // card) já lê o mapa novo ao redesenhar.
    libraryStatusNotifier.value = statuses;
    libraryKeysNotifier.value = keys;
  }

  /// Carrega a biblioteca local (selo na capa/minha lista sem
  /// login chamam na abertura).
  Future<void> loadLocalLibrary() async {
    await _loadLocal();
    if (_loggedIn) await _loadLibrary();
    _publishLibraryKeys();
  }

  /// Títulos na cópia completa do Simkl salva neste aparelho
  /// (personal_library) — número diferente das entradas
  /// editadas localmente; a tela de Contas mostra os dois
  /// com nomes claros (Leandro, 18/12/2026).
  Future<int> simklCopyCount() async {
    if (!_loggedIn) return 0;
    final lib = await _loadLibrary();
    return lib.entries.length;
  }

  /// (editados localmente, não pareados com a conta atual).
  Future<(int, int)> localLibraryStats() async {
    final local = await _loadLocal();
    final unpaired = _loggedIn
        ? local.values.where((e) => e.pairedScope != _scope).length
        : local.length;
    return (local.length, unpaired);
  }

  /// Registra a edição na biblioteca local (sempre, com ou sem
  /// login). É a fonte que a tela relê — nunca some por cache.
  Future<void> _recordLocal(
    MediaItem item, {
    String? status,
    bool remove = false,
    Set<String>? watchedAdd,
    Set<String>? watchedRemove,
    bool clearWatched = false,
    int? userRating,
    bool updateUserRating = false,
    bool watchedNow = false,
  }) async {
    final local = await _loadLocal();
    final existing = findLocalEntry(local, item);
    if (remove) {
      if (existing != null) local.remove(existing.key);
      await _saveLocal();
      return;
    }
    final entry =
        existing ?? LocalLibraryEntry(item: item, updatedAt: _clock());
    // Foto do estado pessoal antes: updatedAt é a última
    // ATUALIZAÇÃO REAL (ordem do Continuar/Minha Lista) e
    // só anda quando algo muda — reler o estado ao abrir o
    // Detalhe gravava carimbo novo e o título pulava pro
    // topo sem a pessoa ter mexido em nada (01/01/2027).
    final beforeStatus = entry.status;
    final beforeWatched = {...entry.watched};
    final beforeRating = entry.userRating;
    // Funde IDs das origens (TMDB+extensão+Simkl) sem perder
    // nenhum: é o que faz a mesma obra ser uma entrada só.
    entry.item = entry.item.mergedWith(item);
    local.removeWhere((k, v) => identical(v, entry));
    local[entry.key] = entry;
    if (updateUserRating) {
      // Nota dada/apagada aqui: vale na hora, com ou sem
      // login, e o item guardado reflete a nota nova.
      entry.userRating = userRating;
      entry.userRatingKnown = true;
      entry.item = item.withUserRating(userRating);
    } else if (item.userRating != null) {
      // Item veio com nota conhecida (biblioteca do Simkl):
      // aprende sem apagar nota local quando ele não traz.
      entry.userRating = item.userRating;
      entry.userRatingKnown = true;
    } else if (entry.userRatingKnown) {
      // Item sem nota não apaga a nota local conhecida.
      entry.item = item.withUserRating(entry.userRating);
    }
    if (status != null) entry.status = status;
    if (clearWatched) entry.watched = {};
    if (watchedAdd != null) entry.watched.addAll(watchedAdd);
    if (watchedRemove != null) entry.watched.removeAll(watchedRemove);
    // Episódio marcado sem status: está assistindo.
    entry.status ??= entry.watched.isNotEmpty ? 'watching' : null;
    final changed =
        existing == null ||
        watchedNow ||
        entry.status != beforeStatus ||
        entry.watched.length != beforeWatched.length ||
        !entry.watched.containsAll(beforeWatched) ||
        (updateUserRating && entry.userRating != beforeRating);
    if (changed) entry.updatedAt = _clock();
    if (watchedNow) {
      entry.lastWatchedAt = _clock();
      final eps = (watchedAdd?.isNotEmpty ?? false)
          ? watchedAdd!
          : const {'filme'};
      for (final ep in eps) {
        entry.history.removeWhere((h) => h.$1 == ep);
        entry.history.add((ep, _clock()));
      }
      entry.history.sort((a, b) => b.$2.compareTo(a.$2));
      if (entry.history.length > 200) {
        entry.history = entry.history.sublist(0, 200);
      }
    }
    if (!_loggedIn) entry.pairedScope = null;
    await _saveLocal();
  }

  /// União local+Simkl sem duplicar: Simkl entra primeiro, local
  /// por cima quando é mais novo ou ainda não pareou (edição
  /// offline/sem login vale até subir).
  Future<List<(DateTime, MediaItem)>> _unionEntries() async {
    final local = await _loadLocal();
    final merged = <String, (DateTime, MediaItem)>{};
    if (_loggedIn) {
      try {
        final lib = await _ensureLibrary();
        for (final e in lib.entries) {
          if (e.$2.simklId != null) merged[libraryKeyOf(e.$2)] = e;
        }
      } catch (_) {
        // Simkl fora do ar: a lista local segura a tela.
      }
    }
    for (final e in local.values) {
      final existingKey = merged.keys
          .where(
            (k) =>
                libraryKeysOf(merged[k]!.$2)
                    .intersection(libraryKeysOf(e.item))
                    .isNotEmpty,
          )
          .firstOrNull;
      final existing = existingKey == null ? null : merged[existingKey];
      final localWins =
          existing == null ||
          e.pairedScope != _scope ||
          e.updatedAt.isAfter(existing.$1);
      if (localWins && e.status != null) {
        if (existingKey != null) merged.remove(existingKey);
        merged[e.key] = (
          e.updatedAt,
          e.item
              .mergedWith(existing?.$2 ?? e.item)
              .mergedWith(
                MediaItem(
                  title: e.item.title,
                  endpointType: e.item.endpointType,
                  lastWatchedAt: e.lastWatchedAt,
                  libraryAt: e.updatedAt,
                ),
              )
              .withStatus(e.status),
        );
      }
      // Nota local conhecida manda sobre a cópia do Simkl
      // (que pode estar velha: rated_at não dispara delta, e
      // nota dada offline ainda nem subiu). Nota sozinha não
      // põe o título na lista — só sobrepõe se ele já está.
      final currentKey = merged.keys
          .where(
            (k) =>
                libraryKeysOf(merged[k]!.$2)
                    .intersection(libraryKeysOf(e.item))
                    .isNotEmpty,
          )
          .firstOrNull;
      final current = currentKey == null ? null : merged[currentKey];
      if (current != null && e.userRatingKnown) {
        merged[currentKey!] = (
          current.$1,
          current.$2.withUserRating(e.userRating),
        );
      }
    }
    final out = merged.values.toList()..sort((a, b) => b.$1.compareTo(a.$1));
    _publishLibraryKeys();
    return out;
  }

  /// Pareamento automático ao conectar/sincronizar (Leandro,
  /// 19/12/2026): o que falta no Simkl adiciona; o que existe
  /// nos dois, o mais novo atualiza (data local contra
  /// last_watched/added de lá) — local velho não sobrescreve
  /// nuvem nova. Devolve quantos continuam não pareados.
  Future<int> pairLocalWithSimkl() async {
    if (!_loggedIn) return (await localLibraryStats()).$2;
    final local = await _loadLocal();
    if (local.isEmpty) return 0;
    _PersonalLibrary lib;
    try {
      lib = await _ensureLibrary();
    } catch (_) {
      return local.values.where((e) => e.pairedScope != _scope).length;
    }
    final remote = <String, MediaItem>{
      for (final e in lib.entries)
        if (e.$2.simklId != null) libraryKeyOf(e.$2): e.$2,
    };
    final remoteWhen = <String, DateTime>{
      for (final e in lib.entries)
        if (e.$2.simklId != null) libraryKeyOf(e.$2): e.$1,
    };
    var queued = false;
    final alreadyPending = {
      for (final c in await _loadPending(_scope)) c.dedupeKey,
    };
    for (final e in local.values) {
      if (e.pairedScope == _scope) continue;
      // Sem ID que o Simkl reconheça: fica local (backup só
      // quando uma ponte resolver), nunca some nem finge parear.
      if (_idsPayload(e.item).isEmpty) continue;
      final there =
          remote[e.key] ??
          remote.values
              .where(
                (r) =>
                    libraryKeysOf(r)
                        .intersection(libraryKeysOf(e.item))
                        .isNotEmpty,
              )
              .firstOrNull;
      // Status já na fila (edição offline) ou já igual lá:
      // não reenvia o status — mas episódios e nota abaixo
      // ainda podem precisar subir, então nada de continue.
      final statusPending = alreadyPending.contains(
        '${_titleKey(e.item)}|status',
      );
      final statusSame = there != null && there.status == e.status;
      final remoteNewer =
          there != null && (remoteWhen[e.key]?.isAfter(e.updatedAt) ?? false);
      if (e.status != null && !statusPending && !statusSame && !remoteNewer) {
        await _enqueuePending(
          PendingSyncChange(
            dedupeKey: '${_titleKey(e.item)}|status',
            path: '/sync/add-to-list',
            body: {
              _syncKey(e.item): [
                {'ids': _idsPayload(e.item), 'to': e.status},
              ],
            },
            title: e.item.title,
            description:
                'Parear biblioteca local: '
                '${_statusLabel(e.status!)}',
            createdAt: _clock(),
          ),
        );
        queued = true;
      }
      if (e.watched.isNotEmpty && e.item.endpointType != 'movies') {
        final eps = [
          for (final k in e.watched)
            if (k.split(':').length == 2)
              (
                int.tryParse(k.split(':')[0]) ?? 1,
                int.tryParse(k.split(':')[1]) ?? 0,
              ),
        ].where((t) => t.$2 > 0).toList();
        if (eps.isNotEmpty) {
          final entry = <String, dynamic>{'ids': _idsPayload(e.item)};
          if (e.item.endpointType == 'anime') {
            entry['episodes'] = [
              for (final t in eps) {'number': t.$2},
            ];
          } else {
            final bySeason = <int, List<int>>{};
            for (final t in eps) {
              bySeason.putIfAbsent(t.$1, () => []).add(t.$2);
            }
            entry['seasons'] = [
              for (final s in bySeason.entries)
                {
                  'number': s.key,
                  'episodes': [
                    for (final n in s.value) {'number': n},
                  ],
                },
            ];
          }
          await _enqueuePending(
            PendingSyncChange(
              dedupeKey: '${_titleKey(e.item)}|episodes|add',
              path: '/sync/history',
              body: {
                _syncKey(e.item): [entry],
              },
              title: e.item.title,
              description: 'Parear episódios assistidos (local)',
              createdAt: _clock(),
            ),
          );
          queued = true;
        }
      }
      // Nota dada sem login (ou apagada) sobe no pareamento.
      // Só mexe se a nota local é conhecida e difere da que
      // está lá: nota nunca tocada não apaga a do Simkl, e
      // nota igual não gasta chamada.
      if (e.userRatingKnown &&
          !remoteNewer &&
          e.userRating != there?.userRating &&
          !alreadyPending.contains('${_titleKey(e.item)}|rating')) {
        await _enqueuePending(
          PendingSyncChange(
            dedupeKey: '${_titleKey(e.item)}|rating',
            path: e.userRating == null
                ? '/sync/ratings/remove'
                : '/sync/ratings',
            body: {
              _syncKey(e.item): [
                {
                  if (e.userRating != null) 'rating': e.userRating,
                  'ids': _idsPayload(e.item),
                },
              ],
            },
            title: e.item.title,
            description: e.userRating == null
                ? 'Parear remoção de nota (local)'
                : 'Parear nota local: ${e.userRating}',
            createdAt: _clock(),
          ),
        );
        queued = true;
      }
    }
    if (queued) await flushPending();
    // Pareado = subiu (fila vazia pra ele) ou já estava igual.
    final pendingKeys = {
      for (final c in await _loadPending(_scope))
        c.dedupeKey.split('|').take(2).join('|'),
    };
    for (final e in local.values) {
      if (e.pairedScope == _scope) continue;
      if (!pendingKeys.contains(_titleKey(e.item))) {
        e.pairedScope = _scope;
      }
    }
    await _saveLocal();
    return local.values.where((e) => e.pairedScope != _scope).length;
  }

  /// Parse da resposta inteira do all-items ({shows,movies,anime}).
  static List<(DateTime, MediaItem)> parseAllItems(dynamic data) {
    if (data is! Map) return const [];
    return [
      ...parseLibraryBucket(data, 'tv'),
      ...parseLibraryBucket(data, 'anime'),
      ...parseLibraryBucket(data, 'movies'),
    ];
  }

  /// Baldes que importam pra biblioteca (settings/custom_lists/
  /// rated_at/playback mexendo não dispara delta de lista).
  static bool _libraryMoved(
    Map<String, dynamic>? before,
    Map<String, dynamic> after,
  ) {
    if (before == null) return true;
    const domains = ['tv_shows', 'anime', 'movies'];
    const buckets = [
      'plantowatch',
      'watching',
      'completed',
      'hold',
      'dropped',
      'removed_from_list',
    ];
    for (final d in domains) {
      final b = asMap(before[d]);
      final a = asMap(after[d]);
      for (final bucket in buckets) {
        if ('${b[bucket]}' != '${a[bucket]}') return true;
      }
    }
    return false;
  }

  static bool _removalsMoved(
    Map<String, dynamic>? before,
    Map<String, dynamic> after,
  ) {
    if (before == null) return false;
    for (final d in ['tv_shows', 'anime', 'movies']) {
      if ('${asMap(before[d])['removed_from_list']}' !=
          '${asMap(after[d])['removed_from_list']}') {
        return true;
      }
    }
    return false;
  }

  /// Ids presentes na resposta simkl_ids_only, por tipo nosso.
  static Map<String, Set<int>> parseIdOnly(dynamic data) {
    final out = <String, Set<int>>{'tv': {}, 'anime': {}, 'movies': {}};
    if (data is! Map) return out;
    const keys = {'shows': 'tv', 'anime': 'anime', 'movies': 'movies'};
    for (final e in keys.entries) {
      for (final raw in asList(data[e.key]).whereType<Map>()) {
        final entry = raw.cast<String, dynamic>();
        final block = asMap(
          entry['show'] ?? entry['movie'] ?? entry['anime'] ?? entry,
        );
        final ids = asMap(block['ids'].isEmpty ? entry['ids'] : block['ids']);
        final id =
            asInt(ids['simkl'] ?? ids['simkl_id']) ??
            asInt(block['simkl_id'] ?? entry['simkl_id']);
        if (id != null) out[e.value]!.add(id);
      }
    }
    return out;
  }

  /// Garante a cópia local sincronizada (portão de activities).
  /// Chamadas simultâneas dividem a mesma sincronização.
  Future<_PersonalLibrary> _ensureLibrary({
    bool force = false,
    bool flushFirst = true,
  }) {
    final pending = _librarySyncs[_scope];
    if (pending != null) return pending;
    final future = _syncLibrary(force: force, flushFirst: flushFirst);
    _librarySyncs[_scope] = future;
    future.then(
      (_) {
        _librarySyncs.remove(_scope);
      },
      onError: (_) {
        _librarySyncs.remove(_scope);
      },
    );
    return future;
  }

  Future<_PersonalLibrary> _syncLibrary({
    bool force = false,
    bool flushFirst = true,
  }) async {
    final lib = await _loadLibrary();
    final checked = lib.checkedAt;
    if (!force && playbackActive && lib.snapshot != null) {
      return lib; // vídeo tocando: sync espera a casa liberar
    }
    if (!force &&
        _sessionSyncedScopes.contains(_scope) &&
        lib.snapshot != null &&
        checked != null &&
        _clock().difference(checked) < _activitiesGateFor) {
      return lib; // portão checado há pouco NESTA sessão: 0 chamadas
    }
    // Alteração pendente sobe ANTES de reler: o delta que volta já
    // reflete o que o usuário fez offline, sem sobrescrever o
    // estado local com o servidor velho. Se o envio falhar (cota/
    // rede), a leitura abaixo provavelmente falha igual e a cópia
    // local segura as telas. forceSync já subiu a fila: não repete.
    if (flushFirst) await flushPending();
    try {
      // Snapshot ANTES da leitura que ele ancora (regra da doc):
      // o que mudar durante a leitura entra no próximo delta.
      final activities = await _get(_uri('/sync/activities'), needsAuth: true);
      if (activities is! Map) return lib;
      final after = activities.cast<String, dynamic>();
      // Cópia salva antes das contagens de episódio (27/12/2026,
      // Continuar assistindo sem série terminada): uma releitura
      // completa traz watched/total/next_to_watch; a marca no
      // snapshot impede repetir a cada sincronização.
      final needsEpisodeCounts =
          lib.snapshot != null &&
          lib.snapshot!['_episodeCounts'] != true &&
          lib.entries.any((e) => e.$2.endpointType != 'movies');
      if (needsEpisodeCounts) lib.snapshot = null;
      if (lib.snapshot != null && !_libraryMoved(lib.snapshot, after)) {
        lib.checkedAt = _clock();
        _sessionSyncedScopes.add(_scope);
        await _saveLibrary(lib);
        return lib; // nada mexeu: parou no portão (1 chamada)
      }
      if (lib.snapshot == null) {
        // Fase 1: biblioteca inteira numa chamada só. Biblioteca
        // gigante pode estourar o teto (400): aí divide por tipo.
        dynamic data;
        try {
          data = await _get(_uri('/sync/all-items'), needsAuth: true);
        } on SimklException catch (e) {
          if (!e.message.contains('400')) rethrow;
          lib.entries = [];
          for (final t in ['shows', 'anime', 'movies']) {
            final part = await _get(
              _uri('/sync/all-items/$t'),
              needsAuth: true,
            );
            lib.entries.addAll(parseAllItems(part));
          }
          data = null;
        }
        if (data != null) lib.entries = parseAllItems(data);
      } else {
        // Fase 2: só o delta desde o snapshot salvo.
        final delta = await _get(
          _uri('/sync/all-items', {'date_from': lib._all}),
          needsAuth: true,
        );
        final changed = parseAllItems(delta);
        final changedKeys = {
          for (final e in changed) '${e.$2.endpointType}|${e.$2.simklId}',
        };
        lib.entries = [
          for (final e in lib.entries)
            if (!changedKeys.contains('${e.$2.endpointType}|${e.$2.simklId}'))
              e,
          ...changed,
        ];
        // Título que mexeu fora daqui: estado assistido salvo dele
        // pode estar velho — derruba pra reler no próximo Detalhe.
        for (final key in changedKeys) {
          _watchStateCache.removeWhere((k, _) => k.endsWith('|$key'));
        }
        if (_removalsMoved(lib.snapshot, after)) {
          final idsData = await _get(
            _uri('/sync/all-items', {'extended': 'simkl_ids_only'}),
            needsAuth: true,
          );
          final present = parseIdOnly(idsData);
          lib.entries = [
            for (final e in lib.entries)
              if (e.$2.simklId == null ||
                  (present[e.$2.endpointType]?.contains(e.$2.simklId) ?? true))
                e,
          ];
        }
      }
      // Snapshot novo só depois de tudo ter dado certo.
      lib.snapshot = {...after, '_episodeCounts': true};
      lib.checkedAt = _clock();
      _sessionSyncedScopes.add(_scope);
      await _saveLibrary(lib);
      return lib;
    } catch (_) {
      // Cota/rede: com cópia local, as telas seguem dela.
      if (lib.snapshot != null) return lib;
      rethrow;
    }
  }

  /// Minha Lista: lê da cópia local sincronizada (status × tipo
  /// filtrados aqui, sem chamada por combinação).
  Future<List<MediaItem>> library(
    String status,
    String type, {
    bool force = false,
  }) async {
    if (_loggedIn && force) {
      try {
        await _ensureLibrary(force: true);
      } catch (_) {}
    }
    final entries = await _unionEntries();
    return [
      for (final e in entries)
        if ((status == 'all' || e.$2.status == status) &&
            (type == 'all' || e.$2.endpointType == type))
          e.$2,
    ];
  }

  /// Continuar assistindo (Home): da cópia local. Só Assistindo
  /// com episódio esperando ou progresso retomável de título
  /// não concluído; Assistido e série/anime terminado/em dia
  /// ficam fora (Leandro, 26-27/12/2026 — a fileira chegou a
  /// 210 itens). Ordem por atividade mais recente: assistir/
  /// progredir ou episódio novo disponível depois disso
  /// (27/12/2026). Histórico de assistidos é outra tela
  /// ([historyEntries]).
  ///
  /// [includeRecentReleases] deixa a Home fora da economia de
  /// rede conferir o calendário pessoal da semana (CDN público,
  /// cache de 6 h, teto curto de espera) pra episódio que
  /// acabou de sair destacar já nesta abertura. Em economia,
  /// vale a data guardada da última passagem pelo Calendário/
  /// Atividade — sem baixar nada de novo.
  Future<List<MediaItem>> history({
    bool force = false,
    bool includeRecentReleases = false,
  }) async {
    if (_loggedIn && force) {
      try {
        await _ensureLibrary(force: true);
      } catch (_) {}
    }
    if (_loggedIn && includeRecentReleases) {
      final check = personalCalendar(force: force)
          .then((_) {}, onError: (_) {});
      // Calendário lento/fora não segura a Home: o que chegar
      // depois fica guardado e ordena na próxima abertura.
      await check.timeout(const Duration(seconds: 3), onTimeout: () {});
    }
    final releaseDates = await _loadContinueReleaseDates();
    final entries = await _unionEntries();
    // Progresso do player é do perfil ativo (prefixo igual ao
    // das chaves de PlaybackProgress): progresso de outro
    // perfil não põe título nesta fileira nem carimba horário.
    final prefs = await SharedPreferences.getInstance();
    final prefix = auth?.keyPrefix ?? '';
    // Progresso fundido: chaves legadas (progress_/_dur/_at)
    // + mapa JSON novo (uma escrita por save). Na mesma
    // chave, vence o carimbo mais recente — legado de antes
    // da migração não ressuscita por cima do mapa, nem o
    // contrário num downgrade.
    final progress = <String, ({int secs, int? dur, int? at})>{};
    for (final k in prefs.getKeys()) {
      if (!k.startsWith('${prefix}progress_') ||
          k.endsWith('_at') ||
          k.endsWith('_dur')) {
        continue;
      }
      final secs = prefs.getInt(k);
      if (secs == null) continue;
      progress[k] = (
        secs: secs,
        dur: prefs.getInt('${k}_dur'),
        at: prefs.getInt('${k}_at'),
      );
    }
    for (final entry in decodePlaybackProgressMap(
      prefs.getString('$prefix$playbackProgressMapSuffix'),
    ).entries) {
      final old = progress[entry.key];
      if (old == null || (entry.value.at ?? 0) >= (old.at ?? 0)) {
        progress[entry.key] = entry.value;
      }
    }
    // Episódios já marcados assistidos no aparelho: progresso
    // velho de episódio concluído não é retomável (era o que
    // ressuscitava série terminada na fileira) e a contagem
    // local separa terminado de assistindo sem depender do
    // Simkl trazer as contagens.
    final local = await _loadLocal();
    LocalLibraryEntry? localEntryOf(MediaItem item) {
      final keys = libraryKeysOf(item);
      for (final e in local.values) {
        if (libraryKeysOf(e.item).intersection(keys).isNotEmpty) {
          return e;
        }
      }
      return null;
    }

    final out = <ContinueWatchingEntry>[];
    for (final e in entries) {
      final item = e.$2;
      final localEntry = localEntryOf(item);
      final localWatched = localEntry?.watched ?? const <String>{};
      final id = item.simklId?.toString() ?? item.title;
      final marker = '${prefix}progress_${item.endpointType}_${id}_';
      var hasResumable = false;
      // Filme completo sai do Continuar mesmo em Assistindo:
      // marcado localmente ou progresso salvo no finzinho
      // (>95% da duração conhecida) é conclusão, não retomada.
      var completedPlayback =
          item.endpointType == 'movies' && localWatched.contains('filme');
      DateTime? progressAt;
      DateTime? latest = item.lastWatchedAt;
      for (final entry in progress.entries) {
        final k = entry.key;
        if (!k.startsWith(marker)) continue;
        // Episódio já assistido: posição salva é resto, não
        // retomada.
        if (localWatched.contains(k.substring(marker.length))) continue;
        final secs = entry.value.secs;
        final dur =
            entry.value.dur ??
            (item.runtime != null ? item.runtime! * 60 : null);
        if (item.endpointType == 'movies' &&
            dur != null &&
            dur > 0 &&
            secs > dur * 0.95) {
          completedPlayback = true;
        }
        if (!isResumableProgress(secs, dur)) continue;
        hasResumable = true;
        // Progresso também é assistir de verdade: carimba o
        // horário salvo junto da posição pra ordem da fileira.
        final ms = entry.value.at;
        if (ms != null) {
          final at = DateTime.fromMillisecondsSinceEpoch(ms);
          if (progressAt == null || at.isAfter(progressAt)) {
            progressAt = at;
          }
          if (latest == null || at.isAfter(latest)) latest = at;
        }
      }
      if (!belongsInContinueWatching(
        item,
        hasResumableProgress: hasResumable,
        // Especiais (temporada 0) fora da contagem: total de
        // episódios é dos regulares.
        localWatchedCount: localWatched
            .where((k) => !k.startsWith('0:'))
            .length,
        completedPlayback: completedPlayback,
      )) {
        continue;
      }
      // Histórico local também é assistir de verdade, mesmo
      // quando a cópia do Simkl venceu a união sem carimbo.
      DateTime? localHistoryAt = localEntry?.lastWatchedAt;
      for (final h in localEntry?.history ?? const <(String, DateTime)>[]) {
        if (localHistoryAt == null || h.$2.isAfter(localHistoryAt)) {
          localHistoryAt = h.$2;
        }
      }
      if (localHistoryAt != null &&
          (latest == null || localHistoryAt.isAfter(latest))) {
        latest = localHistoryAt;
      }
      final shown = latest == item.lastWatchedAt
          ? item
          : item.mergedWith(
              MediaItem(
                title: item.title,
                endpointType: item.endpointType,
                lastWatchedAt: latest,
              ),
            );
      out.add((
        item: shown,
        activityAt: continueWatchingActivityAt(
          shown,
          progressAt: progressAt,
          localHistoryAt: localHistoryAt,
          latestReleaseAt: releaseDates[continueReleaseKey(item)],
          now: _clock(),
        ),
      ));
    }
    // Última atualização real primeiro: assistir/progredir,
    // entrar/editar na biblioteca ou episódio novo lançado
    // esperando — o carimbo mais recente de cada título.
    out.sort(compareContinueWatchingActivity);
    return [for (final e in out) e.item];
  }

  /// Registros da Atividade (Leandro, 23/12/2026): episódios/
  /// filmes em ordem recente, local primeiro; remoto entra
  /// pelo last_watched_at quando não há registro local. O
  /// registro não distingue assistir de só marcar — a tela
  /// mostra o que mudou e quando, sem afirmar como.
  Future<List<WatchHistoryEntry>> historyEntries() async {
    final local = await _loadLocal();
    final out = <WatchHistoryEntry>[];
    final seenTitles = <String>{};
    for (final e in local.values) {
      for (final h in e.history) {
        out.add(WatchHistoryEntry(item: e.item, episodeKey: h.$1, at: h.$2));
        seenTitles.add(e.key);
      }
    }
    final entries = await _unionEntries();
    for (final e in entries) {
      final at = e.$2.lastWatchedAt;
      if (at == null || seenTitles.contains(libraryKeyOf(e.$2))) continue;
      out.add(WatchHistoryEntry(item: e.$2, episodeKey: '', at: at));
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out.take(500).toList();
  }

  /// Apaga um registro do histórico local (não desmarca
  /// assistido nem apaga nos serviços — sem inventar sync).
  Future<void> removeHistoryEntry(WatchHistoryEntry entry) async {
    final local = await _loadLocal();
    final found = findLocalEntry(local, entry.item);
    if (found == null) return;
    found.history.removeWhere(
      (h) => h.$1 == entry.episodeKey && h.$2 == entry.at,
    );
    if (found.history.isEmpty) found.lastWatchedAt = null;
    await _saveLocal();
  }

  Future<void> clearHistory() async {
    final local = await _loadLocal();
    for (final e in local.values) {
      e.history = [];
      e.lastWatchedAt = null;
    }
    await _saveLocal();
  }

  /// Minha Lista da Home (carrossel fixo, segundo do topo):
  /// união local+Simkl inteira, mais recentes primeiro — mesma
  /// fonte da aba Minha Lista, sem filtro de status e sem
  /// chamada extra (lê da cópia local; [force] só sincroniza
  /// quando logado, igual ao histórico).
  Future<List<MediaItem>> homeLibrary({bool force = false}) async {
    if (_loggedIn && force) {
      try {
        await _ensureLibrary(force: true);
      } catch (_) {}
    }
    final entries = await _unionEntries();
    return [for (final e in entries) e.$2];
  }

  /// Escrita própria refletida na cópia local na hora: abrir Minha
  /// Lista depois de marcar não repaga activities+delta por uma
  /// mudança que o próprio app fez. O snapshot NÃO avança (o que
  /// mudar fora daqui continua entrando no próximo delta).
  Future<void> _applyLocalWrite(
    MediaItem item, {
    String? status,
    bool remove = false,
    int? userRating,
    bool updateUserRating = false,
  }) async {
    final lib = await _loadLibrary();
    if (lib.snapshot == null) return; // sem cópia ainda: nada a manter
    final previous = lib.entries
        .where(
          (e) =>
              e.$2.endpointType == item.endpointType &&
              e.$2.simklId != null &&
              e.$2.simklId == item.simklId,
        )
        .firstOrNull
        ?.$2;
    lib.entries = [
      for (final e in lib.entries)
        if (!(e.$2.endpointType == item.endpointType &&
            e.$2.simklId != null &&
            e.$2.simklId == item.simklId))
          e,
    ];
    // Nota sozinha não cria entrada na cópia da biblioteca:
    // dar nota não põe o título na Minha Lista. Se ele já
    // estava lá, a nota nova reflete na hora.
    final ratingOnly =
        updateUserRating &&
        status == null &&
        item.status == null &&
        previous == null;
    if (!remove && !ratingOnly && item.simklId != null) {
      final existing = status ?? item.status ?? previous?.status;
      lib.entries.add((
        _clock(),
        MediaItem(
          title: item.title,
          simklId: item.simklId,
          year: item.year,
          endpointType: item.endpointType,
          animeType: item.animeType,
          posterPath: item.posterPath,
          fanartPath: item.fanartPath,
          rating: item.rating,
          genres: item.genres,
          epCount: item.epCount,
          status: existing,
          ids: item.ids,
          network: item.network,
          studios: item.studios,
          episodeLabel: item.episodeLabel,
          userRating: updateUserRating
              ? userRating
              : (item.userRating ?? previous?.userRating),
        ),
      ));
    }
    lib.checkedAt = _clock();
    await _saveLibrary(lib);
  }

  // --- Detalhe: episódios + estado do usuário + escrita ---

  Map<String, dynamic> _idsPayload(MediaItem item) => {
    if (item.simklId != null) 'simkl': item.simklId,
    for (final e in item.ids.entries)
      if (e.key != 'slug' && e.key != 'simkl_id' && e.key != 'simkl')
        e.key: e.value,
  };

  String _syncKey(MediaItem item) => switch (item.endpointType) {
    'anime' => 'anime',
    'tv' => 'shows',
    _ => 'movies',
  };

  static List<EpisodeItem> _parseEpisodes(dynamic data) {
    if (data is! List) return const [];
    final eps = data
        .whereType<Map>()
        .map((e) => EpisodeItem.fromSimkl(e.cast<String, dynamic>()))
        .where((e) => e.number > 0)
        .toList();
    eps.sort((a, b) {
      final sa = a.isSpecial ? 999 : (a.season ?? 1);
      final sb = b.isSpecial ? 999 : (b.season ?? 1);
      return sa != sb ? sa.compareTo(sb) : a.number.compareTo(b.number);
    });
    return eps;
  }

  /// Lista de episódios (séries/anime). Pública mesmo no V2
  /// (catálogo por ID, sem token — não gasta a cota do usuário).
  /// Cache em disco: fresco (< 24 h) dispensa a rede; se o Simkl
  /// limitar/cair, o salvo (qualquer idade) segura a tela.
  Future<List<EpisodeItem>> episodes(MediaItem item) async {
    if (item.simklId == null || item.endpointType == 'movies') return const [];
    final key = 'episodes|${item.endpointType}|${item.simklId}';
    final mem = _episodesCache[key];
    if (mem != null &&
        _clock().difference(mem.$1) < const Duration(hours: 24)) {
      return mem.$2;
    }
    List<EpisodeItem>? cached = mem?.$2;
    final disk = await diskCache.get(key);
    if (disk != null) {
      try {
        cached = _parseEpisodes(jsonDecode(disk.$1));
        _episodesCache[key] = (disk.$2, cached);
        if (_clock().difference(disk.$2) < const Duration(hours: 24)) {
          return cached;
        }
      } catch (_) {}
    }
    final path = item.endpointType == 'anime'
        ? '/anime/episodes/${item.simklId}'
        : '/tv/episodes/${item.simklId}';
    try {
      final data = await _get(_uri(path));
      final eps = _parseEpisodes(data);
      _episodesCache[key] = (_clock(), eps);
      if (eps.isNotEmpty) {
        await diskCache.put(key, jsonEncode(data), storedAt: _clock());
      }
      return eps;
    } on SimklException {
      if (cached != null && cached.isNotEmpty) return cached;
      rethrow;
    }
  }

  String _watchKey(MediaItem item) => 'watch|$_scope|${libraryKeyOf(item)}';

  Future<void> _saveWatchState(
    String key,
    WatchState state, {
    DateTime? at,
  }) async {
    _watchStateCache[key] = (at ?? _clock(), state);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'watch_state|$key|${(at ?? _clock()).millisecondsSinceEpoch}',
        jsonEncode({
          'list': state.list,
          'watched': state.watchedEpisodes.toList(),
          'userRating': state.userRating,
        }),
      );
    } catch (_) {}
  }

  /// Estado na lista + episódios assistidos (exige login, gasta
  /// cota): cache memória+disco fresco por 24 h, atualizado na
  /// hora nas escritas próprias. Filme nem chama: o status sai da
  /// cópia local da biblioteca quando ela já existe.
  Future<WatchState> watchState(MediaItem item) async {
    // Mescla ADITIVA local+Simkl (Leandro, 25/12/2026): o que
    // foi marcado em outro aparelho entra, e o que já está
    // aqui nunca diminui nem some porque o remoto veio menor
    // ou vazio. Vence o maior progresso: união dos episódios
    // assistidos e status do lado que assistiu mais.
    LocalLibraryEntry? localEntry;
    {
      final local = await _loadLocal();
      localEntry = findLocalEntry(local, item);
    }
    final localWatched = {...?localEntry?.watched};
    final localStatus = localEntry?.status;
    int statusRank(String? s) => switch (s) {
      'completed' => 4,
      'watching' => 3,
      'hold' => 2,
      'plantowatch' => 1,
      _ => 0,
    };
    WatchState mergedWith(WatchState remote) {
      final watched = {...localWatched, ...remote.watchedEpisodes};
      final String? list;
      if (remote.watchedEpisodes.length > localWatched.length) {
        list = remote.list ?? localStatus;
      } else if (localWatched.length > remote.watchedEpisodes.length) {
        list = localStatus ?? remote.list;
      } else {
        list = statusRank(remote.list) >= statusRank(localStatus)
            ? (remote.list ?? localStatus)
            : localStatus;
      }
      return WatchState(
        list: list,
        watchedEpisodes: watched,
        userRating: remote.userRating,
      );
    }

    WatchState localOnly() => WatchState(
      list: localStatus,
      watchedEpisodes: localWatched,
      userRating: localEntry?.userRatingKnown ?? false
          ? localEntry!.userRating
          : item.userRating,
    );
    // Nota local conhecida (dada/apagada aqui, talvez ainda
    // pendente de subir) vence cache e resposta velha.
    final ratingKnown = localEntry?.userRatingKnown ?? false;
    WatchState withKnownRating(WatchState state) => WatchState(
      list: state.list,
      watchedEpisodes: state.watchedEpisodes,
      userRating: ratingKnown
          ? localEntry!.userRating
          : (state.userRating ?? item.userRating),
    );
    // Sem ponte Simkl e sem entrada local: estado vazio, sem
    // rede — a edição nasce local via _afterWrite.
    if (!_loggedIn || (item.simklId == null && _idsPayload(item).isEmpty)) {
      return localOnly();
    }
    // Abertura do app confere o Simkl uma vez: se o título
    // mexeu em outro aparelho, o delta derruba o estado salvo
    // dele e a leitura abaixo busca o progresso novo.
    try {
      await _ensureLibrary();
    } catch (_) {}
    final key = _watchKey(item);
    final hit = _watchStateCache[key];
    if (hit != null && _clock().difference(hit.$1) < _watchStateFreshFor) {
      return withKnownRating(mergedWith(hit.$2));
    }
    WatchState? stale = hit?.$2;
    final disk = await diskCache.get(key);
    if (disk != null) {
      try {
        final j = (jsonDecode(disk.$1) as Map).cast<String, dynamic>();
        stale = WatchState(
          list: j['list']?.toString(),
          watchedEpisodes: asList(j['watched']).map((e) => '$e').toSet(),
          userRating: MediaItem.parseUserRating(j['userRating']),
        );
        _watchStateCache[key] = (disk.$2, stale);
        if (_clock().difference(disk.$2) < _watchStateFreshFor) {
          return withKnownRating(mergedWith(stale));
        }
      } catch (_) {}
    }
    if (item.endpointType == 'movies') {
      final lib = await _loadLibrary();
      if (lib.snapshot != null) {
        final entry = lib.entries
            .where(
              (e) =>
                  e.$2.endpointType == 'movies' && e.$2.simklId == item.simklId,
            )
            .firstOrNull;
        final remoteRating = entry?.$2.userRating;
        final state = withKnownRating(
          mergedWith(
            WatchState(list: entry?.$2.status, userRating: remoteRating),
          ),
        );
        await _saveWatchState(key, state);
        if (state.list != null || remoteRating != null) {
          await _recordLocal(
            ratingKnown || remoteRating == null
                ? item
                : item.withUserRating(remoteRating),
            status: state.list,
          );
          final local = await _loadLocal();
          findLocalEntry(local, item)?.pairedScope = _scope;
          await _saveLocal();
        }
        return state;
      }
    }
    try {
      final res = await _send(
        (h) => _client.post(
          _uri('/sync/watched', {'extended': 'episodes,specials'}),
          headers: {...h, 'Content-Type': 'application/json'},
          body: jsonEncode([
            {'ids': _idsPayload(item)},
          ]),
        ),
        needsAuth: true,
      );
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is! List || data.isEmpty || data.first is! Map) {
        final empty = withKnownRating(mergedWith(const WatchState()));
        await _saveWatchState(key, empty);
        return empty;
      }
      final entry = (data.first as Map).cast<String, dynamic>();
      final watched = <String>{};
      for (final s
          in ((entry['seasons'] as List?) ?? const []).whereType<Map>()) {
        final season = (s['number'] as num?)?.toInt() ?? 1;
        for (final e
            in ((s['episodes'] as List?) ?? const []).whereType<Map>()) {
          if (e['watched'] == true) watched.add('$season:${e['number']}');
        }
      }
      final remoteRating = MediaItem.parseUserRating(
        entry['user_rating'] ?? entry['userRating'],
      );
      final state = withKnownRating(
        mergedWith(
          WatchState(
            list: entry['list']?.toString(),
            watchedEpisodes: watched,
            userRating: remoteRating,
          ),
        ),
      );
      await _saveWatchState(key, state);
      if (state.list != null || watched.isNotEmpty || remoteRating != null) {
        await _recordLocal(
          ratingKnown || remoteRating == null
              ? item
              : item.withUserRating(remoteRating),
          status: state.list,
          watchedAdd: watched,
        );
        final local = await _loadLocal();
        findLocalEntry(local, item)?.pairedScope = _scope;
        await _saveLocal();
      }
      return state;
    } catch (_) {
      if (stale != null) return withKnownRating(mergedWith(stale));
      rethrow;
    }
  }

  /// Depois de escrever no Simkl, reflete na cópia local e no
  /// estado salvo do título — nenhuma releitura é necessária.
  Future<void> _afterWrite(
    MediaItem item, {
    String? status,
    bool remove = false,
    Set<String>? watchedAdd,
    Set<String>? watchedRemove,
    bool clearWatched = false,
    int? userRating,
    bool updateUserRating = false,
  }) async {
    await _recordLocal(
      item,
      status: status,
      remove: remove,
      watchedAdd: watchedAdd,
      watchedRemove: watchedRemove,
      clearWatched: clearWatched,
      userRating: userRating,
      updateUserRating: updateUserRating,
      watchedNow: (watchedAdd?.isNotEmpty ?? false) || status == 'completed',
    );
    await _applyLocalWrite(
      item,
      status: status,
      remove: remove,
      userRating: userRating,
      updateUserRating: updateUserRating,
    );
    final key = _watchKey(item);
    final current = _watchStateCache[key]?.$2;
    // Sem estado salvo ainda, episódio marcado (inclusive offline,
    // na fila) precisa nascer no estado local — senão a tela não
    // mostra a edição até a próxima leitura do Simkl.
    if (current == null &&
        !remove &&
        status == null &&
        watchedAdd == null &&
        watchedRemove == null &&
        !updateUserRating) {
      return;
    }
    final watched =
        clearWatched
              ? <String>{}
              : {...?current?.watchedEpisodes, ...?watchedAdd}
          ..removeAll(watchedRemove ?? const {});
    await _saveWatchState(
      key,
      WatchState(
        list: remove ? null : (status ?? current?.list),
        watchedEpisodes: watched,
        // Remover da biblioteca limpa a nota no Simkl também.
        userRating: remove
            ? null
            : updateUserRating
            ? userRating
            : (current?.userRating ?? item.userRating),
      ),
      // Estado nascido de edição local sem leitura prévia é
      // parcial: nasce vencido pra próxima abertura reler do
      // Simkl (e o vencido segura a tela se ele estiver fora).
      at: current == null && !remove && status == null
          ? _clock().subtract(_watchStateFreshFor)
          : null,
    );
  }

  // --- Fila de alterações pendentes ---

  String _pendingKeyFor(String scope) => 'simkl_pending|$scope';

  /// Carrega a fila persistida da conta ativa (Contas → Simkl e
  /// qualquer escrita/envio chamam antes). Escopo capturado no
  /// início e carga dividida por escopo: trocar de perfil no
  /// meio não mistura filas nem lê fila ainda carregando.
  Future<List<PendingSyncChange>> pendingChanges() => _loadPending(_scope);

  Future<List<PendingSyncChange>> _loadPending(String scope) {
    final loaded = _pendingQueues[scope];
    if (loaded != null) {
      pendingNotifier.value = List.unmodifiable(loaded);
      return Future.value(loaded);
    }
    return _pendingLoads[scope] ??= () async {
      var queue = <PendingSyncChange>[];
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_pendingKeyFor(scope));
        if (raw != null) {
          queue = [
            for (final e in asList(jsonDecode(raw)))
              ?PendingSyncChange.fromJson(e),
          ];
        }
      } catch (_) {}
      _pendingQueues[scope] = queue;
      _pendingLoads.remove(scope);
      if (_scope == scope) {
        pendingNotifier.value = List.unmodifiable(queue);
      }
      return queue;
    }();
  }

  Future<void> _savePending(String scope) async {
    final queue = _pendingQueues[scope] ?? const <PendingSyncChange>[];
    if (_scope == scope) {
      pendingNotifier.value = List.unmodifiable(queue);
    }
    // Snapshot já: a fila pode mudar durante o await.
    final raw = queue.isEmpty
        ? null
        : jsonEncode([for (final c in queue) c.toJson()]);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (raw == null) {
        await prefs.remove(_pendingKeyFor(scope));
      } else {
        await prefs.setString(_pendingKeyFor(scope), raw);
      }
    } catch (_) {}
  }

  Future<void> _enqueuePending(PendingSyncChange change) async {
    final scope = _scope;
    await _loadPending(scope);
    final queue = _pendingQueues[scope]!;
    // Mesma alteração de novo (trocar estado duas vezes, marcar e
    // desmarcar o mesmo episódio): só a última intenção importa.
    // Remover o título substitui qualquer pendência dele.
    final titleKey = change.dedupeKey.split('|').take(2).join('|');
    queue.removeWhere(
      (c) =>
          c.dedupeKey == change.dedupeKey ||
          (change.dedupeKey.endsWith('|remove') &&
              c.dedupeKey.startsWith('$titleKey|')),
    );
    queue.add(change);
    await _savePending(scope);
  }

  /// Tenta subir tudo que está na fila, na ordem. Cota/rede/sessão
  /// PAUSA (não martela um Simkl fora do ar); título que o Simkl
  /// ainda não reconhece fica guardado e é pulado, sem travar o
  /// resto nem descartar a edição. Devolve quantas subiram.
  Future<int> flushPending() {
    final scope = _scope;
    final running = _pendingFlushes[scope];
    if (running != null) return running;
    final future = _flushPending(scope);
    _pendingFlushes[scope] = future;
    future.then(
      (_) {
        _pendingFlushes.remove(scope);
      },
      onError: (_) {
        _pendingFlushes.remove(scope);
      },
    );
    return future;
  }

  Future<int> _flushPending(String scope) async {
    var sent = 0;
    await _loadPending(scope);
    final queue = _pendingQueues[scope]!;
    var i = 0;
    while (i < queue.length) {
      final change = queue[i];
      try {
        await _postSync(change.path, change.body);
      } on SimklException catch (e) {
        queue[i] = change.retried(e.message);
        await _savePending(scope);
        if (e.permanent && !e.session) {
          // not_found/recusa permanente: guarda pra parear depois
          // e segue — um título sem par não trava os outros.
          i++;
          continue;
        }
        // Cota/rede/sessão expirada: pausa e mantém tudo.
        break;
      } catch (e) {
        queue[i] = change.retried('Sem conexão com o Simkl agora.');
        await _savePending(scope);
        break;
      }
      queue.removeAt(i);
      sent++;
      await _savePending(scope);
    }
    return sent;
  }

  /// Forçar sincronização (Contas → Simkl): sobe o que falta e
  /// relê a biblioteca ignorando o portão de 15 min. O flush é
  /// um só: a releitura não tenta subir a fila de novo na
  /// sequência (se pausou por erro, repetir já já não ajuda).
  Future<int> forceSync() async {
    final sent = await flushPending();
    await _ensureLibrary(force: true, flushFirst: false);
    await pairLocalWithSimkl();
    return sent;
  }

  /// Escrita do usuário: o Local JÁ gravou (quem chama roda
  /// [_afterWrite] antes); aqui tenta subir na hora e qualquer
  /// falha — cota, rede, sessão ou título que o Simkl ainda não
  /// reconhece — guarda na fila e segue sem lançar. Um destino
  /// falhando nunca barra o Local nem os outros destinos.
  Future<void> _writeSync(
    String path,
    Map<String, dynamic> body, {
    required String dedupeKey,
    required String title,
    required String description,
  }) async {
    // Sem login: só biblioteca local; pareia ao conectar.
    if (!_loggedIn) return;
    // Sem ID reconhecível pelo Simkl: edição é só local por
    // enquanto (backup quando a ponte resolver), sem POST
    // condenado a not_found nem fila fantasma.
    final blocks = body.values.whereType<List>().expand((l) => l);
    if (blocks.every(
      (e) => e is! Map || (e['ids'] as Map?)?.isEmpty != false,
    )) {
      return;
    }
    try {
      await _postSync(path, body);
    } on SimklException catch (e) {
      await _enqueuePending(
        PendingSyncChange(
          dedupeKey: dedupeKey,
          path: path,
          body: body,
          title: title,
          description: description,
          createdAt: _clock(),
          lastError: e.message,
        ),
      );
    } catch (_) {
      await _enqueuePending(
        PendingSyncChange(
          dedupeKey: dedupeKey,
          path: path,
          body: body,
          title: title,
          description: description,
          createdAt: _clock(),
          lastError: 'Sem conexão com o Simkl agora.',
        ),
      );
    }
  }

  static String _statusLabel(String status) => switch (status) {
    'plantowatch' => 'Quero assistir',
    'watching' => 'Assistindo',
    'completed' => 'Assistido',
    'hold' => 'Em pausa',
    'dropped' => 'Abandonado',
    _ => status,
  };

  String _titleKey(MediaItem item) => libraryKeyOf(item);

  Future<void> _postSync(String path, Map<String, dynamic> body) async {
    final res = await _send(
      (h) => _client.post(
        _uri(path),
        headers: {...h, 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
      needsAuth: true,
    );
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (data is Map) {
      final nf = data['not_found'];
      if (nf is Map && nf.values.any((v) => v is List && v.isNotEmpty)) {
        throw SimklException(
          'O Simkl não reconheceu este título.',
          permanent: true,
          unpairedTitle: true,
        );
      }
    }
  }

  /// Regra do status automático (Leandro, 17/12/2026): marcar
  /// episódio assistido move "Quero assistir" e "Não
  /// adicionado" pra "Assistindo". "Em pausa"/"Abandonado"/
  /// "Assistido" são escolha explícita da pessoa — NÃO
  /// atropela (o Simkl não documenta automação disso; quem
  /// pausou e marca um episódio continua em pausa até mudar
  /// na mão). [known] falso = status não conhecido neste
  /// aparelho: não mexe, pra não ressuscitar pausa alheia.
  static bool shouldAutoMoveToWatching(
    String? current, {
    required bool known,
  }) => known && (current == null || current == 'plantowatch');

  /// Status de lista conhecido SEM rede: cache do Detalhe,
  /// biblioteca local ou cópia do Simkl. (conhecido, status).
  Future<(bool, String?)> _knownListStatus(MediaItem item) async {
    final cached = _watchStateCache[_watchKey(item)]?.$2;
    if (cached != null) return (true, cached.list);
    final local = await _loadLocal();
    final entry = findLocalEntry(local, item);
    if (entry != null) return (true, entry.status);
    final lib = _libraries[_scope];
    if (lib != null) {
      for (final e in lib.entries) {
        if (e.$2.endpointType == item.endpointType &&
            e.$2.simklId == item.simklId) {
          return (true, e.$2.status);
        }
      }
      // Cópia da biblioteca existe e o título não está nela:
      // não adicionado, conhecido.
      if (lib.snapshot != null) return (true, null);
    }
    return (false, null);
  }

  /// Depois de marcar episódio: aplica a regra automática.
  /// Devolve true se moveu pra Assistindo (a tela atualiza).
  Future<bool> _autoMoveToWatching(
    MediaItem item,
    (bool, String?) before, {
    bool syncToSimkl = true,
  }) async {
    // [before] é o status ANTES da escrita do episódio: depois
    // dela a biblioteca local já nasce "watching" sozinha e a
    // transição pro Simkl se perderia.
    if (!shouldAutoMoveToWatching(before.$2, known: before.$1)) return false;
    await setListStatus(item, 'watching', syncToSimkl: syncToSimkl);
    return true;
  }

  /// Marca/desmarca um episódio (POST /sync/history[/remove]).
  /// [syncToSimkl] falso = só local: anime com AniList
  /// conectada rastreia lá, não nos dois.
  /// Anime vai em numeração corrida, sem temporada (modelo AniDB).
  /// Devolve true se o status automático moveu pra Assistindo.
  Future<bool> setEpisodeWatched(
    MediaItem item,
    EpisodeItem ep,
    bool watched, {
    bool syncToSimkl = true,
  }) async {
    final before = watched ? await _knownListStatus(item) : (false, null);
    final entry = <String, dynamic>{
      'ids': _idsPayload(item),
      if (item.endpointType == 'anime')
        'episodes': [
          {'number': ep.number},
        ]
      else
        'seasons': [
          {
            'number': ep.season ?? 1,
            'episodes': [
              {'number': ep.number},
            ],
          },
        ],
    };
    // Local primeiro, sempre: nuvem que falha não barra a edição.
    await _afterWrite(
      item,
      watchedAdd: watched ? {ep.key} : null,
      watchedRemove: watched ? null : {ep.key},
    );
    if (syncToSimkl) {
      await _writeSync(
        watched ? '/sync/history' : '/sync/history/remove',
        {
          _syncKey(item): [entry],
        },
        dedupeKey: '${_titleKey(item)}|episode|${ep.key}',
        title: item.title,
        description:
            '${watched ? 'Marcar' : 'Desmarcar'} episódio ${ep.number}'
            '${ep.season != null && item.endpointType != 'anime' ? ' da temporada ${ep.season}' : ''}',
      );
    }
    return watched
        ? _autoMoveToWatching(item, before, syncToSimkl: syncToSimkl)
        : false;
  }

  /// Marca/desmarca vários episódios de uma vez (caixa de
  /// "quantos já assisti" do Detalhe). Agrupa por temporada.
  Future<bool> setEpisodesWatched(
    MediaItem item,
    List<EpisodeItem> eps,
    bool watched, {
    bool syncToSimkl = true,
  }) async {
    if (eps.isEmpty) return false;
    final before = watched ? await _knownListStatus(item) : (false, null);
    final entry = <String, dynamic>{'ids': _idsPayload(item)};
    if (item.endpointType == 'anime') {
      entry['episodes'] = [
        for (final e in eps) {'number': e.number},
      ];
    } else {
      final bySeason = <int, List<int>>{};
      for (final e in eps) {
        bySeason.putIfAbsent(e.season ?? 1, () => []).add(e.number);
      }
      entry['seasons'] = [
        for (final s in bySeason.entries)
          {
            'number': s.key,
            'episodes': [
              for (final n in s.value) {'number': n},
            ],
          },
      ];
    }
    final keys = {for (final e in eps) e.key};
    await _afterWrite(
      item,
      watchedAdd: watched ? keys : null,
      watchedRemove: watched ? null : keys,
    );
    if (syncToSimkl) {
      await _writeSync(
        watched ? '/sync/history' : '/sync/history/remove',
        {
          _syncKey(item): [entry],
        },
        dedupeKey: '${_titleKey(item)}|episodes|${watched ? 'add' : 'remove'}',
        title: item.title,
        description:
            '${watched ? 'Marcar' : 'Desmarcar'} ${eps.length} episódio(s)',
      );
    }
    return watched
        ? _autoMoveToWatching(item, before, syncToSimkl: syncToSimkl)
        : false;
  }

  /// Filme: marca assistido / desmarca.
  Future<void> setMovieWatched(MediaItem item, bool watched) async {
    await _afterWrite(
      item,
      status: watched ? 'completed' : null,
      remove: !watched,
    );
    await _writeSync(
      watched ? '/sync/history' : '/sync/history/remove',
      {
        'movies': [
          {'ids': _idsPayload(item)},
        ],
      },
      dedupeKey: '${_titleKey(item)}|movie',
      title: item.title,
      description: watched ? 'Marcar como assistido' : 'Desmarcar assistido',
    );
  }

  /// Manda o título p/ um status da lista (POST /sync/add-to-list):
  /// plantowatch | watching | completed | hold | dropped.
  Future<void> setListStatus(
    MediaItem item,
    String status, {
    bool syncToSimkl = true,
  }) async {
    await _afterWrite(item, status: status);
    if (syncToSimkl) {
      await _writeSync(
        '/sync/add-to-list',
        {
          _syncKey(item): [
            {'ids': _idsPayload(item), 'to': status},
          ],
        },
        dedupeKey: '${_titleKey(item)}|status',
        title: item.title,
        description: 'Mudar estado para ${_statusLabel(status)}',
      );
    }
  }

  /// Remove o título da lista e do histórico (opção "Não adicionado"):
  /// POST /sync/history/remove sem temporadas/episódios é o caminho
  /// canônico da doc — sai da biblioteca inteira (e limpa a nota).
  Future<void> removeFromLibrary(
    MediaItem item, {
    bool syncToSimkl = true,
  }) async {
    await _afterWrite(item, remove: true, clearWatched: true);
    if (syncToSimkl) {
      await _writeSync(
        '/sync/history/remove',
        {
          _syncKey(item): [
            {'ids': _idsPayload(item)},
          ],
        },
        dedupeKey: '${_titleKey(item)}|remove',
        title: item.title,
        description: 'Remover da lista e do histórico',
      );
    }
  }

  /// Nota do usuário conhecida SEM rede, do que já está no
  /// aparelho: biblioteca local (manda, inclusive nota
  /// apagada), o próprio item, estado salvo do Detalhe e a
  /// cópia da biblioteca do Simkl já carregada. Null = sem
  /// nota conhecida (não é chamada disfarçada).
  int? knownUserRating(MediaItem item) {
    {
      final entry = findLocalEntry(
        _localLibraries[_profilePrefix] ?? const <String, LocalLibraryEntry>{},
        item,
      );
      if (entry != null && entry.userRatingKnown) return entry.userRating;
    }
    if (item.userRating != null) return item.userRating;
    final cached = _watchStateCache[_watchKey(item)]?.$2;
    if (cached?.userRating != null) return cached!.userRating;
    final lib = _libraries[_scope];
    if (lib != null && item.simklId != null) {
      for (final e in lib.entries) {
        if (e.$2.endpointType == item.endpointType &&
            e.$2.simklId == item.simklId) {
          return e.$2.userRating;
        }
      }
    }
    return null;
  }

  /// Nota do usuário p/ a tela ler sem rede extra: carrega a
  /// biblioteca local do aparelho (disco, não Simkl) e
  /// devolve a nota conhecida — ver [knownUserRating].
  Future<int?> userRatingOf(MediaItem item) async {
    await _loadLocal();
    return knownUserRating(item);
  }

  /// Dá/troca/apaga a nota do usuário (1–10; null apaga):
  /// POST /sync/ratings, apagar é /sync/ratings/remove.
  /// Vale local na hora (biblioteca do aparelho, mesmo sem
  /// login — pareia ao conectar); logado e Simkl fora, entra
  /// na fila de pendentes como qualquer edição. Fora de
  /// 1–10 lança [ArgumentError] sem tocar em nada.
  Future<void> setUserRating(
    MediaItem item,
    int? rating, {
    bool syncToSimkl = true,
  }) async {
    if (rating != null && (rating < 1 || rating > 10)) {
      throw ArgumentError.value(rating, 'rating', 'nota é de 1 a 10');
    }
    await _afterWrite(item, userRating: rating, updateUserRating: true);
    if (syncToSimkl) {
      await _writeSync(
        rating == null ? '/sync/ratings/remove' : '/sync/ratings',
        {
          _syncKey(item): [
            {'rating': ?rating, 'ids': _idsPayload(item)},
          ],
        },
        dedupeKey: '${_titleKey(item)}|rating',
        title: item.title,
        description: rating == null ? 'Remover nota' : 'Dar nota $rating',
      );
    }
    // Detalhe já em cache reflete a nota nova sem reler.
    final detailKey = 'detail-v2|${item.endpointType}|${item.simklId}';
    final cachedDetail = _detailCache[detailKey];
    if (cachedDetail != null) {
      _detailCache[detailKey] = (
        cachedDetail.$1,
        cachedDetail.$2.withUserRating(rating),
      );
    }
  }

  // --- Posição de reprodução no Simkl (backup entre aparelhos) ---
  // O Simkl guarda PORCENTAGEM (0-100, até 2 casas), não segundos:
  // /scrobble/pause salva, GET /sync/playback devolve. Retenção
  // grátis: 7 dias. A posição exata em segundos é a local
  // (PlaybackProgress); esta é o backup quando não há local.
  // Uma chamada por ação do usuário (pausar/fechar), nunca timer;
  // trava de 20 s do servidor respeitada aqui também.
  static List<dynamic>? _playbackCache;
  static DateTime? _playbackCacheAt;
  static final _lastScrobbleAt = <String, DateTime>{};

  Map<String, dynamic> _scrobbleBody(
    MediaItem item,
    EpisodeItem? episode,
    double progress,
  ) {
    final block = {
      'title': item.title,
      if (item.year != null) 'year': item.year,
      'ids': _idsPayload(item),
    };
    return {
      if (item.endpointType == 'movies')
        'movie': block
      else if (item.endpointType == 'anime')
        'anime': block
      else
        'show': block,
      if (episode != null)
        'episode': {
          if (item.endpointType != 'anime') 'season': episode.season ?? 1,
          'number': episode.number,
        },
      'progress': double.parse(progress.toStringAsFixed(2)),
    };
  }

  /// Salva a posição no Simkl (pausar/fechar o player). Best
  /// effort: erro/cota não interrompe nada, a local já guardou.
  Future<void> savePlaybackPosition(
    MediaItem item,
    EpisodeItem? episode,
    Duration position,
    Duration duration,
  ) async {
    if (!_loggedIn || item.simklId == null || item.isLive) return;
    if (duration <= Duration.zero || position < const Duration(seconds: 30)) {
      return;
    }
    final percent = position.inMilliseconds / duration.inMilliseconds * 100;
    if (percent >= 95) return; // fim: assistido cuida, sem playback
    final key = '${libraryKeyOf(item)}|${episode?.key ?? 'filme'}';
    final last = _lastScrobbleAt[key];
    if (last != null && _clock().difference(last).inSeconds < 20) return;
    _lastScrobbleAt[key] = _clock();
    try {
      await _postSync('/scrobble/pause', _scrobbleBody(item, episode, percent));
      _playbackCache = null; // próxima leitura vê a posição nova
    } catch (_) {}
  }

  /// Porcentagem salva no Simkl pra este título/episódio (null =
  /// nenhuma). Lista inteira cacheada 15 min: abrir vários
  /// títulos não repaga a chamada.
  Future<double?> playbackPercent(MediaItem item, EpisodeItem? episode) async {
    if (!_loggedIn || item.simklId == null) return null;
    if (_playbackCache == null ||
        _playbackCacheAt == null ||
        _clock().difference(_playbackCacheAt!) > const Duration(minutes: 15)) {
      try {
        final data = await _get(_uri('/sync/playback'), needsAuth: true);
        _playbackCache = data is List ? data : const [];
        _playbackCacheAt = _clock();
      } catch (_) {
        return null;
      }
    }
    for (final raw in _playbackCache!.whereType<Map>()) {
      final entry = raw.cast<String, dynamic>();
      final block = asMap(entry['movie'] ?? entry['show'] ?? entry['anime']);
      final ids = asMap(block['ids']);
      final id = asInt(ids['simkl'] ?? ids['simkl_id'] ?? block['simkl_id']);
      if (id != item.simklId) continue;
      if (episode != null) {
        final ep = asMap(entry['episode']);
        final number = asInt(ep['number'] ?? ep['episode']);
        final season = asInt(ep['season']);
        if (number != episode.number) continue;
        if (item.endpointType != 'anime' &&
            season != null &&
            season != (episode.season ?? 1)) {
          continue;
        }
      }
      final progress = entry['progress'];
      if (progress is num && progress > 0 && progress < 95) {
        return progress.toDouble();
      }
    }
    return null;
  }

  /// Descobrir completo: navegação filtrada e paginada
  /// (GET /movies|tv|anime/genres/...). 60 por página, até 20 páginas
  /// (1.200 títulos) — o ano inteiro cabe sem cortar. Nota mínima é
  /// filtro local porque esse endpoint não filtra por nota.
  /// Fresco por 6 h; em erro, o salvo (até 7 dias) segura a tela
  /// com aviso. A nota mínima NÃO entra na chave: ela é filtro
  /// local aplicado na volta — trocar a nota não repaga a página.
  Future<DiscoverResult> discover(DiscoverFilters f, {int page = 1}) async {
    final key = '${f.path}|$page';
    DiscoverResult rated(DiscoverResult r) => f.minRating == null
        ? r
        : DiscoverResult(
            items: r.items
                .where((e) => (e.rating ?? 0) >= f.minRating!)
                .toList(),
            page: r.page,
            totalItems: r.totalItems,
            pageCount: r.pageCount,
            warning: r.warning,
            rawHasMore: r.rawHasMore,
          );
    var hit = _discoverCache[key];
    if (hit != null && _clock().difference(hit.$1) < _discoverFreshFor) {
      return rated(hit.$2);
    }
    final disk = await diskCache.get('discover|$key');
    if (disk != null) {
      try {
        final j = (jsonDecode(disk.$1) as Map).cast<String, dynamic>();
        final result = DiscoverResult(
          items: (j['items'] as List)
              .whereType<Map>()
              .map((e) => MediaItem.fromCacheJson(e.cast<String, dynamic>()))
              .toList(),
          page: (j['page'] as num?)?.toInt() ?? page,
          totalItems: (j['totalItems'] as num?)?.toInt(),
          pageCount: (j['pageCount'] as num?)?.toInt(),
          rawHasMore: j['hasMore'] as bool?,
        );
        hit = (disk.$2, result);
        _discoverCache[key] = hit;
        if (_clock().difference(disk.$2) < _discoverFreshFor) {
          return rated(result);
        }
      } catch (_) {}
    }
    try {
      final res = await _getResponse(
        _uri(f.path, {'page': '$page', 'limit': '60'}),
        needsAuth: true,
      );
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      final fallback = f.type == 'movie' ? 'movies' : f.type;
      final items = (data is List ? data : const [])
          .whereType<Map>()
          .map(
            (e) => MediaItem.fromSimkl(
              e.cast<String, dynamic>(),
              fallbackType: fallback,
            ),
          )
          .toList();
      int? headerInt(String name) => int.tryParse(res.headers[name] ?? '');
      final result = DiscoverResult(
        items: items,
        page: headerInt('x-pagination-page') ?? page,
        totalItems: headerInt('x-pagination-item-count'),
        pageCount: headerInt('x-pagination-page-count'),
        rawHasMore: items.length >= 60,
      );
      _discoverCache[key] = (_clock(), result);
      await diskCache.put(
        'discover|$key',
        jsonEncode({
          'items': result.items.map((e) => e.toCacheJson()).toList(),
          'page': result.page,
          'totalItems': result.totalItems,
          'pageCount': result.pageCount,
          'hasMore': result.rawHasMore,
        }),
        storedAt: _clock(),
      );
      return rated(result);
    } catch (_) {
      if (hit != null && _clock().difference(hit.$1) < _staleFor) {
        final r = hit.$2;
        return rated(
          DiscoverResult(
            items: r.items,
            page: r.page,
            totalItems: r.totalItems,
            pageCount: r.pageCount,
            warning: _staleWarning,
            rawHasMore: r.rawHasMore,
          ),
        );
      }
      rethrow;
    }
  }

  /// Descobrir: sorteio filtrado do Simkl (POST /search/random).
  Future<List<MediaItem>> random({
    String? type,
    int? yearFrom,
    int? yearTo,
    String? genre,
    int limit = 24,
  }) async {
    final res = await _send(
      (h) => _client.post(
        _uri('/search/random'),
        headers: {...h, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'limit': limit,
          'type': ?type,
          'year_from': ?yearFrom,
          'year_to': ?yearTo,
          'genre': ?genre,
        }),
      ),
      needsAuth: true,
    );
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    final list = data is List ? data : (data is Map ? [data] : const []);
    var items = list
        .whereType<Map>()
        .map(
          (e) => MediaItem.fromSimkl(
            e.cast<String, dynamic>(),
            fallbackType: type == 'movie' ? 'movies' : type,
          ),
        )
        .where((e) => e.simklId != null)
        .toList();
    // O sorteio pode vir magro (só ID); completa com o detalhe em cache.
    items = await Future.wait(
      items.map((e) async {
        if (e.posterPath != null && e.title != 'Sem título') return e;
        try {
          return await detail(e) ?? e;
        } catch (_) {
          return e;
        }
      }),
    );
    return items;
  }
}

/// Dados de exemplo, usados só enquanto não há login no Simkl.
const sampleItems = <MediaItem>[
  MediaItem(
    title: 'Exemplo: Filme da Taverna',
    year: 2024,
    rating: 8.1,
    isSample: true,
    overview: 'Item de exemplo. Entre com sua conta do Simkl em Configurações para ver o catálogo de verdade.',
  ),
  MediaItem(
    title: 'Exemplo: Série do Pote',
    year: 2023,
    endpointType: 'tv',
    rating: 7.8,
    epCount: 24,
    isSample: true,
    overview: 'Item de exemplo.',
  ),
  MediaItem(
    title: 'Exemplo: Anime da Caneca',
    year: 2025,
    endpointType: 'anime',
    animeType: 'tv',
    rating: 8.6,
    epCount: 12,
    isSample: true,
    overview: 'Item de exemplo.',
  ),
  MediaItem(
    title: 'Exemplo: Aventura no Balcão',
    year: 2022,
    rating: 7.4,
    isSample: true,
  ),
  MediaItem(
    title: 'Exemplo: Mistério da Adega',
    year: 2021,
    endpointType: 'tv',
    rating: 8.9,
    epCount: 8,
    isSample: true,
  ),
  MediaItem(
    title: 'Exemplo: OVA do Caldeirão',
    year: 2020,
    endpointType: 'anime',
    animeType: 'ova',
    rating: 7.9,
    epCount: 4,
    isSample: true,
  ),
  MediaItem(
    title: 'Exemplo: Comédia da Mesa',
    year: 2024,
    rating: 7.1,
    isSample: true,
  ),
  MediaItem(
    title: 'Exemplo: Drama da Lareira',
    year: 2019,
    endpointType: 'tv',
    rating: 9.0,
    epCount: 40,
    isSample: true,
  ),
];
