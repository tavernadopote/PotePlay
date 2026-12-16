import 'dart:convert';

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

  /// Idade mínima aproximada da classificação, quando reconhecível.
  int? get certificationAge {
    final c = certification?.toUpperCase().trim();
    if (c == null || c.isEmpty) return null;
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
      'R': 16,
      'TV-MA': 18,
      'NC-17': 18,
      '18': 18,
      '16': 16,
      '14': 14,
      '12': 12,
      '10': 10,
    };
    if (map.containsKey(c)) return map[c];
    return int.tryParse(c.replaceAll(RegExp(r'[^0-9]'), ''));
  }

  /// Gêneros adultos óbvios (hentai/ecchi/erótico) p/ filtro de perfil.
  bool get looksAdult => genres.any((g) {
    final x = g.toLowerCase();
    return x.contains('hentai') ||
        x.contains('ecchi') ||
        x.contains('erotic') ||
        x.contains('adult');
  });

  /// Backdrop do banner, pequeno (960px) por leveza.
  String? get fanartUrl =>
      externalFanartUrl ??
      (fanartPath == null
          ? null
          : 'https://wsrv.nl/?url=simkl.in/fanart/${fanartPath}_medium.webp&w=960&q=75');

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
  String? get posterUrl =>
      externalPosterUrl ??
      (posterPath == null
          ? null
          : 'https://wsrv.nl/?url=simkl.in/posters/${posterPath}_m.webp&w=240&q=80');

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
      epCount: asInt(j['ep_count']) ?? asInt(j['total_episodes']),
      status: j['status']?.toString(),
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
    ratings: ratings,
    runtime: runtime,
    country: country,
    originalLanguage: originalLanguage,
    rank: rank,
    droprate: droprate,
    enTitle: enTitle,
    relationType: relationType ?? this.relationType,
    usersPercent: usersPercent ?? this.usersPercent,
    usersCount: usersCount ?? this.usersCount,
  );

  MediaItem mergedWith(MediaItem other) => MediaItem(
    title: other.title,
    simklId: simklId ?? other.simklId,
    year: year ?? other.year,
    endpointType: endpointType,
    animeType: animeType ?? other.animeType,
    posterPath: posterPath ?? other.posterPath,
    rating: rating ?? other.rating,
    overview: other.overview ?? overview,
    genres: other.genres.isNotEmpty ? other.genres : genres,
    epCount: epCount ?? other.epCount,
    status: status ?? other.status,
    isSample: isSample,
    // União: detalhe costuma trazer mais IDs; nenhum dos dois perde.
    ids: {...ids, ...other.ids},
    fanartPath: fanartPath ?? other.fanartPath,
    network: other.network ?? network,
    studios: other.studios.isNotEmpty ? other.studios : studios,
    director: other.director ?? director,
    certification: other.certification ?? certification,
    airDate: airDate ?? other.airDate,
    episodeLabel: episodeLabel ?? other.episodeLabel,
    externalPosterUrl: externalPosterUrl ?? other.externalPosterUrl,
    externalFanartUrl: externalFanartUrl ?? other.externalFanartUrl,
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
    altTitles: other.altTitles.isNotEmpty ? other.altTitles : altTitles,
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
    usersPercent: usersPercent ?? other.usersPercent,
    usersCount: usersCount ?? other.usersCount,
  );

  /// Forma enxuta para cache local da Home (sem sinopse pesada).
  Map<String, dynamic> toCacheJson() => {
    'title': title,
    'simklId': simklId,
    'year': year,
    'endpointType': endpointType,
    'animeType': animeType,
    'posterPath': posterPath,
    'rating': rating,
    'genres': genres,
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
  };

  factory MediaItem.fromCacheJson(Map<String, dynamic> j) => MediaItem(
    title: j['title']?.toString() ?? 'Sem título',
    simklId: (j['simklId'] as num?)?.toInt(),
    year: (j['year'] as num?)?.toInt(),
    endpointType: j['endpointType']?.toString() ?? 'movies',
    animeType: j['animeType']?.toString(),
    posterPath: j['posterPath']?.toString(),
    rating: (j['rating'] as num?)?.toDouble(),
    genres: asList(j['genres']).map((e) => '$e').toList(),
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
    airDate: DateTime.tryParse(j['airDate']?.toString() ?? ''),
    episodeLabel: j['episodeLabel']?.toString(),
  );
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

