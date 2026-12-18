import 'dart:convert';

import 'app_version.dart';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Um ator do elenco (TMDB credits).
class CastMember {
  const CastMember({
    required this.name,
    this.id,
    this.character,
    this.profilePath,
  });
  final String name;
  final int? id; // id da pessoa no TMDB (filmografia)
  final String? character;
  final String? profilePath;

  /// Foto pequena (w185) por leveza na TV de 1 GB.
  String? get photoUrl => profilePath == null
      ? null
      : 'https://image.tmdb.org/t/p/w185$profilePath';

  factory CastMember.fromTmdb(Map<String, dynamic> j) => CastMember(
    name: j['name']?.toString() ?? '',
    id: j['id'] is num ? (j['id'] as num).toInt() : int.tryParse('${j['id']}'),
    character: j['character']?.toString(),
    profilePath: j['profile_path']?.toString(),
  );
}

/// Referência nomeada do TMDB (pessoa, empresa/estúdio, emissora,
/// coleção ou palavra-chave) — o id abre a lista certa de títulos.
class TmdbRef {
  const TmdbRef({
    required this.id,
    required this.name,
    this.subtitle,
    this.imagePath,
  });
  final int id;
  final String name;
  final String? subtitle;
  final String? imagePath;
  String? get imageUrl =>
      imagePath == null ? null : 'https://image.tmdb.org/t/p/w185$imagePath';
  static TmdbRef? fromTmdb(Map<String, dynamic> j, {String? subtitle}) {
    final id = j['id'] is num
        ? (j['id'] as num).toInt()
        : int.tryParse('${j['id']}');
    final name = (j['name'] ?? j['title'] ?? '').toString().trim();
    if (id == null || name.isEmpty) return null;
    return TmdbRef(
      id: id,
      name: name,
      subtitle:
          subtitle ??
          (j['known_for_department'] ?? j['origin_country'])?.toString(),
      imagePath: (j['profile_path'] ?? j['logo_path'] ?? j['poster_path'])
          ?.toString(),
    );
  }
}

/// Resultado paginado de busca TMDB.
class TmdbSearchResult {
  const TmdbSearchResult({this.refs = const [], this.totalPages = 1});
  final List<TmdbRef> refs;
  final int totalPages;
}

/// Onde assistir (TMDB watch/providers, dados JustWatch).
class WatchProviderInfo {
  const WatchProviderInfo({
    required this.name,
    this.logoPath,
    required this.kind,
  });
  final String name;
  final String? logoPath;
  final String kind; // flatrate|free|ads|rent|buy
  String? get logoUrl =>
      logoPath == null ? null : 'https://image.tmdb.org/t/p/w92$logoPath';
  String get kindLabel => switch (kind) {
    'flatrate' => 'Streaming',
    'free' => 'Grátis',
    'ads' => 'Grátis com anúncios',
    'rent' => 'Aluguel',
    'buy' => 'Compra',
    _ => kind,
  };
}

/// Extras do TMDB que o Simkl não entrega: sinopse localizada e elenco.
/// O Simkl não tem traduções nem elenco na API (verificado na doc e ao
/// vivo); a rede/plataforma ele entrega no campo `network`.
class TmdbExtras {
  const TmdbExtras({
    this.overview,
    this.cast = const [],
    this.networks = const [],
    this.providersBr = const [],
    this.creators = const [],
    this.collection,
    this.keywords = const [],
    this.tagline,
    this.localizedTitle,
    this.networkRefs = const [],
    this.companyRefs = const [],
    this.creatorRefs = const [],
    this.directorRefs = const [],
    this.collectionRef,
    this.keywordRefs = const [],
  });
  final String? overview;
  final List<CastMember> cast;
  final List<String> networks;

  /// Só o que o Simkl não entrega (sem repetir): onde assistir
  /// no Brasil, criador, coleção/franquia, palavras-chave, tagline.
  final List<WatchProviderInfo> providersBr;
  final List<String> creators;
  final String? collection;
  final List<String> keywords;
  final String? tagline;

