import 'dart:convert';

import 'app_version.dart';

import 'package:http/http.dart' as http;

/// Um ator do elenco (TMDB credits).
class CastMember {
  const CastMember({required this.name, this.character, this.profilePath});
  final String name;
  final String? character;
  final String? profilePath;

  /// Foto pequena (w185) por leveza na TV de 1 GB.
  String? get photoUrl => profilePath == null
      ? null
      : 'https://image.tmdb.org/t/p/w185$profilePath';

  factory CastMember.fromTmdb(Map<String, dynamic> j) => CastMember(
    name: j['name']?.toString() ?? '',
    character: j['character']?.toString(),
    profilePath: j['profile_path']?.toString(),
  );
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
  final String apiKey;
  final http.Client _client;

  /// [endpointType]: movies | tv | anime (anime usa a rota de TV do TMDB
  /// quando o id existe; se falhar, tenta movie).
  Future<TmdbExtras?> extras(
    String endpointType,
    String tmdbId, {
    String language = 'pt-BR',
  }) async {
    final kinds = endpointType == 'movies' ? ['movie'] : ['tv', 'movie'];
    for (final kind in kinds) {
      final data = await _get(kind, tmdbId, language);
      if (data != null) return parse(data);
    }
    return null;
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
    if (res.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    return data is Map ? data.cast<String, dynamic>() : null;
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
    );
  }
}
