import 'simkl.dart';
import 'tmdb.dart';

/// Página da mídia unificada (Leandro, 22/12/2026): o Detalhe
/// não fica refém da fonte que abriu o título. Cada campo vem
/// de quem tem melhor — com duas regras de prioridade:
///
/// 1. **A prioridade é do tipo, não da fonte de abertura**
///    (Leandro, 22/12/2026): anime AniList na frente,
///    filme/série TMDB, Simkl rastreio/reserva, Trakt
///    completa, extensão por último. Abrir pelo Simkl não
///    faz a página "ser do Simkl" se AniList/TMDB têm o
///    dado melhor — é a mesma página padronizada sempre.
/// 2. **No que o prioritário não tem — ou tem pior — entra
///    o melhor serviço daquele dado**: sinopse localizada
///    do TMDB vence a em inglês do Simkl/AniList; elenco é
///    do TMDB; episódio que uma fonte não lista vem da
///    extensão/AniList/TMDB; capa que falta vem de quem
///    tiver. Sem login primeiro (AniList público, extensão
///    instalada, Simkl público); com login/chave o que só
///    existe logado também entra (rastreio, TMDB).
///
/// Sem campo decorativo: fonte sem o dado simplesmente não
/// participa daquele campo, e nada é inventado.

/// Fontes que podem abrir/alimentar um Detalhe.
const mediaSources = ['tmdb', 'simkl', 'anilist', 'trakt', 'extension'];

/// Só mídia de assistir (Leandro, 22/12/2026): anime,
/// filme, série, OVA, ONA, especial — mangá/light novel/
/// one-shot não entram em relacionados/recomendados/
/// similares, mesmo se uma fonte/cache antigo trouxer.
/// A AniList já corta no parse; isto é a segunda trava,
/// pra nenhuma fonte misturar leitura com vídeo.
bool isWatchableMedia(MediaItem item) {
  if (!const {'anime', 'movies', 'tv'}.contains(item.endpointType)) {
    return false;
  }
  final format = (item.animeType ?? '').toLowerCase();
  return !const {
    'manga',
    'mangas',
    'novel',
    'novels',
    'light_novel',
    'light novel',
    'one_shot',
    'one-shot',
    'oneshot',
  }.contains(format);
}

/// Melhor serviço por tipo, do melhor pro reserva (sem
/// contar a origem, que sempre vai pra frente): filme/série
/// TMDB lidera metadado, anime é AniList; Simkl é rastreio e
/// reserva; Trakt completa filme/série; extensão é último
/// recurso de metadado (mas pode ser a única com episódios).
List<String> bestServiceOrder(String endpointType) => endpointType == 'anime'
    ? const ['anilist', 'tmdb', 'simkl', 'trakt', 'extension']
    : const ['tmdb', 'simkl', 'trakt', 'anilist', 'extension'];

/// De onde este título foi aberto: frente da lista de fontes
/// quando ela existe; senão infere dos IDs (item só AniList,
/// só TMDB, só extensão...). Null = origem desconhecida
/// (biblioteca local antiga), aí vale só o melhor serviço.
String? originSourceOf(MediaItem item) {
  for (final s in item.sources) {
    if (mediaSources.contains(s)) return s;
  }
  if (item.ids['anilist'] != null && item.simklId == null) return 'anilist';
  if (item.tmdbId != null && item.simklId == null && item.sourceId == null) {
    return 'tmdb';
  }
  if (item.sourceId != null && item.simklId == null) return 'extension';
  if (item.simklId != null) return 'simkl';
  return null;
}

/// Ordem de prioridade efetiva: a do tipo, sempre — a
/// origem ([origin], mantida por compatibilidade) não
/// passa na frente do melhor serviço. Anime aberto pelo
/// Simkl continua AniList primeiro, como no selo do card.
List<String> mergePriority(String endpointType, String? origin) =>
    bestServiceOrder(endpointType);

/// Título normalizado pra pareamento por nome (sem acento,
/// pontuação ou caixa): só casa título exato assim, nunca
/// "parecido" — parear errado é pior que não parear.
String normalizedTitle(String value) {
  const accents = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };
  final lower = value.toLowerCase();
  final plain = lower.split('').map((c) => accents[c] ?? c).join();
  return plain.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Candidato de outra fonte é o mesmo título? Exige título
