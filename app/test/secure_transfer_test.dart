import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/secure_transfer.dart';
import 'package:poteplay/tv_add_extension.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';

void main() {
  test('ChaCha20 vetor RFC 8439', () {
    final key = List.generate(32, (i) => i);
    final nonce = [0, 0, 0, 0, 0, 0, 0, 0x4a, 0, 0, 0, 0];
    final plain = utf8.encode(
      "Ladies and Gentlemen of the class of '99: If I could offer you "
      'only one tip for the future, sunscreen would be it.',
    );
    final cipher = chacha20Crypt(plain, key: key, nonce: nonce, counter: 1);
    expect(
      cipher.take(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      '6e2e359a2568f98041ba0728dd0d6981',
    );
  });

  test('envelope cifra, decifra e recusa adulteração/chave errada', () {
    final key = List.generate(32, (i) => 255 - i);
    final envelope = encryptSecureTransfer('segredo', key);
    expect(envelope, isNot(contains('segredo')));
    expect(decryptSecureTransfer(envelope, key), 'segredo');
    final tampered = envelope.replaceFirst('"cipher":"', '"cipher":"A');
    expect(() => decryptSecureTransfer(tampered, key), throwsFormatException);
    expect(
      () => decryptSecureTransfer(envelope, List.filled(32, 1)),
      throwsFormatException,
    );
  });

  test('link só aceita IP privado e chave de 32 bytes', () {
    final link = SecureTransferLink(
      host: '192.168.1.20',
      port: 1234,
      key: List.filled(32, 7),
      code: '123456',
      scannerSends: true,
    );
    final parsed = SecureTransferLink.tryParse(link.encode());
    expect(parsed?.host, '192.168.1.20');
    expect(parsed?.scannerSends, isTrue);
    expect(
      SecureTransferLink.tryParse(
        link.encode().replaceFirst('192.168.1.20', '8.8.8.8'),
      ),
      isNull,
    );
  });

  test('candidatos LAN: físico antes de virtual/VPN', () {
    expect(
      rankLanIpv4Candidates([
        (interfaceName: 'docker0', address: '172.17.0.1'),
        (interfaceName: 'ztabc', address: '10.147.0.2'),
        (interfaceName: 'wlp2s0', address: '192.168.0.12'),
        (interfaceName: 'enp3s0', address: '192.168.0.20'),
        (interfaceName: 'wlp2s0', address: '192.168.0.12'),
        (interfaceName: 'lo', address: '127.0.0.1'),
      ]),
      ['192.168.0.12', '192.168.0.20', '10.147.0.2', '172.17.0.1'],
    );
  });

  test('link leva endereços alternativos e recusa público neles', () {
    final link = SecureTransferLink(
      host: '192.168.0.12',
      alternateHosts: const ['10.0.0.5'],
      port: 1234,
      key: List.filled(32, 7),
      code: '123456',
      scannerSends: true,
    );
    expect(SecureTransferLink.tryParse(link.encode())?.hosts, [
      '192.168.0.12',
      '10.0.0.5',
    ]);
    expect(
      SecureTransferLink.tryParse(
        link.encode().replaceFirst('10.0.0.5', '8.8.8.8'),
      ),
      isNull,
    );
  });

  test('timeout/recusa vira diagnóstico amigável, sem exceção crua', () async {
    final client = SecureTransferClient(
      SecureTransferLink(
        host: '127.0.0.1',
        port: 1,
        key: List.filled(32, 7),
        code: '123456',
        scannerSends: true,
      ),
    );
    await expectLater(
      client.claim(),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          allOf(contains('firewall'), isNot(contains('SocketException'))),
        ),
      ),
    );
  });

  test('sessão local: claim, confirmação, payload uma vez', () async {
    final server = SecureTransferServer(
      role: SecureTransferServerRole.sender,
      payloadEnvelope: 'envelope-cifrado',
    );
    addTearDown(server.dispose);
    expect(await server.start(hostOverride: '127.0.0.1'), isTrue);
    final client = SecureTransferClient(server.link!);
    await client.claim();
    expect(server.state, SecureTransferState.claimed);
    await expectLater(client.fetchEnvelope(), throwsFormatException);
    server.approve();
    expect(await client.fetchEnvelope(), 'envelope-cifrado');
    await expectLater(client.fetchEnvelope(), throwsFormatException);
  });

  test('payload leva logins e aplica no perfil de mesmo nome', () async {
    SharedPreferences.setMockInitialValues({
      'profiles_v1': jsonEncode([
        {'id': 'padrao', 'name': 'Leandro', 'emoji': '🍺', 'kid': false},
      ]),
      'active_profile': 'padrao',
      'simkl_access_token': 'access',
      'simkl_refresh_token': 'refresh',
      'anilist_token': 'anilist',
      'tmdb_api_key': 'tmdb',
    });
    final store = ProfileStore();
    await store.load();
    final settings = AppSettings();
    final payload = await buildSecureTransferPayload(
      profileStore: store,
      settings: settings,
    );
    final text = jsonEncode(payload);
    expect(previewSecureTransfer(text).logins, contains('Simkl (Leandro)'));
    SharedPreferences.setMockInitialValues({
      'profiles_v1': jsonEncode([
        {'id': 'padrao', 'name': 'Leandro', 'emoji': '🍺', 'kid': false},
      ]),
      'active_profile': 'padrao',
    });
    final target = ProfileStore();
    await target.load();
    await applySecureTransferPayload(
      text,
      profileStore: target,
      settings: AppSettings(),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('simkl_refresh_token'), 'refresh');
    expect(prefs.getString('anilist_token'), 'anilist');
    expect(prefs.getString('tmdb_api_key'), 'tmdb');
  });

  test('manual sob QR: código, uso único e confirmação antes da prévia', () async {
    final server = SecureTransferServer(
      role: SecureTransferServerRole.receiver,
    );
    addTearDown(server.dispose);
    expect(await server.start(hostOverride: '127.0.0.1'), isTrue);
    final base = server.link!.manualAddress;
    expect(base, startsWith('http://127.0.0.1:'));
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    Future<(int, String)> request(
      String method,
      String path, [
      Map<String, String>? form,
    ]) async {
      final req = await client.openUrl(method, Uri.parse('$base$path'));
      if (form != null) {
        req.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
          charset: 'utf-8',
        );
        req.write(
          form.entries
              .map(
                (e) =>
                    '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
              )
              .join('&'),
        );
      }
      final res = await req.close();
      return (res.statusCode, await utf8.decoder.bind(res).join());
    }

    final page = await request('GET', '/');
    expect(page.$1, HttpStatus.ok);
    expect(page.$2, contains('Código de confirmação'));
    expect(page.$2, contains('cole o conteúdo do arquivo'));
    expect(page.$2, contains('expira'));

    const config =
        '{'
        '"format":"poteplay-config","version":1,'
        '"profiles":[{"name":"Leandro","emoji":"x","kid":false,'
        '"hideAdult":true,"settings":{}}],'
        '"extensions":[],"channelLists":[]}';
    final wrong = await request('POST', '/manual', {
      'code': server.link!.code == '000000' ? '111111' : '000000',
      'config': config,
    });
    expect(wrong.$1, HttpStatus.forbidden);
    expect(server.state, SecureTransferState.waiting);
    expect(server.manualClaim, isFalse);

    final sent = await request('POST', '/manual', {
      'code': server.link!.code,
      'config': config,
    });
    expect(sent.$1, HttpStatus.ok);
    expect(sent.$2, contains('Nada foi importado ainda'));
    expect(server.state, SecureTransferState.claimed);
    expect(server.manualClaim, isTrue);
    expect(server.payloadEnvelope, isNull);

    final again = await request('POST', '/manual', {
      'code': server.link!.code,
      'config': config,
    });
    expect(again.$1, HttpStatus.conflict);

    server.approve();
    expect(server.state, SecureTransferState.done);
    final payload = decryptSecureTransfer(
      server.payloadEnvelope!,
      server.link!.key,
    );
    final preview = previewSecureTransfer(payload);
    expect(preview.profiles, ['Leandro']);
    expect(preview.logins, isEmpty);
  });

  test(
    'primeira tela: importar substitui placeholder e pula criação',
    () async {
      SharedPreferences.setMockInitialValues({
        'simkl_refresh_token': 'refresh',
      });
      final store = ProfileStore();
      await store.load();
      expect(store.needsFirstProfile, isTrue);
      final payload = jsonEncode({
        'format': secureTransferFormat,
        'version': secureTransferVersion,
        'config': {
          'format': 'poteplay-config',
          'version': 1,
          'profiles': [
            {
              'name': 'Leandro',
              'emoji': 'x',
              'kid': false,
              'hideAdult': true,
              'settings': <String, dynamic>{},
            },
            {
              'name': 'Família',
              'emoji': 'y',
              'kid': false,
              'hideAdult': true,
              'settings': <String, dynamic>{},
            },
          ],
          'extensions': [],
          'channelLists': [],
        },
        'profileSecrets': {
          'Leandro': {'simkl_refresh_token': 'refresh'},
        },
        'globalSecrets': <String, dynamic>{},
      });
      await applySecureTransferPayload(
        payload,
        profileStore: store,
        settings: AppSettings(),
      );
      expect(store.needsFirstProfile, isFalse);
      expect(store.profiles.map((p) => p.name), ['Leandro', 'Família']);
      expect(store.active.name, 'Leandro');
      expect(store.active.id, ProfileStore.defaultId);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('simkl_refresh_token'), 'refresh');
    },
  );
}
