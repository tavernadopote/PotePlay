import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_version.dart';
import 'simkl.dart';
import 'tmdb.dart' show CastMember;

/// Usuário público da AniList (busca por nome, sem login).
class AniListUserRef {
  const AniListUserRef({required this.id, required this.name, this.avatarUrl});
  final int id;
  final String name;
  final String? avatarUrl;
}

/// Uma lista pública de um usuário da AniList: as de status
/// (Assistindo, Concluídos, Planejados…) e as personalizadas
/// que ele criou. Só perfil público; privado não abre sem
/// login do dono.
class AniListUserList {
  const AniListUserList({
    required this.name,
    required this.isCustom,
    required this.items,
  });
  final String name;
  final bool isCustom;
  final List<MediaItem> items;
}

/// AniList é a base principal de metadado de anime (tag que
/// o Simkl não serve, detalhe, relações/temporadas, listas
/// públicas); o rastreio continua no Simkl, pareado pelos
/// IDs (desenho em docs/anilist-base-anime.md, decisão do
/// Leandro 22/12/2026). Sem conta/chave; falha cai no Simkl.
/// Estado de rastreio de um anime na conta AniList.
class AniListEntry {
  const AniListEntry({
    this.status,
    this.progress = 0,
    this.score,
    this.updatedAt,
    this.createdAt,
  });
  final String? status; // CURRENT|PLANNING|COMPLETED|PAUSED|DROPPED|REPEATING
  final int progress;
  final int? score; // 0–100

  /// Última atualização / entrada na lista (epoch da
  /// AniList): é a atualização real do título pra ordem
  /// do Continuar/Minha Lista (01/01/2027) — sem ela,
  /// anime mexido na AniList não subia em lugar nenhum.
  final DateTime? updatedAt;
  final DateTime? createdAt;

