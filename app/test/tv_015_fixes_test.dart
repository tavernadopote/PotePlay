// Correções TV 0.1.5 (teste do Leandro na TCL, 21/12/2026):
// calendário ↑ pra Semana/Mês, Minha Lista numa linha, sobreposição
// global em controle sem moldura, perfil leve na TV.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
    shellTabNotifier.value = 3;
  });
  tearDown(() {
    focusRingKeyboardNotifier.value = false;
    appSettings.layout = LayoutMode.auto;
    shellTabNotifier.value = 0;
  });

  testWidgets('calendário: ↑ do dia cai no chip de status, não na navegação', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: CalendarPage(
          initialItems: [
            MediaItem(
              title: 'Anime do Dia',
              endpointType: 'anime',
              airDate: DateTime(now.year, now.month, now.day, 20),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    Focus.of(tester.element(find.text('1 título'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    final chipFocus = find.descendant(
      of: find.byKey(const ValueKey('calendar-filter-all')),
      matching: find.byType(Focus),
    );
    expect(
      (tester.widget(chipFocus.first) as Focus).focusNode!.hasFocus,
      isTrue,
    );
  });

  testWidgets('sobreposição global acende em switch sem moldura própria', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: TvGlobalFocusRing(
          child: Scaffold(
            body: SizedBox(
              width: 500,
              child: SwitchListTile(
                focusNode: node,
                title: const Text('Preto AMOLED'),
                value: false,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    await tester.pump();
    final paints = find
        .byType(CustomPaint)
        .evaluate()
        .where(
          (e) =>
              (e.widget as CustomPaint).foregroundPainter
                  is TvFocusOverlayPainter,
        );
    expect(paints, isNotEmpty);
  });

  testWidgets('perfil TV: ícones recolhidos, sem teclado automático', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(body: ProfileEditPage()),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('profile-icons-toggle')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-emoji-🦊')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('profile-icons-toggle')));
    await tester.pump();
    expect(find.byKey(const ValueKey('profile-emoji-🦊')), findsOneWidget);
  });

  testWidgets('cabeçalho de conteúdo: identidade e barra padrão embaixo', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 900,
            child: ContentPageHeader(
              identity: const Text('Minha Lista · Sua biblioteca'),
              filters: const TitleListFilters(showStatus: true),
              onChanged: (_) {},
              counterText: '1098 títulos',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final title = tester.getRect(find.text('Minha Lista · Sua biblioteca'));
    final search = tester.getRect(
      find.byKey(const ValueKey('content-page-search')),
    );
    final counter = tester.getRect(find.text('1098 títulos'));
    // Padrão Descobrir (29/12/2026): identidade numa linha,
    // busca larga embaixo dela e contagem no resumo.
    expect(search.top, greaterThan(title.bottom));
    expect(search.width, greaterThan(500));
    expect(counter.top, greaterThan(search.bottom));
  });

  testWidgets('quem assistir TV: lados só usuários, ↓ alcança editar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final oldProfiles = profileStore.profiles;
    final oldActive = profileStore.activeId;
    addTearDown(() {
      profileStore.profiles = oldProfiles;
      profileStore.activeId = oldActive;
    });
    profileStore.profiles = const [
      Profile(id: 'um', name: 'Um', emoji: '🦊'),
      Profile(id: 'dois', name: 'Dois', emoji: '🐼'),
    ];
    profileStore.activeId = 'um';
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const ProfilesPage(),
      ),
    );
    await tester.pump();
    // Sem lápis por perfil: editar é um botão separado só.
    expect(find.byTooltip('Editar perfil'), findsNothing);
    expect(find.text('Editar'), findsNothing);
    expect(find.text('Editar perfis'), findsOneWidget);

    bool focused(String text) =>
        Focus.of(tester.element(find.text(text))).hasFocus;

    Focus.of(tester.element(find.text('🦊'))).requestFocus();
    await tester.pump();
    // → vai direto pro próximo usuário, sem passar pelo editar.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focused('🐼'), isTrue);
    // ← volta direto pro usuário anterior.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(focused('🦊'), isTrue);
    // Botão separado liga o modo editar; tocar no perfil edita.
    await tester.tap(find.text('Editar perfis'));
    await tester.pump();
    expect(find.text('Pronto'), findsOneWidget);
    expect(find.text('Toque num perfil para editar.'), findsOneWidget);
  });

  test('perfil infantil: filtro vale em qualquer lista, desconhecido some', () {
    profileStore.profiles = [
      Profile(id: 'kid', name: 'Kid', kid: true, ageCeiling: 10),
    ];
    profileStore.activeId = 'kid';
    final visible = profileVisibleItems(const [
      MediaItem(title: 'Livre', certification: 'L'),
      MediaItem(title: 'Dez', certification: '10'),
      MediaItem(title: 'Adulto', certification: 'TV-MA'),
      MediaItem(title: 'Sem classificação'),
    ]);
    expect(visible.map((i) => i.title), ['Livre', 'Dez']);
  });
}
