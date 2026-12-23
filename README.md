# PotePlay

![PotePlay](assets/logo.png)

Catálogo de filmes, séries e anime com o **Simkl no centro**, da
[Taverna do Pote](https://github.com/tavernadopote).

Um aplicativo estilo Stremio/Arvio, mas com o Simkl como espinha dorsal:
catálogo, busca e rastreamento pelo Simkl; fontes de vídeo por extensões que
o próprio usuário instala (protocolo de addon do Stremio); canais ao vivo
com EPG; perfis de família; rodando em celular, tablet, TV e computador,
leve o bastante para televisões fracas e aparelhos antigos.

## Como este app está sendo criado

O PotePlay está sendo criado com o **Muse** (o Graven): o Leandro desenha,
decide e testa cada tela; o Muse escreve o código, valida no aplicativo
rodando e só fecha cada versão com a correção comprovada. É um projeto
feito em conversa — mockups aprovados, correções uma a uma, prints de
verificação visual antes de cada entrega.

## Estado

Beta `0.0.xxx` em desenvolvimento ativo. Hoje roda como AppImage no Linux
(PC); o APK para celular e TV (incluindo aparelhos fracos armeabi-v7a) é a
próxima fase. O documento vivo do projeto está em
[`docs/roadmap.md`](docs/roadmap.md), o passo a passo em
[`docs/passos.md`](docs/passos.md) e o mapa do projeto em
[`MAPA.md`](MAPA.md).

Já funciona: catálogo/busca/descoberta pelo Simkl, rastreamento completo
(estados e episódios assistidos), extensões no protocolo do Stremio com
loja via catálogo instalado, canais ao vivo das listas do usuário
(M3U/Xtream/Stalker) com EPG, perfis de família, temas Material 3 com
geometria configurável e player interno libmpv.

## Princípios

- **Leveza é requisito**: Android/TV usando o mínimo de RAM, para sobrar
  memória para o vídeo.
- **Catálogo completo**, incluindo mídias nichadas, com filtro adulto por
  perfil.
- **Fontes só por extensão do usuário**: nada de fonte embutida, nenhuma
  loja própria; repositórios são instaláveis.
- **Perfis de família**: uma conta do app, vários perfis, um Simkl por
  perfil.
- **Nenhuma configuração decorativa**: o que aparece nas configurações
  funciona de verdade.

## Créditos

Tudo que o PotePlay puxa, pega ou se inspira leva crédito. Nenhum destes
serviços ou projetos endossa o PotePlay. A mesma lista aparece no app em
Configurações → Sobre → Créditos.

**Fontes de dados e serviços**

- [Simkl](https://simkl.com) — catálogo, busca, biblioteca e rastreio de
  filme/série (e reserva de anime).
- [TMDB (The Movie Database)](https://www.themoviedb.org) — sinopse/título
  em português, elenco, onde assistir e metadado de filme/série, com a
  chave do próprio usuário. Este produto usa a API do TMDB, mas não é
  endossado nem certificado pelo TMDB.
- [AniList](https://anilist.co) — base principal de anime: catálogo sem
  login, detalhe, relações, listas públicas e rastreio de anime conectado.
- [Trakt](https://trakt.tv) — listas públicas, catálogo de filme/série e
  rastreio sincronizado quando conectado.
- [MyAnimeList](https://myanimelist.net) — faixa etária fina de anime
  (G/PG/PG-13/R/R+/Rx) pelo idMal e ponte de IDs entre serviços.
- [Fribb/anime-lists](https://github.com/Fribb/anime-lists) — mapa aberto
  de IDs de anime entre bancos (ODbL), referência pro pareamento e pra
  migração de biblioteca em lote.

**Inspirações e referências**

- [Stremio](https://www.stremio.com) — protocolo de extensões/addons que o
  usuário instala e modelo de catálogo com fontes.
- Arvio — referência de player Media3 em SurfaceView na TV fraca e de
  navegação/configurações pensadas pra controle.
- Nuvio — referência de player (Media3 com libmpv nativo de reserva) e
  organização de configurações na TV.
- Kototoro — referência das ilhas de configurações: cada ajuste no seu
  card, grupo leve por fora.
- [SmartTube](https://github.com/yuliskov/SmartTube) — referência do
  player simples na TV fraca: um motor só, buffer folgado, resolução
  escolhida na origem e ajuste fino desligado por padrão.
- [Seanime](https://github.com/5rahim/seanime) — modelo do servidor da
  casa: servidor forte servindo página leve, aparelho fraco só exibindo e
  tocando.
- [Jellyfin](https://jellyfin.org) — referência de servidor/cliente fino e
  da escada de reprodução direct play até transcode.
- [MALSync](https://github.com/MALSync/MALSync) — referência do método de
  parear anime entre trackers pelos IDs oficiais (AniList idMal, Simkl
  ids), sem depender da API dele.

## Licença

Código aberto sob a [GNU GPL v3](LICENSE): pode usar, estudar, modificar e
distribuir, desde que o código continue aberto sob a mesma licença.

## Guia e apresentação

Guia completo de uso: [`docs/guia.md`](docs/guia.md). Página de apresentação: [`site/index.html`](site/index.html). Beta: [`docs/beta-010.md`](docs/beta-010.md).
