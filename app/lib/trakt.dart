import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_version.dart';
import 'simkl.dart';

/// Client ID oficial do PotePlay no Trakt.
///
/// PENDÊNCIA (22/12/2026): ainda não registrado. Criar o app
/// exige conta Trakt + GitHub verificado do Leandro e, pra
/// todo mundo usar, pedir acesso de produção somente-leitura
/// (app que só lê dado público não tem login de usuário).
/// Quando sair, colar aqui o Client ID de produção — ele é
/// identificador público, vai no header `trakt-api-key`.
/// NUNCA colar Client Secret aqui: leitura pública não usa
/// segredo, e segredo em APK open-source vazaria.
const officialTraktClientId = '';

/// Lista pública do Trakt (busca por nome, populares, em alta).
class TraktListRef {
  const TraktListRef({
    required this.id,
    required this.name,
    this.description,
    this.itemCount,
    this.userName,
    this.likes,
  });

  final int id;
  final String name;
  final String? description;
  final int? itemCount;
  final String? userName;
  final int? likes;

  static TraktListRef? fromJson(Map<String, dynamic> j) {
    // /search/list embrulha em {type: list, list: {...}};
    // /lists/popular e /lists/trending embrulham com contadores.
    final inner = (j['list'] as Map?)?.cast<String, dynamic>() ?? j;
    final ids = (inner['ids'] as Map?)?.cast<String, dynamic>() ?? const {};
    final id = ids['trakt'] is num
        ? (ids['trakt'] as num).toInt()
        : int.tryParse('${ids['trakt'] ?? ''}');
    final name = (inner['name'] ?? '').toString().trim();
    if (id == null || name.isEmpty) return null;
    final user = (inner['user'] as Map?)?.cast<String, dynamic>();
    int? intOf(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    return TraktListRef(
      id: id,
      name: name,
      description: (inner['description'] ?? '').toString().trim().isEmpty
          ? null
          : inner['description'].toString().trim(),
      itemCount: intOf(inner['item_count']),
      userName: (user?['username'] ?? user?['name'])?.toString(),
      likes: intOf(inner['likes']),
    );
  }
}

/// Leitura pública do Trakt: busca de listas por nome,
/// populares/em alta e itens de uma lista. Sem login de
/// usuário; só o Client ID do app (oficial quando registrado,
/// ou o que a pessoa colar em Contas → Trakt).
class TraktApi {
  TraktApi(this.clientId, {http.Client? client, this.accessToken})
    : _client = client ?? http.Client();

  final String clientId;
  final http.Client _client;

  /// Token do perfil conectado (só rastreio; leitura pública
  /// de listas não usa).
  final String? accessToken;

  bool get configured => clientId.trim().isNotEmpty;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'trakt-api-version': '2',
    'trakt-api-key': clientId.trim(),
    'User-Agent': 'PotePlay/$appVersion',
  };

  Future<({List<dynamic> data, bool hasMore, int? total})> _getPage(
    String path,
  ) async {
    if (!configured) {
      throw StateError(
        'Trakt ainda sem Client ID: registre o app do PotePlay '
        'no Trakt (ou cole um Client ID seu em Contas → Trakt).',
      );
    }
    final res = await _client
        .get(Uri.parse('https://api.trakt.tv$path'), headers: _headers)
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw StateError(
        'Trakt recusou o Client ID (${res.statusCode}). '
        'Confira o registro do app em Contas → Trakt.',
      );
    }
    if (res.statusCode == 429) {
      throw StateError('Trakt pediu uma pausa (limite de chamadas).');
    }
    if (res.statusCode != 200) {
      throw StateError('Trakt respondeu ${res.statusCode}');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
    if (data is! List) throw const FormatException('Trakt sem lista');
    final page = int.tryParse(res.headers['x-pagination-page'] ?? '');
    final pages = int.tryParse(res.headers['x-pagination-page-count'] ?? '');
    return (
      data: data,
      hasMore: page != null && pages != null
          ? page < pages
          : data.length >= 60,
      total: int.tryParse(res.headers['x-pagination-item-count'] ?? ''),
    );
  }

