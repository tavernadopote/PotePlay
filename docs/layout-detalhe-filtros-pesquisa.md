# Layout do Detalhe e dos filtros — pesquisa de referências

Pesquisa pedida pelo Leandro em 22/12/2026, a partir dos prints
da 0.1.12 no celular: página da mídia com título duplicado,
tags/gêneros gigantes, cartão Disponível/Salva com fileira
órfã, Continuar quebrando em "Continu/ar" e desalinhado de
Fontes/Trailer; painel de filtros com chips quebrando de forma
irregular, switches soltos e dropdowns desalinhados.

Regra dele que governa tudo: economizar espaço onde der,
alinhamento padronizado no layout inteiro, uso fácil e acesso
rápido ao que é importante. Economizar espaço não é encolher
alvo de toque/foco até ficar ruim: é tirar duplicação, agrupar
e usar o componente certo pra cada decisão.

## O que os apps de referência fazem

### Detalhe da mídia

- **Google TV / Crunchyroll / streamers em geral:** identidade
  primeiro (arte, título, metadados curtos), uma ação primária
  inconfundível (Assistir/Continuar com episódio, ex. "Play
  S3 E1"), ações secundárias compactas logo abaixo (lista,
  gostei, compartilhar), sinopse curta, e só depois episódios,
  elenco e relacionados. Gênero/faixa/idioma viram uma linha
  de metadados ou chips pequenos, nunca meia tela.
- **Letterboxd:** página enxuta, pôster forte, ano/diretor/
  avaliação de imediato, trailer e "onde assistir" como ações
  nomeadas, detalhes profundos (elenco, estúdios, relacionados)
  rolando depois. A lição é hierarquia: pouca coisa compete
  com o título e com a ação principal.
- **AniList (e clientes como Ryuusei):** muita informação, mas
  separada por natureza — cabeçalho com capa/título/status,
  gêneros como chips clicáveis, tags ordenadas por relevância
  com "mostrar mais" (clientes mostram ~10 antes de expandir),
  personagens/staff, relações e recomendações em seções
  próprias. Tag é dado de descoberta, não cabeçalho.
- **NuvioTV / Stremio (TV):** fundo/backdrop fixo com gradiente,
  conteúdo rolando por cima em seções verticais; temporadas em
  abas horizontais, episódios em linhas, elenco depois. Na TV
  o foco manda: cada seção é uma fileira navegável previsível,
  sem elemento decorativo focável.
- **Kototoro/Kotatsu:** Material You limpo, capa + título +
  ações (ler/favoritar) no topo, gêneros como chips, capítulos
  como lista principal logo abaixo. O conteúdo que a pessoa
  veio consumir (capítulo/episódio) não fica enterrado.
- **Jellyfin/Plex:** backdrop, logo/título, metadados em linha
  (ano, duração, faixa, avaliação), botões de ação agrupados,
  sinopse, episódios/temporadas, elenco e relacionados.

Padrão comum: **identidade → ação principal → estado pessoal
(rastreio) → sinopse curta → episódios → descoberta
(tags/gêneros/elenco/relacionados) → informação completa.**
Nenhum deles põe 20 tags antes do botão de assistir.

### Filtros

- **Material Design 3:** chip de filtro é pra escolha
  secundária que refina resultado (32dp de altura visual,
  alvo de toque 48dp), botão é pra ação principal. Conjunto de
  chips é todo seleção única ou toda múltipla, nunca mistura.
  Muitos chips pedem folha lateral/painel, não fileira infinita.
  Switch vai em linha de lista com o rótulo sendo a própria
  linha (alvo inteiro clicável), alinhado à direita.
  Segmented button serve pra escolha única de 2–5 opções
  visíveis. Espaçamento em grade de 4/8dp, margem de 16dp no
  celular, alvo mínimo 48x48dp.
