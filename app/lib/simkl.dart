import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'auth.dart';

/// client_id público do PotePlay no Simkl (doc oficial: seguro embutir;
/// sozinho ele não abre nada — busca exige login do usuário no AUTH V2).
/// Pode ser trocado em Configurações.
const defaultClientId =
    '73af03f31353f43554764d4fd92553114dfcc9f4a604a7a143e547c356ce0e13';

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
    final ids = (j['ids'] as Map?)?.cast<String, dynamic>() ?? const {};
    final ratings = (j['ratings'] as Map?)?.cast<String, dynamic>() ?? const {};
    double? rating;
    for (final key in ['simkl', 'imdb', 'mal']) {
      final r = (ratings[key] as Map?)?.cast<String, dynamic>();
      final v = r?['rating'];
      if (v is num) {
        rating = v.toDouble();
        break;
      }
    }
    return MediaItem(
      title: (j['title'] ?? j['en_title'] ?? 'Sem título').toString(),
      simklId:
          ((ids['simkl_id'] ?? ids['simkl']) as num?)?.toInt() ??
          (j['simkl_id'] as num?)?.toInt(),
      year:
          (j['year'] as num?)?.toInt() ??
          DateTime.tryParse(j['release_date']?.toString() ?? '')?.year,
      endpointType: (j['endpoint_type'] ?? fallbackType ?? 'movies').toString(),
      animeType: (j['anime_type'] ?? j['type'])?.toString(),
      posterPath: j['poster']?.toString(),
      fanartPath: j['fanart']?.toString(),
      network: j['network']?.toString(),
      studios: ((j['studios'] as List?) ?? const [])
          .map((e) => e is Map ? '${e['name'] ?? ''}' : '$e')
          .where((n) => n.isNotEmpty)
          .toList(),
      director: j['director']?.toString(),
      certification: (j['certification'] ?? j['age_rating'])?.toString(),
      rating: rating,
      overview: j['overview']?.toString(),
      genres: ((j['genres'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      epCount:
          (j['ep_count'] as num?)?.toInt() ??
          (j['total_episodes'] as num?)?.toInt(),
      status: j['status']?.toString(),
      ids: {
        for (final e in ids.entries)
          if (e.value != null && e.value.toString().isNotEmpty)
            e.key: e.value.toString(),
        if (ids['simkl_id'] == null && j['simkl_id'] != null)
          'simkl_id': j['simkl_id'].toString(),
      },
    );
  }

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
    genres: ((j['genres'] as List?) ?? const []).map((e) => '$e').toList(),
    epCount: (j['epCount'] as num?)?.toInt(),
    status: j['status']?.toString(),
    ids: ((j['ids'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
    fanartPath: j['fanartPath']?.toString(),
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
      runtime: (j['runtime'] as num?)?.toInt(),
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
  });
  final List<MediaItem> items;
  final int page;
  final int? totalItems;
  final int? pageCount;
  bool get hasMore =>
      pageCount != null ? page < pageCount! : items.length >= 60;
}

class SimklException implements Exception {
  SimklException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Cliente da API do Simkl (AUTH V2): busca/descobrir exigem login
/// (Bearer); detalhe por ID é público, mas manda o token se houver.
class SimklApi {
  SimklApi(this.clientId, {http.Client? client, this.auth})
    : _client = client ?? http.Client();

  final String clientId;
  final SimklAuth? auth;
  final http.Client _client;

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
    final token = await auth?.validAccessToken(clientId);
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

  /// Executa [send] com Bearer; em 401, renova o token e tenta uma vez.
  Future<http.Response> _send(
    Future<http.Response> Function(Map<String, String> headers) send, {
    required bool needsAuth,
  }) async {
    var res = await send(await _headers(needsAuth: needsAuth))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 401 && auth != null) {
      final token = await auth!.refresh(clientId);
      if (token != null) {
        res = await send({
          'User-Agent': appUserAgent,
          'Authorization': 'Bearer $token',
        }).timeout(const Duration(seconds: 20));
      }
    }
    if (res.statusCode == 401) {
      throw SimklException(
        'Sessão do Simkl expirada. Entre de novo em Configurações.',
      );
    }
    if (res.statusCode == 412) {
      throw SimklException(
        'client_id recusado pelo Simkl. Confira em Configurações.',
      );
    }
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw SimklException('Simkl respondeu ${res.statusCode}. Tente de novo.');
    }
    return res;
  }

  Future<dynamic> _get(Uri uri, {bool needsAuth = false}) async {
    final res = await _send(
      (h) => _client.get(uri, headers: h),
      needsAuth: needsAuth,
    );
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  /// Busca por texto. [type]: all | movie | tv | anime.
  Future<List<MediaItem>> search(
    String type,
    String query, {
    int page = 1,
  }) async {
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
    return data
        .whereType<Map>()
        .map(
          (e) => MediaItem.fromSimkl(
            e.cast<String, dynamic>(),
            fallbackType: fallback == 'all' ? null : fallback,
          ),
        )
        .toList();
  }

  /// Detalhe completo (sinopse, gêneros...) pelo ID do Simkl.
  Future<MediaItem?> detail(MediaItem item) async {
    if (item.simklId == null) return null;
    final path = switch (item.endpointType) {
      'tv' => '/tv/${item.simklId}',
      'anime' => '/anime/${item.simklId}',
      _ => '/movies/${item.simklId}',
    };
    final data = await _get(_uri(path));
    if (data is! Map) return null;
    return item.mergedWith(
      MediaItem.fromSimkl(
        data.cast<String, dynamic>(),
        fallbackType: item.endpointType,
      ),
    );
  }

  // --- Home: arquivos públicos data.simkl.in (sem token, mesmo no V2) ---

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
    final res = await _client
        .get(_cdn(path), headers: {'User-Agent': appUserAgent})
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw SimklException('Simkl respondeu ${res.statusCode}.');
    }
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  static List<MediaItem> _parseList(dynamic list, String type, int take) =>
      (list is List ? list : const [])
          .whereType<Map>()
          .take(take)
          .map(
            (e) => MediaItem.fromSimkl(
              e.cast<String, dynamic>(),
              fallbackType: type,
            ),
          )
          .toList();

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
    final results = await Future.wait([
      _getCdn('/discover/trending/today_100.json'),
      _getCdn('/calendar/v2/anime.json'),
    ]);
    final trend = results[0] is Map
        ? (results[0] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final data = HomeData(
      trendingMovies: _parseList(trend['movies'], 'movies', 20),
      trendingTv: _parseList(trend['tv'], 'tv', 20),
      trendingAnime: _parseList(trend['anime'], 'anime', 20),
      calendarAnime: _parseCalendar(results[1], 'anime', now),
    );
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
    final meta = (data['metadata'] as Map?) ?? const {};
    final entries =
        ((data['calendar'] as List?) ?? const [])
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
      final ep = (e['episode'] as Map?)?.cast<String, dynamic>();
      final epNum = ep?['episode'];
      final season = ep?['season'];
      final base = MediaItem.fromSimkl(
        m.cast<String, dynamic>(),
        fallbackType: type,
      );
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

  Future<HomeData?> _homeFromCache(DateTime now) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final at = prefs.getInt('home_cache_at');
      final raw = prefs.getString('home_cache_json');
      if (at == null || raw == null) return null;
      if (now.millisecondsSinceEpoch - at >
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
    return parsed.map((e) => e.$2).toList();
  }

  /// Últimos assistidos / assistindo do usuário (exige login).
  Future<List<MediaItem>> history() async {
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
    return parsed.take(20).map((e) => e.$2).toList();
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

  /// Lista de episódios (séries/anime). Pública mesmo no V2
  /// (catálogo por ID); manda token se houver.
  Future<List<EpisodeItem>> episodes(MediaItem item) async {
    if (item.simklId == null || item.endpointType == 'movies') return const [];
    final path = item.endpointType == 'anime'
        ? '/anime/episodes/${item.simklId}'
        : '/tv/episodes/${item.simklId}';
    final data = await _get(_uri(path));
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

  /// Estado na lista + episódios assistidos (exige login).
  Future<WatchState> watchState(MediaItem item) async {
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
      return const WatchState();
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
    return WatchState(
      list: entry['list']?.toString(),
      watchedEpisodes: watched,
    );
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

  /// Descobrir completo: navegação filtrada e paginada
  /// (GET /movies|tv|anime/genres/...). 60 por página, até 20 páginas
  /// (1.200 títulos) — o ano inteiro cabe sem cortar. Nota mínima é
  /// filtro local porque esse endpoint não filtra por nota.
  Future<DiscoverResult> discover(DiscoverFilters f, {int page = 1}) async {
    final res = await _send(
      (h) => _client.get(
        _uri(f.path, {'page': '$page', 'limit': '60'}),
        headers: h,
      ),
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
    return DiscoverResult(
      items: items,
      page: headerInt('x-pagination-page') ?? page,
      totalItems: headerInt('x-pagination-item-count'),
      pageCount: headerInt('x-pagination-page-count'),
    );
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
