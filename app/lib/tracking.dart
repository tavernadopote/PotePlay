import 'simkl.dart';

/// Destinos de rastreio que a caixa do Detalhe conhece.
/// Não são abas exclusivas (Leandro, 22/12/2026): os chips
/// só identificam onde a edição também vai ser salva, além
/// do Local — todo destino conectado e com ponte de ID
/// sincroniza junto. AniList nunca em filme/série.
enum TrackerKind { local, simkl, trakt, anilist }

extension TrackerKindLabel on TrackerKind {
  String get label => switch (this) {
    TrackerKind.local => 'Local',
    TrackerKind.simkl => 'Simkl',
    TrackerKind.trakt => 'Trakt',
    TrackerKind.anilist => 'AniList',
  };
}

/// Chips de destino, na ordem de exibição. Local sempre
/// primeiro (biblioteca do aparelho, funciona pra qualquer
/// título, inclusive de extensão Stremio sem ID conhecido).
/// Conectado entra; desconectado some.
List<TrackerKind> trackingDestinationsFor(
  MediaItem item, {
  required bool simklConnected,
  required bool traktConnected,
  required bool anilistConnected,
}) => [
  TrackerKind.local,
  if (simklConnected) TrackerKind.simkl,
  if (traktConnected) TrackerKind.trakt,
  if (anilistConnected && item.endpointType == 'anime') TrackerKind.anilist,
];

/// Destinos externos que de fato recebem a edição: conectado
/// E com ponte de ID pra este título. Quem está conectado
/// mas sem ponte aparece no chip sem o ✓ e com o motivo
/// embaixo — nunca finge que salvou lá.
List<TrackerKind> syncDestinationsFor(
  MediaItem item, {
  required bool simklConnected,
  required bool traktConnected,
  required bool anilistConnected,
}) => [
  for (final kind in trackingDestinationsFor(
    item,
    simklConnected: simklConnected,
    traktConnected: traktConnected,
    anilistConnected: anilistConnected,
  ))
    if (kind != TrackerKind.local && canTrackOn(kind, item)) kind,
];

/// Este título consegue rastrear neste serviço? Título de
/// extensão Stremio pode vir sem ID que o serviço conheça:
/// Local sempre aceita (identidade por qualquer ID/alias),
/// os outros pedem a ponte certa — sem inventar pareamento.
bool canTrackOn(TrackerKind kind, MediaItem item) => switch (kind) {
  TrackerKind.local => true,
  TrackerKind.simkl =>
    item.simklId != null ||
        item.ids.keys.any(
          (k) => const {
            'imdb',
            'tmdb',
            'mal',
            'anilist',
            'anidb',
            'kitsu',
            'tvdb',
          }.contains(k),
        ),
  TrackerKind.trakt => item.ids.keys.any(
    (k) => const {'trakt', 'imdb', 'tmdb', 'tvdb', 'slug'}.contains(k),
  ),
  TrackerKind.anilist =>
    item.endpointType == 'anime' && item.ids['anilist'] != null,
};

/// Por que este destino conectado não recebe (texto honesto
/// embaixo dos chips).
String? cannotTrackReason(TrackerKind kind, MediaItem item) {
  if (canTrackOn(kind, item)) return null;
  return switch (kind) {
    TrackerKind.local => null,
    TrackerKind.simkl =>
      'Simkl: este título ainda não tem um ID que ele '
          'reconheça — fica salvo no Local até parear.',
    TrackerKind.trakt =>
      'Trakt: este título ainda não tem IMDb/TMDB/TVDB pra '
          'ponte — fica salvo no Local até parear.',
    TrackerKind.anilist =>
      item.endpointType != 'anime'
          ? 'AniList é só anime.'
          : 'AniList: este anime ainda não pareou com ela — '
                'fica salvo no Local até parear.',
  };
}

/// Fila persistida de sincronização pros destinos externos
/// sem fila própria (AniList/Trakt; Simkl já tem a dele):
/// edição offline vale no Local na hora e sobe sozinha na
/// próxima abertura/tentativa. Guarda só o mínimo do título
/// (nome/tipo/IDs), nunca token nem dado pessoal extra.
class PendingDestinationSync {
  const PendingDestinationSync({
    required this.kind,
    required this.item,
    this.status,
    this.progress,
    this.episodesWatched = const [],
    this.episodesUnwatched = const [],
    this.rating,
    this.ratingSet = false,
    this.remove = false,
    this.explicitReduction = false,
  });

  final TrackerKind kind;
  final MediaItem item;
  final String? status;
  final int? progress;
  final List<EpisodeItem> episodesWatched;
  final List<EpisodeItem> episodesUnwatched;
  final int? rating;
  final bool ratingSet;
  final bool remove;

  /// Redução só por ação manual explícita (remover/desmarcar/
  /// baixar contagem): automático nunca reduz a nuvem.
  final bool explicitReduction;

  String get dedupeKey =>
      '${kind.name}|${SimklApi.libraryKeyOf(item)}|'
      '${remove ? 'remove' : 'edit'}';

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'title': item.title,
    'endpointType': item.endpointType,
    'simklId': item.simklId,
    'year': item.year,
    'ids': item.ids,
    'status': status,
    'progress': progress,
    'watched': [
      for (final e in episodesWatched) {'s': e.season, 'n': e.number},
    ],
    'unwatched': [
      for (final e in episodesUnwatched) {'s': e.season, 'n': e.number},
    ],
    'rating': rating,
    'ratingSet': ratingSet,
    'remove': remove,
    'explicitReduction': explicitReduction,
  };

  static PendingDestinationSync? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final j = raw.cast<String, dynamic>();
    final kind = TrackerKind.values
        .where((k) => k.name == j['kind'])
        .firstOrNull;
    if (kind == null) return null;
    List<EpisodeItem> eps(String key) => [
      for (final e in (j[key] as List? ?? const []).whereType<Map>())
        EpisodeItem(
          season: (e['s'] as num?)?.toInt(),
          number: (e['n'] as num?)?.toInt() ?? 0,
        ),
    ];
    return PendingDestinationSync(
      kind: kind,
      item: MediaItem(
        title: '${j['title'] ?? ''}',
        endpointType: '${j['endpointType'] ?? 'tv'}',
        simklId: (j['simklId'] as num?)?.toInt(),
        year: (j['year'] as num?)?.toInt(),
        ids: {
          for (final e in ((j['ids'] as Map?) ?? const {}).entries)
            '${e.key}': '${e.value}',
        },
      ),
      status: j['status']?.toString(),
      progress: (j['progress'] as num?)?.toInt(),
      episodesWatched: eps('watched'),
      episodesUnwatched: eps('unwatched'),
      rating: (j['rating'] as num?)?.toInt(),
      ratingSet: j['ratingSet'] == true,
      remove: j['remove'] == true,
      explicitReduction: j['explicitReduction'] == true,
    );
  }
}
