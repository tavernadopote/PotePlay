// Prints 0.0.58 olhados: primeira abertura sem fantasma,
// criar usuário polido (círculos, rostinhos, Simkl em
// destaque) e página de conteúdo com botão Filtros —
// 1920/1280/400.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';

Future<void> _loadFont() async {
  final bytes = File(
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
  ).readAsBytesSync();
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
    profileStore.needsFirstProfile = false;
  });

  for (final (w, h, label) in [
    (1920.0, 1080.0, '1920'),
    (1280.0, 900.0, '1280'),
    (400.0, 800.0, '400'),
  ]) {
    testWidgets('primeira abertura sem fantasma $label', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      profileStore.needsFirstProfile = true;
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: RepaintBoundary(
            key: ValueKey('shot-perfis-0058-$label'),
            child: const ProfilesPage(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Novo usuário'), findsOneWidget);
      expect(find.text('Importar de outro aparelho'), findsOneWidget);
      expect(find.text('Principal'), findsNothing);
      await expectLater(
        find.byKey(ValueKey('shot-perfis-0058-$label')),
        matchesGoldenFile('goldens/perfis-0058-$label.png'),
      );
    });

    testWidgets('criar usuário polido $label', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: ValueKey('shot-criar-0058-$label'),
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
      await tester.tap(find.byKey(const ValueKey('profile-face-base-f')));
      await tester.pumpAndSettle();
      expect(find.text('Conectar Simkl já na criação'), findsOneWidget);
      await expectLater(
        find.byKey(ValueKey('shot-criar-0058-$label')),
        matchesGoldenFile('goldens/criar-usuario-0058-$label.png'),
      );
    });

    testWidgets('página de conteúdo filtros $label', (tester) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: RepaintBoundary(
            key: ValueKey('shot-conteudo-0058-$label'),
            child: Scaffold(
              appBar: AppBar(title: const Text('Crunchyroll')),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ContentPageHeader(
                    identity: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.play_circle_outline, size: 48),
                        SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Crunchyroll',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text('Streaming · Brasil'),
                          ],
                        ),
                      ],
                    ),
                    filters: const TitleListFilters(
                      kind: TitleKindFilter.series,
                      localizedOnly: true,
                    ),
                    onChanged: (_) {},
                    counterText: '40 títulos',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Mais filtros'), findsOneWidget);
      await expectLater(
        find.byKey(ValueKey('shot-conteudo-0058-$label')),
        matchesGoldenFile('goldens/conteudo-0058-$label.png'),
      );
    });
  }
}
