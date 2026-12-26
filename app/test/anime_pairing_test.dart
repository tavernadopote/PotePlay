import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/anime_pairing.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaItem anime({
  String title = 'Obra',
  int? simklId,
  Map<String, String> ids = const {},
  String? overview,
  String? certification,
  List<MediaItem> relations = const [],
  String? relationType,
  int? year,
  String? fanartPath,
  String? externalFanartUrl,
}) => MediaItem(
  title: title,
  simklId: simklId,
  endpointType: 'anime',
  ids: ids,
  overview: overview,
  certification: certification,
  relations: relations,
  relationType: relationType,
  year: year,
  fanartPath: fanartPath,
  externalFanartUrl: externalFanartUrl,
  epCount: 12,
  userRating: 8,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('cache de pares', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('grava e acha por qualquer ID, completando o par', () async {
      final cache = AnimePairingCache();
      await cache.recordFromItem(
        anime(simklId: 42, ids: {'anilist': '100', 'mal': '200'}),
      );
      expect((await cache.lookup(anilistId: '100'))?.simklId, 42);
      expect((await cache.lookup(malId: '200'))?.anilistId, '100');
      expect((await cache.lookup(simklId: 42))?.malId, '200');
      // Item com um ID só não ensina nada.
      await cache.recordFromItem(anime(ids: {'anilist': '999'}));
      expect(await cache.lookup(anilistId: '999'), isNull);
    });

    test('negativo vence em 7 dias e volta a tentar', () async {
      var now = DateTime(2026, 12, 22);
      final cache = AnimePairingCache(clock: () => now);
      await cache.recordNegative(anilistId: '7', malId: '8');
      expect((await cache.lookup(anilistId: '7'))?.negative, isTrue);
      now = now.add(const Duration(days: 8));
      expect(await cache.lookup(anilistId: '7'), isNull);
    });

    test('persiste entre instâncias', () async {
      await AnimePairingCache().recordFromItem(
        anime(simklId: 1, ids: {'anilist': '2', 'mal': '3'}),
      );
      final again = AnimePairingCache();
      expect((await again.lookup(malId: '3'))?.simklId, 1);
    });
  });

  group('preferência AniList', () {
    test('metadado AniList vence, rastreio Simkl intacto', () {
      final simkl = anime(
        title: 'Titulo Simkl',
        simklId: 42,
        ids: {'mal': '200'},
        overview: 'sinopse simkl',
        certification: 'PG-13',
      );
      final anilist = anime(
        title: 'Titulo AniList',
        ids: {'anilist': '100', 'mal': '200'},
        overview:
            'sinopse anilist bem mais completa e detalhada que a outra',
      );
      final merged = preferAniListMetadata(simkl, anilist);
      expect(merged.title, 'Titulo AniList');
      expect(
        merged.overview,
        'sinopse anilist bem mais completa e detalhada que a outra',
      );
      expect(merged.simklId, 42);
      expect(merged.userRating, 8);
      expect(merged.ids, {'mal': '200', 'anilist': '100'});
      expect(merged.sources.first, 'anilist');
    });

    test('banner AniList não rebaixa outdoor existente', () {
      // Faixa ~1900x400 nunca substitui fanart 16:9
      // (print PC JoJo 25/12/2026); só é reserva.
      final comFanart = anime(simklId: 1, fanartPath: 'abc123');
      final banner = anime(
        externalFanartUrl: 'https://s4.anilist.co/file/banner.jpg',
      );
      final merged = preferAniListMetadata(comFanart, banner);
      expect(merged.fanartPath, 'abc123');
      expect(merged.externalFanartUrl, isNull);
      final semOutdoor = preferAniListMetadata(anime(simklId: 1), banner);
      expect(
        semOutdoor.externalFanartUrl,
        'https://s4.anilist.co/file/banner.jpg',
      );
    });

    test('sinopse AniList encurtada não rebaixa a completa', () {
      const completa =
          'Em um futuro sem sol, os humanos viram plantas para '
          'produzir oxigênio, e um jovem desesperado passa pela '
          'transformação e descobre uma conspiração que muda '
          'tudo o que ele sabia sobre o mundo em que vive.';
      final simkl = anime(simklId: 1, overview: completa);
      final curta = anime(overview: 'A boy becomes a plant.');
      expect(preferAniListMetadata(simkl, curta).overview, completa);
      // Inglês longo também não passa português completo.
      final inglesLongo = anime(
        overview:
            'In a future without the sun, humans turn into plants '
            'to produce oxygen, and a desperate young man goes '
            'through the transformation and discovers a conspiracy '
            'that changes everything he knew about the world.',
      );
      expect(preferAniListMetadata(simkl, inglesLongo).overview, completa);
    });

    test('adulto AniList aperta a trava, nunca afrouxa', () {
      final simkl = anime(simklId: 1, certification: 'PG');
      final adult = anime(certification: 'Rx');
      expect(preferAniListMetadata(simkl, adult).certification, 'Rx');
      final strict = anime(simklId: 1, certification: 'TV-MA');
      final mild = anime(certification: 'PG');
      expect(preferAniListMetadata(strict, mild).certification, 'TV-MA');
    });
  });

  test('cadeia de temporadas ordena prequel/atual/sequel', () {
    final current = anime(title: 'T2', year: 2024);
    final chain = seasonChainOf(current, [
      anime(title: 'Spin', relationType: 'SIDE_STORY', year: 2023),
      anime(title: 'T3', relationType: 'SEQUEL', year: 2026),
      anime(title: 'T1', relationType: 'PREQUEL', year: 2022),
    ]);
    expect(chain.map((e) => e.title), ['T1', 'T2', 'T3']);
  });

  test('detalhe AniList traz relações e estúdios', () async {
    final api = AniListApi(
      client: MockClient((req) async {
        final body = jsonDecode(req.body) as Map;
        expect((body['variables'] as Map)['idMal'], 200);
        return http.Response(
          jsonEncode({
            'data': {
              'Media': {
                'id': 100,
                'idMal': 200,
                'title': {'romaji': 'Obra'},
                'format': 'TV',
                'studios': {
                  'nodes': [
                    {'name': 'Estudio X'},
                  ],
                },
                'relations': {
                  'edges': [
                    {
                      'relationType': 'SEQUEL',
                      'node': {
                        'id': 101,
                        'idMal': 201,
                        'title': {'romaji': 'Obra 2'},
                        'format': 'TV',
                        'seasonYear': 2026,
                      },
                    },
                  ],
                },
              },
            },
          }),
          200,
        );
      }),
    );
    final detail = await api.mediaDetail(malId: '200');
    expect(detail?.studios, ['Estudio X']);
    expect(detail?.relations.single.relationType, 'SEQUEL');
    expect(detail?.relations.single.ids['anilist'], '101');
  });

  test('Simkl resolve por id anilist direto', () async {
    final api = SimklApi(
      'cid',
      client: MockClient((req) async {
        expect(req.url.queryParameters['anilist'], '100');
        return http.Response(
          jsonEncode([
            {
              'title': 'Obra',
              'ids': {'simkl_id': 42, 'anilist': '100', 'mal': '200'},
            },
          ]),
          200,
        );
      }),
      delay: (_) async {},
    );
    final item = await api.byExternalId('anilist', '100');
    expect(item?.simklId, 42);
    expect(item?.endpointType, 'anime');
  });
}
