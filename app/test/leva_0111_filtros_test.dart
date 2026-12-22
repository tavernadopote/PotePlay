// Filtros quebrados (22/12/2026): Hentai contava 103 de 5000
// com grade vazia (PosterGrid filtrava adulto de novo, sem o
// opt-in da página) e Todos + 18 anos vinha vazio (lista sem
// classificação + corte local). Correção 0.1.11.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/privacy.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalBase.clearForTest();
    // Estes testes lembram título adulto de propósito.
    PrivacyGuard.neverRegisterAdult = false;
    profileStore.profiles = const [
      Profile(id: 'adulto', name: 'Adulto', hideAdult: true),
    ];
    profileStore.activeId = 'adulto';
  });
  tearDown(LocalBase.clearForTest);

  testWidgets('grade respeita opt-in adulto da página', (tester) async {
    final items = [
      MediaItem(
        title: 'Adulto Um',
        endpointType: 'anime',
        year: 2024,
        genres: const ['Hentai'],
        certification: 'Rx',
      ),
    ];
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Sem opt-in: ocultar-adulto esconde (comportamento seguro).
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PosterGrid(items: items)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Adulto Um'), findsNothing);
    // Com opt-in da página: aparece (era a grade vazia do print).
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosterGrid(items: items, explicitAdultOptIn: true),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Adulto Um'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('faixa completa classificação conhecida da base local', () async {
    final known = MediaItem(
      title: 'Conhecido',
      endpointType: 'movies',
      year: 2020,
      certification: '18',
      ids: const {'tmdb': '42'},
    );
    await localBase.remember([known]);
    final thin = MediaItem(
      title: 'Conhecido',
      endpointType: 'movies',
      year: 2020,
      ids: const {'tmdb': '42'},
    );
    expect(thin.certification, isNull);
    final completed = withKnownCertification(thin);
    expect(completed.certification, '18');
    expect(const DiscoverFilters(ageRating: 18).ageMatches(completed), isTrue);
    expect(const DiscoverFilters(ageRating: 18).ageMatches(thin), isFalse);
  });

  test('AniList Hentai manda isAdult; tema comum não', () {
    final hentai = AniListApi.variablesFor(
      'Hentai',
      page: 1,
      sort: 'popular-this-month',
    );
    expect(hentai['genres'], ['Hentai']);
    expect(hentai['isAdult'], isTrue);
    final tema = AniListApi.variablesFor(
      'School',
      page: 1,
      sort: 'popular-this-month',
    );
    expect(tema.containsKey('isAdult'), isFalse);
  });

  test('TMDB carimba certificação da consulta por faixa', () {
    const title = TmdbTitle(tmdbId: 7, mediaType: 'movie', title: 'Filme');
    final stamped = title.withCertification('18');
    expect(stamped.certification, '18');
    expect(mediaItemOfTmdbTitle(stamped).certification, '18');
    expect(
      const DiscoverFilters(ageRating: 18)
          .ageMatches(mediaItemOfTmdbTitle(stamped)),
      isTrue,
    );
  });
}