  /// Carimbo de biblioteca: o mais recente dos dois.
  DateTime? get libraryAt {
    final a = updatedAt;
    final b = createdAt;
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  static DateTime? dateOfEpoch(dynamic v) {
    final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    if (n == null || n <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(n * 1000);
  }

  static AniListEntry fromJson(Map<String, dynamic> entry) => AniListEntry(
    status: entry['status']?.toString(),
    progress: (entry['progress'] as num?)?.toInt() ?? 0,
    score: (entry['score'] as num?)?.round(),
    updatedAt: dateOfEpoch(entry['updatedAt']),
    createdAt: dateOfEpoch(entry['createdAt']),
  );
}

/// Status do app (vocabulário Simkl) → AniList.
String? aniListStatusOf(String? appStatus) => switch (appStatus) {
  'watching' => 'CURRENT',
  'plantowatch' => 'PLANNING',
  'completed' => 'COMPLETED',
  'hold' => 'PAUSED',
  'dropped' => 'DROPPED',
  _ => null,
};

/// Status AniList → vocabulário do app.
String? appStatusOfAniList(String? status) => switch (status) {
  'CURRENT' || 'REPEATING' => 'watching',
  'PLANNING' => 'plantowatch',
  'COMPLETED' => 'completed',
  'PAUSED' => 'hold',
  'DROPPED' => 'dropped',
  _ => null,
};

/// Tag/tema do AniList (coleção pública): nome + se é adulta.
/// É o vocabulário inteiro que aparece no Detalhe (centenas:
/// Monster Girl, Nudity, Slapstick...) — o Descobrir busca
/// nele pra filtrar por qualquer uma, não só gênero.
class AniListTagRef {
  const AniListTagRef(this.name, {this.isAdult = false});
  final String name;
  final bool isAdult;
}

class AniListApi {
  AniListApi({http.Client? client, this.token})
    : _client = client ?? http.Client();

  final http.Client _client;

  /// Token do perfil (só rastreio/leitura privada). Catálogo
  /// público não usa e não precisa de login.
  final String? token;

  static const _endpoint = 'https://graphql.anilist.co';

  /// Gêneros que a AniList reconhece como `genre_in`. O resto
  /// vai como `tag_in` (tema), com o rótulo capitalizado.
  static const _genres = {
    'action',
    'adventure',
    'comedy',
    'drama',
    'ecchi',
    'fantasy',
    'hentai',
    'horror',
    'mahou shoujo',
    'mecha',
    'music',
    'mystery',
    'psychological',
    'romance',
    'sci-fi',
    'slice of life',
    'sports',
    'supernatural',
    'thriller',
  };

  static String _titleCase(String value) => value
      .trim()
      .split(RegExp(r'\s+'))
      .map(
        (w) => w.isEmpty
            ? w
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}',
      )
      .join(' ');

  /// Variáveis da consulta: gênero conhecido vai em
  /// `genre_in`, tema vai em `tag_in`; nunca os dois juntos
  /// (a AniList combinaria com E e esvaziaria o resultado).
  static Map<String, dynamic> variablesFor(
    String tag, {
    required int page,
    required String sort,
  }) {
    // Nome exato da coleção (Monster Girl, CGI, Sci-Fi &
    // Fantasy) vai como veio; só slug minúsculo (school,
    // slice-of-life) é capitalizado pro vocabulário AniList.
    final raw = tag.trim();
    final label = raw == raw.toLowerCase()
        ? _titleCase(raw.replaceAll('-', ' '))
        : raw;
    final isGenre = _genres.contains(label.toLowerCase());
    return {
      'page': page,
      'perPage': 50,
      'sort': [
        switch (sort) {
          'voted' || 'rank' => 'SCORE_DESC',
          'release-date' || 'release-date-asc' => 'START_DATE_DESC',
          _ => 'POPULARITY_DESC',
        },
      ],
      if (isGenre) 'genres': [label] else 'tags': [label],
      // Hentai: isAdult explícito (a AniList separa adulto por
      // essa flag; gênero sozinho pode misturar).
      if (label.toLowerCase() == 'hentai') 'isAdult': true,
    };
  }

  static const _query = r'''
query ($page: Int, $perPage: Int, $sort: [MediaSort], $genres: [String], $tags: [String], $isAdult: Boolean) {
  Page(page: $page, perPage: $perPage) {
    pageInfo { total hasNextPage }
    media(type: ANIME, sort: $sort, genre_in: $genres, tag_in: $tags, isAdult: $isAdult) {
      id
      idMal
      title { romaji english native }
      synonyms
      format
      status
      episodes
      duration
      seasonYear
      startDate { year }
      averageScore
      popularity
      genres
      countryOfOrigin
      isAdult
      description(asHtml: false)
      coverImage { large medium }
      bannerImage
      tags { name isAdult }
    }
  }
}
''';

  /// Uma página da tag. Falha de rede/HTTP vira exceção pra
  /// quem chama cair na base local com aviso — nunca lista
  /// inventada.
  Future<({List<MediaItem> items, bool hasMore, int? total})> tagPage(
    String tag, {
    int page = 1,
    String sort = 'popular-this-month',
  }) async {
    final res = await _client
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'User-Agent': 'PotePlay/$appVersion',
          },
          body: jsonEncode({
            'query': _query,
            'variables': variablesFor(tag, page: page, sort: sort),
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw StateError('AniList respondeu ${res.statusCode}');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (data is! Map) throw const FormatException('AniList sem dados');
    final errors = data['errors'];
    if (errors is List && errors.isNotEmpty) {
      throw StateError('AniList recusou a consulta da tag');
    }
    final pageJson = ((data['data'] as Map?)?['Page'] as Map?)
        ?.cast<String, dynamic>();
    if (pageJson == null) throw const FormatException('AniList sem página');
    final info = (pageJson['pageInfo'] as Map?)?.cast<String, dynamic>();
    final items = <MediaItem>[];
    for (final raw in (pageJson['media'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final item = mediaItemOfAniList(raw.cast<String, dynamic>(), tag: tag);
      if (item != null) items.add(item);
    }
    return (
      items: items,
      hasMore: info?['hasNextPage'] == true,
      total: (info?['total'] as num?)?.toInt(),
    );
  }

  /// Página só de anime adulto (faixa 18): isAdult=true na
  /// fonte, sem login/chave. Teto da AniList: profundidade
  /// de 5000 entradas (page × perPage).
  static List<AniListTagRef>? _tagCache;
  static Future<List<AniListTagRef>>? _tagFuture;

  /// Todas as tags do AniList (MediaTagCollection, público,
  /// sem login), cacheadas na sessão: é vocabulário estável,
  /// não vale repagar a chamada a cada abertura do painel.
  /// Falha de rede propaga — quem chama mostra o erro e o
  /// filtro de gêneros continua funcionando sem as tags.
  Future<List<AniListTagRef>> tagCollection() {
    final cached = _tagCache;
    if (cached != null) return Future.value(cached);
    return _tagFuture ??=
        _post('query { MediaTagCollection { name isAdult } }', const {})
            .then((data) {
              final tags = parseTagCollection(data);
              _tagCache = tags;
              return tags;
            })
            .whenComplete(() => _tagFuture = null);
  }

  static List<AniListTagRef> parseTagCollection(Map<String, dynamic> data) {
    final seen = <String>{};
    final out = <AniListTagRef>[];
    for (final raw in (data['MediaTagCollection'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final name = raw['name']?.toString().trim() ?? '';
      if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
      out.add(AniListTagRef(name, isAdult: raw['isAdult'] == true));
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  /// Página só de anime adulto (faixa 18): isAdult=true na
  /// fonte, sem login/chave, COM os outros filtros combinados
  /// (gênero/tag, formato, ano/década, nota, país) na mesma
  /// consulta — faixa 18 não descarta o resto do painel
  /// (Leandro, 01/01/2027: 2026 + 18 trazia outros anos).
  /// Teto da AniList: profundidade de 5000 entradas
  /// (page × perPage).
  Future<({List<MediaItem> items, bool hasMore, int? total})> adultPage({
    int page = 1,
    String sort = 'popular-this-month',
    String? genre,
    List<String> extraGenres = const [],
    String? tag,
    String? format,
    int? year,
    bool yearIsDecade = false,
    double? minRating,
    String? country,
    List<String> extraCountries = const [],
  }) => browsePage(
    page: page,
    sort: sort,
    genre: genre,
    extraGenres: extraGenres,
    tag: tag,
    format: format,
    year: year,
    yearIsDecade: yearIsDecade,
    minRating: minRating,
    country: country,
    extraCountries: extraCountries,
    adultOptIn: true,
    adultOnly: true,
  );

  /// Pareamento em lote MAL → AniList (selo de fontes do
  /// card, Leandro 22/12/2026): uma consulta por página da
  /// grade com `idMal_in`, em vez de uma por título. Só id
  /// e idMal na resposta — leve pra TV fraca e pro limite
  /// da AniList. Devolve malId → anilistId dos que existem;
  /// quem não volta não tem entrada AniList (ou sem MAL).
  Future<Map<int, int>> anilistIdsByMalIds(List<int> malIds) async {
    final wanted = malIds.where((id) => id > 0).toSet().toList();
    final out = <int, int>{};
    for (var i = 0; i < wanted.length; i += 50) {
      final chunk = wanted.sublist(
        i,
        i + 50 > wanted.length ? wanted.length : i + 50,
      );
      final data = await _post(
        r'''
query ($ids: [Int]) {
  Page(page: 1, perPage: 50) {
    media(idMal_in: $ids, type: ANIME) { id idMal }
  }
}
''',
        {'ids': chunk},
      );
      final media = (((data['Page'] as Map?)?['media']) as List?) ?? const [];
      for (final raw in media) {
        if (raw is! Map) continue;
        final id = (raw['id'] as num?)?.toInt();
        final idMal = (raw['idMal'] as num?)?.toInt();
        if (id != null && idMal != null) out[idMal] = id;
      }
    }
    return out;
  }

  Future<Map<String, dynamic>> _post(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final res = await _client
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'User-Agent': 'PotePlay/$appVersion',
            if (token != null && token!.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'query': query, 'variables': variables}),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 429) {
      throw StateError('AniList pediu uma pausa (limite de chamadas).');
    }
    if (res.statusCode != 200) {
      throw StateError('AniList respondeu ${res.statusCode}');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (data is! Map) throw const FormatException('AniList sem dados');
    final errors = data['errors'];
    if (errors is List && errors.isNotEmpty) {
      final msg = errors.first is Map
          ? (errors.first as Map)['message']?.toString() ?? ''
          : '';
      throw StateError(
        msg.toLowerCase().contains('private')
            ? 'Perfil privado na AniList: as listas dele não abrem '
                  'sem o login do dono.'
            : 'AniList recusou a consulta.',
      );
    }
    return ((data['data'] as Map?) ?? const {}).cast<String, dynamic>();
  }

  static const _mediaFields = '''
      id
      idMal
      type
      title { romaji english native }
      synonyms
      format
      status
      episodes
      duration
      seasonYear
      startDate { year }
      averageScore
      popularity
      genres
      countryOfOrigin
      isAdult
      description(asHtml: false)
      coverImage { large medium }
      bannerImage
      tags { name isAdult }
''';

  /// Campos enxutos das relações: card + identidade pra
  /// abrir o Detalhe depois. Sem sinopse/banner/sinônimos/
  /// tags de cada relacionado — numa TV de ~1 GB, relação
  /// é pôster e nome, o resto busca ao abrir. E `type`/
  /// `format` vêm sempre: relação da AniList mistura
  /// mangá e light novel (ADAPTATION aponta pra obra de
  /// leitura) e o PotePlay é só mídia de assistir.
  static const _relationFields = '''
      id
      idMal
      type
      title { romaji english native }
      format
      status
      episodes
      seasonYear
      startDate { year }
      averageScore
      genres
      isAdult
      coverImage { large medium }
''';

  /// Busca usuários públicos pelo nome (sem login/chave).
  /// É a porta pras listas: a AniList não busca nome de
  /// lista entre todos os usuários, só abre as listas de
  /// um usuário conhecido.
  Future<List<AniListUserRef>> searchUsers(String query) async {
    final data = await _post(
      '''
query (\$search: String) {
  Page(page: 1, perPage: 25) {
    users(search: \$search, sort: SEARCH_MATCH) {
      id
      name
      avatar { large medium }
    }
  }
}
''',
      {'search': query.trim()},
    );
    final users = (((data['Page'] as Map?)?['users']) as List?) ?? const [];
    return [
      for (final raw in users)
        if (raw is Map &&
            raw['id'] is num &&
            '${raw['name']}'.trim().isNotEmpty)
          AniListUserRef(
            id: (raw['id'] as num).toInt(),
            name: '${raw['name']}'.trim(),
            avatarUrl:
                ((raw['avatar'] as Map?)?['large'] ??
                        (raw['avatar'] as Map?)?['medium'])
                    ?.toString(),
          ),
    ];
  }

  /// Listas públicas de anime de um usuário: status +
  /// personalizadas, numa chamada só (MediaListCollection).
  /// Sem login; perfil privado volta erro explicado.
  Future<List<AniListUserList>> userLists(String userName) async {
    final data = await _post(
      '''
query (\$userName: String) {
  MediaListCollection(userName: \$userName, type: ANIME, chunk: 1, perChunk: 500) {
    lists {
      name
      isCustomList
      entries {
        status
        progress
        updatedAt
        createdAt
        media {
$_mediaFields
        }
      }
    }
  }
}
''',
      {'userName': userName.trim()},
    );
    return parseUserLists(data);
  }

  static List<AniListUserList> parseUserLists(Map<String, dynamic> data) {
    final lists =
        (((data['MediaListCollection'] as Map?)?['lists']) as List?) ??
        const [];
    final out = <AniListUserList>[];
    for (final raw in lists) {
      if (raw is! Map) continue;
      final name = (raw['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      final items = <MediaItem>[];
      for (final entry in (raw['entries'] as List?) ?? const []) {
        if (entry is! Map) continue;
        final media = (entry['media'] as Map?)?.cast<String, dynamic>();
        if (media == null) continue;
        final item = mediaItemOfAniList(media, tag: name);
        if (item == null) continue;
        // Dados da ENTRADA (status/progresso/carimbos)
        // moram fora da mídia: sem ler, a lista perdia a
        // última atualização real de cada título.
        final personal = AniListEntry.fromJson(entry.cast<String, dynamic>());
        items.add(
          item.mergedWith(
            MediaItem(
              title: item.title,
              endpointType: 'anime',
              status: appStatusOfAniList(personal.status),
              watchedEpisodeCount: personal.progress,
              libraryAt: personal.libraryAt,
            ),
          ),
        );
      }
      final isCustom = raw['isCustomList'] == true;
      if (!isCustom) {
        // Lista de status: última atualização primeiro
        // (updatedAt/createdAt da entrada). Personalizada
        // mantém a ordem que o dono montou.
        items.sort((a, b) {
          final at = a.libraryAt;
          final bt = b.libraryAt;
          if (at == null && bt == null) return 0;
          if (at == null) return 1;
          if (bt == null) return -1;
          return bt.compareTo(at);
        });
      }
      out.add(AniListUserList(name: name, isCustom: isCustom, items: items));
    }
    out.sort((a, b) {
      if (a.isCustom == b.isCustom) return 0;
      return a.isCustom ? -1 : 1;
    });
    return out;
  }

  static List<String> _sortOf(String sort) => [
    switch (sort) {
      'voted' || 'rank' => 'SCORE_DESC',
      'release-date' => 'START_DATE_DESC',
      'release-date-asc' => 'START_DATE',
      'title' => 'TITLE_ROMAJI',
      // Semana é o que está em alta agora; mês/sempre é o
      // acumulado de usuários (popularity) da AniList.
      'popular-this-week' => 'TRENDING_DESC',
      _ => 'POPULARITY_DESC',
    },
  ];

  /// Catálogo de anime sem login: Descobrir de anime vem da
  /// AniList (base principal), com gênero/formato/ano dela.
  /// Adulto só com opt-in explícito; infantil nunca.
  Future<({List<MediaItem> items, bool hasMore, int? total})> browsePage({
    int page = 1,
    String sort = 'popular-this-month',
    String? genre,
    List<String> extraGenres = const [],
    String? format,
    int? year,
    bool yearIsDecade = false,
    double? minRating,
    String? country,
    List<String> extraCountries = const [],
    bool adultOptIn = false,

    /// Faixa 18: só adulto (isAdult=true), combinando com
    /// todos os outros filtros — diferente do opt-in, que
    /// só libera adulto misturado no catálogo comum.
    bool adultOnly = false,

    /// Tag/tema do painel somada aos gêneros (E): vai em
    /// tag_in junto do genre_in, nunca substitui o gênero.
    String? tag,
  }) async {
    // Países somados = OU, mas countryOfOrigin da AniList
    // é um só por consulta: com vários que ela conhece,
    // uma consulta por país e a união intercalada aqui.
    // Com algum que ela não conhece, nenhuma vai na
    // consulta e o corte OU é local na exibição (mandar só
    // os conhecidos esconderia o país desconhecido).
    const knownCountries = {'jp', 'kr', 'cn', 'tw'};
    final wantedCountries = [
      if (country != null && country != 'all') country.toLowerCase(),
      for (final c in extraCountries)
        if (c != 'all' && c.toLowerCase() != country?.toLowerCase())
          c.toLowerCase(),
    ];
    if (wantedCountries.length > 1 &&
        wantedCountries.every(knownCountries.contains)) {
      final pages = <({List<MediaItem> items, bool hasMore, int? total})>[];
      for (final c in wantedCountries) {
        pages.add(
          await browsePage(
            page: page,
            sort: sort,
            genre: genre,
            extraGenres: extraGenres,
            format: format,
            year: year,
            yearIsDecade: yearIsDecade,
            minRating: minRating,
            country: c,
            adultOptIn: adultOptIn,
            adultOnly: adultOnly,
            tag: tag,
          ),
        );
      }
      final merged = <MediaItem>[];
      final seen = <String>{};
      var i = 0;
      var added = true;
      while (added) {
        added = false;
        for (final r in pages) {
          if (i >= r.items.length) continue;
          added = true;
          final item = r.items[i];
          final key = item.ids['anilist'] ?? '${item.title}|${item.year}';
          if (seen.add(key)) merged.add(item);
        }
        i++;
      }
      return (
        items: merged,
        hasMore: pages.any((r) => r.hasMore),
        total: pages.every((r) => r.total != null)
            ? pages.fold<int>(0, (sum, r) => sum + r.total!)
            : null,
      );
    }
    final effectiveCountry = wantedCountries.length == 1
        ? wantedCountries.single
        : null;
    // Vocabulário comum do Descobrir chama de
    // science-fiction; na AniList o gênero é Sci-Fi.
    String canonical(String slug) => slug == 'science-fiction'
        ? 'Sci-Fi'
        : _titleCase(slug.replaceAll('-', ' '));
    final label = genre == null || genre == 'all' ? null : canonical(genre);
    final isGenre = label != null && _genres.contains(label.toLowerCase());
    // Gêneros somados que a AniList reconhece vão todos em
    // genre_in (a obra precisa ter todos); o que é tema/tag
    // vai em tag_in na mesma consulta (E também) — antes
    // caía fora e o filtro combinado vazava resultado sem
    // o tema pedido.
    final extraLabels = [
      for (final g in extraGenres)
        if (_genres.contains(canonical(g).toLowerCase())) canonical(g),
    ];
    final extraTags = [
      for (final g in extraGenres)
        if (!_genres.contains(canonical(g).toLowerCase())) canonical(g),
    ];
    final tagLabel = tag == null || tag.trim().isEmpty
        ? null
        : (tag.trim() == tag.trim().toLowerCase()
              ? _titleCase(tag.trim().replaceAll('-', ' '))
              : tag.trim());
    final tagLabels = <String>{
      if (label != null && !isGenre) label,
      ...extraTags,
      ?tagLabel,
    }.toList();
    final data = await _post(
      '''
query (\$page: Int, \$perPage: Int, \$sort: [MediaSort], \$genres: [String], \$tags: [String], \$format: MediaFormat, \$year: Int, \$from: FuzzyDateInt, \$to: FuzzyDateInt, \$minScore: Int, \$country: CountryCode, \$isAdult: Boolean) {
  Page(page: \$page, perPage: \$perPage) {
    pageInfo { total hasNextPage }
    media(type: ANIME, sort: \$sort, genre_in: \$genres, tag_in: \$tags, format: \$format, seasonYear: \$year, startDate_greater: \$from, startDate_lesser: \$to, averageScore_greater: \$minScore, countryOfOrigin: \$country, isAdult: \$isAdult) {
$_mediaFields
    }
  }
}
''',
      {
        'page': page,
        'perPage': 50,
        'sort': _sortOf(sort),
        if (isGenre || extraLabels.isNotEmpty)
          'genres': [if (isGenre) label, ...extraLabels],
        if (tagLabels.isNotEmpty) 'tags': tagLabels,
        if (format != null && format != 'all')
          'format': switch (format) {
            'tv' => 'TV',
            'movies' || 'movie' => 'MOVIE',
            'ovas' => 'OVA',
            'onas' => 'ONA',
            'specials' => 'SPECIAL',
            'music' => 'MUSIC',
            _ => null,
          },
        // Ano exato vai em seasonYear; década vira intervalo
        // de startDate (FuzzyDateInt AAAAMMDD, exclusivo).
        if (year != null && !yearIsDecade) 'year': year,
        if (year != null && yearIsDecade) ...{
          'from': (year - 1) * 10000 + 1231,
          'to': (year + 10) * 10000 + 101,
        },
        // Nota do app é 0–10; averageScore da AniList é
        // 0–100 e o corte é "maior que", então -1 inclui o
        // valor exato (Nota 7+ aceita 70).
        if (minRating != null) 'minScore': (minRating * 10).round() - 1,
        // País de origem é filtro próprio da AniList
        // (JP/KR/CN/TW são os que têm anime em volume);
        // código fora disso a AniList recusa, então só
        // manda o que ela conhece.
        if (effectiveCountry != null &&
            knownCountries.contains(effectiveCountry))
          'country': effectiveCountry.toUpperCase(),
        // Sem opt-in, adulto fica fora do catálogo comum;
        // gênero Hentai com opt-in pede adulto explicitamente;
        // faixa 18 (adultOnly) é só adulto, com o resto dos
        // filtros valendo junto na mesma consulta.
        'isAdult': adultOnly
            ? true
            : (!adultOptIn
                  ? false
                  : (label?.toLowerCase() == 'hentai' ? true : null)),
      }..removeWhere((_, v) => v == null),
    );
    return _pageOf(data);
  }

  /// Temporada atual (AniList): mês → estação/ano.
  static (String, int) currentSeason([DateTime? now]) {
    final d = now ?? DateTime.now();
    return switch (d.month) {
      12 => ('WINTER', d.year + 1),
      1 || 2 => ('WINTER', d.year),
      3 || 4 || 5 => ('SPRING', d.year),
      6 || 7 || 8 => ('SUMMER', d.year),
      _ => ('FALL', d.year),
    };
  }

  static String seasonLabel(String season, int year) =>
      '${switch (season) {
        'WINTER' => 'Inverno',
        'SPRING' => 'Primavera',
        'SUMMER' => 'Verão',
        _ => 'Outono',
      }} $year';

  /// Animes da temporada, público sem login; adulto fora.
  Future<({List<MediaItem> items, bool hasMore, int? total})> seasonPage({
    String? season,
    int? year,
    int page = 1,
  }) async {
    final (s, y) = season == null || year == null
        ? currentSeason()
        : (season, year);
    final data = await _post(
      '''
query (\$page: Int, \$perPage: Int, \$season: MediaSeason, \$year: Int) {
  Page(page: \$page, perPage: \$perPage) {
    pageInfo { total hasNextPage }
    media(type: ANIME, season: \$season, seasonYear: \$year, sort: [POPULARITY_DESC], isAdult: false) {
$_mediaFields
    }
  }
}
''',
      {'page': page, 'perPage': 50, 'season': s, 'year': y},
    );
    return _pageOf(data);
  }

  /// Animes em alta agora (TRENDING_DESC), público sem
  /// login; adulto fora. Diferente da temporada: pega
  /// também antigo que voltou a bombar.
  Future<({List<MediaItem> items, bool hasMore, int? total})> trendingPage({
    int page = 1,
  }) async {
    final data = await _post(
      '''
query (\$page: Int, \$perPage: Int) {
  Page(page: \$page, perPage: \$perPage) {
    pageInfo { total hasNextPage }
    media(type: ANIME, sort: [TRENDING_DESC], isAdult: false) {
$_mediaFields
    }
  }
}
''',
      {'page': page, 'perPage': 50},
    );
    return _pageOf(data);
  }

  /// Busca de anime sem login, direto na AniList.
  Future<({List<MediaItem> items, bool hasMore, int? total})> searchAnime(
    String query, {
    int page = 1,
    bool adultOptIn = false,
  }) async {
    final data = await _post(
      '''
query (\$page: Int, \$perPage: Int, \$search: String, \$isAdult: Boolean) {
  Page(page: \$page, perPage: \$perPage) {
    pageInfo { total hasNextPage }
    media(type: ANIME, search: \$search, sort: [SEARCH_MATCH], isAdult: \$isAdult) {
$_mediaFields
    }
  }
}
''',
      {
        'page': page,
        'perPage': 50,
        'search': query.trim(),
        // Busca comum nunca traz adulto; com opt-in da
        // página (faixa 18/tag adulta) não força isAdult,
        // só deixa de excluir.
        if (!adultOptIn) 'isAdult': false,
      },
    );
    return _pageOf(data);
  }

  ({List<MediaItem> items, bool hasMore, int? total}) _pageOf(
    Map<String, dynamic> data,
  ) {
    final pageJson = (data['Page'] as Map?)?.cast<String, dynamic>();
    final info = (pageJson?['pageInfo'] as Map?)?.cast<String, dynamic>();
    final items = <MediaItem>[];
    for (final raw in (pageJson?['media'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final item = mediaItemOfAniList(raw.cast<String, dynamic>(), tag: '');
      if (item != null) items.add(item);
    }
    return (
      items: items,
      hasMore: info?['hasNextPage'] == true,
      total: (info?['total'] as num?)?.toInt(),
    );
  }

  /// Entrada de rastreio do usuário conectado pra este anime
  /// (null = não está na lista dele). Exige token.
  Future<AniListEntry?> entryOf(int mediaId) async {
    final data = await _post(
      '''
query (\$id: Int) {
  Media(id: \$id, type: ANIME) {
    mediaListEntry {
      status
      progress
      score(format: POINT_100)
      updatedAt
      createdAt
    }
  }
}
''',
      {'id': mediaId},
    );
    final entry = ((data['Media'] as Map?)?['mediaListEntry'] as Map?)
        ?.cast<String, dynamic>();
    if (entry == null) return null;
    return AniListEntry.fromJson(entry);
  }

  /// Grava rastreio na AniList (SaveMediaListEntry): status,
  /// progresso em episódios e nota 0–100, o que vier. É o
  /// destino do anime quando a conta está conectada.
  Future<AniListEntry> saveEntry(
    int mediaId, {
    String? status,
    int? progress,
    int? score,
  }) async {
    final data = await _post(
      r'''
mutation ($mediaId: Int, $status: MediaListStatus, $progress: Int, $scoreRaw: Int) {
  SaveMediaListEntry(mediaId: $mediaId, status: $status, progress: $progress, scoreRaw: $scoreRaw) {
    status
    progress
    score(format: POINT_100)
    updatedAt
    createdAt
  }
}
''',
      {
        'mediaId': mediaId,
        'status': ?status,
        'progress': ?progress,
        if (score != null) 'scoreRaw': score.clamp(0, 100),
      },
    );
    final entry = (data['SaveMediaListEntry'] as Map?)?.cast<String, dynamic>();
    final parsed = entry == null ? null : AniListEntry.fromJson(entry);
    return AniListEntry(
      status: parsed?.status ?? status,
      progress: parsed?.progress ?? progress ?? 0,
      score: parsed?.score ?? score,
      updatedAt: parsed?.updatedAt,
      createdAt: parsed?.createdAt,
    );
  }

  /// Remove da lista AniList ("Não adicionado").
  Future<void> deleteEntry(int mediaId) async {
    final data = await _post(
      r'''
query ($id: Int) {
  Media(id: $id, type: ANIME) { mediaListEntry { id } }
}
''',
      {'id': mediaId},
    );
    final id =
        (((data['Media'] as Map?)?['mediaListEntry'] as Map?)?['id'] as num?)
            ?.toInt();
    if (id == null) return;
    await _post(
      r'''
mutation ($id: Int) { DeleteMediaListEntry(id: $id) { deleted } }
''',
      {'id': id},
    );
  }

  /// Detalhe de um anime por id AniList ou idMal: metadado
  /// completo + relações (temporadas) + estúdios, numa
  /// chamada. É a base principal do Detalhe de anime; o
  /// Simkl entra pareado pra episódios/rastreio.
  Future<MediaItem?> mediaDetail({String? anilistId, String? malId}) async {
    final id = int.tryParse(anilistId ?? '');
    final idMal = int.tryParse(malId ?? '');
    if (id == null && idMal == null) return null;
    final data = await _post(
      '''
query (\$id: Int, \$idMal: Int) {
  Media(id: \$id, idMal: \$idMal, type: ANIME) {
$_mediaFields
    studios(isMain: true) { nodes { name } }
    relations {
      edges {
        relationType
        node {
$_relationFields
        }
      }
    }
  }
}
''',
      {'id': ?id, 'idMal': ?idMal},
    );
    final media = (data['Media'] as Map?)?.cast<String, dynamic>();
    if (media == null) return null;
    return mediaItemOfAniList(media, tag: '');
  }

  /// Elenco pela AniList (personagens + dubladores e equipe):
  /// mídia esparsa (OVA adulto sem TMDB, ex.: Anemone
  /// 22/12/2026) ficava sem elenco porque só TMDB/extensão
  /// alimentavam a seção. Sem login; falha = lista vazia.
  Future<List<CastMember>> castOf({String? anilistId, String? malId}) async {
    final id = int.tryParse(anilistId ?? '');
    final idMal = int.tryParse(malId ?? '');
    if (id == null && idMal == null) return const [];
    final data = await _post(
      r'''
query ($id: Int, $idMal: Int) {
  Media(id: $id, idMal: $idMal, type: ANIME) {
    characters(sort: [ROLE, RELEVANCE], perPage: 25) {
      edges {
        role
        node { name { full } image { medium } }
        voiceActors(language: JAPANESE, sort: [RELEVANCE]) {
          name { full }
          image { medium }
        }
      }
    }
    staff(sort: [RELEVANCE], perPage: 25) {
      edges {
        role
        node { name { full } image { medium } }
      }
    }
  }
}
''',
      {'id': ?id, 'idMal': ?idMal},
    );
    final media = (data['Media'] as Map?)?.cast<String, dynamic>();
    if (media == null) return const [];
    return castFromAniListMedia(media);
  }

  /// Parse puro de [castOf]: dublador vira o nome do card e
  /// personagem o papel; sem dublador, personagem entra;
  /// equipe entra com a função em [CastMember.job] (é o
  /// que separa elenco de equipe na hierarquia do
  /// Detalhe). A mesma pessoa pode aparecer uma vez como
  /// elenco e uma como equipe (dublou e dirigiu), nunca
  /// duas vezes no mesmo lado.
  static List<CastMember> castFromAniListMedia(Map<String, dynamic> j) {
    String? text(dynamic v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    String? nameOf(dynamic node) =>
        node is Map ? text((node['name'] as Map?)?['full']) : null;
    String? imageOf(dynamic node) =>
        node is Map ? text((node['image'] as Map?)?['medium']) : null;
    final seen = <String>{};
    final out = <CastMember>[];
    void add(String? name, String? character, String? photo, {String? job}) {
      if (name == null) return;
      final key = '${name.toLowerCase()}|${job == null ? 'cast' : 'crew'}';
      if (!seen.add(key)) return;
      out.add(
        CastMember(
          name: name,
          character: character,
          job: job,
          photoUrlOverride: photo,
        ),
      );
    }

    for (final e
        in (((j['characters'] as Map?)?['edges']) as List?) ?? const []) {
      if (e is! Map) continue;
      final character = nameOf(e['node']);
      final vas = (e['voiceActors'] as List?) ?? const [];
      final va = vas.isEmpty ? null : vas.first;
      if (va != null) {
        add(nameOf(va), character, imageOf(va) ?? imageOf(e['node']));
      } else {
        add(character, null, imageOf(e['node']));
      }
    }
    for (final e in (((j['staff'] as Map?)?['edges']) as List?) ?? const []) {
      if (e is! Map) continue;
      add(nameOf(e['node']), null, imageOf(e['node']), job: text(e['role']));
    }
    return out;
  }

  /// Episódios de um anime pela AniList, pra quando o Simkl
  /// pareado devolve lista vazia (OVA em lançamento com
  /// contagem desconhecida, ex.: Muchuu no Tou 22/12/2026 —
  /// MAL/AniList sem total, Simkl sem episódios, e a tela
  /// ficava "Sem episódios" mesmo com episódio já lançado).
  /// Usa streamingEpisodes (título/foto quando a AniList
  /// conhece), a contagem total e o próximo a sair; sem
  /// nenhum dos três, OVA/ONA/especial já lançado ganha o
  /// episódio 1 pra fonte poder ser pedida (`mal:<id>:1`).
  Future<List<EpisodeItem>> episodesOf({
    String? anilistId,
    String? malId,
  }) async {
    final id = int.tryParse(anilistId ?? '');
    final idMal = int.tryParse(malId ?? '');
    if (id == null && idMal == null) return const [];
    final data = await _post(
      r'''
query ($id: Int, $idMal: Int) {
  Media(id: $id, idMal: $idMal, type: ANIME) {
    format
    status
    episodes
    startDate { year month day }
    nextAiringEpisode { episode airingAt }
    streamingEpisodes { title thumbnail }
  }
}
''',
      {'id': ?id, 'idMal': ?idMal},
    );
    final media = (data['Media'] as Map?)?.cast<String, dynamic>();
    if (media == null) return const [];
    return episodesFromAniListMedia(media);
  }

  /// Parse puro de [episodesOf] (testável sem rede).
  static List<EpisodeItem> episodesFromAniListMedia(
    Map<String, dynamic> j, {
    DateTime? now,
  }) {
    int? intOf(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    final today = now ?? DateTime.now();
    final status = j['status']?.toString().toUpperCase();
    // Ainda não lançado: contagem conhecida não vira episódio
    // exibido (a tela avisa "ainda não lançado" em vez disso).
    if (status == 'NOT_YET_RELEASED') return const [];
    final next = (j['nextAiringEpisode'] as Map?)?.cast<String, dynamic>();
    final nextEpisode = intOf(next?['episode']);
    final byNumber = <int, EpisodeItem>{};

    bool airedOf(int n) =>
        status == 'FINISHED' || nextEpisode == null || n < nextEpisode;

    // streamingEpisodes: título costuma vir "Episode 3 - ..."
    // (ou "Ep 3"); sem número no título, a ordem da lista é o
    // número. Foto só quando é URL de verdade.
    final streaming = (j['streamingEpisodes'] as List?) ?? const [];
    var order = 0;
    for (final raw in streaming) {
      if (raw is! Map) continue;
      order++;
      final title = raw['title']?.toString().trim();
      final match = RegExp(
        r'(?:episode|ep\.?|#)\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(title ?? '');
      final n = int.tryParse(match?.group(1) ?? '') ?? order;
      if (n <= 0 || byNumber.containsKey(n)) continue;
      final thumb = raw['thumbnail']?.toString().trim();
      byNumber[n] = EpisodeItem(
        number: n,
        season: 1,
        title: (title == null || title.isEmpty) ? null : title,
        imgPath: (thumb != null && thumb.startsWith('http')) ? thumb : null,
        aired: airedOf(n),
      );
    }

    // Contagem total conhecida completa os números que a
    // lista de streaming não trouxe (teto alto só pra não
    // gerar lista infinita de dado quebrado).
    var count = intOf(j['episodes']);
    if ((count == null || count <= 0) && nextEpisode != null) {
      count = nextEpisode - 1;
    }
    if (count != null && count > 0) {
      final capped = count > 3000 ? 3000 : count;
      for (var n = 1; n <= capped; n++) {
        byNumber.putIfAbsent(
          n,
          () => EpisodeItem(number: n, season: 1, aired: airedOf(n)),
        );
      }
    }

    if (byNumber.isEmpty) {
      // Contagem desconhecida: OVA/ONA/especial/filme de
      // anime já lançado tem pelo menos o episódio 1 — sem
      // ele, Assistir/Fontes pedem a fonte sem número e a
      // extensão de anime não encontra nada.
      final format = j['format']?.toString().toUpperCase();
      final start = (j['startDate'] as Map?)?.cast<String, dynamic>();
      final startYear = intOf(start?['year']);
      final startMonth = intOf(start?['month']) ?? 1;
      final startDay = intOf(start?['day']) ?? 1;
      final started =
          startYear != null &&
          !DateTime(startYear, startMonth, startDay).isAfter(today);
      if (const {'OVA', 'ONA', 'SPECIAL', 'MOVIE'}.contains(format) &&
          (status == 'RELEASING' || status == 'FINISHED') &&
          started) {
        byNumber[1] = const EpisodeItem(number: 1, season: 1);
      }
    }

    final out = byNumber.values.toList()
      ..sort((a, b) => a.number.compareTo(b.number));
    return out;
  }

  /// Reserva sem rede: contagem que o item já carrega vira
  /// episódios numerados; OVA/ONA/especial em lançamento ou
  /// concluído sem contagem ganha o episódio 1. Série de TV
  /// sem contagem não inventa episódio.
  static List<EpisodeItem> fallbackEpisodesOf(MediaItem item, {DateTime? now}) {
    if (item.endpointType != 'anime') return const [];
    final status = (item.status ?? '').toLowerCase().replaceAll(' ', '_');
    final today = now ?? DateTime.now();
    // Ainda não lançado (ou ano futuro): contagem não vira
    // episódio, igual à trava de completeEpisodesFromCount.
    if (const {'not_yet_released', 'upcoming', 'unreleased'}.contains(status) ||
        (item.year != null && item.year! > today.year)) {
      return const [];
    }
    final count = item.epCount;
    // Em lançamento a contagem é total planejado: gerar tudo
    // inventaria episódio futuro como exibido. Só concluído
    // ou ano passado fecha pela contagem; o resto cai na
    // regra do episódio 1 de OVA/ONA/especial abaixo.
    final finished =
        const {'finished', 'ended', 'completed'}.contains(status) ||
        (item.year != null && item.year! < today.year);
    if (count != null && count > 0 && finished) {
      final capped = count > 3000 ? 3000 : count;
      return [
        for (var n = 1; n <= capped; n++) EpisodeItem(number: n, season: 1),
      ];
    }
    final format = (item.animeType ?? '').toLowerCase();
    if (const {'ovas', 'onas', 'specials', 'movies'}.contains(format) &&
        (status == 'releasing' || status == 'finished') &&
        item.year != null &&
        item.year! <= today.year) {
      return const [EpisodeItem(number: 1, season: 1)];
    }
    return const [];
  }

  /// AniList → MediaItem do app. Adulto ganha classificação
  /// Rx pra trava de perfil enxergar mesmo sem o gênero.
  /// Só mídia de assistir (Leandro, 22/12/2026): mangá,
  /// light novel e one-shot nem viram item — relação
  /// ADAPTATION da AniList aponta pra obra de leitura e
  /// aparecia nos relacionados como se fosse anime.
  /// Vale TV/TV_SHORT/filme/OVA/ONA/especial/música.
  static MediaItem? mediaItemOfAniList(
    Map<String, dynamic> j, {
    required String tag,
    String? relationType,
  }) {
    final mediaType = j['type']?.toString().toUpperCase();
    final format = j['format']?.toString().toUpperCase();
    if ((mediaType != null && mediaType != 'ANIME') ||
        const {'MANGA', 'NOVEL', 'ONE_SHOT'}.contains(format)) {
      return null;
    }
    int? intOf(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    final title = (j['title'] as Map?)?.cast<String, dynamic>() ?? const {};
    String? text(dynamic v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    final name =
        text(title['romaji']) ??
        text(title['english']) ??
        text(title['native']);
    if (name == null) return null;
    final cover = (j['coverImage'] as Map?)?.cast<String, dynamic>();
    final genres = [
      for (final g in (j['genres'] as List?) ?? const [])
        if (text(g) != null) text(g)!,
    ];
    final tags = <String>{
      if (tag.trim().isNotEmpty) tag,
      for (final t in (j['tags'] as List?) ?? const [])
        if (t is Map && text(t['name']) != null) text(t['name'])!,
    }.toList();
    final studios = [
      for (final n in (((j['studios'] as Map?)?['nodes']) as List?) ?? const [])
        if (n is Map && text(n['name']) != null) text(n['name'])!,
    ];
    // Relações viram itens com relationType (SEQUEL/PREQUEL
    // são a cadeia de temporadas; resto é relacionado).
    final relations = <MediaItem>[];
    for (final e
        in (((j['relations'] as Map?)?['edges']) as List?) ?? const []) {
      if (e is! Map) continue;
      final node = (e['node'] as Map?)?.cast<String, dynamic>();
      if (node == null) continue;
      final rel = mediaItemOfAniList(
        node,
        tag: '',
        relationType: text(e['relationType'])?.toUpperCase(),
      );
      if (rel != null) relations.add(rel);
    }
    // Restrição adulta (Leandro, 22/12/2026): vale o isAdult
    // da mídia, tag adulta da AniList ou gênero Hentai — os
    // três viram Rx pra trava de perfil enxergar em qualquer
    // tela, mesmo quando um dos sinais falta na fonte.
    final adult =
        j['isAdult'] == true ||
        genres.any((g) => g.toLowerCase() == 'hentai') ||
        ((j['tags'] as List?) ?? const []).any(
          (t) => t is Map && t['isAdult'] == true,
        );
    final score = intOf(j['averageScore']);
    return MediaItem(
      title: name,
      enTitle: text(title['english']),
      endpointType: 'anime',
      animeType: switch (text(j['format'])?.toUpperCase()) {
        'MOVIE' => 'movies',
        'OVA' => 'ovas',
        'ONA' => 'onas',
        'SPECIAL' => 'specials',
        'MUSIC' => 'music',
        _ => 'tv',
      },
      year:
          intOf(j['seasonYear']) ??
          intOf(((j['startDate'] as Map?) ?? const {})['year']),
      rating: score == null ? null : score / 10,
      overview: text(j['description']),
      genres: genres,
      tags: tags,
      epCount: intOf(j['episodes']),
      status: text(j['status'])?.toLowerCase(),
      // Estado da obra separado: status pessoal da lista
      // (quando entrar) não apaga se ainda está lançando.
      releaseStatus: text(j['status'])?.toLowerCase(),
      runtime: intOf(j['duration']),
      certification: adult ? 'Rx' : null,
      country: text(j['countryOfOrigin'])?.toLowerCase(),
      externalPosterUrl: text(cover?['large']) ?? text(cover?['medium']),
      externalFanartUrl: text(j['bannerImage']),
      ids: {
        if (intOf(j['id']) != null) 'anilist': '${intOf(j['id'])}',
        if (intOf(j['idMal']) != null) 'mal': '${intOf(j['idMal'])}',
      },
      altTitles: [
        if (text(title['english']) != null && text(title['english']) != name)
          AltTitle(name: text(title['english'])!, type: 'en'),
        if (text(title['native']) != null && text(title['native']) != name)
          AltTitle(name: text(title['native'])!, type: 'ja'),
        for (final s in (j['synonyms'] as List?) ?? const [])
          if (text(s) != null && text(s) != name) AltTitle(name: text(s)!),
      ],
      studios: studios,
      relations: relations,
      relationType: relationType,
      sources: const ['anilist'],
    );
  }
}
