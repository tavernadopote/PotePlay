// Verificação visual do Descobrir+Busca fundidos: campo de busca
// e filtros na mesma tela; chips de modo TMDB só com chave + busca
// ampliada; sem chave, busca Simkl normal com os filtros.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

Future<void> _loadFont() async {
  for (final path in [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
  ]) {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(_loadFont);
  tearDown(() {
    tmdbKeyNotifier.value = '';
    tmdbFeaturesNotifier.value = const TmdbFeatures();
  });

  for (final (w, h) in [(1920.0, 800.0), (1280.0, 800.0), (400.0, 800.0)]) {
    testWidgets('visual descobrir+busca TMDB ${w.toInt()}', (tester) async {
      tmdbKeyNotifier.value = 'chave-de-teste';
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const RepaintBoundary(
            key: ValueKey('shot'),
            child: DiscoverPage(),
          ),
        ),
      );
      await tester.pump();
      // Barra fixa: painel fechado até clicar em Filtros.
      expect(find.byTooltip('Mais filtros'), findsOneWidget);
      expect(find.text('Filmes'), findsWidgets);
      await tester.tap(find.byTooltip('Mais filtros'));
      await tester.pump();
      // Modos TMDB visíveis no painel flutuante.
      for (final label in [
        'Filmes',
        'Séries',
        'Anime',
        'Pessoas',
        'Estúdios',
        'Coleções',
        'Palavras-chave',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('Todos'), findsWidgets); // tipo + gênero
      // Filtros do Descobrir na mesma tela da busca.
      expect(find.text('Anime'), findsWidgets);
      expect(find.byType(TextField), findsOneWidget);
      // Sem título próprio: o cabeçalho do app identifica a
      // aba; página solta ganha só o botão de voltar na mesma
      // linha da busca.
      expect(find.text('Descobrir'), findsNothing);
      expect(find.byTooltip('Voltar'), findsOneWidget);
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/descobrir-busca-tmdb-${w.toInt()}.png'),
      );
    });
  }

  testWidgets('badge conta filtros ativos sem abrir o painel', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DiscoverPage(
          initialFilters: DiscoverFilters(genre: 'action', year: 2024),
        ),
      ),
    );
    await tester.pump();
    // Painel fechado, mas o estado aparece: badge 2 (limpar da
    // barra só no largo; no estreito o Limpar mora no painel).
    expect(find.text('Filmes'), findsWidgets);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('sem chave: só busca Simkl, sem modos TMDB', (tester) async {
    tmdbKeyNotifier.value = '';
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DiscoverPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Mais filtros'));
    await tester.pump();
    expect(find.text('Pessoas'), findsNothing);
    expect(find.text('Todos'), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.textContaining('para descobrir'), findsOneWidget);
  });

  testWidgets('busca ampliada desligada: sem modos TMDB', (tester) async {
    tmdbKeyNotifier.value = 'chave-de-teste';
    tmdbFeaturesNotifier.value = const TmdbFeatures(search: false);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DiscoverPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Mais filtros'));
    await tester.pump();
    expect(find.text('Pessoas'), findsNothing);
    expect(find.text('Todos'), findsWidgets);
  });

  testWidgets('tipos inline com Mais filtros no largo, fileira no estreito', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DiscoverPage(),
      ),
    );
    await tester.pump();
    // Proporção dos chips do painel/dock: 36 de altura,
    // busca, tipos e Mais filtros na mesma linha.
    final search = tester.getRect(find.byType(TextField));
    final button = tester.getRect(find.text('Mais filtros'));
    final type = tester.getRect(find.text('Todos').first);
    expect(search.height, 36);
    expect(type.center.dy, closeTo(search.center.dy, 1));
    expect(button.center.dy, closeTo(search.center.dy, 1));
    expect(tester.getSize(find.byType(FilledButton).first).height, 36);
    expect(tester.getSize(find.byType(ChoiceChip).first).height, 36);
    // Filtros rápidos principais na tela (Organizar/Gênero/
    // Ano/Nota), mesma linha compacta; resto no Mais filtros.
    final quick = find.byType(DropdownButton<String>);
    expect(quick, findsWidgets);
    final quickYear = tester.getRect(find.text('Qualquer ano'));
    final quickRating = tester.getRect(find.text('Qualquer nota'));
    expect(quickRating.center.dy, closeTo(quickYear.center.dy, 1));
    expect(quickYear.height, lessThanOrEqualTo(36));
    // Refinar do painel: 5 itens numa linha só no PC.
    await tester.tap(find.text('Mais filtros'));
    await tester.pump();
    final refineYear = tester.getRect(find.text('Qualquer ano').last);
    for (final label in ['Qualquer país', 'Qualquer faixa', 'Qualquer nota']) {
      final r = tester.getRect(find.text(label).last);
      expect(r.center.dy, closeTo(refineYear.center.dy, 1), reason: label);
    }
    await tester.tap(find.text('Mais filtros'));
    await tester.pump();

    // Estreito: tipos voltam pra fileira própria abaixo da
    // busca e Mais filtros vira só ícone (tooltip nomeia).
    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    final narrowSearch = tester.getRect(find.byType(TextField));
    final narrowType = tester.getRect(find.text('Todos').first);
    expect(narrowType.top, greaterThan(narrowSearch.bottom));
    expect(find.text('Mais filtros'), findsNothing);
    expect(find.byTooltip('Mais filtros'), findsOneWidget);
  });

  testWidgets('resumo só nomeia filtros ocultos, pequeno abaixo da busca', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DiscoverPage(
          initialFilters: DiscoverFilters(
            type: 'movie',
            genre: 'action',
            year: 2024,
            country: 'jp',
            sort: 'rank',
            ageRating: 12,
            hideInLibrary: true,
            localizedOnly: true,
          ),
        ),
      ),
    );
    await tester.pump();

    final summaryFinder = find.byKey(const ValueKey('hidden-filter-summary'));
    expect(summaryFinder, findsOneWidget);
    final summary = tester.widget<Text>(summaryFinder).data!;
    expect(
      summary,
      'Também: Japão · 12 anos · Ocultando minha biblioteca · Localizado',
    );
    expect(summary, isNot(contains('Todos')));
    expect(summary, isNot(contains('Filmes')));
    expect(summary, isNot(contains('Ação')));
    expect(summary, isNot(contains('2024')));
    expect(summary, isNot(contains('Melhor nota')));
    expect(summary, isNot(contains('Popularidade')));
    // Sem faixa nova no PC: mora na linha dos rápidos, abaixo
    // da busca, alinhado à direita e em fonte pequena.
    final search = tester.getRect(find.byType(TextField));
    final quickYear = tester.getRect(find.text('2024').first);
    final summaryRect = tester.getRect(summaryFinder);
    expect(summaryRect.top, greaterThan(search.bottom));
    expect(summaryRect.center.dy, closeTo(quickYear.center.dy, 1));
    expect(tester.widget<Text>(summaryFinder).style?.fontSize, 12);
    // Badge do Mais filtros conta só os quatro ocultos.
    expect(find.text('4'), findsOneWidget);
    // Sem terceira fileira de chips removíveis repetindo o
    // resumo/controles rápidos (Leandro, 26/12/2026).
    expect(find.byKey(const ValueKey('active-filter-Ação')), findsNothing);
    expect(find.byKey(const ValueKey('active-filter-2024')), findsNothing);
    expect(find.byKey(const ValueKey('active-filter-Japão')), findsNothing);

    // Estreito não tem rápidos: gênero/ano/ordenação voltam a
    // ser ocultos e entram na linha pequena abaixo dos tipos.
    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    final narrowSummary = tester.widget<Text>(summaryFinder).data!;
    expect(narrowSummary, contains('Ação'));
    expect(narrowSummary, contains('2024'));
    expect(narrowSummary, contains('Melhor nota'));
    expect(narrowSummary, contains('Japão'));
    expect(narrowSummary, isNot(contains('Filmes')));
    final narrowType = tester.getRect(find.text('Filmes').first);
    expect(tester.getRect(summaryFinder).top, greaterThan(narrowType.bottom));
  });
}
