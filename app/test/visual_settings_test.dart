// Configurações reorganizadas: grupos com descrição do que tem
// dentro + estado atual, seções com cabeçalho visual (ícone+rótulo).
// Prints olhados em 1920/1280/400 + busca interna achando config
// escondida ("legenda" -> Player e fontes).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';

Future<void> _loadFont() async {
  final bytes = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
      .readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  await loader.load();
}

Future<void> _pump(WidgetTester tester, double w, double h, String key) async {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appSettings.theme(Brightness.dark),
      home: RepaintBoundary(key: ValueKey(key), child: const SettingsPage()),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFont);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('configurações 1920: grupos, descrições e estado', (
    tester,
  ) async {
    await _pump(tester, 1920, 1080, 'shot-config-1920');
    // Grupos visíveis na lista.
    expect(find.text('CONTA E PERFIS'), findsOneWidget);
    expect(find.text('APARÊNCIA'), findsOneWidget);
    // Grade de pastas nova: cartão tem nome+resumo, a
    // descrição mora no cabeçalho da subpágina — não vaza
    // pra grade (ex.: 'pular abertura' do Player).
    expect(find.text('Perfis'), findsOneWidget);
    expect(find.textContaining('pular abertura'), findsNothing);
    await expectLater(
      find.byKey(const ValueKey('shot-config-1920')),
      matchesGoldenFile('goldens/configuracoes-1920.png'),
    );
  });

  testWidgets('configurações 1280: subpágina Player com seções', (
    tester,
  ) async {
    await _pump(tester, 1280, 900, 'shot-config-1280');
    await tester.tap(find.text('Player e fontes').first);
    await tester.pumpAndSettle();
    expect(find.text('Fontes'), findsWidgets);
    expect(find.textContaining('De onde o vídeo vem'), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('shot-config-1280')),
      matchesGoldenFile('goldens/configuracoes-1280.png'),
    );
    // Rolando: seção Legendas e idiomas com cabeçalho visual.
    await tester.scrollUntilVisible(
      find.text('Legendas'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Localização'), findsWidgets);
  });

  testWidgets('configurações 400: lista e subpágina no celular', (
    tester,
  ) async {
    await _pump(tester, 400, 800, 'shot-config-400');
    expect(find.text('CONTA E PERFIS'), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('shot-config-400')),
      matchesGoldenFile('goldens/configuracoes-400.png'),
    );
    await tester.tap(find.text('Contas').first);
    await tester.pumpAndSettle();
    expect(find.text('Conta Simkl'), findsOneWidget);
    expect(find.text('Conta TMDB'), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('shot-config-400')),
      matchesGoldenFile('goldens/configuracoes-400-contas.png'),
    );
  });

  testWidgets('tela inicial: Continuar e Minha Lista fixas', (tester) async {
    await _pump(tester, 1280, 1000, 'shot-config-home');
    await tester.tap(find.text('Tela inicial').first);
    await tester.pumpAndSettle();
    expect(find.text('1. Continuar assistindo'), findsOneWidget);
    expect(find.text('2. Minha Lista'), findsOneWidget);
    expect(find.textContaining('Fixado no topo'), findsNWidgets(2));
    expect(find.text('Cabeçalho lateral dos carrosséis'), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('shot-config-home')),
      matchesGoldenFile('goldens/configuracoes-tela-inicial-1280.png'),
    );
  });

  testWidgets('busca interna acha config escondida', (tester) async {
    await _pump(tester, 1280, 900, 'shot-config-busca');
    await tester.enterText(find.byType(TextField).first, 'legenda');
    await tester.pumpAndSettle();
    expect(find.text('Player e fontes'), findsOneWidget);
    expect(find.text('REPRODUÇÃO'), findsOneWidget);
    // Grade de pastas sem painel à direita: o que não casa
    // com a busca some de verdade.
    expect(find.text('Perfis'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'cache');
    await tester.pumpAndSettle();
    expect(find.text('Armazenamento'), findsOneWidget);
    expect(find.text('SISTEMA'), findsOneWidget);
    // Avançado desligado (padrão): termo só da subcategoria
    // Avançado não aparece nem pela busca — não expor o
    // que está escondido de propósito (23/12/2026).
    appSettings.advancedSettingsEnabled = false;
    await tester.enterText(find.byType(TextField).first, 'media3');
    await tester.pumpAndSettle();
    expect(find.text('Player e fontes'), findsNothing);
    expect(find.text('Nada encontrado por aqui.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'xyzzy');
    await tester.pumpAndSettle();
    expect(find.text('Nada encontrado por aqui.'), findsOneWidget);
  });
}
