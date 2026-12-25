// Hierarquia estrita idioma > qualidade > sinal e busca
// simultânea com concorrência limitada (Leandro, 25/12/2026):
// automático escolheu fonte em inglês com português
// disponível; agrupamento é por grupo, nunca soma de pontos,
// e simultânea nunca pergunta a todas as extensões de uma vez.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

StreamSource _src(
  String title,
  String url, {
  String addonId = 'a',
  int? sizeBytes,
  String? bingeGroup,
}) => StreamSource(
  addonId: addonId,
  addonName: addonId,
  title: title,
  url: url,
  videoSizeBytes: sizeBytes,
  bingeGroup: bingeGroup,
);

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('agrupamento estrito idioma > qualidade > sinal', () {
    final sources = [
      _src('Filme 2160p english', 'https://e/en4k', sizeBytes: 1 << 30),
      _src('Filme 720p dublado', 'https://e/pt720', sizeBytes: 2 << 30),
      _src('Filme 1080p Portuguese', 'https://e/pt1080', sizeBytes: 3 << 30),
      _src('Filme 1080p dublado', 'https://e/pt1080menor', sizeBytes: 1 << 30),
      _src('Filme 2160p', 'https://e/sem4k'),
      _src('Filme 1080p english', 'https://e/en1080'),
    ];

    test('lista: grupo português, qualidade dentro, sinal desempata', () {
      final r = filterAndSortSources(
        sources,
        allowed: {...SourceQuality.values},
        hierarchy: defaultSourceHierarchy,
        languagePrimary: 'pt',
      );
      expect(r.visible.map((s) => s.url), [
        'https://e/pt1080menor', // pt 1080, arquivo menor (sinal)
        'https://e/pt1080', // pt 1080
        'https://e/pt720', // pt 720: qualidade dentro do grupo
        'https://e/sem4k', // sem declaração antes de outro idioma
        'https://e/en4k', // inglês 2160 não fura o grupo
        'https://e/en1080',
      ]);
    });

    test('automático/fallback: mesma ordem da lista', () {
      final queue = orderSourceAttempts(
        sources,
        hierarchy: defaultSourceHierarchy,
        languagePrimary: 'pt',
        maxAttempts: 10,
      );
      expect(queue.first.url, 'https://e/pt1080menor');
      expect(
        queue.map((s) => s.url).toList().indexOf('https://e/en4k'),
        greaterThan(queue.map((s) => s.url).toList().indexOf('https://e/pt720')),
      );
    });

    test('detecção: Portuguese/Brazilian/PT no fim contam português', () {
      expect(detectSourceLanguageCodes('Filme Portuguese 1080p'), {'pt'});
      expect(detectSourceLanguageCodes('Filme Brazilian 1080p'), {'pt'});
      expect(detectSourceLanguageCodes('Filme 1080p PT'), {'pt'});
      expect(detectSourceLanguageCodes('Filme 1080p EN'), {'en'});
    });

    test('continuidade só desempata dentro do mesmo grupo', () {
      final previous = _src(
        'Anterior english 1080p',
        'https://e/ant',
        bingeGroup: 'grupo-x',
      );
      final ordered = [
        _src('Filme dublado 720p', 'https://e/pt720'),
        _src(
          'Filme english 2160p',
          'https://e/en4k',
          bingeGroup: 'grupo-x',
        ),
      ];
      // bingeGroup em inglês não passa o português.
      expect(
        pickNextEpisodeSource(
          ordered,
          previous: previous,
          hierarchy: defaultSourceHierarchy,
          languagePrimary: 'pt',
        )?.url,
        'https://e/pt720',
      );
      // Empate total de hierarquia: bingeGroup desempata.
      final tied = [
        _src('Filme dublado 1080p', 'https://e/pt-a', sizeBytes: 1 << 30),
        _src(
          'Filme dublado 1080p',
          'https://e/pt-grupo',
          sizeBytes: 1 << 30,
          bingeGroup: 'grupo-x',
        ),
      ];
      expect(
        pickNextEpisodeSource(
          tied,
          previous: previous,
          hierarchy: defaultSourceHierarchy,
          languagePrimary: 'pt',
        )?.url,
        'https://e/pt-grupo',
      );
    });
  });

  group('padrões e configuração', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppSettings.deviceIsTv = false;
      AppSettings.deviceTotalMemoryMb = 0;
      AppSettings.deviceAvailableMemoryMb = 0;
      AppSettings.deviceLowMemory = false;
      AppSettings.deviceLowRam = false;
    });

    test('perfil novo: idioma > qualidade > sinal, simultânea 4', () async {
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      expect(settings.sourceHierarchy, defaultSourceHierarchy);
      expect(settings.sourceMode, SourceSearchMode.simultaneous);
      expect(settings.sourceSearchConcurrency, 4);
      expect(settings.effectiveSourceSearchConcurrency, 4);
    });

    test('escolha antiga salva continua respeitada', () async {
      SharedPreferences.setMockInitialValues({
        'source_mode': 'sequential',
        'source_hierarchy': ['quality', 'language', 'signal'],
        'source_search_concurrency': 6,
      });
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      expect(settings.sourceMode, SourceSearchMode.sequential);
      expect(settings.sourceHierarchy.first, SourceCriterion.quality);
      expect(settings.sourceSearchConcurrency, 6);
      expect(settings.effectiveSourceSearchConcurrency, 1);
    });

    test('fraco/econômico lote 2, RAM apertada 1, escolha intacta', () async {
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      settings.setSourceSearchConcurrency(8);
      expect(settings.effectiveSourceSearchConcurrency, 8);
      settings.economicMode = true;
      expect(settings.effectiveSourceSearchConcurrency, 2);
      expect(settings.effectiveSourceMode, SourceSearchMode.simultaneous);
      AppSettings.deviceAvailableMemoryMb = 100;
      expect(settings.effectiveSourceSearchConcurrency, 1);
      expect(settings.effectiveSourceMode, SourceSearchMode.sequential);
      // A escolha salva não foi apagada pelo teto do momento.
      expect(settings.sourceSearchConcurrency, 8);
      AppSettings.deviceAvailableMemoryMb = 0;
    });

    test('concorrência exporta/importa limitada a 2–8', () {
      final clean = AppSettings.sanitizeTransferSettings({
        'source_search_concurrency': 99,
      });
      expect(clean['source_search_concurrency'], 8);
    });
  });

  group('busca simultânea limitada', () {
    test('nunca passa do teto em voo e entrega tudo', () async {
      SharedPreferences.setMockInitialValues({});
      var inFlight = 0;
      var maxInFlight = 0;
      final client = MockClient((req) async {
        final host = req.url.host;
        if (req.url.path.endsWith('/manifest.json')) {
          return _json({
            'id': 'com.$host',
            'name': host,
            'types': ['movie'],
            'resources': ['stream'],
          });
        }
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        inFlight--;
        return _json({
          'streams': [
            {'name': '$host 1080p dublado', 'url': 'https://$host/v.mp4'},
          ],
        });
      });
      final store = AddonStore(StremioClient(client));
      for (var i = 0; i < 6; i++) {
        await store.install('https://e$i.invalid/manifest.json');
      }
      const movie = MediaItem(title: 'Filme', ids: {'imdb': 'tt1'});
      final batches = await store
          .fetchSourcesStream(movie, null, SourceSearchMode.simultaneous, 2)
          .toList();
      expect(batches, hasLength(6));
      expect(batches.last.done, 6);
      expect(maxInFlight, 2);
      // Coletada volta na hierarquia das extensões.
      final result = await store.fetchSources(
        movie,
        null,
        SourceSearchMode.simultaneous,
        3,
      );
      expect(result.sources.map((s) => s.addonName), [
        for (var i = 0; i < 6; i++) 'e$i.invalid',
      ]);
      expect(maxInFlight, lessThanOrEqualTo(3));
    });
  });

  group('reprodução rápida: primeira fonte boa toca', () {
    bool ready(
      StreamSource s, {
      Set<SourceQuality> allowed = const {...SourceQuality.values},
      int? maxHeight,
      int? runtimeMinutes,
      bool avoidHeavyCodec = false,
    }) => sourceIsFastStartReady(
      s,
      allowed: allowed,
      hierarchy: defaultSourceHierarchy,
      languagePrimary: 'pt',
      maxHeight: maxHeight,
      runtimeMinutes: runtimeMinutes,
      avoidHeavyCodec: avoidHeavyCodec,
    );

    test('português 1080p HTTP libera sem esperar o resto', () {
      expect(ready(_src('Filme 1080p dublado', 'https://e/pt1080')), isTrue);
      expect(ready(_src('Filme 2160p dublado', 'https://e/pt4k')), isTrue);
    });

    test('inglês, 720p com teto 1080 e CAM esperam a busca completa', () {
      expect(ready(_src('Filme 1080p english', 'https://e/en')), isFalse);
      expect(ready(_src('Filme 720p dublado', 'https://e/pt720')), isFalse);
      expect(ready(_src('Filme CAM dublado', 'https://e/cam')), isFalse);
      expect(ready(_src('Filme dublado', 'https://e/semq')), isFalse);
    });

    test('teto do aparelho/filtro vira o alvo: 720p basta na TV fraca', () {
      expect(
        ready(_src('Filme 720p dublado', 'https://e/pt720'), maxHeight: 720),
        isTrue,
      );
      expect(
        ready(
          _src('Filme 720p dublado', 'https://e/pt720b'),
          allowed: {SourceQuality.q720, SourceQuality.q480},
        ),
        isTrue,
      );
      // Acima do teto nunca libera começo rápido.
      expect(
        ready(_src('Filme 1080p dublado', 'https://e/pt1080c'), maxHeight: 720),
        isFalse,
      );
    });

    test('sinal: bitrate absurdo e codec pesado na TV esperam', () {
      expect(
        ready(
          _src(
            'Filme 1080p dublado',
            'https://e/gigante',
            sizeBytes: 40 << 30,
          ),
          runtimeMinutes: 90,
        ),
        isFalse,
      );
      expect(
        ready(
          _src('Filme 1080p dublado HEVC', 'https://e/hevc'),
          avoidHeavyCodec: true,
        ),
        isFalse,
      );
      // P2P nunca é começo rápido do automático.
      expect(
        ready(
          const StreamSource(
            addonId: 'a',
            addonName: 'a',
            title: 'Filme 1080p dublado',
            infoHash: '0123456789abcdef0123456789abcdef01234567',
          ),
        ),
        isFalse,
      );
    });
  });
}
