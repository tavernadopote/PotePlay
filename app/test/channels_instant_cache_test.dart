// Canais instantâneo: última lista boa no aparelho abre na
// hora, revalida por trás só quando vence/muda, troca sem
// piscar e nunca some por falha de rede.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/extensions.dart';

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

AddonStore _addonStore(
  Future<http.Response> Function(http.Request) handler, {
  List<AddonCatalog> catalogs = const [
    AddonCatalog(type: 'tv', id: 'canais', name: 'Canais ao vivo'),
  ],
  bool enabled = true,
}) {
  final store = AddonStore(StremioClient(MockClient(handler)));
  store.addons.add(
    InstalledAddon(
      manifestUrl: 'https://exemplo/addon/segredo-config/manifest.json',
      manifest: AddonManifest(
        id: 'ext.canais',
        name: 'Extensão Canais',
        catalogs: catalogs,
      ),
      enabled: enabled,
    ),
  );
  return store;
}

Map<String, dynamic> _cacheEntry(String name, String id) => {
  'name': name,
  'group': 'Canais ao vivo',
  'addonId': 'ext.canais',
  'sourceType': 'tv',
  'sourceId': id,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('cache de extensão fresco: abre na hora, zero rede', () async {
    SharedPreferences.setMockInitialValues({
      'channel_extension_cache_v1': jsonEncode({
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'channels': [_cacheEntry('Globo', 'globo')],
      }),
    });
    var requests = 0;
    final store = ChannelStore()
      ..addonStore = _addonStore((_) async {
        requests++;
        return _json({'metas': []});
      });
    await store.load();
    // Já está na tela antes de qualquer rede.
    expect(store.extensionChannels.single.name, 'Globo');
    expect(store.allChannels.single.isExtension, isTrue);
    await store.loadExtensionChannels();
    expect(requests, 0);
  });

  test('cache vencido: mostra o salvo e troca por trás se mudar', () async {
    SharedPreferences.setMockInitialValues({
      'channel_extension_cache_v1': jsonEncode({
        'savedAt': DateTime.now()
            .subtract(const Duration(hours: 2))
            .millisecondsSinceEpoch,
        'channels': [_cacheEntry('Antigo', 'antigo')],
      }),
    });
    final gate = Completer<http.Response>();
    final store = ChannelStore()..addonStore = _addonStore((_) => gate.future);
    await store.load();
    expect(store.extensionChannels.single.name, 'Antigo');
    var notifications = 0;
    store.addListener(() => notifications++);
    final pending = store.loadExtensionChannels();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // Revalidando por trás: o salvo continua na tela.
    expect(store.extensionChannels.single.name, 'Antigo');
    gate.complete(
      _json({
        'metas': [
          {'id': 'novo', 'type': 'tv', 'name': 'Novo'},
        ],
      }),
    );
    await pending;
    expect(store.extensionChannels.single.name, 'Novo');
    expect(notifications, 1);
    // Cache novo gravado sem URL nem config da extensão.
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('channel_extension_cache_v1')!;
    expect(raw, contains('Novo'));
    expect(raw, isNot(contains('segredo-config')));
    expect(raw, isNot(contains('"url"')));
  });

  test('revalidação igual não troca nem notifica (sem piscar)', () async {
    final store = ChannelStore()
      ..addonStore = _addonStore(
        (_) async => _json({
          'metas': [
            {'id': 'globo', 'type': 'tv', 'name': 'Globo'},
          ],
        }),
      );
    await store.loadExtensionChannels();
    final before = store.extensionChannels;
    var notifications = 0;
    store.addListener(() => notifications++);
    await store.loadExtensionChannels(force: true);
    expect(identical(store.extensionChannels, before), isTrue);
    expect(notifications, 0);
  });

  test('resposta vazia ou erro mantém a última lista boa', () async {
    var fail = false;
    final store = ChannelStore()
      ..addonStore = _addonStore((_) async {
        if (fail) return http.Response('fora', 503);
        return _json({
          'metas': [
            {'id': 'globo', 'type': 'tv', 'name': 'Globo'},
          ],
        });
      });
    await store.loadExtensionChannels();
    expect(store.extensionChannels, hasLength(1));
    fail = true;
    await store.loadExtensionChannels(force: true);
    expect(store.extensionChannels.single.name, 'Globo');
  });

  test('cache não ressuscita extensão desligada', () async {
    SharedPreferences.setMockInitialValues({
      'channel_extension_cache_v1': jsonEncode({
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'channels': [_cacheEntry('Globo', 'globo')],
      }),
    });
    final store = ChannelStore()
      ..addonStore = _addonStore(
        (_) async => _json({'metas': []}),
        enabled: false,
      );
    await store.load();
    expect(store.extensionChannels, isEmpty);
  });

  test('cache de extensão respeita teto de entradas e tamanho', () async {
    final catalogs = [
      for (var i = 0; i < 9; i++)
        AddonCatalog(type: 'tv', id: 'c$i', name: 'Cat $i'),
    ];
    final store = ChannelStore()
      ..addonStore = _addonStore((req) async {
        final cat = req.url.pathSegments[2];
        return _json({
          'metas': [
            for (var i = 0; i < 300; i++)
              {'id': '$cat-$i', 'type': 'tv', 'name': 'Canal $cat $i'},
          ],
        });
      }, catalogs: catalogs);
    await store.loadExtensionChannels();
    expect(store.extensionChannels.length, greaterThan(2000));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('channel_extension_cache_v1')!;
    final decoded = jsonDecode(raw) as Map;
    expect(
      (decoded['channels'] as List).length,
      lessThanOrEqualTo(ChannelStore.maxCachedExtensionChannels),
    );
    expect(raw.length, lessThanOrEqualTo(ChannelStore.maxExtensionCacheBytes));
  });

  group('lista própria: prazo e troca', () {
    ChannelPlaylist m3u({String url = 'https://x/a.m3u8'}) => ChannelPlaylist(
      id: 'pl1',
      name: 'Lista',
      sourceUrl: 'https://exemplo/lista.m3u',
      channels: [Channel(name: 'A', url: url, group: 'G', playlistId: 'pl1')],
    );

    test('load não toca na rede; lista salva abre na hora', () async {
      SharedPreferences.setMockInitialValues({
        'channel_playlists_v1': jsonEncode([m3u().toJson()]),
        'epg_url': 'https://exemplo/epg.xml',
      });
      var requests = 0;
      final store = ChannelStore(
        MockClient((_) async {
          requests++;
          return http.Response('#EXTM3U\n', 200);
        }),
      );
      await store.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(store.allChannels.single.name, 'A');
      expect(requests, 0);
    });

    test('fresca não rebaixa; vencida revalida por trás', () async {
      SharedPreferences.setMockInitialValues({
        'channel_playlists_v1': jsonEncode([m3u().toJson()]),
        'channel_refresh_meta_v1': jsonEncode({
          'pl1': DateTime.now().millisecondsSinceEpoch,
        }),
      });
      var requests = 0;
      final store = ChannelStore(
        MockClient((_) async {
          requests++;
          return http.Response(
            '#EXTM3U\n#EXTINF:-1 group-title="G",A\nhttps://x/a.m3u8\n',
            200,
          );
        }),
      );
      await store.load();
      expect(store.playlistNeedsRefresh(store.playlists.single), isFalse);
      store.ensureChannelsFresh();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(requests, 0);
    });

    test('sem registro (legado) e token vencendo pedem revalidação', () async {
      String jwt(int exp) {
        String b64(Object o) =>
            base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
        return '${b64({'alg': 'none'})}.${b64({'exp': exp})}.assinatura';
      }

      final expiring =
          'https://x/master.m3u8?jwt=${jwt(DateTime.now().add(const Duration(minutes: 30)).millisecondsSinceEpoch ~/ 1000)}';
      SharedPreferences.setMockInitialValues({
        'channel_playlists_v1': jsonEncode([m3u(url: expiring).toJson()]),
        'channel_refresh_meta_v1': jsonEncode({
          'pl1': DateTime.now().millisecondsSinceEpoch,
        }),
      });
      final store = ChannelStore(
        MockClient((_) async => http.Response('', 503)),
      );
      await store.load();
      // Fresca pelo relógio, mas o token vence em 30 min.
      expect(store.playlistNeedsRefresh(store.playlists.single), isTrue);
      // Arquivo/colada nunca revalida (sem origem).
      const local = ChannelPlaylist(id: 'pl2', name: 'Local', channels: []);
      expect(store.playlistNeedsRefresh(local), isFalse);
    });

    test(
      'refresh igual não troca nem notifica; mudado troca uma vez',
      () async {
        var body = '#EXTM3U\n#EXTINF:-1 group-title="G",A\nhttps://x/a.m3u8\n';
        final store = ChannelStore(
          MockClient((_) async => http.Response(body, 200)),
        );
        store.playlists.add(m3u());
        var notifications = 0;
        store.addListener(() => notifications++);
        await store.refreshPlaylist(store.playlists.single);
        expect(notifications, 0);
        expect(store.playlistNeedsRefresh(store.playlists.single), isFalse);
        body = '#EXTM3U\n#EXTINF:-1 group-title="G",B\nhttps://x/b.m3u8\n';
        await store.refreshPlaylist(store.playlists.single);
        expect(notifications, 1);
        expect(store.playlists.single.channels.single.name, 'B');
      },
    );

    test('fingerprint muda com URL/grupo e não com a mesma lista', () {
      const a = [Channel(name: 'A', url: 'https://x/a', group: 'G')];
      const same = [Channel(name: 'A', url: 'https://x/a', group: 'G')];
      const other = [Channel(name: 'A', url: 'https://x/b', group: 'G')];
      expect(channelListFingerprint(a), channelListFingerprint(same));
      expect(channelListFingerprint(a), isNot(channelListFingerprint(other)));
    });
  });

  test('lista grande processa fora da thread e volta inteira', () async {
    final body = StringBuffer('#EXTM3U\n');
    for (var i = 0; i < 8000; i++) {
      body.write(
        '#EXTINF:-1 tvg-id="c$i" group-title="Grupo ${i % 20}",Canal $i\n'
        'https://exemplo/canal-$i.m3u8\n',
      );
    }
    expect(body.length, greaterThan(channelLargeListChars));
    final channels = await parseM3uMaybeIsolate(body.toString());
    expect(channels, hasLength(8000));
    expect(channels.last.name, 'Canal 7999');

    final raw = jsonEncode([
      ChannelPlaylist(
        id: 'pl1',
        name: 'Grande',
        channels: [
          for (var i = 0; i < 6000; i++)
            Channel(name: 'Canal $i', url: 'https://exemplo/$i.m3u8'),
        ],
      ).toJson(),
    ]);
    expect(raw.length, greaterThan(channelLargeListChars));
    final playlists = await decodeChannelPlaylists(raw);
    expect(playlists.single.channels, hasLength(6000));
  });
}
