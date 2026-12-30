// Painel padrão em toda página de catálogo + palavra-chave
// mesclada (Leandro, 30/12/2026): Minha Lista/provedor
// abriam modal centralizado com chips, diferente do painel
// do Descobrir; identidade nascia acima do topo da busca;
// palavra-chave abria lista separada pra abrir de novo, em
// vez de morar na lista de gêneros/tags mesclada por nome.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'grade larga: painel é gaveta sobre o catálogo, padrão Descobrir',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      TitleListFilters? got;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: TitleListFiltersBar(
                    filters: const TitleListFilters(showStatus: true),
                    onChanged: (f) => got = f,
                    genreOptions: const ['Romance', 'Comédia'],
                    countryOptions: const ['kr', 'jp'],
                    counterText: '40 de 40 títulos',
                  ),
                ),
                const Expanded(child: Text('grade atrás do painel')),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('content-page-filters')));
      await tester.pumpAndSettle();

      // Mesmo padrão do Descobrir: sem título "Filtros" de
      // modal, seções semânticas, dropdowns e rodapé
      // Limpar/Aplicar.
      expect(find.text('Filtros'), findsNothing);
      expect(find.text('Ordenação e preferências'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Gêneros (somam)'), findsOneWidget);
      expect(find.text('Países (somam)'), findsOneWidget);
      expect(find.text('Refinar atributos'), findsOneWidget);
      expect(find.text('Qualquer ano'), findsOneWidget);
      expect(find.text('Qualquer faixa'), findsOneWidget);
      expect(find.text('Qualquer nota'), findsOneWidget);
      expect(find.text('Limpar'), findsOneWidget);
      expect(find.text('Aplicar'), findsOneWidget);

      // Gaveta alinhada às margens do topo/grade, por cima
      // dela (não empurra: a grade continua no mesmo lugar).
      final panel = tester.getRect(
        find.byKey(const ValueKey('content-filters-panel')),
      );
      final search = tester.getRect(
        find.byKey(const ValueKey('content-page-search')),
      );
      expect(panel.left, closeTo(24, 1));
      expect(panel.right, closeTo(1280 - 24, 1));
      expect(panel.top, greaterThan(search.bottom));

      // Aplicar fecha e entrega o rascunho.
      await tester.tap(find.text('Assistindo'));
      await tester.pump();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();
      expect(got?.status, 'watching');
      expect(find.byKey(const ValueKey('content-filters-panel')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('identidade: topo alinhado com o topo da busca', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleListFiltersBar(
            filters: const TitleListFilters(),
            onChanged: (_) {},
            searchHint: 'Buscar no Claro tv+...',
            identity: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  key: const ValueKey('identity-logo'),
                  width: 52,
                  height: 52,
                  color: Colors.black,
                ),
                const SizedBox(width: 12),
                const Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [Text('Claro tv+'), Text('Streaming · Brasil')],
                  ),
                ),
              ],
            ),
            counterText: '40 de 40 títulos',
          ),
        ),
      ),
    );
    final logo = tester.getRect(find.byKey(const ValueKey('identity-logo')));
    final search = tester.getRect(
      find.byKey(const ValueKey('content-page-search')),
    );
    expect(logo.top, closeTo(search.top, 1));
  });

  group('palavra-chave mesclada ao tema', () {
    test('filtro guarda palavra e opt-in adulto vale por ela', () {
      const f = DiscoverFilters(keywordId: 123, keywordName: 'hentai');
      expect(f.hasKeyword, isTrue);
      expect(f.isAdultKeyword, isTrue);
      expect(f.isAdultOptIn, isTrue);
      expect(f.isDefault, isFalse);
      expect(f.copyWith(clearKeyword: true).hasKeyword, isFalse);
      expect(f, const DiscoverFilters(keywordId: 123, keywordName: 'hentai'));
    });

    test('Todos limpa gênero, tag e palavra juntos', () {
      const f = DiscoverFilters(
        genre: 'romance',
        tag: 'Hentai',
        keywordId: 123,
        keywordName: 'hentai',
      );
      final cleared = f.toggleGenre('all');
      expect(cleared.allGenres, isEmpty);
      expect(cleared.hasTag, isFalse);
      expect(cleared.hasKeyword, isFalse);
    });

    test('título da palavra ganha a marca pra o corte local', () {
      const item = MediaItem(title: 'Obra', endpointType: 'tv');
      final marked = item.withTag('hentai');
      expect(marked.tags, ['hentai']);
      expect(marked.withTag('hentai').tags, ['hentai']);
    });
  });
}
