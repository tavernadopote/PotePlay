// Faixa etária no Descobrir/busca + auditoria de
// arredondamento (21/12/2026): raio do anel = raio do
// controle em qualquer geometria, sem clipping cortando borda.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/privacy.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaItem _item(String title, String? cert) => MediaItem(
  title: title,
  endpointType: 'anime',
  year: 2024,
  certification: cert,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalBase.clearForTest();
    // Estes testes lembram título adulto de propósito.
    PrivacyGuard.neverRegisterAdult = false;
    profileStore.profiles = const [
      Profile(id: 'adulto', name: 'Adulto', hideAdult: true),
    ];
    profileStore.activeId = 'adulto';
    appSettings.geometry = GeometryPreset.redondo;
  });
  tearDown(() {
    LocalBase.clearForTest();
    appSettings.geometry = GeometryPreset.redondo;
  });

  test('faixa: Livre/10/12/14/16/18 exatas, sem classificação fora', () {
    final items = [
      _item('Livre', 'L'),
      _item('Dez', 'PG'),
      _item('Doze', '12'),
      _item('Quatorze', 'PG-13'),
      _item('Dezesseis', '16'),
      _item('Dezoito', 'Rx'),
      _item('Sem', null),
    ];
    for (final (age, title) in [
      (0, 'Livre'),
      (10, 'Dez'),
      (12, 'Doze'),
      (14, 'Quatorze'),
      (16, 'Dezesseis'),
      (18, 'Dezoito'),
    ]) {
      final f = DiscoverFilters(ageRating: age);
      expect(items.where(f.ageMatches).map((i) => i.title), [title]);
    }
    // R do MAL é 17+: arredonda pra 18 na faixa BR, nunca
    // desce pro teto 16 de perfil infantil.
    expect(
      const DiscoverFilters(ageRating: 18).ageMatches(_item('R', 'R')),
      isTrue,
    );
    expect(
      const DiscoverFilters(ageRating: 16).ageMatches(_item('R', 'R')),
      isFalse,
    );
    expect(const DiscoverFilters().ageMatches(items.last), isTrue);
    expect(const DiscoverFilters(ageRating: 18).isAdultOptIn, isTrue);
    expect(const DiscoverFilters(ageRating: 16).isAdultOptIn, isFalse);
    expect(
      const DiscoverFilters(ageRating: 12).copyWith(clearAgeRating: true),
      const DiscoverFilters(),
    );
  });

  test('base local respeita faixa; 18 é opt-in só do adulto', () async {
    await localBase.remember([
      _item('Livre', 'L'),
      _item('Adulto', 'Rx'),
      _item('Sem', null),
    ]);
    final livre = await localBase.browse(
      const DiscoverFilters(type: 'anime', ageRating: 0),
    );
    expect(livre.map((i) => i.title), ['Livre']);
    final adult = await localBase.browse(
      const DiscoverFilters(type: 'anime', ageRating: 18),
    );
    expect(adult.map((i) => i.title), ['Adulto']);
    // Adulto com ocultar-adulto: faixa 18 escolhida mostra.
    expect(profileVisibleItems(adult, explicitAdultOptIn: true), hasLength(1));
    expect(profileVisibleItems(adult), isEmpty);
    // Infantil: nem opt-in abre.
    profileStore.profiles = const [
      Profile(id: 'kid', name: 'Kid', kid: true, ageCeiling: 12),
    ];
    profileStore.activeId = 'kid';
    expect(profileVisibleItems(adult, explicitAdultOptIn: true), isEmpty);
  });

  testWidgets('painel: infantil só vê faixa até o teto', (tester) async {
    profileStore.profiles = const [
      Profile(id: 'kid', name: 'Kid', kid: true, ageCeiling: 12),
    ];
    profileStore.activeId = 'kid';
    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DiscoverPage())),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Mais filtros'));
    await tester.pump(const Duration(milliseconds: 300));
    // Painel novo é mais alto: faixa fica abaixo da dobra,
    // rola até ela antes de abrir o menu.
    await tester.ensureVisible(find.text('Qualquer faixa'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Qualquer faixa'));
    // Menu do dropdown: pump curto; pumpAndSettle avança
    // timers da página e fecha o menu antes da asserção.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Livre'), findsWidgets);
    expect(find.text('12 anos'), findsWidgets);
    expect(find.text('14 anos'), findsNothing);
    expect(find.text('18 anos'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('geometria: escala tem teto e pílula respeita quadrado', () {
    expect(GeometryPreset.redondo.scale(24), 32);
    expect(GeometryPreset.redondo.scale(999), 999);
    expect(GeometryPreset.quadrado.scale(999), 0);
    expect(GeometryPreset.suave.scale(20), 12);
    for (final g in GeometryPreset.values) {
      final r = g.radii;
      expect(r.panel, lessThanOrEqualTo(32), reason: g.name);
      expect(r.field, lessThanOrEqualTo(r.panel), reason: g.name);
    }
  });

  testWidgets('moldura não recorta filho de raio maior', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TvFocusFrame(
            radius: 8,
            child: SizedBox(width: 120, height: 40, child: Text('chip')),
          ),
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(TvFocusFrame),
        matching: find.byType(ClipRRect),
      ),
      findsNothing,
    );
  });
}
