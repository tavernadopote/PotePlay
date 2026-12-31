import 'media_merge.dart';
import 'simkl.dart';

/// Links de mídia entre serviços (deep link de entrada +
/// compartilhar no Detalhe).
///
/// Regra de honestidade: link só existe com ID conhecido
/// daquela obra naquele serviço. Serviço sem ponte não
/// aparece no compartilhar e URL sem ID legível não abre
/// nada — nunca adivinhar obra por nome de slug.

/// Um link de entrada reconhecido: serviço + tipo no
/// vocabulário do app (`movies`/`tv`/`anime`) + ID/slug
/// exatamente como veio na URL.
class MediaLinkTarget {
  const MediaLinkTarget({
    required this.service,
    required this.endpointType,
    required this.id,
  });

  /// `tmdb` | `simkl` | `anilist` | `mal` | `trakt`.
  final String service;
  final String endpointType;

  /// ID numérico (TMDB/Simkl/AniList/MAL) ou slug/ID do
  /// Trakt (a URL dele é por slug, ex.: `dune-2021`).
  final String id;

  @override
  bool operator ==(Object other) =>
      other is MediaLinkTarget &&
      other.service == service &&
      other.endpointType == endpointType &&
      other.id == id;

  @override
  int get hashCode => Object.hash(service, endpointType, id);

  @override
  String toString() => 'MediaLinkTarget($service, $endpointType, $id)';
}

String mediaLinkServiceLabel(String service) => switch (service) {
  'mal' => 'MyAnimeList',
  _ => mediaSourceLabel(service),
};

bool _numericId(String value) =>
    value.isNotEmpty &&
    value.length <= 12 &&
    int.tryParse(value) != null &&
    int.parse(value) > 0;

/// ID numérico no começo do segmento: `123`, `123-slug-do-titulo`.
String? _leadingNumericId(String segment) {
  final match = RegExp(r'^(\d+)(?:-|$)').firstMatch(segment);
  if (match == null) return null;
  final id = match.group(1)!;
  return _numericId(id) ? id : null;
}

/// Reconhece URL de obra do TMDB, Simkl, AniList,
/// MyAnimeList e Trakt. Qualquer outra coisa (pessoa,
/// lista, mangá, busca, host parecido, `poteplay://auth`,
/// `stremio://`) devolve null — quem chama ignora, sem
/// cair no fluxo de login nem no de instalar extensão.
MediaLinkTarget? parseMediaLink(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  final host = uri.host.toLowerCase();
  var segments = [
    for (final s in uri.pathSegments)
      if (s.isNotEmpty) s,
  ];
  if (segments.length < 2) return null;
  // Prefixo de idioma ocasional (ex.: /pt-BR/movie/123):
  // só descarta se o segmento seguinte for rota conhecida.
  const routes = {'movie', 'movies', 'tv', 'anime', 'shows', 'show'};
  if (segments.length >= 3 &&
      !routes.contains(segments.first.toLowerCase()) &&
      routes.contains(segments[1].toLowerCase()) &&
      RegExp(r'^[a-z]{2}(-[a-zA-Z]{2})?$').hasMatch(segments.first)) {
    segments = segments.sublist(1);
  }
  final route = segments[0].toLowerCase();
  final tail = segments[1];

  switch (host) {
    case 'themoviedb.org':
    case 'www.themoviedb.org':
      final type = switch (route) {
        'movie' => 'movies',
        'tv' => 'tv',
        _ => null,
      };
      final id = _leadingNumericId(tail);
      if (type == null || id == null) return null;
      return MediaLinkTarget(service: 'tmdb', endpointType: type, id: id);
    case 'simkl.com':
    case 'www.simkl.com':
      final type = switch (route) {
        'movie' || 'movies' => 'movies',
        'tv' => 'tv',
        'anime' => 'anime',
        _ => null,
      };
      final id = _leadingNumericId(tail);
      if (type == null || id == null) return null;
      return MediaLinkTarget(service: 'simkl', endpointType: type, id: id);
    case 'anilist.co':
    case 'www.anilist.co':
      // Só anime: /manga/ não é mídia de assistir.
      if (route != 'anime') return null;
      final id = _leadingNumericId(tail);
      if (id == null) return null;
      return MediaLinkTarget(service: 'anilist', endpointType: 'anime', id: id);
    case 'myanimelist.net':
    case 'www.myanimelist.net':
      if (route != 'anime') return null;
      final id = _leadingNumericId(tail);
      if (id == null) return null;
      return MediaLinkTarget(service: 'mal', endpointType: 'anime', id: id);
    case 'trakt.tv':
    case 'www.trakt.tv':
      final type = switch (route) {
        'movies' || 'movie' => 'movies',
        'shows' || 'show' => 'tv',
        _ => null,
      };
      // Slug do Trakt: minúsculas, dígitos e hífens. Episódio
      // (/shows/x/seasons/1/episodes/2) abre a série — é a
      // obra que o PotePlay conhece, sem prometer o episódio.
      final slug = tail.toLowerCase();
      if (type == null ||
          !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(slug)) {
        return null;
      }
      return MediaLinkTarget(service: 'trakt', endpointType: type, id: slug);
  }
  return null;
}

