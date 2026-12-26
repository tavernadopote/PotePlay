// Calendário pessoal + canais em 3 colunas (leva 0.0.42).
import 'package:material_ui/material_ui.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUpAll(() async {
    for (final path in [
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
    ]) {
      final bytes = File(path).readAsBytesSync();
      final loader = FontLoader(
        'Roboto',
      )..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
      await loader.load();
    }
  });

  test('calendário pessoal: só acompanhados, 3 tipos, ordenado', () {
    final start = DateTime(2026, 12, 13); // domingo
    String iso(DateTime d) => d.toUtc().toIso8601String();
    Map<String, dynamic> file(
      int id,
      String title,
      DateTime when, {
      bool episode = true,
    }) => {
      'calendar': [
        {
          'simkl_id': id,
          'date': iso(when),
          if (episode) 'episode': {'season': 1, 'episode': 3},
        },
        {
          'simkl_id': 999,
          'date': iso(when),
          if (episode) 'episode': {'episode': 1},
        },
      ],
      'metadata': {
        '$id': {
          'title': title,
          'ids': {'simkl_id': id},
        },
        '999': {
          'title': 'Do mundo, não meu',
          'ids': {'simkl_id': 999},
        },
      },
    };
    final items = SimklApi.parsePersonalCalendar(
      {
        'anime': file(1, 'Anime Meu', DateTime(2026, 12, 15, 22)),
        'tv': file(2, 'Série Minha', DateTime(2026, 12, 14, 21)),
        'movies': file(
          3,
          'Filme Meu',
          DateTime(2026, 12, 18, 0),
          episode: false,
        ),
      },
      {
        'anime': {1},
        'tv': {2},
        'movies': {3},
      },
      start,
      const Duration(days: 7),
    );
    expect(items.map((e) => e.title), [
      'Série Minha',
      'Anime Meu',
      'Filme Meu',
    ]);
    expect(items.last.episodeLabel, 'Estreia');
    expect(items.any((e) => e.title.contains('mundo')), isFalse);
  });

  testWidgets('Meu calendário: semana com colunas e só os meus', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sunday = today.subtract(Duration(days: today.weekday % 7));
    MediaItem item(String title, String type, int dayOffset) => MediaItem(
      title: title,
      endpointType: type,
      airDate: sunday.add(Duration(days: dayOffset, hours: 21)),
      episodeLabel: type == 'movies' ? 'Estreia' : 'Ep. 3',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          initialItems: [
            item('Anime Meu', 'anime', 1),
            item('Série Minha', 'tv', 2),
            item('Filme Meu', 'movies', 4),
            for (var i = 0; i < 12; i++) item('Extra $i', 'anime', 1),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Meu calendário'), findsOneWidget);
    expect(find.text('Anime Meu'), findsOneWidget);
    expect(find.text('Série Minha'), findsOneWidget);
    expect(find.text('Filme Meu'), findsOneWidget);
    // Coluna do dia rola sozinha (ListView dentro da coluna).
    expect(find.byType(ListView), findsWidgets);
  });

  testWidgets('Anime da semana é geral, separado do pessoal', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sunday = today.subtract(Duration(days: today.weekday % 7));
    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          scope: CalendarScope.animeWeek,
          initialItems: [
            MediaItem(
              title: 'Anime Geral',
              endpointType: 'anime',
              airDate: sunday.add(const Duration(days: 1, hours: 20)),
              episodeLabel: 'Ep. 9',
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Anime da semana'), findsOneWidget);
    expect(find.text('Meu calendário'), findsNothing);
    expect(find.text('Anime Geral'), findsOneWidget);
    expect(find.text('nada seu'), findsNothing);
    expect(find.text('sem estreia'), findsWidgets);
  });

  testWidgets('calendário: filtro Todos/Assistindo/Quero com ícones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sunday = today.subtract(Duration(days: today.weekday % 7));
    MediaItem item(String title, String status, {int? simklId}) => MediaItem(
      title: title,
      endpointType: 'anime',
      simklId: simklId,
      status: status,
      airDate: sunday.add(const Duration(days: 1, hours: 20)),
      episodeLabel: 'Ep. 3',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          initialItems: [
            item('Estou Vendo', 'watching'),
            item('Quero Ver', 'plantowatch'),
            item('Em Pausa', 'hold'),
          ],
        ),
      ),
    );
    await tester.pump();
    // Todos: os três, com ícone do estado na linha.
    expect(find.text('Estou Vendo'), findsOneWidget);
    expect(find.text('Quero Ver'), findsOneWidget);
    expect(find.text('Em Pausa'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_fill), findsWidgets);
    expect(find.byIcon(Icons.bookmark_added_outlined), findsWidgets);
    // Minha lista é só do geral; o pessoal já é só a lista dele.
    expect(find.text('Minha lista'), findsNothing);
    // Assistindo: só o dele naquele estado.
    await tester.tap(find.byKey(const ValueKey('calendar-filter-watching')));
    await tester.pump();
    expect(find.text('Estou Vendo'), findsOneWidget);
    expect(find.text('Quero Ver'), findsNothing);
    expect(find.text('Em Pausa'), findsNothing);
    // Quero assistir: idem.
    await tester.tap(find.byKey(const ValueKey('calendar-filter-plantowatch')));
    await tester.pump();
    expect(find.text('Quero Ver'), findsOneWidget);
    expect(find.text('Estou Vendo'), findsNothing);
    // Todos volta.
    await tester.tap(find.byKey(const ValueKey('calendar-filter-all')));
    await tester.pump();
    expect(find.text('Estou Vendo'), findsOneWidget);
    expect(find.text('Quero Ver'), findsOneWidget);
  });

  testWidgets('Anime da semana: filtro mostra só os meus no geral', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SimklApi.libraryStatusNotifier.value = {'anime|10': 'watching'};
    addTearDown(() => SimklApi.libraryStatusNotifier.value = const {});
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sunday = today.subtract(Duration(days: today.weekday % 7));
    MediaItem item(String title, int id) => MediaItem(
      title: title,
      endpointType: 'anime',
      simklId: id,
      airDate: sunday.add(const Duration(days: 1, hours: 20)),
      episodeLabel: 'Ep. 9',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          scope: CalendarScope.animeWeek,
          initialItems: [item('Meu Anime', 10), item('Anime do Mundo', 11)],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Anime do Mundo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calendar-filter-watching')));
    await tester.pump();
    expect(find.text('Meu Anime'), findsOneWidget);
    expect(find.text('Anime do Mundo'), findsNothing);
    // Sem nenhum em Quero assistir: vazio nomeado, volta no Todos.
    await tester.tap(find.byKey(const ValueKey('calendar-filter-plantowatch')));
    await tester.pump();
    expect(find.textContaining('Nada em Quero assistir'), findsOneWidget);
    await tester.tap(find.text('Mostrar todos'));
    await tester.pump();
    expect(find.text('Anime do Mundo'), findsOneWidget);
  });

  testWidgets('calendário geral: Minha lista liga e desliga', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SimklApi.libraryKeysNotifier.value = {'anime|10', 'anime|12'};
    SimklApi.libraryStatusNotifier.value = {
      'anime|10': 'watching',
      'anime|12': 'hold',
    };
    addTearDown(() {
      SimklApi.libraryKeysNotifier.value = const {};
      SimklApi.libraryStatusNotifier.value = const {};
    });
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sunday = today.subtract(Duration(days: today.weekday % 7));
    MediaItem item(String title, int id) => MediaItem(
      title: title,
      endpointType: 'anime',
      simklId: id,
      airDate: sunday.add(const Duration(days: 1, hours: 20)),
      episodeLabel: 'Ep. 9',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CalendarPage(
          scope: CalendarScope.animeWeek,
          initialItems: [
            item('Meu Anime', 10),
            item('Anime Pausado', 12),
            item('Anime do Mundo', 11),
          ],
        ),
      ),
    );
    await tester.pump();
    // Desligado: geral inteiro.
    expect(find.text('Anime do Mundo'), findsOneWidget);
    // Ligado: só a lista dele (assistindo + em pausa).
    await tester.tap(find.byKey(const ValueKey('calendar-filter-mine')));
    await tester.pump();
    expect(find.text('Meu Anime'), findsOneWidget);
    expect(find.text('Anime Pausado'), findsOneWidget);
    expect(find.text('Anime do Mundo'), findsNothing);
    // Combina com o chip de status.
    await tester.tap(find.byKey(const ValueKey('calendar-filter-watching')));
    await tester.pump();
    expect(find.text('Meu Anime'), findsOneWidget);
    expect(find.text('Anime Pausado'), findsNothing);
    // Desligar volta o geral (status continua valendo).
    await tester.tap(find.byKey(const ValueKey('calendar-filter-all')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('calendar-filter-mine')));
    await tester.pump();
    expect(find.text('Anime do Mundo'), findsOneWidget);
  });

  testWidgets('calendário: Semana/Mês sem pular de largura', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: CalendarPage(initialItems: [])),
    );
    await tester.pump();
    // Chips focáveis próprios (0.1.5), de largura igual.
    final semana = find.byKey(const ValueKey('calendar-week'));
    final mes = find.byKey(const ValueKey('calendar-month'));
    final sizeBefore = tester.getSize(semana);
    expect(tester.getSize(mes), sizeBefore);
    final semanaBefore = tester.getCenter(semana);
    final mesBefore = tester.getCenter(mes);
    await tester.tap(find.text('Mês'));
    await tester.pump();
    // Alternar não muda largura nem centros (nada pula).
    expect(tester.getSize(semana), sizeBefore);
    expect(tester.getSize(mes), sizeBefore);
    expect(tester.getCenter(semana), semanaBefore);
    expect(tester.getCenter(mes), mesBefore);
    await tester.tap(find.text('Semana'));
    await tester.pump();
    expect(tester.getSize(semana), sizeBefore);
    expect(tester.getCenter(semana), semanaBefore);
  });

  testWidgets('canais: categorias | linha canal+EPG, Esportes agrega', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = ChannelStore();
    store.playlists.add(
      const ChannelPlaylist(
        id: 'p1',
        name: 'Minha lista',
        channels: [
          Channel(
            name: 'Canal Anime',
            url: 'https://exemplo/anime.m3u8',
            group: 'Anime & Geek',
            tvgId: 'anime.br',
          ),
          Channel(
            name: 'Canal Filme',
            url: 'https://exemplo/filme.m3u8',
            group: 'Filmes',
          ),
          Channel(
            name: 'Premiere 1',
            url: 'https://exemplo/futebol.m3u8',
            group: 'Futebol',
          ),
        ],
      ),
    );
    final now = DateTime.now();
    String fmt(DateTime d) {
      final u = d.toUtc();
      String p(int v) => v.toString().padLeft(2, '0');
      return '${u.year}${p(u.month)}${p(u.day)}${p(u.hour)}${p(u.minute)}${p(u.second)} +0000';
    }

    store.epg = Epg.parse('''
<tv>
<channel id="anime.br"><display-name>Canal Anime</display-name></channel>
<programme start="${fmt(now.subtract(const Duration(minutes: 10)))}" stop="${fmt(now.add(const Duration(minutes: 50)))}" channel="anime.br"><title>Programa Agora</title></programme>
<programme start="${fmt(now.add(const Duration(minutes: 50)))}" stop="${fmt(now.add(const Duration(minutes: 110)))}" channel="anime.br"><title>Programa Depois</title></programme>
</tv>''');
    Channel? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: ChannelsPage(
          store: store,
          settings: AppSettings(),
          openChannel: (_, c) async => opened = c,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Categorias'), findsOneWidget);
    expect(find.text('Anime & Geek'), findsWidgets);
    // Sem coluna separada de grade: EPG é continuação da linha.
    expect(find.text('Grade de horários'), findsNothing);
    expect(find.text('Assistir'), findsNothing);
    // Categorias 1/4 (divisória a 320 em 1280); botão do canal
    // outro 1/4 e o EPG dele no restante da mesma linha.
    final dividers = find.byType(VerticalDivider);
    expect(dividers, findsOneWidget);
    expect(tester.getTopLeft(dividers.first).dx, closeTo(320, 2));
    final channelRect = tester.getRect(find.text('Canal Anime'));
    final epgRect = tester.getRect(find.text('Programa Agora'));
    expect(epgRect.left, greaterThan(640));
    expect((epgRect.center.dy - channelRect.center.dy).abs(), lessThan(40));
    expect(find.text('Programa Depois'), findsOneWidget);
    // Esportes: agregador automático além de Todos/Favoritos.
    expect(find.text('Esportes'), findsOneWidget);
    await tester.tap(find.text('Esportes'));
    await tester.pump();
    expect(find.text('Premiere 1'), findsOneWidget);
    expect(find.text('Canal Anime'), findsNothing);
    // Regressão: pasta selecionada + Esportes compunha em E e
    // a lista vinha vazia com a contagem mostrando canais.
    // Categoria é escolha única: Esportes limpa a pasta.
    await tester.tap(find.text('Filmes').first);
    await tester.pump();
    expect(find.text('Canal Filme'), findsOneWidget);
    expect(find.text('Premiere 1'), findsNothing);
    await tester.tap(find.text('Esportes'));
    await tester.pump();
    expect(find.text('Premiere 1'), findsOneWidget);
    expect(find.text('Canal Filme'), findsNothing);
    await tester.tap(find.text('Todos'));
    await tester.pump();
    expect(find.text('Canal Anime'), findsOneWidget);
    // Botão do canal abre o player.
    await tester.tap(find.text('Canal Filme'));
    await tester.pump();
    expect(opened?.name, 'Canal Filme');
  });

  testWidgets('canais mobile: categoria direto pro player + EPG embaixo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = ChannelStore();
    store.playlists.add(
      const ChannelPlaylist(
        id: 'p1',
        name: 'Minha lista',
        channels: [
          Channel(
            name: 'Canal Anime 1',
            url: 'https://exemplo/a1.m3u8',
            group: 'Anime & Geek',
            tvgId: 'anime.br',
          ),
          Channel(
            name: 'Canal Anime 2',
            url: 'https://exemplo/a2.m3u8',
            group: 'Anime & Geek',
          ),
          Channel(
            name: 'Canal Filme',
            url: 'https://exemplo/f.m3u8',
            group: 'Filmes',
          ),
        ],
      ),
    );
    final now = DateTime.now();
    String fmt(DateTime d) {
      final u = d.toUtc();
      String p(int v) => v.toString().padLeft(2, '0');
      return '${u.year}${p(u.month)}${p(u.day)}${p(u.hour)}${p(u.minute)}${p(u.second)} +0000';
    }

    store.epg = Epg.parse('''
<tv>
<channel id="anime.br"><display-name>Canal Anime 1</display-name></channel>
<programme start="${fmt(now.subtract(const Duration(minutes: 10)))}" stop="${fmt(now.add(const Duration(minutes: 50)))}" channel="anime.br"><title>Programa Agora</title></programme>
</tv>''');
    await tester.pumpWidget(
      MaterialApp(
        home: ChannelsPage(
          store: store,
          settings: AppSettings(),
          openChannel: (_, _) async {},
          embeddedPlayerBuilder: (_, ch) => ColoredBox(
            color: Colors.black,
            child: Center(child: Text('Tocando ${ch.name}')),
          ),
        ),
      ),
    );
    await tester.pump();
    // Primeira tela: categorias, sem lista de canais.
    expect(find.text('Todos'), findsOneWidget);
    expect(find.text('Favoritos'), findsOneWidget);
    expect(find.text('Canal Anime 1'), findsNothing);
    // Categoria vai direto pro player (primeiro canal dela).
    await tester.tap(find.text('Anime & Geek'));
    await tester.pumpAndSettle();
    expect(find.byType(ChannelWatchPage), findsOneWidget);
    expect(find.text('Tocando Canal Anime 1'), findsOneWidget);
    expect(find.textContaining('Programa Agora'), findsWidgets);
    // Linha de baixo troca o canal sem sair da página.
    await tester.tap(find.text('Canal Anime 2'));
    await tester.pumpAndSettle();
    expect(find.text('Tocando Canal Anime 2'), findsOneWidget);
    // Voltar no topo esquerdo retorna às categorias.
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    expect(find.byType(ChannelWatchPage), findsNothing);
    expect(find.text('Todos'), findsOneWidget);
  });
}
