// Galeria na capa + elenco hierárquico (Leandro,
// 01/01/2027): capa primeira, trailer na galeria sem
// botão separado, popup grande com setas; Direção/
// Elenco/Roteiro/Produção/Fotografia/Montagem/Trilha
// com tetos, papel "como X" e Criação sem duplicar.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/media_merge.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUp(() => appSettings.alwaysShowSourceButtons = true);
  tearDown(() => appSettings.layout = LayoutMode.auto);

  group('hierarchicalCredits', () {
    test('ordem, tetos e função fora da hierarquia fora', () {
      CastMember crew(String name, String job) =>
          CastMember(name: name, job: job);
      final groups = hierarchicalCredits(
        cast: [
          for (var i = 0; i < 25; i++)
            CastMember(name: 'Ator $i', character: 'Papel $i'),
        ],
        crew: [
          crew('Dir 1', 'Director'),
          crew('Dir 2', 'Series Director'),
          crew('Dir 3', 'Director'),
          crew('Dir 4', 'Director'),
          crew('Foto', 'Director of Photography'),
          crew('Roteiro 1', 'Screenplay'),
          crew('Roteiro 2', 'Writer'),
          crew('Prod 1', 'Executive Producer'),
          crew('Prod 2', 'Producer'),
          crew('Editor', 'Editor'),
          crew('Trilha', 'Original Music Composer'),
          crew('Assistente', 'Assistant Director'),
          crew('Animação', 'Animation Director'),
          crew('Figurino', 'Costume Design'),
        ],
        creators: const [CastMember(name: 'Criadora', job: 'Criação')],
      );
      expect(groups.map((g) => g.label), [
        'Direção',
        'Elenco',
        'Roteiro',
        'Produção',
        'Fotografia',
        'Montagem',
        'Trilha sonora',
      ]);
      final byLabel = {for (final g in groups) g.label: g.members};
      // Direção teto 3: criadora não entra por cima do teto.
      expect(byLabel['Direção']!.map((c) => c.name), [
        'Dir 1',
        'Dir 2',
        'Dir 3',
      ]);
      expect(byLabel['Elenco'], hasLength(20));
      expect(byLabel['Elenco']!.first.roleLabel, 'como Papel 0');
      expect(byLabel['Fotografia']!.single.name, 'Foto');
      expect(byLabel['Roteiro'], hasLength(2));
      expect(byLabel['Produção'], hasLength(2));
      expect(byLabel['Montagem']!.single.roleLabel, 'Editor');
      expect(byLabel['Trilha sonora']!.single.name, 'Trilha');
    });

    test('criação entra na Direção quando há vaga', () {
      final groups = hierarchicalCredits(
        cast: const [],
        creators: const [CastMember(name: 'Criadora', id: 7)],
      );
      expect(groups.single.label, 'Direção');
      expect(groups.single.members.single.name, 'Criadora');
      expect(groups.single.members.single.roleLabel, 'Criação');
    });
  });

  group('detailGalleryEntries', () {
    test('capa primeira, trailer em seguida, arte repetida uma vez', () {
      final entries = detailGalleryEntries(
        coverUrl: 'https://image.tmdb.org/t/p/w342/capa.jpg',
        trailers: const [TrailerInfo(name: 'Trailer', youtubeId: 'abc')],
        fanartUrls: const ['https://x/fanart.jpg', null],
        tmdbGallery: const [
          'https://image.tmdb.org/t/p/w500/capa.jpg',
          'https://image.tmdb.org/t/p/w780/fundo.jpg',
        ],
        posterAlternatives: const ['https://x/outra-capa.jpg'],
      );
      expect(entries.map((e) => e.label), [
        'Capa',
        'Trailer',
        'Arte',
        'Arte',
        'Arte',
      ]);
      expect(entries.first.isCover, isTrue);
      expect(entries[1].isTrailer, isTrue);
      expect(
        entries.map((e) => e.url),
        isNot(contains('https://image.tmdb.org/t/p/w500/capa.jpg')),
      );
    });
  });

  group('TmdbApi.parse', () {
    test('crew da hierarquia e galeria de images', () {
      final extras = TmdbApi.parse({
        'credits': {
          'cast': [
            {'id': 1, 'name': 'Atriz', 'character': 'Heroína'},
          ],
          'crew': [
            {'id': 2, 'name': 'Diretora', 'job': 'Director'},
            {'id': 3, 'name': 'Roteirista', 'job': 'Screenplay'},
            {'id': 4, 'name': 'Figurinista', 'job': 'Costume Design'},
          ],
        },
        'created_by': [
          {'id': 5, 'name': 'Criadora'},
        ],
        'images': {
          'backdrops': [
            {'file_path': '/fraca.jpg', 'vote_average': 5, 'vote_count': 2},
            {'file_path': '/forte.jpg', 'vote_average': 9, 'vote_count': 3},
          ],
          'posters': [
            {'file_path': '/capa.jpg', 'vote_average': 8, 'vote_count': 1},
          ],
        },
      }, kind: 'tv');
      expect(extras.cast.single.roleLabel, 'como Heroína');
      expect(extras.crew.map((c) => c.name), ['Diretora', 'Roteirista']);
      expect(extras.galleryUrls, [
        'https://image.tmdb.org/t/p/w780/forte.jpg',
        'https://image.tmdb.org/t/p/w780/fraca.jpg',
        'https://image.tmdb.org/t/p/w500/capa.jpg',
      ]);
    });
  });

  testWidgets('galeria sob a capa, popup com setas e trailer dentro', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.phone;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const item = MediaItem(
      title: 'Filme da Galeria',
      year: 2026,
      endpointType: 'movies',
      simklId: 9,
      overview: 'Sinopse.',
      externalPosterUrl: 'https://x/capa.jpg',
      externalFanartUrl: 'https://x/fundo.jpg',
      trailers: [TrailerInfo(name: 'Trailer oficial', youtubeId: 'abc')],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DetailPage(
          item: item,
          initialExtras: TmdbExtras(
            cast: [CastMember(name: 'Atriz Um', character: 'Heroína', id: 1)],
            crew: [CastMember(name: 'Diretora Um', job: 'Director', id: 2)],
            creators: ['Criadora Um'],
            creatorRefs: [TmdbRef(id: 3, name: 'Criadora Um')],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Mini-carrossel embaixo da capa, capa primeira e
    // trailer junto; nenhum botão de trailer na fileira.
    final poster = tester.getRect(find.byKey(const ValueKey('detail-poster')));
    final gallery = tester.getRect(
      find.byKey(const ValueKey('detail-gallery')),
    );
    expect(gallery.top, greaterThanOrEqualTo(poster.bottom));
    expect(find.byKey(const ValueKey('detail-gallery-item-0')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('detail-gallery-trailer')),
      findsOneWidget,
    );
    expect(find.text('Trailer'), findsNothing);

    // Tocar no trailer abre o popup grande nele, com
    // botão de assistir e setas pra navegar nas artes.
    await tester.tap(find.byKey(const ValueKey('detail-gallery-trailer')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('detail-gallery-dialog')), findsOneWidget);
    expect(find.text('Trailer oficial'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('detail-gallery-play-trailer')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('detail-gallery-next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Arte'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('detail-gallery-prev')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Trailer oficial'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('detail-gallery-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('detail-gallery-dialog')), findsNothing);

    // Controle/TV: no popup do trailer o botão nasce focado
    // e o OK (Enter) toca — seta só troca de arte.
    await tester.tap(find.byKey(const ValueKey('detail-gallery-trailer')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('detail-gallery-dialog')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('detail-gallery-dialog')), findsNothing);
    // Volta da tela de carregamento do trailer pro Detalhe.
    await tester.pump(const Duration(seconds: 1));

    // Créditos hierárquicos mais abaixo, sem Criação
    // duplicada embaixo (ela está na Direção).
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('detail-credits')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Elenco e equipe'), findsOneWidget);
    expect(find.text('Direção'), findsOneWidget);
    expect(find.text('Diretora Um'), findsOneWidget);
    expect(find.text('Criadora Um'), findsOneWidget);
    expect(find.text('Criação'), findsOneWidget); // só o papel no card
    await tester.scrollUntilVisible(
      find.text('como Heroína'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Elenco'), findsOneWidget);
    expect(find.text('como Heroína'), findsOneWidget);
  });
}
