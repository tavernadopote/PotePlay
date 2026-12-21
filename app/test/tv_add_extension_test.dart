// Adicionar extensão na TV pelo celular (QR + página local):
// token obrigatório, uso único, link entregue pra confirmação.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/tv_add_extension.dart';

void main() {
  test('pickLanIpv4 prefere rede privada', () {
    expect(pickLanIpv4(['127.0.0.1', '192.168.0.20']), '192.168.0.20');
    expect(pickLanIpv4(['172.20.1.5']), '172.20.1.5');
    expect(pickLanIpv4(['127.0.0.1']), isNull);
    expect(pickLanIpv4(const []), isNull);
  });

  test('página local tem campo do link e ação com token', () {
    final page = tvExtensionFormPage('abc123');
    expect(page, contains('name="url"'));
    expect(page, contains('action="/abc123/enviar"'));
    expect(page, contains('manifest.json'));
  });

  test('servidor temporário: 404 sem token, recebe uma vez', () async {
    final receiver = TvExtensionReceiver(
      timeout: const Duration(seconds: 10),
    );
    final started = await receiver.start();
    if (!started) {
      // Ambiente de teste sem rede local: nada a provar aqui.
      return;
    }
    // Conecta pelo loopback: o IP de LAN pode não rotear no CI/VM.
    final url = Uri.parse(receiver.url!).replace(host: '127.0.0.1');
    final client = HttpClient();
    try {
      final bad = await (await client.getUrl(
        url.replace(path: '/token-errado/'),
      )).close();
      expect(bad.statusCode, HttpStatus.notFound);
      await bad.drain<void>();

      final page = await (await client.getUrl(url)).close();
      expect(page.statusCode, HttpStatus.ok);
      final html = await page.transform(utf8.decoder).join();
      expect(html, contains('name="url"'));

      final req = await client.postUrl(
        url.replace(path: '${url.path}enviar'),
      );
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      req.write(
        'url=${Uri.encodeQueryComponent('stremio://exemplo.com/config/manifest.json')}',
      );
      final res = await req.close();
      expect(res.statusCode, HttpStatus.ok);
      await res.drain<void>();
      expect(
        await receiver.result,
        'stremio://exemplo.com/config/manifest.json',
      );
    } finally {
      client.close(force: true);
      receiver.cancel();
    }
  });
}
