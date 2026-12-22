import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tracking.dart';
import 'package:poteplay/trakt.dart';
import 'package:poteplay/trakt_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaItem item(String type, {Map<String, String> ids = const {}}) =>
    MediaItem(title: 'Obra', endpointType: type, ids: ids);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('chips de destino: conectado entra, AniList nunca em filme', () {
    expect(
      trackingDestinationsFor(
        item('movies'),
        simklConnected: true,
        traktConnected: true,
        anilistConnected: true,
      ),
      [TrackerKind.local, TrackerKind.simkl, TrackerKind.trakt],
    );
    expect(
      trackingDestinationsFor(
        item('anime'),
        simklConnected: false,
        traktConnected: false,
        anilistConnected: true,
      ),
      [TrackerKind.local, TrackerKind.anilist],
    );
    expect(
      trackingDestinationsFor(
        item('tv'),
        simklConnected: false,
        traktConnected: false,
        anilistConnected: false,
      ),
      [TrackerKind.local],
    );
  });

  test('sincroniza todos conectados com ponte, sem exclusividade', () {
    // Anime com os três conectados e IDs: todos recebem,
    // além do Local — nada de aba/prioridade exclusiva.
    expect(
      syncDestinationsFor(
        item('anime', ids: {'imdb': 'tt1', 'anilist': '21'}),
        simklConnected: true,
        traktConnected: true,
        anilistConnected: true,
      ),
      [TrackerKind.simkl, TrackerKind.trakt, TrackerKind.anilist],
    );
    // Conectado sem ponte fica fora da sincronização (chip
    // sem check + motivo), os outros seguem.
    expect(
      syncDestinationsFor(
        item('anime', ids: {'anilist': '21'}),
        simklConnected: true,
        traktConnected: true,
        anilistConnected: true,
      ),
      [TrackerKind.simkl, TrackerKind.anilist],
    );
    expect(
      syncDestinationsFor(
        item('movies', ids: {'imdb': 'tt1'}),
        simklConnected: true,
        traktConnected: false,
        anilistConnected: true,
      ),
      [TrackerKind.simkl],
    );
  });

  test('genérico Stremio: sem ID só Local, com IMDb ponte abre', () {
    final ext = MediaItem(
      title: 'Da extensão',
      endpointType: 'movies',
      sourceType: 'movie',
      sourceId: 'tt123',
    );
    expect(canTrackOn(TrackerKind.local, ext), isTrue);
    expect(canTrackOn(TrackerKind.simkl, ext), isFalse);
    expect(cannotTrackReason(TrackerKind.trakt, ext), contains('Local'));
    final bridged = item('movies', ids: {'imdb': 'tt123'});
    expect(canTrackOn(TrackerKind.simkl, bridged), isTrue);
    expect(canTrackOn(TrackerKind.trakt, bridged), isTrue);
    expect(canTrackOn(TrackerKind.anilist, bridged), isFalse);
  });

  test('Trakt rastreio: watchlist, histórico, nota, episódio', () async {
    final calls = <String>[];
    final api = TraktApi(
      'cid',
      accessToken: 'tok',
      client: MockClient((req) async {
        calls.add(req.url.path);
        expect(req.headers['Authorization'], 'Bearer tok');
        return http.Response('{}', 201);
      }),
    );
    final movie = item('movies', ids: {'imdb': 'tt1', 'tmdb': '42'});
    await api.setStatus(movie, 'plantowatch');
    await api.setStatus(movie, 'completed');
    await api.setRating(movie, 8);
    await api.setEpisodesWatched(item('tv', ids: {'tvdb': '9'}), [
      (season: 1, episode: 2),
    ], true);
    expect(calls, [
      '/sync/watchlist',
      '/sync/history',
      '/sync/watchlist/remove',
      '/sync/ratings',
      '/sync/history',
    ]);
    await expectLater(api.setStatus(movie, 'hold'), throwsStateError);
  });

  test('login Trakt por código de aparelho', () async {
    SharedPreferences.setMockInitialValues({
      'trakt_client_id': 'cid',
      'trakt_client_secret': 'sec',
    });
    var polls = 0;
    final auth = TraktAuth(
      client: MockClient((req) async {
        if (req.url.path == '/oauth/device/code') {
          return http.Response(
            jsonEncode({
              'device_code': 'dev',
              'user_code': 'ABCD',
              'verification_url': 'https://trakt.tv/activate',
              'expires_in': 600,
              'interval': 1,
            }),
            200,
          );
        }
        if (req.url.path == '/oauth/device/token') {
          polls++;
          if (polls == 1) return http.Response('{}', 400);
          return http.Response(
            jsonEncode({
              'access_token': 'at',
              'refresh_token': 'rt',
              'expires_in': 7776000,
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'username': 'leandro'}), 200);
      }),
    );
    await auth.loadForProfile('padrao');
    final code = await auth.requestDeviceCode();
    expect(code.userCode, 'ABCD');
    final name = await auth.pollDeviceToken(
      deviceCode: code.deviceCode,
      interval: 0,
      expiresIn: 600,
      delay: (_) async {},
    );
    expect(name, 'leandro');
    expect(auth.isConnected, isTrue);
  });
}
