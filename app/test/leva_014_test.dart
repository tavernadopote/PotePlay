// Leva 0.1.4 (21/12/2026): sombras, grade compacta, lista
// detalhada, popup episódio, normalização, changelog.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/app_version.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/update_check.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.contentViewMode = ContentViewMode.confortavel;
    appSettings.cardShadows = true;
    appSettings.layout = LayoutMode.phone;
  });
  tearDown(() {
    appSettings.contentViewMode = ContentViewMode.confortavel;
    appSettings.layout = LayoutMode.auto;
  });

  test('settings novas persistem e exportam', () async {
    final s = AppSettings();
    await s.loadForProfile('padrao');
    expect(s.cardShadows, isTrue);
    expect(s.contentViewMode, ContentViewMode.confortavel);
    expect(s.episodeTapOpensMenu, isFalse);
    expect(s.volumeNormalization, isFalse);
    s.setContentViewMode(ContentViewMode.compacta);
    s.setCardShadows(false);
    final exported = s.toTransferJson();
    expect(exported['content_view_mode'], 'compacta');
    expect(exported['card_shadows'], isFalse);
    expect(
      AppSettings.profileSettingKeys,
      containsAll([
        'card_shadows',
        'content_view_mode',
        'episode_tap_menu',
        'volume_normalization',
      ]),
    );
  });

  test('changelog marca versão atual', () {
    const r = ReleaseChangelog(
      version: appVersion,
      unstable: true,
      notes: 'x',
      pageUrl: '',
    );
    expect(r.isCurrent, isTrue);
    const old = ReleaseChangelog(
      version: '0.0.1',
      unstable: false,
      notes: '',
      pageUrl: '',
    );
    expect(old.isCurrent, isFalse);
  });

  test('stripHtml limpa sinopse', () {
    expect(stripHtml('<p>Olá <b>mundo</b></p>'), 'Olá mundo');
  });

  testWidgets('grade compacta: título dentro da capa', (tester) async {
    appSettings.contentViewMode = ContentViewMode.compacta;
    final items = [
      const MediaItem(
        title: 'Titulo Compacto Teste',
        endpointType: 'movies',
        simklId: 1,
        year: 2024,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: PosterGrid(items: items))),
    );
    await tester.pump();
    expect(find.text('Titulo Compacto Teste'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lista detalhada: linhas com informações', (tester) async {
    appSettings.contentViewMode = ContentViewMode.lista;
    final items = [
      const MediaItem(
        title: 'Titulo Lista Teste',
        endpointType: 'tv',
        simklId: 2,
        year: 2023,
        rating: 8.5,
        overview: '<p>Sinopse <b>boa</b></p>',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: PosterGrid(items: items))),
    );
    await tester.pump();
    expect(find.byType(DetailedListTile), findsOneWidget);
    expect(find.textContaining('Sinopse boa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('auditoria controle: grade focável só com setas/OK', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.tv;
    final node = FocusNode();
    addTearDown(node.dispose);
    final items = [
      const MediaItem(title: 'Um', endpointType: 'movies', simklId: 1),
      const MediaItem(title: 'Dois', endpointType: 'movies', simklId: 2),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PosterGrid(items: items, firstFocusNode: node)),
      ),
    );
    await tester.pump();
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);
  });
}
