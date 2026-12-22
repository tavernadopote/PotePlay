import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_version.dart';
import 'simkl.dart';

/// Catálogo AniList só para tag/tema de anime que o endpoint
/// de gêneros do Simkl não aceita (ex.: Hentai — slug fora do
/// vocabulário volta `null` e o Descobrir ficava vazio,
/// 21/12/2026). Não é tracker nem substitui o Simkl: entra
/// apenas depois do clique explícito numa tag do Detalhe (ou
/// na escolha Hentai dos filtros) em perfil adulto, traz
/// MAL/AniList IDs e o Detalhe resolve de volta pro Simkl.
class AniListApi {
  AniListApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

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

  /// AniList → MediaItem do app. Adulto ganha classificação
  /// Rx pra trava de perfil enxergar mesmo sem o gênero.
  static MediaItem? mediaItemOfAniList(
    Map<String, dynamic> j, {
    required String tag,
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
      tag,
      for (final t in (j['tags'] as List?) ?? const [])
        if (t is Map && text(t['name']) != null) text(t['name'])!,
    }.toList();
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
      sources: const ['anilist'],
    );
  }
}
