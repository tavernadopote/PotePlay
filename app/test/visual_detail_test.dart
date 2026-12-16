// Verificação visual do Detalhe (skill professional_app_ui):
// prints em 1920/1280/400 + geometria sem vazio lateral.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';

Future<void> _loadFont() async {
  for (final (family, path) in [
    ('Roboto', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'),
  ]) {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    await loader.load();
  }
  final bold = File(
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
  ).readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bold).buffer)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const item = MediaItem(
    title: 'Black Clover 2nd Season',
    year: 2026,
    endpointType: 'anime',
    rating: 8.8,
    epCount: 12,
    network: 'TV Tokyo',
    genres: ['Action', 'Fantasy', 'Shounen'],
    overview:
        'Num mundo onde magia é tudo, Asta e Yuno são abandonados em uma '
        'igreja no mesmo dia. Enquanto Yuno possui poderes mágicos '
        'excepcionais, Asta é a única pessoa do mundo desprovida desse dom. '
        'Aos quinze anos, ambos recebem grimórios — livros mágicos que '
        'amplificam os poderes do detentor.',
  );

  for (final (w, h) in [(1920.0, 1080.0), (1280.0, 800.0), (400.0, 800.0)]) {
    testWidgets('visual detalhe ${w.toInt()}', (tester) async {
      await _loadFont();
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: RepaintBoundary(
            key: const ValueKey('shot'),
            child: const DetailPage(item: item),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final poster = tester.getRect(
        find.byKey(const ValueKey('detail-poster')),
      );
      if (w >= 900) {
        // Margem profissional de 24 dos dois lados.
        expect(poster.left, 24, reason: 'margem esquerda em $w');
        // Coluna de episódios encosta na margem direita de 24:
        // nada de vazio lateral.
        final col = tester.getRect(find.byType(DetailEpisodeColumn));
        expect(col.right, w - 24, reason: 'coluna na margem em $w');
        expect(col.width, closeTo((w * 0.28).clamp(400.0, 540.0), 0.01));
        // Pôster proporcional à largura.
        expect(poster.width, w >= 1600 ? 208 : 184);
      } else {
        expect(poster.left, 16);
        expect(find.byType(DetailEpisodeColumn), findsNothing);
      }
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/detalhe-${w.toInt()}.png'),
      );
    });
  }
}
