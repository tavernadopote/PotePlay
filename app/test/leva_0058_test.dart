// Leva 0.0.58 (Leandro, 19/12/2026): fallback automático em
// queda durante a reprodução mantendo posição, compartilhar
// compacto, filtros de página de conteúdo em pop-up,
// primeira abertura sem usuário fantasma, novo usuário
// polido (círculos, idades numa linha, Simkl em destaque,
// editar reusa a tela, rostinhos masculino/feminino).
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/gestures.dart';
import 'package:poteplay/floating.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    profileStore.profiles = const [Profile(id: 'padrao', name: 'Principal')];
    profileStore.activeId = 'padrao';
    profileStore.needsFirstProfile = false;
  });

  group('fallback mantendo posição', () {
    test('posição zerada pelo erro não apaga onde parou', () {
      expect(
        fallbackResumePosition(
          position: Duration.zero,
          lastPosition: const Duration(minutes: 14),
          errorResumeAt: const Duration(minutes: 13),
        ),
        const Duration(minutes: 14),
      );
      expect(
        fallbackResumePosition(
          explicit: const Duration(minutes: 5),
          position: Duration.zero,
          lastPosition: Duration.zero,
        ),
        const Duration(minutes: 5),
      );
      expect(
        fallbackResumePosition(
          position: Duration.zero,
          lastPosition: Duration.zero,
        ),
        isNull,
      );
    });

    test('travamento VOD só com tocando+carregando+sem avançar', () {
      expect(
        vodStalled(
          opened: true,
          playWhenReady: true,
          buffering: true,
          sinceAdvance: const Duration(seconds: 21),
        ),
        isTrue,
      );
      // Pausa da pessoa não é queda.
      expect(
        vodStalled(
          opened: true,
          playWhenReady: false,
          buffering: true,
          sinceAdvance: const Duration(minutes: 2),
        ),
        isFalse,
      );
      expect(
        vodStalled(
          opened: true,
          playWhenReady: true,
          buffering: false,
          sinceAdvance: const Duration(minutes: 2),
        ),
        isFalse,
      );
    });

    test('pergunta continuar só na abertura, nunca na troca', () {
      // Abertura de verdade sem posição explícita: pode perguntar.
      expect(
        resumePromptAllowed(continuation: false, explicitResume: null),
        isTrue,
      );
      // Troca de fonte/motor/retry é continuação: continuar é
      // óbvio, mesmo se a posição explícita se perder.
      expect(
        resumePromptAllowed(continuation: true, explicitResume: null),
        isFalse,
      );
      expect(
        resumePromptAllowed(
          continuation: true,
          explicitResume: const Duration(minutes: 14),
        ),
        isFalse,
      );
      expect(
        resumePromptAllowed(
          continuation: false,
          explicitResume: const Duration(minutes: 14),
        ),
        isFalse,
      );
    });

    test('troca automática não perde âncora nem acorda o HUD', () {
      final src = File('lib/player.dart').readAsStringSync();
      // Toda reabertura da sessão é continuação.
      expect(src, contains('continuation: true'));
      expect(
        src,
        contains('resumePromptAllowed('),
      );
      // Âncora não limpa no comando play: só a prova limpa.
      expect(
        src,
        contains('comando play aceito'),
      );
      // Timeline não zera na continuação.
      expect(src, contains('_position = at;'));
      // Automática não força controles; manual sim.
      expect(src, contains('if (manual) _controlsVisible = true;'));
      expect(src, contains('if (manual) _poke();'));
    });

    test('fim prematuro é queda, fim de verdade não', () {
      expect(
        completedPrematurely(
          position: const Duration(minutes: 10),
          duration: const Duration(minutes: 24),
        ),
        isTrue,
      );
      expect(
        completedPrematurely(
          position: const Duration(minutes: 23, seconds: 50),
          duration: const Duration(minutes: 24),
        ),
        isFalse,
      );
    });
  });

  group('primeira abertura sem fantasma', () {
    test('zerado pede criar e não persiste placeholder', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ProfileStore();
      await store.load();
      expect(store.needsFirstProfile, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('profiles_v1'), isNull);
      // Fechar e abrir de novo continua pedindo.
      final again = ProfileStore();
      await again.load();
      expect(again.needsFirstProfile, isTrue);
      // Primeiro criado substitui o placeholder e vira padrão.
      final created = await again.create(name: 'Leandro', emoji: '👨🏽');
      expect(created.id, ProfileStore.defaultId);
      expect(again.needsFirstProfile, isFalse);
      expect(again.profiles, hasLength(1));
      expect(again.active.name, 'Leandro');
    });

    test('instalação existente não é interrompida', () async {
      SharedPreferences.setMockInitialValues({
        'profiles_v1': '[{"id":"padrao","name":"Principal"}]',
        'active_profile': 'padrao',
      });
      final store = ProfileStore();
      await store.load();
      expect(store.needsFirstProfile, isFalse);
    });

    testWidgets('tela zerada: sem voltar, sem card fantasma', (tester) async {
      profileStore.needsFirstProfile = true;
      await tester.pumpWidget(const MaterialApp(home: ProfilesPage()));
      await tester.pump();
      expect(find.text('Novo usuário'), findsOneWidget);
      expect(find.text('Importar de outro aparelho'), findsOneWidget);
      expect(find.text('Principal'), findsNothing);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      final popScope = tester.widget<PopScope>(find.byType(PopScope).first);
      expect(popScope.canPop, isFalse);
    });
  });

  group('novo usuário polido', () {
    Future<void> openCreate(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showCreateProfileDialog(context),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    testWidgets('sem título, Simkl acima do nome, círculos', (tester) async {
      await openCreate(tester);
      expect(find.text('Novo usuário'), findsNothing);
      expect(find.text('Criar usuário'), findsOneWidget);
      final simklY = tester
          .getTopLeft(find.byKey(const ValueKey('profile-connect-simkl')))
          .dy;
      final nameY = tester.getTopLeft(find.byType(TextField).first).dy;
      expect(simklY, lessThan(nameY));
      // Ícone em círculo com borda no selecionado.
      final circle = tester.widget<Container>(
        find.byKey(const ValueKey('profile-emoji-🍺')),
      );
      final deco = circle.decoration! as BoxDecoration;
      expect(deco.shape, BoxShape.circle);
      expect((deco.border! as Border).top.width, 3);
    });

    testWidgets('rostinhos: dois base abrem variações idade/cor', (
      tester,
    ) async {
      await openCreate(tester);
      expect(find.text('Masculino'), findsOneWidget);
      expect(find.text('Feminino'), findsOneWidget);
      // Minimizado: variações escondidas.
      expect(find.byKey(const ValueKey('profile-face-👨🏽')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('profile-face-base-m')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('profile-face-👦🏻')), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-face-👨🏽')), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-face-👴🏿')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('profile-face-base-f')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('profile-face-👩🏼')), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-face-👨🏽')), findsNothing);
    });

    testWidgets('idades infantil numa linha só', (tester) async {
      await openCreate(tester);
      await tester.tap(find.text('Infantil'));
      await tester.pumpAndSettle();
      final ys = [
        for (final label in ['Livre', '10', '12', '14', '16'])
          tester.getTopLeft(find.text(label)).dy,
      ];
      expect(ys.toSet(), hasLength(1));
    });

    testWidgets('editar reusa a mesma tela com Salvar', (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showEditProfileDialog(
                    context,
                    const Profile(id: 'padrao', name: 'Principal'),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileEditPage), findsOneWidget);
      expect(find.text('Salvar'), findsOneWidget);
      expect(find.text('Criar usuário'), findsNothing);
      expect(find.text('Editar perfil'), findsNothing);
    });

    test('maioridade da conta Simkl em formatos variados', () {
      final now = DateTime(2026, 12, 19);
      expect(
        SimklApi.parseUserAccountInfo({
          'user': {'name': 'Leo', 'age': 30},
        }, now: now)?.adult,
        isTrue,
      );
      final kid = SimklApi.parseUserAccountInfo({
        'name': 'Criança',
        'birthdate': '2014-06-01',
      }, now: now);
      expect(kid?.age, 12);
      expect(kid?.adult, isFalse);
      expect(
        SimklApi.parseUserAccountInfo({'name': 'Sem idade'})?.adult,
        isNull,
      );
    });
  });

  group('compartilhar compacto', () {
    testWidgets('chip pequeno, sem interruptor', (tester) async {
      var shared = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => ShareWithProfilesChip(
                shared: shared,
                onChanged: (v) => setState(() => shared = v),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Só meu'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      await tester.tap(find.byKey(const ValueKey('share-with-profiles')));
      await tester.pump();
      expect(shared, isTrue);
      expect(find.text('Compartilhado'), findsOneWidget);
    });
  });

  group('página de conteúdo: filtros em pop-up', () {
    test('badge conta filtros fora do padrão', () {
      expect(const TitleListFilters().activeCount, 0);
      expect(
        const TitleListFilters(
          kind: TitleKindFilter.movies,
          localizedOnly: true,
          minYear: 2020,
        ).activeCount,
        3,
      );
    });

    testWidgets('aplicar no pop-up devolve o filtro', (tester) async {
      TitleListFilters? got;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TitleListFiltersBar(
              filters: const TitleListFilters(),
              onChanged: (f) => got = f,
            ),
          ),
        ),
      );
      // Tipo mora na barra de comando e aplica na hora;
      // o painel não duplica Tipo (UI kit 3 camadas).
      await tester.tap(find.text('Filmes').first);
      await tester.pump();
      expect(got?.kind, TitleKindFilter.movies);
      await tester.tap(find.byKey(const ValueKey('content-page-filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar filtros'));
      await tester.pumpAndSettle();
      expect(got, isNotNull);
    });
  });

  group('menu de episódio ancorado no mouse', () {
    testWidgets('clique direito e esquerdo passam o ponto do mouse', (
      tester,
    ) async {
      Offset? tapPoint;
      Offset? menuPoint;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomRight,
              child: SizedBox(
                width: 380,
                height: 400,
                child: DetailEpisodeColumn(
                  episodes: const [
                    EpisodeItem(number: 1, season: 1, title: 'Estreia'),
                  ],
                  watched: const {},
                  busy: const {},
                  loggedIn: false,
                  onTapEpisode: (ep, [point, anchor]) => tapPoint = point,
                  onToggleEpisode: (_) {},
                  onLongPressEpisode: (ep, point) => menuPoint = point,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final ep = find.text('1. Estreia');
      final center = tester.getCenter(ep);
      await tester.tap(ep);
      await tester.pump();
      expect(tapPoint, isNotNull);
      expect((tapPoint! - center).distance, lessThan(2));
      final gesture = await tester.startGesture(
        center,
        buttons: kSecondaryButton,
      );
      await gesture.up();
      await tester.pump();
      expect(menuPoint, isNotNull);
      expect((menuPoint! - center).distance, lessThan(2));
    });

    testWidgets('menu abre perto do ponto, nunca no canto', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Align(
                alignment: Alignment.bottomRight,
                child: TextButton(
                  onPressed: () => showAnchoredOptions<String>(
                    context,
                    anchorPoint: const Offset(700, 520),
                    options: const [
                      AnchoredOption(value: 'a', label: 'Marcar episódio'),
                    ],
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.text('Marcar episódio'));
      expect(rect.left, greaterThan(400));
      expect(rect.top, greaterThan(300));
    });
  });

  group('abertura na tela de perfis', () {
    test('padrão ligada, pergunta só com 2+ usuários', () {
      expect(
        shouldOpenProfilesOnStartup(
          setting: true,
          needsFirstProfile: false,
          profileCount: 2,
        ),
        isTrue,
      );
      expect(
        shouldOpenProfilesOnStartup(
          setting: true,
          needsFirstProfile: false,
          profileCount: 1,
        ),
        isFalse,
      );
      expect(
        shouldOpenProfilesOnStartup(
          setting: false,
          needsFirstProfile: false,
          profileCount: 3,
        ),
        isFalse,
      );
      // Sem usuário: sempre abre a criação, opção não manda.
      expect(
        shouldOpenProfilesOnStartup(
          setting: false,
          needsFirstProfile: true,
          profileCount: 1,
        ),
        isTrue,
      );
      expect(profilesOnStartupNotifier.value, isTrue);
    });
  });
}
