import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/anime_pairing.dart';
import 'package:poteplay/media_merge.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaItem anime({
  String title = 'Obra',
  int? simklId,
  Map<String, String> ids = const {},
  List<String> sources = const [],
}) => MediaItem(
  title: title,
  simklId: simklId,
  endpointType: 'anime',
  ids: ids,
  sources: sources,
  year: 2020,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('duplicado Simkl x AniList do mesmo MAL funde num card', () async {
    final out = await pairAnimeGridItems([
      anime(
        title: 'Overflow',
        simklId: 10,
        ids: {'mal': '40000'},
        sources: ['simkl'],
      ),
      anime(
        title: 'Overflow: Transbordando',
        ids: {'anilist': '110000', 'mal': '40000'},
        sources: ['anilist'],
      ),
      anime(title: 'Outro', simklId: 11, ids: {'mal': '40001'}),
    ], cache: AnimePairingCache());
    expect(out, hasLength(2));
    expect(out.first.simklId, 10);
    expect(out.first.ids['anilist'], '110000');
    expect(cardSourcesOf(out.first), ['anilist', 'simkl', 'mal']);
  });

  test('Simkl com MAL ganha AniList numa consulta em lote só', () async {
    var calls = 0;
    List<int>? asked;
    final cache = AnimePairingCache();
    final out = await pairAnimeGridItems(
      [
        anime(title: 'A', simklId: 1, ids: {'mal': '100'}),
        anime(title: 'B', simklId: 2, ids: {'mal': '200'}),
        anime(title: 'Sem MAL', simklId: 3),
        const MediaItem(title: 'Filme', endpointType: 'movies', simklId: 4),
      ],
      cache: cache,
      fetchAniListIdsByMal: (malIds) async {
        calls++;
        asked = malIds;
        return {100: 1000};
      },
    );
    expect(calls, 1);
    expect(asked, containsAll([100, 200]));
    expect(out[0].ids['anilist'], '1000');
    expect(cardSourcesOf(out[0]), ['anilist', 'simkl', 'mal']);
    // Sem entrada AniList: nenhum ícone inventado, e o
    // negativo fica no cache pra não reconsultar.
    expect(out[1].ids['anilist'], isNull);
    expect(cardSourcesOf(out[1]), ['simkl', 'mal']);
    expect((await cache.lookup(malId: '200'))?.negative, isTrue);
    expect((await cache.lookup(malId: '100'))?.simklId, 1);

    // Segunda grade: cache responde, rede nem é chamada.
    final again = await pairAnimeGridItems(
      [anime(title: 'A', simklId: 1, ids: {'mal': '100'})],
      cache: cache,
      fetchAniListIdsByMal: (_) async => throw StateError('não devia chamar'),
    );
    expect(again.single.ids['anilist'], '1000');
  });

  test('item AniList ganha simklId da base local pelo MAL', () async {
    final out = await pairAnimeGridItems(
      [
        anime(ids: {'anilist': '110000', 'mal': '40000'}, sources: ['anilist']),
      ],
      cache: AnimePairingCache(),
      simklIdForMal: (mal) => mal == '40000' ? 10 : null,
    );
    expect(out.single.simklId, 10);
    expect(cardSourcesOf(out.single), ['anilist', 'simkl', 'mal']);
  });

  test('falha da AniList não derruba nem grava negativo', () async {
    final cache = AnimePairingCache();
    final out = await pairAnimeGridItems(
      [anime(simklId: 1, ids: {'mal': '100'})],
      cache: cache,
      fetchAniListIdsByMal: (_) async => throw StateError('429'),
    );
    expect(out.single.ids['anilist'], isNull);
    final known = await cache.lookup(malId: '100');
    expect(known?.negative, isNot(true));
  });

  test('anilistIdsByMalIds manda idMal_in e lê id/idMal', () async {
    final api = AniListApi(
      client: MockClient((req) async {
        final body = jsonDecode(req.body) as Map;
        expect(body['query'], contains('idMal_in'));
        expect((body['variables'] as Map)['ids'], [100, 200]);
        return http.Response(
          jsonEncode({
            'data': {
              'Page': {
                'media': [
                  {'id': 1000, 'idMal': 100},
                  {'id': 2000, 'idMal': null},
                ],
              },
            },
          }),
          200,
        );
      }),
    );
    expect(await api.anilistIdsByMalIds([100, 200, 100]), {100: 1000});
  });
}
