// Lista apresentável × pesquisa (Leandro, 30/12/2026):
// sem digitar, só o que existe em todas as fontes do
// escopo (interseção); pesquisando, a união de tudo que o
// app alcança. Em Todos, "Hentai" só achava a palavra-
// chave do TMDB — a tag do AniList nem entrava na procura
// fora do tipo Anime, e o resultado mudava com o tipo.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('dropdown: só-de-pesquisa some sem digitar, acha digitando', (
    tester,
  ) async {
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
              searchHint: 'Procurar gênero, tag ou palavra-chave',
              options: const [
                ('all', 'Todos'),
                ('genre:romance', 'Romance'),
                ('genre:comedy', 'Comédia'),
                ('tag:Hentai', 'Hentai'),
                ('genre:animation', 'Animação'),
              ],
              searchOnlyValues: const {'tag:Hentai', 'genre:animation'},
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    // Apresentável: o comum. Tag e gênero de um tipo só,
    // fora da lista sem digitar.
    expect(find.text('Romance'), findsOneWidget);
    expect(find.text('Hentai'), findsNothing);
    expect(find.text('Animação'), findsNothing);
    // Pesquisa: união alcança a tag.
    await tester.enterText(
      find.byKey(const ValueKey('pote-unroll-search')),
      'hentai',
    );
    await tester.pumpAndSettle();
    expect(find.text('Hentai'), findsOneWidget);
  });

  testWidgets('Descobrir em Todos: tag do AniList entra na procura', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DiscoverPage())),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Mais filtros'));
    await tester.pump(const Duration(milliseconds: 300));

    // Em Todos o rótulo já anuncia tags (sem chave TMDB no
    // teste, palavra-chave não entra).
    final label = find.text('Gêneros (somam) e tags');
    expect(label, findsOneWidget);
    final labelRect = tester.getRect(label);
    await tester.tapAt(Offset(labelRect.left + 60, labelRect.bottom + 24));
    await tester.pumpAndSettle();

    // Sem digitar: só gênero comum a filme/série/anime.
    expect(find.text('Ação'), findsOneWidget);
    expect(find.text('Hentai'), findsNothing);
    expect(find.text('Animação'), findsNothing);
    expect(find.text('Dorama coreano'), findsNothing);

    // Digitando: a união acha a tag do AniList em Todos.
    await tester.enterText(
      find.byKey(const ValueKey('pote-unroll-search')),
      'hentai',
    );
    await tester.pumpAndSettle();
    expect(find.text('Hentai'), findsOneWidget);

    // E o gênero específico de série também.
    await tester.enterText(
      find.byKey(const ValueKey('pote-unroll-search')),
      'dorama',
    );
    await tester.pumpAndSettle();
    expect(find.text('Dorama coreano'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