- **Padrão mobile consolidado (Airbnb, Booking, catálogos):**
  2–3 filtros mais usados como chips acima da lista; o resto
  num bottom sheet/painel em tela cheia com seções agrupadas
  por importância; ordenar é controle separado de filtrar;
  botão de aplicar fixo no rodapé mostrando contagem de
  resultados quando possível; filtros ativos visíveis e
  removíveis acima dos resultados; limpar tudo sempre à mão.
- **Facetas:** agrupar por natureza, ordenar grupos por
  importância, recolher os raros ("mais filtros"), mostrar
  no máximo ~5–7 valores antes de "mostrar mais", e nunca
  deixar beco sem saída sem caminho de remover filtro.

## Proposta pro PotePlay — Detalhe no celular (~400dp)

Ordem nova, pensando na primeira tela:

1. **Barra superior mínima:** voltar + ações de ícone
   (compartilhar, mais). Sem título duplicado: o título mora
   só no cabeçalho; ao rolar, a barra pode ganhar o título
   truncado (padrão de barra que colapsa).
2. **Cabeçalho compacto:** pôster pequeno (ex. 96x144) à
   esquerda; à direita título (até 2 linhas), linha de
   metadados em texto corrido (ano · tipo · formato ·
   avaliação · episódios · duração · faixa) e estado pessoal
   curto ("Na sua lista: Assistindo · ep. 1 de 10"). Nada de
   chip aqui.
3. **Fileira de ações, mesma altura (48dp), sem quebra:**
   Continuar/Assistir como primário largo (ícone + texto numa
   linha só, com episódio quando houver: "Continuar T1:E2"),
   Fontes como secundário, Trailer como ícone+texto curto ou
   só ícone com rótulo acessível. Se não couber, Trailer vira
   botão de ícone quadrado de 48dp — nunca texto quebrando.
4. **Cartão de rastreio enxuto, uma grade só:** duas linhas
   rotuladas e alinhadas à esquerda — "Disponível em:" com
   selos de fonte pequenos (ícone/letra + nome curto) e
   "Salva em:" com destinos; abaixo, status + progresso
   (episódios -/campo/+ e nota) numa linha só. Chip de fonte
   com altura fixa de 32dp e padding igual; se passar de uma
   linha, quebra em grade alinhada, sem órfão gigante.
5. **Sinopse curta** (3–4 linhas + expandir), porque é o que
   decide assistir ou não.
6. **Episódios** (temporadas em abas/chips horizontais,
   lista logo abaixo) — conteúdo principal não espera.
7. **Gêneros e tags juntos, compactos:** uma seção só
   ("Gêneros e tags"), chips de 32dp, gêneros primeiro,
   tags por relevância, mostrando uma fileira e meia
   (~6–8 chips) + "Mais N" como último chip da mesma grade.
   Expandir abre a grade completa no lugar. Um "Mais" só,
   não um pra tag e outro pra gênero.
8. **Elenco, relacionados, recomendados, similares** em
   carrosséis padronizados.
9. **Informações completas** (títulos alternativos, estúdio,
   onde assistir, palavras-chave, avaliações por fonte) no
   fim, em linhas rótulo/valor alinhadas em duas colunas.

TV/PC: mesma ordem e mesmos componentes, só muda a grade —
cabeçalho vira duas colunas (pôster/ações à esquerda,
sinopse/rastreio à direita) e cada seção continua sendo uma
fileira focável previsível. Nada de layout inventado por
plataforma: o que muda é largura, não a lógica.

## Proposta pro PotePlay — painel de filtros

O painel atual mistura três naturezas sem grade: chips que
quebram onde couber, switches soltos com alturas diferentes
e dropdowns em duas colunas com órfão. Correção por natureza:

1. **Tipo** (Todos/Filmes/Séries/Anime + Pessoas/Estúdios/
   Coleções/Palavras-chave/Streaming/Listas): são dois grupos
   — mídia e outras buscas. Separar com divisor ou segunda
   fileira rotulada, chips de altura fixa 36dp, quebra em
   grade alinhada à esquerda com espaçamento único de 8dp.
   O traço separador solto no fim da fileira some.
