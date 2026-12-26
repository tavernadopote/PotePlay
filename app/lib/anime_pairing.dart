import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'simkl.dart';

/// AniList é a base principal de metadado de anime; Simkl é
/// o rastreio (decisão do Leandro, 22/12/2026 — desenho em
/// docs/anilist-base-anime.md). Interruptor único: desligado,
/// anime volta a ser Simkl puro, como antes.
const aniListAnimeBaseEnabled = true;

/// Um par de IDs resolvido entre os bancos de anime.
/// Qualquer lado pode faltar (anime novo sem MAL, por ex.);
/// o par vale pelo que liga.
class AnimePair {
  const AnimePair({
    this.anilistId,
    this.malId,
    this.simklId,
    required this.resolvedAt,
    this.negative = false,
  });

  final String? anilistId;
  final String? malId;
  final int? simklId;
  final DateTime resolvedAt;

  /// Não achou pareamento: vale só por [negativeTtl], porque
  /// anime novo ganha entrada no Simkl com o tempo.
  final bool negative;

  static const negativeTtl = Duration(days: 7);

  bool get isEmpty => anilistId == null && malId == null && simklId == null;

  bool expiredAt(DateTime now) =>
      negative && now.difference(resolvedAt) > negativeTtl;

  Map<String, dynamic> toJson() => {
    if (anilistId != null) 'a': anilistId,
    if (malId != null) 'm': malId,
    if (simklId != null) 's': simklId,
    't': resolvedAt.millisecondsSinceEpoch,
    if (negative) 'n': true,
  };

  static AnimePair? fromJson(Map<String, dynamic> j) {
    final t = (j['t'] as num?)?.toInt();
    if (t == null) return null;
    return AnimePair(
      anilistId: j['a']?.toString(),
      malId: j['m']?.toString(),
      simklId: (j['s'] as num?)?.toInt(),
      resolvedAt: DateTime.fromMillisecondsSinceEpoch(t),
      negative: j['n'] == true,
    );
  }
}

/// Cache local de pares anilist↔mal↔simkl: parear é o
/// trabalho chato, então pareia uma vez e vale pra sempre
/// no aparelho. Teto com despejo dos mais antigos (TV
/// fraca não guarda mapa infinito).
class AnimePairingCache {
  AnimePairingCache({DateTime Function()? clock, this.capacity = 2000})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final int capacity;

  static const _prefsKey = 'anime_pairing_cache_v1';

