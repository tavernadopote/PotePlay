// 0.0.33: geometria padrão Bem redondo, layout TV e Home que
// não derruba tudo quando um arquivo do CDN falha.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(SimklApi.clearCachesForTest);

  test('geometria de fábrica é Bem redondo, sem clicar', () async {
    SharedPreferences.setMockInitialValues({});
    final s = AppSettings();
    expect(s.geometry, GeometryPreset.redondo);
    await s.load();
    expect(s.geometry, GeometryPreset.redondo);
    // Escolha salva continua respeitada.
    SharedPreferences.setMockInitialValues({'geometry': 'quadrado'});
    await s.load();
    expect(s.geometry, GeometryPreset.quadrado);
  });

  test('layout TV persiste', () async {
    SharedPreferences.setMockInitialValues({'layout_mode': 'tv'});
    final s = AppSettings();
    await s.load();
    expect(s.layout, LayoutMode.tv);
  });

  test('home: calendário falhando não derruba o em alta', () async {
    SharedPreferences.setMockInitialValues({});
    final client = MockClient((req) async {
      if (req.url.path.contains('calendar')) {
        return http.Response('erro', 500);
      }
      return http.Response(
        jsonEncode({
          'anime': [
            {'title': 'Anime Teste', 'ids': {'simkl_id': 1}},
          ],
          'movies': [],
          'tv': [],
        }),
        200,
      );
    });
    final api = SimklApi('teste', client: client);
    final home = await api.home(force: true);
    expect(home.trendingAnime.single.title, 'Anime Teste');
    expect(home.calendarAnime, isEmpty);
  });

  test('home: os dois falhando sem cache dá erro', () async {
    SharedPreferences.setMockInitialValues({});
    final client = MockClient((_) async => http.Response('erro', 500));
    final api = SimklApi('teste', client: client);
    expect(() => api.home(force: true), throwsA(isA<SimklException>()));
  });

  testWidgets('tema claro: descobrir e cards legíveis (print)',
      (tester) async {
    final bytes =
        File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
            .readAsBytesSync();
    final loader = FontLoader('Roboto')
      ..addFont(
          Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    await loader.load();
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.light),
        home: const RepaintBoundary(
          key: ValueKey('shot-claro'),
          child: DiscoverPage(),
        ),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byKey(const ValueKey('shot-claro')),
      matchesGoldenFile('goldens/descobrir-claro.png'),
    );
  });
}
