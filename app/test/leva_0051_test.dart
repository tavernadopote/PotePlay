// Leva 0.0.51: carrossel finito + Ver tudo, setas PC,
// tentativas por pontos, Canais desativável/filtro por
// fonte/estilos, contraste de logo, janelas flutuantes e
// edição completa de lista.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/floating.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/smart_logo.dart';

StreamSource _src(String title, String url) =>
    StreamSource(addonId: 'a', addonName: 'A', title: title, url: url);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    deadSourceKeys.clear();
    await appSettings.loadForProfile('padrao');
  });

  group('tentativas por agrupamento estrito (exemplo do Leandro)', () {
    test('idioma > qualidade: pt, sem declaração, outro idioma', () {
      final s1 = _src('Filme dublado', 'https://e/1.mp4');
      final s2 = _src('Filme dublado 1080p', 'https://e/2.mp4');
      final s3 = _src('Filme dublado 1080p', 'https://e/3.mp4');
      final s4 = _src('Filme english 1080p', 'https://e/4.mp4');
      final s5 = _src('Filme', 'https://e/5.mp4');
      final queue = orderSourceAttempts(
        [s1, s2, s3, s4, s5],
        hierarchy: const [
          SourceCriterion.language,
          SourceCriterion.quality,
          SourceCriterion.signal,
        ],
        languagePrimary: 'pt',
      );
      // Agrupamento estrito: português (1080, depois sem
      // qualidade), sem declaração de idioma, e só então o
      // inglês declarado — qualidade não fura o grupo.
      expect(queue.map((s) => s.url), [
        'https://e/2.mp4',
        'https://e/3.mp4',
        'https://e/1.mp4',
        'https://e/5.mp4',
        'https://e/4.mp4',
      ]);
    });
    test('morta na sessão sai da fila e limite respeitado', () {
      final sources = [
        for (var i = 0; i < 8; i++)
          _src('Filme dublado 1080p', 'https://e/$i.mp4'),
      ];
      markSourceDead(sources.first);
      final queue = orderSourceAttempts(
        sources,
        hierarchy: const [
          SourceCriterion.language,
          SourceCriterion.quality,
          SourceCriterion.signal,
        ],
        languagePrimary: 'pt',
      );
      expect(queue.length, 5);
      expect(queue.map((s) => s.url), isNot(contains('https://e/0.mp4')));
    });
    test('última fonte usada casa por URL sem query', () {
      final used = LastSourceChoice.fromSource(
        _src('Filme 1080p', 'https://e/v.mp4?token=velho'),
      );
      expect(
        used.matches(_src('Filme 1080p', 'https://e/v.mp4?token=novo')),
        isTrue,
      );
      expect(used.matches(_src('Filme 1080p', 'https://e/outro.mp4')), isFalse);
    });
  });

  group('contraste automático de logo', () {
    List<int> rgba(int r, int g, int b, int a, {int n = 16}) => [
      for (var i = 0; i < n; i++) ...[r, g, b, a],
    ];
    test('branco transparente ganha placa escura nos dois temas', () {
      // Metade transparente, metade branco opaco.
      final px = [...rgba(0, 0, 0, 0, n: 8), ...rgba(255, 255, 255, 255, n: 8)];
      final sample = sampleLogoPixels(px, step: 1);
      expect(sample.luminance, closeTo(1, 0.01));
      for (final b in Brightness.values) {
        expect(
          logoPlateColor(
            luminance: sample.luminance,
            transparentFraction: sample.transparentFraction,
            brightness: b,
          ),
          const Color(0xFF26262B),
        );
      }
    });
    test('preto transparente ganha placa clara', () {
      final px = [...rgba(0, 0, 0, 0, n: 8), ...rgba(0, 0, 0, 255, n: 8)];
      final sample = sampleLogoPixels(px, step: 1);
      expect(sample.luminance, closeTo(0, 0.01));
      expect(
        logoPlateColor(
          luminance: sample.luminance,
          transparentFraction: sample.transparentFraction,
          brightness: Brightness.dark,
        ),
        const Color(0xFFF1F1F4),
      );
    });
    test('imagem opaca não ganha placa', () {
      expect(
        logoPlateColor(
          luminance: 0.9,
          transparentFraction: 0,
          brightness: Brightness.light,
        ),
        isNull,
      );
    });
  });

  group('Canais desativável e preferências', () {
    test('padrão ativado; desligado some da navegação', () {
      expect(appSettings.channelsEnabled, isTrue);
      expect(appSettings.isTabVisible(AppTab.canais), isTrue);
      appSettings.setChannelsEnabled(false);
      expect(appSettings.isTabVisible(AppTab.canais), isFalse);
      expect(appSettings.visibleTabsOrdered, isNot(contains(AppTab.canais)));
      appSettings.setChannelsEnabled(true);
      expect(appSettings.isTabVisible(AppTab.canais), isTrue);
    });
    test('estilo e fonte persistem por perfil', () async {
      appSettings.setChannelsViewMode(ChannelsViewMode.grid);
      appSettings.setChannelsSourceFilter('playlist:p1');
      await Future<void>.delayed(Duration.zero);
      await appSettings.loadForProfile('padrao');
      expect(appSettings.channelsViewMode, ChannelsViewMode.grid);
      expect(appSettings.channelsSourceFilter, 'playlist:p1');
    });
    test('fontes do filtro: listas e extensões com contagem', () {
      final store = ChannelStore();
      store.playlists.add(
        const ChannelPlaylist(
          id: 'p1',
          name: 'Minha M3U',
          channels: [
            Channel(name: 'A', url: 'https://e/a.m3u8', playlistId: 'p1'),
          ],
        ),
      );
      store.extensionChannels = const [
        Channel(
          name: 'B',
          url: '',
          playlistId: 'ext:ext1',
          addonId: 'ext1',
          sourceType: 'tv',
          sourceId: 'b',
        ),
      ];
      final sources = store.channelSources;
      expect(sources.map((s) => s.key), ['playlist:p1', 'addon:ext1']);
      expect(store.allChannels.first.sourceKey, 'playlist:p1');
      expect(store.allChannels.last.sourceKey, 'addon:ext1');
    });
  });

  testWidgets('Canais: filtro por fonte combina e grade aparece', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = AppSettings();
    final store = ChannelStore();
    store.playlists.addAll([
      const ChannelPlaylist(
        id: 'p1',
        name: 'Lista Um',
        channels: [
          Channel(
            name: 'Canal Um',
            url: 'https://e/1.m3u8',
            group: 'Filmes',
            playlistId: 'p1',
          ),
        ],
      ),
      const ChannelPlaylist(
        id: 'p2',
        name: 'Lista Dois',
        kind: 'xtream',
        server: 'http://servidor',
        channels: [
          Channel(
            name: 'Canal Dois',
            url: 'https://e/2.m3u8',
            group: 'Filmes',
            playlistId: 'p2',
          ),
        ],
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: ChannelsPage(
          store: store,
          settings: settings,
          openChannel: (_, _) async {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Fontes'), findsOneWidget);
    expect(find.text('Canal Um'), findsOneWidget);
    expect(find.text('Canal Dois'), findsOneWidget);
    await tester.tap(find.text('Lista Dois · Xtream'));
    await tester.pump();
    expect(find.text('Canal Um'), findsNothing);
    expect(find.text('Canal Dois'), findsOneWidget);
    expect(settings.channelsSourceFilter, 'playlist:p2');
    // Grade de quadradinhos.
    settings.setChannelsViewMode(ChannelsViewMode.grid);
    await tester.pump();
    expect(find.textContaining('Canal Dois'), findsOneWidget);
    // Compacta.
    settings.setChannelsViewMode(ChannelsViewMode.compact);
    await tester.pump();
    expect(find.text('Canal Dois'), findsOneWidget);
  });

  testWidgets('janela centralizada e menu ancorado abrem e fecham', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                FilledButton(
                  onPressed: () => showCenteredFloating<void>(
                    context,
                    builder: (_) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Janela Fontes'),
                    ),
                  ),
                  child: const Text('Abrir fontes'),
                ),
                FilledButton(
                  onPressed: () => showAnchoredOptions<String>(
                    context,
                    anchorPoint: const Offset(100, 100),
                    options: const [
                      AnchoredOption(value: 'a', label: 'Opção A'),
                    ],
                  ),
                  child: const Text('Abrir menu'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir fontes'));
    await tester.pumpAndSettle();
    expect(find.text('Janela Fontes'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Janela Fontes'), findsNothing);
    await tester.tap(find.text('Abrir menu'));
    await tester.pumpAndSettle();
    expect(find.text('Opção A'), findsOneWidget);
  });

  testWidgets('edição completa: formulário vem preenchido (Xtream)', (
    tester,
  ) async {
    final store = ChannelStore();
    const playlist = ChannelPlaylist(
      id: 'p1',
      name: 'Minha Xtream',
      kind: 'xtream',
      server: 'http://servidor:8080',
      username: 'usuario',
      password: 'segredo',
      channels: [Channel(name: 'A', url: 'https://e/a.m3u8', playlistId: 'p1')],
    );
    store.playlists.add(playlist);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () =>
                  showPlaylistForm(context, store, existing: playlist),
              child: const Text('Editar'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(find.text('Editar lista'), findsOneWidget);
    expect(find.text('Minha Xtream'), findsOneWidget);
    expect(find.text('http://servidor:8080'), findsOneWidget);
    expect(find.text('usuario'), findsOneWidget);
    expect(find.text('Salvar'), findsOneWidget);
  });

  test('updatePlaylist M3U por texto mantém id e posição', () async {
    final store = ChannelStore();
    store.playlists.add(
      const ChannelPlaylist(
        id: 'p1',
        name: 'Antiga',
        channels: [
          Channel(name: 'Velho', url: 'https://e/v.m3u8', playlistId: 'p1'),
        ],
      ),
    );
    final updated = await store.updatePlaylist(
      store.playlists.first,
      name: 'Nova',
      kind: 'm3u',
      mode: 'text',
      source: '#EXTM3U\n#EXTINF:-1,Canal Novo\nhttps://e/novo.m3u8\n',
    );
    expect(updated.id, 'p1');
    expect(updated.name, 'Nova');
    expect(updated.channels.single.name, 'Canal Novo');
    expect(store.playlists.single.id, 'p1');
  });
}
