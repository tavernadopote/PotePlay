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

  testWidgets('economia só em Otimização, selecionável na TV fraca', (
    tester,
  ) async {
    // TCL do Leandro: TV fraca medida, sem escolha salva.
    AppSettings.deviceIsTv = true;
    AppSettings.deviceTotalMemoryMb = 917;
    AppSettings.deviceLowRam = false;
    appSettings.economicMode = false;
    appSettings.economyChoiceSaved = false;
    appSettings.applyWeakTvEconomyDefault();
    addTearDown(() {
      AppSettings.deviceIsTv = false;
      AppSettings.deviceTotalMemoryMb = 0;
      appSettings.economicMode = false;
      appSettings.economyChoiceSaved = false;
    });
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();
    // Tela principal sem o seletor duplicado.
    expect(find.byKey(const ValueKey('settings-mode-selector')), findsNothing);
    expect(find.text('Modo do aparelho'), findsNothing);
    // Otimização mora no grupo Sistema, abaixo da dobra.
    await tester.scrollUntilVisible(
      find.text('Otimização'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Otimização').first);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-mode-selector')),
      findsOneWidget,
    );
    expect(appSettings.economyModeLabel, 'Total');
    expect(find.textContaining('Recomendado neste aparelho'), findsOneWidget);
    // Cada modo seleciona de verdade, um por vez, mesmo na
    // TV fraca — nada desabilitado.
    Future<void> tapMode(String name) async {
      final chip = find.byKey(ValueKey('economy-mode-$name'));
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(appSettings.economyModeLabel, name);
    }

    await tapMode('Normal');
    expect(appSettings.economicNetworkMode, isFalse);
    expect(appSettings.economicHardwareMode, isFalse);
    await tapMode('Rede');
    expect(appSettings.economicNetworkMode, isTrue);
    expect(appSettings.economicHardwareMode, isFalse);
    await tapMode('Hardware');
    expect(appSettings.economicNetworkMode, isFalse);
    expect(appSettings.economicHardwareMode, isTrue);
    await tapMode('Total');
    expect(appSettings.economicMode, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('busca, grupo e grade na linha das ilhas da dock', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();
    // Ilha do perfil nasce a 24 da borda nesta largura; busca,
    // título do grupo e grade começam/terminam na mesma linha.
    final search = tester.getRect(find.byType(TextField).first);
    final group = tester.getRect(find.text('CONTA E PERFIS'));
    // SliverGrid não é RenderBox: a margem mora no SliverPadding.
    final gridPadding = tester
        .widget<SliverPadding>(
          find.ancestor(
            of: find.byType(SliverGrid).first,
            matching: find.byType(SliverPadding),
          ),
        )
        .padding
        .resolve(TextDirection.ltr);
    expect(search.left, 24);
    expect(group.left, 24);
    expect(gridPadding.left, 24);
    expect(gridPadding.right, 24);
    expect(tester.takeException(), isNull);
  });
}
