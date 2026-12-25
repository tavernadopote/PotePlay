import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/channels.dart';
import 'package:shared_preferences/shared_preferences.dart';

Channel ch(
  String name,
  String url, {
  String? playlistId,
  String? group,
  String? logo,
}) => Channel(
  name: name,
  url: url,
  playlistId: playlistId,
  group: group,
  logo: logo,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('mescla variantes de qualidade/codec/fonte num canal só', () {
    final merged = mergeChannelVariants([
      ch('Pluto TV Esporte', 'https://a/esporte.m3u8', playlistId: 'p1'),
      ch(
        'Pluto TV Esporte Full HD',
        'https://b/esporte.m3u8',
        playlistId: 'p2',
        logo: 'https://x/logo.png',
      ),
      ch('Pluto TV Esporte 4K', 'https://c/esporte.m3u8', playlistId: 'p2'),
      ch('Pluto TV Esporte H265', 'https://d/esporte.m3u8', playlistId: 'p3'),
      ch('Pluto TV Esporte 2', 'https://a/esporte2.m3u8', playlistId: 'p1'),
      ch('Globo', 'https://a/globo.m3u8', playlistId: 'p1'),
    ]);
    // Esporte mesclado + Esporte 2 (outro canal) + Globo.
    expect(merged, hasLength(3));
    final esporte = merged.first;
    expect(esporte.name, 'Pluto TV Esporte');
    expect(esporte.mergedVariants, hasLength(4));
    expect(esporte.logo, 'https://x/logo.png');
    // Melhor qualidade primeiro na fila de tentativa.
    expect(esporte.mergedVariants.first.url, 'https://c/esporte.m3u8');
    expect(
      esporte.mergedVariants.map((v) => v.url),
      containsAll([
        'https://a/esporte.m3u8',
        'https://b/esporte.m3u8',
        'https://d/esporte.m3u8',
      ]),
    );
  });

  test('teto do aparelho: variante acima fora, canal só acima some', () {
    final channels = [
      ch('Canal Filme 4K', 'https://a/filme4k.m3u8', playlistId: 'p1'),
      ch('Canal Filme HD', 'https://a/filmehd.m3u8', playlistId: 'p1'),
      ch('Canal Só 4K', 'https://a/so4k.m3u8', playlistId: 'p1'),
      ch('Canal Sem Qualidade', 'https://a/sem.m3u8', playlistId: 'p1'),
    ];
    final capped = mergeChannelVariants(channels, ceilingHeight: 1080);
    expect(capped.map((c) => c.name), ['Canal Filme', 'Canal Sem Qualidade']);
    expect(capped.first.mergedVariants.single.url, 'https://a/filmehd.m3u8');

    // Avançado ligado libera qualidade maior na mão.
    final unlocked = mergeChannelVariants(
      channels,
      ceilingHeight: 1080,
      advancedUnlocked: true,
    );
    expect(unlocked, hasLength(3));
    expect(unlocked.first.mergedVariants.first.url, 'https://a/filme4k.m3u8');
  });

  test('codec sem decoder vai pro fim da fila, não pra fora', () {
    final merged = mergeChannelVariants(
      [
        ch('Canal Bola H265', 'https://a/bola265.m3u8', playlistId: 'p1'),
        ch('Canal Bola HD', 'https://a/bolahd.m3u8', playlistId: 'p1'),
      ],
      supportedCodecMimes: {'video/avc'},
    );
    expect(merged.single.mergedVariants.map((v) => v.url), [
      'https://a/bolahd.m3u8',
      'https://a/bola265.m3u8',
    ]);
  });

  test('resolveSources do mesclado concatena variantes (fallback)', () async {
    final store = ChannelStore();
    final merged = mergeChannelVariants([
      ch('Canal Bola HD', 'https://a/bola.m3u8', playlistId: 'p1'),
      ch('Canal Bola', 'https://b/bola.m3u8', playlistId: 'p2'),
      ch('Canal Bola HD', 'https://a/bola.m3u8', playlistId: 'p3'),
    ]).single;
    final sources = await store.resolveSources(merged);
    // URL repetida não entra duas vezes na fila.
    expect(sources.map((s) => s.url), [
      'https://a/bola.m3u8',
      'https://b/bola.m3u8',
    ]);
  });

  test('favorito de qualquer variante vale pro canal mesclado', () async {
    final store = ChannelStore();
    final variant = ch(
      'Canal Bola HD',
      'https://a/bola.m3u8',
      playlistId: 'p1',
    );
    final merged = mergeChannelVariants([
      variant,
      ch('Canal Bola', 'https://b/bola.m3u8', playlistId: 'p2'),
    ]).single;
    store.favorites.add(variant.key);
    expect(store.isFavorite(merged), isTrue);
    await store.toggleFavorite(merged);
    expect(store.isFavorite(merged), isFalse);
    expect(store.favorites, isEmpty);
  });

  test('categorias equivalentes mesclam numa só', () {
    final categories = mergedChannelCategories([
      ch('Canal A', 'https://a/1', playlistId: 'p1', group: 'Esportes'),
      ch('Canal B', 'https://a/2', playlistId: 'p1', group: 'ESPORTES'),
      ch('Canal C', 'https://a/3', playlistId: 'p2', group: 'Sports'),
      ch('Canal D', 'https://a/4', playlistId: 'p2', group: '[BR] Filmes'),
      ch('Canal E', 'https://a/5', playlistId: 'p3', group: 'BR | Movies HD'),
      ch('Canal F', 'https://a/6', playlistId: 'p3', group: 'Séries'),
      ch('Canal G', 'https://a/7', playlistId: 'p3', group: 'series'),
      ch('Canal H', 'https://a/8', playlistId: 'p3', group: 'Documentários'),
    ]);
    expect(
      {for (final g in categories) g.label: g.count},
      {'Esportes': 3, 'Filmes': 2, 'Séries': 2, 'Documentários': 1},
    );
    expect(channelCategoryKey('Esporte'), 'esportes');
    expect(channelCategoryKey('TV Filmes'), 'filmes');
    // Dicionário: fonte prefixa a pasta, idioma muda, intuito igual.
    expect(channelCategoryKey('FonteX Destaques'), 'destaques');
    expect(channelCategoryKey('Pluto TV Documentários'), 'documentarios');
    expect(channelCategoryKey('Documentaries'), 'documentarios');
    expect(channelCategoryKey('Movies'), 'filmes');
    expect(channelCategoryKey('Kids'), 'infantil');
    expect(channelCategoryKey('Music'), 'musica');
    expect(channelCategoryKey('FonteY Music'), 'musica');
  });

  test('canal mesclado pertence à categoria de qualquer variante', () {
    final merged = mergeChannelVariants([
      ch(
        'Canal Bola HD',
        'https://a/bola.m3u8',
        playlistId: 'p1',
        group: 'Sports',
      ),
      ch('Canal Bola', 'https://b/bola.m3u8', playlistId: 'p2', group: 'Geral'),
    ]).single;
    expect(channelInCategory(merged, 'esportes'), isTrue);
    expect(channelInCategory(merged, 'geral'), isTrue);
    expect(channelInCategory(merged, 'filmes'), isFalse);
    // Contagem não duplica o canal mesclado.
    final categories = mergedChannelCategories([merged]);
    expect(
      {for (final g in categories) g.label: g.count},
      {'Esportes': 1, 'Geral': 1},
    );
  });

  test('fonte específica: só canais, categorias e variantes dela', () {
    final merged = mergeChannelVariants([
      ch(
        'Canal Bola HD',
        'https://a/bola.m3u8',
        playlistId: 'p1',
        group: 'FonteA Documentários',
      ),
      ch(
        'Canal Bola',
        'https://b/bola.m3u8',
        playlistId: 'p2',
        group: 'Movies',
      ),
      ch('Canal Só B', 'https://b/so.m3u8', playlistId: 'p2', group: 'Kids'),
    ]);
    final bola = merged.first;
    // Todos: fallback dança entre as fontes.
    expect(bola.mergedVariants, hasLength(2));
    expect(
      {for (final g in mergedChannelCategories(merged)) g.label: g.count},
      {'Documentários': 1, 'Filmes': 1, 'Infantil': 1},
    );
    // Fonte A: só a variante e a categoria dela.
    final scoped = channelForSource(bola, 'playlist:p1')!;
    expect(scoped.mergedVariants.single.url, 'https://a/bola.m3u8');
    expect(channelInCategory(scoped, 'documentarios'), isTrue);
    expect(channelInCategory(scoped, 'filmes'), isFalse);
    expect(
      {
        for (final g in mergedChannelCategories([
          for (final c in merged) ?channelForSource(c, 'playlist:p1'),
        ]))
          g.label: g.count,
      },
      {'Documentários': 1},
    );
    expect(channelForSource(merged.last, 'playlist:p1'), isNull);
  });

  test('nome base ignora selo e acento, mantém número do canal', () {
    expect(channelBaseName('[BR] Pluto TV Ação Full HD'), 'pluto tv acao');
    expect(channelBaseName('Esporte 2 HD'), 'esporte 2');
    expect(channelDisplayName('Pluto TV Esporte 4K'), 'Pluto TV Esporte');
  });
}
