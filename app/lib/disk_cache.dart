import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Configuração do cache em disco (do aparelho, não do perfil):
/// percentual do espaço livre, com teto máximo. 0% = desligado.
class DiskCacheConfig {
  const DiskCacheConfig({this.percent = 5, this.capMb = 50});
  final int percent; // 0 | 2 | 5 | 10
  final int capMb; // 10 | 25 | 50 | 100

  bool get enabled => percent > 0;
  int get capBytes => capMb * 1024 * 1024;

  DiskCacheConfig copyWith({int? percent, int? capMb}) => DiskCacheConfig(
    percent: percent ?? this.percent,
    capMb: capMb ?? this.capMb,
  );
}

final diskCacheConfigNotifier = ValueNotifier<DiskCacheConfig>(
  const DiskCacheConfig(),
);

/// Limite efetivo do cache: o menor entre o teto configurado, o
/// percentual do espaço livre e o que sobra depois da reserva —
/// nunca ocupa tudo nem deixa o aparelho sem reserva. Sem saber o
/// espaço livre, teto conservador de 10 MB.
int diskCacheLimit({
  required int? freeBytes,
  required DiskCacheConfig config,
  int reserveBytes = 200 * 1024 * 1024,
}) {
  if (!config.enabled) return 0;
  if (freeBytes == null) {
    return config.capBytes < 10 * 1024 * 1024
        ? config.capBytes
        : 10 * 1024 * 1024;
  }
  final byPercent = (freeBytes * config.percent) ~/ 100;
  final byReserve = freeBytes - reserveBytes;
  var limit = config.capBytes;
  if (byPercent < limit) limit = byPercent;
  if (byReserve < limit) limit = byReserve;
  return limit < 0 ? 0 : limit;
}

class _Entry {
  _Entry(this.size, this.storedAt, this.accessedAt, [this.priority = 0]);
  int size;
  DateTime storedAt;
  DateTime accessedAt;

  /// 1 = texto da base local: sai por último no LRU (capa
  /// nunca expulsa o texto que mantém a busca offline).
  int priority;
}

/// Cache em armazenamento (não RAM): um arquivo JSON por entrada,
/// índice com tamanho/datas, eviction LRU (sai o menos usado
/// recentemente) sempre que passar do limite. Falha de disco nunca
/// quebra o app — cache é otimização.
/// Pasta de cache do app (Android cacheDir / XDG cache /
/// temp): onde o motor torrent local guarda a sessão
/// temporária — sistema pode limpar, e o PotePlay apaga
/// ao fechar o player.
Future<Directory?> appCacheDirectory() => DiskCache._defaultDirectory();

/// Espaço livre no volume de [dir], quando a plataforma
/// sabe dizer. Null = desconhecido (quem chama decide o
/// conservadorismo).
Future<int?> freeBytesForDirectory(Directory dir) =>
    DiskCache._defaultFreeBytes(dir);

class DiskCache {
  DiskCache({
    Future<Directory?> Function()? directory,
    Future<int?> Function(Directory dir)? freeBytes,
    DiskCacheConfig Function()? config,
    this.reserveBytes = 200 * 1024 * 1024,
    this.touchInterval = const Duration(minutes: 1),
  }) : _directory = directory ?? _defaultDirectory,
       _freeBytes = freeBytes ?? _defaultFreeBytes,
       _config = config ?? (() => diskCacheConfigNotifier.value);

  final Future<Directory?> Function() _directory;
  final Future<int?> Function(Directory dir) _freeBytes;
  final DiskCacheConfig Function() _config;
  final int reserveBytes;

  /// De quanto em quanto tempo o toque LRU é gravado no índice.
  final Duration touchInterval;

  Directory? _dir;
  Map<String, _Entry>? _index;
  Future<void> _chain = Future.value();
  int? _freeCache;
  DateTime? _freeCacheAt;

  /// Teste: a fila serial é global; operação pendente de um teste
  /// (zona fake descartada) travaria os próximos.
  /// Teste: pasta temporária no lugar do cache real, pra
  /// provar gravar/relêr sem tocar no aparelho da pessoa.
  static Directory? testDirectoryOverride;

  void resetForTest() {
    _chain = Future.value();
    _index = null;
    _dir = null;
    _freeCache = null;
    _freeCacheAt = null;
  }

  Future<T> _serial<T>(Future<T> Function() op) {
    final run = _chain.then((_) => op());
    _chain = run.then((_) {}, onError: (_) {});
    return run;
  }

  String _fileName(String key) => '${sha256.convert(utf8.encode(key))}.json';

