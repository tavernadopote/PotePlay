// Selo de idade nos cards (Leandro, 31/12/2026): na frente
// do degradê do card compacto (cor cheia, não lavada), sem
// depender de abrir o Detalhe (classificação guardada com o
// item/cache e enriquecida atrás da grade) e com
// configuração mostrar/esconder valendo pros cards — o
// Detalhe mostra sempre.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalBase.clearForTest();
    TmdbApi.clearCertificationCacheForTest();
    appSettings.contentViewMode = ContentViewMode.compacta;
    appSettings.layout = LayoutMode.phone;
    appSettings.showAgeRatingBadge = true;
    appSettings.ageRatingCountryPref = 'BR';
    appSettings.economicNetworkMode = false;
  });
  tearDown(() {
    appSettings.contentViewMode = ContentViewMode.confortavel;
    appSettings.layout = LayoutMode.auto;
    appSettings.showAgeRatingBadge = true;
    appSettings.ageRatingCountryPref = 'device';
    LocalBase.clearForTest();
  });

  group('TMDB: classificação sem abrir o Detalhe', () {
    test('filme prefere o país pedido (release_dates)', () {
      final cert = TmdbApi.parseCertification(
        {
          'release_dates': {
            'results': [
              {
                'iso_3166_1': 'US',
                'release_dates': [
                  {'certification': 'PG-13'},
                ],
              },
              {
                'iso_3166_1': 'BR',
                'release_dates': [
                  {'certification': ''},
                  {'certification': '14'},
                ],
              },
            ],
          },
        },
        kind: 'movie',
        country: 'BR',
      );
      expect(cert, '14');
    });

    test('série cai pro US e NR não entra (content_ratings)', () {
      final cert = TmdbApi.parseCertification(
        {
          'content_ratings': {
            'results': [
              {'iso_3166_1': 'BR', 'rating': 'NR'},
              {'iso_3166_1': 'US', 'rating': 'TV-MA'},
            ],
          },
        },
        kind: 'tv',
        country: 'BR',
      );
      expect(cert, 'TV-MA');
      expect(
        TmdbApi.parseCertification({
          'content_ratings': {
            'results': [
              {'iso_3166_1': 'BR', 'rating': 'NR'},
            ],
          },
        }, kind: 'tv'),
        isNull,
      );
    });

    test('consulta leve cacheia: grade não repete chamada', () async {
      var calls = 0;
      final api = TmdbApi(
        'chave',
        client: MockClient((req) async {
          calls++;
          expect(req.url.path, '/3/movie/42');
          expect(
            req.url.queryParameters['append_to_response'],
            'release_dates',
          );
          return http.Response(
            jsonEncode({
              'release_dates': {
                'results': [
                  {
                    'iso_3166_1': 'BR',
                    'release_dates': [
                      {'certification': '12'},
                    ],
                  },
                ],
              },
            }),
            200,
          );
        }),
      );
      expect(await api.certification('movies', '42'), '12');
      expect(await api.certification('movies', '42'), '12');
      expect(calls, 1);
    });
  });

  group('enriquecer atrás da grade', () {
    TmdbApi fakeTmdb(void Function() onCall) => TmdbApi(
      'chave',
      client: MockClient((req) async {
        onCall();
        return http.Response(
          jsonEncode({
            'release_dates': {
              'results': [
                {
                  'iso_3166_1': 'BR',
                  'release_dates': [
                    {'certification': '14'},
                  ],
                },
              ],
            },
          }),
          200,
        );
      }),
    );

    test('carimba no item da grade e guarda no cache', () async {
      const item = MediaItem(
        title: 'Filme Sem Faixa',
        endpointType: 'movies',
        simklId: 9,
        ids: {'tmdb': '42'},
      );
      final out = await enrichAgeRatings([item], tmdbOverride: fakeTmdb(() {}));
      expect(out.single.certification, '14');
      expect(ageRatingSealOf(out.single)!.label, '14');
      // Cache: item novo sem classificação já nasce com selo.
      await Future<void>.delayed(Duration.zero);
      expect(localBase.certificationFor(item), '14');
      expect(withKnownCertification(item).certification, '14');
    });

    test('selo desligado nos cards não gasta rede', () async {
      appSettings.showAgeRatingBadge = false;
      var calls = 0;
      const item = MediaItem(
        title: 'Filme Sem Faixa',
        endpointType: 'movies',
        ids: {'tmdb': '42'},
      );
      final out = await enrichAgeRatings([
        item,
      ], tmdbOverride: fakeTmdb(() => calls++));
      expect(out.single.certification, isNull);
      expect(calls, 0);
    });

    test('anime casa classificação conhecida pelo MAL', () async {
      await localBase.remember([
        const MediaItem(
          title: 'Anime Conhecido',
          endpointType: 'anime',
          simklId: 5,
          certification: 'PG-13',
          ids: {'mal': '777'},
        ),
      ]);
      const card = MediaItem(
        title: 'Anime Conhecido (AniList)',
        endpointType: 'anime',
        ids: {'mal': '777', 'anilist': '88'},
      );
      expect(localBase.certificationFor(card), 'PG-13');
      expect(ageRatingSealOf(card)!.label, '14');
    });
  });

  group('card: selo na frente do degradê, toggle de verdade', () {
    const item = MediaItem(
      title: 'Filme Com Faixa',
      endpointType: 'movies',
      simklId: 7,
      year: 2024,
      certification: '14',
    );

    Future<void> pumpCard(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: PosterCard(item: item, adaptiveWidth: 150),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('compacto: selo depois do degradê na pilha (cor cheia)', (
      tester,
    ) async {
      await pumpCard(tester);
      expect(find.byType(AgeRatingBadge), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      final stack = tester.widget<Stack>(
        find
            .descendant(
              of: find.byKey(const ValueKey('poster-clip')),
              matching: find.byType(Stack),
            )
            .first,
      );
      int gradientAt = -1;
      int sealAt = -1;
      for (var i = 0; i < stack.children.length; i++) {
        final child = stack.children[i];
        if (child is Positioned && child.child is Container) {
          final decoration =
              (child.child as Container).decoration as BoxDecoration?;
          if (decoration?.gradient != null) gradientAt = i;
        }
        if (child is Positioned && child.child is AgeRatingBadge) {
          sealAt = i;
        }
      }
      expect(gradientAt, greaterThanOrEqualTo(0));
      expect(
        sealAt,
        greaterThan(gradientAt),
        reason: 'selo atrás do degradê sai lavado',
      );
      // Cor cheia da faixa 14 (ClassInd), sem véu por cima.
      final sealBox = tester.widget<Container>(
        find.byKey(const ValueKey('age-rating-seal')),
      );
      expect(
        (sealBox.decoration! as BoxDecoration).color,
        const Color(0xFFF39200),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('toggle desligado esconde no card; Detalhe mostra sempre', (
      tester,
    ) async {
      appSettings.showAgeRatingBadge = false;
      await pumpCard(tester);
      expect(find.byType(AgeRatingBadge), findsNothing);
      // O mesmo selo com alwaysShow (caminho do Detalhe)
      // continua aparecendo com o toggle desligado.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AgeRatingBadge(item: item, size: 26),
                AgeRatingBadge(item: item, size: 26, alwaysShow: true),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('age-rating-seal')), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
    });

    testWidgets('card sem faixa no item usa a conhecida no cache', (
      tester,
    ) async {
      await localBase.remember([item]);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: PosterCard(
                item: MediaItem(
                  title: 'Filme Com Faixa',
                  endpointType: 'movies',
                  simklId: 7,
                  year: 2024,
                ),
                adaptiveWidth: 150,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('14'), findsOneWidget);
      // Cancela o timer de gravação da base local.
      LocalBase.clearForTest();
    });

    testWidgets('lista detalhada também respeita o toggle', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: DetailedListTile(item: item)),
        ),
      );
      await tester.pump();
      expect(find.text('14'), findsOneWidget);
      appSettings.showAgeRatingBadge = false;
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: DetailedListTile(item: item)),
        ),
      );
      await tester.pump();
      expect(find.text('14'), findsNothing);
    });
  });
}
