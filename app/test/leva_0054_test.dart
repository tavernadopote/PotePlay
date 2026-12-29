// Leva 0.0.54 (Leandro, 18/12/2026 noite): Home com cache
// local (stale-while-revalidate), carregamento automático +
// modo econômico, filme Continuar e favoritar streaming com
// grade completa cheia.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

WatchProviderInfo _p(int id, String name, {String kind = 'flatrate'}) =>
    WatchProviderInfo(name: name, kind: kind, providerId: id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    appSettings.alwaysShowSourceButtons = true;
    SharedPreferences.setMockInitialValues({});
    appSettings.economicMode = false;
    appSettings.favoriteProviders = {};
    appSettings.smoothScroll = true;
    appSettings.sourceMode = SourceSearchMode.simultaneous;
    appSettings.keyPrefix = '';
  });

  group('cache local das fileiras da Home', () {
    test('item de extensão ao vivo sobrevive ao cache', () {
      const item = MediaItem(
        title: '24H - Chaves',
        endpointType: 'tv',
        externalPosterUrl: 'https://x/logo.png',
        sourceType: 'tv',
        sourceId: 'chaves-24h',
        isLive: true,
      );
      final back = decodeHomeRowItems(encodeHomeRowItems([item])).single;
      expect(back.title, '24H - Chaves');
      expect(back.sourceType, 'tv');
      expect(back.sourceId, 'chaves-24h');
      expect(back.isLive, isTrue);
      expect(back.externalPosterUrl, 'https://x/logo.png');
    });

    test('cache vencido renova pelo fundo; econômico segura mais', () {
      final now = DateTime(2026, 12, 18, 22);
      expect(homeRowCacheStale(null, now: now), isTrue);
      expect(
        homeRowCacheStale(now.subtract(const Duration(minutes: 10)), now: now),
        isFalse,
      );
      expect(
        homeRowCacheStale(now.subtract(const Duration(hours: 1)), now: now),
        isTrue,
      );
      appSettings.economicMode = true;
      expect(
        homeRowCacheStale(now.subtract(const Duration(hours: 1)), now: now),
        isFalse,
      );
    });

    test('salva e lê do armazenamento local', () async {
      await saveHomeRowCache(
        'ext:a|tv|b',
        encodeHomeRowItems(const [
          MediaItem(title: 'Canal X', isLive: true, sourceId: 'x'),
        ]),
      );
      final cache = await loadHomeRowCache('ext:a|tv|b');
      expect(cache.at, isNotNull);
      expect(decodeHomeRowItems(cache.raw).single.title, 'Canal X');
    });
  });

  group('modo econômico', () {
    test('um interruptor liga o pacote sem apagar escolhas', () {
      expect(appSettings.effectiveSmoothScroll, isTrue);
      expect(appSettings.effectiveSourceMode, SourceSearchMode.simultaneous);
      appSettings.setEconomicMode(true);
      expect(appSettings.effectiveSmoothScroll, isFalse);
      // Econômico não volta pra uma por vez: lote pequeno.
      expect(appSettings.effectiveSourceMode, SourceSearchMode.simultaneous);
      expect(appSettings.effectiveSourceSearchConcurrency, 2);
      // Escolhas individuais intactas ao desligar.
      appSettings.setEconomicMode(false);
      expect(appSettings.smoothScroll, isTrue);
      expect(appSettings.sourceMode, SourceSearchMode.simultaneous);
    });

    test('capa menor no econômico', () {
      const url = 'https://image.tmdb.org/t/p/w500/abc.jpg';
      expect(LocalPoster.optimizedUrl(url), contains('/w342/'));
      appSettings.economicMode = true;
      expect(LocalPoster.optimizedUrl(url), contains('/w185/'));
    });

    test('exportar/importar leva econômico e favoritos', () {
      appSettings.economicMode = true;
      appSettings.favoriteProviders = {8, 119};
      final json = appSettings.toTransferJson();
      expect(json['economic_mode'], isTrue);
      expect(json['favorite_providers'], ['119', '8']);
      final clean = AppSettings.sanitizeTransferSettings({
        'economic_mode': true,
        'favorite_providers': ['8', 'lixo', '119'],
      });
      expect(clean['economic_mode'], isTrue);
      expect(clean['favorite_providers'], ['8', '119']);
    });
  });

  group('favoritar streaming', () {
    test('favorito lidera o carrossel, teto 20', () {
      final providers = [for (var i = 1; i <= 30; i++) _p(i, 'Serviço $i')];
      final ordered = orderProvidersForHome(providers, {25, 3});
      expect(ordered.length, 20);
      expect(ordered.take(2).map((p) => p.providerId), [3, 25]);
    });

    test('providers sobrevivem ao cache local', () {
      final back = decodeProviders(encodeProviders([_p(8, 'Netflix')]));
      expect(back.single.name, 'Netflix');
      expect(back.single.providerId, 8);
    });

    testWidgets('grade completa vem cheia e filtra favoritos', (tester) async {
      // Largo: tipos inline, chip Favoritos visível sem rolar.
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      appSettings.favoriteProviders = {8};
      await tester.pumpWidget(
        MaterialApp(
          home: StreamingGridPage(
            providers: [
              _p(8, 'Netflix'),
              _p(119, 'Amazon Prime Video'),
              _p(337, 'Disney Plus'),
              _p(999, 'Grátis TV', kind: 'free'),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.text('Amazon Prime Video'), findsOneWidget);
      expect(find.text('Disney Plus'), findsOneWidget);
      expect(find.text('Nada por aqui ainda.'), findsNothing);
      await tester.tap(find.text('Favoritos'));
      await tester.pump();
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.text('Disney Plus'), findsNothing);
    });

    testWidgets('menu de opções favorita pelo quadradinho', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ProviderTile(provider: _p(8, 'Netflix'))),
        ),
      );
      await tester.pump();
      await tester.longPress(find.byType(ProviderTile));
      await tester.pumpAndSettle();
      expect(find.text('Favoritar'), findsOneWidget);
      await tester.tap(find.text('Favoritar'));
      await tester.pump();
      expect(appSettings.isFavoriteProvider(8), isTrue);
      expect(find.byIcon(Icons.star), findsOneWidget);
    });
  });

  group('filme continuar', () {
    test('fração estima pelo runtime do filme', () async {
      const item = MediaItem(title: 'Filme', runtime: 120);
      SharedPreferences.setMockInitialValues({
        PlaybackProgress.keyFor(item, null): 3600,
      });
      expect(await PlaybackProgress.loadFraction(item, null), 0.5);
    });

    test('relevância: pesos, semeadura única e teto', () {
      appSettings.homeRowUsage = {};
      appSettings.watchedTypeUsage = {};
      appSettings.relevanceSeeded = false;
      appSettings.seedRelevanceFromLibrary([
        ...List.filled(50, 'anime'),
        'movies',
        'movies',
      ]);
      expect(appSettings.watchedTypeUsage['anime'], 20);
      expect(appSettings.watchedTypeUsage['movies'], 2);
      // Segunda semeadura não mexe.
      appSettings.seedRelevanceFromLibrary(['tv']);
      expect(appSettings.watchedTypeUsage.containsKey('tv'), isFalse);
      // Pesos: clique 2, grade 3, assistido 5.
      appSettings.recordHomeRowUse('ext:x');
      appSettings.recordHomeRowUse(
        'ext:x',
        points: AppSettings.relevanceGridPoints,
      );
      expect(appSettings.homeRowUsage['ext:x'], 5);
      appSettings.recordWatchedType('sports');
      expect(appSettings.watchedTypeUsage['sports'], 5);
    });

    test('grade adapta o molde ao formato predominante', () {
      const sport = MediaItem(
        title: 'Jogo',
        isLive: true,
        externalFanartUrl: 'https://x/capa.jpg',
        externalPosterUrl: 'https://x/logo.png',
      );
      const channel = MediaItem(title: 'Canal', isLive: true);
      const movie = MediaItem(title: 'Filme');
      expect(
        predominantCardFormat([sport, sport, movie]),
        CardImageFormat.horizontal,
      );
      expect(
        predominantCardFormat([channel, channel, movie]),
        CardImageFormat.square,
      );
      expect(
        predominantCardFormat([movie, movie, channel]),
        CardImageFormat.poster,
      );
    });

    testWidgets('botão vira Continuar com barrinha, tamanho fixo', (
      tester,
    ) async {
      const item = MediaItem(title: 'Filme Parado', runtime: 120);
      SharedPreferences.setMockInitialValues({
        PlaybackProgress.keyFor(item, null): 3600,
      });
      await tester.pumpWidget(const MaterialApp(home: DetailPage(item: item)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Continuar'), findsOneWidget);
      expect(find.text('Assistir'), findsNothing);
      expect(find.byKey(const ValueKey('movie-progress')), findsOneWidget);
      final button = tester.getSize(
        find.ancestor(
          of: find.text('Continuar'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.width, greaterThanOrEqualTo(168));
      expect(button.height, 40);
    });
  });
}
