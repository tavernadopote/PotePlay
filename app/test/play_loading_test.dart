// Tela de carregamento ao clicar em episódio/Assistir
// (Leandro, 16/12/2026): o clique pula pra tela própria na
// hora (logo pulsando + "Procurando a melhor fonte…"), o
// player/folha de Fontes substitui essa tela ao terminar, e
// clique repetido não gera outra busca (trava do _play).
// Cancelar/voltar desiste: resultado descartado, sem abrir
// player depois, e a trava só solta quando a busca acaba.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

Future<void> _loadFont() async {
  for (final path in [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
  ]) {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    await loader.load();
  }
}

/// HTTP falso com portão: cada pedido fica esperando o teste
/// liberar a resposta, pra observar a tela de carregamento e
/// contar quantas buscas o clique disparou.
class _Gate {
  int count = 0;
  final _pending = <Completer<String>>[];

  Future<String> call(Uri uri) {
    count++;
    final completer = Completer<String>();
    _pending.add(completer);
    return completer.future;
  }

  void completeLast(String body) => _pending.last.complete(body);
}

class _FakeHttp {
  static Future<String> Function(Uri uri) handler = (_) async => '{}';
}

class _FakeOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

class _FakeHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeRequest(url);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHeaders implements HttpHeaders {
  final _values = <String, List<String>>{};

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) =>
      _values[name] = ['$value'];

  @override
  void forEach(void Function(String name, List<String> values) action) =>
      _values.forEach(action);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  _FakeRequest(this.uri);

  @override
  final Uri uri;

  @override
  final HttpHeaders headers = _FakeHeaders();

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
  Future<HttpClientResponse> close() async =>
      _FakeResponse(utf8.encode(await _FakeHttp.handler(uri)));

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

const _item = MediaItem(
  title: 'Série de Teste',
  year: 2026,
  endpointType: 'tv',
  rating: 8.5,
  epCount: 12,
  genres: ['Drama'],
  overview: 'Uma série para testar a tela de carregamento.',
  runtime: 45,
  ids: {'imdb': 'tt1234567'},
);

const _episodes = [
  EpisodeItem(number: 3, season: 1, title: 'O começo', runtime: 45),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Gate gate;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Overrides antes de tocar no addonStore: o cliente HTTP
    // global nasce sob o falso e o handler é trocado por teste.
    HttpOverrides.global = _FakeOverrides();
    gate = _Gate();
    _FakeHttp.handler = gate.call;
    addonStore.addons
      ..clear()
      ..add(
        InstalledAddon(
          manifestUrl: 'https://fake.example/manifest.json',
          manifest: const AddonManifest(
            id: 'fake',
            name: 'Fake',
            types: ['series'],
            resources: [
              AddonResource(
                name: 'stream',
                types: ['series'],
                idPrefixes: ['tt'],
              ),
            ],
          ),
        ),
      );
  });

  tearDown(() {
    addonStore.addons.clear();
    appSettings.layout = LayoutMode.auto;
    HttpOverrides.global = null;
  });

  Future<void> pumpDetail(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DetailPage(item: _item, initialEpisodes: _episodes),
      ),
    );
    await tester.pump();
  }

  testWidgets('Assistir abre a tela de carregamento na hora, '
      'uma busca só, e Fontes substitui ao terminar', (tester) async {
    await pumpDetail(tester);

    await tester.tap(find.text('Assistir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Tela própria imediata, com título, episódio e estado.
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(find.text('Série de Teste'), findsWidgets);
    expect(find.text('Temporada 1 · Episódio 3 · O começo'), findsOneWidget);
    expect(find.text('Procurando a melhor fonte…'), findsOneWidget);
    expect(gate.count, 1);

    // Clique repetido na tela de carregamento não busca de novo.
    await tester.tap(find.text('Procurando a melhor fonte…'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(gate.count, 1);

    // Sem fonte: a tela de carregamento sai e a folha de
    // Fontes entra no lugar (sem tela órfã por baixo).
    gate.completeLast('{"streams":[]}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsNothing);
    expect(
      find.text('Nenhuma fonte encontrada nas extensões instaladas.'),
      findsOneWidget,
    );
    expect(find.textContaining('Fontes ·'), findsOneWidget);

    // A folha faz a própria busca: libera a resposta dela e
    // deixa o snack expirar pra não sobrar timer pendente.
    gate.completeLast('{"streams":[]}');
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Cancelar desiste sem abrir nada depois e '
      'cancelar reseta e re-clique busca de novo sem a antiga abrir', (tester) async {
    // Caminho do Leandro: modo TV, OK/clique direto no episódio.
    appSettings.layout = LayoutMode.tv;
    await pumpDetail(tester);
    final episodeCard = find.byKey(const ValueKey('tv-episode-1:3'));
    await tester.scrollUntilVisible(
      episodeCard,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();

    await tester.tap(episodeCard);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(gate.count, 1);

    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsNothing);

    // Cancelar reseta o botão na hora (sem spinner fantasma):
    // clicar de novo começa outra busca mesmo com a anterior
    // ainda pendurada na extensão.
    await tester.tap(episodeCard);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(gate.count, 2);

    // A busca cancelada termina atrás: nada abre por cima e
    // a busca nova continua valendo.
    gate._pending.first.complete('{"streams":[]}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(find.textContaining('Fontes ·'), findsNothing);

    // Cancelar a nova também reseta; clicar busca de verdade.
    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    gate.completeLast('{"streams":[]}');
    await tester.pump();
    await tester.tap(episodeCard);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(gate.count, 3);
    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    gate.completeLast('{"streams":[]}');
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
  });

  for (final (w, h, brightness) in [
    (1920.0, 1080.0, Brightness.dark),
    (1280.0, 720.0, Brightness.dark),
    (400.0, 800.0, Brightness.dark),
    (1280.0, 720.0, Brightness.light),
  ]) {
    final suffix = brightness == Brightness.light ? '-claro' : '';
    testWidgets('visual carregando ${w.toInt()}$suffix', (tester) async {
      await _loadFont();
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(brightness),
          home: const RepaintBoundary(
            key: ValueKey('shot-carregando'),
            child: PlayLoadingPage(
              item: _item,
              episode: EpisodeItem(
                number: 3,
                season: 1,
                title: 'O começo',
                runtime: 45,
              ),
            ),
          ),
        ),
      );
      // Meio do pulso do logo (determinístico no relógio falso).
      await tester.pump(const Duration(milliseconds: 450));
      await expectLater(
        find.byKey(const ValueKey('shot-carregando')),
        matchesGoldenFile('goldens/carregando-play-${w.toInt()}$suffix.png'),
      );
    });
  }
}