  Future<Directory?> _ensureDir() async {
    if (_dir != null) return _dir;
    try {
      final dir = await _directory();
      if (dir == null) return null;
      await dir.create(recursive: true);
      _dir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, _Entry>?> _ensureIndex(Directory dir) async {
    if (_index != null) return _index;
    final index = <String, _Entry>{};
    try {
      final file = File('${dir.path}/index.json');
      if (await file.exists()) {
        final raw = jsonDecode(await file.readAsString());
        if (raw is Map) {
          for (final e in raw.entries) {
            final v = e.value;
            if (v is Map) {
              index['${e.key}'] = _Entry(
                (v['size'] as num?)?.toInt() ?? 0,
                DateTime.tryParse('${v['storedAt']}') ??
                    DateTime.fromMillisecondsSinceEpoch(0),
                DateTime.tryParse('${v['accessedAt']}') ??
                    DateTime.fromMillisecondsSinceEpoch(0),
                // Prioridade relida do índice: sem isso, texto da
                // base local perdia a proteção a cada abertura.
                (v['priority'] as num?)?.toInt() ?? 0,
              );
            }
          }
        }
      }
    } catch (_) {
      index.clear(); // índice ilegível: começa do zero
    }
    _index = index;
    return index;
  }

  Future<void> _saveIndex(Directory dir) async {
    try {
      final index = _index ?? const <String, _Entry>{};
      await File('${dir.path}/index.json').writeAsString(
        jsonEncode({
          for (final e in index.entries)
            e.key: {
              'size': e.value.size,
              'storedAt': e.value.storedAt.toIso8601String(),
              'accessedAt': e.value.accessedAt.toIso8601String(),
              if (e.value.priority != 0) 'priority': e.value.priority,
            },
        }),
        flush: true,
      );
    } catch (_) {}
  }

  Future<int?> _free(Directory dir) async {
    final at = _freeCacheAt;
    if (at != null && DateTime.now().difference(at).inMinutes < 1) {
      return _freeCache;
    }
    try {
      _freeCache = await _freeBytes(dir);
    } catch (_) {
      _freeCache = null;
    }
    _freeCacheAt = DateTime.now();
    return _freeCache;
  }

  Future<int> _limit(Directory dir) async => diskCacheLimit(
    freeBytes: await _free(dir),
    config: _config(),
    reserveBytes: reserveBytes,
  );

  int _total(Map<String, _Entry> index) =>
      index.values.fold(0, (sum, e) => sum + e.size);

  /// Dados pessoais que eviction/trim/clear NÃO apagam: cópia da
  /// biblioteca e estado assistido. "Limpar cache" é pra
  /// capa/busca/CDN — apagar a biblioteca local custaria cota do
  /// Simkl pra reconstruir. Só saem por sobrescrita da chave.
  static bool _isProtected(String key) =>
      key.startsWith('personal|') || key.startsWith('watch|');

  /// Base local de texto: trim/clear também preservam, mas a
  /// eviction de um put pode expulsar pedaço velho dela (é o
  /// desenho em pedaços com prioridade: limite apertado perde
  /// só os pedaços antigos, nunca a base inteira de uma vez).
  static bool _isLocalBase(String key) => key.startsWith('local-base');

  /// Remove os menos usados recentemente até caber no limite
  /// (deixando [keepKey] e espaço para [incoming] bytes).
  Future<void> _evict(
    Directory dir,
    Map<String, _Entry> index,
    int limit, {
    String? keepKey,
    int incoming = 0,
    bool protectLocalBase = false,
  }) async {
    final byOldest = index.entries.toList()
      ..sort((a, b) {
        final byPriority = a.value.priority.compareTo(b.value.priority);
        return byPriority != 0
            ? byPriority
            : a.value.accessedAt.compareTo(b.value.accessedAt);
      });
    var total = _total(index);
    for (final e in byOldest) {
      if (total + incoming <= limit) break;
      if (e.key == keepKey) continue;
      if (_isProtected(e.key)) continue;
      if (protectLocalBase && _isLocalBase(e.key)) continue;
      total -= e.value.size;
      index.remove(e.key);
      try {
        await File('${dir.path}/${_fileName(e.key)}').delete();
      } catch (_) {}
    }
  }

  /// Lê uma entrada: (valor, quando foi guardada) ou null.
  Future<(String, DateTime)?> get(String key) => _serial(() async {
    try {
      final dir = await _ensureDir();
      if (dir == null) return null;
      final index = await _ensureIndex(dir);
      final entry = index?[key];
      if (entry == null) return null;
      final file = File('${dir.path}/${_fileName(key)}');
      if (!await file.exists()) {
        index!.remove(key);
        await _saveIndex(dir);
        return null;
      }
      final value = await file.readAsString();
      // Toque LRU no máximo 1×/min por entrada (não gastar disco).
      if (DateTime.now().difference(entry.accessedAt) >= touchInterval) {
        entry.accessedAt = DateTime.now();
        await _saveIndex(dir);
      }
      return (value, entry.storedAt);
    } catch (_) {
      return null;
    }
  });

  /// Bytes (capas) no mesmo cache/LRU, em base64.
  Future<List<int>?> getBytes(String key) async {
    final hit = await get(key);
    if (hit == null) return null;
    try {
      return base64Decode(hit.$1);
    } catch (_) {
      return null;
    }
  }

  Future<void> putBytes(String key, List<int> bytes) =>
      put(key, base64Encode(bytes));

  Future<void> put(
    String key,
    String value, {
    DateTime? storedAt,
    int priority = 0,
  }) => _serial(() async {
    try {
      final dir = await _ensureDir();
      if (dir == null) return;
      final configuredLimit = await _limit(dir);
      // Base local de texto (prioridade) não é cache
      // descartável: com pouco espaço livre a reserva zerava
      // o limite, a gravação sumia e liberar a residente no
      // player perdia a base. Piso pequeno só pra prioridade.
      final limit = configuredLimit > 0
          ? configuredLimit
          : (priority > 0 ? 10 * 1024 * 1024 : 0);
      if (limit <= 0) return;
      final bytes = utf8.encode(value);
      if (bytes.length > limit) return; // entrada maior que o teto
      final index = await _ensureIndex(dir);
      if (index == null) return;
      index.remove(key);
      // A entrada antiga já saiu do índice/total: o que entra é
      // o tamanho cheio do valor novo (descontar o velho de novo
      // deixava o cache passar do limite a cada sobrescrita).
      await _evict(dir, index, limit, keepKey: key, incoming: bytes.length);
      final tmp = File('${dir.path}/${_fileName(key)}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename('${dir.path}/${_fileName(key)}');
      final now = storedAt ?? DateTime.now();
      index[key] = _Entry(bytes.length, now, DateTime.now(), priority);
      await _saveIndex(dir);
    } catch (_) {}
  });

  /// Aplica o limite atual (ex.: depois de mudar a configuração).
  Future<void> trim() => _serial(() async {
    try {
      final dir = await _ensureDir();
      if (dir == null) return;
      final index = await _ensureIndex(dir);
      if (index == null) return;
      await _evict(dir, index, await _limit(dir), protectLocalBase: true);
      await _saveIndex(dir);
    } catch (_) {}
  });

  /// Limpa o cache descartável (capa/busca/CDN), preservando
  /// biblioteca/estado/base local. Varre o diretório: arquivo
  /// órfão (sem entrada no índice — índice perdido, .tmp de
  /// gravação interrompida) também sai, senão ocupava disco
  /// pra sempre sem ninguém contar.
  Future<void> clear() => _serial(() async {
    try {
      final dir = await _ensureDir();
      if (dir == null) return;
      final index = await _ensureIndex(dir) ?? {};
      final keepFiles = <String>{
        for (final key in index.keys)
          if (_isProtected(key) || _isLocalBase(key)) _fileName(key),
      };
      index.removeWhere((key, _) => !_isProtected(key) && !_isLocalBase(key));
      _index = index;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name == 'index.json' || keepFiles.contains(name)) continue;
        try {
          await entity.delete();
        } catch (_) {}
      }
      await _saveIndex(dir);
    } catch (_) {}
  });

  /// (bytes usados, limite atual, espaço livre conhecido)
  Future<(int, int, int?)> usage() => _serial(() async {
    try {
      final dir = await _ensureDir();
      if (dir == null) return (0, 0, null);
      final index = await _ensureIndex(dir);
      return (_total(index ?? const {}), await _limit(dir), await _free(dir));
    } catch (_) {
      return (0, 0, null);
    }
  });

  // --- Plataforma ----------------------------------------------------

  static const _channel = MethodChannel('poteplay/storage');

  static Future<Directory?> _defaultDirectory() async {
    if (testDirectoryOverride != null) return testDirectoryOverride;
    // Teste não escreve no cache real do aparelho.
    if (Platform.environment['FLUTTER_TEST'] == 'true') return null;
    if (Platform.isAndroid) {
      try {
        final path = await _channel.invokeMethod<String>('cacheDir');
        if (path != null && path.isNotEmpty) {
          return Directory('$path/poteplay-cache');
        }
      } catch (_) {}
      return null;
    }
    if (Platform.isLinux || Platform.isMacOS) {
      final xdg = Platform.environment['XDG_CACHE_HOME'];
      final home = Platform.environment['HOME'];
      final base = (xdg != null && xdg.isNotEmpty)
          ? xdg
          : (home != null ? '$home/.cache' : null);
      if (base != null) return Directory('$base/poteplay');
    }
    return Directory('${Directory.systemTemp.path}/poteplay-cache');
  }

  static Future<int?> _defaultFreeBytes(Directory dir) async {
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<int>('freeBytes');
      } catch (_) {
        return null;
      }
    }
    if (Platform.isLinux || Platform.isMacOS) {
      try {
        final r = await Process.run('df', ['-Pk', dir.path]);
        final lines = '${r.stdout}'.trim().split('\n');
        if (lines.length >= 2) {
          final cols = lines[1].split(RegExp(r'\s+'));
          final availKb = int.tryParse(cols[3]);
          if (availKb != null) return availKb * 1024;
        }
      } catch (_) {}
    }
    return null;
  }
}

/// Cache em disco do app (busca/descobrir do Simkl).
final diskCache = DiskCache();
