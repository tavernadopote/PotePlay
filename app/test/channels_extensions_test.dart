import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('parse M3U com logo, grupo, tvg-id e número', () {
    final channels = parseM3u('''
#EXTM3U
#EXTINF:-1 tvg-id="globo.br" tvg-logo="https://x/logo.png" group-title="Abertos" tvg-chno="11",Globo
https://exemplo/globo.m3u8
#EXTINF:-1 group-title="Esporte",Canal Bola
https://exemplo/bola.m3u8
''');
    expect(channels, hasLength(2));
    expect(channels.first.name, 'Globo');
    expect(channels.first.number, 11);
    expect(channels.first.tvgId, 'globo.br');
    expect(channels.first.logo, contains('logo.png'));
    expect(channels.last.group, 'Esporte');
  });

  test('EPG XMLTV: agora e a seguir casando por tvg-id', () {
    final now = DateTime.now();
    String fmt(DateTime d) {
      final u = d.toUtc();
      String p(int v) => v.toString().padLeft(2, '0');
      return '${u.year}${p(u.month)}${p(u.day)}${p(u.hour)}${p(u.minute)}${p(u.second)} +0000';
    }

    final epg = Epg.parse('''
<tv>
<channel id="globo.br"><display-name>Globo</display-name></channel>
<programme start="${fmt(now.subtract(const Duration(minutes: 30)))}" stop="${fmt(now.add(const Duration(minutes: 30)))}" channel="globo.br"><title>Jornal</title></programme>
<programme start="${fmt(now.add(const Duration(minutes: 30)))}" stop="${fmt(now.add(const Duration(minutes: 90)))}" channel="globo.br"><title>Novela</title></programme>
</tv>''');
    final result = epg.nowNext(
      const Channel(name: 'Globo', url: 'u', tvgId: 'globo.br'),
    );
    expect(result.now?.title, 'Jornal');
    expect(result.next?.title, 'Novela');
  });

  test('repositório: formatos lista, objeto e texto', () {
    final list = parseRepository(
      'https://x/repo.json',
      '[{"name":"A","manifestUrl":"https://a/manifest.json"}]',
    );
    expect(list.addons.single.name, 'A');
    final obj = parseRepository(
      'https://x/repo.json',
      '{"name":"Minha lista","addons":[{"name":"B","transportUrl":"https://b/manifest.json","description":"d"}]}',
    );
    expect(obj.name, 'Minha lista');
    expect(obj.addons.single.manifestUrl, 'https://b/manifest.json');
    final text = parseRepository(
      'https://x/repo.txt',
      'https://c/exemplo/manifest.json\n',
    );
    expect(text.addons, hasLength(1));
    expect(
      () => parseRepository('https://x', '{"foo":1}'),
      throwsFormatException,
    );
  });

  test('meta de esporte vira item ao vivo com placar e cores', () {
    final item = mediaItemFromMeta({
      'id': 'jogo-1',
      'type': 'sports',
      'name': 'Time A × Time B',
      'poster': 'https://x/capa.jpg',
      'score': '2 × 1',
      'homeLogo': 'https://x/a.png',
      'awayLogo': 'https://x/b.png',
      'homeColor': '#FF0000',
      'awayColor': '0000FF',
    }, sports: true);
    expect(item.isLive, isTrue);
    expect(item.liveScore, '2 × 1');
    expect(item.homeCrest, contains('a.png'));
    expect(item.homeColor, 0xFFFF0000);
    expect(item.sourceId, 'jogo-1');
    expect(streamIdCandidates(item), ['jogo-1']);
    expect(
      isSportsCatalog(
        const AddonCatalog(type: 'sports', id: 'futebol-ao-vivo'),
      ),
      isTrue,
    );
  });

  test('catálogo na Home é opt-in por perfil, desligado padrão', () async {
    final settings = AppSettings();
    await settings.loadForProfile('padrao');
    expect(settings.homeCatalogs, isEmpty);
    expect(settings.channelPreview, isFalse);
    await settings.setCatalogOnHome('addon1', 'movie', 'top', true);
    expect(settings.catalogOnHome('addon1', 'movie', 'top'), isTrue);
    final other = AppSettings();
    await other.loadForProfile('outro');
    expect(other.catalogOnHome('addon1', 'movie', 'top'), isFalse);
  });

  test('canais: favoritos e número editável persistem', () async {
    final store = ChannelStore();
    await store.load();
    final playlist = await store.addFromText(
      'Teste',
      '#EXTM3U\n#EXTINF:-1,Globo\nhttps://x/globo.m3u8\n',
    );
    final channel = playlist.channels.single;
    await store.toggleFavorite(channel);
    await store.setNumber(channel, 11);
    final reloaded = ChannelStore();
    await reloaded.load();
    expect(reloaded.playlists.single.channels.single.name, 'Globo');
    expect(reloaded.favorites, contains(channel.key));
    expect(reloaded.numberOf(channel, 0), 11);
  });

  test('Xtream: canais com categoria, logo, número e EPG curto base64', () {
    final channels = parseXtreamStreams(
      [
        {
          'stream_id': 42,
          'name': 'Globo HD',
          'stream_icon': 'https://x/globo.png',
          'category_id': '7',
          'epg_channel_id': 'globo.br',
          'num': 11,
        },
      ],
      {'7': 'Abertos'},
      server: 'http://srv:8080',
      username: 'u',
      password: 'p',
      playlistId: 'pl1',
    );
    expect(channels.single.url, 'http://srv:8080/live/u/p/42.m3u8');
    expect(channels.single.group, 'Abertos');
    expect(channels.single.number, 11);
    expect(channels.single.streamId, '42');
    final epg = parseXtreamShortEpg({
      'epg_listings': [
        {'title': base64.encode(utf8.encode('Jornal'))},
        {'title': base64.encode(utf8.encode('Novela'))},
      ],
    });
    expect(epg.now, 'Jornal');
    expect(epg.next, 'Novela');
    expect(normalizeServer('srv:8080/'), 'http://srv:8080');
  });

  test('Stalker: portal normalizado, cmd sem ffmpeg, gêneros', () {
    expect(normalizePortal('http://portal/c/'), 'http://portal');
    expect(stripStalkerCmd('ffmpeg http://x/ch'), 'http://x/ch');
    final channels = parseStalkerChannels(
      [
        {
          'id': '9',
          'name': 'Record',
          'cmd': 'ffmpeg http://localhost/ch/9',
          'logo': '',
          'tv_genre_id': '3',
          'number': '8',
        },
      ],
      playlistId: 'pl2',
      genres: {'3': 'Abertos'},
    );
    expect(channels.single.cmd, 'http://localhost/ch/9');
    expect(channels.single.group, 'Abertos');
    expect(channels.single.number, 8);
    expect(channels.single.logo, isNull);
  });
}
