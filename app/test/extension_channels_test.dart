// Canais de extensões (catálogo live/TV Stremio) mesclados na
// área de Canais com as listas próprias (17/12/2026).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/extensions.dart';

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('isLiveCatalog reconhece tipo/id/nome de canal', () {
    expect(
      isLiveCatalog(const AddonCatalog(type: 'tv', id: 'canais')),
      isTrue,
    );
    expect(
      isLiveCatalog(const AddonCatalog(type: 'channel', id: 'x')),
      isTrue,
    );
    expect(
      isLiveCatalog(
        const AddonCatalog(type: 'movie', id: 'live-tv', name: 'Ao vivo'),
      ),
      isTrue,
    );
    expect(
      isLiveCatalog(const AddonCatalog(type: 'movie', id: 'popular')),
      isFalse,
    );
  });

  test('sinônimos: em alta/novas séries = conceito do Simkl', () {
    expect(
      catalogConcept(
        const AddonCatalog(type: 'series', id: 'trending', name: 'Em alta'),
      ),
      'trending:tv',
    );
    expect(
      catalogConcept(
        const AddonCatalog(type: 'series', id: 'new', name: 'Novas séries'),
      ),
      'new:tv',
    );
    expect(
      catalogConcept(
        const AddonCatalog(type: 'movie', id: 'popular', name: 'Populares'),
      ),
      'trending:movies',
    );
    expect(
      catalogConcept(
        const AddonCatalog(type: 'movie', id: 'terror', name: 'Terror'),
      ),
      isNull,
    );
    expect(simklRowConcepts['simkl:tv'], 'trending:tv');
  });

  test('canais da extensão mesclam e resolvem stream ao abrir', () async {
    final addonStore = AddonStore(
      StremioClient(
        MockClient((req) async {
          if (req.url.path.contains('/catalog/')) {
            return _json({
              'metas': [
                {
                  'id': 'canal-globo',
                  'type': 'tv',
                  'name': 'Globo',
                  'poster': 'https://exemplo/globo.png',
                },
              ],
            });
          }
          if (req.url.path.contains('/stream/')) {
            return _json({
              'streams': [
                {'url': 'https://exemplo/globo.m3u8', 'name': 'HD'},
              ],
            });
          }
          return http.Response('{}', 404);
        }),
      ),
    );
    addonStore.addons.add(
      InstalledAddon(
        manifestUrl: 'https://exemplo/addon/manifest.json',
        manifest: const AddonManifest(
          id: 'ext.canais',
          name: 'Extensão Canais',
          catalogs: [
            AddonCatalog(type: 'tv', id: 'canais', name: 'Canais ao vivo'),
            AddonCatalog(type: 'movie', id: 'filmes'),
          ],
        ),
      ),
    );
    final store = ChannelStore()..addonStore = addonStore;
    await store.loadExtensionChannels();
    expect(store.extensionChannels, hasLength(1));
    final channel = store.allChannels.single;
    expect(channel.name, 'Globo');
    expect(channel.group, 'Canais ao vivo');
    expect(channel.isExtension, isTrue);
    expect(
      await store.resolveUrl(channel),
      'https://exemplo/globo.m3u8',
    );
  });
}
