import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('lookupExact não devolve fonte do episódio anterior', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = LastSourceCache();
    final item = MediaItem(
      simklId: 1,
      title: 'Anime',
      endpointType: 'anime',
    );
    const ep1 = EpisodeItem(number: 1);
    const ep2 = EpisodeItem(number: 2);
    await cache.rememberFor(
      item,
      StreamSource(
        addonId: 'a',
        addonName: 'A',
        name: '1080p',
        title: 'ep1',
        url: 'https://example.com/ep1.mp4',
      ),
      episode: ep1,
    );
    expect(cache.lookupFor(item, episode: ep2), isNotNull);
    expect(cache.lookupExact(item, episode: ep2), isNull);
    expect(cache.lookupExact(item, episode: ep1), isNotNull);
  });

  test('sessão ociosa TV: tempo, desligado, 1 usuário, fora da TV', () {
    const now = 100000000;
    bool check({
      bool isTv = true,
      int minutes = 60,
      int profiles = 2,
      int? last = now - 61 * 60 * 1000,
    }) => shouldReopenProfilesAfterIdle(
      isTv: isTv,
      minutes: minutes,
      profileCount: profiles,
      lastBackgroundMs: last,
      nowMs: now,
    );
    expect(check(), isTrue);
    expect(check(last: now - 59 * 60 * 1000), isFalse);
    expect(check(minutes: 0), isFalse);
    expect(check(profiles: 1), isFalse);
    expect(check(isTv: false), isFalse);
    expect(check(last: null), isFalse);
  });

  testWidgets('TextField TV: lados atravessam, OK edita, voltar sai da edição',
      (tester) async {
    appSettings.layout = LayoutMode.tv;
    addTearDown(() => appSettings.layout = LayoutMode.auto);
    final controller = TextEditingController(text: 'abc');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              Expanded(child: TvTextField(controller: controller)),
              TextButton(onPressed: () {}, child: const Text('Filtro')),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TvTextField));
    await tester.pump();
    // Tap na TV entra em edição; voltar fecha edição sem sair.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump();
    // Sem texto de dica; fora de edição o campo é só leitura.
    expect(find.text('OK para editar'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    // Seta direita em navegação alcança o filtro ao lado.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    final focus = FocusManager.instance.primaryFocus;
    expect(focus?.context?.widget, isNot(isA<EditableText>()));
    // Volta pro campo em navegação e OK entra em edição.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('OK para editar'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('OK para editar'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    // Voltar sai da edição e pousa de novo no campo.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump();
    expect(find.text('OK para editar'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
  });

  testWidgets('TvSafeSlider TV não altera navegando', (tester) async {
    appSettings.layout = LayoutMode.tv;
    addTearDown(() => appSettings.layout = LayoutMode.auto);
    var value = 1.0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TvSafeSlider(
              value: value,
              min: 0.8,
              max: 1.4,
              divisions: 12,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TvSafeSlider));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(value, 1.0);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    // Rascunho: só aplica no OK (performance na TV).
    expect(value, 1.0);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(value, greaterThan(1.0));
  });
}
