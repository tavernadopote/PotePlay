import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/media3_player.dart';
import 'package:poteplay/device.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await appSettings.loadForProfile('padrao');
  });

  group('configurações avançadas', () {
    test('nascem desligadas e ajuste fino não vale sem o interruptor', () {
      expect(appSettings.advancedSettingsEnabled, isFalse);
      expect(appSettings.advancedSettingsVisible, isFalse);
      appSettings.setTvAllowLibmpvFallback(true);
      appSettings.setTvForceHardwareAudio(true);
      // Ligado por baixo, mas sem o interruptor geral não vale:
      // desligar o avançado volta tudo ao padrão simples.
      expect(appSettings.effectiveTvAllowLibmpvFallback, isFalse);
      expect(appSettings.effectiveTvForceHardwareAudio, isFalse);
      expect(currentTvPlayerAdvancedTweaks().allowLibmpvFallback, isFalse);
    });

    test('interruptor ligado faz os ajustes do player valerem', () {
      appSettings.setAdvancedSettingsEnabled(true);
      appSettings.setTvAllowLibmpvFallback(true);
      expect(appSettings.advancedSettingsVisible, isTrue);
      expect(appSettings.effectiveTvAllowLibmpvFallback, isTrue);
      expect(
        media3FallbackToLibmpvAllowed(
          tv: true,
          tweaks: currentTvPlayerAdvancedTweaks(),
        ),
        isTrue,
      );
      // Desligar o geral desliga o efetivo na hora.
      appSettings.setAdvancedSettingsEnabled(false);
      expect(appSettings.effectiveTvAllowLibmpvFallback, isFalse);
    });

    test('perfil infantil nunca vê nem vale, mesmo ligado no adulto', () async {
      appSettings.setAdvancedSettingsEnabled(true);
      appSettings.setTvForceHardwareAudio(true);
      expect(appSettings.effectiveTvForceHardwareAudio, isTrue);
      await appSettings.loadForProfile('crianca', isKid: true);
      expect(appSettings.advancedSettingsVisible, isFalse);
      expect(appSettings.effectiveTvForceHardwareAudio, isFalse);
      expect(currentTvPlayerAdvancedTweaks().forceHardwareAudio, isFalse);
    });

    test('teto da tela vale sem avançado e libera com avançado', () {
      final previous = AppSettings.deviceCapabilities;
      addTearDown(() => AppSettings.deviceCapabilities = previous);
      AppSettings.deviceCapabilities = const DeviceCapabilities(
        videoCodecMaxHeight: {'video/avc': 2048},
        displayWidth: 1920,
        displayHeight: 1080,
      );
      // Preferência salva inclui 4K, mas o efetivo limita.
      expect(appSettings.allowedQualities, contains(SourceQuality.q2160));
      expect(
        appSettings.effectiveAllowedQualities,
        isNot(contains(SourceQuality.q2160)),
      );
      expect(appSettings.qualityLockedByDevice(SourceQuality.q2160), isTrue);
      expect(appSettings.qualityLockedByDevice(SourceQuality.q1080), isFalse);
      appSettings.setAdvancedSettingsEnabled(true);
      expect(
        appSettings.effectiveAllowedQualities,
        contains(SourceQuality.q2160),
      );
      expect(appSettings.qualityLockedByDevice(SourceQuality.q2160), isFalse);
    });

    test('persiste por perfil e perfil novo nasce no padrão', () async {
      appSettings.setAdvancedSettingsEnabled(true);
      appSettings.setTvAllowLibmpvFallback(true);
      // _save é assíncrono; espera gravar antes de reler.
      await Future<void>.delayed(Duration.zero);
      final reloaded = AppSettings();
      await reloaded.loadForProfile('padrao');
      expect(reloaded.advancedSettingsEnabled, isTrue);
      expect(reloaded.tvAllowLibmpvFallback, isTrue);
      final other = AppSettings();
      await other.loadForProfile('outro');
      expect(other.advancedSettingsEnabled, isFalse);
      expect(other.tvAllowLibmpvFallback, isFalse);
    });

    testWidgets('celular: busca visível largura total, chip Avançado e '
        'filtro em linha compacta abaixo', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appSettings.theme(Brightness.dark),
          home: const SettingsPage(),
        ),
      );
      await tester.pump();
      // Sem card grande e sem busca escondida atrás de
      // ícone: o campo nasce visível, ação principal.
      expect(find.text('Configurações avançadas'), findsNothing);
      expect(find.byTooltip('Buscar configurações'), findsNothing);
      final field = find.byType(TvTextField);
      expect(field, findsOneWidget);
      // Largura total da tela (margens laterais só).
      expect(tester.getSize(field).width, greaterThan(340));
      final chip = find.widgetWithText(FilterChip, 'Avançado');
      final filter = find.byTooltip('Só modificadas');
      expect(chip, findsOneWidget);
      expect(filter, findsOneWidget);
      // Chip e filtro na mesma linha compacta, abaixo
      // do campo de busca.
      expect(
        (tester.getCenter(chip).dy - tester.getCenter(filter).dy).abs(),
        lessThan(8),
      );
      expect(
        tester.getCenter(chip).dy,
        greaterThan(tester.getBottomLeft(field).dy),
      );
      // Chip liga o avançado.
      await tester.tap(chip);
      await tester.pump();
      expect(appSettings.advancedSettingsEnabled, isTrue);
      // Busca funciona e limpar esvazia sem recolher.
      await tester.enterText(field, 'legenda');
      await tester.pump();
      await tester.tap(find.byTooltip('Limpar busca'));
      await tester.pump();
      expect(find.byType(TvTextField), findsOneWidget);
      expect(tester.widget<TvTextField>(field).controller!.text, isEmpty);
    });
  });
}
