import 'dart:convert';

import 'package:http/http.dart' as http;

/// Segmentos puláveis (abertura/recap/encerramento) vindos de
/// bases externas — AniSkip (anime, por ID do MyAnimeList) e
/// IntroDB (série/filme, por ID do IMDb) — e dos capítulos do
/// próprio arquivo (detectados no player).
///
/// Tudo aqui é defensivo e leve (TV de 1 GB): timeout curto,
/// qualquer falha vira lista vazia, cache só em memória da
/// sessão. Nenhuma das bases é embutida/obrigatória: sem ID ou
/// sem rede, o player segue só com os capítulos do arquivo.

/// Tipo do segmento pulável.
enum SkipSegmentKind {
  intro,
  recap,
  outro;

  /// Rótulo do botão de pular, em pt-BR.
  String get skipLabel => switch (this) {
    SkipSegmentKind.intro => 'Pular abertura',
    SkipSegmentKind.recap => 'Pular recap',
    SkipSegmentKind.outro => 'Pular encerramento',
  };
}

/// Um trecho pulável do vídeo, em tempo do arquivo.
class SkipSegment {
  const SkipSegment({
    required this.kind,
    required this.start,
    required this.end,
  });

  final SkipSegmentKind kind;
  final Duration start;
  final Duration end;

  bool get isEnding => kind == SkipSegmentKind.outro;

  bool contains(Duration position) => position >= start && position < end;

  @override
  bool operator ==(Object other) =>
      other is SkipSegment &&
      other.kind == kind &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, start, end);

  @override
  String toString() => 'SkipSegment(${kind.name}, $start–$end)';
}

/// Junta segmentos de duas origens (ex.: capítulos do arquivo +
/// base externa). [primary] vence: segmento secundário que
/// sobrepõe um primário do mesmo tipo é descartado (o capítulo
/// do arquivo é o tempo exato daquela cópia; a base é chute de
/// outra cópia). Tipos diferentes podem coexistir sobrepostos
/// (recap colado na abertura). Resultado ordenado por início.
List<SkipSegment> mergeSkipSegments(
  List<SkipSegment> primary,
  List<SkipSegment> secondary,
) {
  final out = [...primary];
  for (final s in secondary) {
    final clash = primary.any(
      (p) => p.kind == s.kind && s.start < p.end && p.start < s.end,
    );
    if (!clash && !out.contains(s)) out.add(s);
  }
  out.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : b.end.compareTo(a.end);
  });
  return out;
}

/// Segmento ativo numa posição, ou null fora de todos.
/// Sobrepostos: vence o que começou antes (recap antes da
/// abertura); empate de início, o que termina depois.
SkipSegment? activeSkipSegment(List<SkipSegment> segments, Duration position) {
  SkipSegment? best;
  for (final s in segments) {
    if (!s.contains(position)) continue;
    if (best == null ||
        s.start < best.start ||
        (s.start == best.start && s.end > best.end)) {
      best = s;
    }
  }
  return best;
}

// ---------------------------------------------------------------------------
// Parse puro (testável sem rede)
// ---------------------------------------------------------------------------

/// Teto de sanidade: abertura/recap/encerramento maior que isso
/// é dado errado da base, não segmento.
const _maxSegmentLength = Duration(minutes: 45);

SkipSegmentKind? _kindOf(Object? raw) {
  final t = raw?.toString().trim().toLowerCase();
  return switch (t) {
    'op' ||
    'mixed-op' ||
    'opening' ||
    'intro' ||
    'abertura' => SkipSegmentKind.intro,
    'recap' || 'resumo' => SkipSegmentKind.recap,
    'ed' ||
    'mixed-ed' ||
    'ending' ||
    'outro' ||
    'credits' ||
    'encerramento' => SkipSegmentKind.outro,
    _ => null,
  };
}

/// Segundos de um valor solto da base: número (s), número em
/// milissegundos (chave *_ms, tratado por quem chama) ou texto
/// "123.4" / "01:23" / "1:02:03.5". Null se não der pra ler.
double? _secondsOf(Object? raw) {
  if (raw is num) return raw.isFinite ? raw.toDouble() : null;
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;
  final plain = double.tryParse(text.replaceAll(',', '.'));
  if (plain != null) return plain.isFinite ? plain : null;
  final parts = text.split(':');
  if (parts.length < 2 || parts.length > 3) return null;
  var total = 0.0;
  for (final part in parts) {
    final v = double.tryParse(part.replaceAll(',', '.'));
    if (v == null || v < 0) return null;
    total = total * 60 + v;
  }
  return total;
}

