// Arquivos locais e download offline (só celular).
//
// Duas partes:
// 1. Listar vídeos de uma pasta do aparelho ([listLocalVideos]).
// 2. Baixar um arquivo HTTP(S) de uma fonte para a pasta de
//    downloads do app ([OfflineDownloader]), com progresso,
//    cancelamento, retomada via Range quando o servidor aceita,
//    teto de tamanho e índice persistido em JSON.
//
// Sem dependência nova: só dart:io. Quem chama passa [baseDir]
// (a pasta de downloads do app) — o main decide o diretório certo
// da plataforma (ex.: documentos do app + '/downloads'); aqui não
// se usa Directory.systemTemp nem caminho chutado.
//
// Download é recurso de celular: na TV o armazenamento é mínimo e a
// navegação é por controle. Use [isDownloadSupported] para esconder
// a opção fora do Android não-TV.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Download offline só no Android fora do layout de TV.
bool isDownloadSupported({required bool isAndroid, required bool isTvLayout}) =>
    isAndroid && !isTvLayout;

/// Extensões de vídeo reconhecidas na listagem local (minúsculas,
/// sem ponto).
const Set<String> localVideoExtensions = {
  'mp4',
  'mkv',
  'avi',
  'mov',
  'webm',
  'm4v',
  'ts',
  'm2ts',
  'mpg',
  'mpeg',
  'wmv',
  'flv',
  '3gp',
  'ogv',
};

/// Um arquivo de vídeo no aparelho.
class LocalMediaFile {
  const LocalMediaFile({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modified,
  });

  final String path;

  /// Nome do arquivo com extensão (ex.: 'filme.mkv').
  final String name;
  final int sizeBytes;
  final DateTime modified;

  /// Extensão minúscula sem ponto ('' se não tiver).
  String get extension {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  /// Nome sem extensão, para mostrar na tela.
  String get title {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }

  @override
  String toString() => 'LocalMediaFile($path, $sizeBytes bytes)';
}

/// Lista os vídeos de [dir], ordenados pelo nome (sem diferenciar
/// maiúsculas). Com [recursive], desce nas subpastas até [maxDepth]
/// níveis e para em [maxFiles] arquivos — limites para não travar
/// aparelho fraco varrendo um cartão inteiro. Pastas/arquivos
/// ocultos (começando com '.') são ignorados. Pasta inexistente ou
/// sem permissão resulta em lista vazia, nunca em exceção.
Future<List<LocalMediaFile>> listLocalVideos(
  Directory dir, {
  bool recursive = true,
  int maxDepth = 3,
  int maxFiles = 2000,
}) async {
  final result = <LocalMediaFile>[];
  Future<void> scan(Directory current, int depth) async {
    if (result.length >= maxFiles) return;
    final List<FileSystemEntity> entities;
    try {
      entities = await current.list(followLinks: false).toList();
    } on FileSystemException {
      return;
    }
    for (final entity in entities) {
      if (result.length >= maxFiles) return;
      final name = entity.path.split(Platform.pathSeparator).last;
      if (name.startsWith('.')) continue;
      if (entity is Directory) {
        if (recursive && depth < maxDepth) await scan(entity, depth + 1);
      } else if (entity is File) {
        final dot = name.lastIndexOf('.');
        if (dot <= 0) continue;
        final ext = name.substring(dot + 1).toLowerCase();
        if (!localVideoExtensions.contains(ext)) continue;
        try {
          final stat = await entity.stat();
          result.add(
            LocalMediaFile(
              path: entity.path,
              name: name,
              sizeBytes: stat.size,
              modified: stat.modified,
            ),
          );
        } on FileSystemException {
          continue;
        }
      }
    }
  }

  await scan(dir, 0);
  result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return result;
}

/// Deixa um nome de arquivo seguro para gravar: tira caminho,
/// caracteres proibidos e de controle, espaços/pontos nas pontas e
/// limita o comprimento preservando a extensão. Se [suggested] não
/// tiver extensão, usa a de [fallback].
String safeDownloadFileName(String suggested, {String fallback = 'video.mp4'}) {
  var name = suggested.split('/').last.split('\\').last.trim();
  name = name.replaceAll(RegExp(r'[<>:"|?*\x00-\x1F]'), '_');
  name = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  while (name.startsWith('.') || name.startsWith(' ')) {
    name = name.substring(1);
  }
  while (name.endsWith('.') || name.endsWith(' ')) {
    name = name.substring(0, name.length - 1);
  }
  if (name.isEmpty) name = fallback;
  var dot = name.lastIndexOf('.');
  if (dot <= 0) {
    final fallbackDot = fallback.lastIndexOf('.');
    final ext = fallbackDot > 0 ? fallback.substring(fallbackDot) : '.mp4';
    name = '$name$ext';
    dot = name.lastIndexOf('.');
  }
  const maxLength = 120;
  if (name.length > maxLength) {
    final ext = name.substring(dot);
    name = '${name.substring(0, maxLength - ext.length).trim()}$ext';
  }
  return name;
}

/// Progresso de um download em andamento.
class DownloadProgress {
  const DownloadProgress({required this.receivedBytes, this.totalBytes});