  /// Título no idioma pedido (pt-BR) e referências com id, para os
  /// cliques do Detalhe abrirem a lista certa em vez de busca vazia.
  final String? localizedTitle;
  final List<TmdbRef> networkRefs;
  final List<TmdbRef> companyRefs;
  final List<TmdbRef> creatorRefs;
  final List<TmdbRef> directorRefs;
  final TmdbRef? collectionRef;
  final List<TmdbRef> keywordRefs;

  bool get hasBottomExtras =>
      providersBr.isNotEmpty ||
      creators.isNotEmpty ||
      collection != null ||
      keywords.isNotEmpty ||
      (tagline != null && tagline!.isNotEmpty);
}

/// Cliente TMDB com a chave do próprio usuário (grátis em
/// themoviedb.org/settings/api). Nenhuma chave de terceiros embutida:
/// sem chave, o PotePlay usa a sinopse em inglês do Simkl.
class TmdbApi {
  TmdbApi(this.apiKey, {http.Client? client})
    : _client = client ?? http.Client();

  /// Última resposta do TMDB (ok/erro + quando), pra indicador
  /// de acesso sem gastar chamada nenhuma: só lê o que já
  /// aconteceu. Null = ainda não chamou nesta sessão.
  static final lastStatus = ValueNotifier<(bool, DateTime)?>(null);

  static void _noteStatus(int statusCode) {
    lastStatus.value = (statusCode == 200, DateTime.now());
  }

  final String apiKey;
  final http.Client _client;

  /// Rota do TMDB p/ um item: id TMDB não é único entre
  /// filme e série (sequências separadas), então NUNCA cair
  /// pra outra rota quando a certa falha — o mesmo número
  /// na outra rota é outra obra (elenco/sinopse errados).
  /// Anime mora em tv no TMDB, exceto filme de anime
  /// ([animeType] movie), cujo id é de filme.
  static String kindOf(String endpointType, {String? animeType}) =>
      endpointType == 'movies' || animeType == 'movie' ? 'movie' : 'tv';

  /// [endpointType]: movies | tv | anime.
  Future<TmdbExtras?> extras(
    String endpointType,
    String tmdbId, {
    String language = 'pt-BR',
    String? animeType,
  }) async {
    final data = await _get(
      kindOf(endpointType, animeType: animeType),
      tmdbId,
      language,
    );
    return data == null ? null : parse(data);
  }

