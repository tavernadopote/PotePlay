// Legendas das extensões (recurso subtitles), busca nos
// catálogos que declaram extra search, próximo episódio na
// mesma fonte (bingeGroup) e cache da última fonte.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/simkl.dart';

InstalledAddon _addon({
  String id = 'ext.a',
  String name = 'Extensão A',
  String manifestUrl = 'https://a.exemplo/manifest.json',
  List<AddonResource> resources = const [AddonResource(name: 'stream')],
  List<AddonCatalog> catalogs = const [],
  bool enabled = true,
}) => InstalledAddon(
  manifestUrl: manifestUrl,
  manifest: AddonManifest(
    id: id,
    name: name,
    types: const ['movie', 'series'],
    resources: resources,
    catalogs: catalogs,
  ),
  enabled: enabled,
);

AddonStore _store(
  List<InstalledAddon> addons,
  Future<http.Response> Function(http.Request) handler,
) {
  final store = AddonStore(StremioClient(MockClient(handler)));
  store.addons.addAll(addons);
  return store;
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

StreamSource _source({
  String addonId = 'ext.a',
  String addonName = 'Extensão A',
  String title = 'Fonte 1080p',
  String? bingeGroup,
  String url = 'https://exemplo/v.mp4',
}) => StreamSource(
  addonId: addonId,
  addonName: addonName,
  title: title,
  url: url,
  bingeGroup: bingeGroup,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('recurso subtitles', () {
    test('cliente monta subtitles/{type}/{id}.json com token e '
        'id de episódio, parse defensivo', () async {
      final urls = <String>[];
      final client = StremioClient(
        MockClient((req) async {
          urls.add(req.url.toString());
          return _json({
            'subtitles': [
              {'id': 'pt-1', 'url': 'https://x/pt.srt', 'lang': 'por'},
              {'url': 'https://x/en.srt', 'lang': 'eng'},
              {'lang': 'spa'}, // sem url: fora
              'lixo',
              {'id': 7, 'url': 'https://x/num.srt', 'lang': 'por'},
            ],
          });
        }),
      );
      final addon = _addon(
        manifestUrl: 'https://a.exemplo/conf/manifest.json?token=segredo',
      );
      final subs = await client.subtitles(addon, 'series', 'tt1234567:1:2');
      expect(urls.single, contains('/conf/subtitles/series/'));
      expect(urls.single, contains('tt1234567%3A1%3A2.json'));
      expect(urls.single, endsWith('?token=segredo'));
      expect(subs, hasLength(3));
      expect(subs.first.id, 'pt-1');
      expect(subs.first.lang, 'por');
      expect(subs.first.url, 'https://x/pt.srt');
      expect(subs.first.addonId, 'ext.a');
      expect(subs.first.addonName, 'Extensão A');
      expect(subs.last.id, '7');
    });

    test('resposta sem lista de legendas vira lista vazia', () async {
      final client = StremioClient(
        MockClient((_) async => _json({'subtitles': 'não é lista'})),
      );
      expect(await client.subtitles(_addon(), 'movie', 'tt1'), isEmpty);
    });

    test('busca em todas ligadas que declaram subtitles; '
        'falha de uma não derruba as outras', () async {
      final asked = <String>[];
      final comLegenda = _addon(
        resources: const [
          AddonResource(name: 'stream'),
          AddonResource(name: 'subtitles'),
        ],
      );
      final quebrada = _addon(
        id: 'ext.b',
        name: 'Extensão B',
        manifestUrl: 'https://b.exemplo/manifest.json',
        resources: const [AddonResource(name: 'subtitles')],
      );
      final semRecurso = _addon(
        id: 'ext.c',
        name: 'Extensão C',
        manifestUrl: 'https://c.exemplo/manifest.json',
      );
      final desligada = _addon(
        id: 'ext.d',
        name: 'Extensão D',
        manifestUrl: 'https://d.exemplo/manifest.json',
        resources: const [AddonResource(name: 'subtitles')],
        enabled: false,
      );
      final store = _store([comLegenda, quebrada, semRecurso, desligada], (
        req,
      ) async {
        asked.add(req.url.host);
        if (req.url.host == 'b.exemplo') return _json({}, 500);
        return _json({
          'subtitles': [
            {'id': '1', 'url': 'https://x/pt.srt', 'lang': 'por'},
            // Repetida da mesma extensão: entra uma vez só.
            {'id': '1', 'url': 'https://x/pt.srt', 'lang': 'por'},
          ],
        });
      });
      const item = MediaItem(
        title: 'Série',
        endpointType: 'tv',
        ids: {'imdb': 'tt1234567'},
      );
      final result = await store.fetchSubtitles(
        item,
        const EpisodeItem(number: 2, season: 1),
      );
      expect(asked, containsAll(['a.exemplo', 'b.exemplo']));
      expect(asked, isNot(contains('c.exemplo')));
      expect(asked, isNot(contains('d.exemplo')));
      expect(result.subtitles, hasLength(1));
      expect(result.subtitles.single.addonName, 'Extensão A');
      expect(result.errors.keys, ['Extensão B']);
    });

    test('respeita types/idPrefixes do recurso e tenta o '
        'próximo ID candidato', () async {
      final asked = <String>[];
      final addon = _addon(
        resources: const [
          AddonResource(
            name: 'subtitles',
            types: ['series'],
            idPrefixes: ['tt', 'kitsu'],
          ),
        ],
      );
      final store = _store([addon], (req) async {
        asked.add(req.url.toString());
        if (req.url.toString().contains('kitsu')) return _json({}, 404);
        return _json({
          'subtitles': [
            {'url': 'https://x/pt.srt', 'lang': 'por'},
          ],
        });
      });
      const anime = MediaItem(
        title: 'Anime',
        endpointType: 'anime',
        ids: {'imdb': 'tt999', 'kitsu': '42'},
      );
      final result = await store.fetchSubtitles(
        anime,
        const EpisodeItem(number: 25),
      );
      // kitsu corrido falhou, imdb T1 corrido respondeu.
      expect(asked, hasLength(2));
      expect(result.subtitles.single.lang, 'por');
      expect(result.errors, isEmpty);

      // Filme não casa com types [series]: nem pergunta.
      asked.clear();
      final filme = await store.fetchSubtitlesForId('movie', 'tt999');
      expect(asked, isEmpty);
      expect(filme.subtitles, isEmpty);
    });

    test('mesma legenda de extensões diferentes fica com as '
        'duas origens', () async {
      InstalledAddon sub(String id, String host) => _addon(
        id: id,
        name: id,
        manifestUrl: 'https://$host/manifest.json',
        resources: const [AddonResource(name: 'subtitles')],
      );
      final store = _store([sub('a', 'a.exemplo'), sub('b', 'b.exemplo')], (
        _,
      ) async {
        return _json({
          'subtitles': [
            {'url': 'https://x/pt.srt', 'lang': 'por'},
          ],
        });
      });
      final result = await store.fetchSubtitlesForId('movie', 'tt1');
      expect(result.subtitles, hasLength(2));
      expect(result.subtitles.map((s) => s.addonId), ['a', 'b']);
    });

    test('legenda embutida na fonte guarda id e extensão', () {
      final source = StreamSource.fromJson(
        {
          'url': 'https://exemplo/v.mp4',
          'subtitles': [
            {'id': 's1', 'url': 'https://x/pt.srt', 'lang': 'por'},
          ],
        },
        addonId: 'ext.a',
        addonName: 'Extensão A',
      );
      final sub = source.externalSubtitles.single;
      expect(sub.id, 's1');
      expect(sub.addonId, 'ext.a');
      expect(sub.addonName, 'Extensão A');
      expect(ExternalSubtitle.fromJson(sub.toJson()), sub);
      expect(ExternalSubtitle.fromJson({'lang': 'por'}), isNull);
      expect(ExternalSubtitle.fromJson('lixo'), isNull);
    });
  });

  group('busca nos catálogos das extensões', () {
    test('extra do catálogo é lido e sobrevive ao salvar', () {
      final catalog = AddonCatalog.fromJson({
        'type': 'movie',
        'id': 'search',
        'name': 'Busca',
        'extra': [
          {'name': 'search', 'isRequired': true},
          {
            'name': 'genre',
            'options': ['Ação', 'Drama'],
          },
          {'name': 'skip'},
        ],
      });
      expect(catalog.supportsSearch, isTrue);
      expect(catalog.extra.first.isRequired, isTrue);
      expect(catalog.extra[1].options, ['Ação', 'Drama']);
      final reread = AddonCatalog.fromJson(catalog.toJson());
      expect(reread.supportsSearch, isTrue);
      expect(reread.extra, hasLength(3));

      // Formato antigo: extraSupported/extraRequired.
      final legacy = AddonCatalog.fromJson({
        'type': 'series',
        'id': 'top',
        'extraSupported': ['genre', 'search'],
        'extraRequired': ['search'],
      });
      expect(legacy.supportsSearch, isTrue);
      expect(
        legacy.extra.firstWhere((e) => e.name == 'search').isRequired,
        isTrue,
      );

      // Sem extra: não declara busca.
      expect(
        AddonCatalog.fromJson({'type': 'movie', 'id': 'top'}).supportsSearch,
        isFalse,
      );

      // Manifest inteiro: salvar e reler mantém a declaração.
      final manifest = AddonManifest.fromJson({
        'id': 'ext.a',
        'name': 'A',
        'catalogs': [catalog.toJson()],
      });
      final rereadManifest = AddonManifest.fromJson(manifest.toJson());
      expect(rereadManifest.catalogs.single.supportsSearch, isTrue);
    });

    test('busca só nos catálogos com extra search, agrupado, '
        'com falha isolada', () async {
      final asked = <String>[];
      const buscaFilmes = AddonCatalog(
        type: 'movie',
        id: 'search',
        name: 'Filmes',
        extra: [AddonCatalogExtra(name: 'search', isRequired: true)],
      );
      const semBusca = AddonCatalog(type: 'movie', id: 'top', name: 'Top');
      const loja = AddonCatalog(
        type: 'addon',
        id: 'store',
        extra: [AddonCatalogExtra(name: 'search')],
      );
      final a = _addon(
        manifestUrl: 'https://a.exemplo/manifest.json?token=segredo',
        catalogs: const [buscaFilmes, semBusca, loja],
      );
      final b = _addon(
        id: 'ext.b',
        name: 'Extensão B',
        manifestUrl: 'https://b.exemplo/manifest.json',
        catalogs: const [
          AddonCatalog(
            type: 'series',
            id: 'busca',
            extra: [AddonCatalogExtra(name: 'search')],
          ),
        ],
      );
      final desligada = _addon(
        id: 'ext.c',
        name: 'Extensão C',
        manifestUrl: 'https://c.exemplo/manifest.json',
        catalogs: const [buscaFilmes],
        enabled: false,
      );
      final store = _store([a, b, desligada], (req) async {
        asked.add(req.url.toString());
        if (req.url.host == 'b.exemplo') return _json({}, 503);
        return _json({
          'metas': [
            {'id': 'tt1', 'type': 'movie', 'name': 'Ação Total'},
            {'id': 'tt1', 'type': 'movie', 'name': 'Ação Total (dup)'},
            {'type': 'movie'}, // sem nome nem id: fora
            {'id': 'tt2', 'type': 'movie', 'name': 'Outro Filme'},
          ],
        });
      });
      final result = await store.searchCatalogs('ação total');
      // Só o catálogo de busca da A e o da B foram perguntados.
      expect(asked, hasLength(2));
      expect(asked.first, contains('/catalog/movie/search/search='));
      expect(asked.first, isNot(contains(' ')));
      expect(asked.first, endsWith('.json?token=segredo'));
      expect(asked.join(), isNot(contains('c.exemplo')));
      expect(asked.join(), isNot(contains('/top')));
      expect(asked.join(), isNot(contains('addon/store')));

      expect(result.groups, hasLength(1));
      final group = result.groups.single;
      expect(group.title, 'Extensão A · Filmes');
      expect(group.items.map((i) => i.title), ['Ação Total', 'Outro Filme']);
      expect(group.items.first.sourceId, 'tt1');
      expect(result.errors.keys, ['Extensão B · busca']);
    });

    test('termo vazio não pergunta; limite por catálogo vale', () async {
      var requests = 0;
      final a = _addon(
        catalogs: const [
          AddonCatalog(
            type: 'movie',
            id: 'search',
            extra: [AddonCatalogExtra(name: 'search')],
          ),
        ],
      );
      final store = _store([a], (_) async {
        requests++;
        return _json({
          'metas': [
            for (var i = 0; i < 10; i++)
              {'id': 'tt$i', 'type': 'movie', 'name': 'Filme $i'},
          ],
        });
      });
      expect((await store.searchCatalogs('   ')).isEmpty, isTrue);
      expect(requests, 0);
      final result = await store.searchCatalogs('filme', limitPerCatalog: 3);
      expect(result.groups.single.items, hasLength(3));
    });

    test('grupos voltam na hierarquia, não na ordem de chegada', () async {
      InstalledAddon comBusca(String id, String host) => _addon(
        id: id,
        name: id,
        manifestUrl: 'https://$host/manifest.json',
        catalogs: const [
          AddonCatalog(
            type: 'movie',
            id: 'search',
            extra: [AddonCatalogExtra(name: 'search')],
          ),
        ],
      );
      final store = _store(
        [comBusca('lenta', 'lenta.exemplo'), comBusca('rapida', 'r.exemplo')],
        (req) async {
          if (req.url.host == 'lenta.exemplo') {
            await Future<void>.delayed(const Duration(milliseconds: 30));
          }
          return _json({
            'metas': [
              {'id': 'tt1', 'type': 'movie', 'name': 'Filme'},
            ],
          });
        },
      );
      final result = await store.searchCatalogs('filme');
      expect(result.groups.map((g) => g.addonName), ['lenta', 'rapida']);
    });
  });

  group('próximo episódio na mesma fonte', () {
    final previous = _source(
      title: 'Grupo X 1080p',
      bingeGroup: 'grupo-x',
      url: 'https://exemplo/ep1.mp4',
    );

    test('mesmo bingeGroup da mesma extensão vence a ordem normal', () {
      final ordered = [
        _source(
          addonId: 'ext.b',
          addonName: 'B',
          title: 'Outra 2160p',
          url: 'https://exemplo/b.mp4',
        ),
        _source(
          title: 'Grupo X 1080p',
          bingeGroup: 'grupo-x',
          url: 'https://exemplo/ep2.mp4',
        ),
      ];
      expect(pickNextEpisodeSource(ordered, previous: previous), ordered[1]);
    });

    test('bingeGroup em outra extensão vence mesma extensão', () {
      final ordered = [
        _source(title: 'Mesma ext 1080p', url: 'https://exemplo/a.mp4'),
        _source(
          addonId: 'ext.b',
          addonName: 'B',
          title: 'Grupo X 720p',
          bingeGroup: 'grupo-x',
          url: 'https://exemplo/b.mp4',
        ),
      ];
      expect(pickNextEpisodeSource(ordered, previous: previous), ordered[1]);
    });

    test('sem bingeGroup: mesma extensão e qualidade igual, '
        'depois parecida', () {
      final semGrupo = _source(title: 'Anterior 1080p');
      final ordered = [
        _source(
          addonId: 'ext.b',
          addonName: 'B',
          title: 'Outra 2160p',
          url: 'https://exemplo/b.mp4',
        ),
        _source(title: 'Mesma ext 720p', url: 'https://exemplo/720.mp4'),
        _source(title: 'Mesma ext 1080p', url: 'https://exemplo/1080.mp4'),
      ];
      // Qualidade igual ganha da parecida mesmo vindo depois.
      expect(pickNextEpisodeSource(ordered, previous: semGrupo), ordered[2]);
      // Sem a igual, a parecida (um degrau) ganha da ordem normal.
      expect(
        pickNextEpisodeSource(ordered.sublist(0, 2), previous: semGrupo),
        ordered[1],
      );
      // Qualidade longe (CAM) na mesma extensão não ganha.
      final comCam = [
        ordered.first,
        _source(title: 'Mesma ext CAM', url: 'https://exemplo/cam.mp4'),
      ];
      expect(pickNextEpisodeSource(comCam, previous: semGrupo), comCam.first);
    });

    test('sem referência ou sem fonte: ordem normal / null', () {
      final ordered = [_source(), _source(title: 'Outra 720p')];
      expect(pickNextEpisodeSource(ordered), ordered.first);
      expect(rankNextEpisodeSources(ordered), ordered);
      expect(pickNextEpisodeSource(const [], previous: previous), isNull);
    });

    test('rank mantém ordem dentro da faixa e cobre tudo', () {
      final ordered = [
        _source(
          addonId: 'ext.b',
          addonName: 'B',
          title: 'B 1080p',
          url: 'https://exemplo/b1.mp4',
        ),
        _source(
          title: 'Grupo X ep2',
          bingeGroup: 'grupo-x',
          url: 'https://exemplo/a1.mp4',
        ),
        _source(
          addonId: 'ext.b',
          addonName: 'B',
          title: 'B 720p',
          url: 'https://exemplo/b2.mp4',
        ),
        _source(title: 'Mesma ext 1080p', url: 'https://exemplo/a2.mp4'),
      ];
      final ranked = rankNextEpisodeSources(ordered, previous: previous);
      expect(ranked.map((s) => s.url), [
        'https://exemplo/a1.mp4', // bingeGroup
        'https://exemplo/a2.mp4', // mesma extensão, mesma qualidade
        'https://exemplo/b1.mp4', // resto na ordem original
        'https://exemplo/b2.mp4',
      ]);
    });

    test('referência pode vir da última fonte guardada; '
        'previous manda sobre last', () {
      final last = LastSourceChoice.fromSource(previous);
      final ordered = [
        _source(
          addonId: 'ext.b',
          addonName: 'B',
          title: 'Outra 2160p',
          url: 'https://exemplo/b.mp4',
        ),
        _source(
          title: 'Grupo X 1080p',
          bingeGroup: 'grupo-x',
          url: 'https://exemplo/ep2.mp4',
        ),
      ];
      expect(pickNextEpisodeSource(ordered, last: last), ordered[1]);
      final outraAnterior = _source(
        addonId: 'ext.b',
        addonName: 'B',
        title: 'Anterior B 2160p',
      );
      expect(
        pickNextEpisodeSource(ordered, previous: outraAnterior, last: last),
        ordered.first,
      );
    });

    test('respeita o filtro: fonte do grupo filtrada fora '
        'não é escolhida', () {
      final sources = [
        _source(
          title: 'Grupo X 2160p',
          bingeGroup: 'grupo-x',
          url: 'https://exemplo/4k.mp4',
        ),
        _source(
          addonId: 'ext.b',
          addonName: 'B',
          title: 'Outra 1080p',
          url: 'https://exemplo/b.mp4',
        ),
      ];
      final ordered = filterAndSortSources(
        sources,
        allowed: {SourceQuality.q1080},
        priority: SourcePriority.quality,
      );
      expect(ordered.hidden, 1);
      expect(
        pickNextEpisodeSource(ordered.visible, previous: previous),
        sources[1],
      );
    });
  });

  group('cache da última fonte', () {
    const item = MediaItem(
      title: 'Série',
      endpointType: 'tv',
      simklId: 123,
      ids: {'imdb': 'tt1234567'},
    );

    test('chave do título usa o ID mais forte', () {
      expect(lastSourceTitleKey(item), 'simkl:123');
      expect(
        lastSourceTitleKey(
          const MediaItem(title: 'X', ids: {'imdb': 'tt1', 'kitsu': '9'}),
        ),
        'imdb:tt1',
      );
      expect(
        lastSourceTitleKey(const MediaItem(title: ' Sem ID ', year: 2020)),
        'titulo:sem id:2020',
      );
    });

    test('lembra por título/episódio e relê do aparelho', () async {
      final cache = LastSourceCache();
      final ep1 = StreamSource(
        addonId: 'ext.a',
        addonName: 'Extensão A',
        title: 'Grupo X 1080p',
        url: 'https://exemplo/ep1.mp4?token=curto',
        bingeGroup: 'grupo-x',
        httpHeaders: const {'referer': 'https://ref.exemplo/'},
        externalSubtitles: const [
          ExternalSubtitle(lang: 'por', url: 'https://x/pt.srt'),
        ],
      );
      await cache.rememberFor(
        item,
        ep1,
        episode: const EpisodeItem(number: 1, season: 1),
      );
      final ep2 = _source(
        title: 'Grupo X 1080p',
        bingeGroup: 'grupo-x',
        url: 'https://exemplo/ep2.mp4',
      );
      await cache.rememberFor(
        item,
        ep2,
        episode: const EpisodeItem(number: 2, season: 1),
      );

      // Episódio exato reusar o link dele; episódio novo cai
      // na mais recente do título (referência de maratona).
      expect(
        cache
            .lookupFor(item, episode: const EpisodeItem(number: 1, season: 1))
            ?.url,
        'https://exemplo/ep1.mp4?token=curto',
      );
      final next = cache.lookupFor(
        item,
        episode: const EpisodeItem(number: 3, season: 1),
      );
      expect(next?.url, 'https://exemplo/ep2.mp4');
      expect(next?.bingeGroup, 'grupo-x');
      expect(next?.quality, SourceQuality.q1080);

      // Nova instância relê do shared_preferences.
      final reloaded = LastSourceCache();
      await reloaded.load();
      final choice = reloaded.lookupFor(
        item,
        episode: const EpisodeItem(number: 1, season: 1),
      );
      expect(choice, isNotNull);
      expect(choice!.playable, isTrue);
      final source = choice.toSource();
      expect(source.url, 'https://exemplo/ep1.mp4?token=curto');
      expect(source.bingeGroup, 'grupo-x');
      expect(source.httpHeaders['referer'], 'https://ref.exemplo/');
      expect(source.externalSubtitles.single.lang, 'por');
      expect(choice.isFresh(const Duration(hours: 1)), isTrue);
      expect(
        choice.isFresh(
          const Duration(hours: 1),
          now: choice.savedAt.add(const Duration(hours: 2)),
        ),
        isFalse,
      );
    });

    test('cache corrompido não derruba; forget/clear limpam', () async {
      SharedPreferences.setMockInitialValues({
        'last_source_v1': '{"quebrado": ',
      });
      final cache = LastSourceCache();
      await cache.load();
      expect(cache.length, 0);
      expect(cache.lookup('simkl:123'), isNull);

      await cache.remember('simkl:1', _source());
      await cache.remember('simkl:2', _source());
      expect(cache.length, 2);
      await cache.forget('simkl:1');
      expect(cache.lookup('simkl:1'), isNull);
      await cache.clear();
      final reloaded = LastSourceCache();
      await reloaded.load();
      expect(reloaded.length, 0);
    });

    test('teto de títulos despeja o mais antigo', () async {
      final cache = LastSourceCache(maxTitles: 2);
      final base = DateTime(2026, 12, 17);
      await cache.remember('a', _source(), now: base);
      await cache.remember(
        'b',
        _source(),
        now: base.add(const Duration(minutes: 1)),
      );
      await cache.remember(
        'c',
        _source(),
        now: base.add(const Duration(minutes: 2)),
      );
      expect(cache.length, 2);
      expect(cache.lookup('a'), isNull);
      expect(cache.lookup('c'), isNotNull);
    });

    test('registro inválido vira null; qualidade desconhecida '
        'não quebra', () {
      expect(LastSourceChoice.fromJson('lixo'), isNull);
      expect(LastSourceChoice.fromJson({'url': 'https://x'}), isNull);
      final choice = LastSourceChoice.fromJson({
        'addonId': 'ext.a',
        'quality': 'qualidade-que-nao-existe',
        'savedAt': 'não é número',
      });
      expect(choice?.quality, SourceQuality.unknown);
      expect(choice?.playable, isFalse);
    });
  });
}
