import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/skip_segments.dart';

void main() {
  group('parse AniSkip', () {
    test('formato conhecido: op/ed/recap com interval', () {
      final segments = parseAniSkipSegments({
        'found': true,
        'results': [
          {
            'interval': {'startTime': 12.5, 'endTime': 102.0},
            'skipType': 'op',
            'episodeLength': 1420.0,
          },
          {
            'interval': {'startTime': 1300, 'endTime': 1390.25},
            'skipType': 'ed',
          },
          {
            'interval': {'startTime': 0, 'endTime': 45},
            'skipType': 'recap',
          },
        ],
      });
      expect(segments, hasLength(3));
      // Ordenado por início: recap, abertura, encerramento.
      expect(segments[0].kind, SkipSegmentKind.recap);
      expect(segments[0].start, Duration.zero);
      expect(segments[1].kind, SkipSegmentKind.intro);
      expect(segments[1].start, const Duration(milliseconds: 12500));
      expect(segments[1].end, const Duration(seconds: 102));
      expect(segments[2].kind, SkipSegmentKind.outro);
      expect(segments[2].isEnding, isTrue);
      expect(segments[2].end, const Duration(milliseconds: 1390250));
    });

    test('mixed-op/mixed-ed e item achatado', () {
      final segments = parseAniSkipSegments(
        jsonEncode({
          'found': true,
          'results': [
            {'startTime': 0, 'endTime': 90, 'skipType': 'mixed-op'},
            {'startTime': 1200, 'endTime': 1290, 'skipType': 'mixed-ed'},
          ],
        }),
      );
      expect(segments.map((s) => s.kind), [
        SkipSegmentKind.intro,
        SkipSegmentKind.outro,
      ]);
    });

    test('found false, lixo e intervalos inválidos = vazio/sem quebrar', () {
      expect(parseAniSkipSegments({'found': false, 'results': []}), isEmpty);
      expect(parseAniSkipSegments(null), isEmpty);
      expect(parseAniSkipSegments('não é json'), isEmpty);
      expect(parseAniSkipSegments({'results': 'x'}), isEmpty);
      final segments = parseAniSkipSegments({
        'found': true,
        'results': [
          // fim antes do início
          {
            'interval': {'startTime': 90, 'endTime': 10},
            'skipType': 'op',
          },
          // tipo desconhecido
          {
            'interval': {'startTime': 0, 'endTime': 90},
            'skipType': '???',
          },
          // longo demais pra ser abertura (dado errado)
          {
            'interval': {'startTime': 0, 'endTime': 99999},
            'skipType': 'ed',
          },
          'lixo',
          {
            'interval': {'startTime': 5, 'endTime': 95},
            'skipType': 'op',
          },
          // sobreposto do mesmo tipo: fica o primeiro
          {
            'interval': {'startTime': 6, 'endTime': 96},
            'skipType': 'op',
          },
        ],
      });
      expect(segments, hasLength(1));
      expect(segments.single.start, const Duration(seconds: 5));
    });
  });

  group('parse IntroDB', () {
    test('lista em segments com type/start/end em segundos', () {
      final segments = parseIntroDbSegments({
        'segments': [
          {'type': 'intro', 'start': 30, 'end': 115.5},
          {'type': 'credits', 'start': 2500, 'end': 2580},
          {'type': 'recap', 'start': 0, 'end': 40},
        ],
      });
      expect(segments.map((s) => s.kind), [
        SkipSegmentKind.recap,
        SkipSegmentKind.intro,
        SkipSegmentKind.outro,
      ]);
      expect(segments[1].end, const Duration(milliseconds: 115500));
    });

    test('lista direta, *_ms e mm:ss', () {
      final segments = parseIntroDbSegments([
        {'kind': 'opening', 'start_ms': 83000, 'end_ms': 173000},
        {'kind': 'ending', 'start': '21:40', 'end': '23:10.5'},
      ]);
      expect(segments[0].start, const Duration(seconds: 83));
      expect(segments[0].end, const Duration(seconds: 173));
      expect(segments[1].start, const Duration(minutes: 21, seconds: 40));
      expect(segments[1].end, const Duration(milliseconds: 1390500));
    });

    test('objeto por tipo', () {
      final segments = parseIntroDbSegments({
        'intro': {'start': 10, 'end': 100},
        'outro': {'start': 1400, 'end': 1490},
      });
      expect(segments, hasLength(2));
      expect(segments.first.kind, SkipSegmentKind.intro);
      expect(segments.last.kind, SkipSegmentKind.outro);
    });

    test('lixo = vazio', () {
      expect(parseIntroDbSegments(null), isEmpty);
      expect(parseIntroDbSegments(42), isEmpty);
      expect(
        parseIntroDbSegments({
          'segments': [42, 'x', {}],
        }),
        isEmpty,
      );
    });
  });

  group('URLs', () {
    test('AniSkip com os três tipos e episodeLength', () {
      final uri = aniSkipUri(
        malId: 123,
        episode: 4,
        episodeLength: const Duration(seconds: 1420),
      );
      expect(
        uri.toString(),
        'https://api.aniskip.com/v2/skip-times/123/4'
        '?types%5B%5D=op&types%5B%5D=ed&types%5B%5D=recap'
        '&episodeLength=1420',
      );
      expect(
        aniSkipUri(malId: 1, episode: 1).toString(),
        isNot(contains('episodeLength')),
      );
    });

    test('IntroDB série leva season/episode; filme não', () {
      expect(
        introDbUri(imdbId: 'tt123', season: 2, episode: 3).toString(),
        'https://api.introdb.app/segments?imdb_id=tt123&season=2&episode=3',
      );
      expect(
        introDbUri(imdbId: 'tt123').toString(),
        'https://api.introdb.app/segments?imdb_id=tt123',
      );
    });
  });

  group('cliente', () {
    test('busca, parseia e usa cache na segunda vez', () async {
      var calls = 0;
      final client = SkipSegmentsClient(
        client: MockClient((request) async {
          calls++;
          expect(request.url.host, 'api.aniskip.com');
          return http.Response(
            jsonEncode({
              'found': true,
              'results': [
                {
                  'interval': {'startTime': 0, 'endTime': 90},
                  'skipType': 'op',
                },
              ],
            }),
            200,
          );
        }),
      );
      final first = await client.aniSkip(malId: 1, episode: 1);
      final second = await client.aniSkip(malId: 1, episode: 1);
      expect(first, hasLength(1));
      expect(second, first);
      expect(calls, 1);
    });

    test('HTTP erro e exceção viram lista vazia, sem cachear falha', () async {
      var calls = 0;
      final client = SkipSegmentsClient(
        client: MockClient((request) async {
          calls++;
          if (calls == 1) return http.Response('fora do ar', 503);
          throw http.ClientException('sem rede');
        }),
      );
      expect(await client.introDb(imdbId: 'tt1'), isEmpty);
      // Falha não cacheia: tenta de novo (e falha de novo, vazio).
      expect(await client.introDb(imdbId: 'tt1'), isEmpty);
      expect(calls, 2);
    });

    test('sem ID válido nem chama a rede', () async {
      final client = SkipSegmentsClient(
        client: MockClient((_) async => throw StateError('não devia chamar')),
      );
      expect(await client.aniSkip(malId: null, episode: 1), isEmpty);
      expect(await client.aniSkip(malId: 1, episode: 0), isEmpty);
      expect(await client.introDb(imdbId: '  '), isEmpty);
      expect(await client.fetch(), isEmpty);
    });

    test('fetch: AniSkip vazio cai pro IntroDB', () async {
      final hosts = <String>[];
      final client = SkipSegmentsClient(
        client: MockClient((request) async {
          hosts.add(request.url.host);
          if (request.url.host == 'api.aniskip.com') {
            return http.Response(
              jsonEncode({'found': false, 'results': []}),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'segments': [
                {'type': 'intro', 'start': 5, 'end': 65},
              ],
            }),
            200,
          );
        }),
      );
      final segments = await client.fetch(
        malId: 9,
        episode: 2,
        imdbId: 'tt9',
        season: 1,
      );
      expect(hosts, ['api.aniskip.com', 'api.introdb.app']);
      expect(segments.single.kind, SkipSegmentKind.intro);
    });
  });

  group('merge e ativo', () {
    const chapterIntro = SkipSegment(
      kind: SkipSegmentKind.intro,
      start: Duration(seconds: 10),
      end: Duration(seconds: 100),
    );
    const baseIntro = SkipSegment(
      kind: SkipSegmentKind.intro,
      start: Duration(seconds: 12),
      end: Duration(seconds: 102),
    );
    const baseRecap = SkipSegment(
      kind: SkipSegmentKind.recap,
      start: Duration.zero,
      end: Duration(seconds: 40),
    );

    test('capítulo vence base do mesmo tipo; recap coexiste', () {
      final merged = mergeSkipSegments([chapterIntro], [baseIntro, baseRecap]);
      expect(merged, [baseRecap, chapterIntro]);
    });

    test('ativo só dentro do intervalo; sobreposto vence o mais cedo', () {
      final merged = mergeSkipSegments([chapterIntro], [baseRecap]);
      expect(activeSkipSegment(merged, const Duration(seconds: 5)), baseRecap);
      // Dentro dos dois (recap 0–40, abertura 10–100): recap.
      expect(activeSkipSegment(merged, const Duration(seconds: 20)), baseRecap);
      expect(
        activeSkipSegment(merged, const Duration(seconds: 50)),
        chapterIntro,
      );
      // Fora: antes, no fim exato e depois.
      expect(activeSkipSegment(merged, const Duration(seconds: 100)), isNull);
      expect(activeSkipSegment(merged, const Duration(minutes: 5)), isNull);
      expect(activeSkipSegment(const [], Duration.zero), isNull);
    });

    test('rótulos pt-BR do botão', () {
      expect(SkipSegmentKind.intro.skipLabel, 'Pular abertura');
      expect(SkipSegmentKind.recap.skipLabel, 'Pular recap');
      expect(SkipSegmentKind.outro.skipLabel, 'Pular encerramento');
    });
  });
}
