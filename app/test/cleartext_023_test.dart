// ERROR_CODE_IO_CLEARTEXT_NOT_PERMITTED na TCL (Leandro,
// 24/12/2026): fonte HTTP do usuário barrada pelo Android.
// Correção: cleartext liberado pra mídia/extensão, HTTPS
// forçado nos domínios de conta/token.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/extensions.dart';

void main() {
  test('manifest + config de rede: mídia HTTP sim, conta HTTPS', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:usesCleartextTraffic="true"'));
    expect(manifest, contains('@xml/network_security_config'));
    final config = File(
      'android/app/src/main/res/xml/network_security_config.xml',
    ).readAsStringSync();
    expect(config, contains('<base-config cleartextTrafficPermitted="true"'));
    expect(
      config,
      contains('<domain-config cleartextTrafficPermitted="false">'),
    );
    for (final domain in [
      'simkl.com',
      'anilist.co',
      'themoviedb.org',
      'trakt.tv',
      'github.com',
      'real-debrid.com',
    ]) {
      expect(config, contains('>$domain<'), reason: domain);
    }
  });

  test('erro cleartext reconhecido e fonte HTTP identificada', () {
    expect(
      media3CleartextBlocked(
        'Media3 ERROR_CODE_IO_CLEARTEXT_NOT_PERMITTED: Cleartext '
        'HTTP traffic to exemplo.test not permitted',
      ),
      isTrue,
    );
    expect(media3CleartextBlocked('ERROR_CODE_IO_NETWORK'), isFalse);
    const http = StreamSource(
      addonId: 'a',
      addonName: 'A',
      url: 'http://exemplo.test/filme.mkv',
    );
    const https = StreamSource(
      addonId: 'a',
      addonName: 'A',
      url: 'https://exemplo.test/filme.mkv',
    );
    expect(sourceIsCleartextHttp(http), isTrue);
    expect(sourceIsCleartextHttp(https), isFalse);
  });

  test('player pula HTTP irmã e explica a troca de fonte', () {
    final player = File('lib/player.dart').readAsStringSync();
    expect(player, contains('_cleartextDead = true'));
    expect(player, contains('_cleartextDead && sourceIsCleartextHttp'));
    expect(player, contains('troque de fonte, de preferência uma HTTPS'));
  });
}
