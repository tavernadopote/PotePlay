// Prints 0.0.57 olhados: escolha de usuário (primeira
// abertura), criar usuário flutuante e Detalhe com
// estrelinha — 1920/1280/400.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

Future<void> _loadFont() async {
  final bytes = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
      .readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFont);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    profileStore.profiles = const [Profile(id: 'padrao', name: 'Principal')];
    profileStore.activeId = 'padrao';
  });

  for (final (w, h, label) in [
    (1920.0, 1080.0, '1920'),
    (1280.0, 900.0, '1280'),
    (400.0, 800.0, '400'),
  ]) {
    testWidgets('perfis primeira abertura $label', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: RepaintBoundary(
            key: ValueKey('shot-perfis-$label'),
            child: const ProfilesPage(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Novo usuário'), findsOneWidget);
      await expectLater(
        find.byKey(ValueKey('shot-perfis-$label')),
        matchesGoldenFile('goldens/perfis-0057-$label.png'),
      );
    });

    testWidgets('criar usuário flutuante $label', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: ValueKey('shot-criar-$label'),
          child: MaterialApp(
            theme: appSettings.theme(Brightness.dark),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => showCreateProfileDialog(context),
                    child: const Text('abrir'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Conectar Simkl já na criação'), findsOneWidget);
      await expectLater(
        find.byKey(ValueKey('shot-criar-$label')),
        matchesGoldenFile('goldens/criar-usuario-0057-$label.png'),
      );
    });
  }

  testWidgets('detalhe estrelinha 1280', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: RepaintBoundary(
          key: const ValueKey('shot-detalhe-0057'),
          child: DetailPage(
            item: MediaItem(
              title: 'Filme de teste',
              year: 2024,
              endpointType: 'movies',
              simklId: 1,
              overview: 'Sinopse de teste.',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('detail-pc-action-list')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('detail-rating-star')), findsOneWidget);
    await expectLater(
      find.byKey(const ValueKey('shot-detalhe-0057')),
      matchesGoldenFile('goldens/detalhe-0057-1280.png'),
    );
    await tester.pump(const Duration(seconds: 30));
  });
}