/// (ou alternativo) exato normalizado e ano igual ou ±1
/// quando os dois anos são conhecidos.
bool sameTitleCandidate(
  MediaItem item, {
  required Iterable<String?> candidateTitles,
  int? candidateYear,
}) {
  if (item.year != null &&
      candidateYear != null &&
      (item.year! - candidateYear).abs() > 1) {
    return false;
  }
  final mine = {
    normalizedTitle(item.title),
    if (item.enTitle != null) normalizedTitle(item.enTitle!),
    if (item.localizedTitle != null) normalizedTitle(item.localizedTitle!),
    for (final t in item.altTitles) normalizedTitle(t.name),
  }..remove('');
  return candidateTitles
      .whereType<String>()
      .map(normalizedTitle)
      .any((t) => t.isNotEmpty && mine.contains(t));
}

bool _hasText(String? v) => v != null && v.trim().isNotEmpty;

/// Mescla as versões do mesmo título vindas de cada fonte
/// ([bySource]: 'tmdb'|'simkl'|'anilist'|'trakt'|'extension').
///
/// - Identidade/capa/ano/status: origem vence; faltando nela,
///   o melhor serviço que tiver.
/// - Sinopse: a mais completa no idioma da pessoa
///   ([overviewLanguage], padrão pt) — [localizedOverview]
///   do TMDB entra como candidata nesse idioma, mas sinopse
///   curta de fonte prioritária nunca rebaixa a completa
///   que outra fonte (ou a abertura) já tinha, e inglês
///   longo não passa português (Leandro, 25/12/2026).
/// - Gêneros/tags/IDs/títulos alternativos: união (nada some,
///   trava adulta não afrouxa — classificação mais restritiva
///   vence, como já faz o `mergedWith`).
/// - Relações/recomendados/similares: união sem duplicar,
///   na ordem de prioridade.
/// - Identidade de rastreio (simklId, ids, sourceId) nunca se
///   perde na mescla.
MediaItem mergeMediaSources(
  Map<String, MediaItem> bySource, {
  String? origin,
  String? localizedOverview,
  String? overviewLanguage,
}) {
  final present = {
    for (final e in bySource.entries)
      if (mediaSources.contains(e.key)) e.key: e.value,
  };
  if (present.isEmpty) {
    throw ArgumentError('mergeMediaSources sem nenhuma fonte');
  }
  final any = present.values.first;
  final priority = mergePriority(any.endpointType, origin);
  // Aplica do reserva pro prioritário: no mergedWith quem
  // entra por último vence campo a campo, e uniões acumulam.
  MediaItem? merged;
  for (final source in priority.reversed) {
    final item = present[source];
    if (item == null) continue;
    merged = merged == null ? item : merged.mergedWith(item);
  }
  var out = merged!;
  // Sinopse: candidata localizada (idioma declarado) contra
  // a de cada fonte, na ordem de prioridade — vence a mais
  // completa no idioma da pessoa, sem rebaixar a que já
  // estava na tela quando a próxima fonte chega.
  String? best = _hasText(localizedOverview) ? localizedOverview!.trim() : null;
  String? bestLang = best == null ? null : (overviewLanguage ?? 'pt-BR');
  for (final source in priority) {
    final candidate = present[source]?.overview;
    if (!_hasText(candidate)) continue;
    final winner = betterOverview(
      best,
      candidate,
      preferredLanguage: overviewLanguage,
      currentLanguage: bestLang,
    );
    if (winner != best) {
      best = winner;
      bestLang = null; // idioma da vencedora passa a ser detectado
    }
  }
  if (best != null && best != out.overview) {
    out = MediaItem.fromCacheJson({
      ...out.toCacheJson(full: true),
      'overview': best,
    });
  }
  // Relações/recomendados/similares: união na ordem de
  // prioridade (o mergedWith sozinho ficava só com a lista
  // do vencedor e perdia a do reserva).
  List<MediaItem> unionOf(List<MediaItem> Function(MediaItem) pick) {
    final seen = <String>{};
    final list = <MediaItem>[];
    for (final source in priority) {
      final item = present[source];
      if (item == null) continue;
      for (final related in pick(item)) {
        if (!isWatchableMedia(related)) continue;
        final key = related.simklId != null
            ? 'simkl|${related.endpointType}|${related.simklId}'
            : related.tmdbId != null
            ? 'tmdb|${related.endpointType}|${related.tmdbId}'
            : 'title|${related.endpointType}|'
                  '${related.title.toLowerCase()}|${related.year}';
        if (seen.add(key)) list.add(related);
      }
    }
    return list;
  }

  final relations = unionOf((i) => i.relations);
  final recommendations = unionOf((i) => i.recommendations);
  final similar = unionOf((i) => i.similar);
  if (relations.isNotEmpty ||
      recommendations.isNotEmpty ||
      similar.isNotEmpty) {
    out = MediaItem.fromCacheJson({
      ...out.toCacheJson(full: true),
      if (relations.isNotEmpty)
        'relations': [for (final r in relations) r.toCacheJson(full: true)],
      if (recommendations.isNotEmpty)
        'recommendations': [
          for (final r in recommendations) r.toCacheJson(full: true),
        ],
      if (similar.isNotEmpty)
        'similar': [for (final r in similar) r.toCacheJson(full: true)],
    });
  }
  // Fontes conhecidas na ordem de prioridade (selo da capa e
  // origem estável pra próxima abertura).
  final known = [
    for (final s in priority)
      if (present.containsKey(s)) s,
  ];
  return out.withSources(known, iconUrl: out.extensionIconUrl);
}

