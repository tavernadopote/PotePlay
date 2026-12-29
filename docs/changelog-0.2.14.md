# PotePlay 0.2.14

Leva do catálogo: Home com mais carrosséis, filtros que
somam de verdade e toda página de grade de mídia com o
mesmo topo de busca e filtros do Descobrir, numa peça
única do UI kit.

## Home e carrosséis

- **Oito carrosséis novos na Home:** Lançamentos
  recentes, Doramas em alta, Doramas em exibição, Séries
  em exibição, Em cartaz (filmes), Filmes mais bem
  avaliados, Séries mais bem avaliadas e Animes em alta.
  Todos entram no mesmo sistema de fixar, esconder e
  reordenar dos outros carrosséis, e a descoberta não
  repete o que já está no Continuar assistindo. Em
  economia de rede, ficam Continuar assistindo e
  Lançamentos recentes.
- **Título do carrossel abre a lista pré-configurada:**
  apertar "Continuar assistindo" abre a Minha Lista no
  mesmo conjunto e na mesma ordem de atividade mais
  recente da fileira, sem título em dia no meio.
  "Minha Lista" abre Todos por atualizado recentemente.
  Qualquer carrossel que jogue para a Minha Lista entra
  com a sua configuração própria.

## Busca e filtros

- **Gêneros somam:** Romance + Comédia mostra só obra
  que tem os dois gêneros, no Descobrir e nas grades.
  O botão fechado nomeia a soma.
- **Países somam:** Coreia do Sul + Japão mostra obra de
  qualquer um dos dois países.
- **Gêneros, tags e países pesquisáveis:** lista básica
  visível e barra de pesquisa em cima. Em Anime, a
  pesquisa acha qualquer tag do AniList; em países, acha
  qualquer um dos 249 países pelo nome, com ou sem
  acento.
- **Botão de lista desenrola do próprio botão:** a lista
  nasce na mesma largura, com o mesmo raio e a mesma
  borda do botão fechado, e o topo vira barra de
  pesquisa nas listas grandes. Lista curta abre direto,
  sem campo decorativo. É o padrão de todo botão de
  lista do app.
- **Página de catálogo igualada:** Minha Lista, serviço
  de streaming, ator, emissora, estúdio, coleção,
  palavra-chave, grade completa de carrossel e listas
  externas usam o mesmo topo do Descobrir — busca larga,
  Todos/Filmes/Séries/Anime e Mais filtros. A identidade
  da página fica à esquerda, centrada nas duas linhas do
  topo, com o voltar ao lado; no celular, acima da
  busca.
- **Topo de catálogo em peça única do UI kit:** busca,
  tipos, Mais filtros, pílulas de filtro ativo e
  contagem moram numa peça só. Mudou nela, muda em toda
  página de catálogo junta. O espaço livre antes da
  contagem é da página: favoritar serviço e atualizar a
  Minha Lista moram ali.
- **Refinamento em camadas:** sem filtro ativo, a linha
  extra some e a grade ganha altura; com filtro, só
  pílulas removíveis e Limpar tudo. O painel do
  Descobrir abre em três colunas — Ordenação e
  preferências, Refinar atributos e Fontes e escopo da
  busca — e o de provedor/artista em duas, sem repetir
  os tipos que já estão na barra. No celular, o painel
  sobe como folha inferior.

## Classificação etária

- **Capa de anime 14 anos não borra mais:** a tag de
  elenco adulto era lida como conteúdo adulto e borrava
  capa de obra PG-13. Elenco adulto é demografia, não
  conteúdo; classificação conhecida abaixo de 18 vence
  sinal fraco.
- **Selos de classificação etária:** a faixa virou selo
  no card e no Detalhe, convertido para o país da
  pessoa — no Brasil, L, 10, 12, 14, 16 e 18 nas cores
  oficiais. O país vem automático do aparelho, como o
  idioma, e pode ser trocado em Configurações →
  Localização → Classificação etária, sem mexer em
  idioma nem título. O código original continua no
  tooltip.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.14-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.14-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.14-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.14-instavel-windows-x64.zip`

Quem já tem a 0.2.13 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.13-instavel...v0.2.14-instavel
