import 'dart:async';
import 'dart:convert';

import 'disk_cache.dart';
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
  static const _maxEntries = 6000;

  final _entries = <String, (DateTime, MediaItem)>{};
  bool _loaded = false;
  Future<void>? _loading;
  Timer? _saveTimer;
  DateTime? _preloadedAt;

  int get size => _entries.length;
  DateTime? get preloadedAt => _preloadedAt;

  static String _entryKey(MediaItem item) {
    if (item.simklId != null) return 's|${item.endpointType}|${item.simklId}';
    final tmdb = item.tmdbId;
    if (tmdb != null) return 't|${item.endpointType}|$tmdb';
    return 'n|${item.endpointType}|${norm(item.title)}|${item.year}';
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
      final disk = await diskCache.get(_key);
      if (disk != null) {
        try {
          final j = (jsonDecode(disk.$1) as Map).cast<String, dynamic>();
          final pre = j['preloadedAt'] as num?;
          _preloadedAt = pre == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(pre.toInt());
          for (final e in asList(j['entries']).whereType<Map>()) {
            final item = MediaItem.fromCacheJson(
              (e['item'] as Map).cast<String, dynamic>(),
            );
            final seen = (e['seen'] as num?)?.toInt() ?? 0;
            _entries[_entryKey(item)] = (
              DateTime.fromMillisecondsSinceEpoch(seen),
              item,
            );
          }
        } catch (_) {}
      }
      _loaded = true;
    }();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    // Agrupa gravações: lembrar 60 itens de uma página = 1 escrita.
    _saveTimer = Timer(const Duration(seconds: 2), () async {
      final entries = _entries.values.toList()
        ..sort((a, b) => b.$1.compareTo(a.$1));
      final kept = entries.take(_maxEntries).toList();
      _entries
        ..clear()
        ..addEntries(kept.map((e) => MapEntry(_entryKey(e.$2), e)));
      await diskCache.put(
        _key,
        jsonEncode({
          'preloadedAt': _preloadedAt?.millisecondsSinceEpoch,
          'entries': [
            for (final e in kept)
              {'seen': e.$1.millisecondsSinceEpoch, 'item': e.$2.toCacheJson()},
          ],
        }),
        storedAt: DateTime.now(),
      );
    });
  }

  /// Guarda/atualiza itens vistos. Item mais completo (detalhe)
  /// enriquece o que já havia; nunca apaga campo conhecido.
  Future<void> remember(Iterable<MediaItem> items) async {
    await ensureLoaded();
    var changed = false;
    for (final item in items) {
      if (item.isSample || item.title == 'Sem título') continue;
      // Mesmo título pode chegar pelo Simkl (chave simkl) e pelo
      // TMDB (chave tmdb): casa por qualquer id conhecido ou
      // título+ano, enriquece e re-chaveia — sem duplicar.
      String? foundKey;
      for (final e in _entries.entries) {
        final old = e.value.$2;
        final sameSimkl = item.simklId != null && old.simklId == item.simklId;
        final sameTmdb =
            item.tmdbId != null &&
            old.tmdbId == item.tmdbId &&
            old.endpointType == item.endpointType;
        final sameName =
            old.endpointType == item.endpointType &&
            norm(old.title) == norm(item.title) &&
            (old.year == null || item.year == null || old.year == item.year);
        if (sameSimkl || sameTmdb || sameName) {
          foundKey = e.key;
          break;
        }
      }
      final old = foundKey == null ? null : _entries[foundKey]!.$2;
      final merged = old == null ? item : old.mergedWith(item);
      if (foundKey != null) _entries.remove(foundKey);
      _entries[_entryKey(merged)] = (DateTime.now(), merged);
      changed = true;
    }
    if (changed) _scheduleSave();
  }

  void markPreloaded() {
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

  /// Navegação local p/ Descobrir sem rede/cota: filtra a base
  /// pelos mesmos critérios básicos e ordena por nota/ano.
  Future<List<MediaItem>> browse(DiscoverFilters f) async {
    await ensureLoaded();
    final items = [
      for (final (_, item) in _entries.values)
        if (_typeMatches(item, f.type == 'movie' ? 'movie' : f.type) &&
            (f.year == null || item.year == f.year) &&
            (f.minRating == null || (item.rating ?? 0) >= f.minRating!) &&
            (f.genre == 'all' ||
                item.genres.any((g) => norm(g) == norm(f.genre))))
          item,
    ];
    items.sort((a, b) {
      if (f.sort == 'release-date') {
        return (b.year ?? 0).compareTo(a.year ?? 0);
      }
      return (b.rating ?? 0).compareTo(a.rating ?? 0);
    });
    return items.take(60).toList();
  }

  static void clearForTest() {
    instance._entries.clear();
    instance._loaded = true;
    instance._preloadedAt = null;
    instance._saveTimer?.cancel();
  }
}

/// Atalho global (mesmo estilo do diskCache).
final localBase = LocalBase.instance;
