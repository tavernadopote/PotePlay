// Arquivos locais e download offline: listagem, nome seguro,
// gate de plataforma e download de verdade contra um servidor HTTP
// local (progresso, retomada com Range, cancelar, teto, índice).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/local_media.dart';

void main() {
  group('gate de download', () {
    test('só Android fora da TV', () {
      expect(isDownloadSupported(isAndroid: true, isTvLayout: false), isTrue);
      expect(isDownloadSupported(isAndroid: true, isTvLayout: true), isFalse);
      expect(isDownloadSupported(isAndroid: false, isTvLayout: false), isFalse);
      expect(isDownloadSupported(isAndroid: false, isTvLayout: true), isFalse);
    });
  });

  group('nome seguro', () {
    test('tira caminho e caracteres proibidos', () {
      expect(safeDownloadFileName('/tmp/pasta/filme.mkv'), 'filme.mkv');
      expect(safeDownloadFileName(r'C:\videos\filme.mkv'), 'filme.mkv');
      expect(
        safeDownloadFileName('filme: parte 1?.mp4'),
        'filme_ parte 1_.mp4',
      );
    });

    test('sem extensão ganha a do fallback; vazio vira fallback', () {
      expect(safeDownloadFileName('Meu Filme'), 'Meu Filme.mp4');
      expect(safeDownloadFileName('   '), 'video.mp4');
      expect(safeDownloadFileName('...'), 'video.mp4');
      expect(
        safeDownloadFileName('episodio', fallback: 'video.mkv'),
        'episodio.mkv',
      );
    });

    test('limita comprimento preservando extensão', () {
      final name = safeDownloadFileName('${'a' * 200}.mkv');
      expect(name.length, 120);
      expect(name.endsWith('.mkv'), isTrue);
    });
  });

  group('listagem local', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('poteplay_local_test');
    });
    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<void> touch(String relative, [int bytes = 3]) async {
      final file = File('${dir.path}/$relative');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(List.filled(bytes, 1));
    }

    test('lista vídeos ordenados, recursivo, ignora resto e ocultos', () async {
      await touch('b Filme.MKV', 10);
      await touch('a serie.mp4', 5);
      await touch('sub/c episodio.webm');
      await touch('sub/foto.jpg');
      await touch('leiame.txt');
      await touch('.oculto.mp4');
      await touch('.pasta/d.mp4');

      final videos = await listLocalVideos(dir);
      expect(videos.map((v) => v.name), [
        'a serie.mp4',
        'b Filme.MKV',
        'c episodio.webm',
      ]);
      expect(videos.first.sizeBytes, 5);
      expect(videos.first.title, 'a serie');
      expect(videos[1].extension, 'mkv');
    });

    test('sem recursão e com limite de profundidade', () async {
      await touch('raiz.mp4');
      await touch('n1/n2/n3/n4/fundo.mp4');
      expect((await listLocalVideos(dir, recursive: false)).length, 1);
      expect((await listLocalVideos(dir, maxDepth: 2)).length, 1);
      expect((await listLocalVideos(dir, maxDepth: 4)).length, 2);
    });

    test('pasta inexistente devolve vazio', () async {
      final missing = Directory('${dir.path}/nao-existe');
      expect(await listLocalVideos(missing), isEmpty);
    });
  });

  group('download offline', () {
    late Directory dir;
    late HttpServer server;
    late List<int> payload;
    var rangeRequests = <String?>[];

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('poteplay_dl_test');
      payload = List.generate(10000, (i) => i % 251);
      rangeRequests = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final path = request.uri.path;
        if (path == '/erro.mp4') {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        if (path == '/sem-range.mp4') {
          // Ignora Range de propósito.
          request.response.contentLength = payload.length;
          request.response.add(payload);
          await request.response.close();
          return;
        }
        final range = request.headers.value(HttpHeaders.rangeHeader);
        rangeRequests.add(range);
        if (range != null) {
          final start = int.parse(
            range.replaceAll('bytes=', '').replaceAll('-', ''),
          );
          if (start >= payload.length) {
            request.response.statusCode =
                HttpStatus.requestedRangeNotSatisfiable;
            await request.response.close();
            return;
          }
          final rest = payload.sublist(start);
          request.response.statusCode = HttpStatus.partialContent;
          request.response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-${payload.length - 1}/${payload.length}',
          );
          request.response.contentLength = rest.length;
          request.response.add(rest);
        } else {
          request.response.contentLength = payload.length;
          request.response.add(payload);
        }
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Uri url(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');

    test('baixa, reporta progresso e persiste no índice', () async {
      final downloader = OfflineDownloader(baseDir: dir);
      final progresses = <DownloadProgress>[];
      final media = await downloader.download(
        url: url('/filme.mp4'),
        title: 'Meu Filme',
        onProgress: progresses.add,
      );
      expect(media.fileName, 'Meu Filme.mp4');
      expect(media.sizeBytes, payload.length);
      expect(await File(media.path).readAsBytes(), payload);
      expect(progresses.last.receivedBytes, payload.length);
      expect(progresses.last.fraction, 1);

      final listed = await downloader.listDownloads();
      expect(listed.map((d) => d.fileName), ['Meu Filme.mp4']);
      expect(listed.single.sourceUrl, url('/filme.mp4').toString());
      expect(listed.single.toLocalMediaFile().title, 'Meu Filme');

      await downloader.deleteDownload(media);
      expect(await File(media.path).exists(), isFalse);
      expect(await downloader.listDownloads(), isEmpty);
    });

    test('não sobrescreve: segundo download ganha sufixo', () async {
      final downloader = OfflineDownloader(baseDir: dir);
      final first = await downloader.download(url: url('/filme.mp4'));
      final second = await downloader.download(url: url('/filme.mp4'));
      expect(first.fileName, 'filme.mp4');
      expect(second.fileName, 'filme (1).mp4');
      expect((await downloader.listDownloads()).length, 2);
    });

    test('retoma de parcial com Range', () async {
      await File('${dir.path}/filme.mp4.part')
          .writeAsBytes(payload.sublist(0, 4000));
      final downloader = OfflineDownloader(baseDir: dir);
      final media = await downloader.download(url: url('/filme.mp4'));
      expect(rangeRequests, ['bytes=4000-']);
      expect(await File(media.path).readAsBytes(), payload);
    });

    test('servidor sem Range: recomeça do zero sem corromper', () async {
      await File('${dir.path}/sem-range.mp4.part')
          .writeAsBytes(List.filled(4000, 9));
      final downloader = OfflineDownloader(baseDir: dir);
      final media = await downloader.download(url: url('/sem-range.mp4'));
      expect(await File(media.path).readAsBytes(), payload);
    });

    test('parcial maior que o arquivo: 416 apaga e baixa do zero', () async {
      await File('${dir.path}/filme.mp4.part')
          .writeAsBytes(List.filled(payload.length + 500, 7));
      final downloader = OfflineDownloader(baseDir: dir);
      final media = await downloader.download(url: url('/filme.mp4'));
      expect(await File(media.path).readAsBytes(), payload);
    });

    test('cancelar mantém parcial para retomar', () async {
      // Servidor lento: manda em pedaços com pausa.
      final slow = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => slow.close(force: true));
      slow.listen((request) async {
        request.response.contentLength = payload.length;
        for (var i = 0; i < payload.length; i += 1000) {
          request.response.add(payload.sublist(i, i + 1000));
          await request.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        await request.response.close();
      });
      final token = DownloadCancelToken();
      final downloader = OfflineDownloader(baseDir: dir);
      final future = downloader.download(
        url: Uri.parse('http://127.0.0.1:${slow.port}/lento.mp4'),
        cancelToken: token,
        onProgress: (p) {
          if (p.receivedBytes >= 2000) token.cancel();
        },
      );
      await expectLater(future, throwsA(isA<DownloadCancelledException>()));
      final part = File('${dir.path}/lento.mp4.part');
      expect(await part.exists(), isTrue);
      expect(await part.length(), greaterThan(0));
      expect(await downloader.listDownloads(), isEmpty);
    });

    test('teto de tamanho barra e apaga parcial', () async {
      final downloader = OfflineDownloader(baseDir: dir, maxBytes: 5000);
      await expectLater(
        downloader.download(url: url('/filme.mp4')),
        throwsA(isA<DownloadTooLargeException>()),
      );
      expect(await File('${dir.path}/filme.mp4.part').exists(), isFalse);
      expect(await downloader.listDownloads(), isEmpty);
    });

    test('erro HTTP e esquema inválido', () async {
      final downloader = OfflineDownloader(baseDir: dir);
      await expectLater(
        downloader.download(url: url('/erro.mp4')),
        throwsA(
          isA<DownloadHttpException>().having(
            (e) => e.statusCode,
            'statusCode',
            404,
          ),
        ),
      );
      await expectLater(
        downloader.download(url: Uri.parse('ftp://exemplo.com/f.mp4')),
        throwsArgumentError,
      );
    });

    test('índice descarta entrada cujo arquivo sumiu', () async {
      final downloader = OfflineDownloader(baseDir: dir);
      final media = await downloader.download(url: url('/filme.mp4'));
      await File(media.path).delete();
      expect(await downloader.listDownloads(), isEmpty);
    });
  });
}