/// Estado do usuário num título (POST /sync/watched, exige login).
class WatchState {
  const WatchState({this.list, this.watchedEpisodes = const {}});
  final String? list; // watching|plantowatch|completed|hold|dropped
  final Set<String> watchedEpisodes; // chaves "temporada:numero"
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
    this.year, // null = qualquer
    this.country = 'all', // filme/série; anime não tem país na API
    this.animeType = 'all', // all|tv|movies|ovas|onas|specials|music
    this.tvType = 'all', // all|series|mini-series|specials
    this.sort = 'popular-this-month',
    this.minRating, // filtro local: a API de navegação não filtra nota
  });
  final String type;
  final String genre;
  final int? year;
  final String country;
  final String animeType;
  final String tvType;
  final String sort;
  final double? minRating;

  bool get isDefault =>
      genre == 'all' &&
      year == null &&
      country == 'all' &&
      animeType == 'all' &&
      tvType == 'all' &&
      sort == 'popular-this-month' &&
      minRating == null;

  DiscoverFilters copyWith({
    String? type,
    String? genre,
    int? year,
    bool clearYear = false,
    String? country,
    String? animeType,
    String? tvType,
    String? sort,
    double? minRating,
    bool clearRating = false,
  }) => DiscoverFilters(
    type: type ?? this.type,
    genre: genre ?? this.genre,
    year: clearYear ? null : (year ?? this.year),
    country: country ?? this.country,
    animeType: animeType ?? this.animeType,
    tvType: tvType ?? this.tvType,
    sort: sort ?? this.sort,
    minRating: clearRating ? null : (minRating ?? this.minRating),
  );

  /// Caminho do endpoint de navegação (segmentos obrigatórios, `all`
  /// é o coringa). Ex.: anime 2026 por data =
  /// /anime/genres/all/all/all/2026/release-date
  String get path {
    final y = year?.toString() ?? 'all';
    return switch (type) {
      'tv' => '/tv/genres/$genre/$tvType/$country/all/$y/$sort',
      'anime' => '/anime/genres/$genre/$animeType/all/$y/$sort',
      _ => '/movies/genres/$genre/movies/$country/$y/$sort',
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
  });
  final List<MediaItem> items;
  final int page;
  final int? totalItems;
  final int? pageCount;

  /// Aviso amigável quando o resultado veio do cache porque o
  /// Simkl limitou as consultas (429).
  final String? warning;
  bool get hasMore =>
      pageCount != null ? page < pageCount! : items.length >= 60;
}

class SimklException implements Exception {
  SimklException(this.message);
  final String message;
  @override
  String toString() => message;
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

/// Cliente da API do Simkl (AUTH V2): busca/descobrir exigem login
/// (Bearer); detalhe por ID é público, mas manda o token se houver.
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

  // Cache em memória de busca/descobrir (catálogo, não pessoal):
  // repetir a mesma consulta em minutos não volta ao Simkl — é a
  // principal defesa contra o 429 ao trocar filtro/aba. Se mesmo
  // assim limitar, o cache velho (até 6 h) segura a tela.
  static final _searchCache = <String, (DateTime, List<MediaItem>)>{};
  static final _discoverCache = <String, (DateTime, DiscoverResult)>{};
  static const _freshFor = Duration(minutes: 15);
  static const _staleFor = Duration(hours: 6);

  /// Aviso quando a busca serviu cache por causa do 429.
  static String? lastSearchWarning;