2. **Fonte de pesquisa:** Mesclado/Simkl/TMDB/Trakt/AniList
   como chips de seleção única; extensões instaladas entram
   depois, mesma grade. Se a lista crescer, vira dropdown
   "Fonte: Mesclado" em vez de fileira infinita.
3. **Organizar separado de Filtrar:** organizar é uma linha
   só (rótulo + dropdown largura total ou metade alinhada),
   sem o rótulo "Filtrar" flutuando ao lado. Filtrar é o
   resto do painel.
4. **Switches em linhas de lista:** "Ocultar minha
   biblioteca" e "Localizado (pt-BR)" como linhas de 48dp,
   texto à esquerda, switch alinhado à direita na mesma
   coluna, linha inteira clicável. Sem switch perdido no
   meio da tela.
5. **Dropdowns em grade de 2 colunas de verdade:** gênero,
   ano, país, faixa, nota (e formato/rede quando existirem)
   com largura igual, altura igual (48dp), espaçamento de
   8dp; número ímpar fecha com o último ocupando a linha
   inteira ou pareado com "Limpar filtros" — nunca órfão
   desalinhado. Rótulo dentro do campo ("Gênero: Terror")
   pra não precisar de título acima de cada um.
6. **Rodapé fixo:** Limpar (texto) à esquerda, Aplicar
   filtros (primário) à direita, mesma altura; estado
   "sem alterações" vira texto pequeno acima do rodapé ou
   some — não truncar no meio.
7. **Acima da grade de resultados:** resumo dos filtros
   ativos como chips removíveis (já existe a linha de resumo;
   transformar em chips com x quando houver filtro além do
   padrão), pra pessoa saber o que está cortando a lista sem
   abrir o painel.

Na TV o painel vira coluna única navegável por controle:
cada grupo é uma fileira, foco anda grupo a grupo, Aplicar
fixo no fim alcançável com Baixo. No PC, o mesmo painel pode
virar folha lateral (side sheet) com os mesmos grupos.

## Tokens de alinhamento pra leva inteira

- Margem lateral única: 16dp celular, 24dp telas largas.
- Espaçamentos só da escala 4/8/12/16/24; nada de valor
  avulso por tela.
- Chip: 32dp de altura visual (36dp em filtro principal),
  padding horizontal 12dp, espaçamento 8dp, alvo de toque
  mínimo 48dp com área invisível quando precisar.
- Botão de ação: 48dp de altura, texto numa linha só;
  se não couber, encurta o rótulo ou vira ícone — nunca
  quebra palavra.
- Linha de switch/dropdown: 48dp, controles alinhados na
  mesma coluna direita.
- Seções separadas por espaço (16–24dp) e título de seção
  consistente, não por cartão dentro de cartão.
- Conferência obrigatória: golden/print em ~400 (celular),
  1280 e 1920 olhados de verdade, procurando órfão,
  quebra de palavra e coluna torta antes de entregar.

## Fontes consultadas

- Material Design 3, chips: https://m3.material.io/components/chips/guidelines
- Guia de filtros mobile (sheets, chips, ordenar separado,
  contagem no aplicar): https://www.floow.design/blog/filters-and-sort-ui
- Exemplos de UI de filtros (Airbnb, Dribbble, M3):
  https://studiohuncho.com/blog/filter-ui-design
- Facetas e divulgação progressiva:
  https://www.originux.com/resources/blog/filter-and-facet-design-best-practices-and-common-mistakes
- NuvioTV, tela de detalhes e foco na TV:
  https://deepwiki.com/tapframe/NuvioTV/4.1-meta-details-screen
- Kototoro, recursos e interface:
  https://kototoro-app.github.io/Kototoro/reader-features
- Letterboxd, página do filme e ações:
  https://www.tapsmart.com/features/letterboxd-deep-dive/
- Crunchyroll, página da série e ação primária:
  https://brands.nickharty.com/crunchyroll

## Referências que o Leandro mandou na noite de 22/12 (prints dele)