/// Episódios unificados: união por temporada|número de todas
/// as listas ([lists] já em ordem de prioridade — origem
/// primeiro). Episódio que só uma fonte lista entra; campo
/// que falta numa (título, sinopse, foto, data, duração, id
/// da extensão) completa da outra. Numeração/marcação não
/// muda: quem manda no episódio é a lista prioritária.
List<EpisodeItem> mergeEpisodeLists(List<List<EpisodeItem>> lists) {
  final byKey = <String, EpisodeItem>{};
  for (final list in lists) {
    for (final ep in list) {
      final current = byKey[ep.key];
      if (current == null) {
        byKey[ep.key] = ep;
        continue;
      }
      byKey[ep.key] = EpisodeItem(
        number: current.number,
        season: current.season,
        title: _hasText(current.title) ? current.title : ep.title,
        description: _hasText(current.description)
            ? current.description
            : ep.description,
        runtime: current.runtime ?? ep.runtime,
        date: current.date ?? ep.date,
        imgPath: _hasText(current.imgPath) ? current.imgPath : ep.imgPath,
        isSpecial: current.isSpecial || ep.isSpecial,
        aired: current.aired && ep.aired,
        tvdbSeason: current.tvdbSeason ?? ep.tvdbSeason,
        tvdbEpisode: current.tvdbEpisode ?? ep.tvdbEpisode,
        sourceId: current.sourceId ?? ep.sourceId,
      );
    }
  }
  final out = byKey.values.toList()
    ..sort((a, b) {
      final bySeason = (a.season ?? 1).compareTo(b.season ?? 1);
      return bySeason != 0 ? bySeason : a.number.compareTo(b.number);
    });
  return out;
}