  Future<Map<String, dynamic>?> _get(
    String kind,
    String id,
    String language,
  ) async {
    // Aceita chave v3 (query) ou token de leitura v4 (Bearer, começa
    // com "eyJ"). O usuário cola o que tiver.
    final isBearer = apiKey.startsWith('eyJ');
    final uri = Uri.parse('https://api.themoviedb.org/3/$kind/$id').replace(
      queryParameters: {
        'language': language,
        'append_to_response': 'credits,watch/providers,keywords',
        if (!isBearer) 'api_key': apiKey,
      },
    );
    final res = await _client
        .get(
          uri,
          headers: {
            'User-Agent': appUserAgent,
            if (isBearer) 'Authorization': 'Bearer $apiKey',
          },
        )
        .timeout(const Duration(seconds: 15));
    _noteStatus(res.statusCode);
    if (res.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    return data is Map ? data.cast<String, dynamic>() : null;
  }

  /// Título de exibição no idioma pedido, consulta leve (sem
  /// append de créditos): é o que faz a busca pelo nome em
  /// outro idioma ("Nine to Six") mostrar o card no idioma
  /// configurado ("Das Nove às Seis"). Cache em memória por
  /// idioma+tipo+id — paginar a busca não repete chamada.
  static final _localizedTitleCache = <String, String?>{};

  static void clearLocalizedTitleCacheForTest() => _localizedTitleCache.clear();

  Future<String?> localizedTitle(
    String endpointType,
    String tmdbId, {
    String language = 'pt-BR',
    String? animeType,
  }) async {
    // Só a rota do tipo certo (ver kindOf): título da outra
    // rota seria de outra obra com o mesmo número.
    final kind = kindOf(endpointType, animeType: animeType);
    final key = '$language|$kind|$tmdbId';
    if (_localizedTitleCache.containsKey(key)) {
      return _localizedTitleCache[key];
    }
    String? title;
    try {
      final data = await _getJson('$kind/$tmdbId', language: language);
      title = (data?['title'] ?? data?['name'])?.toString().trim();
      if (title != null && title.isEmpty) title = null;
    } catch (_) {
      title = null; // sem rede: quem chama mantém o nome atual
    }
    _localizedTitleCache[key] = title;
    return title;
  }

  Future<Map<String, dynamic>?> _getJson(
    String path, {
    Map<String, String> params = const {},
    String language = 'pt-BR',
  }) async {
    final isBearer = apiKey.startsWith('eyJ');
    final uri = Uri.parse('https://api.themoviedb.org/3/$path').replace(
      queryParameters: {
        'language': language,
        ...params,
        if (!isBearer) 'api_key': apiKey,
      },
    );
    final res = await _client
        .get(
          uri,
          headers: {
            'User-Agent': appUserAgent,
            if (isBearer) 'Authorization': 'Bearer $apiKey',
          },
        )
        .timeout(const Duration(seconds: 15));
    _noteStatus(res.statusCode);
    if (res.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    return data is Map ? data.cast<String, dynamic>() : null;
  }

  /// Busca ampliada: people | companies | collections | keywords.
  Future<TmdbSearchResult> searchRefs(
    String kind,
    String query, {
    int page = 1,
    String language = 'pt-BR',
  }) async {
    final endpoint = switch (kind) {
      'people' => 'search/person',
      'companies' => 'search/company',
      'collections' => 'search/collection',
      'keywords' => 'search/keyword',
      _ => null,
    };
    if (endpoint == null) return const TmdbSearchResult();
    final data = await _getJson(
      endpoint,
      params: {'query': query, 'page': '$page'},
      language: language,
    );
    if (data == null) return const TmdbSearchResult();
    return parseSearchRefs(data);
  }

  static TmdbSearchResult parseSearchRefs(Map<String, dynamic> j) {
    final refs = <TmdbRef>[];
    for (final e in ((j['results'] as List?) ?? const []).whereType<Map>()) {
      final ref = TmdbRef.fromTmdb(e.cast<String, dynamic>());
      if (ref != null) refs.add(ref);
    }
    final total = j['total_pages'];
    return TmdbSearchResult(
      refs: refs,
      totalPages: total is num ? total.toInt() : 1,
    );
  }

  /// Títulos de uma referência: pessoa (filmografia), empresa,
  /// coleção, palavra-chave ou emissora.
  Future<List<PersonCredit>> titlesForRef(
    String kind,
    int id, {
    String language = 'pt-BR',
  }) async {
    switch (kind) {
      case 'people':
        return personCredits(id, language: language);
      case 'collections':
        final data = await _getJson('collection/$id', language: language);
        if (data == null) return const [];
        return parseTitleList(data['parts'], mediaType: 'movie');
      case 'companies':
      case 'keywords':
      case 'networks':
        final param = switch (kind) {
          'companies' => 'with_companies',
          'keywords' => 'with_keywords',
          _ => 'with_networks',
        };
        final kinds = kind == 'networks' ? const ['tv'] : const ['movie', 'tv'];
        final seen = <String>{};
        final out = <PersonCredit>[];
        for (final k in kinds) {
          final data = await _getJson(
            'discover/$k',
            params: {param: '$id', 'sort_by': 'popularity.desc'},
            language: language,
          );
          for (final t in parseTitleList(data?['results'], mediaType: k)) {
            if (seen.add('${t.mediaType}:${t.tmdbId}')) out.add(t);
          }
        }
        out.sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));
        return out;
      default:
        return const [];
    }
  }

  static List<PersonCredit> parseTitleList(
    dynamic list, {
    required String mediaType,
  }) {
    final out = <PersonCredit>[];
    for (final e in ((list as List?) ?? const []).whereType<Map>()) {
      final m = Map<String, dynamic>.from(e.cast<String, dynamic>());
      m['media_type'] ??= mediaType;
      final t = PersonCredit.fromTmdb(m);
      if (t != null) out.add(t);
    }
    return out;
  }

