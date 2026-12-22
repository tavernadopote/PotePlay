import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_version.dart';
import 'simkl.dart';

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
  const AniListEntry({this.status, this.progress = 0, this.score});
  final String? status; // CURRENT|PLANNING|COMPLETED|PAUSED|DROPPED|REPEATING
  final int progress;
  final int? score; // 0–100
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
    final label = _titleCase(tag.replaceAll('-', ' '));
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
  Future<({List<MediaItem> items, bool hasMore, int? total})> adultPage({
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
            'variables': {
              'page': page,
              'perPage': 50,
              'sort': [
                switch (sort) {
                  'voted' || 'rank' => 'SCORE_DESC',
                  'release-date' || 'release-date-asc' => 'START_DATE_DESC',
                  _ => 'POPULARITY_DESC',
                },
              ],
              'isAdult': true,
            },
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
      throw StateError('AniList recusou a consulta adulta');
    }
    final pageJson = ((data['data'] as Map?)?['Page'] as Map?)
        ?.cast<String, dynamic>();
    if (pageJson == null) throw const FormatException('AniList sem página');
    final info = (pageJson['pageInfo'] as Map?)?.cast<String, dynamic>();
    final items = <MediaItem>[];
    for (final raw in (pageJson['media'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final item = mediaItemOfAniList(
        raw.cast<String, dynamic>(),
        tag: 'Hentai',
      );
      if (item != null) items.add(item);
    }
    return (
      items: items,
      hasMore: info?['hasNextPage'] == true,
      total: (info?['total'] as num?)?.toInt(),
    );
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
      isAdult
      description(asHtml: false)
      coverImage { large medium }
      bannerImage
      tags { name isAdult }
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
        if (item != null) items.add(item);
      }
      out.add(
        AniListUserList(
          name: name,
          isCustom: raw['isCustomList'] == true,
          items: items,
        ),
      );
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
    String? format,
    int? year,
    bool adultOptIn = false,
  }) async {
    final label = genre == null || genre == 'all'
        ? null
        : _titleCase(genre.replaceAll('-', ' '));
    final isGenre = label != null && _genres.contains(label.toLowerCase());
    final data = await _post(
      '''
query (\$page: Int, \$perPage: Int, \$sort: [MediaSort], \$genres: [String], \$tags: [String], \$format: MediaFormat, \$year: Int, \$isAdult: Boolean) {
  Page(page: \$page, perPage: \$perPage) {
    pageInfo { total hasNextPage }
    media(type: ANIME, sort: \$sort, genre_in: \$genres, tag_in: \$tags, format: \$format, seasonYear: \$year, isAdult: \$isAdult) {
$_mediaFields
    }
  }
}
''',
      {
        'page': page,
        'perPage': 50,
        'sort': _sortOf(sort),
        if (isGenre) 'genres': [label],
        if (label != null && !isGenre) 'tags': [label],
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
        'year': ?year,
        // Sem opt-in, adulto fica fora do catálogo comum;
        // gênero Hentai com opt-in pede adulto explicitamente.
        'isAdult': !adultOptIn
            ? false
            : (label?.toLowerCase() == 'hentai' ? true : null),
      }..removeWhere((_, v) => v == null),
    );
    return _pageOf(data);
  }

  /// Busca de anime sem login, direto na AniList.
  Future<({List<MediaItem> items, bool hasMore, int? total})> searchAnime(
    String query, {
    int page = 1,
  }) async {
    final data = await _post(
      '''
query (\$page: Int, \$perPage: Int, \$search: String) {
  Page(page: \$page, perPage: \$perPage) {
    pageInfo { total hasNextPage }
    media(type: ANIME, search: \$search, sort: [SEARCH_MATCH], isAdult: false) {
$_mediaFields
    }
  }
}
''',
      {'page': page, 'perPage': 50, 'search': query.trim()},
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
    mediaListEntry { status progress score(format: POINT_100) }
  }
}
''',
      {'id': mediaId},
    );
    final entry = ((data['Media'] as Map?)?['mediaListEntry'] as Map?)
        ?.cast<String, dynamic>();
    if (entry == null) return null;
    return AniListEntry(
      status: entry['status']?.toString(),
      progress: (entry['progress'] as num?)?.toInt() ?? 0,
      score: (entry['score'] as num?)?.round(),
    );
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
    return AniListEntry(
      status: entry?['status']?.toString() ?? status,
      progress: (entry?['progress'] as num?)?.toInt() ?? progress ?? 0,
      score: (entry?['score'] as num?)?.round() ?? score,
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
$_mediaFields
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

  /// AniList → MediaItem do app. Adulto ganha classificação
  /// Rx pra trava de perfil enxergar mesmo sem o gênero.
  static MediaItem? mediaItemOfAniList(
    Map<String, dynamic> j, {
    required String tag,
    String? relationType,
  }) {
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
    final adult = j['isAdult'] == true;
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
      runtime: intOf(j['duration']),
      certification: adult ? 'Rx' : null,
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