  final _byAnilist = <String, AnimePair>{};
  final _byMal = <String, AnimePair>{};
  final _bySimkl = <int, AnimePair>{};
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      for (final e in list.whereType<Map>()) {
        final pair = AnimePair.fromJson(e.cast<String, dynamic>());
        if (pair != null && !pair.isEmpty) _index(pair);
      }
    } catch (_) {
      // Cache ilegível = cache vazio; pareamento refaz.
    }
  }

  void _index(AnimePair pair) {
    if (pair.anilistId != null) _byAnilist[pair.anilistId!] = pair;
    if (pair.malId != null) _byMal[pair.malId!] = pair;
    if (pair.simklId != null) _bySimkl[pair.simklId!] = pair;
  }

  Future<void> _save() async {
    try {
      final all = <AnimePair>{
        ..._byAnilist.values,
        ..._byMal.values,
        ..._bySimkl.values,
      }.toList()..sort((a, b) => a.resolvedAt.compareTo(b.resolvedAt));
      final kept = all.length > capacity
          ? all.sublist(all.length - capacity)
          : all;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode([for (final p in kept) p.toJson()]),
      );
    } catch (_) {}
  }

  /// Par conhecido por qualquer um dos IDs, ou null.
  /// Negativo vencido some e volta null (tenta de novo).
  Future<AnimePair?> lookup({
    String? anilistId,
    String? malId,
    int? simklId,
  }) async {
    await _load();
    final pair =
        (anilistId != null ? _byAnilist[anilistId] : null) ??
        (malId != null ? _byMal[malId] : null) ??
        (simklId != null ? _bySimkl[simklId] : null);
    if (pair == null) return null;
    if (pair.expiredAt(_clock())) {
      if (pair.anilistId != null) _byAnilist.remove(pair.anilistId);
      if (pair.malId != null) _byMal.remove(pair.malId);
      if (pair.simklId != null) _bySimkl.remove(pair.simklId);
      return null;
    }
    return pair;
  }

  /// Grava (ou completa) um par a partir de um item que já
  /// traz IDs dos dois lados. Item sem pelo menos dois IDs
  /// não ensina nada ao cache.
  Future<void> recordFromItem(MediaItem item) async {
    final anilistId = item.ids['anilist'];
    final malId = item.malId;
    final simklId = item.simklId;
    final known = [
      anilistId,
      malId,
      if (simklId != null) '$simklId',
    ].whereType<String>().length;
    if (known < 2) return;
    await record(
      AnimePair(
        anilistId: anilistId,
        malId: malId,
        simklId: simklId,
        resolvedAt: _clock(),
      ),
    );
  }

  Future<void> record(AnimePair pair) async {
    if (pair.isEmpty) return;
    await _load();
    // Completa com o que já se sabia: par novo com anilist+simkl
    // não apaga o mal que o cache já tinha daquele anilist.
    final before = await lookup(
      anilistId: pair.anilistId,
      malId: pair.malId,
      simklId: pair.simklId,
    );
    _index(
      AnimePair(
        anilistId: pair.anilistId ?? before?.anilistId,
        malId: pair.malId ?? before?.malId,
        simklId: pair.simklId ?? before?.simklId,
        resolvedAt: pair.resolvedAt,
        negative: pair.negative,
      ),
    );
    await _save();
  }

  /// Grava vários pares de uma vez (grade inteira) com uma
  /// escrita só no disco — gravar um por um numa página de
  /// 50 títulos era 50 escritas do cache inteiro.
  Future<void> recordAll(Iterable<AnimePair> pairs) async {
    final list = pairs.where((p) => !p.isEmpty).toList();
    if (list.isEmpty) return;
    await _load();
    for (final pair in list) {
      final before = await lookup(
        anilistId: pair.anilistId,
        malId: pair.malId,
        simklId: pair.simklId,
      );
      _index(
        AnimePair(
          anilistId: pair.anilistId ?? before?.anilistId,
          malId: pair.malId ?? before?.malId,
          simklId: pair.simklId ?? before?.simklId,
          resolvedAt: pair.resolvedAt,
          // Negativo não apaga pareamento positivo conhecido;
          // positivo novo sempre vence negativo antigo.
          negative: pair.negative && (before?.negative ?? true),
        ),
      );
    }
    await _save();
  }

  Future<void> recordNegative({String? anilistId, String? malId}) async {
    if (anilistId == null && malId == null) return;
    await record(
      AnimePair(
        anilistId: anilistId,
        malId: malId,
        resolvedAt: _clock(),
        negative: true,
      ),
    );
  }
}

/// Instância do aparelho (pareamento é fato do título, não
/// do perfil — vale pra família inteira).
final animePairingCache = AnimePairingCache();

/// Aplica IDs/fontes pareados num item sem tocar no resto
/// (status pessoal e nota do usuário sobrevivem ao roundtrip
/// do cache — `status`/`userRating` vão no JSON).
MediaItem _withPairing(
  MediaItem item, {
  String? anilistId,
  String? malId,
  int? simklId,
}) {
  final ids = {
    ...item.ids,
    'anilist': ?anilistId,
    'mal': ?malId,
  };
  final sources = <String>{
    if (ids['anilist'] != null) 'anilist',
    if ((simklId ?? item.simklId) != null) 'simkl',
    ...item.sources,
  }.toList();
  final sameIds =
      ids.length == item.ids.length &&
      ids.entries.every((e) => item.ids[e.key] == e.value);
  if (sameIds &&
      (simklId == null || simklId == item.simklId) &&
      sources.length == item.sources.length &&
      sources.every(item.sources.contains)) {
    return item;
  }
  return MediaItem.fromCacheJson({
    ...item.toCacheJson(full: true),
    'ids': ids,
    'simklId': simklId ?? item.simklId,
    'sources': sources,
  });
}

