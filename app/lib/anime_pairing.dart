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
    'overview',
    'genres',
    'tags',
    'studios',
    'rating',
    'runtime',
    'year',
    'animeType',
    'externalPosterUrl',
    'externalFanartUrl',
  ]) {
    if (has(over[key])) base[key] = over[key];
  }
  // Capa AniList é URL completa: some o caminho Simkl pra
  // não disputar com ela na hora de exibir.
  if (has(over['externalPosterUrl'])) base['posterPath'] = null;
  if (has(over['externalFanartUrl'])) base['fanartPath'] = null;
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