  /// Busca de títulos (híbrida): movie | tv | multi. Anime não
  /// passa por aqui — cobertura do TMDB é fraca, fica no Simkl.
  Future<TmdbTitleResult> searchTitles(
    String kind,
    String query, {
    int page = 1,
    String language = 'pt-BR',
  }) async {
    final endpoint = switch (kind) {
      'movie' => 'search/movie',
      'tv' => 'search/tv',
      _ => 'search/multi',
    };
    final data = await _getJson(
      endpoint,
      params: {'query': query, 'page': '$page', 'include_adult': 'false'},
      language: language,
    );
    if (data == null) return const TmdbTitleResult();
    return parseTitleResult(data, mediaType: kind == 'multi' ? null : kind);
  }

  /// Descobrir com filtros híbridos (os mesmos do painel do
  /// Simkl): gênero, ano/década, país, emissora, nota mínima e
  /// ordenação. kind: movie | tv (anime fica no Simkl). Retorna
  /// null quando algum filtro não tem equivalente no TMDB
  /// (gênero/emissora sem mapa) — quem chama cai pro Simkl,
  /// nunca finge que filtrou.
  Future<TmdbTitleResult?> discoverFiltered(
    String kind, {
    String genre = 'all',
    int? year,
    bool yearIsDecade = false,
    String country = 'all',
    String network = 'all',
    String sort = 'popular-this-month',
    double? minRating,
    int page = 1,
    String language = 'pt-BR',
    String? nameTranslation,
  }) async {
    final params = <String, String>{'page': '$page', 'include_adult': 'false'};
    // Filtro "Localizado": só obras com tradução de nome
    // naquele locale (ex.: pt-BR). É pista de localização,
    // não garantia de dublagem — a descrição do filtro diz.
    if (nameTranslation != null && nameTranslation.isNotEmpty) {
      params['with_name_translation'] = nameTranslation;
    }
    if (genre != 'all') {
      final id = (kind == 'movie' ? _movieGenreIds : _tvGenreIds)[genre];
      if (id == null) return null;
      params['with_genres'] = '$id';
    }
    if (year != null) {
      final from = yearIsDecade ? year : year;
      final to = yearIsDecade ? year + 9 : year;
      final field = kind == 'movie' ? 'primary_release_date' : 'first_air_date';
      params['$field.gte'] = '$from-01-01';
      params['$field.lte'] = '$to-12-31';
    }
    if (country != 'all') {
      params['with_origin_country'] = country.toUpperCase();
    }
    if (network != 'all') {
      final id = _networkIds[network];
      if (id == null) return null;
      if (kind == 'tv') {
        params['with_networks'] = '$id';
      } else {
        // Filme não tem emissora no TMDB; plataforma vira
        // provedor de streaming no Brasil (watch providers).
        final provider = _providerIds[network];
        if (provider == null) return null;
        params['with_watch_providers'] = '$provider';
        params['watch_region'] = 'BR';
      }
    }
    if (minRating != null) {
      params['vote_average.gte'] = '$minRating';
      params['vote_count.gte'] = '50';
    }
    params['sort_by'] = switch (sort) {
      'release-date' =>
        kind == 'movie' ? 'primary_release_date.desc' : 'first_air_date.desc',
      'rank' => 'vote_average.desc',
      'voted' => 'vote_count.desc',
      _ => 'popularity.desc',
    };
    if (sort == 'rank') params['vote_count.gte'] = '200';
    final data = await _getJson(
      'discover/$kind',
      params: params,
      language: language,
    );
    if (data == null) return null;
    return parseTitleResult(data, mediaType: kind);
  }

  /// Slug de gênero do Simkl → id do TMDB (filme).
  static const _movieGenreIds = <String, int>{
    'action': 28,
    'adventure': 12,
    'animation': 16,
    'comedy': 35,
    'crime': 80,
    'documentary': 99,
    'drama': 18,
    'family': 10751,
    'fantasy': 14,
    'history': 36,
    'horror': 27,
    'music': 10402,
    'mystery': 9648,
    'romance': 10749,
    'science-fiction': 878,
    'thriller': 53,
    'tv-movie': 10770,
    'war': 10752,
    'western': 37,
  };

