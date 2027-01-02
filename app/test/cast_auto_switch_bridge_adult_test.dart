// Leva 01/01/2027: (1) cast troca automática de fonte,
// (2) anime só AniList sem imdb/kitsu busca fonte pela ponte
// título+ano nas extensões, (3) faixa 18 combinada não
// descarta ano/gênero/etc na consulta AniList.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/cast.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/simkl.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('cast: classificação e decisão da troca automática', () {
    test('formato/codec troca na hora, nunca repete', () {
      final kind = castFailureKind(
        'A TV conectou, mas recusou carregar esta fonte '
        '(erro 104). Pode ser o formato/codec do arquivo',
      );
      expect(kind, CastFailureKind.format);
      expect(
        castFallbackAction(kind: kind, attempt: 1, hasNext: true),
        CastFallbackAction.switchNext,
      );
      expect(
        castFallbackAction(kind: kind, attempt: 1, hasNext: false),
        CastFallbackAction.giveUp,
      );
    });

    test('timeout ganha 2ª e 3ª tentativa, depois troca', () {
      // A mensagem de recusa cita formato mesmo no timeout:
      // o detalhe "sem resposta" manda.
      final kind = castFailureKind(
        'recusou carregar (sem resposta da TV em 20 segundos). '
        'Pode ser o formato/codec',
      );
      expect(kind, CastFailureKind.timeout);
      expect(castFailureKind(null, timedOut: true), CastFailureKind.timeout);
      expect(
        castFallbackAction(kind: kind, attempt: 1, hasNext: true),
        CastFallbackAction.retrySame,
      );
      expect(
        castFallbackAction(kind: kind, attempt: 2, hasNext: true),
        CastFallbackAction.retrySame,
      );
      expect(
        castFallbackAction(kind: kind, attempt: 3, hasNext: true),
        CastFallbackAction.switchNext,
      );
      expect(
        castFallbackAction(kind: kind, attempt: 3, hasNext: false),
        CastFallbackAction.giveUp,
      );
    });

    test('falha de sessão não queima a hierarquia', () {
      for (final error in [
        'Não consegui conectar no aparelho (erro 3).',
        'Aparelho não encontrado na rede.',
        'A sessão com a TV caiu antes de carregar.',
      ]) {
        final kind = castFailureKind(error);
        expect(kind, CastFailureKind.session, reason: error);
        expect(
          castFallbackAction(kind: kind, attempt: 1, hasNext: true),
          CastFallbackAction.giveUp,
        );
      }
    });

    test('aviso da troca é honesto e nomeia a próxima', () {
      expect(
        castAutoSwitchNotice(
          kind: CastFailureKind.format,
          nextLabel: 'Ext B · 720p',
        ),
        contains('recusou esta fonte (formato/codec)'),
      );
      expect(
        castAutoSwitchNotice(
          kind: CastFailureKind.timeout,
          nextLabel: 'Ext B · 720p',
        ),
        contains('3ª tentativa'),
      );
    });
  });

  group('faixa 18 combinada na AniList', () {
    test('adultPage manda ano/gênero/tag/formato/nota/país junto', () async {
      Map<String, dynamic>? variables;
      final api = AniListApi(
        client: MockClient((req) async {
          variables =
              (jsonDecode(req.body) as Map)['variables']
                  as Map<String, dynamic>;
          return _json({
            'data': {
              'Page': {
                'pageInfo': {'total': 1, 'hasNextPage': false},
                'media': [
                  {
                    'id': 9,
                    'title': {'romaji': 'Adulto 2026'},
                    'format': 'OVA',
                    'seasonYear': 2026,
                    'isAdult': true,
                  },
                ],
              },
            },
          });
        }),
      );
      final r = await api.adultPage(
        page: 2,
        sort: 'voted',
        genre: 'romance',
        extraGenres: const ['school'],
        tag: 'Monster Girl',
        format: 'ovas',
        year: 2026,
        minRating: 7,
        country: 'jp',
      );
      expect(variables!['isAdult'], isTrue);
      expect(variables!['page'], 2);
      expect(variables!['sort'], ['SCORE_DESC']);
      expect(variables!['genres'], ['Romance']);
      // Tema somado e tag do painel vão em tag_in (E).
      expect(variables!['tags'], containsAll(['School', 'Monster Girl']));
      expect(variables!['format'], 'OVA');
      expect(variables!['year'], 2026);
      expect(variables!['minScore'], 69);
      expect(variables!['country'], 'JP');
      expect(r.items.single.year, 2026);
      expect(r.items.single.certification, 'Rx');
    });

    test('adultPage com países somados consulta um por país (OU)', () async {
      final countries = <Object?>[];
      final api = AniListApi(
        client: MockClient((req) async {
          final variables =
              (jsonDecode(req.body) as Map)['variables']
                  as Map<String, dynamic>;
          countries.add(variables['country']);
          expect(variables['isAdult'], isTrue);
          expect(variables['year'], 2024);
          return _json({
            'data': {
              'Page': {
                'pageInfo': {'total': 0, 'hasNextPage': false},
                'media': [],
              },
            },
          });
        }),
      );
      await api.adultPage(
        year: 2024,
        country: 'jp',
        extraCountries: const ['kr'],
      );
      expect(countries, ['JP', 'KR']);
    });
  });

  group('ponte título+ano (anime só AniList)', () {
    const item = MediaItem(
      title: 'Muchuu no Tou',
      enTitle: 'Tower of Ecstasy',
      year: 2025,
      endpointType: 'anime',
      animeType: 'ovas',
      ids: {'anilist': '208264'},
    );

    test('precisa de ponte e candidatos incluem anilist', () {
      expect(needsExtensionBridge(item), isTrue);
      expect(
        needsExtensionBridge(
          const MediaItem(
            title: 'X',
            endpointType: 'anime',
            ids: {'kitsu': '1'},
          ),
        ),
        isFalse,
      );
      expect(
        streamIdCandidates(item, const EpisodeItem(number: 2)),
        contains('anilist:208264:2'),
      );
    });

    test('casamento exige título igual e ano compatível', () {
      MediaItem candidate(String title, int? year, String id) => MediaItem(
        title: title,
        year: year,
        endpointType: 'anime',
        sourceType: 'anime',
        sourceId: id,
      );
      expect(
        bestExtensionBridgeMatch(item, [
          candidate('Muchuu no Tou 2', 2025, 'kitsu:2'),
          candidate('Muchuu no Tou', 2019, 'kitsu:3'),
          candidate('Tower of Ecstasy (2025)', 2025, 'kitsu:4'),
        ])?.sourceId,
        'kitsu:4',
      );
      expect(
        bestExtensionBridgeMatch(item, [candidate('Muchuu', 2025, 'kitsu:5')]),
        isNull,
      );
      expect(normalizeBridgeTitle('Ação: O Filme! (TV)'), 'acao o filme');
    });

    test('ids da ponte levam episódio no formato do prefixo', () {
      const matched = MediaItem(
        title: 'Muchuu no Tou',
        year: 2025,
        endpointType: 'anime',
        sourceType: 'anime',
        sourceId: 'kitsu:999',
        ids: {'kitsu': '999', 'imdb': 'tt999'},
      );
      final ids = bridgeStreamIds(item, matched, const EpisodeItem(number: 3));
      expect(ids.first, 'kitsu:999:3');
      expect(ids, contains('tt999:1:3'));
      expect(ids, contains('anilist:208264:3'));
    });

    test('fetchSources acha fonte pela ponte nos catálogos', () async {
      final asked = <String>[];
      final addon = InstalledAddon(
        manifestUrl: 'https://anime.exemplo/manifest.json',
        manifest: const AddonManifest(
          id: 'ext.anime',
          name: 'AnimeExt',
          types: ['anime'],
          resources: [
            AddonResource(
              name: 'stream',
              types: ['anime'],
              idPrefixes: ['kitsu'],
            ),
          ],
          catalogs: [
            AddonCatalog(
              type: 'anime',
              id: 'search',
              name: 'Busca',
              extra: [AddonCatalogExtra(name: 'search')],
            ),
          ],
        ),
      );
      final store = AddonStore(
        StremioClient(
          MockClient((req) async {
            asked.add(req.url.path);
            if (req.url.path.contains('/catalog/')) {
              return _json({
                'metas': [
                  {
                    'id': 'kitsu:999',
                    'type': 'anime',
                    'name': 'Muchuu no Tou',
                    'releaseInfo': '2025',
                  },
                  {
                    'id': 'kitsu:111',
                    'type': 'anime',
                    'name': 'Outro Anime',
                    'releaseInfo': '2025',
                  },
                ],
              });
            }
            final streamEp = RegExp(r'/stream/anime/kitsu%3A999%3A(\d+)')
                .firstMatch(req.url.path);
            if (streamEp != null) {
              return _json({
                'streams': [
                  {
                    'name': 'AnimeExt 720p',
                    'url': 'https://v.exemplo/${streamEp.group(1)}.mp4',
                  },
                ],
              });
            }
            return _json({'streams': []});
          }),
        ),
      );
      store.addons.add(addon);
      final result = await store.fetchSources(
        item,
        const EpisodeItem(number: 2),
      );
      expect(result.sources.map((s) => s.url), ['https://v.exemplo/2.mp4']);
      expect(asked.any((p) => p.contains('/catalog/anime/search/')), isTrue);
      // Episódio seguinte na mesma sessão: o cache da ponte
      // não pode servir o id do episódio anterior.
      final next = await store.fetchSources(item, const EpisodeItem(number: 3));
      expect(next.sources.map((s) => s.url), ['https://v.exemplo/3.mp4']);
    });

    test('extensão anilist é perguntada direto, tipo anime', () async {
      final asked = <String>[];
      final addon = InstalledAddon(
        manifestUrl: 'https://al.exemplo/manifest.json',
        manifest: const AddonManifest(
          id: 'ext.al',
          name: 'AniListExt',
          types: ['anime'],
          resources: [
            AddonResource(
              name: 'stream',
              types: ['anime'],
              idPrefixes: ['anilist'],
            ),
          ],
        ),
      );
      final store = AddonStore(
        StremioClient(
          MockClient((req) async {
            asked.add(req.url.path);
            return _json({
              'streams': [
                {'name': 'AL 1080p', 'url': 'https://v.exemplo/al.mp4'},
              ],
            });
          }),
        ),
      );
      store.addons.add(addon);
      final result = await store.fetchSources(
        item,
        const EpisodeItem(number: 1),
      );
      expect(result.sources, hasLength(1));
      expect(asked.single, contains('/stream/anime/anilist%3A208264%3A1'));
    });

    test(
      'sem casamento na ponte, erro honesto (não lista vazia muda)',
      () async {
        final addon = InstalledAddon(
          manifestUrl: 'https://anime.exemplo/manifest.json',
          manifest: const AddonManifest(
            id: 'ext.anime',
            name: 'AnimeExt',
            types: ['anime'],
            resources: [
              AddonResource(
                name: 'stream',
                types: ['anime'],
                idPrefixes: ['kitsu'],
              ),
            ],
            catalogs: [
              AddonCatalog(
                type: 'anime',
                id: 'search',
                extra: [AddonCatalogExtra(name: 'search')],
              ),
            ],
          ),
        );
        final store = AddonStore(
          StremioClient(
            MockClient((req) async => _json({'metas': [], 'streams': []})),
          ),
        );
        store.addons.add(addon);
        final result = await store.fetchSources(
          item,
          const EpisodeItem(number: 1),
        );
        expect(result.sources, isEmpty);
        expect(result.errors.values.join(), contains('título+ano'));
      },
    );
  });
}
