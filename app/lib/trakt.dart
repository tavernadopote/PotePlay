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
  TraktApi(this.clientId, {http.Client? client})
    : _client = client ?? http.Client();

  final String clientId;
  final http.Client _client;

  bool get configured => clientId.trim().isNotEmpty;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'trakt-api-version': '2',
    'trakt-api-key': clientId.trim(),
    'User-Agent': 'PotePlay/$appVersion',
  };

  Future<List<dynamic>> _getList(String path) async {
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
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (data is! List) throw const FormatException('Trakt sem lista');
    return data;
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
      country: text(media['country']),
      originalLanguage: text(media['language']),
      ids: {
        for (final e in ids.entries)
          if (text(e.value) != null) e.key: text(e.value)!,
      },
      sources: const ['trakt'],
    );
  }
}
