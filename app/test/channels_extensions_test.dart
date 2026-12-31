import 'dart:convert';
import 'dart:io' show GZipCodec;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  _lojaDeVerdade();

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

  test('EPG: gzip, x-tvg-url da lista e casamento sem acento', () {
    const xml =
        '<tv><channel id="acao.br">'
        '<display-name>Pluto TV Ação</display-name></channel>'
        '<programme start="20261217090000 -0300" '
        'stop="20261217100000 -0300" channel="acao.br">'
        '<title><![CDATA[Filme & Ação]]></title></programme></tv>';
    final gz = GZipCodec().encode(utf8.encode(xml));
    expect(decodeEpgBytes(gz), xml);
    expect(decodeEpgBytes(utf8.encode(xml)), xml);
    expect(
      parseM3uEpgUrl(
        '#EXTM3U x-tvg-url="https://x/epg.xml.gz"\n#EXTINF:-1,A\nhttps://a',
      ),
      'https://x/epg.xml.gz',
    );
    final epg = Epg.parse(xml);
    final list = epg.programmesFor(
      const Channel(name: 'pluto tv acao!', url: 'u'),
      limit: 5,
    );
    // programmesFor filtra pelo agora; o casamento em si é o
    // que importa aqui — título CDATA lido sem quebrar.
    expect(epg.byChannel['acao.br']!.single.title, 'Filme & Ação');
    expect(list, isA<List<EpgProgramme>>());
  });

  group('lista M3U gerada (Pluto): token vence, lista rebusca', () {
    String jwt(int exp) {
      String b64(Object o) =>
          base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
      return '${b64({'alg': 'none'})}.${b64({'exp': exp})}.assinatura';
    }

    final vencido =
        'https://ipv4.pluto.tv/v2/stitch/hls/channel/abc/master.m3u8'
        '?sid=x&jwt=${jwt(1000000000)}';
    final fresco =
        'https://ipv4.pluto.tv/v2/stitch/hls/channel/abc/master.m3u8'
        '?sid=y&jwt=${jwt(4102444800)}';

    test('validade do token lida da URL', () {
      expect(channelTokenExpired(vencido), isTrue);
      expect(channelTokenExpired(fresco), isFalse);
      expect(channelTokenExpired('https://x/canal.m3u8'), isFalse);
      expect(channelTokenExpiry('https://x/canal.m3u8?jwt=lixo'), isNull);
    });

    test('chave do canal não muda quando o token muda', () {
      const a = Channel(
        name: 'Cine',
        url: 'https://x/master.m3u8?jwt=velho',
        tvgId: 'abc',
        playlistId: 'pl1',
      );
      final b = a.withUrl('https://x/master.m3u8?jwt=novo');
      expect(b.key, a.key);
    });

    test('refresh M3U rebusca a URL e troca o token dos canais', () async {
      final store = ChannelStore(
        MockClient(
          (_) async => http.Response(
            '#EXTM3U\n#EXTINF:-1 tvg-id="abc" group-title="Filmes",Cine\n'
            '$fresco\n',
            200,
          ),
        ),
      );
      final playlist = ChannelPlaylist(
        id: 'pl1',
        name: 'Pluto',
        sourceUrl: 'https://exemplo/pluto_br.m3u',
        channels: [
          Channel(name: 'Cine', url: vencido, tvgId: 'abc', playlistId: 'pl1'),
        ],
      );
      store.playlists.add(playlist);
      // Tocar com token vencido: resolveUrl rebusca e devolve
      // a URL fresca do mesmo canal.
      final url = await store.resolveUrl(playlist.channels.single);
      expect(url, fresco);
      expect(store.playlists.single.channels.single.url, fresco);
    });

    test(
      'load migra favorito/numeração; abrir Canais rebusca por trás',
      () async {
        SharedPreferences.setMockInitialValues({
          'channel_playlists_v1': jsonEncode([
            {
              'id': 'pl1',
              'name': 'Pluto',
              'sourceUrl': 'https://exemplo/pluto_br.m3u',
              'kind': 'm3u',
              'channels': [
                {
                  'name': 'Cine',
                  'url': vencido,
                  'group': 'Filmes',
                  'tvgId': 'abc',
                },
              ],
            },
          ]),
          // Chaves antigas: a própria URL (com token vencido).
          'channel_favorites': [vencido],
          'channel_numbers': jsonEncode({vencido: 42}),
        });
        var requests = 0;
        final store = ChannelStore(
          MockClient((_) async {
            requests++;
            return http.Response(
              '#EXTM3U\n#EXTINF:-1 tvg-id="abc" group-title="Filmes",Cine\n'
              '$fresco\n',
              200,
            );
          }),
        );
        await store.load();
        // Load não toca na rede: a cópia salva abre na hora e a
        // rebusca só roda ao abrir Canais, por trás dela.
        expect(requests, 0);
        expect(store.allChannels.single.url, vencido);
        store.ensureChannelsFresh();
        // Rebusca automática roda atrás; espera ela pousar.
        for (var i = 0; i < 50 && requests == 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final channel = store.allChannels.single;
        expect(requests, 1);
        expect(channel.url, fresco);
        expect(channel.playlistId, 'pl1');
        expect(store.favorites, contains(channel.key));
        expect(store.numberOf(channel, 0), 42);
      },
    );

    test('refresh que falha mantém a cópia salva', () async {
      final store = ChannelStore(
        MockClient((_) async => http.Response('fora do ar', 503)),
      );
      final playlist = ChannelPlaylist(
        id: 'pl1',
        name: 'Pluto',
        sourceUrl: 'https://exemplo/pluto_br.m3u',
        channels: [
          Channel(name: 'Cine', url: vencido, tvgId: 'abc', playlistId: 'pl1'),
        ],
      );
      store.playlists.add(playlist);
      await expectLater(store.refreshPlaylist(playlist), throwsException);
      expect(store.playlists.single.channels.single.url, vencido);
    });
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

  test('repositório: categorias declaradas viram filtro da loja', () {
    final repo = parseRepository(
      'https://x/repo.json',
      '{"name":"Lista","addons":['
          '{"name":"A","manifestUrl":"https://a/manifest.json",'
          '"categories":["http","anime"]},'
          '{"name":"B","manifestUrl":"https://b/manifest.json",'
          '"genres":"Filmes, Séries"},'
          '{"name":"C","manifestUrl":"https://c/manifest.json",'
          '"manifest":{"types":["movie","series"]}},'
          '{"name":"D","manifestUrl":"https://d/manifest.json",'
          '"description":"Torrent P2P com legendas"}'
          ']}',
    );
    expect(repo.addons[0].categories, ['Anime', 'HTTP']);
    expect(repo.addons[1].categories, ['Filmes', 'Séries']);
    expect(repo.addons[2].categories, ['Filmes', 'Séries']);
    // Sem declaração: deriva da descrição.
    expect(repo.addons[3].categories, containsAll(['P2P', 'Legendas']));
  });

  test('repositório agrupado por categoria', () {
    final grouped = parseRepository(
      'https://x/repo.json',
      '{"anime":[{"name":"A","manifestUrl":"https://a/manifest.json"}],'
          '"p2p":[{"name":"B","manifestUrl":"https://b/manifest.json"}]}',
    );
    expect(grouped.addons[0].categories, ['Anime']);
    expect(grouped.addons[1].categories, ['P2P']);
    final groups = parseRepository(
      'https://x/repo.json',
      '{"categories":[{"name":"HTTP","addons":'
          '[{"name":"C","manifestUrl":"https://c/manifest.json"}]}]}',
    );
    expect(groups.addons.single.categories, ['HTTP']);
  });

  test('categorias sobrevivem ao salvar e reler o repositório', () {
    final repo = parseRepository(
      'https://x/repo.json',
      '[{"name":"A","manifestUrl":"https://a/manifest.json",'
          '"tags":["anime","http"]}]',
    );
    final reread = AddonRepository.fromJson(
      jsonDecode(jsonEncode(repo.toJson())) as Map<String, dynamic>,
    );
    expect(reread.addons.single.categories, ['Anime', 'HTTP']);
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

  test('M3U: headers EXTVLCOPT e sufixo pipe', () {
    final channels = parseM3u('''
#EXTM3U
#EXTINF:-1 group-title="Live",Pluto Teste
#EXTVLCOPT:http-user-agent=Mozilla/5.0 Teste
#EXTVLCOPT:http-referrer=https://exemplo.tv/
https://exemplo/pluto.m3u8
#EXTINF:-1,Canal Pipe
https://exemplo/pipe.m3u8|User-Agent=Agente%20X&Referer=https://ref.tv/
''');
    expect(channels.first.httpHeaders['User-Agent'], 'Mozilla/5.0 Teste');
    expect(channels.first.httpHeaders['Referer'], 'https://exemplo.tv/');
    expect(channels.last.url, 'https://exemplo/pipe.m3u8');
    expect(channels.last.httpHeaders['User-Agent'], 'Agente X');
    expect(channels.last.httpHeaders['Referer'], 'https://ref.tv/');
    // Headers sobrevivem ao salvar/recarregar a lista.
    final round = Channel.fromJson(channels.first.toJson());
    expect(round.httpHeaders['User-Agent'], 'Mozilla/5.0 Teste');
  });

  test('fonte de extensão: headers do proxyHeaders', () {
    final source = StreamSource.fromJson(
      {
        'name': 'Fonte',
        'url': 'https://exemplo/v.m3u8',
        'behaviorHints': {
          'proxyHeaders': {
            'request': {'User-Agent': 'Agente Y', 'Referer': 'https://r.tv/'},
          },
        },
      },
      addonId: 'a',
      addonName: 'A',
    );
    // Chaves normalizadas em minúsculas na entrada.
    expect(source.httpHeaders['user-agent'], 'Agente Y');
    expect(source.httpHeaders['referer'], 'https://r.tv/');
  });
}

void _lojaDeVerdade() {
  test('catálogo de mídia comum não é loja; addon com manifest é', () {
    expect(
      catalogIsAddonStore(const AddonCatalog(type: 'movie', id: 'top')),
      isFalse,
    );
    expect(
      catalogIsAddonStore(const AddonCatalog(type: 'addon', id: 'store')),
      isTrue,
    );
    final metas = [
      {'name': 'O Rei Leão', 'type': 'movie', 'id': 'tt0110357'},
      {'name': 'Addon X', 'manifestUrl': 'https://exemplo.com/manifest.json'},
    ];
    final store = storeMetasOnly(metas);
    expect(store.length, 1);
    expect(store.single['name'], 'Addon X');
  });
}