/// Completa a lista de episódios de anime até a contagem
/// conhecida do título ([MediaItem.epCount], venha ela do
/// Simkl, da AniList ou de outra fonte pareada).
///
/// Caso Mesu wo Karu Mura (22/12/2026): a página dizia
/// "2 episódios" no cabeçalho, mas a lista abria vazia —
/// nenhuma fonte listava os episódios um a um, e a reserva
/// só gerava pela contagem se a AniList fosse consultada e
/// devolvesse vazio. Contagem conhecida de anime já lançado
/// é dado, não invenção: os números que faltam viram
/// episódios numerados (fonte pedida com número, marcação
/// funciona) e as fontes continuam completando
/// título/sinopse/foto por cima deles na união.
///
/// Traves: só anime (série de TV tem temporada, contagem
/// total não diz em qual temporada cada episódio mora);
/// título ainda não lançado ou de ano futuro não ganha
/// episódio; lista que já passa da contagem fica como está
/// (a fonte sabe mais que a contagem velha). Contagem de
/// anime em lançamento é total planejado, não exibido:
/// completa até o fim só concluído ou de ano passado; em
/// lançamento, só fecha buraco até o maior número que uma
/// fonte já lista (OVA/ONA/especial sem lista ganha o 1).
List<EpisodeItem> completeEpisodesFromCount(
  List<EpisodeItem> episodes,
  MediaItem item, {
  DateTime? now,
}) {
  if (item.endpointType != 'anime') return episodes;
  final format = (item.animeType ?? '').toLowerCase();
  if (const {'movies', 'movie', 'music'}.contains(format)) {
    return episodes;
  }
  final count = item.epCount;
  if (count == null || count <= 0) return episodes;
  final status = (item.status ?? '').toLowerCase().replaceAll(' ', '_');
  if (const {'not_yet_released', 'upcoming', 'unreleased'}.contains(status)) {
    return episodes;
  }
  final today = now ?? DateTime.now();
  if (item.year != null && item.year! > today.year) return episodes;
  final capped = count > 3000 ? 3000 : count;
  final known = {
    for (final e in episodes)
      if (!e.isSpecial && (e.season == null || e.season == 1)) e.number,
  };
  final finished =
      const {'finished', 'ended', 'completed'}.contains(status) ||
      (item.year != null && item.year! < today.year);
  final int limit;
  if (finished) {
    limit = capped;
  } else if (known.isNotEmpty) {
    final highest = known.reduce((a, b) => a > b ? a : b);
    limit = highest < capped ? highest : capped;
  } else if (const {'ovas', 'onas', 'specials'}.contains(format) &&
      status == 'releasing') {
    limit = 1;
  } else {
    return episodes;
  }
  if ([for (var n = 1; n <= limit; n++) n].every(known.contains)) {
    return episodes;
  }
  return mergeEpisodeLists([
    episodes,
    [
      for (var n = 1; n <= limit; n++)
        if (!known.contains(n))
          EpisodeItem(number: n, season: 1, runtime: item.runtime),
    ],
  ]);
}

/// Elenco de reserva do meta da extensão (protocolo Stremio:
/// `cast`/`actors` como lista de nomes). Sem foto nem
/// personagem — é reserva honesta quando não há TMDB; com
/// TMDB, o elenco dele (foto+personagem+filmografia) vence.
List<CastMember> castFromExtensionMeta(Map<String, dynamic> meta) {
  final raw = meta['cast'] ?? meta['actors'];
  if (raw is! List) return const [];
  final seen = <String>{};
  return [
    for (final name in raw)
      if ('$name'.trim().isNotEmpty && seen.add('$name'.trim().toLowerCase()))
        CastMember(name: '$name'.trim()),
  ];
}

/// Elenco unificado: TMDB primeiro (melhor serviço de elenco);
/// nome que só a extensão conhece completa o fim da lista.
List<CastMember> mergeCast(List<CastMember> primary, List<CastMember> extra) {
  if (primary.isEmpty) return extra;
  final seen = {for (final c in primary) c.name.trim().toLowerCase()};
  return [
    ...primary,
    for (final c in extra)
      if (seen.add(c.name.trim().toLowerCase())) c,
  ];
}

/// Um grupo da hierarquia de créditos do Detalhe
/// (Direção, Elenco, Roteiro...), já com teto aplicado.
class DetailCreditGroup {
  const DetailCreditGroup(this.label, this.members);
  final String label;
  final List<CastMember> members;
}

/// Grupo de uma função de equipe (TMDB job / AniList
/// staff role), ou null pra função fora da hierarquia
/// (assistente, diretor de episódio/animação/arte/
/// elenco, som...): a seção é dos nomes principais,
/// não da ficha técnica inteira.
String? creditGroupOfJob(String? job) {
  final j = (job ?? '').trim().toLowerCase();
  if (j.isEmpty) return null;
  // Fotografia primeiro: "Director of Photography"
  // contém director, mas não é direção.
  if (j.contains('photography') || j.contains('cinematography')) {
    return 'Fotografia';
  }
  if (j.contains('composer') || j == 'music' || j.endsWith(' music')) {
    return 'Trilha sonora';
  }
  if (j.contains('editor') || j.contains('editing')) return 'Montagem';
  if (j.contains('screenplay') ||
      j.contains('writer') ||
      j.contains('teleplay') ||
      j.contains('script') ||
      j.contains('series composition') ||
      j == 'story' ||
      j == 'novel') {
    return 'Roteiro';
  }
  if (j.contains('producer') || j.contains('production')) {
    return 'Produção';
  }
  // Criação (created_by do TMDB, Original Creator da
  // AniList) mora na Direção: sem grupo "Criação"
  // duplicado embaixo quando os créditos já cobrem.
  if (j.contains('creator') || j == 'criação') return 'Direção';
  if (j.contains('director') &&
      !j.contains('assistant') &&
      !j.contains('episode') &&
      !j.contains('animation') &&
      !j.contains('art') &&
      !j.contains('casting') &&
      !j.contains('sound')) {
    return 'Direção';
  }
  return null;
}