  Future<List<dynamic>> _getList(String path) async =>
      (await _getPage(path)).data;

  /// Detalhe completo de um título pareado (página
  /// unificada): filme/série/anime pelo id Trakt, IMDb ou slug.
  /// Sem Client ID ou sem ponte, null — nunca inventa.
  Future<MediaItem?> detailOf(MediaItem item) async {
    if (!configured) return null;
    final id = item.ids['trakt'] ?? item.ids['imdb'] ?? item.ids['slug'];
    if (id == null || id.isEmpty) return null;
    final isShow =
        item.endpointType != 'movies' && item.animeType != 'movie';
    final res = await _client
        .get(
          Uri.parse(
            'https://api.trakt.tv/${isShow ? 'shows' : 'movies'}/'
            '${Uri.encodeComponent(id)}?extended=full',
          ),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
    if (data is! Map) return null;
    return mediaItemOfTrakt(
      _unwrap(data.cast<String, dynamic>(), isShow),
    );
  }

  /// Filtros unificados do app → parâmetros do Trakt
  /// (gênero/ano/nota/país/certificação/emissora são filtros
  /// de verdade na API dele, não corte local). Faixa etária
  /// BR vira certificação dos EUA aproximada e o corte
  /// exato continua local, sobre a certificação do item.
  static Map<String, String> filterParams({
    String genre = 'all',
    List<String> extraGenres = const [],
    int? year,
    bool yearIsDecade = false,
    double? minRating,
    int? ageRating,
    String country = 'all',
    List<String> extraCountries = const [],
    String network = 'all',
    required bool isShow,
  }) {
    const genreMap = {
      'science-fiction': 'science-fiction',
      'tv-movie': 'tv-movie',
      'korean-drama': 'drama',
      'mini-series': 'drama',
      'children': 'children',
      'suspense': 'thriller',
    };
    const unsupported = {
      'awards-show',
      'erotica',
      'food',
      'game-show',
      'home-and-garden',
      'indie',
      'musical',
      'news',
      'podcast',
      'reality',
      'soap',
      'special-interest',
      'sport',
      'talk-show',
      'travel',
      'video-game-play',
    };
    return {
      // Gêneros somados separados por vírgula: o Trakt
      // exige todos (E), igual ao TMDB.
      if ([genre, ...extraGenres].any(
        (g) => g != 'all' && !unsupported.contains(g),
      ))
        'genres': [
          for (final g in [genre, ...extraGenres])
            if (g != 'all' && !unsupported.contains(g)) genreMap[g] ?? g,
        ].join(','),
      if (year != null)
        'years': yearIsDecade ? '$year-${year + 9}' : '$year',
      if (minRating != null)
        'ratings': '${(minRating * 10).round()}-100',
      // Países somados separados por vírgula: o Trakt
      // aceita qualquer um deles (OU).
      if ([country, ...extraCountries].any((c) => c != 'all'))
        'countries': [
          for (final c in [country, ...extraCountries])
            if (c != 'all') c.toLowerCase(),
        ].join(','),
      if (isShow && network != 'all')
        'networks': switch (network) {
          'hbo' => 'HBO',
          'prime-video' => 'Amazon Prime Video',
          'apple-tv' => 'Apple TV+',
          'netflix' => 'Netflix',
          _ => network,
        },
      if (ageRating != null)
        'certifications': isShow
            ? switch (ageRating) {
                0 => 'tv-g',
                10 => 'tv-pg',
                12 => 'tv-14',
                14 => 'tv-14',
                16 => 'tv-ma',
                _ => 'tv-ma',
              }
            : switch (ageRating) {
                0 => 'g',
                10 => 'pg',
                12 => 'pg-13',
                14 => 'pg-13',
                16 => 'r',
                _ => 'nc-17',
              },
    };
  }

  static String _query(Map<String, String> params) => params.entries
      .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
      .join('&');

  /// Catálogo filme/série do Trakt (Descobrir forçado ou
  /// mesclado): popular/em alta/assistidos são listas
  /// dinâmicas dele; nota/data ordenam localmente sobre a
  /// página popular filtrada (organizeItems).
  Future<({List<MediaItem> items, bool hasMore, int? total})> browsePage(
    String kind, {
    int page = 1,
    String sort = 'popular-this-month',
    String genre = 'all',
    List<String> extraGenres = const [],
    int? year,
    bool yearIsDecade = false,
    double? minRating,
    int? ageRating,
    String country = 'all',
    List<String> extraCountries = const [],
    String network = 'all',
  }) async {
    final isShow = kind == 'tv';
    final base = isShow ? 'shows' : 'movies';
    final endpoint = switch (sort) {
      'popular-this-week' => '$base/trending',
      'popular-this-month' => '$base/watched/monthly',
      'watched' => '$base/watched/all',
      _ => '$base/popular',
    };
    final params = {
      'page': '$page',
      'limit': '60',
      'extended': 'full',
      ...filterParams(
        genre: genre,
        extraGenres: extraGenres,
        year: year,
        yearIsDecade: yearIsDecade,
        minRating: minRating,
        ageRating: ageRating,
        country: country,
        extraCountries: extraCountries,
        network: network,
        isShow: isShow,
      ),
    };
    final r = await _getPage('/$endpoint?${_query(params)}');
    return (
      items: [
        for (final raw in r.data)
          if (raw is Map) ?mediaItemOfTrakt(_unwrap(raw.cast<String, dynamic>(), isShow)),
      ],
      hasMore: r.hasMore,
      total: r.total,
    );
  }

  /// Busca de título filme/série no Trakt, com os mesmos
  /// filtros unificados aplicados na fonte.
  Future<({List<MediaItem> items, bool hasMore, int? total})> searchTitles(
    String query, {
    String type = 'all', // all | movie | tv
    int page = 1,
    String genre = 'all',
    int? year,
    bool yearIsDecade = false,
    double? minRating,
    int? ageRating,
    String country = 'all',
    List<String> extraCountries = const [],
  }) async {
    final kinds = switch (type) {
      'movie' => 'movie',
      'tv' => 'show',
      _ => 'movie,show',
    };
    final params = {
      'query': query.trim(),
      'fields': 'title,aliases',
      'page': '$page',
      'limit': '60',
      'extended': 'full',
      ...filterParams(
        genre: genre,
        year: year,
        yearIsDecade: yearIsDecade,
        minRating: minRating,
        ageRating: ageRating,
        country: country,
        extraCountries: extraCountries,
        isShow: type == 'tv',
      ),
    };
    final r = await _getPage('/search/$kinds?${_query(params)}');
    return (
      items: [
        for (final raw in r.data)
          if (raw is Map) ?mediaItemOfTrakt(raw.cast<String, dynamic>()),
      ],
      hasMore: r.hasMore,
      total: r.total,
    );
  }

  /// Listas dinâmicas embrulham o título
  /// ({watchers, movie:{...}}); popular vem direto.
  static Map<String, dynamic> _unwrap(
    Map<String, dynamic> j,
    bool isShow,
  ) {
    final inner = (j[isShow ? 'show' : 'movie'] as Map?)
        ?.cast<String, dynamic>();
    if (inner == null) {
      return {'type': isShow ? 'show' : 'movie', if (isShow) 'show': j else 'movie': j};
    }
    return {'type': isShow ? 'show' : 'movie', ...j};
  }

  Future<List<TraktListRef>> searchLists(String query, {int page = 1}) async {
    final q = Uri.encodeQueryComponent(query.trim());
    final data = await _getList('/search/list?query=$q&page=$page&limit=30');
    return [
      for (final raw in data)
        if (raw is Map) ?TraktListRef.fromJson(raw.cast<String, dynamic>()),
    ];
  }

  Future<List<TraktListRef>> popularLists({int page = 1}) async {
    final data = await _getList('/lists/popular?page=$page&limit=30');
    return [
      for (final raw in data)
        if (raw is Map) ?TraktListRef.fromJson(raw.cast<String, dynamic>()),
    ];
  }

  Future<List<TraktListRef>> trendingLists({int page = 1}) async {
    final data = await _getList('/lists/trending?page=$page&limit=30');
    return [
      for (final raw in data)
        if (raw is Map) ?TraktListRef.fromJson(raw.cast<String, dynamic>()),
    ];
  }

  /// Itens filme/série da lista (temporada/episódio avulso da
  /// lista fica fora da grade; o título resolve no Simkl pelos
  /// IDs externos, como o resto do app).
  Future<({List<MediaItem> items, bool hasMore})> listItems(
    int id, {
    int page = 1,
  }) async {
    final data = await _getList(
      '/lists/$id/items/movie,show?page=$page&limit=60&extended=full',
    );
    final items = <MediaItem>[];
    for (final raw in data) {
      if (raw is! Map) continue;
      final item = mediaItemOfTrakt(raw.cast<String, dynamic>());
      if (item != null) items.add(item);
    }
    return (items: items, hasMore: data.length >= 60);
  }

  // --- Rastreio (conta conectada) ---
  //
  // O Trakt não tem Assistindo/Em pausa/Abandonado como o
  // Simkl: tem watchlist (quero assistir), histórico
  // (assistido/progresso) e nota. O mapa honesto:
  // plantowatch → watchlist; completed/watching → histórico;
  // hold/dropped não existem lá (a aba avisa).

  Map<String, String> get _authHeaders => {
    ..._headers,
    if (accessToken != null && accessToken!.isNotEmpty)
      'Authorization': 'Bearer $accessToken',
  };

  /// IDs que o Trakt aceita pra este título.
  static Map<String, dynamic> idsPayloadOf(MediaItem item) => {
    for (final k in ['trakt', 'imdb', 'tmdb', 'tvdb', 'slug'])
      if (item.ids[k] != null) k: int.tryParse(item.ids[k]!) ?? item.ids[k],
  };

  String _kindOf(MediaItem item) =>
      item.endpointType == 'movies' ? 'movies' : 'shows';

  Future<void> _postSync(String path, Map<String, dynamic> body) async {
    if (accessToken == null || accessToken!.isEmpty) {
      throw StateError('Trakt não conectado neste perfil.');
    }
    final res = await _client
        .post(
          Uri.parse('https://api.trakt.tv$path'),
          headers: _authHeaders,
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw StateError('Trakt respondeu ${res.statusCode} ao salvar.');
    }
  }

  Map<String, dynamic> _syncBody(
    MediaItem item, {
    int? rating,
    List<({int season, int episode})>? episodes,
  }) {
    final entry = <String, dynamic>{'ids': idsPayloadOf(item)};
    if (rating != null) entry['rating'] = rating;
    if (episodes != null && episodes.isNotEmpty) {
      final bySeason = <int, List<int>>{};
      for (final e in episodes) {
        bySeason.putIfAbsent(e.season, () => []).add(e.episode);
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
    return {
      _kindOf(item): [entry],
    };
  }

  /// Status no vocabulário do app → Trakt.
  Future<void> setStatus(MediaItem item, String status) async {
    switch (status) {
      case 'plantowatch':
        await _postSync('/sync/watchlist', _syncBody(item));
      case 'completed':
      case 'watching':
        await _postSync('/sync/history', _syncBody(item));
        await _postSync('/sync/watchlist/remove', _syncBody(item));
      default:
        throw StateError(
          'O Trakt não tem Em pausa/Abandonado: use watchlist, '
          'histórico ou remova da lista.',
        );
    }
  }

  Future<void> removeFromLibrary(MediaItem item) async {
    await _postSync('/sync/watchlist/remove', _syncBody(item));
    await _postSync('/sync/history/remove', _syncBody(item));
    await _postSync('/sync/ratings/remove', _syncBody(item));
  }

  Future<void> setRating(MediaItem item, int? rating) async {
    if (rating == null) {
      await _postSync('/sync/ratings/remove', _syncBody(item));
    } else {
      await _postSync('/sync/ratings', _syncBody(item, rating: rating));
    }
  }

  Future<void> setEpisodesWatched(
    MediaItem item,
    List<({int season, int episode})> episodes,
    bool watched,
  ) async {
    if (episodes.isEmpty) return;
    await _postSync(
      watched ? '/sync/history' : '/sync/history/remove',
      _syncBody(item, episodes: episodes),
    );
  }

  /// Estado conhecido no Trakt: watchlist ou histórico.
  /// Devolve status do app ou null (não está lá).
  Future<String?> statusOf(MediaItem item) async {
    if (accessToken == null || accessToken!.isEmpty) return null;
    final kind = _kindOf(item);
    bool matches(List<dynamic> rows) {
      final wanted = idsPayloadOf(item);
      for (final raw in rows.whereType<Map>()) {
        final media = ((raw['movie'] ?? raw['show']) as Map?)
            ?.cast<String, dynamic>();
        final ids = (media?['ids'] as Map?)?.cast<String, dynamic>();
        if (ids == null) continue;
        for (final e in wanted.entries) {
          if ('${ids[e.key]}' == '${e.value}') return true;
        }
      }
      return false;
    }

    Future<List<dynamic>> get(String path) async {
      final res = await _client
          .get(Uri.parse('https://api.trakt.tv$path'), headers: _authHeaders)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return const [];
      final data = jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
      return data is List ? data : const [];
    }

    if (matches(await get('/sync/watchlist/$kind'))) return 'plantowatch';
    if (matches(await get('/sync/watched/$kind'))) {
      return item.endpointType == 'movies' ? 'completed' : 'watching';
    }
    return null;
  }

  static MediaItem? mediaItemOfTrakt(Map<String, dynamic> j) {
    final type = (j['type'] ?? '').toString();
    final media = ((j['movie'] ?? j['show']) as Map?)?.cast<String, dynamic>();
    if (media == null) return null;
    final title = (media['title'] ?? '').toString().trim();
    if (title.isEmpty) return null;
    final ids = (media['ids'] as Map?)?.cast<String, dynamic>() ?? const {};
    String? text(dynamic v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    final genres = [
      for (final g in (media['genres'] as List?) ?? const [])
        if (text(g) != null) text(g)!,
    ];
    final rating = media['rating'];
    return MediaItem(
      title: title,
      year: media['year'] is num ? (media['year'] as num).toInt() : null,
      endpointType: type == 'show' ? 'tv' : 'movies',
      rating: rating is num ? rating.toDouble() : null,
      overview: text(media['overview']),
      genres: genres,
      runtime: media['runtime'] is num
          ? (media['runtime'] as num).toInt()
          : null,
      certification: text(media['certification']),
      network: text(media['network']),
      country: text(media['country']),
      released: DateTime.tryParse(text(media['released']) ?? ''),
      firstAired: DateTime.tryParse(text(media['first_aired']) ?? ''),
      usersCount: media['votes'] is num
          ? (media['votes'] as num).toInt()
          : null,
      originalLanguage: text(media['language']),
      ids: {
        for (final e in ids.entries)
          if (text(e.value) != null) e.key: text(e.value)!,
      },
      ratings: rating is num
          ? {
              'trakt': RatingInfo(
                rating: rating.toDouble(),
                votes: media['votes'] is num
                    ? (media['votes'] as num).toInt()
                    : null,
              ),
            }
          : const {},
      sources: const ['trakt'],
    );
  }
}
