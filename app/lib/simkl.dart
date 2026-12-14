import 'dart:convert';

import 'package:http/http.dart' as http;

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

  String get typeLabel => switch (endpointType) {
    'tv' => 'Série',
    'anime' =>
      animeType == null ? 'Anime' : 'Anime · ${animeType!.toUpperCase()}',
    _ => 'Filme',
  };

  /// Pôster pequeno de propósito: a TV alvo tem 1 GB de RAM.
  String? get posterUrl => posterPath == null
      ? null
      : 'https://wsrv.nl/?url=simkl.in/posters/${posterPath}_m.webp&w=240&q=80';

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
          (ids['simkl_id'] as num?)?.toInt() ??
          (j['simkl_id'] as num?)?.toInt(),
      year: (j['year'] as num?)?.toInt(),
      endpointType: (j['endpoint_type'] ?? fallbackType ?? 'movies').toString(),
      animeType: j['type']?.toString(),
      posterPath: j['poster']?.toString(),
      rating: rating,
      overview: j['overview']?.toString(),
      genres: ((j['genres'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      epCount: (j['ep_count'] as num?)?.toInt(),
      status: j['status']?.toString(),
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
  );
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
      'User-Agent': 'PotePlay/0.1.0',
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
          'User-Agent': 'PotePlay/0.1.0',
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
    if (res.statusCode != 200) {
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
