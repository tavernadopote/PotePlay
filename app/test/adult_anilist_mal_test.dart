// Trava adulta AniList + faixa fina MAL (22/12/2026):
// isAdult/tag adulta/gênero Hentai viram Rx; fusão nunca
// afrouxa classificação; MAL G/PG/PG-13/R/R+/Rx mapeia pra
// faixa brasileira arredondando pra cima.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/mal_rating.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> anilistJson({
  bool isAdult = false,
  List<String> genres = const ['Action'],
  List<Map<String, dynamic>> tags = const [],
}) => {
  'id': 1,
  'idMal': 2,
  'title': {'romaji': 'Titulo'},
  'format': 'TV',
  'genres': genres,
  'isAdult': isAdult,
  'tags': tags,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    profileStore.profiles = const [
      Profile(id: 'kid', name: 'Kid', kid: true, ageCeiling: 16),
    ];
    profileStore.activeId = 'kid';
  });

  test('AniList: isAdult, tag adulta e Hentai viram Rx', () {
    expect(
      AniListApi.mediaItemOfAniList(anilistJson(isAdult: true), tag: '')!
          .certification,
      'Rx',
    );
    expect(
      AniListApi.mediaItemOfAniList(
        anilistJson(
          tags: [
            {'name': 'Nudity', 'isAdult': true},
          ],
        ),
        tag: '',
      )!.certification,
      'Rx',
      reason: 'tag adulta da AniList também restringe',
    );
    expect(
      AniListApi.mediaItemOfAniList(
        anilistJson(genres: ['Hentai']),
        tag: '',
      )!.certification,
      'Rx',
    );
    expect(
      AniListApi.mediaItemOfAniList(anilistJson(), tag: '')!.certification,
      isNull,
    );
  });

  test('fusão nunca afrouxa classificação nem perde gênero adulto', () {
    const rx = MediaItem(
      title: 'X',
      endpointType: 'anime',
      certification: 'Rx',
      genres: ['Hentai'],
    );
    const mild = MediaItem(
      title: 'X',
      endpointType: 'anime',
      certification: 'PG-13',
      genres: ['Action'],
    );
    expect(rx.mergedWith(mild).certification, 'Rx');
    expect(mild.mergedWith(rx).certification, 'Rx');
    expect(rx.mergedWith(mild).genres, contains('Hentai'));
    expect(rx.mergedWith(mild).looksAdult, isTrue);
  });

  test('MAL → faixa BR arredondando pra cima', () {
    expect(malRatingToBr('g'), (br: 'L', age: 0));
    expect(malRatingToBr('pg'), (br: '10', age: 10));
    expect(malRatingToBr('pg_13'), (br: '14', age: 13));
    expect(malRatingToBr('r'), (br: '18', age: 17));
    expect(malRatingToBr('r+'), (br: '18', age: 18));
    expect(malRatingToBr('rx'), (br: '18', age: 18));
    expect(malRatingToBr('R+ - Mild Nudity')!.age, 18);
    expect(malRatingToBr(null), isNull);
    expect(malRatingToBr('desconhecido'), isNull);
  });

  test('certificationAge enxerga R+ e forma longa do MAL', () {
    MediaItem item(String cert) =>
        MediaItem(title: 'X', endpointType: 'anime', certification: cert);
    expect(item('R+').certificationAge, 18);
    expect(item('R+').looksAdult, isTrue);
    expect(item('R+ - Mild Nudity').certificationAge, 18);
    expect(item('PG-13 - Teens 13 or older').certificationAge, 13);
    expect(item('R').certificationAge, 17);
    // Teto infantil 16: PG-13 entra, R/R+/Rx não.
    expect(profileStore.active.allowsItem(item('PG-13')), isTrue);
    expect(profileStore.active.allowsItem(item('R')), isFalse);
    expect(profileStore.active.allowsItem(item('R+')), isFalse);
    expect(profileVisibleItems([item('Rx')]), isEmpty);
    expect(
      const DiscoverFilters(type: 'anime', ageRating: 14).ageMatches(
        item('PG-13'),
      ),
      isTrue,
    );
    expect(
      const DiscoverFilters(type: 'anime', ageRating: 18).ageMatches(
        item('R+'),
      ),
      isTrue,
    );
  });

  test('MAL API: rating pelo idMal com Client ID, sem ID não chama', () async {
    var calls = 0;
    final api = MalRatingApi(
      clientId: 'abc',
      client: MockClient((req) async {
        calls++;
        expect(req.url.path, '/v2/anime/5114');
        expect(req.headers['X-MAL-CLIENT-ID'], 'abc');
        return http.Response(jsonEncode({'rating': 'pg_13'}), 200);
      }),
    );
    expect(await api.ratingOf('5114'), 'pg_13');
    expect(MalRatingApi.certificationOf('pg_13'), 'PG-13');
    expect(MalRatingApi.certificationOf('r+'), 'R+');

    final semId = MalRatingApi(
      clientId: '',
      client: MockClient((req) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
    expect(await semId.ratingOf('5114'), isNull);
    expect(calls, 1, reason: 'sem Client ID nenhuma chamada sai');
  });
}
