import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/media_merge.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';

void main() {
  standardizedPageTests();
  group('página unificada: prioridade do tipo, melhor serviço depois', () {
    test('prioridade do tipo manda, reserva completa o que falta', () {
      final merged = mergeMediaSources(
        {
          'simkl': const MediaItem(
            title: 'Titulo Simkl',
            simklId: 1,
            endpointType: 'tv',
            overview: 'English synopsis',
            ids: {'imdb': 'tt1'},
          ),
          'tmdb': const MediaItem(
            title: 'Titulo TMDB',
            endpointType: 'tv',
            externalPosterUrl: 'https://img/poster.jpg',
            ids: {'tmdb': '9'},
          ),
        },
        origin: 'simkl',
      );
      // Série aberta pelo Simkl: TMDB é a prioridade de
      // metadado, a página não 'é do Simkl'.
      expect(merged.title, 'Titulo TMDB');
      expect(merged.externalPosterUrl, 'https://img/poster.jpg');
      expect(merged.simklId, 1);
      expect(merged.ids['tmdb'], '9');
      expect(merged.ids['imdb'], 'tt1');
      expect(merged.sources.first, 'tmdb');
    });

    test('sinopse localizada do TMDB vence a em inglês da origem', () {
      final merged = mergeMediaSources(
        {
          'simkl': const MediaItem(
            title: 'X',
            simklId: 1,
            endpointType: 'movies',
            overview: 'English synopsis',
          ),
        },
        origin: 'simkl',
        localizedOverview: 'Sinopse em português.',
      );
      expect(merged.overview, 'Sinopse em português.');
    });

    test('sinopse curta da fonte prioritária não rebaixa a completa', () {
      const completa =
          'Em um futuro sem sol, os humanos viram plantas para '
          'produzir oxigênio, e um jovem desesperado passa pela '
          'transformação e descobre uma conspiração que muda '
          'tudo o que ele sabia sobre o mundo em que vive.';
      final merged = mergeMediaSources(
        {
          'anilist': const MediaItem(
            title: 'Anime',
            endpointType: 'anime',
            overview: 'A boy becomes a plant.',
            ids: {'anilist': '5'},
          ),
          'simkl': const MediaItem(
            title: 'Anime',
            simklId: 3,
            endpointType: 'anime',
            overview: completa,
          ),
        },
        origin: 'simkl',
        overviewLanguage: 'pt-BR',
      );
      expect(merged.overview, completa);
    });

    test('localizada curta não rebaixa completa no mesmo idioma', () {
      const completa =
          'A apresentadora de um canal de vendas vai até a zona '
          'rural para recuperar seu programa na TV, só que um '
          'fazendeiro misterioso abala os planos e o coração dela '
          'de um jeito que ela nunca imaginou que fosse possível.';
      final merged = mergeMediaSources(
        {
          'simkl': const MediaItem(
            title: 'X',
            simklId: 1,
            endpointType: 'tv',
            overview: completa,
          ),
        },
        origin: 'simkl',
        localizedOverview: 'Uma apresentadora vai ao interior.',
        overviewLanguage: 'pt-BR',
      );
      expect(merged.overview, completa);
    });

    test('português curto vence inglês longo', () {
      final merged = mergeMediaSources(
        {
          'simkl': const MediaItem(
            title: 'X',
            simklId: 1,
            endpointType: 'movies',
            overview:
                'In a future without the sun, humans turn into '
                'plants to produce oxygen, and a desperate young '
                'man discovers a conspiracy that changes the world '
                'and everything that he thought he knew about it.',
          ),
        },
        origin: 'simkl',
        localizedOverview: 'Um jovem vira planta e descobre a verdade.',
        overviewLanguage: 'pt-BR',
      );
      expect(
        merged.overview,
        'Um jovem vira planta e descobre a verdade.',
      );
    });

    test('anime aberto pela AniList: capa dela, Simkl completa', () {
      final merged = mergeMediaSources(
        {
          'anilist': const MediaItem(
            title: 'Anime',
            endpointType: 'anime',
            externalPosterUrl: 'https://img/anilist.jpg',
            ids: {'anilist': '5', 'mal': '7'},
          ),
          'simkl': const MediaItem(
            title: 'Anime Simkl',
            simklId: 3,
            endpointType: 'anime',
            overview: 'Synopsis',
          ),
        },
        origin: 'anilist',
      );
      expect(merged.externalPosterUrl, 'https://img/anilist.jpg');
      expect(merged.overview, 'Synopsis');
      expect(merged.simklId, 3);
    });

    test('classificação mais restritiva nunca afrouxa na mescla', () {
      final merged = mergeMediaSources(
        {
          'anilist': const MediaItem(
            title: 'A',
            endpointType: 'anime',
            certification: 'Rx',
          ),
          'simkl': const MediaItem(
            title: 'A',
            simklId: 1,
            endpointType: 'anime',
            certification: 'PG-13',
          ),
        },
        origin: 'simkl',
      );
      expect(merged.certification, 'Rx');
    });

    test('relacionados unem sem duplicar, prioridade primeiro', () {
      MediaItem rel(String t, int id) =>
          MediaItem(title: t, simklId: id, endpointType: 'tv');
      final merged = mergeMediaSources(
        {
          'simkl': MediaItem(
            title: 'X',
            simklId: 1,
            endpointType: 'tv',
            relations: [rel('A', 2)],
          ),
          'tmdb': MediaItem(
            title: 'X',
            endpointType: 'tv',
            relations: [rel('A', 2), rel('B', 3)],
          ),
        },
        origin: 'simkl',
      );
      expect(merged.relations.map((r) => r.title), ['A', 'B']);
    });

    test('anime aberto pelo Simkl: AniList na frente', () {
      final merged = mergeMediaSources(
        {
          'simkl': const MediaItem(
            title: 'Anime Simkl',
            simklId: 3,
            endpointType: 'anime',
            externalPosterUrl: 'https://img/simkl.jpg',
          ),
          'anilist': const MediaItem(
            title: 'Anime AniList',
            endpointType: 'anime',
            externalPosterUrl: 'https://img/anilist.jpg',
            ids: {'anilist': '5'},
          ),
          'tmdb': const MediaItem(
            title: 'Anime TMDB',
            endpointType: 'anime',
            overview: 'Sinopse em português.',
            ids: {'tmdb': '9'},
          ),
        },
        origin: 'simkl',
        localizedOverview: 'Sinopse em português.',
      );
      expect(merged.title, 'Anime AniList');
      expect(merged.externalPosterUrl, 'https://img/anilist.jpg');
      expect(merged.overview, 'Sinopse em português.');
      expect(merged.sources, ['anilist', 'tmdb', 'simkl']);
      expect(merged.simklId, 3);
    });

    test('pareamento por nome só título exato e ano próximo', () {
      const item = MediaItem(
        title: 'Ação Final',
        endpointType: 'anime',
        year: 2026,
        altTitles: [AltTitle(name: 'Final Action')],
      );
      expect(
        sameTitleCandidate(
          item,
          candidateTitles: ['acao final'],
          candidateYear: 2025,
        ),
        isTrue,
      );
      expect(
        sameTitleCandidate(
          item,
          candidateTitles: ['Final Action'],
          candidateYear: 2026,
        ),
        isTrue,
      );
      expect(
        sameTitleCandidate(
          item,
          candidateTitles: ['Ação Final 2'],
          candidateYear: 2026,
        ),
        isFalse,
      );
      expect(
        sameTitleCandidate(
          item,
          candidateTitles: ['Ação Final'],
          candidateYear: 2020,
        ),
        isFalse,
      );
    });
  });

  group('episódios unificados', () {
    test('união completa episódio e campo que falta', () {
      final merged = mergeEpisodeLists([
        const [EpisodeItem(number: 1, season: 1, title: 'Um')],
        const [
          EpisodeItem(
            number: 1,
            season: 1,
            description: 'Sinopse',
            imgPath: 'https://img/1.jpg',
          ),
          EpisodeItem(number: 2, season: 1, title: 'Dois'),
        ],
      ]);
      expect(merged.length, 2);
      expect(merged.first.title, 'Um');
      expect(merged.first.description, 'Sinopse');
      expect(merged.first.imgPath, 'https://img/1.jpg');
      expect(merged.last.title, 'Dois');
    });
  });

  group('elenco unificado', () {
    test('TMDB primeiro, extensão completa sem duplicar', () {
      final cast = mergeCast(
        const [CastMember(name: 'Ana', character: 'Heroína')],
        castFromExtensionMeta({
          'cast': ['Ana', 'Beto'],
        }),
      );
      expect(cast.map((c) => c.name), ['Ana', 'Beto']);
      expect(cast.first.character, 'Heroína');
    });

    test('ponte IMDb→TMDB só aceita a rota do tipo certo', () {
      final j = {
        'movie_results': [
          {'id': 10},
        ],
        'tv_results': [
          {'id': 20},
        ],
      };
      expect(TmdbApi.parseFindByImdb(j, 'movie'), '10');
      expect(TmdbApi.parseFindByImdb(j, 'tv'), '20');
      expect(TmdbApi.parseFindByImdb(const {}, 'tv'), isNull);
    });
  });
}

