// Leva 23/12/2026, frente A (itens 11 e 15 da fila):
// - girar o celular após abrir série da pesquisa e voltar
//   zerava a pesquisa: o corpo do Shell mudava de lugar na
//   árvore ao cruzar 720px e destruía o estado das abas.
// - foco na TV: na escolha de fontes o foco sumia (painel
//   abria sem foco dentro) e o overlay global pintava raio
//   errado/duplicado em chip, segmentado e botão de ícone
//   (quase quadrado com foco redondão em Configurações).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/floating.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<TvFocusOverlayPainter> _painters(WidgetTester tester) => find
    .byType(CustomPaint)
    .evaluate()
    .map((e) => (e.widget as CustomPaint).foregroundPainter)
    .whereType<TvFocusOverlayPainter>()
    .toList();

class _FakeOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

class _FakeHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeRequest();
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHeaders implements HttpHeaders {
  final _values = <String, List<String>>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) =>
      _values[name.toLowerCase()] = ['$value'];
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) =>
      _values.putIfAbsent(name.toLowerCase(), () => []).add('$value');
  @override
  String? value(String name) => _values[name.toLowerCase()]?.first;
  @override
  List<String>? operator [](String name) => _values[name.toLowerCase()];
  @override
  void forEach(void Function(String name, List<String> values) action) =>
      _values.forEach(action);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _FakeHeaders();
  @override
  String method = 'GET';
  @override
  Uri uri = Uri.parse('https://fake.example/');
  @override
  HttpConnectionInfo? get connectionInfo => null;
  @override
  List<Cookie> cookies = [];
  @override
  bool bufferOutput = true;
  @override
  Encoding encoding = utf8;
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  int contentLength = -1;
  @override
  bool persistentConnection = true;
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();
  @override
  Future<HttpClientResponse> close() async => _FakeResponse(
    utf8.encode(
      jsonEncode({
        'streams': [
          {
            'name': 'Fake 1080p',
            'title': 'Filme de Teste 1080p',
            'url': 'https://fake.example/video.mp4',
          },
        ],
      }),
    ),
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeResponse(this._bytes);
  final List<int> _bytes;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream.fromIterable([_bytes]).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  int get statusCode => 200;
  @override
  HttpHeaders get headers => _FakeHeaders();
  @override
  int get contentLength => _bytes.length;
  @override
  bool get isRedirect => false;
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  bool get persistentConnection => false;
  @override
  String get reasonPhrase => 'OK';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.auto;
    appSettings.geometry = GeometryPreset.redondo;
  });
  tearDown(() {
    focusRingKeyboardNotifier.value = false;
    appSettings.layout = LayoutMode.auto;
    appSettings.geometry = GeometryPreset.redondo;
    addonStore.addons.clear();
    HttpOverrides.global = null;
    shellTabNotifier.value = 0;
  });

  testWidgets('girar o celular não zera a pesquisa (estado da aba '
      'sobrevive ao cruzar 720px)', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Shell(),
      ),
    );
    await tester.pump();
    shellTabNotifier.value = 1; // Descobrir/pesquisa
    await tester.pump();
    await tester.enterText(
      find.descendant(
        of: find.byType(DiscoverPage),
        matching: find.byType(TextField),
      ),
      'yumi',
    );
    await tester.pump(const Duration(milliseconds: 600));
    final before = tester.element(find.byType(DiscoverPage));

    // Deita o celular: 400 -> 1000 de largura, o Shell troca
    // barra inferior por coluna/cabeçalho.
    tester.view.physicalSize = const Size(1000, 500);
    await tester.pump();
    // Mesmo elemento/estado: termo, filtros, resultados e
    // rolagem moram nele.
    expect(
      identical(before, tester.element(find.byType(DiscoverPage))),
      isTrue,
    );
    expect(find.text('yumi'), findsOneWidget);

    // E volta pra retrato sem zerar de novo.
    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    expect(
      identical(before, tester.element(find.byType(DiscoverPage))),
      isTrue,
    );
    expect(find.text('yumi'), findsOneWidget);
  });

  testWidgets('fontes na TV: foco nasce na primeira fonte, visível, '
      'no raio da geometria', (tester) async {
    appSettings.layout = LayoutMode.tv;
    focusRingKeyboardNotifier.value = true;
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
    appSettings.geometry = GeometryPreset.quadrado;
    HttpOverrides.global = _FakeOverrides();
    addonStore.addons
      ..clear()
      ..add(
        InstalledAddon(
          manifestUrl: 'https://fake.example/manifest.json',
          manifest: const AddonManifest(
            id: 'fake-fontes',
            name: 'Fake',
            types: ['movie'],
            resources: [
              AddonResource(
                name: 'stream',
                types: ['movie'],
                idPrefixes: ['tt'],
              ),
            ],
          ),
        ),
      );
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: SourcesPanel(
              item: const MediaItem(
                title: 'Filme de Teste',
                endpointType: 'movies',
                ids: {'imdb': 'tt7654321'},
              ),
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    // Busca da extensão resolve e o foco desce pra fonte.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Filme de Teste 1080p'), findsWidgets);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'sources-first',
      reason: 'foco inicial óbvio na primeira fonte',
    );
    // Um overlay só (moldura do tile), quadrado na geometria
    // quadrada — nada de foco redondão.
    final painters = _painters(tester);
    expect(painters, hasLength(1));
    expect(painters.single.radius, 0);

    // Seta pra cima move pra um controle visível (chip/botão),
    // nunca pra um foco invisível.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.pump();
    final moved = FocusManager.instance.primaryFocus;
    expect(moved?.debugLabel, isNot('sources-first'));
    // Visível: overlay da moldura/global ou controle que
    // clareia sozinho (botão/chip do tema).
    var selfPaints = false;
    moved?.context?.visitAncestorElements((e) {
      if (e.widget is ButtonStyleButton ||
          e.widget is IconButton ||
          e.widget is ChoiceChip ||
          e.widget is TvFocusFrame) {
        selfPaints = true;
        return false;
      }
      return true;
    });
    expect(_painters(tester).isNotEmpty || selfPaints, isTrue);
  });

  testWidgets('overlay global acompanha layout que muda sem trocar '
      'o foco (busca de fontes terminando)', (tester) async {
    appSettings.layout = LayoutMode.tv;
    focusRingKeyboardNotifier.value = true;
    final node = FocusNode();
    addTearDown(node.dispose);
    var searching = true;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (searching) const SizedBox(height: 40),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        focusNode: node,
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {},
                        child: const SizedBox(width: 160, height: 48),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    Finder overlay() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.foregroundPainter is TvFocusOverlayPainter,
    );
    node.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(overlay()), tester.getRect(find.byType(InkWell)));

    // A linha "Buscando…" some: o controle sobe sem o foco
    // trocar de nó — o overlay tem que subir junto, não
    // ficar pintado no retângulo antigo.
    update(() => searching = false);
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(overlay()), tester.getRect(find.byType(InkWell)));
    expect(tester.getRect(overlay()).top, 0);
  });

  testWidgets('fontes na TV: busca termina só com fonte escondida, '
      'foco desce pra Mostrar mesmo assim', (tester) async {
    appSettings.layout = LayoutMode.tv;
    focusRingKeyboardNotifier.value = true;
    appSettings.allowedQualities.remove(SourceQuality.q1080);
    addTearDown(() => appSettings.allowedQualities.add(SourceQuality.q1080));
    HttpOverrides.global = _FakeOverrides();
    addonStore.addons
      ..clear()
      ..add(
        InstalledAddon(
          manifestUrl: 'https://fake.example/manifest.json',
          manifest: const AddonManifest(
            id: 'fake-fontes-escondida',
            name: 'Fake',
            types: ['movie'],
            resources: [
              AddonResource(
                name: 'stream',
                types: ['movie'],
                idPrefixes: ['tt'],
              ),
            ],
          ),
        ),
      );
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: SourcesPanel(
              item: const MediaItem(
                title: 'Filme Escondido',
                endpointType: 'movies',
                ids: {'imdb': 'tt7654322'},
              ),
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('escondida(s) pelo seu filtro'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'sources-show-hidden',
      reason: 'resultado da busca atualiza a navegação',
    );
    // Chip Todas com moldura própria: acompanha o layout da
    // folha em vez de depender da medição do overlay global.
    expect(
      find.ancestor(
        of: find.textContaining('Todas'),
        matching: find.byType(TvFocusFrame),
      ),
      findsOneWidget,
    );
  });

  testWidgets('overlay global: chip no raio do chip, segmentado e '
      'ícone sem duplicar, interruptor pílula', (tester) async {
    appSettings.layout = LayoutMode.tv;
    focusRingKeyboardNotifier.value = true;
    appSettings.geometry = GeometryPreset.suave;
    final chipNode = FocusNode();
    final iconNode = FocusNode();
    final switchNode = FocusNode();
    final inkNode = FocusNode();
    addTearDown(() {
      chipNode.dispose();
      iconNode.dispose();
      switchNode.dispose();
      inkNode.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: Column(
              children: [
                ChoiceChip(
                  focusNode: chipNode,
                  label: const Text('Todas'),
                  selected: true,
                  onSelected: (_) {},
                ),
                IconButton(
                  focusNode: iconNode,
                  icon: const Icon(Icons.refresh),
                  onPressed: () {},
                ),
                Switch(focusNode: switchNode, value: true, onChanged: (_) {}),
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    focusNode: inkNode,
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {},
                    child: const SizedBox(
                      width: 160,
                      height: 48,
                      child: Text('Canal'),
                    ),
                  ),
                ),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Um')),
                    ButtonSegment(value: 1, label: Text('Dois')),
                  ],
                  selected: const {0},
                  onSelectionChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    chipNode.requestFocus();
    await tester.pump();
    await tester.pump();
    // Suave: chip 8 (não botão 10) — overlay exato do chip.
    expect(_painters(tester).single.radius, GeometryPreset.suave.radii.chip);

    iconNode.requestFocus();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    // IconButton já clareia sozinho no formato exato.
    expect(_painters(tester), isEmpty);

    switchNode.requestFocus();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    // Interruptor é pílula em qualquer geometria.
    expect(_painters(tester).single.radius, 999);

    inkNode.requestFocus();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    // InkWell pelado: overlay no raio que ele declara (12),
    // não no raio de botão da geometria.
    expect(_painters(tester).single.radius, 12);

    // Segmentado clareia sozinho; global não pinta pílula
    // sobre o segmento.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(_painters(tester), isEmpty);
  });

  testWidgets('janela flutuante na TV nasce com foco visível no '
      'primeiro controle', (tester) async {
    appSettings.layout = LayoutMode.tv;
    focusRingKeyboardNotifier.value = true;
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showCenteredFloating<void>(
                context,
                builder: (_) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () {},
                        child: const Text('Primeira opção'),
                      ),
                      TextButton(
                        onPressed: () {},
                        child: const Text('Segunda opção'),
                      ),
                    ],
                  ),
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    final primary = FocusManager.instance.primaryFocus;
    expect(primary, isNotNull);
    var label = '';
    primary?.context?.visitAncestorElements((e) {
      if (e.widget is TextButton) {
        final child = (e.widget as TextButton).child;
        if (child is Text) label = child.data ?? '';
        return false;
      }
      return true;
    });
    expect(label, 'Primeira opção');
  });
}