  /// Bytes já gravados (inclui o que veio de uma retomada).
  final int receivedBytes;

  /// Tamanho total, quando o servidor informa; senão null.
  final int? totalBytes;

  /// Fração 0–1, ou null sem tamanho total conhecido.
  double? get fraction {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    final value = receivedBytes / total;
    return value > 1 ? 1 : value;
  }
}

/// Token para cancelar um download em andamento.
class DownloadCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  void _onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }
}

/// Download cancelado pelo usuário. O arquivo parcial (.part) fica
/// guardado para retomar depois, salvo se apagado à parte.
class DownloadCancelledException implements Exception {
  @override
  String toString() => 'DownloadCancelledException';
}

/// Arquivo maior que o teto configurado. O parcial é apagado.
class DownloadTooLargeException implements Exception {
  DownloadTooLargeException(this.maxBytes, this.knownBytes);
  final int maxBytes;

  /// Tamanho conhecido (total informado ou bytes já recebidos).
  final int knownBytes;
  @override
  String toString() =>
      'DownloadTooLargeException: $knownBytes bytes (teto $maxBytes)';
}

/// Servidor respondeu com erro HTTP.
class DownloadHttpException implements Exception {
  DownloadHttpException(this.statusCode);
  final int statusCode;
  @override
  String toString() => 'DownloadHttpException: HTTP $statusCode';
}

/// Um download concluído, como fica no índice persistido.
class DownloadedMedia {
  const DownloadedMedia({
    required this.fileName,
    required this.path,
    required this.sourceUrl,
    required this.title,
    required this.sizeBytes,
    required this.downloadedAt,
  });

  final String fileName;
  final String path;
  final String sourceUrl;
  final String title;
  final int sizeBytes;
  final DateTime downloadedAt;

  LocalMediaFile toLocalMediaFile() => LocalMediaFile(
    path: path,
    name: fileName,
    sizeBytes: sizeBytes,
    modified: downloadedAt,
  );

  Map<String, dynamic> toJson() => {
    'fileName': fileName,
    'sourceUrl': sourceUrl,
    'title': title,
    'sizeBytes': sizeBytes,
    'downloadedAt': downloadedAt.toIso8601String(),
  };

