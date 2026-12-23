import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/media3_player.dart';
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

    test('perfil infantil nunca vê nem vale, mesmo ligado no adulto',
        () async {
      appSettings.setAdvancedSettingsEnabled(true);
      appSettings.setTvForceHardwareAudio(true);
      expect(appSettings.effectiveTvForceHardwareAudio, isTrue);
      await appSettings.loadForProfile('crianca', isKid: true);
      expect(appSettings.advancedSettingsVisible, isFalse);
      expect(appSettings.effectiveTvForceHardwareAudio, isFalse);
      expect(currentTvPlayerAdvancedTweaks().forceHardwareAudio, isFalse);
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
  });
}
