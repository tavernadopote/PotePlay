import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/media_links.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/text_context_menu.dart';

void main() {
  group('parseMediaLink', () {
    test('TMDB filme e série, com slug e sem', () {
      expect(
        parseMediaLink('https://www.themoviedb.org/movie/693134-dune-part-two'),
        const MediaLinkTarget(
          service: 'tmdb',
          endpointType: 'movies',
          id: '693134',
        ),
      );
      expect(
        parseMediaLink('https://www.themoviedb.org/tv/95396?language=pt-BR'),
        const MediaLinkTarget(service: 'tmdb', endpointType: 'tv', id: '95396'),
      );
      expect(
        parseMediaLink('https://themoviedb.org/movie/550'),
        const MediaLinkTarget(
          service: 'tmdb',
          endpointType: 'movies',
          id: '550',
        ),
      );
    });

    test('Simkl filme, série e anime', () {
      expect(
        parseMediaLink('https://simkl.com/movies/12345/dune'),
        const MediaLinkTarget(
          service: 'simkl',
          endpointType: 'movies',
          id: '12345',
        ),
      );
      expect(
        parseMediaLink('https://simkl.com/tv/678/severance'),
        const MediaLinkTarget(service: 'simkl', endpointType: 'tv', id: '678'),
      );
      expect(
        parseMediaLink('https://simkl.com/anime/42/frieren'),
        const MediaLinkTarget(
          service: 'simkl',
          endpointType: 'anime',
          id: '42',
        ),
      );
    });

    test('AniList e MAL só anime', () {
      expect(
        parseMediaLink('https://anilist.co/anime/154587/Sousou-no-Frieren/'),
        const MediaLinkTarget(
          service: 'anilist',
          endpointType: 'anime',
          id: '154587',
        ),
      );
      expect(
        parseMediaLink('https://myanimelist.net/anime/52991/Sousou_no_Frieren'),
        const MediaLinkTarget(
          service: 'mal',
          endpointType: 'anime',
          id: '52991',
        ),
      );
      expect(parseMediaLink('https://anilist.co/manga/123/x'), isNull);
      expect(parseMediaLink('https://myanimelist.net/manga/123/x'), isNull);
    });

    test('Trakt por slug, episódio abre a série', () {
      expect(
        parseMediaLink('https://trakt.tv/movies/dune-part-two-2024'),
        const MediaLinkTarget(
          service: 'trakt',
          endpointType: 'movies',
          id: 'dune-part-two-2024',
        ),
      );
      expect(
        parseMediaLink('https://trakt.tv/shows/severance/seasons/1/episodes/1'),
        const MediaLinkTarget(
          service: 'trakt',
          endpointType: 'tv',
          id: 'severance',
        ),
      );
    });

    test('não é obra: auth, stremio, pessoa, lista, host parecido', () {
      for (final raw in [
        'poteplay://auth?code=x&state=y',
        'poteplay://transfer?x=1',
        'stremio://example.com/manifest.json',
        'https://www.themoviedb.org/person/123-alguem',
        'https://simkl.com/lists/123/minha-lista',
        'https://anilist.co/user/alguem',
        'https://trakt.tv/users/alguem/lists/x',
        'https://themoviedb.org.evil.com/movie/550',
        'https://www.themoviedb.org/movie/sem-numero',
        'https://anilist.co/anime/0/x',
        'não é url',
        '',
      ]) {
        expect(parseMediaLink(raw), isNull, reason: raw);
      }
    });
  });

  group('mediaShareOptionsOf', () {
    test('anime com Simkl+TMDB+AniList+MAL: 4 opções, AniList na frente', () {
      final options = mediaShareOptionsOf(
        const MediaItem(
          title: 'Frieren',
          simklId: 42,
          endpointType: 'anime',
          ids: {'tmdb': '209867', 'anilist': '154587', 'mal': '52991'},
        ),
      );
      expect(options.map((o) => o.service), [
        'anilist',
        'tmdb',
        'simkl',
        'mal',
      ]);
      expect(options.map((o) => o.url), [
        'https://anilist.co/anime/154587',
        'https://www.themoviedb.org/tv/209867',
        'https://simkl.com/anime/42',
        'https://myanimelist.net/anime/52991',
      ]);
    });

    test('filme só TMDB+Simkl; serviço sem ID não aparece', () {
      final options = mediaShareOptionsOf(
        const MediaItem(
          title: 'Duna',
          simklId: 7,
          endpointType: 'movies',
          ids: {'tmdb': '693134'},
        ),
      );
      expect(options.map((o) => o.service), ['tmdb', 'simkl']);
      expect(options.first.url, 'https://www.themoviedb.org/movie/693134');
    });

    test('sem ID nenhum: nenhuma opção inventada', () {
      expect(
        mediaShareOptionsOf(const MediaItem(title: 'X', endpointType: 'tv')),
        isEmpty,
      );
    });

    test('slug solto não vira Trakt; Trakt que alimentou a página vira', () {
      const item = MediaItem(
        title: 'Duna',
        simklId: 7,
        endpointType: 'movies',
        ids: {'slug': 'dune-2021', 'trakt': '123'},
      );
      expect(
        mediaShareOptionsOf(item).map((o) => o.service),
        isNot(contains('trakt')),
      );
      final withTrakt = mediaShareOptionsOf(
        item,
        sourceItems: const {
          'trakt': MediaItem(
            title: 'Duna',
            endpointType: 'movies',
            ids: {'slug': 'dune-2021', 'trakt': '123'},
            sources: ['trakt'],
          ),
        },
      );
      expect(
        withTrakt.where((o) => o.service == 'trakt').single.url,
        'https://trakt.tv/movies/dune-2021',
      );
    });

    test('ID não numérico não vira link', () {
      final options = mediaShareOptionsOf(
        const MediaItem(
          title: 'X',
          endpointType: 'anime',
          ids: {'anilist': 'abc', 'mal': '', 'tmdb': '-1'},
        ),
      );
      expect(options, isEmpty);
    });
  });

  testWidgets('título/sinopse selecionáveis com menu Copiar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: poteSelectableText('Sinopse de teste pra copiar')),
      ),
    );
    expect(find.byType(SelectableText), findsOneWidget);
    // Clique direito abre o menu de contexto.
    await tester.tap(
      find.byType(SelectableText),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsWidgets);
  });

  testWidgets('na TV o texto é comum, sem seleção', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: poteSelectableText('Título TV', selectable: false),
        ),
      ),
    );
    expect(find.byType(SelectableText), findsNothing);
    expect(find.text('Título TV'), findsOneWidget);
  });

  testWidgets('compartilhar no Detalhe oferece link de cada serviço', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: DetailPage(
          item: MediaItem(
            title: 'Frieren',
            year: 2023,
            simklId: 42,
            endpointType: 'anime',
            overview: 'Uma maga elfa em jornada.',
            ids: {'tmdb': '209867', 'anilist': '154587', 'mal': '52991'},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    // Título e sinopse selecionáveis na tela do Detalhe.
    expect(find.byType(SelectableText), findsWidgets);
    await tester.tap(find.byTooltip('Compartilhar').first);
    await tester.pumpAndSettle();
    expect(find.text('Copiar link do AniList'), findsOneWidget);
    expect(find.text('Copiar link do TMDB'), findsOneWidget);
    expect(find.text('Copiar link do Simkl'), findsOneWidget);
    expect(find.text('Copiar link do MyAnimeList'), findsOneWidget);
    expect(find.text('Copiar título'), findsOneWidget);
    await tester.tap(find.text('Copiar link do AniList'));
    await tester.pumpAndSettle();
    expect(copied, 'https://anilist.co/anime/154587');
  });

  test('AndroidManifest: hosts de obra sem tocar no poteplay://auth', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:host="auth"'));
    expect(manifest, contains('android:host="transfer"'));
    for (final host in [
      'www.themoviedb.org',
      'simkl.com',
      'anilist.co',
      'myanimelist.net',
      'trakt.tv',
    ]) {
      expect(manifest, contains('android:host="$host"'), reason: host);
    }
    // Sem verificação de domínio fingida: os domínios não
    // são do PotePlay.
    expect(manifest, isNot(contains('android:autoVerify')));
  });
}
