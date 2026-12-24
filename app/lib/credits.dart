/// Créditos (pedido do Leandro, 22/12/2026): tudo que o
/// PotePlay puxa, pega ou se inspira leva crédito visível —
/// em Configurações → Sobre e no README. Fonte de dado não é
/// endosso: nenhum destes serviços endossa o PotePlay.
library;

class CreditEntry {
  const CreditEntry(this.name, this.role, [this.url]);

  final String name;

  /// O que o PotePlay usa/pega/se inspira, em uma linha.
  final String role;
  final String? url;
}

class CreditGroup {
  const CreditGroup(this.title, this.entries);
  final String title;
  final List<CreditEntry> entries;
}

const creditGroups = <CreditGroup>[
  CreditGroup('Fontes de dados e serviços', [
    CreditEntry(
      'Simkl',
      'Catálogo, busca, biblioteca e rastreio de filme/série '
          '(e reserva de anime).',
      'https://simkl.com',
    ),
    CreditEntry(
      'TMDB (The Movie Database)',
      'Sinopse/título em português, elenco, onde assistir e '
          'metadado de filme/série, com a chave do próprio '
          'usuário. Este produto usa a API do TMDB, mas não é '
          'endossado nem certificado pelo TMDB.',
      'https://www.themoviedb.org',
    ),
    CreditEntry(
      'AniList',
      'Base principal de anime: catálogo sem login, detalhe, '
          'relações, listas públicas e rastreio de anime '
          'conectado.',
      'https://anilist.co',
    ),
    CreditEntry(
      'Trakt',
      'Listas públicas, catálogo de filme/série e rastreio '
          'sincronizado quando conectado.',
      'https://trakt.tv',
    ),
    CreditEntry(
      'MyAnimeList',
      'Faixa etária fina de anime (G/PG/PG-13/R/R+/Rx) pelo '
          'idMal e ponte de IDs entre serviços.',
      'https://myanimelist.net',
    ),
    CreditEntry(
      'Fribb/anime-lists',
      'Mapa aberto de IDs de anime entre bancos (ODbL), '
          'referência pro pareamento e pra migração de '
          'biblioteca em lote.',
      'https://github.com/Fribb/anime-lists',
    ),
  ]),
  CreditGroup('Inspirações e referências', [
    CreditEntry(
      'Stremio',
      'Protocolo de extensões/addons que o usuário instala e '
          'modelo de catálogo com fontes.',
      'https://www.stremio.com',
    ),
    CreditEntry(
      'Arvio',
      'Referência de player Media3 em SurfaceView na TV fraca '
          'e de navegação/configurações pensadas pra controle.',
    ),
    CreditEntry(
      'Nuvio',
      'Referência de player (Media3 com libmpv nativo de '
          'reserva) e organização de configurações na TV.',
    ),
    CreditEntry(
      'Kototoro',
      'Referência das ilhas de configurações: cada ajuste no '
          'seu card, grupo leve por fora.',
    ),
    CreditEntry(
      'SmartTube',
      'Referência do player simples na TV fraca: um motor só, '
          'buffer folgado, resolução escolhida na origem e '
          'ajuste fino desligado por padrão.',
      'https://github.com/yuliskov/SmartTube',
    ),
    CreditEntry(
      'Just Player',
      'Modelo da extensão FFmpeg de áudio do Media3: '
          'AC3/EAC3/DTS/TrueHD por software quando o aparelho '
          'não tem decoder de hardware.',
      'https://github.com/moneytoo/Player',
    ),
    CreditEntry(
      'FFmpeg',
      'Decodificação de áudio por software na extensão do '
          'Media3 (artefato Jellyfin, GPL-3.0).',
      'https://ffmpeg.org',
    ),
    CreditEntry(
      'Seanime',
      'Modelo do servidor da casa: servidor forte servindo '
          'página leve, aparelho fraco só exibindo e tocando.',
      'https://github.com/5rahim/seanime',
    ),
    CreditEntry(
      'Jellyfin',
      'Referência de servidor/cliente fino e da escada de '
          'reprodução direct play até transcode.',
      'https://jellyfin.org',
    ),
    CreditEntry(
      'Material Design 3 UI Skill (skydashnet)',
      'Referência MIT de tokens, hierarquia, layout '
          'adaptativo e acessibilidade usada na revisão da '
          'remaquiagem 0.2.',
      'https://github.com/skydashnet/material-design-3-ui-skill',
    ),
    CreditEntry(
      'mobile_scanner',
      'Leitura do QR pela câmera no pareamento celular/TV.',
      'https://pub.dev/packages/mobile_scanner',
    ),
    CreditEntry(
      'MALSync',
      'Referência do método de parear anime entre trackers '
          'pelos IDs oficiais (AniList idMal, Simkl ids), sem '
          'depender da API dele.',
      'https://github.com/MALSync/MALSync',
    ),
  ]),
];
