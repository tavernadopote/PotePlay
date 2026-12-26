import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anime_pairing.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/mal_rating.dart';
import 'package:poteplay/simkl.dart';

void main() {
  group('capa pôster: formato inadequado desce pras outras fontes', () {
    test('horizontal conhecida perde pra alternativa pôster', () {
      final aspects = {'anilist.jpg': 1.78, 'simkl.jpg': 0.67};
      final choice = choosePosterCandidate(
        ['anilist.jpg', 'simkl.jpg'],
        (u) => aspects[u],
      );
      expect(choice.url, 'simkl.jpg');
      expect(choice.adapt, isFalse);
    });

    test('desconhecida tenta; quadrada contida não é inadequada', () {
      expect(
        choosePosterCandidate(['a.jpg', 'b.jpg'], (_) => null).url,
        'a.jpg',
      );
      final square = choosePosterCandidate(
        ['q.jpg', 'p.jpg'],
        (u) => u == 'q.jpg' ? 1.0 : 0.67,
      );
      expect(square.url, 'q.jpg');
      expect(square.adapt, isFalse);
    });

    test('todas horizontais: primeira adaptada, último recurso', () {
      final choice = choosePosterCandidate(
        ['a.jpg', 'b.jpg'],
        (_) => 1.78,
      );
      expect(choice.url, 'a.jpg');
      expect(choice.adapt, isTrue);
      expect(choosePosterCandidate(const [], (_) => null).url, isNull);
    });

    test('fusão AniList mantém capa Simkl como reserva', () {
      final simkl = MediaItem(
        title: 'Obra',
        simklId: 1,
        endpointType: 'anime',
        posterPath: 'abc/def',
        ids: const {'mal': '200'},
      );
      final anilist = MediaItem(
        title: 'Obra',
        endpointType: 'anime',
        externalPosterUrl: 'https://s4.anilist.co/cover.jpg',
        ids: const {'anilist': '100', 'mal': '200'},
      );
      final merged = preferAniListMetadata(simkl, anilist);
      expect(merged.posterUrl, 'https://s4.anilist.co/cover.jpg');
      expect(merged.posterCandidates, hasLength(2));
      expect(merged.posterCandidates.last, contains('simkl.in/posters'));
      // Cache/base local não perde a reserva.
      final round = MediaItem.fromCacheJson(merged.toCacheJson());
      expect(round.posterCandidates, merged.posterCandidates);
    });

    test('reserva MAL soma na fusão e não some', () {
      final item = MediaItem(
        title: 'Obra',
        endpointType: 'anime',
        externalPosterUrl: 'https://s4.anilist.co/cover.jpg',
      );
      final merged = item.mergedWith(
        MediaItem(
          title: 'Obra',
          posterAlternatives: const ['https://cdn.myanimelist.net/m.jpg'],
        ),
      );
      expect(
        merged.posterCandidates,
        ['https://s4.anilist.co/cover.jpg', 'https://cdn.myanimelist.net/m.jpg'],
      );
    });

    test('MAL devolve faixa e capa na mesma chamada', () async {
      final api = MalRatingApi(
        clientId: 'x',
        client: MockClient((req) async {
          expect(req.url.query, contains('main_picture'));
          return http.Response(
            jsonEncode({
              'rating': 'pg_13',
              'main_picture': {
                'medium': 'https://cdn.myanimelist.net/m.jpg',
                'large': 'https://cdn.myanimelist.net/l.jpg',
              },
            }),
            200,
          );
        }),
      );
      final mal = await api.ratingAndPosterOf('200');
      expect(mal.rating, 'pg_13');
      expect(mal.posterUrl, 'https://cdn.myanimelist.net/l.jpg');
    });
  });

  group('outdoor: melhor proporção/resolução, borrado só reserva', () {
    test('faixa AniList vale menos que fanart 16:9 menor no papel', () {
      expect(
        backdropCandidateScore('https://s4.anilist.co/banner.jpg'),
        lessThan(
          backdropCandidateScore(
            'https://wsrv.nl/?url=simkl.in/fanart/a_b_medium.webp&w=960&q=75',
          ),
        ),
      );
      expect(
        backdropCandidateScore('https://image.tmdb.org/t/p/w1280/x.jpg'),
        greaterThan(
          backdropCandidateScore('https://image.tmdb.org/t/p/w780/x.jpg'),
        ),
      );
    });

    test('fanartUrl prefere Simkl 16:9 à faixa AniList', () {
      final item = MediaItem(
        title: 'Obra',
        endpointType: 'anime',
        fanartPath: 'abc/def',
        externalFanartUrl: 'https://s4.anilist.co/banner.jpg',
      );
      expect(item.fanartUrl, contains('simkl.in/fanart'));
    });

    test('TMDB w1280 vence Simkl; mescla não rebaixa outdoor', () {
      final tmdb = MediaItem(
        title: 'Obra',
        externalFanartUrl: 'https://image.tmdb.org/t/p/w1280/x.jpg',
      );
      final anilist = MediaItem(
        title: 'Obra',
        externalFanartUrl: 'https://s4.anilist.co/banner.jpg',
      );
      expect(
        tmdb.mergedWith(anilist).externalFanartUrl,
        'https://image.tmdb.org/t/p/w1280/x.jpg',
      );
      expect(
        anilist.mergedWith(tmdb).externalFanartUrl,
        'https://image.tmdb.org/t/p/w1280/x.jpg',
      );
      final comSimkl = MediaItem(
        title: 'Obra',
        fanartPath: 'abc/def',
        externalFanartUrl: 'https://image.tmdb.org/t/p/w1280/x.jpg',
      );
      expect(comSimkl.fanartUrl, contains('w1280'));
    });
  });
}
