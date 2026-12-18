// Leva 0.0.50: títulos/localização, hierarquia de fontes,
// Localizado, Home pins, rolagem, limiar, status automático,
// retomada e progresso.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

StreamSource _src(String title, {List<ExternalSubtitle> subs = const []}) =>
    StreamSource(
      addonId: 'a',
      addonName: 'A',
      title: title,
      url: 'https://exemplo/v.mp4',
      externalSubtitles: subs,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await appSettings.loadForProfile('padrao');
    tmdbFeaturesNotifier.value = const TmdbFeatures();
  });

  group('hierarquia de fontes', () {
    test('idioma > qualidade > sinal', () {
      final r = filterAndSortSources(
        [_src('Filme 2160p english'), _src('Filme 720p dublado')],
        allowed: {...SourceQuality.values},
        hierarchy: const [
          SourceCriterion.language,
          SourceCriterion.quality,
          SourceCriterion.signal,
        ],
        languagePrimary: 'pt',
      );
      expect(r.visible.first.displayTitle, contains('dublado'));
    });
    test('qualidade primeiro inverte', () {
      final r = filterAndSortSources(
        [_src('Filme 720p dublado'), _src('Filme 2160p english')],
        allowed: {...SourceQuality.values},
        hierarchy: const [
          SourceCriterion.quality,
          SourceCriterion.language,
          SourceCriterion.signal,
        ],
        languagePrimary: 'pt',
      );
      expect(r.visible.first.displayTitle, contains('2160p'));
    });
    test('desconhecido não fica abaixo de outro idioma conhecido', () {
      expect(_src('Filme 1080p').languageScore('pt', null), 1);
      expect(_src('Filme 1080p english').languageScore('pt', null), 0);
      expect(_src('Filme 1080p dublado').languageScore('pt', 'en'), 3);
      expect(_src('Filme 1080p english').languageScore('pt', 'en'), 2);
    });
    test('legenda externa conta como idioma da fonte', () {
      final s = _src(
        'Filme 1080p',
        subs: const [ExternalSubtitle(url: 'https://e/pt.srt', lang: 'pt')],
      );
      expect(s.languageCodes, contains('pt'));
    });
    test('sanitização e migração legada', () {
      expect(sanitizeSourceHierarchy(['language', 'language', 'x']), [
        SourceCriterion.language,
        SourceCriterion.quality,
        SourceCriterion.signal,
      ]);
      expect(
        hierarchyFromLegacyPriority(SourcePriority.signal).first,
        SourceCriterion.signal,
      );
      expect(
        hierarchyFromLegacyPriority(SourcePriority.quality).first,
        SourceCriterion.quality,
      );
    });
    test('detecta códigos sem inventar', () {
      expect(detectSourceLanguageCodes('Filme [pt] 1080p'), contains('pt'));
      expect(detectSourceLanguageCodes('Filme 1080p WEB'), isEmpty);
    });
  });

  group('títulos padronizados', () {
    const movie = MediaItem(
      title: 'Original Movie',
      endpointType: 'movies',
      enTitle: 'English Movie',
      localizedTitle: 'Filme em Português',
      localizedTitleLanguage: 'pt-BR',
      altTitles: [AltTitle(name: 'Película', type: 'es')],
    );
    const anime = MediaItem(
      title: 'Romaji Title',
      endpointType: 'anime',
      enTitle: 'English Anime',
      localizedTitle: 'Anime em Português',
      localizedTitleLanguage: 'pt-BR',
      altTitles: [
        AltTitle(name: 'Romaji Title', type: 'romaji'),
        AltTitle(name: '元の題', type: 'original'),
      ],
    );
    test('filmes/séries x anime separados', () async {
      appSettings.setTitleLangMoviesSeries('pt');
      appSettings.setTitleLangAnime('romaji');
      expect(displayTitleOf(movie), 'Filme em Português');
      expect(displayTitleOf(anime), 'Romaji Title');
      appSettings.setTitleLangAnime('en');
      expect(displayTitleOf(anime), 'English Anime');
      appSettings.setTitleLangMoviesSeries('es');
      expect(displayTitleOf(movie), 'Película');
    });
    test('original e toggle TMDB desligado', () {
      appSettings.setTitleLangAnime('original');
      expect(displayTitleOf(anime), '元の題');
      tmdbFeaturesNotifier.value = const TmdbFeatures(localizedTitles: false);
      appSettings.setTitleLangMoviesSeries('pt');
      expect(displayTitleOf(movie), 'Original Movie');
    });
  });

  group('Localizado só com sinal conhecido', () {
    test('sem sinal não inventa; com sinal confirma', () {
      const item = MediaItem(title: 'X', endpointType: 'tv');
      expect(item.hasLocalizedTitleFor('pt'), isFalse);
      expect(
        item.withLocalizedSignal('pt').hasLocalizedTitleFor('pt-BR'),
        isTrue,
      );
      expect(
        const MediaItem(title: 'X', enTitle: 'Ex').hasLocalizedTitleFor('en'),
        isTrue,
      );
      expect(
        const MediaItem(
          title: 'X',
          altTitles: [AltTitle(name: 'Equis', type: 'es')],
        ).hasLocalizedTitleFor('es'),
        isTrue,
      );
    });
    test('filtro entra em igualdade/default', () {
      expect(const DiscoverFilters().localizedOnly, isFalse);
      expect(const DiscoverFilters(localizedOnly: true).isDefault, isFalse);
    });
  });

  group('Home pins e ordem', () {
    test('Continuar/Minha Lista 1º/2º e pin em qualquer posição', () {
      final rows = applyHomeRowPins(
        ['a', 'b', 'c', 'd'],
        {'simkl:history': 0, 'simkl:library': 1, 'c': 4},
      );
      expect(rows.take(2), ['simkl:history', 'simkl:library']);
      expect(rows[4], 'c');
      expect(rows.toSet().length, rows.length);
    });
    test('colisão de pin é determinística sem perder fileira', () {
      final rows = applyHomeRowPins(['a', 'b'], {'a': 2, 'b': 2});
      expect(rows.toSet(), {'simkl:history', 'simkl:library', 'a', 'b'});
    });
  });

  group('rolagem suave', () {
    test('ligada arrasta com mouse; desligada não', () {
      expect(
        const PoteScrollBehavior(smooth: true).dragDevices,
        contains(PointerDeviceKind.mouse),
      );
      expect(
        const PoteScrollBehavior(smooth: false).dragDevices,
        isNot(contains(PointerDeviceKind.mouse)),
      );
    });
  });

  group('limiar assistido', () {
    test('porcentagem padrão 90 e minutos restantes', () {
      expect(
        reachedWatchedThreshold(
          position: const Duration(minutes: 89),
          duration: const Duration(minutes: 100),
          percent: 90,
          remainingMinutes: 0,
        ),
        isFalse,
      );
      expect(
        reachedWatchedThreshold(
          position: const Duration(minutes: 90),
          duration: const Duration(minutes: 100),
          percent: 90,
          remainingMinutes: 0,
        ),
        isTrue,
      );
      expect(
        reachedWatchedThreshold(
          position: const Duration(minutes: 80),
          duration: const Duration(minutes: 100),
          percent: 95,
          remainingMinutes: 20,
        ),
        isTrue,
      );
    });
  });

  group('status automático Assistindo', () {
    test('só Quero assistir/Não adicionado conhecido', () {
      expect(SimklApi.shouldAutoMoveToWatching(null, known: true), isTrue);
      expect(
        SimklApi.shouldAutoMoveToWatching('plantowatch', known: true),
        isTrue,
      );
      for (final s in ['hold', 'dropped', 'completed', 'watching']) {
        expect(SimklApi.shouldAutoMoveToWatching(s, known: true), isFalse);
      }
      expect(SimklApi.shouldAutoMoveToWatching(null, known: false), isFalse);
    });
  });

  group('retomada/seek', () {
    test('funções puras', () {
      expect(
        formatResumeTime(const Duration(minutes: 23, seconds: 14)),
        '23:14',
      );
      expect(
        formatResumeTime(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '1:02:03',
      );
      expect(
        isResumablePosition(
          const Duration(seconds: 20),
          const Duration(minutes: 40),
        ),
        isFalse,
      );
      expect(
        resumeFromPercent(50, const Duration(minutes: 40)),
        const Duration(minutes: 20),
      );
      expect(resumeFromPercent(50, Duration.zero), isNull);
      expect(
        resumeSeekLanded(
          const Duration(minutes: 19, seconds: 57),
          const Duration(minutes: 20),
        ),
        isTrue,
      );
      expect(
        resumeSeekLanded(
          const Duration(seconds: 2),
          const Duration(minutes: 20),
        ),
        isFalse,
      );
    });
  });

  group('settings novas', () {
    test('defaults', () {
      expect(appSettings.smoothScroll, isTrue);
      expect(appSettings.homeSideHeader, isTrue);
      expect(appSettings.titleLangMoviesSeries, 'device');
      expect(appSettings.titleLangAnime, 'device');
      expect(appSettings.localizationLocale, 'device');
      expect(appSettings.watchedPercent, 90);
      expect(appSettings.resumeAskMode, ResumeAskMode.ask);
      expect(appSettings.homeRowPins['simkl:history'], 0);
      expect(appSettings.homeRowPins['simkl:library'], 1);
    });
    test('exportar/sanitizar novas chaves e pins protegidos', () {
      appSettings.setTitleLangAnime('romaji');
      appSettings.setWatchedPercent(80);
      final json = appSettings.toTransferJson();
      expect(json['title_lang_anime'], 'romaji');
      expect(json['watched_percent'], 80);
      final clean = AppSettings.sanitizeTransferSettings({
        'title_lang_anime': 'romaji',
        'title_lang_ms': 'lixo',
        'watched_percent': 999,
        'home_row_pins': {'simkl:history': 5},
        'source_hierarchy': ['language', 'language'],
      });
      expect(clean['title_lang_anime'], 'romaji');
      expect(clean.containsKey('title_lang_ms'), isFalse);
    });
    test('ocultar/desocultar e pin', () {
      appSettings.hideHomeRow('simkl:anime');
      expect(appSettings.hiddenHomeRows, contains('simkl:anime'));
      appSettings.addHomeRow('simkl:anime');
      expect(appSettings.hiddenHomeRows, isNot(contains('simkl:anime')));
      appSettings.setHomeRowPinned('simkl:history', false, effectiveHomeRows());
      expect(appSettings.isHomeRowPinned('simkl:history'), isTrue);
    });
  });

  test('tecla opções do controle/mouse', () {
    expect(isOptionsKey(LogicalKeyboardKey.contextMenu), isTrue);
    expect(isOptionsKey(LogicalKeyboardKey.gameButtonStart), isTrue);
    expect(isOptionsKey(LogicalKeyboardKey.enter), isFalse);
  });

  testWidgets('barra de progresso: parcial e 100% verde', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              EpisodeProgressBar(fraction: 0.5),
              EpisodeProgressBar(fraction: 1),
              EpisodeProgressBar(fraction: 0),
            ],
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Assistido 50%'), findsOneWidget);
    expect(find.bySemanticsLabel('Assistido por completo'), findsOneWidget);
    final greens = tester
        .widgetList<ColoredBox>(find.byType(ColoredBox))
        .where((w) => w.color == Colors.green);
    expect(greens, hasLength(1));
  });

  testWidgets('Localização existe e busca interna encontra', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const SettingsPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'romaji');
    await tester.pumpAndSettle();
    expect(find.text('Localização'), findsWidgets);
    await tester.tap(find.text('Localização').first);
    await tester.pumpAndSettle();
    expect(find.text('Títulos de animes'), findsOneWidget);
    expect(find.text('País/idioma de localização'), findsOneWidget);
    expect(find.text('Áudio primário'), findsOneWidget);
  });

  testWidgets('Tela inicial: cards com alça e pin', (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const SettingsPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tela inicial').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Continuar assistindo'), findsWidgets);
    expect(find.textContaining('Minha Lista'), findsWidgets);
    expect(find.byIcon(Icons.drag_indicator), findsWidgets);
    expect(find.text('Cabeçalho lateral dos carrosséis'), findsOneWidget);
    expect(find.text('Adicionar catálogo'), findsOneWidget);
  });
}
