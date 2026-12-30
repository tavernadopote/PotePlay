# Design system — onda 1 da remaquiagem (23/12/2026)

Fonte única: `app/lib/settings/design_system.dart`. Código novo lê
daqui; tela velha migra quando é tocada (sem reescrever o app de
uma vez e quebrar foco/layout validado).

## Tokens

- **Espaçamento** `PoteSpace`: grade 4/8/12/16/24/32. Margem de
  página única: 16 estreito, 24 largo e TV (`pageMargin`).
- **Raio** `PoteRadius`: semântico pela Geometria da pessoa
  (`geometry.radii.button/chip/card/field/panel`). `geoRadius(n)`
  fica só pra forma que não é componente (pôster, miniatura).
  Hero da Home: `PoteRadius.hero` (base 14 escalada) — recorte,
  convite e moldura de foco leem do mesmo token; uma borda só,
  nunca overlay global por cima de moldura no mesmo retângulo.
  Foco de botão preenchido: véu/borda `onSurface` clareando o
  verde (onPrimary escuro sumia no fundo escuro).
- **Tipo** `PoteType`: escala completa (display→label) toda
  multiplicada pelo `fontScale`; piso 12 — nenhum `fontSize`
  literal abaixo de 12 no app.
- **Alfa** `PoteAlpha`: degraus nomeados (véu, preenchimento,
  borda, foco, foco TV, pressionado, vidro, vidro fingido, scrim,
  opaco). Nada de alfa inventado por tela.

## Vidro e orçamento de blur

- Superfície pequena (campo, chip, botão) = **vidro fingido**
  (`FakeGlassSurface`): translúcido + borda fina, zero shader.
  O `TvTextField` repetido dezenas de vezes era blur multiplicado.
- Blur de verdade (`FrostedSurface`/BackdropFilter) é orçamento
  de **no máximo 2 por tela** (`PoteBlur.maxPerScreen`), só
  superfície grande e única: navegação, painel de filtros,
  histórico flutuante, janela flutuante, barra inferior do Detalhe.
- Detalhe: backdrop barato — decode minúsculo (48px) esticado +
  fade, sem `ImageFiltered` de tela cheia; botões do topo em
  vidro fingido. Banner da Home idem (selo/botão fingidos).
- Capa adulta: decode minúsculo (24px card, 48px banner) +
  scrim/ícone, sem shader por capa.

## Componentes

`PageHeader`, `SearchFilterBar` (campo vem de quem chama, foco
da TV preservado), `ChipRow`, `SectionHeader`, `PoteButton`,
`PotePanel`, `PoteStateView` (vazio/carregando/erro). Foco é
sempre do controle nativo (botão/chip/campo), nunca inventado.

## RamPlan com consumidor

- `animations` → `AppSettings.effectiveAnimations` →
  transição de rota (`fadeSlideRoute`) corta em pressão crítica.
- `posterDecodeWidth` → teto do `posterDecodeWidth()` do card.
- `preferredMaxHeight` → `capSourcesForWeakTv(preferredMaxHeight:)`
  em todos os pontos de fila automática (Detalhe, episódio,
  canal). Lista manual de Fontes continua mostrando tudo.

## Próximas ondas (não feito aqui)

Migrar literais restantes tela a tela quando uma tela for
mexida, sem reabrir a remaquiagem inteira.

## Onda 2 — bloqueios dos validadores (23/12/2026)

- **Foco do preenchido na TV**: overlay `onPrimary` (primary
  sobre primary era invisível) + fio de 2px na forma exata
  do controle (anel duplo discreto, sem anel solto);
  contornado/segmentado recuperam a borda que `side: null`
  apagava.
- **Piso 12 de verdade**: `fontScale`/`uiScale` com clamp
  (0,8–1,4 / 0,8–1,3) em setter, carga e importação; raiz
  usa `PoteTextScaler` (font × ui, piso 12) e o tema nasce
  na base — literal de tela segue a mesma escala.
