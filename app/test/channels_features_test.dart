import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/settings.dart';

Channel _channel(
  String name, {
  String playlistId = 'p1',
  String? url,
  String? catchupSource,
  int? catchupDays,
  String? catchupType,
  String? streamId,
}) => Channel(
  name: name,
  url: url ?? 'https://exemplo/${name.toLowerCase()}.m3u8',
  playlistId: playlistId,
  tvgId: '${name.toLowerCase()}.br',
  catchupSource: catchupSource,
  catchupDays: catchupDays,
  catchupType: catchupType,
  streamId: streamId,
);

EpgProgramme _program(DateTime start, DateTime stop) =>
    EpgProgramme(channelId: 'x.br', start: start, stop: stop, title: 'Prog');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('canais recentes', () {
    test('ordem, sem duplicar, teto de 20 e resolução nas listas', () async {
      final store = ChannelStore();
      final channels = [for (var i = 0; i < 25; i++) _channel('Canal$i')];
      store.playlists.add(
        ChannelPlaylist(id: 'p1', name: 'Lista', channels: channels),
      );
      for (final c in channels) {
        await store.recordRecentChannel(c);
      }
      expect(store.recentChannels, hasLength(ChannelStore.maxRecentChannels));
      expect(store.recentChannels.first.name, 'Canal24');
      expect(store.recentChannels.last.name, 'Canal5');
      // Reassistir sobe pro topo sem duplicar.
      await store.recordRecentChannel(channels[10]);
      expect(store.recentChannels.first.name, 'Canal10');
      expect(
        store.recentChannelKeys.where((k) => k == channels[10].key),
        hasLength(1),
      );
      // Chave estável: URL com token novo continua o mesmo recente.
      final fresh = channels[10].withUrl('https://exemplo/novo.m3u8?jwt=x');
      expect(fresh.key, channels[10].key);
    });

    test('persiste e recarrega; remover lista limpa os dela', () async {
      final store = ChannelStore();
      final a = _channel('A');
      final b = _channel('B', playlistId: 'p2');
      store.playlists.addAll([
        ChannelPlaylist(id: 'p1', name: 'Um', channels: [a]),
        ChannelPlaylist(id: 'p2', name: 'Dois', channels: [b]),
      ]);
      await store.recordRecentChannel(a);
      await store.recordRecentChannel(b);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('channel_recents_v1'), [b.key, a.key]);

      final reloaded = ChannelStore();
      await reloaded.load();
      expect(reloaded.recentChannelKeys, [b.key, a.key]);
      // Sem as listas carregadas, nada resolve (mas a chave fica).
      expect(reloaded.recentChannels, isEmpty);

      await store.removePlaylist(store.playlists.first);
      expect(store.recentChannelKeys, [b.key]);
      expect(prefs.getStringList('channel_recents_v1'), [b.key]);

      await store.clearRecentChannels();
      expect(store.recentChannels, isEmpty);
      expect(prefs.getStringList('channel_recents_v1'), isEmpty);
    });
  });

  group('limite de conexões (local do app)', () {
    test('padrão 1, clamp 1–4 e persistência', () async {
      final store = ChannelStore();
      expect(store.connectionLimit, 1);
      await store.setConnectionLimit(0);
      expect(store.connectionLimit, 1);
      await store.setConnectionLimit(9);
      expect(store.connectionLimit, 4);
      await store.setConnectionLimit(2);
      final reloaded = ChannelStore();
      await reloaded.load();
      expect(reloaded.connectionLimit, 2);
    });

    test('acquire/release: vaga, idempotência e baixar o limite', () async {
      final store = ChannelStore();
      final first = store.tryAcquireChannelSession();
      expect(first, isNotNull);
      expect(store.activeChannelSessions, 1);
      expect(store.hasFreeChannelSession, isFalse);
      expect(store.tryAcquireChannelSession(), isNull);

      first!.release();
      first.release(); // idempotente: não rouba vaga de ninguém
      expect(store.activeChannelSessions, 0);
      expect(first.isActive, isFalse);

      await store.setConnectionLimit(2);
      final a = store.tryAcquireChannelSession();
      final b = store.tryAcquireChannelSession();
      expect(a, isNotNull);
      expect(b, isNotNull);
      expect(store.tryAcquireChannelSession(), isNull);
      // Baixar o limite não fecha sessão aberta, só bloqueia nova.
      await store.setConnectionLimit(1);
      a!.release();
      expect(store.tryAcquireChannelSession(), isNull);
      b!.release();
      expect(store.tryAcquireChannelSession(), isNotNull);
    });
  });

  group('catch-up: parse M3U', () {
    test('catchup-source/days/type e variantes do catchup=', () {
      final channels = parseM3u('''
#EXTM3U
#EXTINF:-1 tvg-id="a.br" catchup="default" catchup-days="3" catchup-source="http://h/a?utc=\${start}",A
http://h/a.m3u8
#EXTINF:-1 catchup="7",B
http://h/b.m3u8
#EXTINF:-1 catchup-type="flussonic" tvg-rec="2",C
http://h/c/index.m3u8
#EXTINF:-1,D
http://h/d.m3u8
''');
      expect(channels[0].catchupType, 'default');
      expect(channels[0].catchupDays, 3);
      expect(channels[0].catchupSource, contains(r'${start}'));
      expect(channels[1].catchupDays, 7);
      expect(channels[1].catchupType, isNull);
      expect(channels[2].catchupType, 'flussonic');
      expect(channels[2].catchupDays, 2);
      expect(channels[3].catchupDays, isNull);
      expect(supportsCatchup(channels[3]), isFalse);
    });

    test('campos sobrevivem a JSON e withUrl', () {
      final c = _channel(
        'A',
        catchupSource: 'http://h/?utc={utc}',
        catchupDays: 3,
        catchupType: 'default',
      );
      final back = Channel.fromJson(c.toJson());
      expect(back.catchupSource, c.catchupSource);
      expect(back.catchupDays, 3);
      expect(back.catchupType, 'default');
      expect(c.withUrl('http://h/novo').catchupDays, 3);
    });
  });

  group('catch-up: URL', () {
    final now = DateTime(2026, 12, 17, 15);
    final past = _program(
      DateTime(2026, 12, 17, 12),
      DateTime(2026, 12, 17, 13, 30),
    );
    int epoch(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

    test('template M3U: placeholders epoch e formatados', () {
      final c = _channel(
        'A',
        catchupDays: 3,
        catchupSource: r'http://h/a/${start}/${end}/${duration}?utc={utc}&utcend={utcend}&lutc={lutc}&ts=${timestamp}',
      );
      expect(
        catchupUrlFor(c, past, now: now),
        'http://h/a/${epoch(past.start)}/${epoch(past.stop)}/5400'
        '?utc=${epoch(past.start)}&utcend=${epoch(past.stop)}'
        '&lutc=${epoch(now)}&ts=${epoch(past.start)}',
      );
      final formatted = _channel(
        'A',
        catchupSource: r'http://h/a/${start:Y-m-d:H-i}/${end:%Y%m%d%H%M%S}',
      );
      expect(
        catchupUrlFor(formatted, past, now: now),
        'http://h/a/2026-12-17:12-00/20261217133000',
      );
    });

    test('Xtream timeshift a partir da URL ao vivo', () {
      final c = _channel(
        'A',
        url: 'http://servidor:8080/live/usuario/senha/123.m3u8',
        streamId: '123',
        catchupDays: 7,
        catchupType: 'xtream',
      );
      // 90 min exatos; início no horário local da grade.
      expect(
        catchupUrlFor(c, past, now: now),
        'http://servidor:8080/timeshift/usuario/senha/90/'
        '2026-12-17:12-00/123.ts',
      );
      // Variante sem /live/ (M3U exportada do painel), duração
      // quebrada arredonda pra cima.
      final m3u = _channel(
        'B',
        url: 'http://servidor:8080/usuario/senha/45.ts',
        catchupDays: 2,
      );
      final odd = _program(
        DateTime(2026, 12, 17, 12),
        DateTime(2026, 12, 17, 12, 30, 20),
      );
      expect(
        catchupUrlFor(m3u, odd, now: now),
        'http://servidor:8080/timeshift/usuario/senha/31/'
        '2026-12-17:12-00/45.ts',
      );
    });

    test('append genérico, flussonic e programa no ar', () {
      final append = _channel(
        'A',
        url: 'http://h/a.m3u8?token=x',
        catchupType: 'append',
      );
      final url = catchupUrlFor(append, past, now: now)!;
      expect(url, contains('token=x'));
      expect(url, contains('utc=${epoch(past.start)}'));
      expect(url, contains('lutc=${epoch(now)}'));

      final flussonic = _channel(
        'B',
        url: 'http://h/canal/index.m3u8',
        catchupType: 'flussonic',
      );
      expect(
        catchupUrlFor(flussonic, past, now: now),
        'http://h/canal/index-${epoch(past.start)}-5400.m3u8',
      );

      // No ar: voltar ao início, fim cortado no agora (60 min).
      final live = _program(
        DateTime(2026, 12, 17, 14),
        DateTime(2026, 12, 17, 16),
      );
      final xtream = _channel(
        'C',
        url: 'http://h/live/u/p/9.m3u8',
        catchupType: 'xtream',
      );
      expect(
        catchupUrlFor(xtream, live, now: now),
        'http://h/timeshift/u/p/60/2026-12-17:14-00/9.ts',
      );
    });

    test('sem declaração, futuro, fora da janela e vod: null', () {
      final plain = _channel(
        'A',
        url: 'http://h/live/u/p/9.m3u8',
        streamId: '9',
      );
      expect(supportsCatchup(plain), isFalse);
      expect(catchupUrlFor(plain, past, now: now), isNull);

      final declared = _channel('B', catchupDays: 1);
      final future = _program(
        DateTime(2026, 12, 17, 16),
        DateTime(2026, 12, 17, 17),
      );
      expect(catchupUrlFor(declared, future, now: now), isNull);
      final old = _program(
        DateTime(2026, 12, 15, 12),
        DateTime(2026, 12, 15, 13),
      );
      expect(catchupUrlFor(declared, old, now: now), isNull);
      expect(supportsCatchup(declared, program: old, now: now), isFalse);
      expect(supportsCatchup(declared, program: past, now: now), isTrue);

      final vod = _channel('C', catchupType: 'vod', catchupDays: 3);
      expect(supportsCatchup(vod), isFalse);
      expect(catchupUrlFor(vod, past, now: now), isNull);
    });

    test('Xtream: tv_archive liga, sem arquivo não promete', () {
      final channels = parseXtreamStreams(
        [
          {
            'stream_id': 10,
            'name': 'Com arquivo',
            'category_id': '1',
            'tv_archive': 1,
            'tv_archive_duration': 5,
          },
          {
            'stream_id': 11,
            'name': 'Sem arquivo',
            'category_id': '1',
            'tv_archive': 0,
            'tv_archive_duration': 5,
          },
          {
            'stream_id': 12,
            'name': 'Arquivo sem janela',
            'category_id': '1',
            'tv_archive': 1,
          },
        ],
        {'1': 'Geral'},
        server: 'http://h:8080',
        username: 'u',
        password: 'p',
        playlistId: 'p1',
      );
      expect(channels[0].catchupDays, 5);
      expect(channels[0].catchupType, 'xtream');
      expect(supportsCatchup(channels[0]), isTrue);
      expect(
        catchupUrlFor(channels[0], past, now: now),
        'http://h:8080/timeshift/u/p/90/2026-12-17:12-00/10.ts',
      );
      expect(supportsCatchup(channels[1]), isFalse);
      expect(channels[2].catchupDays, isNull);
      expect(supportsCatchup(channels[2]), isTrue);
    });

    test('store monta timeshift pela lista dona; Stalker não', () {
      final store = ChannelStore();
      final channel = _channel(
        'A',
        url: 'http://outro/stream',
        streamId: '77',
        catchupType: 'xtream',
      );
      store.playlists.add(
        ChannelPlaylist(
          id: 'p1',
          name: 'Xtream',
          kind: 'xtream',
          server: 'http://h:8080',
          username: 'u',
          password: 'p',
          channels: [channel],
        ),
      );
      // Puro não deriva dessa URL; com a lista, monta.
      expect(catchupUrlFor(channel, past, now: now), isNull);
      expect(supportsCatchup(channel), isFalse);
      expect(store.supportsCatchupForChannel(channel), isTrue);
      expect(
        store.catchupUrlForChannel(channel, past, now: now),
        'http://h:8080/timeshift/u/p/90/2026-12-17:12-00/77.ts',
      );

      final stalkerChannel = _channel(
        'B',
        playlistId: 'p2',
        url: 'http://portal/ch/1',
        streamId: '1',
      );
      store.playlists.add(
        ChannelPlaylist(
          id: 'p2',
          name: 'Stalker',
          kind: 'stalker',
          server: 'http://portal',
          mac: '00:1A:79:00:00:00',
          channels: [stalkerChannel],
        ),
      );
      expect(store.supportsCatchupForChannel(stalkerChannel), isFalse);
      expect(
        store.catchupUrlForChannel(stalkerChannel, past, now: now),
        isNull,
      );
    });

    test('EPG: programas passados do mais recente pro antigo', () {
      String fmt(DateTime d) {
        String p(int v) => v.toString().padLeft(2, '0');
        return '${d.year}${p(d.month)}${p(d.day)}${p(d.hour)}${p(d.minute)}${p(d.second)}';
      }

      final epg = Epg.parse('''
<tv>
<channel id="a.br"><display-name>A</display-name></channel>
<programme start="${fmt(DateTime(2026, 12, 17, 10))}" stop="${fmt(DateTime(2026, 12, 17, 11))}" channel="a.br"><title>Velho</title></programme>
<programme start="${fmt(DateTime(2026, 12, 17, 14))}" stop="${fmt(DateTime(2026, 12, 17, 16))}" channel="a.br"><title>No ar</title></programme>
<programme start="${fmt(DateTime(2026, 12, 17, 16))}" stop="${fmt(DateTime(2026, 12, 17, 17))}" channel="a.br"><title>Futuro</title></programme>
</tv>''');
      final pastList = epg.pastProgrammesFor(_channel('A'), now: now);
      expect(pastList.map((p) => p.title), ['No ar', 'Velho']);
    });
  });

  testWidgets('categoria Recentes agrega na ordem assistida', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = ChannelStore();
    final anime = _channel('Canal Anime');
    final filme = _channel('Canal Filme');
    final bola = _channel('Canal Bola');
    store.playlists.add(
      ChannelPlaylist(id: 'p1', name: 'Lista', channels: [anime, filme, bola]),
    );
    await store.recordRecentChannel(anime);
    await store.recordRecentChannel(bola);
    Channel? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: ChannelsPage(
          store: store,
          settings: AppSettings(),
          // Contrato do abridor real (openChannelPlayer):
          // resolve atrás do gate/loading e registra recente.
          openChannel: (_, c) async {
            opened = c;
            await store.recordRecentChannel(c);
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Recentes'), findsOneWidget);
    await tester.tap(find.text('Recentes'));
    await tester.pump();
    expect(find.text('Canal Bola'), findsOneWidget);
    expect(find.text('Canal Anime'), findsOneWidget);
    expect(find.text('Canal Filme'), findsNothing);
    // Mais novo primeiro na lista.
    expect(
      tester.getTopLeft(find.text('Canal Bola')).dy,
      lessThan(tester.getTopLeft(find.text('Canal Anime')).dy),
    );
    // Abrir registra como recente (sobe pro topo).
    await tester.tap(find.text('Canal Anime'));
    await tester.pump();
    expect(opened?.name, 'Canal Anime');
    expect(store.recentChannels.first.name, 'Canal Anime');
  });
}
