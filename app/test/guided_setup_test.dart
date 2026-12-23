// Configuração rápida guiada (Leandro, 23/12/2026).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('guiada: interesses, pular e permissões explicadas', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: GuidedSetupPage()),
    );
    await tester.pump();
    expect(find.text('O que você gosta de assistir?'), findsOneWidget);
    expect(find.byKey(const ValueKey('guided-interest-anime')), findsOneWidget);
    expect(find.text('Pular'), findsOneWidget);
    expect(find.textContaining('Nada é pedido agora'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('guided-finish')),
      200,
    );
    expect(find.byKey(const ValueKey('guided-finish')), findsOneWidget);
  });

  test('interesses pré-configuram carrosséis e aba Canais', () {
    applyGuidedInterests({'anime'});
    expect(appSettings.hiddenHomeRows, contains('simkl:movies'));
    expect(appSettings.hiddenHomeRows, isNot(contains('anilist:season')));
    expect(appSettings.isTabVisible(AppTab.canais), isFalse);
    applyGuidedInterests({'anime', 'series', 'filmes', 'canais', 'esporte'});
    expect(appSettings.isTabVisible(AppTab.canais), isTrue);
  });
}