- **Geometria nos defaults**: `GeometryPreset` mora na
  fundação e viaja no tema (`PoteGeometry`); pill, painel,
  vidro fingido, vidro real e indicador da nav leem o
  preset (antes 999/24/16 fixos furavam o Quadrado).
- **Botão/chip por aparelho** (25/12/2026): fora da TV o
  desenho é compacto — botão/ícone/segmentado 40, chip
  até 36, padding 12/8, ocupando o que desenha (alvo
  padded reservava 48 invisível no layout). Na TV desenho e foco
  seguem 48 (padding 16/12). Rótulo de linha única.
- **Vidro 0,72 único**: tema, fingido e real na mesma fonte
  (`PoteAlpha.glass`); forte 0,85.
- **Blur com orçamento executado**: no máximo 2
  BackdropFilter vivos; nav/flutuante têm prioridade,
  painel/histórico caem pro fallback e voltam sozinhos.
- **SmartLogo**: amostragem decodifica 64px, exibição no
  tamanho real (largura ou altura), cache LRU 128, brilho
  do tema do app.
- **RamPlan verdade**: janela + teto em bytes vão pros dois
  transportes nativos e o estado devolve o aplicado pro
  diagnóstico; animações cortam na pressão crítica
  (`disableAnimations`) e pré-carga da base local respeita
  `plan.prefetch`.
- **Shell TV** nasce com foco na navegação (sem roubar dos
  perfis); `redAccent`/`white38` viraram `scheme.error` /
  branco 0,62; borda AMOLED neutra; `_tvTrackingControls`
  morto removido (rastreio TV = ações + cartão).

## Referência externa M3 (23/12/2026)

Leandro enviou `skydashnet/material-design-3-ui-skill`
(MIT). Inspecionados `SKILL.md` e referências de
acessibilidade, adaptativo, seleção de componentes,
espaçamento/layout e anti-padrões, sem instalar script.
Critério incorporado à revisão: tarefa/hierarquia antes de
estilo, tokens semânticos antes de literal, componente pelo
comportamento, janela disponível (não aparelho presumido),
acessibilidade como requisito de release e autoauditoria
0/1/2 (semântica, estados e acessibilidade sem zero).

Guia mestre streaming do Leandro (PDF 23/12/2026) aplicado
como régua: cromo silencioso sem disputar com a arte, uma
ação primária por bloco, proporções semânticas 2:3 obra /
16:9 episódio-continuar-live / 1:1 perfil-elenco, estado e
progresso na superfície, metadados numa linha ordenada,
máximo 2 selos por capa, scrim sempre sob texto em imagem,
skeleton geométrico em vez de spinner bloqueante
(`PoteStateView.loading`), sem autoplay com som, player
OSD some e painéis mantêm vídeo visível, TV safe zone e
foco visível. Skill M3 instalada em
`~/workspace/custom-skills/material-design-3-ui` (MIT,
origem registrada), sem rodar instalador.


## Onda 3 — validadores e adoção (0.2.0, 23/12/2026)

Quatro validadores independentes (consistência/simetria,
acessibilidade, performance/RAM e QA visual) revisaram a
remaquiagem; os bloqueios viraram correção e teste de regressão
(`validator_fixes_020_test.dart`):

- Convenção única de margem: componente de página nasce com a
  margem de página; painel/superfície recebe a margem de quem
  chama; `SearchFilterBar` aceita padding zero dentro de
  cabeçalho que já tem margem. Adotados em tela real:
  `SearchFilterBar` na barra de listas, `ChipRow` nos tipos do
  Descobrir, `PotePanel`/`PoteButton` no convite Simkl da Minha
  Lista e `PoteStateView` nos estados de carregando/vazio/erro.
- Acessibilidade: indicador da navegação em accentContainer com
  ícone legível, destaque do player sempre da paleta escura,
  foco neutro sem baixar o contraste do texto, selo de fonte com
  letra escura e no máximo dois selos por capa, texto secundário
  em onSurfaceVariant, bordas AMOLED legíveis, fonte do sistema
  multiplicando a escala do app, alvos de 48 e semântica sem
  rótulo duplicado.