  /// Slug de gênero do Simkl → id do TMDB (série). TV do TMDB
  /// funde ação+aventura e sci-fi+fantasia; terror/romance/
  /// suspense não existem separados (null = cai pro Simkl).
  static const _tvGenreIds = <String, int>{
    'action': 10759,
    'adventure': 10759,
    'animation': 16,
    'children': 10762,
    'comedy': 35,
    'crime': 80,
    'documentary': 99,
    'drama': 18,
    'family': 10751,
    'fantasy': 10765,
    'mystery': 9648,
    'news': 10763,
    'reality': 10764,
    'science-fiction': 10765,
    'soap': 10766,
    'talk-show': 10767,
    'war': 10768,
    'western': 37,
  };

  /// Emissora (slug Simkl) → id de network do TMDB.
  static const _networkIds = <String, int>{
    'netflix': 213,
    'hbo': 49,
    'prime-video': 1024,
    'apple-tv': 2552,
  };

  /// Plataforma → id de watch provider do TMDB (filme).
  static const _providerIds = <String, int>{
    'netflix': 8,
    'hbo': 1899,
    'prime-video': 119,
    'apple-tv': 350,
  };

  /// Populares p/ pré-carga da base local (texto; capas depois,
  /// sob demanda). kind: movie | tv.
  Future<TmdbTitleResult> discoverPopular(
    String kind, {
    int page = 1,
    String language = 'pt-BR',
  }) async {
    final data = await _getJson(
      'discover/$kind',
      params: {
        'sort_by': 'popularity.desc',
        'page': '$page',
        'include_adult': 'false',
      },
      language: language,
    );
    if (data == null) return const TmdbTitleResult();
    return parseTitleResult(data, mediaType: kind);
  }

  static TmdbTitleResult parseTitleResult(
    Map<String, dynamic> j, {
    String? mediaType,
  }) {
    final titles = <TmdbTitle>[];
    for (final e in ((j['results'] as List?) ?? const []).whereType<Map>()) {
      final t = TmdbTitle.fromTmdb(
        e.cast<String, dynamic>(),
        mediaType: mediaType,
      );
      if (t != null) titles.add(t);
    }
    final total = j['total_pages'];
    final results = j['total_results'];
    return TmdbTitleResult(
      titles: titles,
      totalPages: total is num ? total.toInt() : 1,
      totalResults: results is num ? results.toInt() : null,
    );
  }

