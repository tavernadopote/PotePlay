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
        // PC 3 colunas: esquerda fixa 272 (pôster 232),
        // episódios 340–380 encostados na direita.
        expect(poster.left, closeTo(24, 1), reason: 'esquerda em $w');
        expect(poster.width, 232);
        final col = tester.getRect(find.byType(DetailEpisodeColumn));
        expect(col.right, w, reason: 'coluna na margem em $w');
        expect(col.width, closeTo((w * 0.28).clamp(340.0, 380.0), 0.01));
      } else {
        expect(poster.center.dx, closeTo(w / 2, 1));
        expect(find.byType(DetailEpisodeColumn), findsNothing);
      }
      final lista = w >= 900
          ? tester.getRect(find.byKey(const ValueKey('detail-pc-action-list')))
          : tester.getRect(find.text('Adicionar'));
      // No celular o chip nasce abaixo da dobra (sliver não
      // construído): conferido depois de rolar, mais abaixo.
      final genero = w < 600 ? null : tester.getRect(find.text('Shounen'));
      if (w < 600) {
        // Celular em pé: Continuar em destaque e secundários
        // na linha de baixo; status à direita dela.
        expect(lista.left, greaterThan(w / 2));
        expect(lista.top, greaterThan(poster.bottom));
      } else {
        // PC: ações sob o pôster na esquerda fixa;
        // gêneros/tags na central depois da sinopse, que
        // agora mora logo abaixo de título/meta (sem
        // caixa), podendo nascer acima das ações.
        expect(lista.left, lessThan(poster.right));
        expect(lista.top, greaterThan(poster.bottom));
        expect(
          genero!.top,
          greaterThan(
            tester.getRect(find.byKey(const ValueKey('detail-synopsis-pc'))).top,
          ),
        );
      }
      // Celular: botão dividido com seta. PC: status em
      // ícone com legenda, sem seta.
      expect(
        find.byIcon(Icons.arrow_drop_down),
        w >= 900 ? findsNothing : findsOneWidget,
      );
      expect(find.text('Episódios:'), findsNothing); // popup de rastreio
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/detalhe-${w.toInt()}.png'),
      );
      // Segunda foto rolada: notas/comunidade/informações.
      // PC rola só a central; esquerda/episódios parados.
      final scrollFinder = w >= 900
          ? find.byKey(const ValueKey('detail-pc-center-scroll'))
          : find.byType(CustomScrollView).first;
      final posterBefore = poster.top;
      await tester.drag(scrollFinder, Offset(0, w >= 900 ? -900 : -500));
      await tester.pump();
      if (w >= 900) {
        expect(
          tester.getRect(find.byKey(const ValueKey('detail-poster'))).top,
          posterBefore,
          reason: 'esquerda fixa em $w',
        );
      } else {
        expect(find.text('Shounen'), findsOneWidget);
        await tester.drag(scrollFinder, const Offset(0, -400));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/detalhe-${w.toInt()}-baixo.png'),
      );
      // Seta abre as opções de escolha única, com Não adicionado.
      await tester.drag(scrollFinder, const Offset(0, 900));
      await tester.pump();
      await tester.tap(
        w >= 900
            ? find.byKey(const ValueKey('detail-pc-action-list'))
            : find.byIcon(Icons.arrow_drop_down),
      );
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
