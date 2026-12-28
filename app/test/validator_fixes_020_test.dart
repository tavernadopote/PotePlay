// Correções dos validadores independentes da remaquiagem
// 0.2 (consistência, acessibilidade, performance/RAM e QA
// visual, 23/12/2026): contraste, alvos, foco, casa de 1 GB
// em todos os caminhos de player e caches com teto.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/disk_cache.dart';
import 'package:poteplay/device.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/glass.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/ram_brain.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  double lum(Color c) {
    double f(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
  }

  final hi = math.max(lum(a), lum(b));
  final lo = math.min(lum(a), lum(b));
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    appSettings.paletteId = 'verde';
    appSettings.amoledBlack = false;
    appSettings.layout = LayoutMode.auto;
    appSettings.economicMode = false;
    AppSettings.deviceIsTv = false;
    AppSettings.deviceLowRam = false;
    AppSettings.deviceLowMemory = false;
    AppSettings.deviceTotalMemoryMb = 0;
    AppSettings.deviceAvailableMemoryMb = 0;
    ramBrain.plan = null;
    ramLighterSourceSuggestion.value = false;
  });

  test('contraste: todas as paletas claro/escuro/AMOLED', () {
    for (final palette in palettes) {
      appSettings.paletteId = palette.id;
      for (final (brightness, amoled) in [
        (Brightness.light, false),
        (Brightness.dark, false),
        (Brightness.dark, true),
      ]) {
        appSettings.amoledBlack = amoled;
        final theme = appSettings.theme(brightness);
        final scheme = theme.colorScheme;
        final tokens = theme.extension<PoteThemeTokens>()!;
        final where = '${palette.id} $brightness amoled=$amoled';
        expect(
          _contrast(scheme.onSurface, tokens.page),
          greaterThan(4.5),
          reason: 'texto principal $where',
        );
        expect(
          _contrast(scheme.onSurfaceVariant, tokens.page),
          greaterThan(4.5),
          reason: 'texto secundário $where',
        );
        expect(
          _contrast(tokens.onAccentContainer, tokens.accentContainer),
          greaterThan(4.5),
          reason: 'container de destaque $where',
        );
        // Ícone selecionado da nav sobre o indicador: antes
        // onPrimaryContainer sobre primary sumia (~1,3:1).
        final indicator = theme.navigationBarTheme.indicatorColor!;
        final icon = theme.navigationBarTheme.iconTheme!.resolve({
          WidgetState.selected,
        })!.color!;
        expect(indicator, tokens.accentContainer, reason: where);
        expect(
          _contrast(icon, indicator),
          greaterThan(3),
          reason: 'ícone da nav $where',
        );
        if (amoled) {
          expect(
            _contrast(scheme.outline, Colors.black),
            greaterThan(3),
            reason: 'borda AMOLED $where',
          );
          expect(
            _contrast(scheme.outlineVariant, Colors.black),
            greaterThan(2.5),
            reason: 'borda suave AMOLED $where',
          );
        }
      }
      // Player mora sobre vídeo/barra preta: destaque nasce
      // do esquema escuro mesmo com o app no tema claro.
      appSettings.amoledBlack = false;
      final darkPrimary = ColorScheme.fromSeed(
        seedColor: palette.seed,
        brightness: Brightness.dark,
      ).primary;
      expect(appSettings.playerAccent, darkPrimary, reason: palette.id);
      expect(
        _contrast(appSettings.playerAccent, Colors.black),
        greaterThan(3),
        reason: 'destaque do player ${palette.id}',
      );
    }
  });

  test('escala: sistema multiplica app, piso 12, card acompanha', () {
    final scaler = PoteTextScaler(fontScale: 1, systemScale: 1.5);
    expect(scaler.scale(14), closeTo(21, 0.001));
    expect(scaler.scale(8), PoteType.minSize);
    final base = posterCardHeight(150, CardImageFormat.poster, compact: false);
    final big = posterCardHeight(
      150,
      CardImageFormat.poster,
      compact: false,
      textScale: 1.82,
    );
    expect(big, greaterThan(base + 40));
    final capped = posterCardHeight(
      150,
      CardImageFormat.poster,
      compact: false,
      textScale: 9,
    );
    expect(capped, big);
  });

  test('aparelho fraco inclui celular de 2 GB, não só TV', () {
    AppSettings.deviceTotalMemoryMb = 2048;
    expect(AppSettings.weakDevice, isTrue);
    AppSettings.deviceTotalMemoryMb = 4096;
    expect(AppSettings.weakDevice, isFalse);
    AppSettings.deviceLowRam = true;
    expect(AppSettings.weakDevice, isTrue);
  });

  test('RamPlan decide blur e monitor tem ação de verdade', () {
    final roomy = decideRamPlan(
      memory: const DeviceMemory(totalMb: 4096, availableMb: 2000),
      weakTv: false,
      performanceMode: false,
    );
    expect(roomy.blur, isTrue);
    final tight = decideRamPlan(
      memory: const DeviceMemory(totalMb: 917, availableMb: 98),
      weakTv: true,
      performanceMode: true,
    );
    expect(tight.blur, isFalse);
    expect(tight.line, contains('blur desligado'));

    final brain = File('lib/ram_brain.dart').readAsStringSync();
    for (final action in [
      'releaseLightCaches();',
      'suspendCatalog();',
      'ramLighterSourceSuggestion.value = true',
      'restoreCatalog();',
    ]) {
      expect(brain, contains(action), reason: action);
    }
    // Todos os caminhos de player passam pelo coordenador:
    // filme/série + trailer no main, live cheio + embutido
    // nos canais. Nenhum fura a casa de 1 GB.
    final main = File('lib/main.dart').readAsStringSync();
    final channels = File('lib/channels.dart').readAsStringSync();
    expect(
      'playerHouseCoordinator.run('.allMatches(main).length,
      greaterThanOrEqualTo(2),
    );
    expect(
      'playerHouseCoordinator.run('.allMatches(channels).length,
      greaterThanOrEqualTo(2),
    );
    final player = File('lib/player.dart').readAsStringSync();
    expect(player, contains('weakTv: AppSettings.weakDevice'));
    expect(player, isNot(contains('weakTv: AppSettings.deviceIsTv')));
    expect(player, contains('ramLighterSourceSuggestion.addListener'));
    expect(player, contains('uma fonte mais leve '));
    expect(player, contains('pode tocar melhor'));
  });

  test('LocalPoster com teto de bytes, dedupe e geração', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('static const maxPosterBytes = 512 * 1024'));
    expect(main, contains('static final _inFlight'));
    expect(main, contains('_generation'));
    expect(main, contains('response.contentLength'));
    expect(LocalPoster.maxPosterBytes, 512 * 1024);
  });

  test('fonte desconhecida entra atrás da conhecida na fila da TV', () {
    StreamSource src(String name) => StreamSource(
      addonId: 'a',
      addonName: 'A',
      name: name,
      url: 'https://x/$name.mkv',
    );
    final mixed = [src('sem qualidade'), src('720p'), src('2160p')];
    // Teto 720: conhecida leve na frente; desconhecida entra
    // atrás no mesmo grupo, sem fingir leveza.
    expect(
      capSourcesForWeakTv(mixed, preferredMaxHeight: 720).map((s) => s.name),
      ['720p', 'sem qualidade'],
    );
    // Sem 720, teto é teto: 1080 não sobe sozinha; a
    // desconhecida sem sinal pesado é a única automática.
    final mixed2 = [src('sem qualidade'), src('1080p')];
    expect(
      capSourcesForWeakTv(mixed2, preferredMaxHeight: 720).map((s) => s.name),
      ['sem qualidade'],
    );
    expect(
      capSourcesForWeakTv([src('1080p')], preferredMaxHeight: 720),
      isEmpty,
    );
  });

  test('fanart do Detalhe baixa variante pequena', () {
    const item = MediaItem(title: 'X', fanartPath: 'abc');
    expect(item.fanartThumbUrl, contains('w=640'));
    expect(item.fanartUrl, contains('w=960'));
    const external = MediaItem(
      title: 'Y',
      externalFanartUrl: 'https://img.example/fundo.jpg',
    );
    expect(external.fanartThumbUrl, external.externalFanartUrl);
  });

  test('canais: derivados cacheados, invalidam e liberam EPG', () {
    final store = ChannelStore();
    store.playlists.add(
      const ChannelPlaylist(
        id: 'p1',
        name: 'Lista',
        channels: [
          Channel(
            name: 'Futebol Ao Vivo',
            url: 'https://x/1',
            group: 'Esporte',
            isSports: true,
          ),
          Channel(name: 'Notícias', url: 'https://x/2', group: 'Geral'),
        ],
      ),
    );
    final first = store.allChannels;
    expect(identical(first, store.allChannels), isTrue);
    expect(store.sportsCount, 1);
    expect(store.groupCountsOf(first), {'Esportes': 1, 'Geral': 1});
    expect(store.indexByKey.length, 2);

    store.playlists.add(
      const ChannelPlaylist(
        id: 'p2',
        name: 'Outra',
        channels: [Channel(name: 'Filmes', url: 'https://x/3')],
      ),
    );
    store.notifyListeners();
    expect(store.allChannels.length, 3);
    expect(identical(first, store.allChannels), isFalse);

    store.epg = const Epg({});
    store.favorites.add(first.first.key);
    store.releaseResidentCaches();
    expect(store.epg, isNull);
    expect(store.playlists.length, 2);
    expect(store.favorites, isNotEmpty);
    expect(store.allChannels.length, 3);
  });

  test('base local libera residente e relê do disco', () async {
    final dir = await Directory.systemTemp.createTemp('pote-base-');
    DiskCache.testDirectoryOverride = dir;
    diskCache.resetForTest();
    LocalBase.clearForTest();
    try {
      final base = LocalBase.instance;
      await base.remember(const [
        MediaItem(
          title: 'Filme Validador 020',
          endpointType: 'movies',
          year: 2026,
        ),
      ]);
      expect(base.size, greaterThan(0));
      await base.releaseResident();
      expect(base.size, 0);
      final found = await base.search('filme validador 020', 'movie');
      expect(found.map((e) => e.title), contains('Filme Validador 020'));
    } finally {
      LocalBase.clearForTest();
      DiskCache.testDirectoryOverride = null;
      diskCache.resetForTest();
      await dir.delete(recursive: true);
    }
  });

  testWidgets('blur: aba escondida não segura slot do flutuante', (
    tester,
  ) async {
    Widget scene({required bool hiddenEnabled}) => MaterialApp(
      theme: appSettings.theme(Brightness.dark),
      home: Scaffold(
        body: Column(
          children: [
            TickerMode(
              enabled: hiddenEnabled,
              child: const FrostedSurface(
                key: ValueKey('hidden'),
                blurPriority: 10,
                enabled: true,
                child: Text('escondida'),
              ),
            ),
            const FrostedSurface(
              key: ValueKey('visible-a'),
              blurPriority: 10,
              enabled: true,
              child: Text('visível A'),
            ),
            const FrostedSurface(
              key: ValueKey('visible-b'),
              blurPriority: 0,
              enabled: true,
              child: Text('visível B'),
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(scene(hiddenEnabled: true));
    await tester.pump();
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNWidgets(2));
    // Esconder a aba libera o slot: B ganha blur sem remontar.
    await tester.pumpWidget(scene(hiddenEnabled: false));
    await tester.pump();
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('visible-b')),
        matching: find.byKey(const ValueKey('frosted-glass')),
      ),
      findsOneWidget,
    );
    expect(find.byType(BackdropFilter), findsNWidgets(2));
  });

  testWidgets('alvos da dock na TV e rótulo acessível nos componentes', (
    tester,
  ) async {
    // Fora da TV o desenho compactou pra 40/36 (Leandro,
    // 25/12/2026); o alvo de 48 segue valendo na TV, onde
    // ele também é a pintura do foco do controle.
    appSettings.layout = LayoutMode.tv;
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SearchFilterBar(
                searchField: const TextField(
                  decoration: InputDecoration(hintText: 'Buscar'),
                ),
                onFilters: () {},
                activeFilters: 2,
              ),
              const ChipRow(
                children: [
                  ChoiceChip(label: Text('Todos'), selected: true),
                  ChoiceChip(label: Text('Filmes'), selected: false),
                ],
              ),
              PoteButton(label: 'Assistir', onPressed: () {}),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'semana', label: Text('Semana')),
                  ButtonSegment(value: 'mes', label: Text('Mês')),
                ],
                selected: const {'semana'},
                onSelectionChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.getSize(find.byType(ChoiceChip).first).height, 36);
    expect(
      tester.getSize(find.widgetWithText(OutlinedButton, 'Filtros')).height,
      36,
    );
    expect(
      tester.getSize(find.widgetWithText(FilledButton, 'Assistir')).height,
      36,
    );
    expect(
      tester.getSize(find.byType(SegmentedButton<String>)).height,
      greaterThanOrEqualTo(36),
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('fonte grande em 400 não estoura componentes', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: PoteTextScaler(fontScale: 1.4, systemScale: 1.3),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            children: [
              const PageHeader(
                title: 'Um título bem comprido pra testar quebra',
                subtitle: 'Subtítulo também comprido que precisa caber',
              ),
              SearchFilterBar(
                searchField: const TextField(
                  decoration: InputDecoration(hintText: 'Buscar título...'),
                ),
                onFilters: () {},
                activeFilters: 12,
              ),
              const ChipRow(
                children: [
                  ChoiceChip(label: Text('Todos'), selected: true),
                  ChoiceChip(label: Text('Filmes'), selected: false),
                  ChoiceChip(label: Text('Séries'), selected: false),
                  ChoiceChip(label: Text('Anime'), selected: false),
                ],
              ),
              const SizedBox(
                height: 240,
                child: PoteStateView.empty(
                  message: 'Nada por aqui ainda com esse filtro todo.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final badge = tester.getRect(find.byType(Badge));
    expect(badge.right, lessThanOrEqualTo(400));
  });
}
