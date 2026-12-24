// Verificação visual do Detalhe (skill professional_app_ui):
// prints em 1920/1280/400 + geometria sem vazio lateral.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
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
  final bold = File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')
      .readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bold).buffer)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUp(() => appSettings.alwaysShowSourceButtons = true);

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
    runtime: 24,
    certification: 'TV-14',
    country: 'JP',
    originalLanguage: 'ja',
    rank: 42,
    droprate: '1,1%',
    enTitle: 'Black Clover Season 2',
    ratings: {
      'simkl': RatingInfo(rating: 8.8, votes: 1234),
      'mal': RatingInfo(rating: 8.6, votes: 456000),
    },
    usersStats: {
      'watching': 32918,
      'plan_to_watch': 5866,
      'completed': 45186,
      'hold': 653,
      'dropped': 570,
      'total': 85193,
    },
    altTitles: [AltTitle(name: 'ブラッククローバー', type: 'original')],
    trailers: [
      TrailerInfo(
        name: 'Trailer oficial',
        youtubeId: 'abc123',
        type: 'trailer',
        size: 1080,
      ),
    ],
    relations: [
      MediaItem(
        title: 'Black Clover',
        year: 2017,
        endpointType: 'anime',
        relationType: 'prequel',
      ),
    ],
    recommendations: [
      MediaItem(
        title: 'Jujutsu Kaisen',
        year: 2020,
        endpointType: 'anime',
        usersPercent: '24%',
      ),
    ],
    similar: [
      MediaItem(title: 'Fairy Tail', year: 2009, endpointType: 'anime'),
    ],
  );

  for (final (w, h) in [(1920.0, 1080.0), (1280.0, 800.0), (400.0, 800.0)]) {
    testWidgets('visual detalhe ${w.toInt()}', (tester) async {
      appSettings.layout = w < 600 ? LayoutMode.phone : LayoutMode.auto;
      addTearDown(() => appSettings.layout = LayoutMode.auto);
      await _loadFont();
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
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
        // Redesenho 0.1.16: pôster centralizado no hero
        // (coluna de episódios à direita no PC).
        expect(poster.center.dx, lessThan(w / 2), reason: 'hero em $w');
        // Coluna de episódios encosta na margem direita de 24:
        // nada de vazio lateral.
        final col = tester.getRect(find.byType(DetailEpisodeColumn));
        expect(col.right, w - 24, reason: 'coluna na margem em $w');
        expect(col.width, closeTo((w * 0.28).clamp(400.0, 540.0), 0.01));
        // Pôster proporcional à largura.
        expect(poster.width, w >= 1600 ? 208 : 184);
      } else {
        expect(poster.center.dx, closeTo(w / 2, 1));
        expect(find.byType(DetailEpisodeColumn), findsNothing);
      }
      final lista = tester.getRect(find.text('Na minha lista'));
      final genero = tester.getRect(find.text('Shounen'));
      if (w < 600) {
        // Celular em pé: cartão largura inteira abaixo do
        // pôster/título, status largo igual à caixa.
        expect(lista.center.dx, closeTo(w / 2, 30));
        expect(lista.top, greaterThan(poster.bottom));
      } else {
        // PC redesenho: ações abaixo do pôster centralizado;
        // gêneros/tags depois da sinopse.
        expect(lista.top, greaterThan(poster.bottom));
        expect(lista.top, lessThan(genero.top));
      }
      // Botão dividido: estado à esquerda, seta à direita.
      expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
      expect(find.text('Episódios:'), findsOneWidget);
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/detalhe-${w.toInt()}.png'),
      );
      // Segunda foto rolada: notas/comunidade/informações.
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -900),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/detalhe-${w.toInt()}-baixo.png'),
      );
      // Seta abre as opções de escolha única, com Não adicionado.
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, 900),
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();
      for (final label in [
        'Não adicionado',
        'Quero assistir',
        'Assistindo',
        'Assistido',
        'Em pausa',
        'Abandonado',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
    });
  }
}
