import 'dart:convert';

import 'app_version.dart';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Uma pessoa dos créditos (TMDB credits / AniList):
/// elenco traz [character] (papel na obra), equipe traz
/// [job] (direção, roteiro, produção...). Os dois nunca
/// se misturam no mesmo card — a hierarquia do Detalhe
/// (media_merge.dart) separa por isso.
class CastMember {
  const CastMember({
    required this.name,
    this.id,
    this.character,
    this.job,
    this.profilePath,
    this.photoUrlOverride,
  });
  final String name;
  final int? id; // id da pessoa no TMDB (filmografia)
  final String? character;
  final String? job; // função da equipe (Director, Writer...)
  final String? profilePath;
  final String? photoUrlOverride; // foto de outra fonte (AniList)

  /// Rótulo do card: equipe mostra a função (traduzida:
  /// o TMDB entrega "Director"/"Producer" em inglês e o
  /// card é pt-BR), elenco mostra "como X" (papel), sem
  /// papel não mostra nada.
  String? get roleLabel {
    final j = job?.trim();
    if (j != null && j.isNotEmpty) {
      const translated = {
        'director': 'Diretor',
        'series director': 'Diretor',
        'creator': 'Criação',
        'original creator': 'Criação',
        'writer': 'Roteirista',
        'screenplay': 'Roteirista',
        'teleplay': 'Roteirista',
        'story': 'Roteirista',
        'novel': 'Autor da obra',
        'producer': 'Produtor',
        'executive producer': 'Produtor executivo',
        'director of photography': 'Diretor de fotografia',
        'cinematography': 'Diretor de fotografia',
        'editor': 'Editor',
        'original music composer': 'Compositor',
        'music': 'Compositor',
      };
      return translated[j.toLowerCase()] ?? j;
    }
    final c = character?.trim();
    if (c != null && c.isNotEmpty) return 'como $c';
    return null;
  }

  /// Foto pequena (w185) por leveza na TV de 1 GB.
  String? get photoUrl =>
      photoUrlOverride ??
      (profilePath == null
          ? null
          : 'https://image.tmdb.org/t/p/w185$profilePath');

  factory CastMember.fromTmdb(Map<String, dynamic> j) {
    String? text(dynamic v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    return CastMember(
      name: j['name']?.toString() ?? '',
      id: j['id'] is num
          ? (j['id'] as num).toInt()
          : int.tryParse('${j['id']}'),
      character: text(j['character']),
      job: text(j['job']),
      profilePath: j['profile_path']?.toString(),
    );
  }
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
    this.providerId,
    this.displayPriority,
  });
  final String name;
  final String? logoPath;
  final String kind; // flatrate|free|ads|rent|buy

  /// Id do serviço no TMDB (`provider_id`): é o que abre a
  /// página do streaming (discover com with_watch_providers).
  /// Null só em dado antigo/sem id — aí o ícone não é clicável.
  final int? providerId;

  /// Prioridade de exibição do TMDB na região (menor = antes).
  final int? displayPriority;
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

/// Um episódio de temporada vindo do TMDB
/// (GET /tv/{id}/season/{n}): foto/sinopse pra enriquecer a
/// lista do Simkl — numeração e marcação continuam Simkl.
class TmdbEpisodeInfo {
  const TmdbEpisodeInfo({
    required this.season,
    required this.episode,
    this.id,
    this.name,
    this.overview,
    this.stillPath,
    this.airDate,
    this.runtime,
  });
  final int season;
  final int episode;
  final int? id; // id do episódio no TMDB
  final String? name;
  final String? overview;
  final String? stillPath;
  final DateTime? airDate;
  final int? runtime; // minutos

  /// Foto do episódio em w300 (leveza na TV de 1 GB).
  String? get stillUrl =>
      stillPath == null ? null : 'https://image.tmdb.org/t/p/w300$stillPath';

  static TmdbEpisodeInfo? fromTmdb(
    Map<String, dynamic> j, {
    int? fallbackSeason,
  }) {
    int? intOf(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    final episode = intOf(j['episode_number']);
    if (episode == null) return null;
    final name = j['name']?.toString().trim();
    final overview = j['overview']?.toString().trim();
    return TmdbEpisodeInfo(
      season: intOf(j['season_number']) ?? fallbackSeason ?? 1,
      episode: episode,
      id: intOf(j['id']),
      name: (name == null || name.isEmpty) ? null : name,
      overview: (overview == null || overview.isEmpty) ? null : overview,
      stillPath: j['still_path']?.toString(),
      airDate: DateTime.tryParse(j['air_date']?.toString() ?? ''),
      runtime: intOf(j['runtime']),
    );
  }
}

/// Extras do TMDB que o Simkl não entrega: sinopse localizada e elenco.
/// O Simkl não tem traduções nem elenco na API (verificado na doc e ao
/// vivo); a rede/plataforma ele entrega no campo `network`.
class TmdbExtras {
  const TmdbExtras({
    this.overview,
    this.cast = const [],
    this.crew = const [],
    this.galleryUrls = const [],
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
    this.posterPath,
    this.backdropPath,
    this.genres = const [],
    this.originalTitle,
    this.altTitles = const [],
    this.voteAverage,
    this.voteCount,
    this.runtime,
    this.status,
    this.year,
    this.certification,
  });
  final String? overview;
  final List<CastMember> cast;