double? _fieldSeconds(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    if (!map.containsKey(key)) continue;
    final v = _secondsOf(map[key]);
    if (v == null) continue;
    // Chave em milissegundos: converte. Sem isso, um start_ms
    // de 83000 viraria segmento às 23 horas de vídeo.
    return key.endsWith('_ms') || key.endsWith('Ms') ? v / 1000 : v;
  }
  return null;
}

SkipSegment? _segmentOf(SkipSegmentKind? kind, double? start, double? end) {
  if (kind == null || start == null || end == null) return null;
  if (start < 0 || end <= start) return null;
  final s = Duration(milliseconds: (start * 1000).round());
  final e = Duration(milliseconds: (end * 1000).round());
  if (e - s > _maxSegmentLength) return null;
  return SkipSegment(kind: kind, start: s, end: e);
}

/// Limpa uma lista bruta: ordena, tira duplicados exatos e
/// sobrepostos do mesmo tipo (fica o primeiro/mais cedo).
List<SkipSegment> _clean(List<SkipSegment> raw) {
  final sorted = [...raw]
    ..sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : b.end.compareTo(a.end);
    });
  final out = <SkipSegment>[];
  for (final s in sorted) {
    final clash = out.any(
      (o) => o.kind == s.kind && s.start < o.end && o.start < s.end,
    );
    if (!clash) out.add(s);
  }
  return out;
}

Object? _decoded(Object? json) {
  if (json is String) {
    try {
      return jsonDecode(json);
    } catch (_) {
      return null;
    }
  }
  return json;
}

/// Parse da resposta do AniSkip (já decodificada ou texto JSON).
///
/// Formato conhecido:
/// `{"found":true,"results":[{"interval":{"startTime":0.0,
/// "endTime":89.5},"skipType":"op","episodeLength":1420.0}]}`.
/// Tolera também item achatado (startTime/endTime/skipType no
/// mesmo nível). Qualquer outra coisa = lista vazia.
List<SkipSegment> parseAniSkipSegments(Object? json) {
  final root = _decoded(json);
  if (root is! Map) return const [];
  if (root['found'] == false) return const [];
  final results = root['results'];
  if (results is! List) return const [];
  final out = <SkipSegment>[];
  for (final item in results) {
    if (item is! Map) continue;
    final interval = item['interval'];
    final times = interval is Map ? interval : item;
    final seg = _segmentOf(
      _kindOf(item['skipType'] ?? item['type']),
      _fieldSeconds(times, const ['startTime', 'start_time', 'start']),
      _fieldSeconds(times, const ['endTime', 'end_time', 'end']),
    );
    if (seg != null) out.add(seg);
  }
  return _clean(out);
}

/// Parse da resposta do IntroDB (já decodificada ou texto JSON).
///
/// A base é nova e o formato pode variar, então aceita as
/// formas plausíveis: lista direta, `{"segments":[...]}` /
/// `{"data":[...]}`, item com type/kind + start/end (segundos,
/// *_ms ou "mm:ss"), e objeto por tipo
/// `{"intro":{"start":..,"end":..},"recap":{...},
/// "outro"/"credits":{...}}`. O que não reconhecer, ignora.
List<SkipSegment> parseIntroDbSegments(Object? json) {
  final root = _decoded(json);
  final out = <SkipSegment>[];

  void addItem(Object? item, [SkipSegmentKind? forcedKind]) {
    if (item is! Map) return;
    final seg = _segmentOf(
      forcedKind ??
          _kindOf(item['type'] ?? item['kind'] ?? item['segment_type']),
      _fieldSeconds(item, const [
        'start',
        'start_time',
        'startTime',
        'start_ms',
        'startMs',
      ]),
      _fieldSeconds(item, const [
        'end',
        'end_time',
        'endTime',
        'end_ms',
        'endMs',
      ]),
    );
    if (seg != null) out.add(seg);
  }

  void addList(Object? list, [SkipSegmentKind? forcedKind]) {
    if (list is List) {
      for (final item in list) {
        addItem(item, forcedKind);
      }
    }
  }

  if (root is List) {
    addList(root);
  } else if (root is Map) {
    addList(root['segments']);
    addList(root['data']);
    addList(root['results']);
    // Objeto por tipo: {"intro": {...}, "credits": {...}}.
    for (final entry in root.entries) {
      final kind = _kindOf(entry.key);
      if (kind == null) continue;
      if (entry.value is List) {
        addList(entry.value, kind);
      } else {
        addItem(entry.value, kind);
      }
    }
    // Item único solto no raiz.
    if (out.isEmpty) addItem(root);
  }
  return _clean(out);
}