/// Pareamento em lote da grade (Leandro, 22/12/2026): card
/// de anime conhecido no Simkl E na AniList mostrava só um
/// ícone porque cada perna da lista trazia só os IDs dela —
/// Simkl fino sem id AniList, AniList sem simklId, e o mesmo
/// título nas duas pernas nem fundia (chave de dedupe Simkl
/// × MAL). Aqui, por página e sem chamada por título:
///
/// 1. Mesmo MAL nas duas pernas funde num card só
///    (metadado AniList, rastreio Simkl).
/// 2. Cache de pares completa quem já foi pareado antes.
/// 3. Base local completa simklId de item AniList pelo MAL
///    ([simklIdForMal], sem rede e sem cota do Simkl).
/// 4. Item Simkl com MAL e sem AniList entra numa consulta
///    AniList em lote ([fetchAniListIdsByMal], `idMal_in`);
///    quem não volta ganha negativo de 7 dias no cache pra
///    grade não reconsultar a cada abertura.
///
/// Falha da consulta em lote não derruba a grade: devolve o
/// que cache/base local já parearam. Nada é inventado —
/// ícone só entra com ID provado.
Future<List<MediaItem>> pairAnimeGridItems(
  List<MediaItem> items, {
  AnimePairingCache? cache,
  Future<Map<int, int>> Function(List<int> malIds)? fetchAniListIdsByMal,
  int? Function(String malId)? simklIdForMal,
}) async {
  if (!aniListAnimeBaseEnabled ||
      !items.any((i) => i.endpointType == 'anime')) {
    return items;
  }
  final pairs = cache ?? animePairingCache;

  // 1) Funde duplicado Simkl × AniList do mesmo MAL.
  final out = <MediaItem>[];
  final indexByMal = <String, int>{};
  for (final item in items) {
    final mal = item.endpointType == 'anime' ? item.malId : null;
    final at = mal == null ? null : indexByMal[mal];
    if (at == null) {
      if (mal != null) indexByMal[mal] = out.length;
      out.add(item);
      continue;
    }
    final current = out[at];
    // Conflito de simklId = obras diferentes com MAL igual
    // (dado errado de alguma fonte): não funde.
    if (current.simklId != null &&
        item.simklId != null &&
        current.simklId != item.simklId) {
      out.add(item);
      continue;
    }
    final simklSide = current.simklId != null ? current : item;
    final anilistSide = current.ids['anilist'] != null ? current : item;
    out[at] =
        simklSide.simklId != null && anilistSide.ids['anilist'] != null
        ? preferAniListMetadata(simklSide, anilistSide)
        : current.mergedWith(item);
  }

  // 2) Cache de pares + base local (sem rede).
  final negativeMal = <String>{};
  for (var i = 0; i < out.length; i++) {
    var item = out[i];
    if (item.endpointType != 'anime') continue;
    final known = await pairs.lookup(
      anilistId: item.ids['anilist'],
      malId: item.malId,
      simklId: item.simklId,
    );
    if (known != null) {
      if (known.negative) {
        if (item.malId != null) negativeMal.add(item.malId!);
      } else {
        item = _withPairing(
          item,
          anilistId: known.anilistId,
          malId: known.malId,
          simklId: known.simklId,
        );
      }
    }
    if (item.simklId == null && item.malId != null && simklIdForMal != null) {
      final simklId = simklIdForMal(item.malId!);
      if (simklId != null) item = _withPairing(item, simklId: simklId);
    }
    out[i] = item;
  }

  // 3) AniList em lote pros Simkl com MAL sem pareamento.
  final wanted = <int>{
    for (final item in out)
      if (item.endpointType == 'anime' &&
          item.ids['anilist'] == null &&
          item.malId != null &&
          !negativeMal.contains(item.malId) &&
          int.tryParse(item.malId!) != null)
        int.parse(item.malId!),
  };
  final learned = <AnimePair>[];
  final notFoundMal = <String>{};
  if (wanted.isNotEmpty && fetchAniListIdsByMal != null) {
    try {
      final found = await fetchAniListIdsByMal(wanted.toList());
      for (var i = 0; i < out.length; i++) {
        final item = out[i];
        final mal = int.tryParse(item.malId ?? '');
        final anilistId = mal == null ? null : found[mal];
        if (anilistId != null && item.ids['anilist'] == null) {
          out[i] = _withPairing(item, anilistId: '$anilistId');
        }
      }
      final now = DateTime.now();
      for (final mal in wanted) {
        if (!found.containsKey(mal)) notFoundMal.add('$mal');
        learned.add(
          AnimePair(
            anilistId: found[mal]?.toString(),
            malId: '$mal',
            resolvedAt: now,
            negative: !found.containsKey(mal),
          ),
        );
      }
    } catch (_) {
      // Sem rede/limite AniList: grade segue com o pareado
      // local; nada de negativo gravado por falha de rede.
    }
  }

  // 4) Ensina o cache com tudo que a página provou.
  final now = DateTime.now();
  for (final item in out) {
    if (item.endpointType != 'anime') continue;
    // Sem AniList confirmado: o par Simkl x MAL positivo
    // apagaria o negativo e a grade reconsultaria sempre.
    if (item.ids['anilist'] == null &&
        (notFoundMal.contains(item.malId) ||
            negativeMal.contains(item.malId))) {
      continue;
    }
    final known = [
      item.ids['anilist'],
      item.malId,
      if (item.simklId != null) '${item.simklId}',
    ].whereType<String>().length;
    if (known >= 2) {
      learned.add(
        AnimePair(
          anilistId: item.ids['anilist'],
          malId: item.malId,
          simklId: item.simklId,
          resolvedAt: now,
        ),
      );
    }
  }
  await pairs.recordAll(learned);
  return out;
}