  /// [baseDir] entra porque o caminho absoluto pode mudar entre
  /// instalações; o índice guarda só o nome do arquivo.
  factory DownloadedMedia.fromJson(
    Map<String, dynamic> json,
    Directory baseDir,
  ) {
    final fileName = json['fileName'] as String;
    return DownloadedMedia(
      fileName: fileName,
      path: '${baseDir.path}${Platform.pathSeparator}$fileName',
      sourceUrl: json['sourceUrl'] as String? ?? '',
      title: json['title'] as String? ?? fileName,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      downloadedAt:
          DateTime.tryParse(json['downloadedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Baixa arquivos para [baseDir] e mantém o índice `downloads.json`
/// nessa pasta. Arquivos parciais usam sufixo `.part`.
class OfflineDownloader {
  OfflineDownloader({
    required this.baseDir,
    this.maxBytes = 2 * 1024 * 1024 * 1024,
    HttpClient Function()? clientFactory,
  }) : _clientFactory = clientFactory ?? HttpClient.new;

  /// Pasta de downloads do app (criada se não existir).
  final Directory baseDir;

  /// Teto de tamanho por arquivo (padrão 2 GiB).
  final int maxBytes;

  final HttpClient Function() _clientFactory;

  File get _indexFile =>
      File('${baseDir.path}${Platform.pathSeparator}downloads.json');

  String _pathFor(String fileName) =>
      '${baseDir.path}${Platform.pathSeparator}$fileName';

  /// Baixa [url] (http/https) para [baseDir].
  ///
  /// O nome final vem de [fileName], ou de [title], ou do último
  /// trecho da URL — sempre passado por [safeDownloadFileName] e sem
  /// sobrescrever arquivo existente (ganha sufixo ' (1)', ' (2)'…).
  ///
  /// Se já houver um parcial `.part` com o mesmo nome e [resume]
  /// estiver ligado, pede o restante com `Range`; se o servidor
  /// ignorar o Range (responder 200), recomeça do zero. Cancelar
  /// via [cancelToken] lança [DownloadCancelledException] e mantém
  /// o parcial para retomar. Passar de [maxBytes] lança
  /// [DownloadTooLargeException] e apaga o parcial.
  Future<DownloadedMedia> download({
    required Uri url,
    String? title,
    String? fileName,
    void Function(DownloadProgress progress)? onProgress,
    DownloadCancelToken? cancelToken,
    bool resume = true,
    Map<String, String> headers = const {},
  }) async {
    if (url.scheme != 'http' && url.scheme != 'https') {
      throw ArgumentError.value(url, 'url', 'só http/https');
    }
    await baseDir.create(recursive: true);
    final suggested =
        fileName ??
        (title != null && title.trim().isNotEmpty
            ? title
            : url.pathSegments.isEmpty
            ? 'video.mp4'
            : url.pathSegments.last);
    final targetName = await _uniqueFileName(safeDownloadFileName(suggested));
    final partFile = File(_pathFor('$targetName.part'));
    var existing = 0;
    if (resume && await partFile.exists()) {
      existing = await partFile.length();
      if (existing > maxBytes) {
        await partFile.delete();
        existing = 0;
      }
    } else if (await partFile.exists()) {
      await partFile.delete();
    }

    final client = _clientFactory();
    var cancelled = false;
    cancelToken?._onCancel(() {
      cancelled = true;
      client.close(force: true);
    });
    try {
      if (cancelled) throw DownloadCancelledException();
      final request = await client.getUrl(url);
      request.headers.set(HttpHeaders.userAgentHeader, 'PotePlay/1.0');
      // Headers da fonte (referer/UA que a extensão pediu): sem
      // eles muito servidor responde 403 no download.
      headers.forEach((k, v) {
        try {
          request.headers.set(k, v);
        } catch (_) {}
      });
      if (existing > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existing-');
      }
      final response = await request.close();
      if (cancelled) throw DownloadCancelledException();

      var append = false;
      int? total;
      if (response.statusCode == HttpStatus.partialContent && existing > 0) {
        append = true;
        total = _totalFromContentRange(
          response.headers.value(HttpHeaders.contentRangeHeader),
        );
        total ??= response.contentLength >= 0
            ? existing + response.contentLength
            : null;
      } else if (response.statusCode == HttpStatus.ok) {
        // Servidor ignorou o Range (ou não era retomada): do zero.
        existing = 0;
        total = response.contentLength >= 0 ? response.contentLength : null;
      } else if (response.statusCode ==
              HttpStatus.requestedRangeNotSatisfiable &&
          existing > 0) {
        // Parcial não serve mais (arquivo mudou no servidor):
        // apaga e tenta uma vez do zero.
        await response.drain<void>().catchError((_) {});
        await partFile.delete().catchError((_) => partFile);
        client.close(force: true);
        return await download(
          url: url,
          title: title,
          fileName: targetName,
          onProgress: onProgress,
          cancelToken: cancelToken,
          resume: false,
        );
      } else {
        await response.drain<void>().catchError((_) {});
        throw DownloadHttpException(response.statusCode);
      }

      if (total != null && total > maxBytes) {
        await response.drain<void>().catchError((_) {});
        if (await partFile.exists()) await partFile.delete();
        throw DownloadTooLargeException(maxBytes, total);
      }

      final sink = partFile.openWrite(
        mode: append ? FileMode.append : FileMode.write,
      );
      var received = existing;
      onProgress?.call(
        DownloadProgress(receivedBytes: received, totalBytes: total),
      );
      try {
        await for (final chunk in response) {
          if (cancelled) throw DownloadCancelledException();
          received += chunk.length;
          if (received > maxBytes) {
            throw DownloadTooLargeException(maxBytes, received);
          }
          sink.add(chunk);
          onProgress?.call(
            DownloadProgress(receivedBytes: received, totalBytes: total),
          );
        }
      } catch (_) {
        await sink.close().catchError((_) {});
        if (cancelled) throw DownloadCancelledException();
        rethrow;
      }
      await sink.close();
      if (cancelled) throw DownloadCancelledException();

      final targetFile = File(_pathFor(targetName));
      await partFile.rename(targetFile.path);
      final media = DownloadedMedia(
        fileName: targetName,
        path: targetFile.path,
        sourceUrl: url.toString(),
        title: (title != null && title.trim().isNotEmpty)
            ? title.trim()
            : targetName,
        sizeBytes: received,
        downloadedAt: DateTime.now(),
      );
      await _addToIndex(media);
      onProgress?.call(
        DownloadProgress(
          receivedBytes: received,
          totalBytes: total ?? received,
        ),
      );
      return media;
    } on DownloadTooLargeException {
      if (await partFile.exists()) await partFile.delete();
      rethrow;
    } on SocketException {
      if (cancelled) throw DownloadCancelledException();
      rethrow;
    } on HttpException {
      if (cancelled) throw DownloadCancelledException();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  int? _totalFromContentRange(String? header) {
    // Formato: bytes <início>-<fim>/<total>
    if (header == null) return null;
    final slash = header.lastIndexOf('/');
    if (slash < 0) return null;
    return int.tryParse(header.substring(slash + 1).trim());
  }

  Future<String> _uniqueFileName(String name) async {
    if (!await File(_pathFor(name)).exists()) return name;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    for (var i = 1; ; i++) {
      final candidate = '$stem ($i)$ext';
      if (!await File(_pathFor(candidate)).exists()) return candidate;
    }
  }

  /// Downloads concluídos segundo o índice, mais recentes primeiro.
  /// Entradas cujo arquivo sumiu são descartadas (e o índice é
  /// regravado sem elas).
  Future<List<DownloadedMedia>> listDownloads() async {
    final entries = await _readIndex();
    final existing = <DownloadedMedia>[];
    var pruned = false;
    for (final entry in entries) {
      if (await File(entry.path).exists()) {
        existing.add(entry);
      } else {
        pruned = true;
      }
    }
    if (pruned) await _writeIndex(existing);
    existing.sort((a, b) => b.downloadedAt.compareTo(a.downloadedAt));
    return existing;
  }

  /// Apaga o arquivo baixado e tira do índice. Também apaga um
  /// eventual parcial com o mesmo nome.
  Future<void> deleteDownload(DownloadedMedia media) async {
    final file = File(media.path);
    if (await file.exists()) await file.delete();
    final part = File('${media.path}.part');
    if (await part.exists()) await part.delete();
    final entries = await _readIndex();
    entries.removeWhere((e) => e.fileName == media.fileName);
    await _writeIndex(entries);
  }

  /// Apaga só o parcial `.part` de [fileName] (desistir de retomar).
  Future<void> deletePartial(String fileName) async {
    final part = File(_pathFor('${safeDownloadFileName(fileName)}.part'));
    if (await part.exists()) await part.delete();
  }

  Future<void> _addToIndex(DownloadedMedia media) async {
    final entries = await _readIndex();
    entries.removeWhere((e) => e.fileName == media.fileName);
    entries.add(media);
    await _writeIndex(entries);
  }

  Future<List<DownloadedMedia>> _readIndex() async {
    try {
      if (!await _indexFile.exists()) return [];
      final decoded = jsonDecode(await _indexFile.readAsString());
      if (decoded is! List) return [];
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>)
            DownloadedMedia.fromJson(item, baseDir),
      ];
    } on FormatException {
      return [];
    } on FileSystemException {
      return [];
    }
  }

  Future<void> _writeIndex(List<DownloadedMedia> entries) async {
    await baseDir.create(recursive: true);
    await _indexFile.writeAsString(
      jsonEncode([for (final e in entries) e.toJson()]),
    );
  }
}