/// Créditos hierárquicos do Detalhe (Leandro,
/// 01/01/2027): Direção 1–3, Elenco até 20, Roteiro
/// 1–4, Produção 2–5, Fotografia/Montagem/Trilha 1–2
/// cada — teto é máximo, nunca inventa nome pra
/// fechar o mínimo. [cast] é elenco (sem job), [crew]
/// equipe (com job) e [creators] a criação do TMDB,
/// que entra na Direção se ainda não estiver lá.
/// A mesma pessoa pode estar em dois grupos (dirigiu
/// e escreveu); dentro do grupo, uma vez só.
List<DetailCreditGroup> hierarchicalCredits({
  required List<CastMember> cast,
  List<CastMember> crew = const [],
  List<CastMember> creators = const [],
}) {
  const caps = {
    'Direção': 3,
    'Elenco': 20,
    'Roteiro': 4,
    'Produção': 5,
    'Fotografia': 2,
    'Montagem': 2,
    'Trilha sonora': 2,
  };
  final byGroup = <String, List<CastMember>>{
    for (final label in caps.keys) label: [],
  };
  final seenInGroup = <String, Set<String>>{
    for (final label in caps.keys) label: {},
  };
  void add(String label, CastMember member) {
    if (member.name.trim().isEmpty) return;
    if (byGroup[label]!.length >= caps[label]!) return;
    if (!seenInGroup[label]!.add(member.name.trim().toLowerCase())) return;
    byGroup[label]!.add(member);
  }

  for (final member in crew) {
    final label = creditGroupOfJob(member.job);
    if (label != null) add(label, member);
  }
  for (final creator in creators) {
    add(
      'Direção',
      CastMember(
        name: creator.name,
        id: creator.id,
        job: creator.job ?? 'Criação',
        profilePath: creator.profilePath,
        photoUrlOverride: creator.photoUrlOverride,
      ),
    );
  }
  for (final member in cast) {
    // Item com job que caiu na lista de elenco (fonte
    // misturada) vai pro grupo da função, não pro Elenco.
    final label = creditGroupOfJob(member.job);
    add(label ?? 'Elenco', member);
  }
  return [
    for (final label in caps.keys)
      if (byGroup[label]!.isNotEmpty) DetailCreditGroup(label, byGroup[label]!),
  ];
}

/// Um item da galeria da capa do Detalhe: arte ou
/// trailer (miniatura do YouTube + tocar no popup).
class DetailGalleryEntry {
  const DetailGalleryEntry({
    required this.url,
    this.trailer,
    this.isCover = false,
  });
  final String url;
  final TrailerInfo? trailer;
  final bool isCover;
  bool get isTrailer => trailer != null;
  String get thumbUrl => trailer?.thumbUrl ?? url;
  String get label =>
      trailer != null ? trailer!.name : (isCover ? 'Capa' : 'Arte');
}

/// Galeria da capa (Leandro, 01/01/2027): capa
/// primeira, trailer logo em seguida (sem botão de
/// trailer separado), depois as artes que as fontes
/// já entregam — fanart Simkl/AniList, galeria TMDB
/// e capas alternativas. Mesma arte em tamanhos
/// diferentes (w342/w500, wsrv w=) entra uma vez só.
List<DetailGalleryEntry> detailGalleryEntries({
  String? coverUrl,
  List<TrailerInfo> trailers = const [],
  List<String?> fanartUrls = const [],
  List<String> tmdbGallery = const [],
  List<String> posterAlternatives = const [],
}) {
  String artKey(String url) => url
      .replaceFirst(RegExp(r'image\.tmdb\.org/t/p/[^/]+/'), 'image.tmdb.org/')
      .replaceFirstMapped(RegExp(r'([?&])w=\d+'), (m) => '${m[1]}w=')
      .replaceFirstMapped(RegExp(r'([?&])q=\d+'), (m) => '${m[1]}q=');
  final seen = <String>{};
  final out = <DetailGalleryEntry>[];
  void addArt(String? url, {bool isCover = false}) {
    if (url == null || url.isEmpty || out.length >= 16) return;
    if (!seen.add(artKey(url))) return;
    out.add(DetailGalleryEntry(url: url, isCover: isCover));
  }

  addArt(coverUrl, isCover: true);
  for (final trailer in trailers.take(3)) {
    if (out.length >= 16) break;
    out.add(DetailGalleryEntry(url: trailer.thumbUrl, trailer: trailer));
  }
  for (final url in fanartUrls) {
    addArt(url);
  }
  for (final url in tmdbGallery) {
    addArt(url);
  }
  for (final url in posterAlternatives) {
    addArt(url);
  }
  return out;
}

