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
      expect(find.byTooltip('Filtros'), findsOneWidget);
      expect(find.text('Filmes'), findsNothing);
      await tester.tap(find.byTooltip('Filtros'));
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
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Todos'), findsWidgets); // tipo + gênero
      // Filtros do Descobrir na mesma tela da busca.
      expect(find.text('Anime'), findsOneWidget);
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
    expect(find.text('Filmes'), findsNothing);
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
    await tester.tap(find.text('Filtros'));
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
    await tester.tap(find.text('Filtros'));
    await tester.pump();
    expect(find.text('Pessoas'), findsNothing);
    expect(find.text('Todos'), findsWidgets);
  });
}
