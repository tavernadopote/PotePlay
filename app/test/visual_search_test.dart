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
import 'package:poteplay/settings/design_system.dart';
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
    // UI kit 3 camadas: sem linha fixa de dropdowns.
    expect(find.text('Qualquer ano'), findsNothing);
    await tester.tap(find.text('Mais filtros'));
    await tester.pump();
    // Gaveta 3 colunas semânticas, Tipo sem duplicar.
    for (final label in [
      'Ordenação e preferências',
      'Refinar atributos',
      'Fontes e escopo da busca',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Tipo'), findsNothing);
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

  testWidgets('filtros ativos como pílulas removíveis abaixo da busca', (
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

    // Camada 3: pílulas removíveis nomeiam cada filtro ativo.
    for (final label in [
      'Ação',
      '2024',
      'Japão',
      'Melhor nota',
      '12 anos',
      'Ocultando minha biblioteca',
      'Localizado',
    ]) {
      expect(
        find.byKey(ValueKey('active-filter-$label')),
        findsOneWidget,
        reason: label,
      );
    }
    expect(find.text('Limpar tudo'), findsOneWidget);
    expect(find.text('7'), findsOneWidget); // badge = pílulas
    final search = tester.getRect(find.byType(TextField));
    final pill = tester.getRect(
      find.byKey(const ValueKey('active-filter-Ação')),
    );
    expect(pill.top, greaterThan(search.bottom));
    // Estreito: pílulas rolam na horizontal, mesmas ativas.
    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('active-filter-Ação')),
      findsOneWidget,
    );
  });
}
