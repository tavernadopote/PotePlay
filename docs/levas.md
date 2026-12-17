# PotePlay — levas (o que entra em cada build)

Lista viva pra nada se perder entre builds. Regra do Leandro: a
versão só fecha quando ele diz que a leva acabou; se ele esquecer
de dizer, perguntar "foi tudo pra fechar a próxima versão?" antes
de gerar build. Item que não couber numa leva volta pra fila aqui,
com o motivo.

## Leva aberta

(nenhuma — 0.0.41 fechada em 16/12/2026)

## Fila (próximas levas, sem ordem fechada)

- **Temporadas unificadas de anime**: juntar as entradas separadas
  do Simkl/AniDB (uma por temporada/obra) numa visão só com
  temporadas, sem quebrar a marcação de episódios (numeração
  corrida do Simkl continua a verdade do rastreio).
- **Carrosséis da Home via TMDB**: filme/série comum puxando do
  TMDB (com chave), Simkl no exclusivo/anime — mesmo desenho da
  busca híbrida, pra economizar cota do Simkl.
- **Recomendações mescladas**: juntar recomendações Simkl + TMDB
  no Detalhe sem repetir título.
- **Enriquecimento de episódios de série via TMDB**: foto/sinopse
  do episódio vindas do TMDB por cima da lista do Simkl
  (numeração/marcação continuam Simkl).
- **Calendário via TMDB**: datas de série/filme pelo TMDB quando
  houver chave (anime continua no calendário do Simkl).
- **APK via GitHub Actions**: subir o workflow
  `.github/workflows/build.yml` (o Leandro precisa enviar uma vez,
  a integração não tem permissão de workflow) e validar APK no
  celular + TV armeabi-v7a. Pré-requisito da primeira release
  pública (pre-release `v0.1.0-beta` com AppImage + APKs quando:
  vídeo interno ok no PC ✓, APK instalando, repo público).
- **Player Android/TV**: motor Media3/ExoPlayer como padrão no
  APK com libmpv de reserva (pesquisa de 16/12/2026), cache/
  demuxer menores pra TV de ~1 GB.
- **Contas/nuvem**: conta do app (Firebase/e-mail), QR de
  pareamento da TV, sincronizar configurações/perfis/extensões.
  Hoje perfis são locais.
- **Nota do usuário**: UI pra dar nota (hoje sem tela, por isso a
  fila de pendências não cobre nota).

## Fechadas

### 0.0.41 (16/12/2026)

- Descobrir: Filtros logo ao lado da busca (base local fora
  do caminho); foco preso no painel de filtros — setas/Tab
  só dentro dele, voltar/Esc fecha, descer além da última
  fileira fecha e cai nos resultados.
- Detalhe: relacionados/recomendados/similares restaurados
  (cache em disco do detalhe não guardava as listas e a 2ª
  visita servia o cache sem elas; agora forma completa +
  chave `detail-v2`, aviso com tentar de novo quando o
  detalhe completo falha). Abaixo do elenco no TV:
  relacionados primeiro à esquerda, notas/informações e
  extras do TMDB à direita, nada removido.

### 0.0.40 (16/12/2026)

- Descobrir: topo compactado de 3 linhas pra 1 linha fixa
  (busca + resumo/contagem + aviso discreto da base local +
  botão Filtros com badge de filtros ativos), sem título
  próprio (cabeçalho já identifica). Filtros abrem em painel
  flutuante sobre os resultados (grupos Tipo/Refinar/Formato),
  sem empurrar conteúdo e sem abrir/fechar sozinho ao rolar
  ou navegar; fecha clicando de novo, voltando ou tocando
  fora. Abrir restaura o foco no chip selecionado; fechar
  devolve o foco ao botão. Referências: Netflix (barra
  persistente no topo, categorias dentro da busca), Stremio
  (filtros de acesso fácil no Descobrir), YouTube TV
  (categorias/filtros no topo), Plex (estado do filtro
  visível) e guias 10-foot (foco restaurado, voltar um nível
  por vez, sem armadilha de foco).
- Detalhe TV: Minha lista (split button + stepper) na mesma
  linha de Assistir/Fontes/Trailer, só botões sem caixa
  grande, 48 de altura; stepper com − e + focáveis
  separadamente, contagem no meio, OK aplica na hora.
  Episódios perto do topo (~2 cliques), emissoras/gêneros
  abaixo dos episódios, carrossel para nas pontas sem vazar
  foco pro elenco. Abaixo do elenco: relacionados/
  recomendados/similares à esquerda, caixa de notas/
  comunidade/informações em coluna à direita (≥1100px, uma
  parada de foco; estreito empilha). Painel lateral do topo
  removido.

### 0.0.39 (16/12/2026)

- Trava de player único (`PlayerGate`) + `_play` sem reentrada:
  clique repetido não empilha players nem gera outra chamada.
- Tela de carregamento própria ao clicar episódio/Assistir
  (`PlayLoadingPage`, logo pulsando, Cancelar); player substitui
  a tela na pilha; cancelar descarta o resultado.
- Navegação TV: trocar coluna ↔ cabeçalho aplica na hora;
  cabeçalho persiste na página do título.
- Descobrir: filtros encolhem ao rolar/navegar nos resultados
  (barrinha com busca + resumo + botão Filtros); voltar uma vez
  reabre, voltar de novo vai ao cabeçalho; foco não prende na
  barra de pesquisa (setas saem do campo).
- Detalhe TV pensado pra 16:9: ações + sinopse na coluna
  central com foco inicial no Assistir; painel lateral de
  notas/comunidade/informações como uma parada só de foco
  (largura ≥ 1100); seções só de informação viram parada própria
  em vez de serem puladas; stepper de episódios em pílula única
  (←/→ ajusta, OK salva), split button em pílula mantido.
- Player: dois cliques do mouse = tela cheia (botão e tecla F
  também; canal nativo `poteplay/window` no Linux, imersivo no
  Android); toque duplo nos lados avança/volta 10s, no centro
  pausa; atalhos de teclado (espaço/K, J/L, setas fora da TV,
  M mudo, N próximo, E episódios, S fontes, A áudio, C legendas,
  Esc sai de painel/tela cheia, teclas de mídia); botão Próximo
  episódio e painel de Episódios subindo do canto da barra como
  o de Fontes (escolher devolve o episódio pra quem abriu tocar).

### 0.0.38 (16/12/2026)

Requisições mínimas do Simkl (biblioteca local + delta, contador
de cota), base local de texto, busca híbrida TMDB × Simkl, fila
local de alterações pendentes. Detalhe em `docs/passos.md`.

### 0.0.37 (16/12/2026)

Cota diária do Simkl tratada, Detalhe TV com episódios abaixo da
descrição, navegação sem barra solta, coluna × cabeçalho na TV.

### Anteriores

Ver `docs/passos.md` (histórico completo por versão) e `MAPA.md`.
