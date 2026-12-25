import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/app_version.dart';
import 'package:poteplay/main.dart' show cleanSynopsisText;
import 'package:poteplay/settings.dart';

void main() {
  tearDown(() {
    AppSettings.deviceIsTv = false;
    appSettings.layout = LayoutMode.auto;
  });

  test('versão constante bate com pubspec, code crescente', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    // Revisão com letra (0.2.4b): pubspec fica na base
    // numérica, quem sobe é o versionCode.
    final base = appVersion.replaceAll(RegExp(r'[a-c]$'), '');
    expect(pubspec, contains('version: $base+$appVersionCode'));
    expect(appVersionCode, greaterThan(1011));
  });

  test('Android TV em Automático usa layout TV', () {
    AppSettings.deviceIsTv = true;
    appSettings.layout = LayoutMode.auto;
    expect(appSettings.effectiveLayout, LayoutMode.tv);
    expect(appSettings.isTvLayout, isTrue);
  });

  test('escolha manual vence detecção de TV', () {
    AppSettings.deviceIsTv = true;
    appSettings.layout = LayoutMode.pc;
    expect(appSettings.effectiveLayout, LayoutMode.pc);
  });

  test('sinopse limpa HTML cru', () {
    expect(
      cleanSynopsisText('Linha um<br>Linha &amp; dois<p>Fim</p>'),
      'Linha um\nLinha & dois\n\nFim',
    );
    expect(cleanSynopsisText('<b>Sem</b>  tags'), 'Sem tags');
  });

  test('padrões Leva B: volume pareado, horizontal, fechar na Home', () {
    final settings = AppSettings();
    expect(settings.pairVolumeWithDevice, isTrue);
    expect(settings.playerOrientation, PlayerOrientation.landscape);
    expect(settings.closeOnBackAtHome, isTrue);
  });
}
