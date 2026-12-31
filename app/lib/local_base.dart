import 'dart:async';
import 'dart:convert';

import 'countries.dart';
import 'disk_cache.dart';
import 'privacy.dart';
import 'simkl.dart';

/// Base local de texto do catálogo: tudo que o app já viu (Home,
/// biblioteca, busca, Descobrir, detalhe, pré-carga TMDB) fica
/// salvo no aparelho e pesquisável sem rede. Texto primeiro —
/// capa é só caminho/URL no registro, a imagem carrega sob
/// demanda quando aparece na tela (prioridade menor, leveza na
/// TV de 1 GB). Se a cota do Simkl acabar, busca e Descobrir
/// respondem daqui em vez de erro.
class LocalBase {
  LocalBase._();
  static final LocalBase instance = LocalBase._();

  static const _key = 'local-base-v1';
  static const _manifestKey = 'local-base-v2';
  static const _chunkSize = 400;

  /// 12 mil títulos de texto compacto ≈ poucos MB — cabe no
  /// limite padrão (50 MB) junto das capas otimizadas, e em
  /// pedaços: limite menor guarda os pedaços mais recentes
  /// em vez de perder a base inteira de uma vez.
  static const _maxEntries = 12000;

  final _entries = <String, (DateTime, MediaItem)>{};

  /// Índices p/ remember não varrer a base inteira por item
  /// (12 mil títulos × página de 60 = O(n²) com norm() em tudo):
  /// id Simkl, id TMDB e nome normalizado apontam pra chave.
  final _bySimkl = <String, String>{};
  final _byTmdb = <String, String>{};

  /// MAL → chave: ponte anime AniList ↔ Simkl. Sem ele, o
  /// mesmo anime entrava duas vezes na base (entrada Simkl e
  /// entrada AniList com título romaji diferente) e o card
  /// da AniList nunca ganhava o ícone do Simkl.
  final _byMal = <String, String>{};
  final _byName = <String, Set<String>>{};

  bool _loaded = false;
  Future<void>? _loading;

  /// Itens vistos enquanto a base residente está fora da RAM
  /// (casa do player na TV fraca): guardar poucos itens NÃO
  /// pode reler até 12 mil títulos do disco na thread da
  /// interface — era o congelamento ao voltar do player pro
  /// Descobrir (Leandro, 26/12/2026, 0.2.8). Ficam em fila
  /// curta e entram quando a base carregar por necessidade
  /// real (busca/Descobrir offline).
  final _pendingRemember = <String, MediaItem>{};
  bool get loaded => _loaded;
  Timer? _saveTimer;
  Future<void> _saveChain = Future.value();

  /// Geração de alteração ainda não gravada. Entrar na casa
  /// do player não pode pagar jsonEncode de até 12 mil
  /// títulos quando nada mudou desde a última gravação.
  int _dirtyGeneration = 0;
  int _savedGeneration = 0;
  bool get _dirty => _dirtyGeneration != _savedGeneration;
  DateTime? _preloadedAt;

  int get size => _entries.length;
  DateTime? get preloadedAt => _preloadedAt;

  /// Entrada envenenada pela ponte TMDB→Simkl antiga (sem
  /// tipo): o merge guardava título/id de uma obra com ano/
  /// capa de outra — ex.: "¡Olé torero!" com ano 2021 e capa
  /// de "As Células de Yumi". Sinal confiável: ano do item
  /// longe do ano de lançamento/estreia do próprio registro
  /// (>2). Item são nunca diverge assim (festival × estreia
  /// é 1 ano); envenenado é descartado na leitura e nem
  /// entra de novo pelo remember.
  static bool looksPoisoned(MediaItem item) {
    final year = item.year;
    if (year == null) return false;
    final releasedYear = (item.released ?? item.firstAired)?.year;
    return releasedYear != null && (releasedYear - year).abs() > 2;
  }

  static String _entryKey(MediaItem item) {
    if (item.simklId != null) return 's|${item.endpointType}|${item.simklId}';
    final tmdb = item.tmdbId;
    if (tmdb != null) return 't|${item.endpointType}|$tmdb';
    return 'n|${item.endpointType}|${norm(item.title)}|${item.year}';
  }

