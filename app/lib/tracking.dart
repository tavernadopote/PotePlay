import 'simkl.dart';

/// Rastreadores que a caixa de rastreio do Detalhe conhece.
/// Aba só aparece pra quem está conectado (Local sempre);
/// AniList nunca em filme/série — ela é só anime.
enum TrackerKind { local, simkl, trakt, anilist }

extension TrackerKindLabel on TrackerKind {
  String get label => switch (this) {
    TrackerKind.local => 'Local',
    TrackerKind.simkl => 'Simkl',
    TrackerKind.trakt => 'Trakt',
    TrackerKind.anilist => 'AniList',
  };
}

/// Abas dinâmicas da caixa de rastreio, na ordem de exibição.
/// Local sempre primeiro (biblioteca do aparelho, funciona
/// pra qualquer título, inclusive de extensão Stremio sem
/// ID conhecido). Conectado entra; desconectado some.
List<TrackerKind> trackingTabsFor(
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

/// Aba que abre selecionada: a prioridade do Leandro —
/// anime com AniList conectada rastreia nela; senão Simkl
/// conectado; senão Local. Trakt é escolha manual na aba.
TrackerKind defaultTrackerFor(
  MediaItem item, {
  required bool simklConnected,
  required bool traktConnected,
  required bool anilistConnected,
}) {
  final tabs = trackingTabsFor(
    item,
    simklConnected: simklConnected,
    traktConnected: traktConnected,
    anilistConnected: anilistConnected,
  );
  if (tabs.contains(TrackerKind.anilist)) return TrackerKind.anilist;
  if (tabs.contains(TrackerKind.simkl)) return TrackerKind.simkl;
  return TrackerKind.local;
}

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

/// Por que não dá pra rastrear aqui (texto honesto da aba).
String? cannotTrackReason(TrackerKind kind, MediaItem item) {
  if (canTrackOn(kind, item)) return null;
  return switch (kind) {
    TrackerKind.local => null,
    TrackerKind.simkl =>
      'Este título ainda não tem um ID que o Simkl reconheça. '
          'Ele fica salvo no Local até parear.',
    TrackerKind.trakt =>
      'Este título ainda não tem IMDb/TMDB/TVDB pra ponte '
          'com o Trakt. Ele fica salvo no Local até parear.',
    TrackerKind.anilist =>
      item.endpointType != 'anime'
          ? 'AniList é só anime.'
          : 'Este anime ainda não pareou com a AniList.',
  };
}
