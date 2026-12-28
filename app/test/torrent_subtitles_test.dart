// Torrent/P2P + legenda com identificação do arquivo:
// suporte ligado sob demanda, TV sem motor local,
// debrid com chave do usuário, servidor na rede e Range
// loopback. Nenhum teste fala com rede de verdade.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/torrent.dart';
import 'package:poteplay/torrent_warning.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _hash = '0123456789abcdef0123456789abcdef01234567';

StreamSource _p2p({
  int? fileIdx = 1,
  String? filename = 'Filme.2026.1080p.mkv',
  String? fileMustInclude,
  int? videoSizeBytes = 1500000000,
}) => StreamSource(
  addonId: 'ext.torrent',
  addonName: 'Extensão Torrent',
  title: 'Filme 1080p',
  filename: filename,
  infoHash: _hash,
  fileIdx: fileIdx,
  fileMustInclude: fileMustInclude,
  videoSizeBytes: videoSizeBytes,
  videoHash: 'abcdef0123456789',
  trackerSources: const [
    'tracker:udp://tracker.exemplo:1337/announce',
    'tracker:https://tracker.exemplo/announce?passkey=segredo',
    'dht:$_hash',
    'tracker:file:///etc/passwd',
    'lixo',
  ],
  externalSubtitles: const [
    ExternalSubtitle(lang: 'por', url: 'https://x/pt.srt'),
  ],
);