  /// Filmografia da pessoa (combined_credits: filmes + séries,
  /// atuação e equipe), mais recentes primeiro.
  Future<List<PersonCredit>> personCredits(
    int personId, {
    String language = 'pt-BR',
  }) async {
    final isBearer = apiKey.startsWith('eyJ');
    final uri =
        Uri.parse(
          'https://api.themoviedb.org/3/person/$personId/combined_credits',
        ).replace(
          queryParameters: {
            'language': language,
            if (!isBearer) 'api_key': apiKey,
          },
        );
    final res = await _client
        .get(
          uri,
          headers: {
            'User-Agent': appUserAgent,
            if (isBearer) 'Authorization': 'Bearer $apiKey',
          },
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return const [];
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    return data is Map
        ? parsePersonCredits(data.cast<String, dynamic>())
        : const [];
  }

  static List<PersonCredit> parsePersonCredits(Map<String, dynamic> j) {
    final seen = <String>{};
    final out = <PersonCredit>[];
    for (final listName in const ['cast', 'crew']) {
      for (final e in ((j[listName] as List?) ?? const []).whereType<Map>()) {
        final m = e.cast<String, dynamic>();
        final credit = PersonCredit.fromTmdb(m, crew: listName == 'crew');
        if (credit == null) continue;
        if (!seen.add('${credit.mediaType}:${credit.tmdbId}')) continue;
        out.add(credit);
      }
    }
    out.sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));
    return out;
  }

  static TmdbExtras parse(Map<String, dynamic> j) {
    final credits = (j['credits'] as Map?)?.cast<String, dynamic>() ?? const {};
    final cast = ((credits['cast'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => CastMember.fromTmdb(e.cast<String, dynamic>()))
        .where((c) => c.name.isNotEmpty)
        .take(20)
        .toList();
    List<String> names(dynamic list) => ((list as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e['name']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .toList();
    final overview = j['overview']?.toString().trim();
    final providers =
        (((j['watch/providers'] as Map?)?['results'] as Map?)?['BR'] as Map?)
            ?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final providersBr = <WatchProviderInfo>[
      for (final kind in const ['flatrate', 'free', 'ads', 'rent', 'buy'])
        for (final e
            in ((providers[kind] as List?) ?? const []).whereType<Map>())
          if ('${e['provider_name'] ?? ''}'.isNotEmpty)
            WatchProviderInfo(
              name: '${e['provider_name']}',
              logoPath: e['logo_path']?.toString(),
              kind: kind,
            ),
    ];
    final kw = (j['keywords'] as Map?)?.cast<String, dynamic>() ?? const {};
    final tagline = j['tagline']?.toString().trim();
    List<TmdbRef> refs(dynamic list) => [
      for (final e in ((list as List?) ?? const []).whereType<Map>())
        if (TmdbRef.fromTmdb(e.cast<String, dynamic>()) != null)
          TmdbRef.fromTmdb(e.cast<String, dynamic>())!,
    ];
    final crew = ((credits['crew'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .where((e) => e['job'] == 'Director')
        .toList();
    final collectionMap = (j['belongs_to_collection'] as Map?)
        ?.cast<String, dynamic>();
    final localized = (j['title'] ?? j['name'])?.toString().trim();
    return TmdbExtras(
      overview: (overview == null || overview.isEmpty) ? null : overview,
      cast: cast,
      networks: names(j['networks']).isNotEmpty
          ? names(j['networks'])
          : names(j['production_companies']).take(3).toList(),
      providersBr: providersBr,
      creators: names(j['created_by']),
      collection: (j['belongs_to_collection'] as Map?)?['name']?.toString(),
      keywords: names(kw['keywords'] ?? kw['results']),
      tagline: (tagline == null || tagline.isEmpty) ? null : tagline,
      localizedTitle: (localized == null || localized.isEmpty)
          ? null
          : localized,
      networkRefs: refs(j['networks']),
      companyRefs: refs(j['production_companies']),
      creatorRefs: refs(j['created_by']),
      directorRefs: refs(crew),
      collectionRef: collectionMap == null
          ? null
          : TmdbRef.fromTmdb(collectionMap),
      keywordRefs: refs(kw['keywords'] ?? kw['results']),
    );
  }
}

/// Um trabalho da filmografia (TMDB combined_credits).
class PersonCredit {
  const PersonCredit({
    required this.tmdbId,
    required this.mediaType, // movie | tv
    required this.title,
    this.year,
    this.posterPath,
    this.role,
    this.rating,
  });
  final int tmdbId;
  final String mediaType;
  final String title;
  final int? year;
  final String? posterPath;
  final String? role; // personagem ou função
  final double? rating;

  String? get posterUrl =>
      posterPath == null ? null : 'https://image.tmdb.org/t/p/w342$posterPath';

  static PersonCredit? fromTmdb(Map<String, dynamic> j, {bool crew = false}) {
    final id = j['id'] is num
        ? (j['id'] as num).toInt()
        : int.tryParse('${j['id']}');
    final title = (j['title'] ?? j['name'] ?? '').toString().trim();
    if (id == null || title.isEmpty) return null;
    final date = (j['release_date'] ?? j['first_air_date'] ?? '').toString();
    return PersonCredit(
      tmdbId: id,
      mediaType: j['media_type']?.toString() == 'tv' ? 'tv' : 'movie',
      title: title,
      year: date.length >= 4 ? int.tryParse(date.substring(0, 4)) : null,
      posterPath: j['poster_path']?.toString(),
      role: (crew ? j['job'] : j['character'])?.toString(),
      rating: j['vote_average'] is num
          ? (j['vote_average'] as num).toDouble()
          : null,
    );
  }
}

/// Título vindo da busca/descoberta do TMDB (filme ou série).
/// Na busca híbrida, filme/série que existe nos dois serviços
/// puxa daqui (cota folgada, título/sinopse pt-BR); anime e o
/// que o TMDB não tem continuam no Simkl.
class TmdbTitle {
  const TmdbTitle({
    required this.tmdbId,
    required this.mediaType, // movie | tv
    required this.title,
    this.originalTitle,
    this.year,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.rating,
    this.genres = const [],
    this.originalLanguage,
    this.country,
    this.popularity,
  });
  final int tmdbId;
  final String mediaType;
  final String title;
  final String? originalTitle;
  final int? year;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final double? rating;
  final List<String> genres;
  final String? originalLanguage;

  /// País de origem (ISO alpha-2 minúsculo): `origin_country`
  /// nas séries do TMDB. Alimenta o filtro de país da base
  /// local quando o Simkl está sem cota/rede.
  final String? country;
  final double? popularity;

  String? get posterUrl =>
      posterPath == null ? null : 'https://image.tmdb.org/t/p/w342$posterPath';
  String? get backdropUrl => backdropPath == null
      ? null
      : 'https://image.tmdb.org/t/p/w780$backdropPath';

  static const _genreNames = <int, String>{
    28: 'Action',
    12: 'Adventure',
    16: 'Animation',
    35: 'Comedy',
    80: 'Crime',
    99: 'Documentary',
    18: 'Drama',
    10751: 'Family',
    14: 'Fantasy',
    36: 'History',
    27: 'Horror',
    10402: 'Music',
    9648: 'Mystery',
    10749: 'Romance',
    878: 'Science Fiction',
    10770: 'TV Movie',
    53: 'Thriller',
    10752: 'War',
    37: 'Western',
    10759: 'Action',
    10762: 'Children',
    10763: 'News',
    10764: 'Reality',
    10765: 'Sci-Fi',
    10766: 'Soap',
    10767: 'Talk',
    10768: 'War',
  };

  static TmdbTitle? fromTmdb(Map<String, dynamic> j, {String? mediaType}) {
    final type = mediaType ?? j['media_type']?.toString();
    if (type != 'movie' && type != 'tv') return null;
    final id = j['id'] is num
        ? (j['id'] as num).toInt()
        : int.tryParse('${j['id']}');
    final title = (j['title'] ?? j['name'] ?? '').toString().trim();
    if (id == null || title.isEmpty) return null;
    final date = (j['release_date'] ?? j['first_air_date'] ?? '').toString();
    final overview = j['overview']?.toString().trim();
    return TmdbTitle(
      tmdbId: id,
      mediaType: type!,
      title: title,
      originalTitle: (j['original_title'] ?? j['original_name'])?.toString(),
      year: date.length >= 4 ? int.tryParse(date.substring(0, 4)) : null,
      overview: (overview == null || overview.isEmpty) ? null : overview,
      posterPath: j['poster_path']?.toString(),
      backdropPath: j['backdrop_path']?.toString(),
      rating: j['vote_average'] is num
          ? (j['vote_average'] as num).toDouble()
          : null,
      genres: [
        for (final g in (j['genre_ids'] as List?) ?? const [])
          if (_genreNames[g is num ? g.toInt() : -1] != null)
            _genreNames[g is num ? g.toInt() : -1]!,
      ],
      originalLanguage: j['original_language']?.toString(),
      country: switch (j['origin_country']) {
        final List list when list.isNotEmpty =>
          list.first.toString().toLowerCase(),
        final String s when s.isNotEmpty => s.toLowerCase(),
        _ => null,
      },
      popularity: j['popularity'] is num
          ? (j['popularity'] as num).toDouble()
          : null,
    );
  }
}

/// Resultado paginado de títulos TMDB.
class TmdbTitleResult {
  const TmdbTitleResult({
    this.titles = const [],
    this.totalPages = 1,
    this.totalResults,
  });
  final List<TmdbTitle> titles;
  final int totalPages;
  final int? totalResults;
}