void standardizedPageTests() {
  group('página padronizada e disponível em', () {
    test('anime pareado lista AniList, TMDB, Simkl e MAL', () {
      const item = MediaItem(
        title: 'Anime',
        simklId: 3,
        endpointType: 'anime',
        ids: {'anilist': '5', 'mal': '7', 'tmdb': '9'},
        sources: ['anilist'],
      );
      expect(
        availableSourcesOf(item, present: const ['simkl', 'tmdb']),
        ['anilist', 'tmdb', 'simkl', 'mal'],
      );
      expect(mediaSourceLabel('anilist'), 'AniList');
    });

    test('filme só extensão não inventa serviço', () {
      const item = MediaItem(
        title: 'Filme',
        endpointType: 'movies',
        sourceId: 'tt1',
        ids: {'imdb': 'tt1'},
      );
      expect(availableSourcesOf(item), ['extension']);
    });

    test('selo do card: três fontes, prioridade do tipo na frente', () {
      // Anime aberto pelo Simkl, pareado com AniList e TMDB:
      // três ícones, AniList (prioridade de anime) na frente.
      const anime = MediaItem(
        title: 'Anime',
        simklId: 3,
        endpointType: 'anime',
        ids: {'anilist': '5', 'tmdb': '9'},
        sources: ['simkl'],
      );
      expect(cardSourcesOf(anime), ['anilist', 'tmdb', 'simkl']);
      // Filme aberto pela extensão, pareado TMDB+Simkl+Trakt:
      // TMDB na frente, extensão por último.
      const filme = MediaItem(
        title: 'Filme',
        simklId: 4,
        endpointType: 'movies',
        sourceId: 'tt1',
        ids: {'tmdb': '9', 'trakt': '2'},
        sources: ['extension'],
      );
      expect(cardSourcesOf(filme), ['tmdb', 'simkl', 'trakt', 'extension']);
      // Só Simkl conhecido: um ícone só, nada inventado.
      const so = MediaItem(title: 'X', simklId: 1, endpointType: 'anime');
      expect(cardSourcesOf(so), ['simkl']);
    });

    test('selo do card esvanece carta a carta', () {
      expect(cardSourceOpacity(0), 1.0);
      expect(cardSourceOpacity(1), lessThan(cardSourceOpacity(0)));
      expect(cardSourceOpacity(2), lessThan(cardSourceOpacity(1)));
      expect(cardSourceOpacity(5), greaterThan(0));
    });

    test('ordem de seções é a mesma pra todo tipo', () {
      expect(detailSectionOrder.first, contains('capa'));
      expect(
        detailSectionOrder.indexOf('episódios'),
        lessThan(detailSectionOrder.indexOf('elenco')),
      );
      expect(detailSectionOrder.last, 'palavras-chave');
    });
  });
}
