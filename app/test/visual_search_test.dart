// Verificação visual da Busca com modos TMDB (0.0.35): chips de
// modo só com chave + busca ampliada; sem chave, busca Simkl normal.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';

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
    testWidgets('visual busca TMDB ${w.toInt()}', (tester) async {
      tmdbKeyNotifier.value = 'chave-de-teste';
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const RepaintBoundary(
            key: ValueKey('shot'),
            child: SearchPage(),
          ),
        ),
      );
      await tester.pump();
      // Modos TMDB visíveis e dentro da tela.
      for (final label in [
        'Títulos',
        'Pessoas',
        'Estúdios',
        'Coleções',
        'Palavras-chave',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Todos'), findsOneWidget); // tipos do Simkl
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/busca-tmdb-${w.toInt()}.png'),
      );
    });
  }

  testWidgets('sem chave: só busca Simkl, sem modos TMDB', (tester) async {
    tmdbKeyNotifier.value = '';
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const SearchPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Pessoas'), findsNothing);
    expect(find.text('Todos'), findsOneWidget);
    expect(find.textContaining('catálogo do Simkl'), findsOneWidget);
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
        home: const SearchPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Pessoas'), findsNothing);
    expect(find.text('Todos'), findsOneWidget);
  });
}