  static String _simklIndexKey(MediaItem item) =>
      '${item.endpointType}|${item.simklId}';
  static String _tmdbIndexKey(MediaItem item) =>
      '${item.endpointType}|${item.tmdbId}';
  static String _nameIndexKey(MediaItem item) =>
      '${item.endpointType}|${norm(item.title)}';

  void _indexAdd(String key, MediaItem item) {
    if (item.simklId != null) _bySimkl[_simklIndexKey(item)] = key;
    if (item.tmdbId != null) _byTmdb[_tmdbIndexKey(item)] = key;
    if (item.endpointType == 'anime' && item.malId != null) {
      _byMal[item.malId!] = key;
    }
    _byName.putIfAbsent(_nameIndexKey(item), () => {}).add(key);
  }

  void _indexRemove(String key, MediaItem item) {
    if (item.simklId != null && _bySimkl[_simklIndexKey(item)] == key) {
      _bySimkl.remove(_simklIndexKey(item));
    }
    if (item.tmdbId != null && _byTmdb[_tmdbIndexKey(item)] == key) {
      _byTmdb.remove(_tmdbIndexKey(item));
    }
    if (item.malId != null && _byMal[item.malId] == key) {
      _byMal.remove(item.malId);
    }
    final names = _byName[_nameIndexKey(item)];
    if (names != null) {
      names.remove(key);
      if (names.isEmpty) _byName.remove(_nameIndexKey(item));
    }
  }

  Future<void> _rebuildIndexesYielding() async {
    _bySimkl.clear();
    _byTmdb.clear();
    _byMal.clear();
    _byName.clear();
    var i = 0;
    for (final e in _entries.entries) {
      _indexAdd(e.key, e.value.$2);
      if (++i % 2000 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }
  }

  void _rebuildIndexes() {
    _bySimkl.clear();
    _byTmdb.clear();
    _byMal.clear();
    _byName.clear();
    for (final e in _entries.entries) {
      _indexAdd(e.key, e.value.$2);
    }
  }

  /// Normalização p/ casar busca local: minúsculas, sem acento
  /// nem pontuação ("Ação" acha "acao").
  static String norm(String s) {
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
    final buf = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final c = accents[ch] ?? ch;
      buf.write(RegExp(r'[a-z0-9]').hasMatch(c) ? c : ' ');
    }
    return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    return _loading ??= () async {
      void ingest(Map<String, dynamic> j) {
        final pre = j['preloadedAt'] as num?;
        if (pre != null) {
          _preloadedAt = DateTime.fromMillisecondsSinceEpoch(pre.toInt());
        }
        for (final e in asList(j['entries']).whereType<Map>()) {
          final item = MediaItem.fromCacheJson(
            (e['item'] as Map).cast<String, dynamic>(),
          );
          if (looksPoisoned(item)) continue;
          final seen = (e['seen'] as num?)?.toInt() ?? 0;
          // Status pessoal gravado por versão antiga não volta.
          final clean = item.withoutStatus();
          _entries[_entryKey(clean)] = (
            DateTime.fromMillisecondsSinceEpoch(seen),
            clean,
          );
        }
      }

      try {
        final manifest = await diskCache.get(_manifestKey);
        if (manifest != null) {
          final j = (jsonDecode(manifest.$1) as Map).cast<String, dynamic>();
          final pre = j['preloadedAt'] as num?;
          if (pre != null) {
            _preloadedAt = DateTime.fromMillisecondsSinceEpoch(pre.toInt());
          }
          for (final key in asList(j['chunks']).map((e) => '$e')) {
            final chunk = await diskCache.get(key);
            if (chunk == null) continue; // pedaço expulso: resto fica
            try {
              ingest((jsonDecode(chunk.$1) as Map).cast<String, dynamic>());
            } catch (_) {}
            // Respiro entre pedaços: jsonDecode de 400 títulos
            // por vez na thread da interface; sem ceder o
            // quadro, a releitura inteira congela a navegação
            // da TV fraca por segundos (26/12/2026).
            await Future<void>.delayed(Duration.zero);
          }
        } else {
          final disk = await diskCache.get(_key);
          if (disk != null) {
            ingest((jsonDecode(disk.$1) as Map).cast<String, dynamic>());
          }
        }
      } catch (_) {}
      await _rebuildIndexesYielding();
      _loaded = true;
      if (_pendingRemember.isNotEmpty) {
        final pending = _pendingRemember.values.toList();
        _pendingRemember.clear();
        await remember(pending);
      }
    }();
  }

