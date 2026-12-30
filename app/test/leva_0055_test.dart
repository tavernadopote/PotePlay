// Leva 0.0.55 (Leandro, 19/12/2026): seletor Mesclado nos
// filtros + busca de extensão mesclada, tags do Simkl, selo
// de fontes na capa, cores do sistema, favoritos de
// streaming limitados a 20 e páginas de conteúdo padronizadas.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/system_colors.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.favoriteProviders = {};
    appSettings.keyPrefix = '';
  });

  group('cores do sistema', () {
    test('parseia JSON do Noctalia', () {
      final (seed, bg) = SystemColors.parsePaletteJson({
        'mPrimary': '#a6da95',
        'mSurface': '#1e1e2e',
      });
      expect(seed, const Color(0xFFA6DA95));
      expect(bg, const Color(0xFF1E1E2E));
    });

    test('parseia JSON do pywal/wallust', () {
      final (seed, bg) = SystemColors.parsePaletteJson({
        'special': {'background': '#101010', 'foreground': '#eeeeee'},
        'colors': {'color4': '#89b4fa', 'color2': '#a6e3a1'},
      });
      expect(seed, const Color(0xFF89B4FA));
      expect(bg, const Color(0xFF101010));
    });

    test('paleta Sistema existe junto das outras', () {
      expect(palettes.any((p) => p.id == 'sistema'), isTrue);
    });
  });

  group('favoritos de streaming', () {
    test('limite é o tamanho do carrossel: 20', () {
      for (var i = 1; i <= 20; i++) {
        expect(appSettings.setFavoriteProvider(i, true), isTrue);
      }
      expect(appSettings.setFavoriteProvider(21, true), isFalse);
      expect(appSettings.favoriteProviders.length, 20);
      // Tirar um abre vaga.
      expect(appSettings.setFavoriteProvider(1, false), isTrue);
      expect(appSettings.setFavoriteProvider(21, true), isTrue);
    });
  });

  group('tags e fontes do item', () {
    test('tags do Simkl são parseadas do detalhe', () {
      final item = MediaItem.fromSimkl({
        'title': 'Anime X',
        'endpoint_type': 'anime',
        'ids': {'simkl_id': 1},
        'genres': ['Ecchi'],
        'tags': [
          'harem',
          {'name': 'school'},
        ],
      });
      expect(item.tags, ['harem', 'school']);
      expect(item.effectiveSources, ['simkl']);
    });

    test('selo: frente é quem fornece o metadado', () {
      const item = MediaItem(
        title: 'Filme',
        ids: {'tmdb': '10', 'imdb': 'tt1'},
        sources: ['tmdb', 'simkl', 'extension'],
      );
      expect(item.effectiveSources.first, 'tmdb');
      expect(item.effectiveSources.length, 3);
    });

    testWidgets('pílula de fontes aparece na capa', (tester) async {
      const item = MediaItem(
        title: 'Filme',
        year: 2024,
        ids: {'tmdb': '10'},
        sources: ['tmdb', 'extension'],
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(width: 140, child: PosterCard(item: item)),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('poster-source-pill')), findsOneWidget);
    });

    testWidgets('selo carta de baralho: prioridade na frente, resto '
        'esvanecendo ao lado', (tester) async {
      // Anime do Simkl pareado com AniList e TMDB: três
      // ícones, AniList cheio na frente, TMDB e Simkl atrás
      // cada vez mais transparentes (Leandro, 22/12/2026).
      const item = MediaItem(
        title: 'Anime',
        year: 2026,
        simklId: 3,
        endpointType: 'anime',
        ids: {'anilist': '5', 'tmdb': '9'},
        sources: ['simkl'],
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SourcePill(item: item)),
        ),
      );
      double opacityOf(String source) => tester
          .widget<Opacity>(find.byKey(ValueKey('poster-source-icon-$source')))
          .opacity;
      expect(opacityOf('anilist'), 1.0);
      expect(opacityOf('tmdb'), lessThan(1.0));
      expect(opacityOf('simkl'), lessThanOrEqualTo(opacityOf('tmdb')));
      // Frente é a da esquerda; as outras seguem ao lado.
      final front = tester.getTopLeft(
        find.byKey(const ValueKey('poster-source-icon-anilist')),
      );
      final back = tester.getTopLeft(
        find.byKey(const ValueKey('poster-source-icon-simkl')),
      );
      expect(back.dx, greaterThan(front.dx));
    });
  });

  group('páginas de conteúdo padronizadas', () {
    final items = [
      const MediaItem(title: 'Antigo', year: 1995, rating: 9.0),
      const MediaItem(title: 'Novo', year: 2024, rating: 6.0),
      const MediaItem(
        title: 'Série Nova',
        year: 2025,
        rating: 8.5,
        endpointType: 'tv',
      ),
    ];

    test('busca dentro da página', () {
      final out = applyTitleListFilters(
        items,
        const TitleListFilters(query: 'série'),
      );
      expect(out.map((e) => e.title), ['Série Nova']);
    });

    test('filtro preciso de ano e nota', () {
      final out = applyTitleListFilters(
        items,
        const TitleListFilters(minYear: 2020, minRating: 8),
      );
      expect(out.map((e) => e.title), ['Série Nova']);
    });

    testWidgets('barra no padrão Descobrir: busca, tipos e Mais filtros', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TitleListFiltersBar(
              filters: const TitleListFilters(),
              onChanged: (_) {},
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('content-page-search')), findsOneWidget);
      // 0.0.58: um botão Filtros; os chips moram no pop-up.
      expect(find.text('Mais filtros'), findsOneWidget);
      expect(find.text('Todos'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('content-page-filters')));
      await tester.pumpAndSettle();
      expect(find.text('Todos'), findsWidgets);
      // Painel padrão Descobrir: ordenação é dropdown.
      expect(find.text('Ordenação e preferências'), findsOneWidget);
      expect(find.text('Populares'), findsOneWidget);
      expect(find.text('Localizado'), findsOneWidget);
      expect(find.text('Aplicar'), findsOneWidget);
    });
  });

  group('grade de serviços', () {
    testWidgets('contadores à direita com X de 20 favoritos', (tester) async {
      appSettings.favoriteProviders = {1, 2, 3};
      await tester.pumpWidget(
        const MaterialApp(
          home: StreamingGridPage(
            providers: [
              WatchProviderInfo(
                name: 'Netflix',
                kind: 'flatrate',
                providerId: 1,
              ),
            ],
          ),
        ),
      );
      expect(find.byKey(const ValueKey('streaming-counters')), findsOneWidget);
      expect(find.textContaining('3 de 20 favoritos'), findsOneWidget);
      expect(find.textContaining('1 serviços'), findsOneWidget);
    });
  });
}
