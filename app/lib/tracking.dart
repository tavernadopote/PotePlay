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
