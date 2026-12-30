// Correção 29/12/2026 (prints do Leandro): gêneros/países
// como dropdown desenrolando igual ao ano, busca travada no
// mesmo canto do botão fechado; painel da grade com país e
// faixa etária reais, não meia dúzia de itens.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('grade filtra país (OU) e faixa etária', () {
    const items = [
      MediaItem(
        title: 'Dorama',
        endpointType: 'tv',
        country: 'kr',
        certification: 'TV-14',
      ),
      MediaItem(
        title: 'Anime',
        endpointType: 'anime',
        country: 'jp',
        certification: 'PG-13',
      ),
      MediaItem(
        title: 'Filme',
        endpointType: 'movies',
        country: 'us',
        certification: 'R',
      ),
    ];
    final byCountry = applyTitleListFilters(
      items,
      const TitleListFilters(countries: ['kr', 'jp']),
    );
    expect(byCountry.map((i) => i.title), ['Dorama', 'Anime']);
    final byAge = applyTitleListFilters(
      items,
      const TitleListFilters(ageRating: 14),
    );
    expect(byAge.map((i) => i.title), ['Dorama', 'Anime']);
    expect(titleCountryOptions(items), ['kr', 'us', 'jp']);
  });

  testWidgets('busca do dropdown travada no canto do botão', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: poteListDropdown<String>(
              value: 'all',
              label: 'Todos',
              searchHint: 'Procurar gênero ou tag',
              options: [
                ('all', 'Todos'),
                for (var i = 0; i < 20; i++) ('g$i', 'Gênero $i'),
                ('tag:Monster Girl', 'Monster Girl'),
              ],
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    final closed = tester.getRect(find.text('Todos'));
    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    final open = tester.getRect(
      find.byKey(const ValueKey('pote-unroll-dropdown-open')),
    );
    final search = tester.getRect(
      find.byKey(const ValueKey('pote-unroll-search')),
    );
    // Mesma largura e mesmo canto esquerdo do botão fechado:
    // a busca é o topo da forma desenrolada, sem pílula
    // própria deslocada.
    expect(open.width, closeTo(752, 1));
    expect(search.left, closeTo(open.left, 1));
    expect(search.right, lessThanOrEqualTo(open.right));
    expect(closed.left, greaterThan(open.left));
    // Tag fora da lista básica acha pelo nome.
    await tester.enterText(
      find.byKey(const ValueKey('pote-unroll-search')),
      'monster',
    );
    await tester.pumpAndSettle();
    expect(find.text('Monster Girl'), findsOneWidget);
  });
}
