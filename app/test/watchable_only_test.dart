import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/media_merge.dart';
import 'package:poteplay/simkl.dart';

Map<String, dynamic> anilistJson({
  String type = 'ANIME',
  String format = 'TV',
  List<dynamic>? relations,
}) => {
  'id': 1,
  'idMal': 2,
  'type': type,
  'format': format,
  'title': {'romaji': 'Titulo'},
  'genres': <String>[],
  'isAdult': false,
  if (relations != null) 'relations': {'edges': relations},
};

void main() {
  group('só mídia de assistir (sem mangá/light novel)', () {
    test('AniList: mangá, light novel e one-shot não viram item', () {
      expect(
        AniListApi.mediaItemOfAniList(
          anilistJson(type: 'MANGA', format: 'MANGA'),
          tag: '',
        ),
        isNull,
      );
      expect(
        AniListApi.mediaItemOfAniList(
          anilistJson(type: 'MANGA', format: 'NOVEL'),
          tag: '',
        ),
        isNull,
      );
      expect(
        AniListApi.mediaItemOfAniList(
          anilistJson(format: 'ONE_SHOT'),
          tag: '',
        ),
        isNull,
      );
    });

    test('AniList: TV, filme, OVA, ONA e especial ficam', () {
      for (final format in ['TV', 'TV_SHORT', 'MOVIE', 'OVA', 'ONA', 'SPECIAL']) {
        expect(
          AniListApi.mediaItemOfAniList(anilistJson(format: format), tag: ''),
          isNotNull,
          reason: format,
        );
      }
    });

    test('relacionados: adaptação em mangá/novel some, sequência fica', () {
      final item = AniListApi.mediaItemOfAniList(
        anilistJson(
          relations: [
            {
              'relationType': 'ADAPTATION',
              'node': anilistJson(type: 'MANGA', format: 'MANGA'),
            },
            {
              'relationType': 'SOURCE',
              'node': anilistJson(type: 'MANGA', format: 'NOVEL'),
            },
            {
              'relationType': 'SEQUEL',
              'node': anilistJson(format: 'OVA'),
            },
          ],
        ),
        tag: '',
      )!;
      expect(item.relations, hasLength(1));
      expect(item.relations.single.relationType, 'SEQUEL');
      expect(item.relations.single.animeType, 'ovas');
    });

    test('mescla: leitura de cache/fonte antiga não entra', () {
      final merged = mergeMediaSources({
        'anilist': const MediaItem(
          title: 'Anime',
          endpointType: 'anime',
          relations: [
            MediaItem(
              title: 'Manga',
              endpointType: 'anime',
              animeType: 'manga',
            ),
            MediaItem(
              title: 'Novel',
              endpointType: 'manga',
              animeType: 'novels',
            ),
            MediaItem(title: 'OVA', endpointType: 'anime', animeType: 'ovas'),
          ],
        ),
      });
      expect(merged.relations.map((r) => r.title), ['OVA']);
    });
  });
}
