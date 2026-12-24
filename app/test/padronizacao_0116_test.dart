// Padronização visual 0.1.16 (capturas Leandro 23/12):
// M3 escuro AMOLED verde sálvia, bottom nav pill, calendário
// mês com indicadores no estreito.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('paleta padrão sálvia sobre fundo AMOLED do Detalhe', () {
    final verde = palettes.firstWhere((p) => p.id == 'verde');
    expect(verde.seed, const Color(0xFF7FB069));
    expect(verde.darkBg, const Color(0xFF0B0E0C));
    final theme = appSettings.theme(Brightness.dark);
    expect(theme.navigationBarTheme.indicatorColor, isNotNull);
    // Nav em vidro: tema transparente, FrostedSurface pinta.
    expect(theme.navigationBarTheme.backgroundColor, Colors.transparent);
  });

  testWidgets('calendário mês estreito usa indicadores, não microtítulo',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final item = MediaItem(
      title: 'Nine to Six',
      endpointType: 'tv',
      airDate: DateTime(now.year, now.month, now.day, 9),
      episodeLabel: 'T1 E9',
    );
    await tester.pumpWidget(MaterialApp(
      theme: appSettings.theme(Brightness.dark),
      home: CalendarPage(initialItems: [item]),
    ));
    await tester.pump();
    await tester.tap(find.text('Mês'));
    await tester.pump();
    expect(find.text('Nine...'), findsNothing);
    expect(find.textContaining('episódio'), findsWidgets);
  });
}