// ---------------------------------------------------------------------------
// URLs (puras, testáveis)
// ---------------------------------------------------------------------------

/// `GET api.aniskip.com/v2/skip-times/{malId}/{ep}` com os três
/// tipos. [episodeLength] (duração do arquivo, quando conhecida)
/// ajuda a base a escolher a cópia certa; sem ela, omite — zero
/// ou chute só atrapalha a busca.
Uri aniSkipUri({
  required int malId,
  required int episode,
  Duration? episodeLength,
}) {
  final query = StringBuffer('types%5B%5D=op&types%5B%5D=ed&types%5B%5D=recap');
  if (episodeLength != null && episodeLength > Duration.zero) {
    query.write('&episodeLength=${episodeLength.inSeconds}');
  }
  return Uri.parse(
    'https://api.aniskip.com/v2/skip-times/$malId/$episode?$query',
  );
}

/// `GET api.introdb.app/segments?imdb_id=...` — série leva
/// season/episode; filme vai sem os dois.
Uri introDbUri({required String imdbId, int? season, int? episode}) {
  return Uri.https('api.introdb.app', '/segments', {
    'imdb_id': imdbId,
    if (season != null) 'season': '$season',
    if (episode != null) 'episode': '$episode',
  });
}

// ---------------------------------------------------------------------------
// Cliente
// ---------------------------------------------------------------------------

/// Cliente das duas bases, com cache em memória da sessão.
/// Falha de rede/timeout/HTTP != 200 = lista vazia (nunca lança):
/// segmento é enfeite útil, não pode travar a abertura do vídeo.
/// Só resposta 200 entra no cache — falha transitória pode ser
/// tentada de novo na próxima abertura do mesmo episódio.
class SkipSegmentsClient {
  SkipSegmentsClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 4),
    this.userAgent = 'PotePlay',
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;
  final String userAgent;
  final Map<String, List<SkipSegment>> _cache = {};

  /// Segmentos do AniSkip. Sem MAL/episódio válido = vazio,
  /// sem nem chamar a rede.
  Future<List<SkipSegment>> aniSkip({
    required int? malId,
    required int? episode,
    Duration? episodeLength,
  }) async {
    if (malId == null || malId <= 0 || episode == null || episode <= 0) {
      return const [];
    }
    final uri = aniSkipUri(
      malId: malId,
      episode: episode,
      episodeLength: episodeLength,
    );
    return _fetch(uri, parseAniSkipSegments);
  }

  /// Segmentos do IntroDB. Filme: season/episode null.
  Future<List<SkipSegment>> introDb({
    required String? imdbId,
    int? season,
    int? episode,
  }) async {
    final id = imdbId?.trim();
    if (id == null || id.isEmpty) return const [];
    final uri = introDbUri(imdbId: id, season: season, episode: episode);
    return _fetch(uri, parseIntroDbSegments);
  }

  /// Atalho pro player/main: tenta AniSkip quando há MAL +
  /// episódio (anime); se voltar vazio e houver IMDb, tenta o
  /// IntroDB. Filme (sem episódio) vai direto ao IntroDB.
  Future<List<SkipSegment>> fetch({
    int? malId,
    int? episode,
    String? imdbId,
    int? season,
    Duration? episodeLength,
  }) async {
    final fromAniSkip = await aniSkip(
      malId: malId,
      episode: episode,
      episodeLength: episodeLength,
    );
    if (fromAniSkip.isNotEmpty) return fromAniSkip;
    return introDb(imdbId: imdbId, season: season, episode: episode);
  }

  Future<List<SkipSegment>> _fetch(
    Uri uri,
    List<SkipSegment> Function(Object?) parse,
  ) async {
    final key = uri.toString();
    final cached = _cache[key];
    if (cached != null) return cached;
    try {
      final res = await _client
          .get(
            uri,
            headers: {'Accept': 'application/json', 'User-Agent': userAgent},
          )
          .timeout(timeout);
      if (res.statusCode != 200) return const [];
      final segments = parse(res.body);
      _cache[key] = segments;
      return segments;
    } catch (_) {
      // Sem rede/timeout/JSON quebrado: sem segmentos, sem drama.
      return const [];
    }
  }

  /// Limpa o cache da sessão (ex.: troca de perfil).
  void clearCache() => _cache.clear();
}