  // Biblioteca/histórico/estado: as chamadas que gastam a cota
  // diária (500/dia no free). Cache curto + invalida em escrita.
  static final _libraryCache = <String, (DateTime, List<MediaItem>)>{};
  static final _episodesCache = <String, (DateTime, List<EpisodeItem>)>{};
  static final _detailCache = <String, (DateTime, MediaItem)>{};
  static final _watchStateCache = <String, (DateTime, WatchState)>{};
  static const _personalFreshFor = Duration(minutes: 5);

  /// Quanto resta da cota diária (header do Simkl), p/ diagnóstico.
  static int? rateLimitRemaining;
  static int? rateLimitLimit;

  static void _invalidatePersonal() {
    _libraryCache.clear();
    _watchStateCache.clear();
  }

  static void clearCachesForTest() {
    _searchCache.clear();
    _discoverCache.clear();
    _libraryCache.clear();
    _episodesCache.clear();
    _detailCache.clear();
    _watchStateCache.clear();
    rateLimitRemaining = null;
    rateLimitLimit = null;
    _inflightGet.clear();
    _lastStart = null;
    _cooldownUntil = null;
    lastSearchWarning = null;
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
          'app-version': '0.1.0',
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
    await _pace(needsAuth: needsAuth);
    var headers = await _headers(needsAuth: needsAuth);
    var refreshed = false;
    for (var attempt = 0; ; attempt++) {
      final res = await send(headers).timeout(const Duration(seconds: 20));
      rateLimitRemaining =
          int.tryParse(res.headers['x-ratelimit-remaining'] ?? '') ??
          rateLimitRemaining;
      rateLimitLimit =
          int.tryParse(res.headers['x-ratelimit-limit'] ?? '') ??
          rateLimitLimit;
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
        );
      }
      if (res.statusCode == 412) {
        throw SimklException('O Simkl recusou a identificação do aplicativo.');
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
  /// Resultado repetido em 5 min vem do cache; num 429, cache de
  /// até 6 h segura a tela (aviso em [lastSearchWarning]).
  Future<List<MediaItem>> search(
    String type,
    String query, {
    int page = 1,
  }) async {
    final key = '$type|${query.trim().toLowerCase()}|$page';
    var hit = _searchCache[key];
    if (hit != null && _clock().difference(hit.$1) < _freshFor) {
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
        if (_clock().difference(disk.$2) < _freshFor) {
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
    } on SimklRateLimitException {
      if (hit != null && _clock().difference(hit.$1) < _staleFor) {
        lastSearchWarning = _staleWarning;
        return hit.$2;
      }
      rethrow;
    }
  }

  /// Resolve um título pelo id TMDB (/search/id) — ponte da
  /// filmografia do TMDB de volta pro catálogo Simkl.
  Future<MediaItem?> byTmdbId(String tmdbId) async {
    try {
      final data = await _get(_uri('/search/id', {'tmdb': tmdbId}));
      final list = data is List ? data : (data is Map ? [data] : const []);
      for (final e in list.whereType<Map>()) {
        final item = MediaItem.fromSimkl(e.cast<String, dynamic>());
        if (item.simklId != null) return item;
      }
    } catch (_) {}
    return null;
  }

  /// Detalhe completo (sinopse, gêneros...) pelo ID do Simkl.
  /// Isento da cota diária, mas cacheado 24 h (memória+disco):
  /// reabrir o mesmo título não volta à rede.
  Future<MediaItem?> detail(MediaItem item) async {
    if (item.simklId == null) return null;
    final key = 'detail|${item.endpointType}|${item.simklId}';
    final mem = _detailCache[key];
    if (mem != null &&
        _clock().difference(mem.$1) < const Duration(hours: 24)) {
      return item.mergedWith(mem.$2);
    }
    final disk = await diskCache.get(key);
    if (disk != null && _clock().difference(disk.$2) < const Duration(hours: 24)) {
      try {
        final cached = MediaItem.fromCacheJson(
          (jsonDecode(disk.$1) as Map).cast<String, dynamic>(),
        );
        _detailCache[key] = (disk.$2, cached);
        return item.mergedWith(cached);
      } catch (_) {}
    }
    final path = switch (item.endpointType) {
      'tv' => '/tv/${item.simklId}',
      'anime' => '/anime/${item.simklId}',
      _ => '/movies/${item.simklId}',
    };
    final data = await _get(_uri(path));
    if (data is! Map) return null;
    final full = MediaItem.fromSimkl(
      data.cast<String, dynamic>(),
      fallbackType: item.endpointType,
    );
    _detailCache[key] = (_clock(), full);
    await diskCache.put(key, jsonEncode(full.toCacheJson()), storedAt: _clock());
    return item.mergedWith(full);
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
      'app-version': '0.1.0',
    },
  );

  Future<dynamic> _getCdn(String path) async {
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
      return jsonDecode(utf8.decode(res.bodyBytes));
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
          trendRaw = await _getCdn('/discover/trending/today_100.json');
        } catch (e) {
          firstError ??= e;
        }
      }(),
      () async {
        try {
          calendarRaw = await _getCdn('/calendar/v2/anime.json');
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
        () => _parseList(trend['movies'], 'movies', 20),
      ),
      trendingTv: safeParse(() => _parseList(trend['tv'], 'tv', 20)),
      trendingAnime: safeParse(() => _parseList(trend['anime'], 'anime', 20)),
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
  Future<List<MediaItem>> calendarWeek() async {
    final data = await _getCdn('/calendar/v2/anime.json');
    return parseCalendarWeek(data, DateTime.now());
  }

  /// Parse testável do calendário da semana: sem dedupe (o mesmo anime
  /// pode sair mais de uma vez na semana), janela [hoje, hoje+7d).
  /// Mês inteiro do mesmo arquivo do CDN (carregado só ao abrir o
  /// modo mês; nada de arquivo maior).
  /// Semana atual domingo→sábado (mesmo arquivo do CDN).
  Future<List<MediaItem>> calendarCurrentWeek() async {
    final data = await _getCdn('/calendar/v2/anime.json');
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

  Future<List<MediaItem>> calendarMonth() async {
    final data = await _getCdn('/calendar/v2/anime.json');
    return parseCalendarMonth(data, DateTime.now());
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
    int limit = 20,
    Duration window = const Duration(days: 7),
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
      if (date == null || date.isAfter(end)) continue;
      // Home: a partir de agora. Semana: [now] já é o início de hoje,
      // então episódios de mais cedo hoje também entram.
      if (date.isBefore(now)) continue;
      final id = '${e['simkl_id']}';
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
              ? null
              : (season == null ? 'Ep. $epNum' : 'T$season E$epNum'),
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
    final list = data is Map
        ? (data[keys[type]] ?? data[type] ?? data.values.firstOrNull)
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
      final when =
          DateTime.tryParse('${entry['last_watched_at']}') ??
          DateTime.tryParse('${entry['added_at']}') ??
          DateTime.fromMillisecondsSinceEpoch(0);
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
          epCount: item.epCount,
          status: entry['status']?.toString() ?? item.status,
          ids: item.ids,
          network: item.network,
          studios: item.studios,
          episodeLabel: next is Map
              ? 'Próximo: T${next['season']} E${next['episode']}'
              : null,
        ),
      ));
    }
    return out;
  }

  /// Minha Lista: um status (plantowatch|watching|completed|hold|
  /// dropped) de um tipo (movies|tv|anime) ou de todos ('all', 3
  /// chamadas em paralelo). Exige login. Ordena por atividade recente.
  Future<List<MediaItem>> library(String status, String type) async {
    final key = 'library|$status|$type';
    final hit = _libraryCache[key];
    if (hit != null && _clock().difference(hit.$1) < _personalFreshFor) {
      return hit.$2;
    }
    final types = type == 'all' ? const ['movies', 'tv', 'anime'] : [type];
    final buckets = await Future.wait([
      for (final t in types)
        _get(_uri('/sync/all-items/$t/$status'), needsAuth: true),
    ]);
    final parsed = <(DateTime, MediaItem)>[
      for (var i = 0; i < types.length; i++)
        ...parseLibraryBucket(buckets[i], types[i]),
    ];
    parsed.sort((a, b) => b.$1.compareTo(a.$1));
    final items = parsed.map((e) => e.$2).toList();
    _libraryCache[key] = (_clock(), items);
    return items;
  }

  /// Últimos assistidos / assistindo do usuário (exige login).
  /// 3 chamadas que gastam cota: cache de 5 min (invalida em escrita).
  Future<List<MediaItem>> history() async {
    final hit = _libraryCache['history'];
    if (hit != null && _clock().difference(hit.$1) < _personalFreshFor) {
      return hit.$2;
    }
    final buckets = await Future.wait([
      _get(_uri('/sync/all-items/tv/watching'), needsAuth: true),
      _get(_uri('/sync/all-items/anime/watching'), needsAuth: true),
      _get(_uri('/sync/all-items/movies/completed'), needsAuth: true),
    ]);
    const types = ['tv', 'anime', 'movies'];
    final parsed = <(DateTime, MediaItem)>[
      for (var i = 0; i < types.length; i++)
        ...parseLibraryBucket(buckets[i], types[i]),
    ];
    parsed.sort((a, b) => b.$1.compareTo(a.$1));
    final items = parsed.take(20).map((e) => e.$2).toList();
    _libraryCache['history'] = (_clock(), items);
    return items;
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
  /// Cache em disco: fresco (< 6 h) dispensa a rede; se o Simkl
  /// limitar/cair, o salvo segura a tela em vez do erro.
  Future<List<EpisodeItem>> episodes(MediaItem item) async {
    if (item.simklId == null || item.endpointType == 'movies') return const [];
    final key = 'episodes|${item.endpointType}|${item.simklId}';
    final mem = _episodesCache[key];
    if (mem != null && _clock().difference(mem.$1) < _staleFor) return mem.$2;
    List<EpisodeItem>? cached = mem?.$2;
    final disk = await diskCache.get(key);
    if (disk != null) {
      try {
        cached = _parseEpisodes(jsonDecode(disk.$1));
        _episodesCache[key] = (disk.$2, cached);
        if (_clock().difference(disk.$2) < _staleFor) return cached;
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

  /// Estado na lista + episódios assistidos (exige login, gasta
  /// cota): cache de 5 min por título, invalida em qualquer escrita.
  Future<WatchState> watchState(MediaItem item) async {
    final key = '${item.endpointType}|${item.simklId}';
    final hit = _watchStateCache[key];
    if (hit != null && _clock().difference(hit.$1) < _personalFreshFor) {
      return hit.$2;
    }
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
      const empty = WatchState();
      _watchStateCache[key] = (_clock(), empty);
      return empty;
    }
    final entry = (data.first as Map).cast<String, dynamic>();
    final watched = <String>{};
    for (final s
        in ((entry['seasons'] as List?) ?? const []).whereType<Map>()) {
      final season = (s['number'] as num?)?.toInt() ?? 1;
      for (final e in ((s['episodes'] as List?) ?? const []).whereType<Map>()) {
        if (e['watched'] == true) watched.add('$season:${e['number']}');
      }
    }
    final state = WatchState(
      list: entry['list']?.toString(),
      watchedEpisodes: watched,
    );
    _watchStateCache[key] = (_clock(), state);
    return state;
  }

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
        throw SimklException('O Simkl não reconheceu este título.');
      }
    }
    _invalidatePersonal();
  }

  /// Marca/desmarca um episódio (POST /sync/history[/remove]).
  /// Anime vai em numeração corrida, sem temporada (modelo AniDB).
  Future<void> setEpisodeWatched(MediaItem item, EpisodeItem ep, bool watched) {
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
    return _postSync(watched ? '/sync/history' : '/sync/history/remove', {
      _syncKey(item): [entry],
    });
  }

  /// Marca/desmarca vários episódios de uma vez (caixa de
  /// "quantos já assisti" do Detalhe). Agrupa por temporada.
  Future<void> setEpisodesWatched(
    MediaItem item,
    List<EpisodeItem> eps,
    bool watched,
  ) async {
    if (eps.isEmpty) return;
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
    await _postSync(watched ? '/sync/history' : '/sync/history/remove', {
      _syncKey(item): [entry],
    });
  }

  /// Filme: marca assistido / desmarca.
  Future<void> setMovieWatched(MediaItem item, bool watched) =>
      _postSync(watched ? '/sync/history' : '/sync/history/remove', {
        'movies': [
          {'ids': _idsPayload(item)},
        ],
      });

  /// Manda o título p/ um status da lista (POST /sync/add-to-list):
  /// plantowatch | watching | completed | hold | dropped.
  Future<void> setListStatus(MediaItem item, String status) =>
      _postSync('/sync/add-to-list', {
        _syncKey(item): [
          {'ids': _idsPayload(item), 'to': status},
        ],
      });

  /// Remove o título da lista e do histórico (opção "Não adicionado"):
  /// POST /sync/history/remove sem temporadas/episódios é o caminho
  /// canônico da doc — sai da biblioteca inteira (e limpa a nota).
  Future<void> removeFromLibrary(MediaItem item) =>
      _postSync('/sync/history/remove', {
        _syncKey(item): [
          {'ids': _idsPayload(item)},
        ],
      });

  /// Descobrir completo: navegação filtrada e paginada
  /// (GET /movies|tv|anime/genres/...). 60 por página, até 20 páginas
  /// (1.200 títulos) — o ano inteiro cabe sem cortar. Nota mínima é
  /// filtro local porque esse endpoint não filtra por nota.
  /// Mesma consulta em 5 min vem do cache; num 429, cache de até
  /// 6 h segura a tela com aviso no resultado.
  Future<DiscoverResult> discover(DiscoverFilters f, {int page = 1}) async {
    final key = '${f.path}|$page|${f.minRating}';
    var hit = _discoverCache[key];
    if (hit != null && _clock().difference(hit.$1) < _freshFor) {
      return hit.$2;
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
        );
        hit = (disk.$2, result);
        _discoverCache[key] = hit;
        if (_clock().difference(disk.$2) < _freshFor) return result;
      } catch (_) {}
    }
    try {
      final res = await _getResponse(
        _uri(f.path, {'page': '$page', 'limit': '60'}),
        needsAuth: true,
      );
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      final fallback = f.type == 'movie' ? 'movies' : f.type;
      var items = (data is List ? data : const [])
          .whereType<Map>()
          .map(
            (e) => MediaItem.fromSimkl(
              e.cast<String, dynamic>(),
              fallbackType: fallback,
            ),
          )
          .toList();
      if (f.minRating != null) {
        items = items.where((e) => (e.rating ?? 0) >= f.minRating!).toList();
      }
      int? headerInt(String name) => int.tryParse(res.headers[name] ?? '');
      final result = DiscoverResult(
        items: items,
        page: headerInt('x-pagination-page') ?? page,
        totalItems: headerInt('x-pagination-item-count'),
        pageCount: headerInt('x-pagination-page-count'),
      );
      _discoverCache[key] = (_clock(), result);
      await diskCache.put(
        'discover|$key',
        jsonEncode({
          'items': result.items.map((e) => e.toCacheJson()).toList(),
          'page': result.page,
          'totalItems': result.totalItems,
          'pageCount': result.pageCount,
        }),
        storedAt: _clock(),
      );
      return result;
    } on SimklRateLimitException {
      if (hit != null && _clock().difference(hit.$1) < _staleFor) {
        final r = hit.$2;
        return DiscoverResult(
          items: r.items,
          page: r.page,
          totalItems: r.totalItems,
          pageCount: r.pageCount,
          warning: _staleWarning,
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