  /// JSON compacto: sem nulo/vazio (o formato completo tinha
  /// ~40 campos por título, metade vazia). Texto completo do
  /// que existe: títulos, sinopse, gêneros, ids, datas.
  static Map<String, dynamic> _compact(MediaItem item) {
    final j = item.toCacheJson();
    j.remove('status'); // pessoal: base é compartilhada
    j.removeWhere(
      (_, v) =>
          v == null || (v is List && v.isEmpty) || (v is Map && v.isEmpty),
    );
    return j;
  }

  void _scheduleSave() {
    _dirtyGeneration++;
    _saveTimer?.cancel();
    // Agrupa gravações: lembrar 60 itens de uma página = 1 escrita.
    _saveTimer = Timer(const Duration(seconds: 2), _saveNow);
  }

  /// Gravações serializadas: o timer de 2 s e o
  /// releaseResident podem pedir gravação ao mesmo tempo;
  /// duas escritas concorrentes podiam deixar manifesto
  /// vazio por cima do cheio e a base sumia na releitura.
  Future<void> _saveNow() {
    final run = _saveChain.then((_) => _saveNowInner());
    _saveChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _saveNowInner() async {
    // Base fora da RAM nunca grava por cima do disco: a fila
    // pendente entra no próximo carregamento real.
    if (!_loaded) return;
    final generation = _dirtyGeneration;
    final entries = _entries.values.toList()
      ..sort((a, b) => b.$1.compareTo(a.$1));
    final kept = entries.take(_maxEntries).toList();
    _entries
      ..clear()
      ..addEntries(kept.map((e) => MapEntry(_entryKey(e.$2), e)));
    _rebuildIndexes();
    // Pedaços do mais recente pro mais antigo, prioridade
    // alta: capa não expulsa texto; limite apertado perde
    // só os pedaços velhos, nunca a base inteira.
    final chunkKeys = <String>[];
    for (var i = 0; i < kept.length; i += _chunkSize) {
      final slice = kept.sublist(
        i,
        i + _chunkSize > kept.length ? kept.length : i + _chunkSize,
      );
      final key = 'local-base-chunk-${i ~/ _chunkSize}';
      chunkKeys.add(key);
      await diskCache.put(
        key,
        jsonEncode({
          'entries': [
            for (final e in slice)
              {'seen': e.$1.millisecondsSinceEpoch, 'item': _compact(e.$2)},
          ],
        }),
        storedAt: DateTime.now(),
        priority: 1,
      );
    }
    await diskCache.put(
      _manifestKey,
      jsonEncode({
        'preloadedAt': _preloadedAt?.millisecondsSinceEpoch,
        'chunks': chunkKeys,
        'count': kept.length,
      }),
      storedAt: DateTime.now(),
      priority: 1,
    );
    // Alteração durante a escrita continua suja: só a
    // geração fotografada no início foi gravada.
    if (_dirtyGeneration == generation) {
      _savedGeneration = generation;
    }
  }

  /// Casa de 1 GB: tocando vídeo na TV fraca, a base residente
  /// (até 12 mil títulos + índices) sai da RAM depois de gravar
  /// o pendente; voltar relê do disco em [ensureLoaded]. Nada
  /// se perde: disco é a fonte, memória é só cache de leitura.
  Future<void> releaseResident() async {
    if (!_loaded && _entries.isEmpty) return;
    _saveTimer?.cancel();
    _saveTimer = null;
    if (_dirty) await _saveNow();
    _entries.clear();
    _bySimkl.clear();
    _byTmdb.clear();
    _byMal.clear();
    _byName.clear();
    _loaded = false;
    _loading = null;
  }

  /// Guarda/atualiza itens vistos. Item mais completo (detalhe)
  /// enriquece o que já havia; nunca apaga campo conhecido.
  Future<void> remember(Iterable<MediaItem> items) async {
    if (!_loaded) {
      for (final item in items) {
        if (_pendingRemember.length >= 600) break;
        _pendingRemember[_entryKey(item)] = item;
      }
      return;
    }
    var changed = false;
    for (final raw in items) {
      // Modo privado / nunca registrar adulto: título visto
      // não entra na base local (Privacidade, 22/12/2026).
      if (!PrivacyGuard.canAutoRegister(looksAdult: raw.looksAdult)) {
        continue;
      }
      if (raw.isSample || raw.title == 'Sem título') continue;
      if (looksPoisoned(raw)) continue;
      // Status pessoal nunca entra na base compartilhada.
      final item = raw.withoutStatus();
      // Mesmo título pode chegar pelo Simkl (chave simkl) e pelo
      // TMDB (chave tmdb): casa por id EXATO primeiro (simkl,
      // depois tmdb) e só então por título+ano — casar por nome
      // antes do id fundia a obra errada quando outra entrada
      // homônima aparecia primeiro na base.
      String? foundKey;
      if (item.simklId != null) foundKey = _bySimkl[_simklIndexKey(item)];
      if (foundKey == null && item.tmdbId != null) {
        foundKey = _byTmdb[_tmdbIndexKey(item)];
      }
      // Anime: MAL casa AniList com a entrada Simkl mesmo com
      // título em outro idioma — sem isto a base guardava o
      // mesmo anime duas vezes e nenhum card tinha os dois
      // ícones. Id Simkl/TMDB conflitante não funde.
      if (foundKey == null &&
          item.endpointType == 'anime' &&
          item.malId != null) {
        final candidate = _byMal[item.malId];
        final old = candidate == null ? null : _entries[candidate]?.$2;
        if (old != null &&
            (old.simklId == null ||
                item.simklId == null ||
                old.simklId == item.simklId) &&
            (old.tmdbId == null ||
                item.tmdbId == null ||
                old.tmdbId == item.tmdbId)) {
          foundKey = candidate;
        }
      }
      if (foundKey == null) {
        for (final key in _byName[_nameIndexKey(item)] ?? const <String>{}) {
          final old = _entries[key]?.$2;
          if (old == null) continue;
          // Ids conhecidos e diferentes = obras diferentes,
          // mesmo com nome/ano iguais (remake, homônimo).
          if (old.simklId != null &&
              item.simklId != null &&
              old.simklId != item.simklId) {
            continue;
          }
          if (old.tmdbId != null &&
              item.tmdbId != null &&
              old.tmdbId != item.tmdbId) {
            continue;
          }
          if (old.year == null || item.year == null || old.year == item.year) {
            foundKey = key;
            break;
          }
        }
      }
      final old = foundKey == null ? null : _entries[foundKey]?.$2;
      final merged = (old == null ? item : old.mergedWith(item))
          .withoutStatus();
      if (foundKey != null && old != null) {
        _entries.remove(foundKey);
        _indexRemove(foundKey, old);
      }
      final key = _entryKey(merged);
      final replaced = _entries[key];
      if (replaced != null) _indexRemove(key, replaced.$2);
      _entries[key] = (DateTime.now(), merged);
      _indexAdd(key, merged);
      changed = true;
    }
    if (changed) _scheduleSave();
  }

  /// Classificação já conhecida no aparelho (detalhe/em alta
  /// trazem; biblioteca/busca do Simkl, não). Consulta síncrona
  /// e barata pelos índices, só se a base já carregou.
  String? certificationFor(MediaItem item) {
    if (!_loaded || item.certification != null) return item.certification;
    String? key;
    if (item.simklId != null) key = _bySimkl[_simklIndexKey(item)];
    if (key == null && item.tmdbId != null) key = _byTmdb[_tmdbIndexKey(item)];
    // Anime da AniList sem simkl/tmdb: o MAL casa com a
    // entrada já vista (Detalhe guardou a faixa fina) e o
    // card ganha selo sem reabrir o Detalhe.
    if (key == null && item.endpointType == 'anime' && item.malId != null) {
      key = _byMal[item.malId];
    }
    return key == null ? null : _entries[key]?.$2.certification;
  }

  /// Versão já conhecida deste título na base residente (por
  /// id Simkl, TMDB ou MAL), sem carregar a base do disco:
  /// carrossel de recomendados reaproveita título localizado
  /// e ponte de id que o aparelho já viu, sem rede. Base fora
  /// da RAM (casa do player) = null, quem chama segue sem.
  MediaItem? knownItemFor(MediaItem item) {
    if (!_loaded) return null;
    String? key;
    if (item.simklId != null) key = _bySimkl[_simklIndexKey(item)];
    if (key == null && item.tmdbId != null) {
      key = _byTmdb[_tmdbIndexKey(item)];
    }
    if (key == null && item.endpointType == 'anime' && item.malId != null) {
      key = _byMal[item.malId];
    }
    return key == null ? null : _entries[key]?.$2;
  }

  /// simklId conhecido pelo MAL (pareamento do card AniList
  /// sem gastar cota do Simkl). Síncrono e barato; base não
  /// carregada = null, o pareamento refaz depois.
  int? simklIdForMal(String malId) {
    if (!_loaded) return null;
    final key = _byMal[malId];
    return key == null ? null : _entries[key]?.$2.simklId;
  }

  void markPreloaded() {
    if (!_loaded) return;
    _preloadedAt = DateTime.now();
    _scheduleSave();
  }

  /// Busca local por título (principal, inglês e alternativos).
  /// [type]: all | movie | tv | anime (movie = movies aqui).
  Future<List<MediaItem>> search(String query, String type) async {
    await ensureLoaded();
    final q = norm(query);
    if (q.isEmpty) return const [];
    final tokens = q.split(' ');
    final scored = <(int, DateTime, MediaItem)>[];
    for (final (seen, item) in _entries.values) {
      if (!_typeMatches(item, type)) continue;
      final names = [
        norm(item.title),
        if (item.enTitle != null) norm(item.enTitle!),
        if (item.localizedTitle != null) norm(item.localizedTitle!),
        for (final a in item.altTitles) norm(a.name),
      ];
      var score = 0;
      for (final name in names) {
        if (name == q) {
          score = score < 100 ? 100 : score;
        } else if (name.startsWith(q)) {
          score = score < 80 ? 80 : score;
        } else if (name.contains(q)) {
          score = score < 60 ? 60 : score;
        } else if (tokens.every(name.contains)) {
          score = score < 40 ? 40 : score;
        }
      }
      if (score > 0) scored.add((score, seen, item));
    }
    scored.sort((a, b) {
      final byScore = b.$1.compareTo(a.$1);
      return byScore != 0 ? byScore : b.$2.compareTo(a.$2);
    });
    return [for (final e in scored.take(50)) e.$3];
  }

  static bool _typeMatches(MediaItem item, String type) => switch (type) {
    'all' => true,
    'movie' => item.endpointType == 'movies',
    _ => item.endpointType == type,
  };

  static bool _genreMatches(MediaItem item, String genre) {
    if (genre == 'all') return true;
    const aliases = {
      'science fiction': {'science fiction', 'sci fi'},
      'sci fi': {'sci fi', 'science fiction'},
      'korean drama': {'korean drama', 'drama'},
    };
    final wanted = aliases[norm(genre)] ?? {norm(genre)};
    return [...item.genres, ...item.tags].any((g) => wanted.contains(norm(g)));
  }

  /// Tag/tema do Detalhe na base local: casa gênero OU tag;
  /// Hentai também casa classificação Rx/R18 (o detalhe do
  /// Simkl marca assim mesmo quando o gênero some no cache).
  static bool _tagMatches(MediaItem item, String tag) {
    if (tag.trim().isEmpty) return true;
    if (_genreMatches(item, tag)) return true;
    final t = norm(tag);
    return (t == 'hentai' || t == 'adult' || t == 'adulto') &&
        (item.certificationAge ?? 0) >= 18;
  }

  /// País do item em ISO alpha-2 minúsculo. O campo `country`
  /// chega como código ('JP'/'jp') ou nome ('Japan'); sem ele,
  /// o idioma original só entra quando aponta pra um país sem
  /// ambiguidade (ja→jp, ko→kr...) — en/es/pt ficam de fora,
  /// porque idioma não é país. Sem país conhecido, o item NÃO
  /// passa no filtro: mostrar tudo era o bug (Séries + Japão
  /// com a cota do Simkl estourada devolvia o catálogo inteiro).
  static String? _countryOf(MediaItem item) {
    // Código/nome/apelido de qualquer um dos 249 países
    // (countries.dart); nome fora do mapa antigo voltava
    // cru e o item sumia do filtro daquele país.
    final known = countryCodeOf(item.country);
    if (known != null) return known;
    if (item.country?.trim().isNotEmpty ?? false) return null;
    const byLanguage = {
      'ja': 'jp',
      'ko': 'kr',
      'th': 'th',
      'hi': 'in',
      'it': 'it',
      'de': 'de',
      'fr': 'fr',
    };
    return byLanguage[item.originalLanguage?.trim().toLowerCase()];
  }

  static bool _formatMatches(MediaItem item, DiscoverFilters f) {
    String singular(String s) => norm(s).replaceAll(RegExp(r's$'), '');
    if (f.type == 'anime' && f.animeType != 'all') {
      final raw = item.animeType;
      if (raw == null || raw.isEmpty) return false;
      return singular(raw) == singular(f.animeType);
    }
    if (f.type == 'tv' && f.tvType != 'all') {
      final raw = item.animeType;
      if (raw != null && raw.isNotEmpty) {
        return norm(raw) == norm(f.tvType);
      }
      // Formato desconhecido: só passa se o gênero denuncia
      // (minissérie vem como gênero no Simkl/TMDB).
      return item.genres.any((g) => norm(g) == norm(f.tvType));
    }
    return true;
  }

  /// Navegação local p/ Descobrir sem rede/cota: filtra a base
  /// pelos mesmos critérios do painel (tipo, gênero, ano, país,
  /// formato, nota) e ordena o melhor que os dados locais
  /// permitem. País/formato fora daqui era o bug do filtro
  /// "Séries + Japão" mostrando tudo com a cota estourada.
  Future<List<MediaItem>> browse(DiscoverFilters f) async {
    await ensureLoaded();
    final seen = <MediaItem, DateTime>{};
    final items = <MediaItem>[];
    for (final (at, item) in _entries.values) {
      if (!_typeMatches(item, f.type == 'movie' ? 'movie' : f.type)) {
        continue;
      }
      if (!f.yearMatches(item.year)) continue;
      if (f.minRating != null && (item.rating ?? 0) < f.minRating!) {
        continue;
      }
      if (!f.allGenres.every((g) => _genreMatches(item, g))) continue;
      if (!_tagMatches(item, f.tag) &&
          !(f.hasKeyword && _tagMatches(item, f.keywordName))) {
        continue;
      }
      // Palavra-chave sozinha na base local: só quem a
      // palavra marcou, nunca o catálogo geral.
      if (f.hasKeyword &&
          f.allGenres.isEmpty &&
          !f.hasTag &&
          !_tagMatches(item, f.keywordName)) {
        continue;
      }
      if (!f.ageMatches(item)) continue;
      // Países somados = OU: basta nascer num deles.
      if (f.allCountries.isNotEmpty &&
          !f.allCountries.contains(_countryOf(item))) {
        continue;
      }
      if (!_formatMatches(item, f)) continue;
      if (f.network != 'all' && norm(item.network ?? '') != norm(f.network)) {
        continue;
      }
      seen[item] = at;
      items.add(item);
    }
    int byRating(MediaItem a, MediaItem b) =>
        (b.rating ?? 0).compareTo(a.rating ?? 0);
    items.sort((a, b) {
      switch (f.sort) {
        case 'release-date':
          final byYear = (b.year ?? 0).compareTo(a.year ?? 0);
          return byYear != 0 ? byYear : byRating(a, b);
        case 'rank':
          // Rank menor = mais popular; sem rank vai pro fim.
          final ra = a.rank ?? 1 << 30;
          final rb = b.rank ?? 1 << 30;
          final byRank = ra.compareTo(rb);
          return byRank != 0 ? byRank : byRating(a, b);
        case 'popular-this-week':
        case 'popular-this-month':
          // Sem dado de popularidade local: visto por último
          // primeiro (o que a Home/pré-carga trouxe agora),
          // nota desempata.
          final bySeen = (seen[b] ?? DateTime(0)).compareTo(
            seen[a] ?? DateTime(0),
          );
          return bySeen != 0 ? bySeen : byRating(a, b);
        default: // popular-all-time, voted, watched
          return byRating(a, b);
      }
    });
    return items.take(60).toList();
  }

  static void clearForTest() {
    instance._pendingRemember.clear();
    instance._entries.clear();
    instance._rebuildIndexes();
    instance._loaded = true;
    instance._preloadedAt = null;
    instance._saveTimer?.cancel();
    instance._dirtyGeneration = 0;
    instance._savedGeneration = 0;
  }

  /// Simula a casa do player: base fora da RAM.
  static void unloadForTest() {
    instance._entries.clear();
    instance._rebuildIndexes();
    instance._loaded = false;
    instance._loading = null;
    instance._pendingRemember.clear();
  }
}

/// Atalho global (mesmo estilo do diskCache).
final localBase = LocalBase.instance;
