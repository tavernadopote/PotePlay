import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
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
    await tester.scrollUntilVisible(find.text('Aparência'), 200, scrollable: find.descendant(of: find.byType(CustomScrollView).first, matching: find.byType(Scrollable)));
    await Scrollable.ensureVisible(tester.element(find.text('Aparência').first), alignment: 0.5);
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
}
