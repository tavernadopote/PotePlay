import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const listaUrl =
      'https://ipv4.pluto.tv/api/tn/video/playout/v2/stitch/hls/'
      'channel/abc123/master.m3u8?sid=x&jwt=token-compartilhado';

  test('plutoChannelId reconhece stitcher e ignora o resto', () {
    expect(plutoChannelId(listaUrl), 'abc123');
    expect(plutoChannelId('https://exemplo/canal.m3u8'), isNull);
    expect(plutoChannelId('https://ipv4.pluto.tv/outra/coisa.m3u8'), isNull);
  });

  test('resolveUrl Pluto usa sessão do próprio aparelho', () async {
    var boots = 0;
    final store = ChannelStore(
      MockClient((req) async {
        expect(req.url.host, 'boot.pluto.tv');
        boots++;
        return http.Response(
          jsonEncode({
            'sessionToken': 'token-proprio-$boots',
            'stitcherParams': 'sid=proprio&country=BR',
          }),
          200,
        );
      }),
    );
    const canal = Channel(name: 'Cine', url: listaUrl, tvgId: 'abc123');
    final url = await store.resolveUrl(canal);
    expect(url, contains('/channel/abc123/master.m3u8?'));
    expect(url, contains('sid=proprio'));
    expect(url, contains('jwt=token-proprio-1'));
    expect(url, isNot(contains('token-compartilhado')));
    // Segunda abertura reusa a sessão em cache.
    await store.resolveUrl(canal);
    expect(boots, 1);
    // Reconexão força sessão nova.
    final fresca = await store.plutoOwnSessionUrl(listaUrl, force: true);
    expect(fresca, contains('jwt=token-proprio-2'));
    expect(boots, 2);
  });

  test('sem sessão Pluto, resolveUrl cai pra URL da lista', () async {
    final store = ChannelStore(
      MockClient((_) async => http.Response('erro', 500)),
    );
    const canal = Channel(name: 'Cine', url: listaUrl, tvgId: 'abc123');
    expect(await store.resolveUrl(canal), listaUrl);
  });
}
