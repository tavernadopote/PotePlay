// Correções da auditoria (17/12/2026): abas escondidas fora
// do foco/semântica, atalhos Ctrl+K/'/' só com o Shell no topo
// ('/' digitando em campo é texto), Esc/mouse-back via
// maybePop (PopScope respeitado), seta pra cima do Descobrir
// empilhado não foca a navegação do Shell, Detalhe sem
// setState após dispose, dedupe tipo+fonte+id, PIN exigido
// pra editar perfil e validado (4–8 dígitos), borda de foco
// visível no split button Minha lista.
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.auto;
    appSettings.navPlacement = NavPlacement.left;
    shellTabNotifier.value = 0;
    SimklApi.clearCachesForTest();
  });
  tearDown(() {
    focusRingKeyboardNotifier.value = false;
    appSettings.layout = LayoutMode.auto;
    shellTabNotifier.value = 0;
  });

  test('dedupe: chave é tipo + fonte + id (sem colisão)', () {
    const simklMovie = MediaItem(
      title: 'A',
      simklId: 123,
      endpointType: 'movies',
    );
    const tmdbMovie = MediaItem(
      title: 'B',
      endpointType: 'movies',
      ids: {'tmdb': '123'},
    );
    const tmdbTv = MediaItem(
      title: 'C',
      endpointType: 'tv',
      ids: {'tmdb': '123'},
    );
    const simklTv = MediaItem(title: 'D', simklId: 123, endpointType: 'tv');
    final keys = {
      mediaItemDedupeKey(simklMovie),
      mediaItemDedupeKey(tmdbMovie),
      mediaItemDedupeKey(tmdbTv),
      mediaItemDedupeKey(simklTv),
    };
    expect(keys, hasLength(4));
    // Mesmo título da mesma fonte: mesma chave (dedupe de verdade).
    expect(
      mediaItemDedupeKey(simklMovie),
      mediaItemDedupeKey(
        const MediaItem(title: 'A2', simklId: 123, endpointType: 'movies'),
      ),
    );
    // Sem id: título+ano, ainda separados pelo tipo.
    expect(
      mediaItemDedupeKey(
        const MediaItem(title: 'X', year: 2020, endpointType: 'movies'),
      ),
      isNot(
        mediaItemDedupeKey(
          const MediaItem(title: 'X', year: 2020, endpointType: 'tv'),
        ),
      ),
    );
  });

  test('PIN válido: 4 a 8 dígitos, só números', () {
    expect(isValidProfilePin('1234'), isTrue);
    expect(isValidProfilePin('12345678'), isTrue);
    expect(isValidProfilePin('123'), isFalse);
    expect(isValidProfilePin('123456789'), isFalse);
    expect(isValidProfilePin('12a4'), isFalse);
    expect(isValidProfilePin(''), isFalse);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const PotePlayApp());
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
  }

  testWidgets('IndexedStack: aba escondida fora do foco e da semântica', (
    tester,
  ) async {
    await pumpApp(tester);
    final stack = find.byType(IndexedStack);
    expect(stack, findsOneWidget);
    // Um wrapper por aba (finder pula offstage, então varre
    // os elementos): IndexedStack -> _RawIndexedStack ->
    // Visibility (interna) -> ExcludeFocus -> ExcludeSemantics.
    final raw = <Element>[];
    tester.element(stack).visitChildElements(raw.add);
    final tabs = <Element>[];
    raw.single.visitChildElements(tabs.add);
    // 7 abas desde a Atividade (27/12/2026).
    expect(tabs, hasLength(7));
    var excluding = 0;
    for (final tab in tabs) {
      // Desce a cadeia de filho único (Visibility interna ->
      // ExcludeFocus -> Focus interno -> ExcludeSemantics).
      ExcludeFocus? focusWrap;
      ExcludeSemantics? semanticsWrap;
      var element = tab;
      for (var depth = 0; depth < 12; depth++) {
        final inner = <Element>[];
        element.visitChildElements(inner.add);
        if (inner.length != 1) break;
        element = inner.single;
        if (element.widget is ExcludeFocus) {
          focusWrap = element.widget as ExcludeFocus;
        }
        if (element.widget is ExcludeSemantics) {
          semanticsWrap = element.widget as ExcludeSemantics;
          break;
        }
      }
      expect(focusWrap, isNotNull);
      expect(semanticsWrap, isNotNull);
      expect(semanticsWrap!.excluding, focusWrap!.excluding);
      if (focusWrap.excluding) excluding++;
    }
    expect(excluding, 6); // 7 abas, 1 ativa
  });

  testWidgets('Ctrl+K e / só com o Shell no topo; / em campo é texto', (
    tester,
  ) async {
    await pumpApp(tester);
    // Shell no topo: Ctrl+K vai pra aba Descobrir e foca a busca.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(shellTabNotifier.value, 1);
    final searchField = find.byType(TextField).first;
    expect(Focus.of(tester.element(searchField)).hasFocus, isTrue);

    // '/' digitando no campo de busca: não dispara o atalho
    // (ação desabilitada = tecla não consumida; no app real o
    // '/' entra como texto — o harness de teste não sintetiza
    // a inserção de caractere do TextInput).
    expect(editableTextHasFocus, isTrue);
    final tickBefore = searchFocusTick.value;
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();
    expect(searchFocusTick.value, tickBefore);
    expect(Focus.of(tester.element(searchField)).hasFocus, isTrue);

    // Rota empilhada por cima: Ctrl+K e '/' não roubam o foco
    // pra aba escondida; '/' digita no campo da rota do topo.
    final stackedController = TextEditingController();
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: TextField(controller: stackedController, autofocus: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    shellTabNotifier.value = 0;
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(shellTabNotifier.value, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();
    expect(shellTabNotifier.value, 0);
    expect(editableTextHasFocus, isTrue);
  });

  testWidgets('Esc e mouse-back respeitam PopScope (maybePop)', (tester) async {
    await pumpApp(tester);
    var popAttempts = 0;
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) popAttempts++;
          },
          child: const Scaffold(body: Text('rota protegida')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('rota protegida'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(popAttempts, 1);
    expect(find.text('rota protegida'), findsOneWidget);

    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await gesture.down(const Offset(640, 400));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(popAttempts, 2);
    expect(find.text('rota protegida'), findsOneWidget);
  });

  testWidgets('Descobrir empilhado: seta pra cima não foca nav do Shell', (
    tester,
  ) async {
    await pumpApp(tester);
    navigatorKey.currentState!.push(
      fadeSlideRoute(builder: (_) => const DiscoverPage(initialQuery: 'teste')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Campo de busca da rota empilhada (o último TextField).
    final field = find.byType(TextField).last;
    await tester.tap(field);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(shellNavFocusNodes.any((n) => n.hasFocus), isFalse);
  });

  testWidgets('Detalhe descartado no meio do load: sem setState após dispose', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DetailPage(
          item: MediaItem(
            title: 'Série',
            simklId: 42,
            endpointType: 'tv',
            year: 2026,
          ),
        ),
      ),
    );
    await tester.pump();
    // Sai da tela com o detalhe/episódios ainda carregando.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('editar perfil com PIN pede o PIN antes (excluir idem)', (
    tester,
  ) async {
    final oldProfiles = profileStore.profiles;
    final oldActive = profileStore.activeId;
    addTearDown(() {
      profileStore.profiles = oldProfiles;
      profileStore.activeId = oldActive;
    });
    profileStore.profiles = [
      Profile(
        id: 'com-pin',
        name: 'Com PIN',
        pinHash: Profile.hashPin('com-pin', '1234'),
      ),
      const Profile(id: 'sem-pin', name: 'Sem PIN'),
    ];
    profileStore.activeId = 'sem-pin';
    await tester.pumpWidget(const MaterialApp(home: ProfilesPage()));
    await tester.pump();

    // Editar é modo separado (0.1.5): liga "Editar perfis" e
    // toca no card do perfil com PIN: diálogo de PIN, edição
    // não abre.
    await tester.tap(find.text('Editar perfis'));
    await tester.pump();
    await tester.tap(find.byType(Card).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('PIN do perfil'), findsOneWidget);
    expect(find.byType(ProfileEditPage), findsNothing);

    // PIN errado pelo teclado numérico próprio: continua barrado.
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('9'));
      await tester.pump();
    }
    await tester.tap(find.byIcon(Icons.check).last);
    await tester.pump();
    expect(find.text('PIN incorreto'), findsOneWidget);
    expect(find.byType(ProfileEditPage), findsNothing);

    // PIN certo: edição abre (excluir mora lá dentro).
    for (final d in ['1', '2', '3', '4']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.tap(find.byIcon(Icons.check).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ProfileEditPage), findsOneWidget);
  });

  testWidgets('salvar perfil com PIN curto é barrado com erro no campo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ProfileEditPage(),
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('PIN para entrar neste perfil'));
    await tester.pump();
    // Campo do PIN é o último TextField (nome é o primeiro).
    await tester.enterText(find.byType(TextField).last, '12');
    await tester.tap(find.text('Criar usuário'));
    await tester.pump();
    expect(find.text('PIN precisa ter de 4 a 8 números.'), findsOneWidget);
    expect(find.byType(ProfileEditPage), findsOneWidget);
    // Nenhum perfil novo foi criado com PIN inválido.
    expect(profileStore.profiles, hasLength(1));
  });

  testWidgets('split button Minha lista: borda visível quando focado', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.tv;
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DetailPage(
          item: MediaItem(
            title: 'Série de Teste',
            year: 2026,
            endpointType: 'tv',
            rating: 8.5,
            overview: 'Sinopse.',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.byKey(const ValueKey('detail-list-split-focus-overlay')),
      findsNothing,
    );
    // Tab até o split button (Assistir é a primeira parada).
    // Na TV ele é bolinha expansível: quem pinta é o
    // TvFocusOverlayPainter da superfície focada (uma
    // pintura só), não mais o overlay do split antigo.
    var found = false;
    for (var i = 0; i < 25 && !found; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final surface = find.byKey(const ValueKey('detail-tv-action-list'));
      found =
          surface.evaluate().isNotEmpty &&
          find
              .descendant(
                of: surface,
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is CustomPaint &&
                      w.foregroundPainter is TvFocusOverlayPainter,
                ),
              )
              .evaluate()
              .isNotEmpty;
    }
    expect(found, isTrue, reason: 'borda de foco do split button não acendeu');
  });
}
