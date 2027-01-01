# PotePlay — checklist de release (erros repetidos de CI)

Pedido do Leandro em 23/12/2026: anotar os erros que já
derrubaram a CI mais de uma vez, para não repetir. Conferir
antes de cada push com `[publicar ...]`.

## Antes de publicar

- [ ] **Versão em todos os lugares:** `app/pubspec.yaml`,
  `app/lib/app_version.dart` (versão + versionCode + comentário)
  e título da janela Linux (`app/linux/runner/my_application.cc`).
  versionCode sempre maior que o da release anterior, nunca
  reutilizar.
- [ ] **Teste de versão sem número fixo:** teste que crava
  `'0.1.13'`/`1130` quebra a cada bump (derrubou a CI da
  0.1.13 e quase a da 0.1.14). O teste certo lê a constante
  (`appVersion`/`appVersionCode`) e confere que bate com o
  `pubspec.yaml` — bump não exige editar teste.
- [ ] **Goldens de layout:** mudança de layout invalida as
  fotos de referência. Golden sem PNG no repositório não pode
  derrubar a CI (comparação só onde o PNG existe; asserções
  funcionais rodam sempre). Antes de atualizar golden, olhar a
  imagem nova de verdade em 400/1280/1920 — nunca atualizar no
  escuro. Cuidado com troca automática (regex) dentro do
  próprio helper de golden: já gerou helper recursivo e lint.