/// Uma opção do compartilhar: serviço + URL pronta.
class MediaShareOption {
  const MediaShareOption({required this.service, required this.url});

  final String service;
  final String url;

  String get label => mediaLinkServiceLabel(service);
}

/// Links compartilháveis desta obra, na ordem de prioridade
/// do tipo ([bestServiceOrder], MAL por último), só dos
/// serviços com ID conhecido:
///
/// - TMDB/Simkl/AniList/MAL: URL só com o ID numérico (o
///   serviço redireciona pro slug canônico) — slug de outra
///   fonte nunca é emprestado.
/// - Trakt: a URL é por slug e slug sozinho não prova nada
///   (Simkl também guarda slug em `ids`): só entra quando a
///   versão do Trakt alimentou a página ([sourceItems]) ou o
///   item nasceu do Trakt ([MediaItem.sources]).
List<MediaShareOption> mediaShareOptionsOf(
  MediaItem item, {
  Map<String, MediaItem> sourceItems = const {},
}) {
  String? numeric(String? value) {
    final v = value?.trim() ?? '';
    return _numericId(v) ? v : null;
  }

  final tmdbId = numeric(item.tmdbId);
  // Anime de filme mora na rota movie do TMDB; o resto, tv.
  final tmdbRoute = item.endpointType == 'movies' || item.animeType == 'movie'
      ? 'movie'
      : 'tv';
  final simklId = item.simklId != null && item.simklId! > 0
      ? '${item.simklId}'
      : null;
  final anilistId = numeric(item.ids['anilist']);
  final malId = numeric(item.malId);

  String? traktSlug;
  final traktItem = sourceItems['trakt'];
  if (traktItem != null) {
    traktSlug = traktItem.slug?.trim();
  } else if (item.sources.contains('trakt')) {
    traktSlug = item.slug?.trim();
  }
  if (traktSlug != null &&
      !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(traktSlug)) {
    traktSlug = null;
  }

  final byService = <String, String>{
    if (tmdbId != null) 'tmdb': 'https://www.themoviedb.org/$tmdbRoute/$tmdbId',
    if (simklId != null)
      'simkl': 'https://simkl.com/${item.endpointType}/$simklId',
    if (anilistId != null) 'anilist': 'https://anilist.co/anime/$anilistId',
    if (traktSlug != null && traktSlug.isNotEmpty)
      'trakt':
          'https://trakt.tv/${item.endpointType == 'movies' || item.animeType == 'movie' ? 'movies' : 'shows'}/$traktSlug',
    if (malId != null) 'mal': 'https://myanimelist.net/anime/$malId',
  };
  return [
    for (final service in bestServiceOrder(item.endpointType))
      if (byService.containsKey(service))
        MediaShareOption(service: service, url: byService.remove(service)!),
    // MAL fora da ordem de mescla: entra no fim, igual ao
    // chip "Disponível em:".
    if (byService.containsKey('mal'))
      MediaShareOption(service: 'mal', url: byService['mal']!),
  ];
}