/// Ordem padronizada das seções da página de conteúdo,
/// igual pra filme, série e anime (Leandro, 22/12/2026):
/// seção sem dado em nenhuma fonte pareada simplesmente não
/// aparece — nunca é inventada, mas também nunca some só
/// porque a fonte de abertura não tinha aquele dado.
const detailSectionOrder = [
  'capa/título/meta',
  'tags/gêneros',
  'disponível em + rastreio',
  'ações',
  'sinopse (localizada primeiro)',
  'episódios',
  'elenco',
  'relacionados',
  'recomendados pela comunidade',
  'similares',
  'notas e comunidade',
  'informações',
  'títulos alternativos',
  'onde assistir/emissora/estúdio/criação/coleção',
  'palavras-chave',
];

/// Nome de exibição de cada fonte pareada.
String mediaSourceLabel(String source) => switch (source) {
  'simkl' => 'Simkl',
  'anilist' => 'AniList',
  'tmdb' => 'TMDB',
  'trakt' => 'Trakt',
  'mal' => 'MyAnimeList',
  'extension' => 'Extensão',
  _ => source,
};

/// Onde este título está disponível/pareado, na ordem de
/// prioridade do tipo: fontes que já alimentaram a página
/// ([present]) + as que os IDs provam (simklId, ids
/// anilist/mal/tmdb/trakt, sourceId de extensão). É o chip
/// "Disponível em:" unificado com o rastreio — a pessoa
/// abre a página e sabe de onde a informação está vindo e
/// onde o título existe, sem precisar adivinhar.
List<String> availableSourcesOf(
  MediaItem item, {
  Iterable<String> present = const [],
}) {
  final found = <String>{
    for (final s in present)
      if (mediaSources.contains(s)) s,
    for (final s in item.sources)
      if (mediaSources.contains(s)) s,
    if (item.simklId != null) 'simkl',
    if (item.ids['anilist'] != null) 'anilist',
    if (item.tmdbId != null || item.ids['tmdb'] != null) 'tmdb',
    if (item.ids['trakt'] != null) 'trakt',
    if (item.sourceId != null) 'extension',
  };
  final order = bestServiceOrder(item.endpointType);
  return [
    for (final s in order)
      if (found.contains(s)) s,
    // MAL é pareamento conhecido (faixa fina), fora da
    // ordem de mescla: entra no fim como informação.
    if (item.malId != null) 'mal',
  ];
}

/// Fontes do selo do card, efeito carta de baralho
/// (Leandro, 22/12/2026): todos os serviços pareados
/// aparecem — três fontes, três ícones — com o ícone da
/// **prioridade do tipo** na frente (anime AniList,
/// filme/série TMDB), não o da fonte que abriu a lista:
/// clicando, a página unificada entrega a melhor
/// informação daquelas fontes. Os demais seguem ao lado,
/// atrás, esvanecendo ([cardSourceOpacity]). Mesma
/// descoberta de [availableSourcesOf]: fontes conhecidas
/// + pareamentos provados pelos IDs — nada inventado.
List<String> cardSourcesOf(MediaItem item) {
  final found = availableSourcesOf(item).toSet();
  return [
    for (final s in bestServiceOrder(item.endpointType))
      if (found.contains(s)) s,
    if (found.contains('mal')) 'mal',
  ];
}

/// Opacidade de cada carta do selo: a da frente (prioridade)
/// cheia, as de trás esvanecendo até quase sumir — dá pra
/// contar quantas fontes tem sem o selo brigar com a capa.
double cardSourceOpacity(int index) => switch (index) {
  0 => 1.0,
  1 => 0.72,
  2 => 0.52,
  3 => 0.38,
  4 => 0.28,
  _ => 0.2,
};