- Performance: casa de 1 GB por um coordenador único para todo
  caminho de player (episódio, trailer, canal e embutido),
  RamPlan com blur, abas preguiçosas, caches derivados de canais,
  pôster com teto de bytes e deduplicação, fanart pequena para
  backdrop, qualidade desconhecida atrás da conhecida e
  TrackSelector seguindo o plano. Blur só conta superfície
  visível na rota/aba atual, no máximo 2 por tela.
- QA visual: helper único de fontes reais (Roboto +
  MaterialIcons) para goldens, golden ausente falha local com
  `POTE_REQUIRE_GOLDENS=1` e continua tolerado no CI sem PNG no
  repo. Goldens de Detalhe, temas, vidro, componentes e filtros
  regenerados e olhados em 400/1280/1920.

## Botão expansível ícone→nome (regra, Leandro 24/12/2026)

Grupo horizontal de ações/destinos com ícone próprio de cada
um: sem foco/seleção é só a bolinha de ícone; focado (TV/
teclado) ou selecionado (destino atual) expande na mesma
linha mostrando o nome e empurrando os vizinhos, sem quebra
de linha. Animação curta (~160ms easeOutCubic), desligada
com animações off/modo desempenho. Nome sempre no Semantics
e tooltip, mesmo recolhido; foco com véu+borda interna na
forma exata. Largura expandida pelo rótulo × escala de fonte
com teto; barra estreita usa bolinha menor/teto menor pra
não estourar.

Aplicado: ações do Detalhe TV (Continuar/Fontes/Trailer/
Assistindo, 48), barra superior (Início/Descobrir/Minha
Lista/Calendário/Canais/Configurações + perfil, 40;
selecionado e focado expandem), barra inferior do celular
(só selecionado mostra nome, NavigationBar). Player já
segue o espírito: nome do botão focado acima do HUD.

Auditoria/exceções conscientes: coluna lateral fixa (64)
não expande — empurraria o conteúdo a cada foco e o nome
seria recortado pelo vidro; fica ícone + tooltip/Semantics
+ preenchimento do selecionado. Chips de filtro, cartões de
configuração, episódios e fontes mantêm nome sempre: ali o
rótulo é o dado que a pessoa compara, esconder prejudica.
Compartilhar/salvar do topo do Detalhe são ações soltas, não
grupo de destinos: bolinha com tooltip/Semantics.
Título de tela não repete o destino que a barra já mostra
expandido (Configurações ao lado da busca removido na TV/
cabeçalho; fica na coluna lateral e no celular).

Atualização 0.2.3: a barra vira ilha flutuante quando o
estilo é ilha (esquerda/direita/topo/inferior, por perfil;
fixada ocupa a tela; auto-ocultar 3–5s após o foco sair,
reaparece ao navegar de volta). Exceção lateral (Leandro,
24/12/2026, print PC): coluna esquerda/direita nunca
expande — nome esticando sobrepunha desbalanceado. Lateral
é só ícone em largura fixa, nome como legenda ao lado do
botão no hover/foco. Estilo manda no espaço, visibilidade
não: ilha é sempre flutuante sobre o conteúdo, sem faixa
reservada atrás em qualquer posição/visibilidade (conteúdo
aproveita a tela toda e passa por baixo ao rolar); barra
não-ilha fixada reserva seu espaço no fluxo, inclusive
auto-oculta.
Foco TV: preenchimento leve (alfa 0,14) + borda interna
sólida de 2px, uma pintura só. Rastreio não é card fixo do
Detalhe: popup central pelo botão de status.

## Mural de componentes (27/12/2026)

Pedido do Leandro a partir da lógica de componentes do
Figma: uma página/mural com todos os elementos, e cada tela
usa a peça do mural em vez de criar/copiar um objeto por
cima tentando imitar o padrão. No código o mural mora em
`app/lib/settings/design_system.dart`:

- Tokens: `PoteSpace`, `PoteDock`, `PoteRadius`,
  `PoteAlpha`, `PoteType`, `PoteControlMetrics` e a
  geometria ativa (`PoteGeometry`).
