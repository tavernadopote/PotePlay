// Exportar/importar configuração sem segredos + clonar perfil
// + abas visíveis por perfil + áudio/legenda lembrados por série.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/config_transfer.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('sanitizeTransferUrl', () {
    test('tira usuário, query e fragmento (token não viaja)', () {
      final r = sanitizeTransferUrl(
        'https://user:pass@exemplo.com/manifest.json?token=abc#x',
      );
      expect(r.url, 'https://exemplo.com/manifest.json');
      expect(r.stripped, isTrue);
    });

    test('URL limpa passa intacta; esquema estranho é recusado', () {
      expect(sanitizeTransferUrl('https://a.b/c.m3u').stripped, isFalse);
      expect(sanitizeTransferUrl('file:///etc/passwd').url, isNull);
      expect(sanitizeTransferUrl('não é url').url, isNull);
      expect(sanitizeTransferUrl(null).url, isNull);
    });
  });

  group('buildConfigTransfer (exportar)', () {
    test('nenhum segredo sai: PIN, tokens, Xtream, query de extensão', () {
      final bundle = buildConfigTransfer(
        profiles: const [
          Profile(id: 'padrao', name: 'Principal', pinHash: 'hashsecreto'),
        ],
        settingsByProfileId: {
          'padrao': {
            'theme_mode': 'light',
            'simkl_access_token': 'TOKEN',
            'tmdb_api_key': 'CHAVE',
            'visible_tabs': ['inicio', 'canais'],
          },
        },
        rawAddons: [
          {
            'manifestUrl': 'https://ext.exemplo/manifest.json?token=abc',
            'manifest': {
              'id': 'ext1',
              'name': 'Ext Um',
              'types': ['movie'],
              'resources': ['stream'],
              'configToken': 'NAO',
            },
            'enabled': false,
          },
        ],
        rawChannelPlaylists: [
          {
            'id': 'pl1',
            'name': 'Minha Xtream',
            'kind': 'xtream',
            'server': 'http://srv.exemplo:8080',
            'username': 'usuario',
            'password': 'senha',
            'mac': 'AA:BB',
            'channels': [
              {'name': 'Canal', 'url': 'http://srv.exemplo/live/u/s/1.ts'},
            ],
          },
          {
            'id': 'pl2',
            'name': 'Lista M3U',
            'kind': 'm3u',
            'sourceUrl': 'https://listas.exemplo/tv.m3u?token=xyz',
            'channels': [],
          },
        ],
        overviewLang: 'en',
        discoverSource: 'tmdb',
        epgUrl: 'https://epg.exemplo/guia.xml?key=123',
      );
      final text = encodeConfigTransfer(bundle);
      for (final secret in [
        'hashsecreto',
        'TOKEN',
        'CHAVE',
        'token=abc',
        'NAO',
        'usuario',
        'senha',
        'AA:BB',
        'token=xyz',
        'key=123',
        '/live/u/s/',
      ]) {
        expect(text, isNot(contains(secret)), reason: 'vazou: $secret');
      }
      expect(bundle.profiles.single.settings['theme_mode'], 'light');
      expect(bundle.profiles.single.settings['visible_tabs'], [
        'inicio',
        'canais',
      ]);
      expect(bundle.extensions.single.needsReconfigure, isTrue);
      expect(bundle.extensions.single.enabled, isFalse);
      final xtream = bundle.channelLists.first;
      expect(xtream.server, 'http://srv.exemplo:8080');
      expect(xtream.needsReauth, isTrue);
      expect(bundle.channelLists.last.needsReauth, isTrue);
      expect(bundle.epgUrl, 'https://epg.exemplo/guia.xml');
    });
  });

  group('decodeConfigTransfer (importar defensivo)', () {
    test('formato, versão e JSON inválidos são recusados', () {
      expect(() => decodeConfigTransfer('{lixo'), throwsFormatException);
      expect(
        () => decodeConfigTransfer('{"format":"outro","version":1}'),
        throwsFormatException,
      );
      expect(
        () => decodeConfigTransfer('{"format":"poteplay-config","version":99}'),
        throwsFormatException,
      );
      expect(
        () => decodeConfigTransfer('x' * (maxConfigTransferBytes + 1)),
        throwsFormatException,
      );
    });

    test('arquivo adulterado com segredos: tudo é ignorado/sanitizado', () {
      final bundle = decodeConfigTransfer(
        jsonEncode({
          'format': 'poteplay-config',
          'version': 1,
          'app': {'tmdbApiKey': 'CHAVE', 'overviewLang': 'en'},
          'profiles': [
            {
              'name': 'Criança',
              'kid': true,
              'ageCeiling': 99,
              'pinHash': 'hash',
              'settings': {
                'font_scale': 99,
                'palette': 'inexistente',
                'simkl_refresh_token': 'TOKEN',
                'visible_tabs': ['canais', 'configuracoes', 'lixo'],
              },
            },
            {'name': '   '},
          ],
          'extensions': [
            {
              'manifestUrl': 'https://e.exemplo/manifest.json?token=abc',
              'manifest': {'id': 'e1', 'name': 'E1'},
            },
            {'manifestUrl': 'javascript:alert(1)', 'manifest': {}},
          ],
          'channelLists': [
            {
              'name': 'X',
              'kind': 'xtream',
              'server': 'http://u:p@srv.exemplo?x=1',
              'username': 'u',
              'password': 'p',
            },
          ],
        }),
      );
      expect(bundle.profiles, hasLength(1));
      final profile = bundle.profiles.single;
      expect(profile.ageCeiling, 0); // teto inválido cai no mais seguro
      expect(profile.settings['font_scale'], 1.4); // limitado à faixa da UI
      expect(profile.settings.containsKey('palette'), isFalse);
      expect(profile.settings.containsKey('simkl_refresh_token'), isFalse);
      expect(profile.settings['visible_tabs'], ['canais']);
      expect(bundle.extensions, hasLength(1));
      expect(
        bundle.extensions.single.manifestUrl,
        'https://e.exemplo/manifest.json',
      );
      expect(bundle.channelLists.single.server, 'http://srv.exemplo');
      expect(bundle.channelLists.single.needsReauth, isTrue);
      expect(bundle.overviewLang, 'en');
    });

    test('ida e volta preserva o pacote', () {
      const original = ConfigTransferBundle(
        profiles: [
          TransferredProfile(
            name: 'Principal',
            settings: {'theme_mode': 'dark'},
          ),
        ],
        overviewLang: 'pt',
      );
      final back = decodeConfigTransfer(encodeConfigTransfer(original));
      expect(back.profiles.single.name, 'Principal');
      expect(back.profiles.single.settings['theme_mode'], 'dark');
      expect(back.overviewLang, 'pt');
    });
  });

  group('applyConfigTransfer', () {
    test(
      'cria perfil sem PIN, aplica settings e não sobrescreve credencial local',
      () async {
        SharedPreferences.setMockInitialValues({
          'addons_v1': jsonEncode([
            {
              'manifestUrl': 'https://e.exemplo/manifest.json?token=meu',
              'manifest': {'id': 'e1', 'name': 'E1'},
              'enabled': true,
            },
          ]),
          'channel_playlists_v1': jsonEncode([
            {
              'id': 'plLocal',
              'name': 'Minha Xtream',
              'kind': 'xtream',
              'server': 'http://srv.exemplo:8080',
              'username': 'u',
              'password': 'p',
              'channels': [],
            },
          ]),
        });
        final store = ProfileStore();
        await store.load();
        final settings = AppSettings();
        await settings.loadForProfile(store.activeId);

        final report = await applyConfigTransferJson(
          jsonEncode({
            'format': 'poteplay-config',
            'version': 1,
            'profiles': [
              {
                'name': 'Principal',
                'emoji': '🦊',
                'settings': {
                  'theme_mode': 'light',
                  'visible_tabs': ['inicio', 'lista'],
                },
              },
              {
                'name': 'Visita',
                'settings': {'palette': 'nord'},
              },
            ],
            'extensions': [
              {
                'manifestUrl': 'https://e.exemplo/manifest.json',
                'manifest': {'id': 'e1', 'name': 'E1'},
              },
              {
                'manifestUrl': 'https://nova.exemplo/manifest.json',
                'manifest': {'id': 'e2', 'name': 'E2'},
                'needsReconfigure': true,
              },
            ],
            'channelLists': [
              {
                'name': 'Minha Xtream',
                'kind': 'xtream',
                'server': 'http://srv.exemplo:8080',
              },
              {
                'name': 'Outra Xtream',
                'kind': 'xtream',
                'server': 'http://outro.exemplo',
              },
            ],
          }),
          profileStore: store,
          settings: settings,
        );

        expect(report.profilesUpdated, 1);
        expect(report.profilesCreated, 1);
        expect(report.extensionsAdded, 1);
        expect(report.extensionsSkipped, 1);
        expect(report.channelListsAdded, 1);
        expect(report.channelListsSkipped, 1);
        expect(report.needsReauth, ['Outra Xtream']);
        expect(report.needsReconfigure, ['E2']);
        expect(report.needsStoreReload, isTrue);

        // Perfil ativo atualizado na hora (tema + abas).
        expect(settings.themeMode.name, 'light');
        expect(settings.visibleTabs, {AppTab.inicio, AppTab.lista});
        final visita = store.profiles.firstWhere((p) => p.name == 'Visita');
        expect(visita.hasPin, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('profile_${visita.id}_palette'), 'nord');
        // Credencial local intacta; lista nova entra vazia.
        final playlists =
            jsonDecode(prefs.getString('channel_playlists_v1')!) as List;
        expect(playlists.first['password'], 'p');
        expect(playlists.last['channels'], isEmpty);
        expect(playlists.last.containsKey('password'), isFalse);
        final addons = jsonDecode(prefs.getString('addons_v1')!) as List;
        expect(addons.first['manifestUrl'], contains('token=meu'));
      },
    );

    test('exportar do aparelho não leva token Simkl nem chave TMDB', () async {
      SharedPreferences.setMockInitialValues({
        'simkl_access_token': 'TOKEN',
        'tmdb_api_key': 'CHAVE',
        'theme_mode': 'light',
      });
      final store = ProfileStore();
      await store.load();
      final settings = AppSettings();
      await settings.loadForProfile(store.activeId);
      final text = await exportConfigTransferJson(
        profileStore: store,
        settings: settings,
      );
      expect(text, isNot(contains('TOKEN')));
      expect(text, isNot(contains('CHAVE')));
      expect(text, contains('"theme_mode": "light"'));
    });
  });

  group('ProfileStore.clone', () {
    test('copia cara e configurações, sem PIN e sem token Simkl', () async {
      SharedPreferences.setMockInitialValues({
        'theme_mode': 'light',
        'palette': 'nord',
        'visible_tabs': ['inicio'],
        'simkl_access_token': 'TOKEN',
        'tmdb_api_key': 'CHAVE',
        'progress_tv_1': '123',
      });
      final store = ProfileStore();
      await store.load();
      await store.update(
        store.active.copyWith(
          emoji: '🦊',
          pinHash: Profile.hashPin('padrao', '1234'),
        ),
      );
      final clone = await store.clone('padrao');
      expect(clone, isNotNull);
      expect(clone!.name, 'Principal (cópia)');
      expect(clone.emoji, '🦊');
      expect(clone.hasPin, isFalse);
      expect(store.activeId, 'padrao'); // não troca o ativo
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('profile_${clone.id}_theme_mode'), 'light');
      expect(prefs.getString('profile_${clone.id}_palette'), 'nord');
      expect(prefs.getStringList('profile_${clone.id}_visible_tabs'), [
        'inicio',
      ]);
      expect(prefs.getString('profile_${clone.id}_simkl_access_token'), isNull);
      expect(prefs.getString('profile_${clone.id}_progress_tv_1'), isNull);
      expect(await store.clone('inexistente'), isNull);
    });
  });

  group('abas visíveis', () {
    test('nunca esconde todas; persiste por perfil', () async {
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      for (final tab in AppTab.values.skip(1)) {
        expect(settings.setTabVisible(tab, false), isTrue);
      }
      expect(settings.visibleTabs, {AppTab.inicio});
      expect(settings.setTabVisible(AppTab.inicio, false), isFalse);
      expect(settings.visibleTabs, {AppTab.inicio});
      expect(settings.visibleTabsOrdered.single.shellIndex, 0);

      final reloaded = AppSettings();
      await reloaded.loadForProfile('padrao');
      expect(reloaded.visibleTabs, {AppTab.inicio});
      // Outro perfil não herda.
      final other = AppSettings();
      await other.loadForProfile('p999');
      expect(other.visibleTabs, {...AppTab.values});
    });

    test('sanitizeVisibleTabs: lixo ou vazio = todas', () {
      expect(sanitizeVisibleTabs(const []), {...AppTab.values});
      expect(sanitizeVisibleTabs(const ['lixo', 42]), {...AppTab.values});
      expect(sanitizeVisibleTabs(const ['canais', 'canais']), {AppTab.canais});
    });
  });

  group('áudio/legenda por série', () {
    test('lembra, persiste por perfil e respeita legenda desligada', () async {
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      settings.rememberSeriesAudio(
        'simkl:1',
        language: 'por',
        title: 'Português (dublado)',
      );
      settings.rememberSeriesSubtitle('simkl:1', off: true);
      final pref = settings.seriesTrackPreference('simkl:1')!;
      expect(pref.audioLanguage, 'pt'); // alias vira código canônico
      expect(pref.audioTitle, 'Português (dublado)');
      expect(pref.subtitleOff, isTrue);

      final reloaded = AppSettings();
      await reloaded.loadForProfile('padrao');
      expect(
        reloaded.seriesTrackPreference('simkl:1')?.audioTitle,
        pref.audioTitle,
      );
      final other = AppSettings();
      await other.loadForProfile('p999');
      expect(other.seriesTrackPreference('simkl:1'), isNull);

      settings.forgetSeriesTracks('simkl:1');
      expect(settings.seriesTrackPreference('simkl:1'), isNull);
    });

    test('teto de entradas com LRU (mais antiga sai)', () async {
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      for (var i = 0; i < AppSettings.maxSeriesTrackPrefs + 5; i++) {
        settings.rememberSeriesAudio('simkl:$i', language: 'ja');
      }
      expect(settings.seriesTrackPrefs.length, AppSettings.maxSeriesTrackPrefs);
      expect(settings.seriesTrackPreference('simkl:0'), isNull);
      expect(
        settings.seriesTrackPreference(
          'simkl:${AppSettings.maxSeriesTrackPrefs + 4}',
        ),
        isNotNull,
      );
    });

    test('pickRememberedTrackIndex: título ganha, idioma é reserva', () {
      const tracks = [
        (language: 'pt', title: 'Português'),
        (language: 'por', title: 'Português (dublado)'),
        (language: 'ja', title: 'Japonês'),
      ];
      expect(
        pickRememberedTrackIndex(
          tracks,
          language: 'pt',
          title: 'português (dublado)',
        ),
        1,
      );
      expect(pickRememberedTrackIndex(tracks, language: 'ja'), 2);
      expect(
        pickRememberedTrackIndex(tracks, language: 'en', title: 'Sumiu'),
        -1,
      );
      expect(pickRememberedTrackIndex(tracks), -1);
    });
  });
}
