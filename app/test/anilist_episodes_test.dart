// Anime sem episódios no Simkl (Muchuu no Tou, 22/12/2026):
// OVA em lançamento, contagem desconhecida no MAL/AniList,
// Simkl pareado devolvendo lista vazia. A reserva busca na
// extensão pelo tipo/id que ela declara, depois na AniList
// (streamingEpisodes/contagem) e, sem contagem, episódio 1.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/media_merge.dart';
import 'package:poteplay/simkl.dart';

void main() {
  group('episódios da AniList', () {
    test('OVA em lançamento sem contagem ganha o episódio 1', () {
      final eps = AniListApi.episodesFromAniListMedia(
        {
          'format': 'OVA',
          'status': 'RELEASING',
          'episodes': null,
          'startDate': {'year': 2026, 'month': 5, 'day': 29},
          'nextAiringEpisode': null,
          'streamingEpisodes': const [],
        },
        now: DateTime(2026, 12, 22),
      );
      expect(eps.map((e) => e.key), ['1:1']);
      expect(eps.single.aired, isTrue);
    });

    test('OVA que ainda não lançou não inventa episódio', () {
      final eps = AniListApi.episodesFromAniListMedia(
        {
          'format': 'OVA',
          'status': 'NOT_YET_RELEASED',
          'episodes': null,
          'startDate': {'year': 2027, 'month': 1, 'day': 10},
          'streamingEpisodes': const [],
        },
        now: DateTime(2026, 12, 22),
      );
      expect(eps, isEmpty);
    });

    test('streamingEpisodes vira lista com título e foto', () {
      final eps = AniListApi.episodesFromAniListMedia({
        'format': 'TV',
        'status': 'RELEASING',
        'episodes': null,
        'nextAiringEpisode': {'episode': 3, 'airingAt': 0},
        'streamingEpisodes': [
          {
            'title': 'Episode 1 - Começo',
            'thumbnail': 'https://img.exemplo/1.jpg',
          },
          {'title': 'Episode 2 - Meio', 'thumbnail': null},
        ],
      });
      expect(eps.map((e) => e.number), [1, 2]);
      expect(eps.first.title, contains('Começo'));
      expect(eps.first.imgUrl, 'https://img.exemplo/1.jpg');
      expect(eps.every((e) => e.aired), isTrue);
    });

    test('contagem total completa e marca futuro como não lançado', () {
      final eps = AniListApi.episodesFromAniListMedia({
        'format': 'TV',
        'status': 'RELEASING',
        'episodes': 12,
        'nextAiringEpisode': {'episode': 5, 'airingAt': 0},
        'streamingEpisodes': const [],
      });
      expect(eps.length, 12);
      expect(eps[3].aired, isTrue);
      expect(eps[4].aired, isFalse);
    });

    test('reserva sem rede usa a contagem do item', () {
      const item = MediaItem(
        title: 'Anime',
        endpointType: 'anime',
        animeType: 'tv',
        epCount: 3,
        status: 'finished',
        year: 2020,
      );
      expect(
        AniListApi.fallbackEpisodesOf(item).map((e) => e.number),
        [1, 2, 3],
      );
    });

    test('reserva sem rede: OVA sem contagem ganha episódio 1', () {
      const item = MediaItem(
        title: 'Muchuu no Tou',
        endpointType: 'anime',
        animeType: 'ovas',
        status: 'releasing',
        year: 2026,
        ids: {'anilist': '208264', 'mal': '64297'},
      );
      final eps = AniListApi.fallbackEpisodesOf(
        item,
        now: DateTime(2026, 12, 22),
      );
      expect(eps.map((e) => e.key), ['1:1']);
      // Com episódio numerado, a fonte é pedida com número.
      expect(streamIdCandidates(item, eps.single), contains('mal:64297:1'));
    });
  });

  group('contagem conhecida completa a lista (Mesu wo Karu Mura)', () {
    // 2025, OVA, cabeçalho "2 episódios · 20 min/ep", lista
    // vazia: nenhuma fonte listava um a um (22/12/2026).
    const mesu = MediaItem(
      title: 'Mesu wo Karu Mura',
      endpointType: 'anime',
      animeType: 'ovas',
      year: 2025,
      epCount: 2,
      runtime: 20,
      status: 'finished',
    );

    test('lista vazia gera os 2 episódios da contagem', () {
      final eps = completeEpisodesFromCount(
        const [],
        mesu,
        now: DateTime(2026, 12, 22),
      );
      expect(eps.map((e) => e.key), ['1:1', '1:2']);
      expect(eps.every((e) => e.runtime == 20 && e.aired), isTrue);
    });

    test('fonte que lista só o 1 mantém o dela e ganha o 2', () {
      final eps = completeEpisodesFromCount(
        const [EpisodeItem(number: 1, season: 1, title: 'Primeiro')],
        mesu,
        now: DateTime(2026, 12, 22),
      );
      expect(eps.map((e) => e.number), [1, 2]);
      expect(eps.first.title, 'Primeiro');
    });

    test('lista maior que a contagem não é cortada', () {
      const three = [
        EpisodeItem(number: 1, season: 1),
        EpisodeItem(number: 2, season: 1),
        EpisodeItem(number: 3, season: 1),
      ];
      expect(completeEpisodesFromCount(three, mesu), three);
    });

    test('ainda não lançado não ganha episódio da contagem', () {
      const future = MediaItem(
        title: 'Anemone',
        endpointType: 'anime',
        animeType: 'ovas',
        year: 2026,
        epCount: 2,
        status: 'not_yet_released',
      );
      expect(
        completeEpisodesFromCount(
          const [],
          future,
          now: DateTime(2026, 12, 22),
        ),
        isEmpty,
      );
      expect(
        AniListApi.fallbackEpisodesOf(
          future,
          now: DateTime(2026, 12, 22),
        ),
        isEmpty,
      );
      expect(
        AniListApi.episodesFromAniListMedia({
          'format': 'OVA',
          'status': 'NOT_YET_RELEASED',
          'episodes': 2,
          'streamingEpisodes': const [],
        }),
        isEmpty,
      );
    });

    test('em lançamento não ganha episódio futuro da contagem', () {
      const releasing = MediaItem(
        title: 'Em lançamento',
        endpointType: 'anime',
        animeType: 'tv',
        year: 2026,
        epCount: 12,
        status: 'releasing',
      );
      final eps = completeEpisodesFromCount(
        const [
          EpisodeItem(number: 1, season: 1),
          EpisodeItem(number: 2, season: 1),
        ],
        releasing,
        now: DateTime(2026, 12, 22),
      );
      expect(eps.map((e) => e.number), [1, 2]);
      expect(
        AniListApi.fallbackEpisodesOf(
          releasing,
          now: DateTime(2026, 12, 22),
        ),
        isEmpty,
      );
    });

    test('série de TV não gera pela contagem total', () {
      const show = MediaItem(
        title: 'Série',
        endpointType: 'tv',
        year: 2020,
        epCount: 20,
      );
      expect(completeEpisodesFromCount(const [], show), isEmpty);
    });
  });

  group('candidatos de meta da extensão', () {
    test('anime tenta tipo anime e series com todos os ids', () {
      const item = MediaItem(
        title: 'Muchuu no Tou',
        endpointType: 'anime',
        animeType: 'ovas',
        ids: {'anilist': '208264', 'mal': '64297', 'kitsu': '999'},
      );
      final candidates = metaIdCandidates(item);
      expect(candidates, contains(('anime', 'mal:64297')));
      expect(candidates, contains(('series', 'mal:64297')));
      expect(candidates, contains(('anime', 'kitsu:999')));
      expect(candidates, contains(('anime', 'anilist:208264')));
    });

    test('manifest de anime atende o candidato certo', () {
      const manifest = AddonManifest(
        id: 'ext.anime',
        name: 'ExtAnime',
        types: ['anime'],
        resources: [
          AddonResource(
            name: 'meta',
            types: ['anime'],
            idPrefixes: ['mal', 'kitsu'],
          ),
        ],
      );
      expect(manifest.supports('meta', 'anime', 'mal:64297'), isTrue);
      expect(manifest.supports('meta', 'series', 'mal:64297'), isFalse);
    });
  });
}