/// Fusão com preferência AniList no metadado de anime:
/// título/sinopse/gêneros/tags/capa/estúdios/nota vêm da
/// AniList quando ela traz; identidade e rastreio
/// (simklId, episódios, classificação, nota do usuário)
/// continuam do Simkl. Classificação: o mais restritivo
/// vence (AniList adulto = Rx soma, nunca afrouxa).
MediaItem preferAniListMetadata(MediaItem simkl, MediaItem anilist) {
  final base = simkl.toCacheJson(full: true);
  final over = anilist.toCacheJson(full: true);
  bool has(dynamic v) =>
      v != null &&
      (v is! String || v.trim().isNotEmpty) &&
      (v is! List || v.isNotEmpty);
  for (final key in [
    'title',
    'enTitle',
    'genres',
    'tags',
    'studios',
    'rating',
    'runtime',
    'year',
    'animeType',
    'externalPosterUrl',
  ]) {
    if (has(over[key])) base[key] = over[key];
  }
  // Capa AniList é a principal, mas o caminho Simkl FICA
  // como reserva (Leandro, 26/12/2026): capa AniList em
  // formato que não cabe no molde pôster (horizontal/
  // quadrada cortada no card) desce pra capa do Simkl, e
  // só sem alternativa nenhuma a inadequada é adaptada.
  // posterCandidates ordena principal > Simkl > reservas.
  // Sinopse: AniList não rebaixa a completa que já existe
  // (mesmo defeito do outdoor, Leandro 25/12/2026: página
  // abria com sinopse longa e o enriquecimento trocava por
  // uma encurtada). Só entra se for mais completa no mesmo
  // idioma; português conhecido não cai pra inglês dela.
  base['overview'] = betterOverview(simkl.overview, anilist.overview);
  // Outdoor: banner AniList é faixa larga e baixa
  // (~1900x400), não fanart 16:9 — nunca rebaixa o
  // outdoor que já existe (print PC JoJo 25/12/2026:
  // fanart correta no carregamento, faixa cortada depois
  // do enriquecimento). Só entra como reserva, quando a
  // obra não tem outdoor nenhum.
  if (!has(base['fanartPath']) &&
      !has(base['externalFanartUrl']) &&
      has(over['externalFanartUrl'])) {
    base['externalFanartUrl'] = over['externalFanartUrl'];
  }
  // Relações AniList (temporadas) só entram se o Simkl não
  // trouxe as dele — grafo dela é melhor, mas o dele já
  // está pareado com rastreio.
  if (!has(base['relations']) && has(over['relations'])) {
    base['relations'] = over['relations'];
  }
  // Adulto AniList aperta a trava; nunca afrouxa a do Simkl.
  final simklAge = simkl.certificationAge ?? -1;
  final anilistAge = anilist.certificationAge ?? -1;
  if (anilistAge > simklAge) base['certification'] = anilist.certification;
  base['posterAlternatives'] = {
    ...simkl.posterAlternatives,
    ...anilist.posterAlternatives,
  }.toList();
  base['ids'] = {...simkl.ids, ...anilist.ids};
  base['sources'] = [
    'anilist',
    ...simkl.sources.where((s) => s != 'anilist'),
    if (simkl.sources.isEmpty && simkl.simklId != null) 'simkl',
  ];
  // Alternativos: união, AniList primeiro.
  final seen = <String>{};
  base['altTitles'] = [
    for (final a in [...anilist.altTitles, ...simkl.altTitles])
      if (seen.add(a.name.toLowerCase())) {'name': a.name, 'type': a.type},
  ];
  return MediaItem.fromCacheJson(base);
}

/// Cadeia de temporadas a partir das relações AniList:
/// PREQUEL(s) em ordem, o título atual, SEQUEL(s) em ordem.
/// SIDE_STORY/SPIN_OFF/ALTERNATIVE não são temporada.
/// Devolve os itens na ordem de exibição (Temporada 1..N);
/// [current] entra marcado pelo próprio objeto.
List<MediaItem> seasonChainOf(MediaItem current, List<MediaItem> relations) {
  final prequels = relations.where((r) => r.relationType == 'PREQUEL').toList()
    ..sort((a, b) => (a.year ?? 0).compareTo(b.year ?? 0));
  final sequels = relations.where((r) => r.relationType == 'SEQUEL').toList()
    ..sort((a, b) => (a.year ?? 0).compareTo(b.year ?? 0));
  return [...prequels, current, ...sequels];
}