- [ ] **Lint do analyze derruba tudo:** `flutter analyze` na CI
  falha até com `info` (ex.: `unnecessary_string_interpolations`
  derrubou a CI #124). Rodar analyze antes do push e tratar
  info como erro.
- [ ] **Teste de rótulo/tamanho frágil:** teste cravando texto
  ou largura exata de botão quebra quando o desenho muda de
  propósito (botão Continuar 168 → 192 derrubou a CI da
  0.1.14 com 808 testes verdes e 1 vermelho). Preferir
  comportamento: rótulo presente, alvo certo, largura mínima e
  altura padrão — não o pixel exato.
- [ ] **Desenho de botão mudou, teste por rótulo quebra:**
  mover/renomear ação do Detalhe (ex.: PC 0.2.4c, ações pra
  coluna esquerda em ícones com legenda) derrubou 5 testes que
  procuravam o texto antigo (`Fontes`/`Trailer`/`Na minha
  lista`/seta) em layout_detalhe, leva_0056/0057 e
  tracking_popup. Ao mudar desenho de botão, grep nos testes
  pelo rótulo/ícone antigo e atualizar pro alvo novo
  (key/tooltip) antes do push — rodar a suíte inteira local
  quando a mudança é de layout, não só o teste novo.
- [ ] **Changelog da versão** em `docs/changelog-<versao>.md`,
  pt-BR, sem figurinhas, com "Qual arquivo baixar?" e Full
  Changelog comparando com a tag anterior.
- [ ] **Sem segredo/dado pessoal** nos arquivos do push:
  varrer token/senha/chave; `app/android/local.properties`
  nunca entra; Client ID público não é segredo, segredo nunca
  entra no app nem no repositório.
- [ ] **Snapshot só com o que mudou:** manifest explícito dos
  arquivos alterados/novos em texto UTF-8, sem PNG de golden,
  sem `test/failures/`, sem cache/build.
- [ ] **Acompanhar a CI até o fim:** release só existe quando
  os assets (APK celular, APK TV, AppImage, ZIP Windows e
  SHA256SUMS) estão anexados na tag. Job verde sozinho não
  prova release; 404 na tag = ainda não publicou ou falhou.
- [ ] **Falhou, corrige tudo de uma vez:** ler todas as
  anotações da CI e corrigir o conjunto antes de republicar,
  para não gastar uma rodada por erro.

## Revisão pequena com letra (regra Leandro, 24/12/2026)

- Correção pequena da mesma versão ganha letra: `0.2.4a`,
  `0.2.4b`, até `0.2.4c` — no máximo 3 correções com letra;
  depois sobe o patch (`0.2.5`).
- A letra vive em `appVersion`, título da janela e tag
  (`v0.2.4b-instavel`, changelog `docs/changelog-0.2.4b.md`);
  o `pubspec.yaml` fica na base numérica (`0.2.4`) e o
  versionCode sobe a revisão (a=1, b=2, c=3 — ex.: `+2042`).
- `ReleaseVersion` (update_check) parseia e ordena a letra;
  teste de versão confere o pubspec pela base sem a letra.

- Golden novo em teste da CI: usar `expectPoteGolden` (pula sem PNG no repo), nunca `matchesGoldenFile` direto — falhou a 0.2.5 duas vezes (CI 140/141).
- Kotlin novo sem compilar local derruba a CI: API do Media3 muda de lugar entre versões (CI 143: `setLoadErrorHandlingPolicy` não existe no `ExoPlayer.Builder`, mora nas fábricas de MediaSource). Mexeu em `.kt`, conferir a API na versão do `build.gradle.kts` e, quando der, compilar o Android local antes do push; sem SDK local, tratar a primeira CI como prova e corrigir o conjunto de uma vez.

- Teste não pode depender de arquivo que o snapshot não
  empurra: workflow (`.github/workflows/`, 403 no conector)
  e PNG de golden antigo no repo derrubaram a CI 153 da
  0.2.7 (FFmpeg empacotamento + barra TV) com 1005 testes
  verdes. Guarda de empacotamento fica no gradle/Kotlin;
  golden de layout mudado vira asserção funcional.
- CI 155 (0.2.7): APK, AppImage e Windows falharam juntos
  com analyze limpo e build Linux local verde — três jobs
  independentes caindo ao mesmo tempo é infraestrutura/
  concorrência até prova em contrário; republicar a mesma
  versão e ler as anotações da rodada nova antes de mexer
  em código que já provou local.
- AppImage sem ícone na CI (26/12/2026): empacotamento não pode depender de binário fora do snapshot (launcher Android) nem pular em silêncio. Ícone vem de `app/assets/icon.png` versionado e o script falha sem ele; conferir `.DirIcon`/`poteplay.png`/desktop no AppImage extraído.
- CI 167 (0.2.8): 1071 testes passaram, 10 falharam em
  detail/layout/tracking — expectativas velhas da leva
  acumulada (botão 48 fora da TV virou 40, ilha do celular
  só ícones sem rótulo de texto, gênero/ano no largo moram
  na barra rápida e não viram chip de filtro ativo, ícone de
  status duplicado legítimo popup+Detalhe, semântica da nota
  sem árvore ligada no harness e toque na bolinha precisando
  de frames da animação). Causa: desenho mudou em várias
  frentes e só o teste novo de cada frente rodou. Prevenção:
  ao fechar leva, rodar local os arquivos de teste de todas
  as telas tocadas (Detalhe, layout/filtros, rastreio) com
  TMPDIR no workspace — /tmp cheio trava a suíte local sem
  erro claro — e regenerar/olhar os goldens 400/1280/1920
  antes do push; golden local velho não vai pro repo, mas
  esconde regressão visual se ninguém olhar.
- CI 170 (0.2.9): 1100 testes passaram, 4 falharam —
  voltar em camadas (guarda de fonte procurava a ordem
  antiga do _onPlayerKey; a decisão virou playerBackAction
  + _consumeBackLayer), privacidade (Otimização nova é a
  11ª pasta trancada pro infantil, contagem cravada era
  10), calendário (↑ do dia agora cai no chip de status
  selecionado, não mais em Semana) e fanart (thumb do
  Detalhe subiu de w=320 pra w=640 na escolha da melhor
  fonte). Causa: expectativas velhas de desenho que mudou
  de propósito na leva. Prevenção: ao mudar navegação,
  categoria de Configurações ou tamanho de imagem, grep
  nos testes pelo nome/contagem/tamanho antigo antes do
  push — os 4 arquivos teriam aparecido.
- CI 173 (0.2.10): 1111 testes passaram, 1 falhou — teste
  puro de economia chamava setEconomicMode, que persiste via
  SharedPreferences sem binding inicializado no harness.
  Prevenção: teste que toca setter que salva inicializa
  TestWidgetsFlutterBinding + SharedPreferences mock no
  setUp, mesmo sendo teste "puro".
- CI 176 (0.2.11): 1126 testes passaram, 6 falharam —
  expectativas velhas da leva (dock ganhou a aba Atividade
  e Configurações virou índice 6; legenda/expansão de foco
  e anel do menu só na janela pós-tecla; contagem de abas
  do IndexedStack 6→7; botão de status sem status semeado
  no harness). Prevenção: aba nova ou regra de foco nova =
  grep nos testes por índice/contagem de abas e por
  requestFocus/tap esperando anel, antes do push.
- CI 177 (0.2.11): 1130 passaram, 2 falharam — tooltip do
  Adicionar ganhou o atalho radial e o teste cravava o
  texto exato. Prevenção: tooltip que ganha sufixo =
  finder por prefixo, nunca texto inteiro cravado.
- Pré-voo local 0.2.12: mural moveu a pintura de foco pro
  design_system.dart e a régua da dock encolheu botões pra
  36 — testes velhos cravavam TvFocusFrame/pintor antigo,
  fonte no main.dart, alvo 40 e centro antigo, e o
  last_aired convertido pra hora local era comparado com
  DateTime UTC. Prevenção: peça que muda de arquivo/tamanho
  = grep nos testes pelo tipo, caminho e pixel antigos;
  data com toLocal compara instante (isAtSameMomentAs).
- CI 184/185 (0.2.14): painel novo com variável `columns`
  sombreada por bool + fechamento a mais derrubou analyze;
  depois 1205 testes passaram e 4 falharam — futuro de tags
  AniList com erro async solto ao fechar o painel
  (`ignore()` no futuro, erro continua no FutureBuilder),
  switches lado a lado em coluna larga contra teste que
  cravava empilhado, e mock HTTP sem UTF-8 manglando
  acento. Prevenção: rodar analyze + suíte do recorte da CI
  local antes do push quando houver Flutter na VM
  (`.tmp/flutter`), e mock com acento nasce
  `Response.bytes(utf8.encode(...))`.

- Correção visual declarada sem prova no tamanho do aparelho
  (01/01/2027, painel atrás da dock e outdoor sem fundo
  voltaram no print do Leandro depois da 0.2.18a): conta de
  maxHeight e teste puro não provam geometria. Prevenção:
  teste de widget no tamanho do aparelho dele (411x914)
  medindo painel.bottom contra o topo da dock e Aplicar
  visível, imagem renderizada olhada contra o print, e
  outdoor com URL quebrada caindo pra reserva — antes de
  declarar consertado.
