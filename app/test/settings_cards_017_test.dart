import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('cada configuração em card próprio, sem grupão', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Aparência'),
      200,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      ),
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Aparência').first),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aparência').first);
    await tester.pumpAndSettle();
    final cards = find.byWidgetPredicate(
      (w) => w.key.toString().contains('settings-config-card-'),
    );
    expect(cards.evaluate().length, greaterThan(3));
    // Tema e Geometria não dividem o mesmo card.
    final temaCard = find.ancestor(
      of: find.text('Preto AMOLED'),
      matching: cards,
    );
    expect(
      find.descendant(of: temaCard, matching: find.text('Geometria')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('modos Rede/Hardware/Total na tela principal', (tester) async {
    AppSettings.deviceIsTv = false;
    AppSettings.deviceTotalMemoryMb = 917;
    AppSettings.deviceLowRam = false;
    appSettings.economicMode = false;
    addTearDown(() {
      AppSettings.deviceTotalMemoryMb = 0;
      appSettings.economicMode = false;
    });
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-mode-selector')),
      findsOneWidget,
    );
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('Rede'), findsOneWidget);
    expect(find.text('Hardware'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(find.textContaining('menos de 1 GB pede o Total'), findsOneWidget);
    await tester.tap(find.text('Rede'));
    await tester.pumpAndSettle();
    expect(appSettings.economicNetworkMode, isTrue);
    expect(appSettings.economicHardwareMode, isFalse);
    await tester.tap(find.text('Total'));
    await tester.pumpAndSettle();
    expect(appSettings.economicMode, isTrue);
    // Categoria Otimização mora no grupo Sistema, abaixo da dobra.
    await tester.scrollUntilVisible(
      find.text('Otimização'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Otimização'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