AppSettings _settings(TorrentMode mode) {
  final settings = AppSettings();
  settings.torrentMode = mode;
  settings.torrentWaitMinutes = 1;
  return settings;
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

TorrentResolver _resolver(
  AppSettings settings,
  Future<http.Response> Function(http.Request) handler,
) => TorrentResolver(
  settings: settings,
  client: MockClient(handler),
  pollInterval: const Duration(milliseconds: 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppSettings.deviceIsTv = false;
  });
  tearDown(() => AppSettings.deviceIsTv = false);

  group('legenda com arquivo atual', () {
    test(
      'extras videoHash/videoSize/filename codificados no caminho',
      () async {
        final urls = <String>[];
        final client = StremioClient(
          MockClient((req) async {
            urls.add(req.url.toString());
            return _json({
              'subtitles': [
                {'id': 'pt', 'url': 'https://x/pt.srt', 'lang': 'por'},
                {'id': 'file', 'url': 'file:///etc/passwd', 'lang': 'por'},
                {
                  'id': 'cred',
                  'url': 'https://user:pass@x/pt.srt',
                  'lang': 'por',
                },
              ],
            });
          }),
        );
        final addon = InstalledAddon(
          manifestUrl: 'https://a.exemplo/manifest.json?token=abc',
          manifest: const AddonManifest(
            id: 'ext.sub',
            name: 'Legendas',
            types: ['movie'],
            resources: [AddonResource(name: 'subtitles')],
          ),
        );
        final subs = await client.subtitles(
          addon,
          'movie',
          'tt123',
          source: _p2p(),
        );
        expect(subs, hasLength(1));
        expect(
          urls.single,
          contains(
            'subtitles/movie/tt123/'
            'videoHash=abcdef0123456789&videoSize=1500000000&'
            'filename=Filme.2026.1080p.mkv.json?token=abc',
          ),
        );
      },
    );

    test('sem fonte, sem extras; filename inventado não entra', () {
      expect(subtitleFileExtras(null), isEmpty);
      const source = StreamSource(
        addonId: 'a',
        addonName: 'A',
        title: 'Filme 1080p WEB-DL',
        url: 'https://x/stream?token=1',
      );
      expect(subtitleFileExtras(source), isEmpty);
      expect(isSafeSubtitleUrl('http://127.0.0.1:11470/pt.srt'), isTrue);
      expect(isSafeSubtitleUrl('file:///tmp/pt.srt'), isFalse);
    });

    test('stream parseia videoHash/fileMustInclude e valida P2P', () {
      final source = StreamSource.fromJson(
        {
          'infoHash': 'MFRGG2DFMZTWQ2LKNNWG23TPOJQXE2A=',
          'fileIdx': -2,
          'fileMustInclude': '1080p',
          'behaviorHints': {
            'filename': 'Filme.mkv',
            'videoHash': 'ABCDEF0123456789',
            'videoSize': 123,
          },
          'sources': ['tracker:udp://t.exemplo:1337', 42, ''],
        },
        addonId: 'a',
        addonName: 'A',
      );
      // Base32 com padding não é o formato do protocolo:
      // sem hash válido e sem URL, não é tocável.
      expect(source.isP2p, isFalse);
      expect(source.playable, isFalse);
      expect(source.fileIdx, isNull);
      expect(source.fileMustInclude, '1080p');
      expect(source.videoHash, 'abcdef0123456789');
      expect(source.trackerSources, ['tracker:udp://t.exemplo:1337']);
      expect(normalizeInfoHash('a' * 32), '0' * 40);
      expect(normalizeInfoHash('z' * 64), isNull);
    });
  });

  group('portões de segurança', () {
    test('padrão ligado sob demanda: aparece, automático não escolhe', () {
      final settings = AppSettings();
      expect(settings.torrentMode, TorrentMode.local);
      expect(settings.torrentSupportEnabled, isTrue);
      expect(settings.torrentReady, isTrue);
      expect(settings.torrentLocalAcknowledged, isFalse);
      final httpSource = StreamSource(
        addonId: 'a',
        addonName: 'A',
        title: 'HTTP 720p',
        url: 'https://x/v.mp4',
      );
      final filtered = filterAndSortSources(
        [_p2p(), httpSource],
        allowed: {...SourceQuality.values},
        includeP2p: settings.torrentEnabled,
      );
      expect(filtered.visible.any((s) => s.isP2p), isTrue);
      final attempts = orderSourceAttempts([
        _p2p(),
        httpSource,
      ], hierarchy: settings.sourceHierarchy);
      expect(attempts, [httpSource]);

      // Desligado existe, mas o padrão é neste aparelho;
      // desligar esconde P2P, perfil infantil também.
      expect(TorrentMode.values.map((m) => m.name), [
        'off',
        'debrid',
        'server',
        'local',
      ]);
      settings.setTorrentMode(TorrentMode.off);
      expect(settings.torrentEnabled, isFalse);
      expect(settings.torrentReady, isFalse);
      expect(
        filterAndSortSources(
          [_p2p(), httpSource],
          allowed: {...SourceQuality.values},
          includeP2p: settings.torrentEnabled,
        ).visible,
        [httpSource],
      );
      settings.setTorrentMode(TorrentMode.local);
      settings.activeProfileIsKid = true;
      expect(settings.torrentEnabled, isFalse);
      expect(
        filterAndSortSources(
          [_p2p(), httpSource],
          allowed: {...SourceQuality.values},
          includeP2p: settings.torrentEnabled,
        ).visible,
        [httpSource],
      );
    });

    test('TV: padrão debrid visível, local bloqueado, infantil sem P2P', () {
      AppSettings.deviceIsTv = true;
      final settings = AppSettings();
      expect(settings.torrentMode, TorrentMode.debrid);
      expect(settings.torrentSupportEnabled, isTrue);
      expect(settings.torrentReady, isFalse); // falta a chave
      settings.setTorrentMode(TorrentMode.local);
      expect(settings.torrentMode, TorrentMode.debrid);
      settings.torrentMode = TorrentMode.local; // importado de outro aparelho
      expect(settings.torrentEnabled, isFalse);
      settings.torrentMode = TorrentMode.debrid;
      settings.debridApiKey = 'chave-do-usuario';
      expect(settings.torrentReady, isTrue);
      settings.activeProfileIsKid = true;
      expect(settings.torrentEnabled, isFalse);
    });

    test('chave e servidor nunca exportam', () {
      final settings = _settings(TorrentMode.debrid)
        ..debridApiKey = 'segredo'
        ..torrentServerUrl = 'http://192.168.0.10:11470';
      final exported = settings.toTransferJson();
      expect(exported.containsKey('debrid_api_key'), isFalse);
      expect(exported.containsKey('torrent_server_url'), isFalse);
      final sanitized = AppSettings.sanitizeTransferSettings({
        'torrent_mode': 'debrid',
        'debrid_api_key': 'segredo',
        'torrent_server_url': 'http://192.168.0.10:11470',
      });
      expect(sanitized, {'torrent_mode': 'debrid'});
    });

    test('magnet só com tracker válido; caminho perigoso recusado', () {
      final magnet = buildMagnet(_p2p());
      expect(magnet, contains('xt=urn:btih:$_hash'));
      expect(magnet, contains('tracker.exemplo'));
      expect(magnet, isNot(contains('file%3A')));
      expect(validatedTrackers(_p2p()), hasLength(2));
      expect(isSafeTorrentPath('Filme/Filme.mkv'), isTrue);
      expect(isSafeTorrentPath('../fora.mkv'), isFalse);
      expect(isSafeTorrentPath('/etc/passwd'), isFalse);
      expect(isSafeTorrentPath(r'C:\Windows\evil.mkv'), isFalse);
      expect(parseTorrentServerUrl('192.168.0.10:11470')?.host, '192.168.0.10');
      expect(parseTorrentServerUrl('http://user:pass@x:11470'), isNull);
    });

    test('escolha de arquivo: fileIdx, nome, mustInclude, maior vídeo', () {
      const files = [
        TorrentFileChoice(index: 0, path: 'amostra.mkv', size: 100),
        TorrentFileChoice(index: 1, path: 'Filme.2026.1080p.mkv', size: 900),
        TorrentFileChoice(index: 2, path: 'Filme.720p.mkv', size: 500),
        TorrentFileChoice(index: 3, path: 'legenda.srt', size: 10),
      ];
      expect(chooseTorrentFile(files, _p2p(fileIdx: 2)).index, 2);
      expect(chooseTorrentFile(files, _p2p(fileIdx: null)).index, 1);
      expect(
        chooseTorrentFile(
          files,
          _p2p(fileIdx: null, filename: null, fileMustInclude: '720p'),
        ).index,
        2,
      );
      expect(
        chooseTorrentFile(files, _p2p(fileIdx: null, filename: null)).index,
        1,
      );
    });
  });

  group('debrid com chave do usuário', () {
    test('Real-Debrid: add, escolhe arquivo, unrestrict, remove', () async {
      final settings = _settings(TorrentMode.debrid)
        ..debridApiKey = 'minha-chave';
      final calls = <String>[];
      final resolver = _resolver(settings, (req) async {
        calls.add('${req.method} ${req.url.path}');
        expect(req.headers['authorization'], 'Bearer minha-chave');
        return switch (req.url.path) {
          '/rest/1.0/torrents/addMagnet' => _json({'id': 'rd1'}, 201),
          '/rest/1.0/torrents/info/rd1' => _json({
            'status': calls.where((c) => c.contains('selectFiles')).isEmpty
                ? 'waiting_files_selection'
                : 'downloaded',
            'progress': 100,
            'files': [
              {'id': 1, 'path': '/amostra.mkv', 'bytes': 100, 'selected': 0},
              {
                'id': 2,
                'path': '/Filme.2026.1080p.mkv',
                'bytes': 900,
                'selected': 1,
              },
            ],
            'links': ['https://real-debrid.com/d/abc'],
          }),
          '/rest/1.0/torrents/selectFiles/rd1' => http.Response('', 204),
          '/rest/1.0/unrestrict/link' => _json({
            'download': 'https://cdn.exemplo/filme.mkv',
          }),
          '/rest/1.0/torrents/delete/rd1' => http.Response('', 204),
          _ => http.Response('não', 404),
        };
      });
      final resolution = await resolver.resolve(_p2p());
      expect(resolution.source.url, 'https://cdn.exemplo/filme.mkv');
      expect(resolution.source.url, isNot(contains('minha-chave')));
      expect(calls.last, contains('delete'));
    });

    test('AllDebrid: upload pronto, arquivos, unlock', () async {
      final settings = _settings(TorrentMode.debrid)
        ..debridProvider = DebridProvider.allDebrid
        ..debridApiKey = 'chave-ad';
      final resolver = _resolver(settings, (req) async {
        return switch (req.url.path) {
          '/v4/magnet/upload' => _json({
            'status': 'success',
            'data': {
              'magnets': [
                {'id': 7, 'hash': _hash, 'ready': true},
              ],
            },
          }),
          '/v4/magnet/files' => _json({
            'status': 'success',
            'data': {
              'magnets': [
                {
                  'id': 7,
                  'files': [
                    {
                      'n': 'amostra.mkv',
                      's': 100,
                      'l': 'https://alldebrid.com/f/a',
                    },
                    {
                      'n': 'Filme.2026.1080p.mkv',
                      's': 900,
                      'l': 'https://alldebrid.com/f/b',
                    },
                  ],
                },
              ],
            },
          }),
          '/v4/link/unlock' => _json({
            'status': 'success',
            'data': {'link': 'https://cdn.exemplo/ad.mkv'},
          }),
          '/v4/magnet/delete' => _json({'status': 'success'}),
          _ => http.Response('não', 404),
        };
      });
      final resolution = await resolver.resolve(_p2p());
      expect(resolution.source.url, 'https://cdn.exemplo/ad.mkv');
    });

    test('TorBox: cria, lista, link CDN sem chave na URL final', () async {
      final settings = _settings(TorrentMode.debrid)
        ..debridProvider = DebridProvider.torBox
        ..debridApiKey = 'chave-tb';
      final resolver = _resolver(settings, (req) async {
        return switch (req.url.path) {
          '/v1/api/torrents/createtorrent' => _json({
            'success': true,
            'data': {'torrent_id': 9, 'hash': _hash},
          }),
          '/v1/api/torrents/mylist' => _json({
            'success': true,
            'data': {
              'id': 9,
              'download_finished': true,
              'files': [
                {'id': 0, 'name': 'amostra.mkv', 'size': 100},
                {'id': 1, 'name': 'Filme.2026.1080p.mkv', 'size': 900},
              ],
            },
          }),
          '/v1/api/torrents/requestdl' => _json({
            'success': true,
            'data': 'https://cdn.exemplo/tb.mkv',
          }),
          '/v1/api/torrents/controltorrent' => _json({'success': true}),
          _ => http.Response('não', 404),
        };
      });
      final resolution = await resolver.resolve(_p2p());
      expect(resolution.source.url, 'https://cdn.exemplo/tb.mkv');
      expect(resolution.source.url, isNot(contains('chave-tb')));
    });

    test('Premiumize: directdl em cache', () async {
      final settings = _settings(TorrentMode.debrid)
        ..debridProvider = DebridProvider.premiumize
        ..debridApiKey = 'chave-pm';
      final resolver = _resolver(settings, (req) async {
        expect(req.url.path, '/api/transfer/directdl');
        return _json({
          'status': 'success',
          'content': [
            {
              'path': 'Filme.2026.1080p.mkv',
              'size': 900,
              'stream_link': 'https://cdn.exemplo/pm.mkv',
            },
          ],
        });
      });
      final resolution = await resolver.resolve(_p2p());
      expect(resolution.source.url, 'https://cdn.exemplo/pm.mkv');
    });

    test('sem chave, debrid não roda', () async {
      final settings = _settings(TorrentMode.debrid);
      expect(settings.torrentSupportEnabled, isTrue);
      expect(settings.torrentReady, isFalse);
      await expectLater(
        _resolver(settings, (_) async => _json({})).resolve(_p2p()),
        throwsA(isA<TorrentException>()),
      );
    });
  });

  group('servidor na rede', () {
    test('create escolhe arquivo e devolve HTTP do servidor', () async {
      final settings = _settings(TorrentMode.server)
        ..torrentServerUrl = 'http://192.168.0.10:11470';
      final resolver = _resolver(settings, (req) async {
        expect(req.method, 'POST');
        expect(req.url.path, '/$_hash/create');
        final body = jsonDecode(req.body) as Map;
        expect((body['peerSearch'] as Map)['sources'], hasLength(3));
        return _json({
          'files': [
            {'name': 'amostra.mkv', 'length': 100},
            {'name': 'Filme.2026.1080p.mkv', 'length': 900},
          ],
          'guessedFileIdx': 1,
        });
      });
      final resolution = await resolver.resolve(_p2p());
      expect(
        resolution.source.url,
        'http://192.168.0.10:11470/$_hash/1/Filme.2026.1080p.mkv',
      );
    });
  });

  group('range loopback do motor local', () {
    test('token, range, sufixo e espera de peça', () async {
      final dir = await Directory.systemTemp.createTemp('poteplay-test-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/filme.mkv');
      await file.writeAsBytes(List.generate(1000, (i) => i % 251));
      var available = false;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) {
        serveTorrentRange(
          request,
          token: 'token-secreto',
          file: file,
          fileLength: 1000,
          fileOffset: 0,
          pieceLength: 256,
          pieceAvailable: (_) => available,
          onSeek: (_) {},
          pieceTimeout: const Duration(seconds: 5),
        );
      });
      Future<(int, List<int>, Map<String, String>)> get(
        String path, [
        String? range,
      ]) async {
        // Socket cru: o HttpClient do flutter_test é mockado.
        final socket = await Socket.connect('127.0.0.1', server.port);
        socket.write(
          'GET $path HTTP/1.1\r\nHost: 127.0.0.1\r\n'
          '${range == null ? '' : 'Range: $range\r\n'}'
          'Connection: close\r\n\r\n',
        );
        final raw = await socket.fold<List<int>>(
          [],
          (all, chunk) => all..addAll(chunk),
        );
        await socket.close();
        final split = raw.indexOf(13);
        var headerEnd = -1;
        for (var i = 0; i + 3 < raw.length; i++) {
          if (raw[i] == 13 &&
              raw[i + 1] == 10 &&
              raw[i + 2] == 13 &&
              raw[i + 3] == 10) {
            headerEnd = i;
            break;
          }
        }
        expect(split, greaterThan(0));
        expect(headerEnd, greaterThan(0));
        final headerText = ascii.decode(raw.sublist(0, headerEnd));
        final status = int.parse(headerText.split(' ')[1]);
        final headers = <String, String>{
          for (final line in headerText.split('\r\n').skip(1))
            if (line.contains(':'))
              line.split(':').first.toLowerCase(): line
                  .substring(line.indexOf(':') + 1)
                  .trim(),
        };
        return (status, raw.sublist(headerEnd + 4), headers);
      }

      expect((await get('/errado/filme.mkv')).$1, 404);
      final pending = get('/token-secreto/filme.mkv', 'bytes=100-199');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      available = true;
      final (status, bytes, headers) = await pending;
      expect(status, 206);
      expect(bytes, hasLength(100));
      expect(bytes.first, 100);
      expect(headers['content-range'], 'bytes 100-199/1000');
      final suffix = await get('/token-secreto/filme.mkv', 'bytes=-10');
      expect(suffix.$2, hasLength(10));
      expect(suffix.$3['content-range'], 'bytes 990-999/1000');
    });
  });

  testWidgets('pasta Torrent/P2P abre no celular ligada sob demanda', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: SettingsPage(initialCategory: 'Torrent/P2P')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Torrent/P2P'), findsWidgets);
    expect(find.text('Neste aparelho'), findsWidgets);
    expect(find.textContaining('só sob demanda'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('popup torrent fraco: RAM, foco Cancelar, seta Continuar', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await showTorrentWeakDevicePopup(
                context,
                mode: TorrentMode.debrid,
                freeRamMb: 122,
                totalRamMb: 917,
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Torrent em aparelho fraco'), findsOneWidget);
    expect(find.textContaining('122 MB de 917 MB'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
    final cancel = tester.widget<TextButton>(
      find.ancestor(
        of: find.text('Cancelar'),
        matching: find.byType(TextButton),
      ),
    );
    expect(cancel.autofocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('popup torrent: Desligar torrent só com aviso pendente', (
    tester,
  ) async {
    // Sem o callback (aviso já visto ou modo sem motor local)
    // o botão nem aparece: recusar uma vez não desliga nada.
    bool? result;
    var disabled = false;
    Future<void> open({required bool offerDisable}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await showTorrentWeakDevicePopup(
                  context,
                  mode: TorrentMode.local,
                  freeRamMb: 122,
                  totalRamMb: 917,
                  onDisableTorrent: offerDisable
                      ? () => disabled = true
                      : null,
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    await open(offerDisable: false);
    expect(find.text('Desligar torrent'), findsNothing);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    expect(disabled, isFalse);

    await open(offerDisable: true);
    expect(find.text('Desligar torrent'), findsOneWidget);
    expect(
      find.textContaining('religar em Configurações'),
      findsOneWidget,
    );
    await tester.tap(find.text('Desligar torrent'));
    await tester.pumpAndSettle();
    expect(disabled, isTrue);
    expect(result, isFalse); // desliga e não toca a fonte
  });

  testWidgets('pasta Torrent/P2P na TV bloqueia motor local', (tester) async {
    AppSettings.deviceIsTv = true;
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: SettingsPage(initialCategory: 'Torrent/P2P')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('motor local fica bloqueado'), findsWidgets);
    expect(find.text('Debrid (HTTP leve)'), findsWidgets);
    expect(find.text('Servidor na rede'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('HUD torrent: seeds, peers, velocidade e arquivo formatados', () {
    expect(formatTorrentSpeed(0), '0 KB/s');
    expect(formatTorrentSpeed(512), '512 KB/s');
    expect(formatTorrentSpeed(1536), '1,5 MB/s');
    expect(formatTorrentSpeed(2048), '2 MB/s');
    const stats = TorrentLiveStats(
      seeds: 1,
      peers: 34,
      downloadKiBps: 2458,
      uploadKiBps: 180,
      fileProgress: 0.37,
    );
    expect(
      stats.label,
      '1 seed · 34 peers · ↓ 2,4 MB/s · ↑ 180 KB/s · 37% do arquivo',
    );
  });

  test('P2P preso: relógio, janela de stall e diagnóstico', () {
    expect(formatTorrentElapsed(const Duration(seconds: 23)), '0:23');
    expect(formatTorrentElapsed(const Duration(minutes: 4, seconds: 5)), '4:05');
    // Padrão 5 min: 60 s sem avanço desiste e desce de fonte.
    expect(
      torrentStallWindow(const Duration(minutes: 5)),
      const Duration(seconds: 60),
    );
    // Prazo curto não vira desistência instantânea; prazo
    // longo não segura spinner morto por minutos.
    expect(
      torrentStallWindow(const Duration(minutes: 1)),
      const Duration(seconds: 30),
    );
    expect(
      torrentStallWindow(const Duration(minutes: 30)),
      const Duration(seconds: 90),
    );
    // Fonte que declarou 0 seeders: janela curta.
    expect(
      torrentStallWindow(const Duration(minutes: 5), declaredSeeders: 0),
      const Duration(seconds: 30),
    );
    expect(
      torrentMetadataLabel(
        elapsed: const Duration(seconds: 23),
        declaredSeeders: 0,
        trackers: 0,
      ),
      'Procurando peers e metadados… · 0:23 · '
      'fonte declarou 0 seeders · sem trackers (só DHT)',
    );
    expect(
      torrentMetadataLabel(
        elapsed: const Duration(minutes: 1, seconds: 2),
        percent: 40,
        declaredSeeders: 12,
        trackers: 3,
      ),
      'Metadados do torrent… 40% · 1:02 · '
      'fonte declarou 12 seeders · 3 trackers',
    );
  });

  test('Ilimitado arquivo: forte libera, fraco segura, avançado libera', () {
    final settings = _settings(TorrentMode.debrid)
      ..setTorrentMaxSizeGb(0)
      ..setTorrentLocalBufferMb(256);
    expect(settings.torrentMaxSizeUnlimited, isTrue);
    expect(settings.effectiveTorrentMaxSizeGb, isNull);
    expect(settings.effectiveTorrentLocalBufferMb, 256);
    AppSettings.deviceTotalMemoryMb = 917;
    addTearDown(() => AppSettings.deviceTotalMemoryMb = 0);
    expect(settings.effectiveTorrentMaxSizeGb, 20);
    expect(settings.effectiveTorrentLocalBufferMb, 32);
    settings.advancedSettingsEnabled = true;
    expect(settings.effectiveTorrentMaxSizeGb, isNull);
    expect(settings.effectiveTorrentLocalBufferMb, 256);
  });
}
