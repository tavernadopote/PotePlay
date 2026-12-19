// 0.0.61: status/episódios persistem local p/ TMDB/extensão
// sem ponte Simkl (bug severo Leandro, 19/12/2026).
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/simkl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SimklApi.clearCachesForTest();
  });

  const tmdbItem = MediaItem(
    title: 'O Melhor de Tudo',
    endpointType: 'tv',
    year: 2025,
    ids: {'tmdb': '999', 'imdb': 'tt999'},
    epCount: 28,
  );
  const extItem = MediaItem(
    title: 'O Melhor de Tudo',
    endpointType: 'tv',
    year: 2025,
    ids: {'imdb': 'tt999'},
    sourceType: 'series',
    sourceId: 'tt999',
    epCount: 28,
  );

  test('TMDB sem simklId: status e episódios persistem local', () async {
    final api = SimklApi('test');
    await api.setEpisodesWatched(tmdbItem, [
      for (var i = 1; i <= 28; i++) EpisodeItem(number: i, season: 1),
    ], true);
    await api.setListStatus(tmdbItem, 'completed');
    final state = await api.watchState(tmdbItem);
    expect(state.list, 'completed');
    expect(state.watchedEpisodes.length, 28);
  });

  test('extensão da mesma obra lê a mesma entrada local', () async {
    final api = SimklApi('test');
    await api.setListStatus(tmdbItem, 'completed');
    await api.setUserRating(tmdbItem, 8);
    final state = await api.watchState(extItem);
    expect(state.list, 'completed');
    expect(await api.userRatingOf(extItem), 8);
    final library = await api.homeLibrary();
    expect(library.where((e) => e.title == 'O Melhor de Tudo').length, 1);
    expect(library.single.status, 'completed');
  });

  test('só título+ano (extensão pura) também persiste', () async {
    final api = SimklApi('test');
    const pure = MediaItem(
      title: 'Conteúdo Local',
      endpointType: 'tv',
      year: 2024,
      sourceType: 'series',
      sourceId: 'local:1',
    );
    await api.setEpisodeWatched(
      pure,
      const EpisodeItem(number: 3, season: 2),
      true,
    );
    final state = await api.watchState(pure);
    expect(state.list, 'watching');
    expect(state.watchedEpisodes, {'2:3'});
  });

  test('fluxo contagem/Salvar da série persiste sem simklId', () async {
    final api = SimklApi('test');
    // Mesmo caminho do _applyWatchedCount: episódios em lote +
    // status derivado (28/28 = completed).
    await api.setEpisodesWatched(tmdbItem, [
      for (var i = 1; i <= 28; i++) EpisodeItem(number: i, season: 1),
    ], true);
    await api.setListStatus(tmdbItem, 'completed');
    // Reabrir pela extensão: mesmo estado, sem voltar a zero.
    final state = await api.watchState(extItem);
    expect(state.list, 'completed');
    expect(state.watchedEpisodes.length, 28);
  });

  test('remover limpa a entrada de qualquer origem', () async {
    final api = SimklApi('test');
    await api.setListStatus(tmdbItem, 'watching');
    await api.removeFromLibrary(extItem);
    final state = await api.watchState(tmdbItem);
    expect(state.list, isNull);
  });
}
