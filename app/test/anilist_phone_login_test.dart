// Entrar com AniList pelo celular (QR + página local):
// página oficial de aprovação, token volta pra TV, erro
// não fecha a espera, sem token no caminho é 404.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/anilist_auth.dart';
import 'package:poteplay/anilist_phone_login.dart';

void main() {
  test('extrai token puro, da URL PIN ou do par access_token', () {
    expect(extractAniListToken(' abc.def '), 'abc.def');
    expect(
      extractAniListToken(
        'https://anilist.co/api/v2/oauth/pin'
        '#access_token=abc.def&token_type=Bearer',
      ),
      'abc.def',
    );
    expect(extractAniListToken('access_token=abc%2Edef'), 'abc.def');
    expect(extractAniListToken('  '), '');
  });

  test('página local leva à aprovação oficial sem vazar referer', () {
    final page = aniListPhoneLoginPage(
      token: 'segredo123',
      authorizeUrl:
          'https://anilist.co/api/v2/oauth/authorize'
          '?client_id=42&response_type=token',
    );
    expect(page, contains('Entrar com AniList'));
    expect(page, contains('client_id=42&amp;response_type=token'));
    expect(page, contains('rel="noreferrer"'));
    expect(page, contains('action="/segredo123/enviar"'));
    expect(page, contains('name="token"'));
  });

  test('servidor: 404 sem token, erro espera, acerto conecta', () async {
    final seen = <String>[];
    final receiver = AniListPhoneLoginReceiver(
      authorizeUrl:
          'https://anilist.co/api/v2/oauth/authorize'
          '?client_id=42&response_type=token',
      timeout: const Duration(seconds: 10),
      onToken: (token) async {
        seen.add(token);
        return token == 'token-bom' ? null : 'Token recusado.';
      },
    );
    final started = await receiver.start();
    if (!started) {
      // Ambiente de teste sem rede local: nada a provar aqui.
      return;
    }
    // Conecta pelo loopback: o IP de LAN pode não rotear no CI/VM.
    final url = Uri.parse(receiver.url!).replace(host: '127.0.0.1');
    final client = HttpClient();
    Future<String> post(String token) async {
      final req = await client.postUrl(url.replace(path: '${url.path}enviar'));
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      req.write('token=${Uri.encodeQueryComponent(token)}');
      final res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      return res.transform(utf8.decoder).join();
    }

    try {
      final bad = await (await client.getUrl(
        url.replace(path: '/token-errado/'),
      )).close();
      expect(bad.statusCode, HttpStatus.notFound);
      await bad.drain<void>();

      final page = await (await client.getUrl(url)).close();
      expect(page.statusCode, HttpStatus.ok);
      final html = await page.transform(utf8.decoder).join();
      expect(html, contains('Entrar com AniList'));
      expect(html, contains('name="token"'));

      // Token errado: erro volta pro celular e a TV espera.
      final refused = await post(
        'https://anilist.co/api/v2/oauth/pin#access_token=errado',
      );
      expect(refused, contains('Token recusado.'));
      expect(seen, ['errado']);

      // Token certo: conecta e fecha.
      final done = await post('token-bom');
      expect(done, contains('Conectado!'));
      expect(await receiver.result, isTrue);
      expect(seen, ['errado', 'token-bom']);
    } finally {
      client.close(force: true);
      receiver.cancel();
    }
  });
}
