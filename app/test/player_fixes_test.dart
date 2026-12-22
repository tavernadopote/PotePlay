import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/external_player.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/trailers.dart';

StreamSource _src({
  Map<String, String> headers = const {},
  String? audioUrl,
  List<ExternalSubtitle> subs = const [],
}) => StreamSource(
  addonId: 'a',
  addonName: 'Extensão A',
  url: 'https://exemplo/v.mp4',
  httpHeaders: headers,
  audioUrl: audioUrl,
  externalSubtitles: subs,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('progresso não apaga em abertura lenta/falha', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      appSettings.keyPrefix = '';
    });
    tearDown(() => appSettings.keyPrefix = '');

    test('posição <30s não sobrescreve nem limpa o salvo', () async {
      const item = MediaItem(title: 'Filme', simklId: 7);
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 20),
        const Duration(hours: 2),
      );
      // Abertura que falhou: posição ~0, duração desconhecida.
      await PlaybackProgress.save(item, null, Duration.zero, Duration.zero);
      await PlaybackProgress.save(
        item,
        null,
        const Duration(seconds: 10),
        const Duration(hours: 2),
      );
      expect(
        await PlaybackProgress.load(item, null),
        const Duration(minutes: 20),
      );
    });

    test('chave leva o perfil ativo (prefixo das configurações)', () {
      const item = MediaItem(title: 'Filme', simklId: 7);
      appSettings.keyPrefix = '';
      final padrao = PlaybackProgress.keyFor(item, null);
      appSettings.keyPrefix = 'profile_p123_';
      final outro = PlaybackProgress.keyFor(item, null);
      expect(outro, 'profile_p123_$padrao');
    });
  });

  group('próximo episódio pula não-lançado', () {
    test('salta aired=false e para sem lançado depois', () {
      final eps = [
        const EpisodeItem(number: 1, season: 1),
        const EpisodeItem(number: 2, season: 1, aired: false),
        const EpisodeItem(number: 3, season: 1),
        const EpisodeItem(number: 4, season: 1, aired: false),
      ];
      expect(nextEpisodeAfter(eps, eps[0])?.number, 3);
      expect(nextEpisodeAfter(eps, eps[2]), isNull);
    });
  });

  group('identidade da fonte na troca', () {
    test('mesma URL com header/áudio diferente não é a mesma', () {
      final base = _src(headers: const {'referer': 'https://a/'});
      expect(
        sameSourceIdentity(
          base,
          _src(headers: const {'Referer': 'https://a/'}),
        ),
        isTrue,
      );
      expect(
        sameSourceIdentity(
          base,
          _src(headers: const {'referer': 'https://b/'}),
        ),
        isFalse,
      );
      expect(
        sameSourceIdentity(
          base,
          _src(
            headers: const {'referer': 'https://a/'},
            audioUrl: 'https://exemplo/a.m4a',
          ),
        ),
        isFalse,
      );
      expect(
        sameSourceIdentity(
          base,
          _src(
            headers: const {'referer': 'https://a/'},
            subs: const [ExternalSubtitle(lang: 'pt', url: 'https://e/pt.srt')],
          ),
        ),
        isFalse,
      );
    });
  });

  group('diagnóstico/erro sem token', () {
    test('query, userinfo e pares sensíveis somem', () {
      expect(
        sanitizePlayerLog(
          'Erro ao abrir: https://h/v.m3u8?jwt=abc&sid=x falhou',
        ),
        'Erro ao abrir: https://h/v.m3u8?… falhou',
      );
      expect(
        sanitizePlayerLog('https://user:senha@h/v.mp4'),
        'https://…@h/v.mp4',
      );
      expect(
        sanitizePlayerLog('Authorization: Bearer abc123 token=xyz'),
        'Authorization: … token=…',
      );
      expect(
        sanitizeExternalError('mpv: https://h/v?token=abc erro'),
        'mpv: https://h/v?… erro',
      );
    });
  });

  group('extensões: legendas, parse defensivo, headers', () {
    test('subtitles guarda lang+url; subtitleLangs deriva', () {
      final s = StreamSource.fromJson(
        {
          'url': 'https://exemplo/v.mp4',
          'subtitles': [
            {'url': 'https://exemplo/pt.srt', 'lang': 'pt'},
            {'lang': 'en'}, // sem url: fora
            'lixo',
            {'url': 'https://exemplo/es.srt', 'lang': 'es'},
          ],
        },
        addonId: 'a',
        addonName: 'A',
      );
      expect(s.externalSubtitles, [
        const ExternalSubtitle(lang: 'pt', url: 'https://exemplo/pt.srt'),
        const ExternalSubtitle(lang: 'es', url: 'https://exemplo/es.srt'),
      ]);
      expect(s.subtitleLangs, ['pt', 'es']);
    });

    test('tipos errados não derrubam a fonte; headers lowercase', () {
      final s = StreamSource.fromJson(
        {
          'url': 'https://exemplo/v.mp4',
          'fileIdx': '2',
          'sources': 'não é lista',
          'behaviorHints': {
            'videoSize': '12345',
            'proxyHeaders': {
              'request': {'User-Agent': 'Agente', 'user-agent': 'Agente 2'},
            },
          },
          'headers': {'REFERER': 'https://exemplo/'},
        },
        addonId: 'a',
        addonName: 'A',
      );
      expect(s.fileIdx, 2);
      expect(s.videoSizeBytes, 12345);
      expect(s.trackerSources, isEmpty);
      expect(s.httpHeaders, {
        'user-agent': 'Agente 2',
        'referer': 'https://exemplo/',
      });
    });

    test('item ruim no streams é pulado, resto fica', () async {
      final client = StremioClient(
        MockClient((req) async {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'streams': [
                  {'url': 'https://exemplo/ok.mp4', 'name': 'boa'},
                  'lixo',
                  42,
                  {
                    'url': ['não', 'é', 'texto'],
                  },
                  {'infoHash': '0123456789abcdef0123456789abcdef01234567', 'fileIdx': 'x'},
                ],
              }),
            ),
            200,
          );
        }),
      );
      final addon = InstalledAddon(
        manifestUrl: 'https://exemplo/manifest.json',
        manifest: const AddonManifest(id: 'a', name: 'A'),
      );
      final found = await client.streams(addon, 'movie', 'tt1');
      expect(found.map((s) => s.url ?? s.infoHash), [
        'https://exemplo/ok.mp4',
        '0123456789abcdef0123456789abcdef01234567',
      ]);
    });

    test('supports: qualquer declaração do recurso atende', () {
      final m = AddonManifest.fromJson({
        'id': 'a',
        'name': 'A',
        'resources': [
          {
            'name': 'stream',
            'types': ['movie'],
            'idPrefixes': ['tt'],
          },
          {
            'name': 'stream',
            'types': ['series'],
            'idPrefixes': ['kitsu'],
          },
          'lixo-sem-nome',
          42,
        ],
      });
      expect(m.supports('stream', 'movie', 'tt1'), isTrue);
      expect(m.supports('stream', 'series', 'kitsu:1:2'), isTrue);
      expect(m.supports('stream', 'series', 'tt1:1:2'), isFalse);
      expect(m.supports('meta', 'movie', 'tt1'), isFalse);
    });

    test('normalizeManifestUrl preserva query; base/suffix certos', () {
      final url = StremioClient.normalizeManifestUrl(
        'exemplo.com/addon?token=abc',
      );
      expect(url, 'https://exemplo.com/addon/manifest.json?token=abc');
      final addon = InstalledAddon(
        manifestUrl: url,
        manifest: const AddonManifest(id: 'a', name: 'A'),
      );
      expect(addon.baseUrl, 'https://exemplo.com/addon/');
      expect(addon.querySuffix, '?token=abc');
      expect(
        addon.configureUrl,
        'https://exemplo.com/addon/configure?token=abc',
      );
    });

    test('resposta acima do teto de bytes é recusada', () async {
      final client = StremioClient(
        MockClient((req) async {
          return http.Response.bytes(
            List.filled(StremioClient.maxResponseBytes + 1, 0x61),
            200,
          );
        }),
      );
      await expectLater(
        client.fetchManifest('https://exemplo/manifest.json?token=x'),
        throwsA(isA<FormatException>()),
      );
    });

    test('erro HTTP não carrega a URL/token', () async {
      final client = StremioClient(
        MockClient((req) async => http.Response('não', 403)),
      );
      try {
        await client.fetchManifest('https://exemplo/manifest.json?token=x');
        fail('devia lançar');
      } catch (e) {
        expect('$e', contains('403'));
        expect('$e', isNot(contains('token')));
      }
    });
  });

  group('player externo', () {
    test('mpv: UA da fonte vence sem duplicar por caixa', () {
      final args = mpvArgs(
        url: 'https://exemplo/v.m3u8',
        title: 'Filme',
        headers: const {'user-agent': 'Agente da Fonte'},
      );
      final fields = args.firstWhere(
        (a) => a.startsWith('--http-header-fields='),
      );
      expect('user-agent'.allMatches(fields.toLowerCase()).length, 1);
      expect(fields, contains('Agente da Fonte'));
    });

    test('mpv: vírgula em valor de header é escapada', () {
      final args = mpvArgs(
        url: 'https://exemplo/v.m3u8',
        title: 'Filme',
        headers: const {'x-extra': 'a,b', 'referer': 'https://exemplo/'},
      );
      final fields = args.firstWhere(
        (a) => a.startsWith('--http-header-fields='),
      );
      expect(fields, contains(r'x-extra: a\,b'));
    });

    test('mpv: legendas externas viram --sub-file', () {
      final args = mpvArgs(
        url: 'https://exemplo/v.mp4',
        title: 'Filme',
        subFiles: const ['https://exemplo/pt.srt'],
      );
      expect(args, contains('--sub-file=https://exemplo/pt.srt'));
      expect(args.last, 'https://exemplo/v.mp4');
    });

    test('vlc: UA/referer em qualquer caixa', () {
      final args = vlcArgs(
        url: 'https://exemplo/v.mp4',
        title: 'Filme',
        headers: const {'USER-AGENT': 'Agente', 'Referrer': 'https://e/'},
      );
      expect(args, contains('--http-user-agent=Agente'));
      expect(args, contains('--http-referrer=https://e/'));
    });
  });

  group('trailer: altura', () {
    test('maior até 720p; só acima disso, a menor acima', () {
      expect(pickTrailerHeight([144, 360, 720, 1080]), 720);
      expect(pickTrailerHeight([1080, 1440, 2160]), 1080);
      expect(pickTrailerHeight([480]), 480);
      expect(pickTrailerHeight([]), isNull);
      expect(pickTrailerHeight([0]), isNull);
    });
  });
}
