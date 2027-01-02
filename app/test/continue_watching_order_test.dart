// Continuar assistindo pela última atualização real
// (Leandro, 23 e 27/12/2026; regra fechada 01/01/2027):
// assistir/progredir, entrar/editar na biblioteca e
// episódio novo lançado esperando contam pelo carimbo
// mais recente de cada título.
// E só Assistindo com episódio esperando (ou progresso
// retomável de não concluído) mora na fileira: filme Assistido
// vazava em massa (26/12/2026) e série terminada mantida em
// Assistindo pelo Simkl chegou a 210 itens (27/12/2026).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/auth.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  MediaItem item(String title, DateTime? watched) => MediaItem(
    title: title,
    endpointType: 'anime',
    status: 'watching',
    lastWatchedAt: watched,
  );

  test('compareLastWatched: assistido primeiro, adicionado por último', () {
    final items = [
      item('Só adicionado', null),
      item('Antigo', DateTime(2026, 12, 20)),
      item('Recente', DateTime(2026, 12, 23)),
    ]..sort(compareLastWatched);
    expect(items.map((i) => i.title), ['Recente', 'Antigo', 'Só adicionado']);
  });

  test('atividade: episódio novo depois do assistido destaca', () {
    final now = DateTime(2026, 12, 27, 23);
    final series = item('Série em lançamento', DateTime(2026, 12, 20));
    expect(
      continueWatchingActivityAt(
        series,
        latestReleaseAt: DateTime(2026, 12, 27, 21),
        now: now,
      ),
      DateTime(2026, 12, 27, 21),
    );
    // Lançamento anterior ao último assistido não muda nada;
    // futuro também não inventa atividade.
    expect(
      continueWatchingActivityAt(
        series,
        latestReleaseAt: DateTime(2026, 12, 19),
        now: now,
      ),
      DateTime(2026, 12, 20),
    );
    expect(
      continueWatchingActivityAt(
        series,
        latestReleaseAt: DateTime(2026, 12, 28),
        now: now,
      ),
      DateTime(2026, 12, 20),
    );
    // Progresso e histórico local contam como assistir.
    expect(
      continueWatchingActivityAt(
        item('Começado', null),
        progressAt: DateTime(2026, 12, 26),
        localHistoryAt: DateTime(2026, 12, 25),
        now: now,
      ),
      DateTime(2026, 12, 26),
    );
  });

  test('ordem: última atualização real primeiro', () {
    MediaItem watching(
      String title, {
      DateTime? watched,
      DateTime? libraryAt,
    }) => MediaItem(
      title: title,
      endpointType: 'tv',
      status: 'watching',
      lastWatchedAt: watched,
      libraryAt: libraryAt,
    );
    final now = DateTime(2026, 12, 27, 23);
    ContinueWatchingEntry entry(MediaItem item, {DateTime? release}) => (
      item: item,
      activityAt: continueWatchingActivityAt(
        item,
        latestReleaseAt: release,
        now: now,
      ),
    );
    final out = [
      entry(watching('Só adicionado hoje', libraryAt: DateTime(2026, 12, 27))),
      entry(watching('Anime de ontem', watched: DateTime(2026, 12, 26))),
      entry(
        watching(
          'Série antiga com episódio novo',
          watched: DateTime(2026, 12, 20),
        ),
        release: DateTime(2026, 12, 27, 21),
      ),
      entry(
        watching('Assistindo velho editado', libraryAt: DateTime(2026, 12, 25)),
      ),
      entry(watching('Assistindo velho sem carimbo')),
    ]..sort(compareContinueWatchingActivity);
    // Adicionado hoje (27/12) é atualização mais recente
    // que assistido ontem (26/12): sobe na frente dele,
    // atrás só do episódio novo de hoje às 21h.
    expect(out.map((e) => e.item.title), [
      'Série antiga com episódio novo',
      'Só adicionado hoje',
      'Anime de ontem',
      'Assistindo velho editado',
      'Assistindo velho sem carimbo',
    ]);
  });

  test('Minha Lista/Todos: adicionado/editado recente primeiro', () {
    MediaItem lib(String title, {DateTime? watched, DateTime? at}) => MediaItem(
      title: title,
      endpointType: 'anime',
      status: 'plantowatch',
      lastWatchedAt: watched,
      libraryAt: at,
    );
    final out = applyTitleListFilters(
      [
        lib('Antigo assistido', watched: DateTime(2026, 12, 20)),
        lib('Recém-adicionado', at: DateTime(2026, 12, 27)),
        lib(
          'Editado ontem',
          watched: DateTime(2026, 12, 10),
          at: DateTime(2026, 12, 26),
        ),
        lib('Sem carimbo'),
      ],
      const TitleListFilters(
        showStatus: true,
        status: 'all',
        sort: TitleSortFilter.updated,
      ),
    );
    expect(out.map((i) => i.title), [
      'Recém-adicionado',
      'Editado ontem',
      'Antigo assistido',
      'Sem carimbo',
    ]);
  });

  test('parseLibraryBucket: added_at não vira último assistido', () {
    final out = SimklApi.parseLibraryBucket({
      'anime': [
        {
          'status': 'watching',
          'added_at': '2026-12-23T10:00:00Z',
          'anime': {
            'title': 'Novo na lista',
            'ids': {'simkl': 1},
          },
        },
        {
          'status': 'watching',
          'last_watched_at': '2026-12-22T10:00:00Z',
          'anime': {
            'title': 'Assistido ontem',
            'ids': {'simkl': 2},
          },
        },
      ],
    }, 'anime');
    expect(out.first.$2.lastWatchedAt, isNull);
    expect(out.last.$2.lastWatchedAt, isNotNull);
    // added_at vira carimbo de biblioteca (ordem da Minha Lista).
    expect(out.first.$2.libraryAt, DateTime.parse('2026-12-23T10:00:00Z'));
    // Contagens e próximo episódio da entrada (all-items).
    final counted = SimklApi.parseLibraryBucket({
      'shows': [
        {
          'status': 'watching',
          'watched_episodes_count': 12,
          'total_episodes_count': 12,
          'not_aired_episodes_count': 0,
          'next_to_watch': null,
          'show': {
            'title': 'Terminada',
            'ids': {'simkl': 3},
          },
        },
        {
          'status': 'watching',
          'watched_episodes_count': 5,
          'total_episodes_count': 12,
          'next_to_watch': {'season': 1, 'episode': 6},
          'show': {
            'title': 'Andando',
            'ids': {'simkl': 4},
            'last_aired': '2026-12-27T21:00:00Z',
          },
        },
      ],
    }, 'tv');
    expect(counted.first.$2.watchedEpisodeCount, 12);
    expect(counted.first.$2.epCount, 12);
    expect(counted.first.$2.hasNextEpisode, isFalse);
    expect(
      belongsInContinueWatching(counted.first.$2, hasResumableProgress: false),
      isFalse,
    );
    expect(counted.last.$2.hasNextEpisode, isTrue);
    // dateOf converte pra hora local; compara o instante, não o fuso.
    expect(
      counted.last.$2.lastAired!.isAtSameMomentAs(
        DateTime.parse('2026-12-27T21:00:00Z'),
      ),
      isTrue,
    );
    expect(
      belongsInContinueWatching(counted.last.$2, hasResumableProgress: false),
      isTrue,
    );
  });

  test('belongsInContinueWatching: Assistido fora, terminado fora', () {
    MediaItem byStatus(String status) =>
        MediaItem(title: status, endpointType: 'movies', status: status);
    expect(
      belongsInContinueWatching(
        byStatus('completed'),
        hasResumableProgress: false,
      ),
      isFalse,
    );
    expect(
      belongsInContinueWatching(
        byStatus('completed'),
        hasResumableProgress: true,
      ),
      isFalse,
      reason: 'Assistido nunca entra, nem reassistindo (27/12/2026)',
    );
    expect(
      belongsInContinueWatching(
        byStatus('watching'),
        hasResumableProgress: false,
      ),
      isTrue,
    );
    expect(
      belongsInContinueWatching(
        byStatus('plantowatch'),
        hasResumableProgress: false,
      ),
      isFalse,
    );
    // Série/anime em Assistindo mas terminado ou em dia: fora.
    MediaItem series({int? watched, int? total, int? unaired, bool? next}) =>
        MediaItem(
          title: 'Série',
          endpointType: 'tv',
          status: 'watching',
          epCount: total,
          watchedEpisodeCount: watched,
          unairedEpisodeCount: unaired,
          hasNextEpisode: next,
        );
    expect(
      belongsInContinueWatching(
        series(watched: 12, total: 12, next: false),
        hasResumableProgress: false,
      ),
      isFalse,
      reason: 'terminada sem próximo episódio',
    );
    expect(
      belongsInContinueWatching(
        series(watched: 10, total: 12, unaired: 2, next: false),
        hasResumableProgress: false,
      ),
      isFalse,
      reason: 'em dia: assistiu tudo que já saiu',
    );
    expect(
      belongsInContinueWatching(
        series(watched: 10, total: 12, next: true),
        hasResumableProgress: false,
      ),
      isTrue,
      reason: 'episódio esperando continua na fileira',
    );
    expect(
      belongsInContinueWatching(series(), hasResumableProgress: false),
      isTrue,
      reason: 'sem contagem conhecida, Assistindo não é condenado',
    );
    expect(
      belongsInContinueWatching(
        series(watched: 12, total: 12, next: false),
        hasResumableProgress: true,
      ),
      isFalse,
      reason: 'progresso retomável não ressuscita terminada',
    );
    // Contagem local (sem Simkl) também separa terminado.
    expect(
      belongsInContinueWatching(
        series(total: 12),
        hasResumableProgress: false,
        localWatchedCount: 12,
      ),
      isFalse,
    );
    // Régua do progresso: 30s e finzinho fora.
    expect(isResumableProgress(29, 3600), isFalse);
    expect(isResumableProgress(600, 3600), isTrue);
    expect(isResumableProgress(3500, 3600), isFalse);
    expect(isResumableProgress(600, null), isTrue);
  });

  test('history: Assistido/terminada fora, começado dentro', () async {
    SharedPreferences.setMockInitialValues({
      // Quero assistir começado no player.
      'progress_movies_30_filme': 600,
      'progress_movies_30_filme_dur': 3600,
      'progress_movies_30_filme_at': DateTime(
        2026,
        12,
        26,
      ).millisecondsSinceEpoch,
      // Assistido reassistindo no meio: continua fora.
      'progress_movies_40_filme': 900,
      'progress_movies_40_filme_dur': 3600,
      // Assistido com progresso no finzinho: não retoma.
      'progress_movies_50_filme': 3500,
      'progress_movies_50_filme_dur': 3600,
      // Progresso de outro perfil não põe título na fileira.
      'profile_outro_progress_movies_10_filme': 600,
      'profile_outro_progress_movies_10_filme_dur': 3600,
      // Episódio novo da série 20 guardado pelo calendário:
      // destaca na frente do progresso de 26/12.
      'continue_release_dates': jsonEncode({
        'tv|20': DateTime(2026, 12, 27, 21).millisecondsSinceEpoch,
      }),
    });
    SimklApi.clearCachesForTest();
    final auth = SimklAuth(
      client: MockClient(
        (_) async => http.Response.bytes(utf8.encode('{}'), 500),
      ),
    );
    await auth.load();
    final api = SimklApi(
      'meu-client',
      auth: auth,
      delay: (_) async {},
      client: MockClient(
        (_) async => http.Response.bytes(utf8.encode('{}'), 500),
      ),
    );
    MediaItem movie(int id) =>
        MediaItem(title: 'Filme $id', endpointType: 'movies', simklId: id);
    await api.setListStatus(movie(10), 'completed');
    await api.setListStatus(
      const MediaItem(title: 'Série', endpointType: 'tv', simklId: 20),
      'watching',
    );
    await api.setListStatus(movie(30), 'plantowatch');
    await api.setListStatus(movie(40), 'completed');
    await api.setListStatus(movie(50), 'completed');
    // Última atualização real manda: o 60 entra em
    // Assistindo por último, depois dos outros carimbos.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await api.setListStatus(movie(60), 'watching');
    final history = await api.history();
    expect(history.map((e) => e.simklId).toSet(), {
      20,
      30,
      60,
    }, reason: 'Assistido (10, 40, 50) fora da fileira');
    // O começado carimba o horário do progresso pra ordem.
    final started = history.firstWhere((e) => e.simklId == 30);
    expect(started.lastWatchedAt, DateTime(2026, 12, 26));
    // Última atualização real primeiro: o filme 60 acabou
    // de entrar em Assistindo (carimbo mais recente que o
    // episódio novo guardado de 27/12 e o progresso de 26/12).
    expect(history.first.simklId, 60);
  });
}
