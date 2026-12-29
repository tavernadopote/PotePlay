// Tag adulta do Detalhe (21/12/2026): clicar Hentai abria o
// Descobrir vazio porque o slug não existe no endpoint de
// gêneros do Simkl (volta null) e o ocultar-adulto cortava o
// resto. Agora vira tag explícita: adulto opta pelo clique,
// infantil nunca vê.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/local_base.dart';
import 'package:poteplay/privacy.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalBase.clearForTest();
    // Estes testes lembram título adulto de propósito.
    PrivacyGuard.neverRegisterAdult = false;
    profileStore.profiles = const [
      Profile(id: 'adulto', name: 'Adulto', hideAdult: true),
    ];
    profileStore.activeId = 'adulto';
  });
  tearDown(LocalBase.clearForTest);

  test('chip Hentai vira tag, chip suportado continua gênero', () {
    const supported = {'all', 'action', 'harem', 'ecchi', 'sci-fi'};
    final hentai = detailChipDiscoverFilters(
      'anime',
      'Hentai',
      supportedGenreSlugs: supported,
    );
    expect(hentai.genre, 'all');
    expect(hentai.tag, 'Hentai');
    expect(hentai.isAdultTag, isTrue);

    final harem = detailChipDiscoverFilters(
      'anime',
      'Harem',
      supportedGenreSlugs: supported,
    );
    expect(harem.genre, 'harem');
    expect(harem.hasTag, isFalse);

    expect(
      hentai.copyWith(clearTag: true).hasTag,
      isFalse,
      reason: 'trocar o filtro no painel limpa a tag',
    );
  });

  test('Rx e tag adulta contam como adulto pra trava de perfil', () {
    const rx = MediaItem(
      title: 'Rx',
      endpointType: 'anime',
      certification: 'Rx',
    );
    expect(rx.certificationAge, 18);
    expect(rx.looksAdult, isTrue);
    const tagged = MediaItem(
      title: 'Tag',
      endpointType: 'anime',
      tags: ['18 restricted'],
    );
    expect(tagged.looksAdult, isTrue);
  });

  test('PG-13 não borra: elenco adulto é demografia, não conteúdo', () {
    // Me and the Alien MuMu (relato Leandro, 28/12/2026): PG-13
    // no Detalhe, capa borrada no Continuar pela tag AniList
    // "Primarily Adult Cast" — elenco adulto, não conteúdo.
    const mumu = MediaItem(
      title: 'Me and the Alien MuMu',
      endpointType: 'anime',
      genres: ['Comedy', 'Mystery', 'Sci-Fi', 'Slice of Life'],
      tags: ['Educational', 'College', 'Primarily Adult Cast', 'Seinen'],
    );
    expect(mumu.looksAdult, isFalse);
    expect(
      mumu.mergedWith(
        const MediaItem(title: 'Me and the Alien MuMu', certification: 'PG-13'),
      ).looksAdult,
      isFalse,
    );
    expect(isAdultChipLabel('Primarily Adult Cast'), isFalse);
    expect(
      const DiscoverFilters(type: 'anime', tag: 'Primarily Adult Cast')
          .isAdultTag,
      isFalse,
    );

    // Classificação conhecida abaixo de 18 vence sinal fraco.
    const ecchiPg13 = MediaItem(
      title: 'Ecchi PG-13',
      endpointType: 'anime',
      genres: ['Ecchi', 'Comedy'],
      certification: 'PG-13',
    );
    expect(ecchiPg13.looksAdult, isFalse);
    // Sem classificação, ecchi continua sinal adulto.
    const ecchiSemFaixa = MediaItem(
      title: 'Ecchi sem faixa',
      endpointType: 'anime',
      genres: ['Ecchi'],
    );
    expect(ecchiSemFaixa.looksAdult, isTrue);
    // Hentai é adulto mesmo com classificação errada.
    const hentaiPg13 = MediaItem(
      title: 'Hentai PG-13',
      endpointType: 'anime',
      genres: ['Hentai'],
      certification: 'PG-13',
    );
    expect(hentaiPg13.looksAdult, isTrue);
  });

  test('opt-in explícito vale pro adulto, nunca pro infantil', () {
    const adult = MediaItem(
      title: 'Adulto',
      endpointType: 'anime',
      genres: ['Hentai'],
      certification: 'Rx',
    );
    // Ocultar adulto ligado: recomendação/lista comum corta.
    expect(profileVisibleItems([adult]), isEmpty);
    // Clique explícito na tag: página da tag mostra.
    expect(profileVisibleItems([adult], explicitAdultOptIn: true), [adult]);

    profileStore.profiles = const [
      Profile(id: 'kid', name: 'Kid', kid: true, ageCeiling: 16),
    ];
    profileStore.activeId = 'kid';
    expect(
      profileVisibleItems([adult], explicitAdultOptIn: true),
      isEmpty,
      reason: 'infantil não vaza nem com opt-in',
    );
    expect(isAdultChipLabel('Hentai'), isTrue);
  });

  test('base local acha tag por gênero, tag e classificação Rx', () async {
    await localBase.remember(const [
      MediaItem(
        title: 'Por gênero',
        simklId: 1,
        endpointType: 'anime',
        genres: ['Hentai'],
      ),
      MediaItem(
        title: 'Por tag',
        simklId: 2,
        endpointType: 'anime',
        tags: ['Hentai'],
      ),
      MediaItem(
        title: 'Por Rx',
        simklId: 3,
        endpointType: 'anime',
        certification: 'Rx',
      ),
      MediaItem(
        title: 'Comum',
        simklId: 4,
        endpointType: 'anime',
        genres: ['Comedy'],
        certification: 'TV-14',
      ),
    ]);
    final found = await localBase.browse(
      const DiscoverFilters(type: 'anime', tag: 'Hentai'),
    );
    expect(
      found.map((e) => e.title),
      containsAll(['Por gênero', 'Por tag', 'Por Rx']),
    );
    expect(found.map((e) => e.title), isNot(contains('Comum')));
  });

  test('AniList: Hentai vai como gênero, tema vai como tag', () {
    expect(
      AniListApi.variablesFor('Hentai', page: 1, sort: 'popular-this-month'),
      containsPair('genres', ['Hentai']),
    );
    expect(
      AniListApi.variablesFor('school', page: 1, sort: 'popular-this-month'),
      containsPair('tags', ['School']),
    );
  });

  test('AniList: página da tag parseia adulto com MAL e Rx', () async {
    Map<String, dynamic>? sent;
    final api = AniListApi(
      client: MockClient((req) async {
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'data': {
                'Page': {
                  'pageInfo': {'total': 1, 'hasNextPage': false},
                  'media': [
                    {
                      'id': 10,
                      'idMal': 20,
                      'title': {'romaji': 'Titulo Adulto', 'english': 'Adult'},
                      'format': 'OVA',
                      'status': 'FINISHED',
                      'episodes': 2,
                      'duration': 30,
                      'seasonYear': 2002,
                      'averageScore': 65,
                      'genres': ['Hentai'],
                      'isAdult': true,
                      'description': 'Sinopse',
                      'coverImage': {'large': 'https://img/capa.jpg'},
                      'tags': [
                        {'name': 'Harem', 'isAdult': true},
                      ],
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      }),
    );
    final page = await api.tagPage('Hentai');
    expect((sent!['variables'] as Map)['genres'], ['Hentai']);
    expect(page.total, 1);
    final item = page.items.single;
    expect(item.title, 'Titulo Adulto');
    expect(item.malId, '20');
    expect(item.ids['anilist'], '10');
    expect(item.certification, 'Rx');
    expect(item.looksAdult, isTrue);
    expect(item.animeType, 'ovas');
    expect(item.sources, ['anilist']);
  });
}
