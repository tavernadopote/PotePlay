// Visual 0.0.54: grade completa de streamings (cheia, com
// busca/filtros e estrela) em 1920/1280/400.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final providers = [
    for (var i = 0; i < 24; i++)
      WatchProviderInfo(
        name: 'Serviço ${i + 1}',
        kind: i % 5 == 4 ? 'free' : 'flatrate',
        providerId: i + 1,
      ),
  ];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.favoriteProviders = {1, 3};
  });

  for (final width in [1920.0, 1280.0, 400.0]) {
    testWidgets('grade de streamings ${width.toInt()}', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: StreamingGridPage(providers: providers),
        ),
      );
      await tester.pump();
      await expectLater(
        find.byType(StreamingGridPage),
        matchesGoldenFile('goldens/streamings-grade-${width.toInt()}.png'),
      );
    });
  }
}