- Peças canônicas: `PoteButton`, `PoteChoiceChip`,
  `PoteSelectableCard`, `PoteUnrollDropdown`, `PotePanel`,
  `PoteStateView`, `PoteCatalogTopBar`,
  `PageHeader`, `SearchFilterBar`, `ChipRow` e
  `SectionHeader`.
- `PoteDesignMural` reúne amostras vivas das peças pra
  teste/golden; não é tela do produto.
- Foco: `PoteFocusPainter` + `PoteExactFocus` pintam véu e
  borda interna exatamente no retângulo/raio do componente,
  sem escala, sem anel externo e sem retângulo medido de
  outro elemento. `TvFocusFrame` só descobre qual controle
  está focado e delega a pintura ao mural; o overlay global
  não pinta por cima de peça do mural.
- Card selecionável: fundo, borda de repouso/seleção,
  InkWell e foco leem um raio só. Altura é mínima, nunca
  fixa, e o respiro vertical acompanha a curva — escala de
  fonte/interface faz o card crescer em vez de espremer o
  texto sob a borda (caso Preto AMOLED em Aparência).
- Dropdown: `PoteUnrollDropdown` desenrola do próprio
  botão — mesma largura, raio e borda fechado/aberto, topo
  da lista virando barra de procura em lista longa (> 8),
  como histórico de pesquisa. DropdownButton cru do
  Material (retângulo seco sem relação com a forma
  fechada) não volta.
  Opção só-de-pesquisa (`searchOnlyValues`, 30/12/2026):
  lista apresentável sem digitar é a interseção das
  fontes do escopo; pesquisando é a união (tag do
  AniList, palavra-chave do TMDB, gênero de um tipo só).
  Escolhido continua visível/marcado sem pesquisar.
- Topo de catálogo (29/12/2026): `PoteCatalogTopBar` é a
  peça única em 3 camadas do Descobrir e de toda grade de
  mídia (Minha Lista, serviço, ator, emissora/estúdio/
  coleção/palavra-chave, carrossel, listas externas, grade
  de serviços): contexto/identidade, comando (busca +
  tipos + Mais filtros com badge) e refinamento/status.
  `PoteCatalogMode` global/provider/person: painel global
  tem 3 colunas semânticas (Ordenação e preferências /
  Refinar atributos / Fontes e escopo), provider/person
  2 colunas sem Fonte/Escopo; gaveta sobre o catálogo
  alinhada às margens da grade em TODA página de
  catálogo (30/12/2026 — modal centralizado nas grades
  era fracionamento), celular como bottom sheet. Fechado sem filtro
  oculta a camada 3; com filtro, só pílulas removíveis +
  Limpar tudo — sem linha fixa de dropdowns duplicando o
  painel e sem repetir Tipos dentro dele.
  Decoração da busca nasce de `searchDecoration`; página só
  liga estado, painel e controles rápidos nela. Identidade
  da página (logo/foto + nome + subtítulo) entra no slot
  `identity`: no largo à esquerda, topo alinhado com o topo da
  busca (30/12/2026), sem terceira linha; no estreito acima
  da busca. `onBack` põe o voltar ao lado da identidade —
  página de catálogo empurrada não tem AppBar repetindo o
  nome. Ação da
  página (favorito, atualizar) entra no slot `actions`, no
  espaço livre antes da contagem — nunca redesenhando o
  topo nem espremendo a busca. Alterar a peça altera todas
  as páginas juntas, como instância de componente do Figma.
- Regra pra tela nova ou tela tocada: botão/chip/card/foco
  vêm do mural. Controle cru do Material só quando o tema
  já é a peça canônica dele (switch, slider, segmented) ou
  com motivo registrado; duplicar componente local com
  outro nome é regressão de padronização.

Primeira migração completa: Aparência (paleta/AMOLED,
geometria, modelo de navegação, modelo de card, estilo e
visibilidade da barra) e o chip de filtro que já existia.
As demais telas migram quando forem tocadas, sem reescrever
o app inteiro de uma vez e quebrar foco/layout validado.
