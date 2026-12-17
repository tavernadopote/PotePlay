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

  testWidgets('calendário: semana com colunas e só os meus', (tester) async {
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
    expect(find.text('Calendário'), findsOneWidget);
    expect(find.text('Anime Meu'), findsOneWidget);
    expect(find.text('Série Minha'), findsOneWidget);
    expect(find.text('Filme Meu'), findsOneWidget);
    // Coluna do dia rola sozinha (ListView dentro da coluna).
    expect(find.byType(ListView), findsWidgets);
  });

  testWidgets('canais: categorias | canais | grade, sem tocar', (tester) async {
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
          openChannel: (_, c) => opened = c,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Categorias'), findsOneWidget);
    expect(find.text('Anime & Geek'), findsWidgets);
    expect(find.text('Grade de horários'), findsOneWidget);
    expect(find.text('Programa Agora'), findsWidgets);
    expect(find.text('Programa Depois'), findsOneWidget);
    // Toque no canal só seleciona: nada toca na lista.
    await tester.tap(find.text('Canal Filme'));
    await tester.pump();
    expect(opened, isNull);
    // Assistir abre.
    await tester.tap(find.text('Assistir'));
    await tester.pump();
    expect(opened?.name, 'Canal Filme');
  });
}