  /// Equipe principal (direção/roteiro/produção/fotografia/
  /// montagem/trilha) — a hierarquia e os tetos por grupo
  /// moram em media_merge.dart (`hierarchicalCredits`).
  final List<CastMember> crew;

  /// Artes da galeria do Detalhe (TMDB images: backdrops
  /// depois pôsteres, melhores votadas primeiro).
  final List<String> galleryUrls;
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

  /// Capa/gêneros/alternativos/nota do TMDB pra página
  /// unificada completar o que a fonte de abertura não tem.
  final String? posterPath;
  final String? backdropPath;
  final List<String> genres;
  final String? originalTitle;
  final List<String> altTitles;
  final double? voteAverage;
  final int? voteCount;
  final int? runtime;
  final String? status;
  final int? year;

  /// Classificação etária crua da fonte (release_dates no
  /// filme, content_ratings na série), preferindo o país
  /// pedido e caindo pro US: selo do card/Detalhe sem
  /// depender do Simkl trazer certification.
  final String? certification;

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
    String certificationCountry = 'BR',
  }) async {
    final kind = kindOf(endpointType, animeType: animeType);
    final data = await _get(kind, tmdbId, language);
    return data == null
        ? null
        : parse(data, kind: kind, certificationCountry: certificationCountry);
  }

  /// IDs externos (imdb/tvdb) pra pedir fontes quando o
  /// Simkl não traz imdb/kitsu/mal.
  Future<Map<String, String>> externalIds(
    String endpointType,
    String tmdbId, {
    String? animeType,
  }) async {
    final kind = kindOf(endpointType, animeType: animeType);
    final data = await _getJson('$kind/$tmdbId/external_ids');
    return data == null ? const {} : parseExternalIds(data);
  }

  /// Ponte inversa: título aberto por outra fonte (Simkl,
  /// AniList, extensão) sem id TMDB, mas com IMDb — acha o
  /// id TMDB pra sinopse localizada/elenco entrarem na
  /// página unificada. Só aceita a rota do tipo certo
  /// (filme não vira série de mesmo IMDb por engano: o
  /// /find separa movie_results de tv_results).
  /// Ponte IMDb→TMDB cacheada em memória: carrossel de
  /// recomendados resolve vários itens de uma vez e revisitar
  /// o Detalhe não repete a chamada por título.
  static final _findByImdbCache = <String, String?>{};

  static void clearFindByImdbCacheForTest() => _findByImdbCache.clear();

  Future<String?> findTmdbIdByImdb(
    String endpointType,
    String imdbId, {
    String? animeType,
  }) async {
    if (!imdbId.startsWith('tt')) return null;
    final kind = kindOf(endpointType, animeType: animeType);
    final key = '$kind|$imdbId';
    if (_findByImdbCache.containsKey(key)) return _findByImdbCache[key];
    final data = await _getJson(
      'find/$imdbId',
      params: {'external_source': 'imdb_id'},
    );
    final found = data == null ? null : parseFindByImdb(data, kind);
    // Falha de rede (data null) não vira negativo permanente.
    if (data != null) _findByImdbCache[key] = found;
    return found;
  }

  static String? parseFindByImdb(Map<String, dynamic> j, String kind) {
    final results = j[kind == 'movie' ? 'movie_results' : 'tv_results'];
    if (results is! List || results.isEmpty) return null;
    final first = results.first;
    if (first is! Map) return null;
    final id = first['id'];
    return id == null ? null : '$id';
  }

  static Map<String, String> parseExternalIds(Map<String, dynamic> j) => {
    if ((j['imdb_id']?.toString() ?? '').startsWith('tt'))
      'imdb': j['imdb_id'].toString(),
    if (j['tvdb_id'] != null) 'tvdb': '${j['tvdb_id']}',
  };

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
        'append_to_response':
            'credits,watch/providers,keywords,alternative_titles,images,'
            '${kind == 'movie' ? 'release_dates' : 'content_ratings'}',
        // Galeria: arte no idioma da pessoa + inglês + sem
        // texto (null) — sem isto o TMDB filtra as images
        // pelo language e a galeria vem quase vazia.
        'include_image_language': '${language.split('-').first},en,null',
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

  /// Classificação etária de um título, consulta leve (só o
  /// append de release_dates/content_ratings): é o que faz o
  /// selo aparecer no card da grade/carrossel sem abrir o
  /// Detalhe, quando a lista do Simkl não trouxe
  /// certification. Cache em memória por país+tipo+id e
  /// deduplicação em voo — grade inteira enriquecendo atrás
  /// não repete chamada do mesmo título. Falha = null, sem
  /// gravar negativo (rede volta, tenta de novo).
  static final _certificationCache = <String, String?>{};
  static final _certificationInFlight = <String, Future<String?>>{};

  static void clearCertificationCacheForTest() {
    _certificationCache.clear();
    _certificationInFlight.clear();
  }

  Future<String?> certification(
    String endpointType,
    String tmdbId, {
    String country = 'BR',
    String? animeType,
  }) {
    final kind = kindOf(endpointType, animeType: animeType);
    final key = '${country.toUpperCase()}|$kind|$tmdbId';
    if (_certificationCache.containsKey(key)) {
      return Future.value(_certificationCache[key]);
    }
    return _certificationInFlight.putIfAbsent(key, () async {
      try {
        final data = await _getJson(
          '$kind/$tmdbId',
          params: {
            'append_to_response': kind == 'movie'
                ? 'release_dates'
                : 'content_ratings',
          },
        );
        if (data == null) return null;
        final cert = parseCertification(data, kind: kind, country: country);
        _certificationCache[key] = cert;
        return cert;
      } catch (_) {
        return null;
      } finally {
        _certificationInFlight.remove(key);
      }
    });
  }

  /// Lê a classificação do JSON do TMDB: filme em
  /// `release_dates.results[].release_dates[].certification`,
  /// série em `content_ratings.results[].rating`. Prefere o
  /// país pedido, depois US, depois qualquer código
  /// reconhecível — código vazio/NR/não-classificado não
  /// entra (guardar "NR" travaria o enriquecimento futuro e
  /// não vira selo nenhum).
  static String? parseCertification(
    Map<String, dynamic> j, {
    required String kind,
    String country = 'BR',
  }) {
    bool usable(String? raw) {
      final c = raw?.trim().toUpperCase() ?? '';
      if (c.isEmpty || c == 'NR' || c == 'NOT RATED' || c == 'UNRATED') {
        return false;
      }
      return c.contains(RegExp(r'[0-9]')) ||
          const {'L', 'G', 'PG', 'R', 'TV-G', 'TV-PG', 'TV-MA'}.contains(c);
    }

    final byCountry = <String, String>{};
    if (kind == 'movie') {
      final results =
          ((j['release_dates'] as Map?)?['results'] as List?) ?? const [];
      for (final e in results.whereType<Map>()) {
        final cc = e['iso_3166_1']?.toString().toUpperCase();
        if (cc == null) continue;
        for (final d
            in ((e['release_dates'] as List?) ?? const []).whereType<Map>()) {
          final cert = d['certification']?.toString().trim();
          if (usable(cert)) {
            byCountry.putIfAbsent(cc, () => cert!);
            break;
          }
        }
      }
    } else {
      final results =
          ((j['content_ratings'] as Map?)?['results'] as List?) ?? const [];
      for (final e in results.whereType<Map>()) {
        final cc = e['iso_3166_1']?.toString().toUpperCase();
        final rating = e['rating']?.toString().trim();
        if (cc != null && usable(rating)) {
          byCountry.putIfAbsent(cc, () => rating!);
        }
      }
    }
    return byCountry[country.toUpperCase()] ??
        byCountry['US'] ??
        byCountry.values.firstOrNull;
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
    List<String> extraGenres = const [],
    int? year,
    bool yearIsDecade = false,
    String country = 'all',
    List<String> extraCountries = const [],
    String network = 'all',
    String sort = 'popular-this-month',
    double? minRating,
    int? ageRating,
    int page = 1,
    String language = 'pt-BR',
    String? nameTranslation,
    int? keywordId,
    bool adultOptIn = false,
  }) async {
    // Faixa etária na fonte: certificação BR exata (L/10/12/
    // 14/16/18) do discover; 18 também libera include_adult.
    // Sem isso a lista vinha sem classificação e o corte local
    // esvaziava a grade (22/12/2026).
    final params = <String, String>{
      'page': '$page',
      'include_adult': ageRating == 18 || adultOptIn ? 'true' : 'false',
      if (ageRating != null) ...{
        'certification_country': 'BR',
        'certification': ageRating == 0 ? 'L' : '$ageRating',
      },
    };
    // Filtro "Localizado": só obras com tradução de nome
    // naquele locale (ex.: pt-BR). É pista de localização,
    // não garantia de dublagem — a descrição do filtro diz.
    if (nameTranslation != null && nameTranslation.isNotEmpty) {
      params['with_name_translation'] = nameTranslation;
    }
    // Palavra-chave mesclada ao tema (Leandro, 30/12/2026):
    // a perna TMDB da grade unida, com os mesmos filtros
    // híbridos das outras pernas.
    if (keywordId != null) params['with_keywords'] = '$keywordId';
    // Gêneros somados: vírgula no with_genres é E no TMDB
    // (Romance + Comédia = os dois). Sem mapa pra algum,
    // null e quem chama cai pro Simkl + corte local.
    final wantedGenres = [
      if (genre != 'all') genre,
      for (final g in extraGenres)
        if (g != 'all' && g != genre) g,
    ];
    if (wantedGenres.isNotEmpty) {
      final ids = <int>[];
      for (final g in wantedGenres) {
        final id = (kind == 'movie' ? _movieGenreIds : _tvGenreIds)[g];
        if (id == null) return null;
        ids.add(id);
      }
      params['with_genres'] = ids.join(',');
    }
    if (year != null) {
      final from = yearIsDecade ? year : year;
      final to = yearIsDecade ? year + 9 : year;
      final field = kind == 'movie' ? 'primary_release_date' : 'first_air_date';
      params['$field.gte'] = '$from-01-01';
      params['$field.lte'] = '$to-12-31';
    }
    // Países somados: barra vertical no with_origin_country
    // é OU no TMDB (Coreia OU Japão); vírgula seria E.
    final wantedCountries = [
      if (country != 'all') country,
      for (final c in extraCountries)
        if (c != 'all' && c != country) c,
    ];
    if (wantedCountries.isNotEmpty) {
      params['with_origin_country'] = wantedCountries
          .map((c) => c.toUpperCase())
          .join('|');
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
    // "Mais recentes" é lançamento que já aconteceu: sem
    // teto, o TMDB lidera com 2027/2026 ainda não lançado e
    // quase nada atual aparece (Coreia do Sul, 22/12/2026).
    // Ano futuro escolhido de propósito continua valendo.
    if ((sort == 'release-date' || sort == 'release-date-asc') &&
        (year == null || year <= DateTime.now().year)) {
      final field = kind == 'movie' ? 'primary_release_date' : 'first_air_date';
      final now = DateTime.now();
      final today =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final existing = params['$field.lte'];
      if (existing == null || existing.compareTo(today) > 0) {
        params['$field.lte'] = today;
      }
    }
    params['sort_by'] = switch (sort) {
      'release-date' =>
        kind == 'movie' ? 'primary_release_date.desc' : 'first_air_date.desc',
      'release-date-asc' =>
        kind == 'movie' ? 'primary_release_date.asc' : 'first_air_date.asc',
      'rank' => 'vote_average.desc',
      'voted' => 'vote_count.desc',
      _ => 'popularity.desc',
    };
    if (sort == 'rank') params['vote_count.gte'] = '200';
    if (sort == 'release-date-asc') params['vote_count.gte'] = '50';
    final data = await _getJson(
      'discover/$kind',
      params: params,
      language: language,
    );
    if (data == null) return null;
    final result = parseTitleResult(data, mediaType: kind);
    if (ageRating == null) return result;
    // A consulta já filtrou pela certificação BR: carimba nos
    // itens pra faixa local reconhecer (lista não traz o campo).
    final cert = ageRating == 0 ? 'L' : '$ageRating';
    return TmdbTitleResult(
      titles: [for (final t in result.titles) t.withCertification(cert)],
      totalPages: result.totalPages,
      totalResults: result.totalResults,
    );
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

  /// Fileiras de descoberta da Home via TMDB (Leandro,
  /// 28/12/2026): cada uma é uma consulta discover com
  /// janela/ordenação próprias — em cartaz é janela de
  /// data, mais bem avaliados exige voto mínimo
  /// pra não liderar título obscuro com nota 10 de 3 votos,
  /// em exibição usa a data do episódio (air_date) da
  /// última semana e dorama é origem coreana + idioma
  /// coreano, sem animação/notícia/reality/talk (o TMDB
  /// não tem categoria "dorama": é filtro, dito na tela).
  static const homeCatalogRows = {
    'tmdb:now-playing',
    'tmdb:top-movies',
    'tmdb:top-tv',
    'tmdb:tv-airing',
    'tmdb:dorama-trending',
    'tmdb:dorama-airing',
  };

  static String homeCatalogKind(String row) =>
      row == 'tmdb:now-playing' || row == 'tmdb:top-movies' ? 'movie' : 'tv';

  /// Parâmetros puros/testáveis de cada fileira.
  static Map<String, String> homeCatalogParams(String row, {DateTime? now}) {
    final today = now ?? DateTime.now();
    String day(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final params = <String, String>{
      'page': '1',
      'include_adult': 'false',
      'sort_by': 'popularity.desc',
    };
    switch (row) {
      case 'tmdb:now-playing':
        params['primary_release_date.gte'] = day(
          today.subtract(const Duration(days: 45)),
        );
        params['primary_release_date.lte'] = day(today);
      case 'tmdb:top-movies':
        params['sort_by'] = 'vote_average.desc';
        params['vote_count.gte'] = '500';
      case 'tmdb:top-tv':
        params['sort_by'] = 'vote_average.desc';
        params['vote_count.gte'] = '500';
        params['without_genres'] = '16,10763,10764,10767';
      case 'tmdb:tv-airing':
        params['air_date.gte'] = day(today.subtract(const Duration(days: 7)));
        params['air_date.lte'] = day(today);
        params['without_genres'] = '16,10763,10764,10767';
      case 'tmdb:dorama-trending' || 'tmdb:dorama-airing':
        params['with_origin_country'] = 'KR';
        params['with_original_language'] = 'ko';
        params['without_genres'] = '16,10763,10764,10767';
        if (row == 'tmdb:dorama-airing') {
          params['air_date.gte'] = day(today.subtract(const Duration(days: 7)));
          params['air_date.lte'] = day(today);
        } else {
          params['first_air_date.lte'] = day(today);
        }
      default:
        throw ArgumentError.value(row, 'row', 'fileira TMDB desconhecida');
    }
    return params;
  }

  Future<TmdbTitleResult> homeCatalog(
    String row, {
    String language = 'pt-BR',
  }) async {
    final kind = homeCatalogKind(row);
    final data = await _getJson(
      'discover/$kind',
      params: homeCatalogParams(row),
      language: language,
    );
    if (data == null) return const TmdbTitleResult();
    return parseTitleResult(data, mediaType: kind);
  }

  /// Serviços de streaming da região (categoria/carrossel de
  /// streamings da Home): watch/providers/movie + tv mesclados
  /// sem duplicar por id, ordenados pela prioridade de
  /// exibição do TMDB na região. Quando a resposta indica o
  /// tipo de monetização, só entra flatrate/free/ads (aluguel
  /// e compra não são streaming); sem essa indicação, entra
  /// tudo como flatrate — a lista do TMDB já é de serviços.
  Future<List<WatchProviderInfo>> watchProviders({
    String region = 'BR',
    String language = 'pt-BR',
  }) async {
    final responses = await Future.wait([
      for (final kind in const ['movie', 'tv'])
        _getJson(
          'watch/providers/$kind',
          params: {'watch_region': region},
          language: language,
        ),
    ]);
    return parseWatchProviders(responses, region: region);
  }

  /// Parse+mescla das respostas de watch/providers (filme e
  /// série): dedupe por provider_id (sem id, pelo nome),
  /// ficando a menor prioridade e o logo que existir.
  static List<WatchProviderInfo> parseWatchProviders(
    Iterable<dynamic> responses, {
    String region = 'BR',
  }) {
    int? intOf(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    const streamingKinds = ['flatrate', 'free', 'ads'];
    final byKey = <String, WatchProviderInfo>{};
    for (final response in responses) {
      final results = response is Map
          ? response['results']
          : response is List
          ? response
          : null;
      for (final e in ((results as List?) ?? const []).whereType<Map>()) {
        final j = e.cast<String, dynamic>();
        final name = (j['provider_name'] ?? j['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        // Monetização só filtra quando a API a indica
        // (monetization_types: lista, ou monetization_type).
        final rawKinds = j['monetization_types'] ?? j['monetization_type'];
        final kinds = switch (rawKinds) {
          final List list => [for (final k in list) '$k'.toLowerCase()],
          final String s when s.isNotEmpty => [s.toLowerCase()],
          _ => const <String>[],
        };
        final kind = kinds.isEmpty
            ? 'flatrate'
            : streamingKinds.where(kinds.contains).firstOrNull;
        if (kind == null) continue; // só rent/buy: fora
        final id = intOf(j['provider_id'] ?? j['id']);
        final priorities = (j['display_priorities'] as Map?)
            ?.cast<String, dynamic>();
        final priority =
            intOf(priorities?[region]) ?? intOf(j['display_priority']);
        final info = WatchProviderInfo(
          name: name,
          logoPath: j['logo_path']?.toString(),
          kind: kind,
          providerId: id,
          displayPriority: priority,
        );
        final key = id != null ? 'id:$id' : 'name:${name.toLowerCase()}';
        final existing = byKey[key];
        if (existing == null) {
          byKey[key] = info;
        } else {
          // Mesmo serviço nos dois lados: menor prioridade,
          // logo de quem tiver, flatrate vence free/ads.
          final keepPriority = switch ((
            existing.displayPriority,
            info.displayPriority,
          )) {
            (final int a, final int b) => a < b ? a : b,
            (final int a, null) => a,
            (null, final int b) => b,
            _ => null,
          };
          byKey[key] = WatchProviderInfo(
            name: existing.name,
            logoPath: existing.logoPath ?? info.logoPath,
            kind: existing.kind == 'flatrate' ? existing.kind : info.kind,
            providerId: existing.providerId ?? info.providerId,
            displayPriority: keepPriority,
          );
        }
      }
    }
    final out = byKey.values.toList()
      ..sort((a, b) {
        final pa = a.displayPriority;
        final pb = b.displayPriority;
        if (pa != null && pb != null && pa != pb) return pa.compareTo(pb);
        if (pa != null && pb == null) return -1;
        if (pa == null && pb != null) return 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return out;
  }

  /// Títulos de um serviço de streaming (página do serviço):
  /// discover com with_watch_providers na região, só
  /// flatrate/free/ads. [kind]: movie | tv | all (all mescla
  /// filme+série da mesma página, ordenado). [sort]:
  /// popularity | release (lançamento, mais novo primeiro).
  Future<TmdbTitleResult> providerTitles(
    int providerId, {
    String kind = 'all',
    String sort = 'popularity',
    int page = 1,
    String language = 'pt-BR',
    String region = 'BR',
  }) async {
    final normalizedKind = switch (kind) {
      'movie' || 'movies' => 'movie',
      'tv' || 'series' => 'tv',
      'all' => 'all',
      _ => throw ArgumentError.value(kind, 'kind', 'use movie, tv ou all'),
    };
    final byRelease = switch (sort) {
      'popularity' || 'popularity.desc' => false,
      'release' || 'release-date' || 'release_date' => true,
      _ => throw ArgumentError.value(sort, 'sort', 'use popularity ou release'),
    };
    Future<TmdbTitleResult> fetch(String k) async {
      final data = await _getJson(
        'discover/$k',
        params: {
          'with_watch_providers': '$providerId',
          'watch_region': region,
          'with_watch_monetization_types': 'flatrate|free|ads',
          'sort_by': byRelease
              ? (k == 'movie'
                    ? 'primary_release_date.desc'
                    : 'first_air_date.desc')
              : 'popularity.desc',
          'page': '$page',
          'include_adult': 'false',
        },
        language: language,
      );
      if (data == null) return const TmdbTitleResult();
      return parseTitleResult(data, mediaType: k);
    }

    if (normalizedKind != 'all') return fetch(normalizedKind);
    final results = await Future.wait([fetch('movie'), fetch('tv')]);
    return mergeTitleResults(results, byRelease: byRelease);
  }

  /// Mescla resultados filme+série sem duplicar (tipo+id) e
  /// ordena: popularidade desc, ou lançamento desc (data,
  /// depois popularidade). totalPages = maior dos lados.
  static TmdbTitleResult mergeTitleResults(
    Iterable<TmdbTitleResult> results, {
    bool byRelease = false,
  }) {
    final seen = <String>{};
    final titles = <TmdbTitle>[];
    var totalPages = 1;
    int? totalResults;
    for (final r in results) {
      if (r.totalPages > totalPages) totalPages = r.totalPages;
      if (r.totalResults != null) {
        totalResults = (totalResults ?? 0) + r.totalResults!;
      }
      for (final t in r.titles) {
        if (seen.add('${t.mediaType}:${t.tmdbId}')) titles.add(t);
      }
    }
    titles.sort((a, b) {
      if (byRelease) {
        final da = a.releaseDate;
        final db = b.releaseDate;
        if (da != null && db != null && da != db) return db.compareTo(da);
        if (da != null && db == null) return -1;
        if (da == null && db != null) return 1;
      }
      return (b.popularity ?? 0).compareTo(a.popularity ?? 0);
    });
    return TmdbTitleResult(
      titles: titles,
      totalPages: totalPages,
      totalResults: totalResults,
    );
  }

  /// Recomendados do TMDB p/ um título (mescla com os do
  /// Simkl no Detalhe, sem repetir). [endpointType]:
  /// movies | tv | anime (anime mora em tv, filme de anime
  /// em movie via [animeType] — ver [kindOf]).
  Future<TmdbTitleResult> recommendations(
    String endpointType,
    String tmdbId, {
    int page = 1,
    String language = 'pt-BR',
    String? animeType,
  }) => relatedTitles(
    endpointType,
    tmdbId,
    relation: 'recommendations',
    page: page,
    language: language,
    animeType: animeType,
  );

  /// Similares do TMDB p/ um título. Mesma assinatura de
  /// [recommendations].
  Future<TmdbTitleResult> similar(
    String endpointType,
    String tmdbId, {
    int page = 1,
    String language = 'pt-BR',
    String? animeType,
  }) => relatedTitles(
    endpointType,
    tmdbId,
    relation: 'similar',
    page: page,
    language: language,
    animeType: animeType,
  );

  /// Recomendados/similares numa chamada só de código:
  /// GET /{movie|tv}/{id}/recommendations|similar. A ordem
  /// é a do TMDB (relevância dele), sem reordenar aqui.
  Future<TmdbTitleResult> relatedTitles(
    String endpointType,
    String tmdbId, {
    String relation = 'recommendations',
    int page = 1,
    String language = 'pt-BR',
    String? animeType,
  }) async {
    if (relation != 'recommendations' && relation != 'similar') {
      throw ArgumentError.value(
        relation,
        'relation',
        'use recommendations ou similar',
      );
    }
    final kind = kindOf(endpointType, animeType: animeType);
    final data = await _getJson(
      '$kind/$tmdbId/$relation',
      params: {'page': '$page'},
      language: language,
    );
    if (data == null) return const TmdbTitleResult();
    return parseTitleResult(data, mediaType: kind);
  }

  /// Episódios de uma temporada (foto/sinopse do TMDB por
  /// cima da lista do Simkl). Temporada 0 = especiais.
  Future<List<TmdbEpisodeInfo>> seasonEpisodes(
    String tmdbId,
    int season, {
    String language = 'pt-BR',
  }) async {
    if (season < 0) {
      throw ArgumentError.value(season, 'season', 'não pode ser negativa');
    }
    final data = await _getJson(
      'tv/$tmdbId/season/$season',
      language: language,
    );
    if (data == null) return const [];
    return parseSeasonEpisodes(data, fallbackSeason: season);
  }

  /// Temporadas declaradas da série (season_number), sem a
  /// temporada 0 de especiais quando há temporadas normais.
  Future<List<int>> tvSeasonNumbers(String tmdbId) async {
    final data = await _getJson('tv/$tmdbId');
    if (data == null) return const [];
    return parseSeasonNumbers(data);
  }

  static List<int> parseSeasonNumbers(Map<String, dynamic> j) {
    final seasons = <int>[
      for (final e in ((j['seasons'] as List?) ?? const []).whereType<Map>())
        if (e['season_number'] is num) (e['season_number'] as num).toInt(),
    ]..sort();
    final normal = seasons.where((n) => n > 0).toList();
    return normal.isNotEmpty ? normal : seasons;
  }

  /// Todos os episódios de todas as temporadas (Detalhe de
  /// origem TMDB sem Simkl: episódios vêm daqui).
  Future<List<TmdbEpisodeInfo>> allEpisodes(
    String tmdbId, {
    String language = 'pt-BR',
  }) async {
    final seasons = await tvSeasonNumbers(tmdbId);
    if (seasons.isEmpty) {
      return seasonEpisodes(tmdbId, 1, language: language);
    }
    final perSeason = await Future.wait([
      for (final season in seasons)
        seasonEpisodes(
          tmdbId,
          season,
          language: language,
        ).catchError((_) => const <TmdbEpisodeInfo>[]),
    ]);
    return [for (final eps in perSeason) ...eps];
  }

  static List<TmdbEpisodeInfo> parseSeasonEpisodes(
    Map<String, dynamic> j, {
    int? fallbackSeason,
  }) {
    final season = j['season_number'] is num
        ? (j['season_number'] as num).toInt()
        : fallbackSeason;
    final out = <TmdbEpisodeInfo>[
      for (final e in ((j['episodes'] as List?) ?? const []).whereType<Map>())
        ?TmdbEpisodeInfo.fromTmdb(
          e.cast<String, dynamic>(),
          fallbackSeason: season,
        ),
    ]..sort((a, b) => a.episode.compareTo(b.episode));
    return out;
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

  static TmdbExtras parse(
    Map<String, dynamic> j, {
    String? kind,
    String certificationCountry = 'BR',
  }) {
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
              providerId: e['provider_id'] is num
                  ? (e['provider_id'] as num).toInt()
                  : int.tryParse('${e['provider_id'] ?? ''}'),
              displayPriority: e['display_priority'] is num
                  ? (e['display_priority'] as num).toInt()
                  : int.tryParse('${e['display_priority'] ?? ''}'),
            ),
    ];
    final kw = (j['keywords'] as Map?)?.cast<String, dynamic>() ?? const {};
    final tagline = j['tagline']?.toString().trim();
    List<TmdbRef> refs(dynamic list) => [
      for (final e in ((list as List?) ?? const []).whereType<Map>())
        if (TmdbRef.fromTmdb(e.cast<String, dynamic>()) != null)
          TmdbRef.fromTmdb(e.cast<String, dynamic>())!,
    ];
    final crewMaps = ((credits['crew'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    final crew = crewMaps.where((e) => e['job'] == 'Director').toList();
    // Equipe da hierarquia do Detalhe: só as funções que
    // ganham grupo (direção/roteiro/produção/fotografia/
    // montagem/trilha), sem repetir pessoa+função. Tetos
    // por grupo são do agrupamento (media_merge.dart).
    const crewJobs = {
      'Director',
      'Series Director',
      'Writer',
      'Screenplay',
      'Story',
      'Teleplay',
      'Novel',
      'Producer',
      'Executive Producer',
      'Co-Producer',
      'Director of Photography',
      'Editor',
      'Original Music Composer',
      'Music',
    };
    final seenCrew = <String>{};
    final crewMembers = <CastMember>[
      for (final e in crewMaps)
        if (crewJobs.contains(e['job']) &&
            seenCrew.add('${e['id'] ?? e['name']}|${e['job']}'.toLowerCase()))
          CastMember.fromTmdb(e),
    ].where((c) => c.name.isNotEmpty).toList();
    // Galeria (images): backdrops e pôsteres melhores
    // votados primeiro; decode é limitado na tela
    // (cacheWidth), aqui só a URL no tamanho de exibição.
    List<String> galleryOf(String key, String size, int take) {
      final images =
          (((j['images'] as Map?)?[key]) as List?)?.whereType<Map>().toList() ??
          <Map>[];
      images.sort((a, b) {
        double vote(Map m) => m['vote_average'] is num
            ? (m['vote_average'] as num).toDouble()
            : 0;
        final byVote = vote(b).compareTo(vote(a));
        if (byVote != 0) return byVote;
        int count(Map m) =>
            m['vote_count'] is num ? (m['vote_count'] as num).toInt() : 0;
        return count(b).compareTo(count(a));
      });
      return [
        for (final e in images.take(take))
          if (e['file_path'] != null)
            'https://image.tmdb.org/t/p/$size${e['file_path']}',
      ];
    }

    final galleryUrls = [
      ...galleryOf('backdrops', 'w780', 8),
      ...galleryOf('posters', 'w500', 8),
    ];
    final collectionMap = (j['belongs_to_collection'] as Map?)
        ?.cast<String, dynamic>();
    final localized = (j['title'] ?? j['name'])?.toString().trim();
    return TmdbExtras(
      overview: (overview == null || overview.isEmpty) ? null : overview,
      cast: cast,
      crew: crewMembers,
      galleryUrls: galleryUrls,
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
      posterPath: j['poster_path']?.toString(),
      backdropPath: j['backdrop_path']?.toString(),
      genres: names(j['genres']),
      originalTitle: (j['original_title'] ?? j['original_name'])
          ?.toString()
          .trim(),
      altTitles: names(
        ((j['alternative_titles'] as Map?)?['titles'] ??
            (j['alternative_titles'] as Map?)?['results']),
      ),
      voteAverage: j['vote_average'] is num
          ? (j['vote_average'] as num).toDouble()
          : null,
      voteCount: j['vote_count'] is num
          ? (j['vote_count'] as num).toInt()
          : null,
      runtime: j['runtime'] is num
          ? (j['runtime'] as num).toInt()
          : ((j['episode_run_time'] as List?)?.firstOrNull is num
                ? ((j['episode_run_time'] as List).first as num).toInt()
                : null),
      status: j['status']?.toString(),
      year: () {
        final d = (j['release_date'] ?? j['first_air_date'] ?? '').toString();
        return d.length >= 4 ? int.tryParse(d.substring(0, 4)) : null;
      }(),
      certification: parseCertification(
        j,
        kind: kind ?? (j.containsKey('release_dates') ? 'movie' : 'tv'),
        country: certificationCountry,
      ),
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
    this.originalTitle,
    this.genres = const [],
  });
  final int tmdbId;
  final String mediaType;
  final String title;

  /// Título original: filtro "Localizado" da página do ator.
  final String? originalTitle;

  /// Gêneros do genre_ids (mesmo mapa do TmdbTitle): a grade
  /// do ator/emissora filtra por gênero igual ao Descobrir.
  final List<String> genres;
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
      originalTitle: (j['original_title'] ?? j['original_name'])?.toString(),
      genres: [
        for (final g in (j['genre_ids'] as List?) ?? const [])
          if (TmdbTitle._genreNames[g is num ? g.toInt() : -1] != null)
            TmdbTitle._genreNames[g is num ? g.toInt() : -1]!,
      ],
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
    this.releaseDate,
    this.certification,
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

  /// Data de lançamento/estreia (ordenar filme+série
  /// mesclados por lançamento sem ficar só no ano).
  final DateTime? releaseDate;

  /// Certificação conhecida pela consulta (discover filtrado
  /// por faixa BR); a lista do TMDB não traz o campo por item.
  final String? certification;

  TmdbTitle withCertification(String cert) => TmdbTitle(
    tmdbId: tmdbId,
    mediaType: mediaType,
    title: title,
    originalTitle: originalTitle,
    year: year,
    overview: overview,
    posterPath: posterPath,
    backdropPath: backdropPath,
    rating: rating,
    genres: genres,
    originalLanguage: originalLanguage,
    country: country,
    popularity: popularity,
    releaseDate: releaseDate,
    certification: cert,
  );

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
      releaseDate: DateTime.tryParse(date),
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