Ele foi olhar os apps que tem no celular e mandou quatro
prints. O que cada um ensina, e o que NÃO copiar:

- **Kototoro (folha de filtro):** folha inferior alta com
  título "Filtro" + "Limpar" no topo; grupos nomeados
  (Ordenação e idioma, Situação, Autor, Gêneros, Excluir
  gênero); ordenação/idioma como dois dropdowns lado a lado
  da mesma largura e altura; chips compactos de altura fixa
  em grade alinhada à esquerda; grupo grande (gêneros/autor)
  ganha campo "Procurar" próprio dentro do grupo, então
  achar um gênero não exige rolar a lista inteira. É a
  referência mais completa das quatro. Não copiar: abrir
  todos os grupos expandidos de uma vez deixa a folha
  infinita — no PotePlay os grupos raros nascem fechados.
- **Animetail (filho do Tachiyomi):** o oposto — sanfona.
  Cada grupo é uma linha fechada (Idioma original,
  Classificação, Demografia, Estado, Ordenar, Gênero, Tema)
  com seta à direita; abre só o que vai mexer. Topo com
  "Redefinir" à esquerda e botão "Filtrar" preenchido à
  direita, e um checkbox de linha inteira no começo. Economiza
  espaço demais e a folha cabe quase sem rolar. Não copiar:
  grupo fechado esconde o que já está selecionado — no
  PotePlay a linha fechada mostra o valor escolhido
  ("Gênero · Terror") pra não precisar abrir pra conferir.
- **YouTube (filtro de pesquisa, antigo):** diálogo com
  linhas rótulo/valor em duas colunas alinhadas (Tipo →
  Todos, Duração → Qualquer, Prioridade → Relevância),
  características como chips de contorno, rodapé
  Cancelar/Aplicar. A lição é a coluna: rótulo sempre na
  mesma coluna, valor sempre na mesma coluna, seta sempre
  na mesma coluna. Não copiar: diálogo central pequeno,
  chips só de contorno com pouco contraste e nenhuma busca
  dentro de grupo grande.
- **Prime Video (categorias/gêneros):** lista de categorias
  em linhas de largura total com seta e divisor, e gêneros
  em grade de 2 colunas de cartões iguais (mesma largura,
  mesma altura, texto centrado) com "Veja mais" embaixo.
  A lição é a grade de verdade: célula igual pra todo mundo,
  nada de órfão torto. Não copiar: cartão grande demais pra
  filtro (gasta a tela que a gente quer economizar) — grade
  igual sim, mas em altura de chip/linha, não de cartão.

### Síntese proposta (híbrido, pra decidir na leva)

Folha inferior alta estilo Kototoro, com a economia do
Animetail e a coluna do YouTube:

1. Topo: "Filtros" + "Limpar" (Kototoro), rodapé fixo com
   Aplicar preenchido (Animetail) — limpar e aplicar nunca
   somem rolando.
2. Grupos frequentes abertos (Tipo, Fonte, Organizar);
   grupos raros em sanfona fechada mostrando o valor atual
   na própria linha (Animetail + valor visível).
3. Escolha única de poucas opções: chips compactos de
   altura fixa em grade alinhada (Kototoro). Escolha única
   de muitas opções: linha rótulo/valor em coluna (YouTube)
   ou dropdown pareado de mesma largura (Kototoro).
4. Grupo grande com muitos valores (gênero, tag, país):
   campo "Procurar" dentro do grupo (Kototoro) e grade de
   células iguais (Prime, em altura enxuta).
5. Switch/checkbox como linha inteira clicável, controle
   sempre na mesma coluna direita (Animetail/YouTube).
6. Na TV a mesma folha vira coluna única de linhas
   focáveis: sanfona fechada é uma parada de foco só, abrir
   expande no lugar — controle não atravessa 40 chips pra
   chegar no Aplicar.

Netflix ficou sem referência (Leandro não tem acesso) e
não faz falta: as quatro acima já cobrem folha, sanfona,
coluna rótulo/valor e grade igual.
