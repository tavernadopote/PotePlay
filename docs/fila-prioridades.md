- Config celular clique episódio menu ou reproduzir direto.
- Celular episódio popup central assistir espelhar Chromecast fontes marcar; filme botão espelhar.
- Configuração switch sombras cartões/botões contraste temas papel parede.
- Reutilizar sombra cartão rastreio padronizar cartões.
- Cartões/borda sutil similares recomendados elenco capas, organização visual.
- Borda leve pôsteres contraste temas.
- Cards episódios fundo sutil sempre, hover/foco contraste maior.
- Check episódio não marcado contraste todos temas.
- Botão Assistir vira Continuar T1:E4/metade episódio quando progresso.
- Cartaz Home nova versão novidades clicar atualizar, igual login/token.
- Destaque foco padrão único método banner em categorias/capas/nav, nunca ícone invisível.
- TV foco botão banner Home não rola até topo, banner oculto ancorado; garantir scroll completo ao focar banner.
- TV foco seleção precisa destaque claro sempre visível; esconder setas laterais carrossel no layout TV controle.
- **Bug TV navegação** 20/12: voltar fecha app em vez focar Home/nav; barra lateral inalcançável controle após passar itens, idem barra topo; foco deve alcançar navegação antes fechar.
- Versionamento Leandro 20/12: build testada = **0.1.0 beta**; Leva A correções = **0.1.1**.
- Login TV por QR celular sem navegador: Simkl e qualquer fluxo navegador abre popup QR, celular autoriza, TV conclui polling; verificar OAuth/PKCE/device flow antes implementar.
- APK TV TCL instalou rápido e iniciou rápido 20/12 confirmado. Bug foco TextField é global todas caixas texto TV, teclado fecha e continua preso; conferir PC também.
- **Bug TV foco preso TextField** (20/12): campo usuário controle setas laterais movem cursor mas cima/baixo não saem, voltar sai tela inteira; setas verticais devem sair campo e voltar primeiro desfocar. Entra Leva B navegação/player, sem build só por isso.
# PotePlay — fila por prioridade

Criada em 19/12/2026 a pedido do Leandro: metas/lista com
prioridade definida, **bug sempre na frente de adição**.
Atualizar aqui quando um item entrar, sair ou mudar de nível;
o histórico do que já entrou continua em `docs/levas.md`;
a visão por tempo (implementado/agora/próximo/futuro) fica em
`docs/roadmap-tempo.md`, atualizada a cada leva.

Regras que valem pra fila inteira:

- Instável fecha a cada ~10 modificações; estável (beta)
  fecha a cada ~30–50 modificações estabilizadas
  (0.1 → 0.2 → 0.3).
- Versão só fecha quando o Leandro diz que a leva acabou.
- Toda entrega vai com a listinha do que entrou.
- Toda release só fecha com changelog próprio em
  `docs/changelog-<versao>.md` (Markdown, pt-BR, sem figurinhas),
  colado nas Release notes — processo em `docs/changelog.md`.
- Nada de opção de enfeite: o que aparece tem que funcionar.

## Próxima leva — layout do Detalhe no celular (pedido do Leandro, noite de 22/12/2026)

Origem: print dele da 0.1.12 no celular (THE GHOST IN THE SHELL).
Palavras dele: "ajustar o layout e economizar espaços",
"tenho alergia a layout quebrados como esse onde as coisas
ficam tudo desalinhados" e alinhamento em todo o layout é
de extrema importância, com uso fácil e acesso rápido ao
que é importante. **Trabalho de amanhã (23/12), não da noite.**

O que o print mostra, pra atacar nessa ordem:

**Estado 23/12/2026 (frente B, aguardando CI + teste do
Leandro — nada provado ainda; VM sem Flutter, goldens novos
em `app/test/layout_detalhe_filtros_2312_test.dart` pra
gerar e OLHAR em 400/1280/1920 no CI, junto dos goldens
antigos do Detalhe/painel que mudam):** itens 1–8 e a parte
de layout do 10 implementados — título só no cabeçalho
compacto; Continuar/Fontes/Trailer logo após ele, os três
com 48 de altura, uma linha só sem partir palavra;
Disponível/Salva em grade de rótulo fixo + chips de altura
fixa (na TV saiu de dentro da fileira de botões, onde
flutuava órfão); gêneros+tags numa seção compacta depois
da sinopse/episódios, um "Mais N" só, expandir contido com
busca e rolagem interna; painel de filtros com grupos
Tipo/Outras buscas (sem traço solto)/Fonte/Organizar/
Filtrar/Refinar/Formato, chips de 36, switches em linhas
de 48 com controle na mesma coluna, dropdowns de 48 em
grade de células iguais sem órfão, rodapé fixo com estado
inteiro acima das ações e filtros ativos removíveis acima
dos resultados; sinopse no Automático prioriza pt-BR
também com a TV em inglês (`resolveOverviewLanguage`;
inglês continua escolhível em Localização). Foco lavado da
TV (item 10/11) é da frente de foco global, não desta.

1. **Ações importantes sobem** — Continuar/Fontes/Trailer
   só aparecem depois de tags, gêneros e cartão de rastreio;
   acesso rápido ao importante vem antes do resto.
2. **Botão Continuar quebra** — texto parte em "Continu/ar"
   e o botão fica mais alto que Fontes/Trailer; os três com
   mesma altura, alinhados, sem quebra de palavra.
3. **Título duplicado** — aparece na barra superior e de
   novo no cabeçalho; manter um só e ganhar o espaço.
4. **Tags e gêneros gigantes** — chips grandes com "Mais 16"
   e "Mais 4" ocupam meia tela; chips compactos, mesma
   altura/padding, agrupados sem desalinhar as fileiras.
5. **Cartão Disponível/Salva enxuto** — chips menores e
   alinhados numa grade só, sem fileira órfã (MyAnimeList
   sozinho), mantendo a informação de fontes e destinos.
6. **Regra geral da leva** — economizar espaço onde der,
   alinhamento padronizado em todo o layout (mesmas margens,
   alturas e espaçamentos), conferido em print/golden de
   celular (~400) olhado de verdade antes de entregar.
7. **Painel de filtros entra na mesma leva** — print dele da
   noite de 22/12 ("os filtros de pesquisas estão tristes"):
   chips de Tipo/Fonte quebrando irregular, switches soltos,
   dropdowns desalinhados com órfão e rodapé truncando.
   Pesquisa de referências e proposta completa (ordem nova do
   Detalhe, painel por natureza, tokens de alinhamento) em
   `docs/layout-detalhe-filtros-pesquisa.md` — ler antes de
   mexer nas duas telas.
8. **Critério do Leandro (22/12, 22:27)** — resultado moderno,
   encaixado no Material Design e confortável de navegar, sem
   medo de tocar no item errado: alvos de toque generosos e
   separados, grupos claros e nenhuma lista enorme (gêneros,
   tags, fontes) abrindo de um jeito que quebre o layout.
   Lista grande fica contida no próprio grupo/folha, com busca,
   rolagem interna e selecionados visíveis; abrir um grupo não
   empurra nem desalinha o resto. Referências dele: folha
   agrupada do Kototoro, sanfona do Animetail, coluna
   rótulo/valor do YouTube, grade de células iguais do Prime e
   abas Filtrar/Ordenar/Visualizar herdadas do Tachiyomi —
   modernizar o padrão, não copiar a aparência antiga.
9. **Chromecast direto do episódio** — print dele de 22/12
   22:38: o menu do episódio (Assistir / Fontes / Marcar)
   ganha também a opção de reproduzir no Chromecast, sem
   precisar abrir o episódio e esperar carregar no aparelho;
   a fonte resolve e já abre na tela de controle do Cast.
   Polir os passos até reproduzir entra na mesma leva de
   amanhã (23/12), junto do layout.
   Pré-requisito do teste (22/12, 22:42): a TCL dele pode
   estar com o receptor Chromecast built-in/Google Cast
   desativado no debloat, e o Google Play Services da TV
   está desativado por ele — Cast depende dele no receptor,
   então conferir/reativar os dois (medindo o peso na TV
   fraca) vem antes de testar o atalho; app de terceiro
   (ex.: AirScreen) só como último recurso.
   **Implementado em 23/12/2026 (aguardando CI + teste no
   celular com a TCL — nada provado ainda):** menu do
   episódio (celular/tablet Android) ganha "Transmitir este
   episódio (Chromecast)"; a fonte resolve igual ao Assistir
   automático (filtro/prioridade/reuso de link fresco, tela
   de carregamento cancelável) e cai direto na tela de
   controle do Cast (`cast_ui.dart`), sem abrir o episódio
   nem carregar no aparelho. Passos polidos: conferir sender
   (Play Services do celular), avisos honestos da fonte antes
   de conectar, descoberta relida a cada 2 s com checklist do
   receptor após 12 s sem aparelho (Cast built-in + Play
   Services da TV + mesmo Wi-Fi), timeout de conexão de 30 s
   com erro honesto, controles ao vivo (posição/seek ±10 s/
   volume/legenda WebVTT-TTML), progresso/continuar e
   assistido alimentados pelo receiver, fechar mantém
   transmitindo e reabrir oferece só os controles; sem fonte
   HTTP, Fontes vira escolha manual e P2P é recusado com
   motivo. Nativo: erro do receiver (codec/header) vira
   mensagem e sessão que cai não pendura a tela. Botão do
   filme não entrou nesta leva: cairia na fileira de ações
   que a frente de layout está mexendo — o caminho já aceita
   filme, falta só o botão quando a fileira fechar. Teste
   dele: primeiro o pré-requisito acima na TCL, depois menu
   do episódio → aparelho → reproduzindo na TV.
10. **Desalinhamento também na TV** — foto dele de 22/12
    22:55 na TCL: título duplicado, botão de ação focado
    lavado sem texto legível, chips Disponível/Salva em
    fileiras tortas, Assistindo flutuando órfão à direita,
    controle de episódio solto e sinopse em inglês na TV
    (no celular veio em pt-BR — conferir por que a prioridade
    de sinopse localizada não valeu nesse perfil/aparelho).
    A leva de layout vale pra todas as telas, não só celular:
    mesma ordem, mesmos tokens, foco legível e conferência em
    print/golden 1920 olhado de verdade.
11. **Foco de navegação na TV** — relato dele de 22/12 22:57:
    o destaque de foco ainda não aparece em todas as
    interfaces e não respeita a borda configurada: ele pôs
    arredondamento quase zero e, em áreas específicas como
    Configurações, o foco continua extremamente arredondado.
    Regra: foco é sobreposição clareada exatamente do tamanho
    e do formato do botão, seguindo o raio configurado em
    qualquer tela/componente, sempre visível e com texto
    legível — auditar todas as interfaces na leva de layout.
    Caso concreto dele: na tela de escolher fontes o foco
    some de vez; depois apareceu, mas ele apertava as setas
    sem ver nada mudar — foco inicial invisível ou perdido
    fora da área visível também é bug: ao abrir qualquer tela,
    o foco nasce visível num item óbvio e nunca some ao navegar.
    **Implementado em 23/12/2026 (aguardando CI + teste na TCL —
    nada provado ainda; VM sem Flutter, sem screenshot):**
    painel de fontes nasce com foco visível (chip "Todas"
    enquanto busca, primeira fonte quando chega, sem roubar
    de quem já navegou) e tile com moldura própria no raio
    exato do card; janela flutuante centralizada sem foco
    próprio pousa no primeiro controle em ordem de leitura;
    overlay global parou de duplicar quem já clareia sozinho
    no formato exato (botão de ícone e segmentado — era a
    pílula sobre segmento quase quadrado em Configurações) e
    passou a ler o raio exato de chip, InkWell pelado (card
    de canal/EPG), caixa de seleção/radio e do interruptor
    (pílula real dele); três molduras que escalavam o raio
    duas vezes corrigidas. Testes novos em
    `app/test/leva_2312_foco_rotacao_test.dart` pra CI.
12. **Hipótese do Leandro: algum limitador nosso estrangula o
    vídeo na TV** (22/12 23:00) — nas palavras dele, medo de
    ter macete demais pra ficar leve, igual Minecraft cheio de
    mod de otimização que não se conversa e pesa mais que um
    terço deles; a auditoria inclui remover otimização
    redundante/conflitante e deixar um caminho só, simples.
    Princípio dele: o que é bom naturalmente — como escolher a
    resolução no próprio app — costuma funcionar melhor que
    macete por linha de comando mexendo em cache a cada frame;
    preferir controle simples e nativo a truque escondido.
    Otimizar demais pode estar
    impedindo carregamento minimamente funcional. Auditar
    limitador por limitador com teste A/B e diagnóstico, sem
    chutar: teto de qualidade/bitrate/fps da TV fraca, buffer
    Media3 em bytes e janela, áudio AAC por software, escolha
    de fonte/qualidade automática, fallback de decoder e
    composição da superfície. Comparar a mesma fonte/episódio
    no Arvio/Stremio e no PotePlay; afrouxar um limite por vez
    em build de teste e medir arranque, buffer, frames e RAM
    antes de concluir que é a TV. Sintoma dele na 0.1.12
    (22/12 23:01): roda travando muito — áudio anda um pouco
    com imagem congelada, pula frame, demora, vem mais um
    pouco de áudio e repete. Ao tentar sair do player, a TV
    reiniciou de novo (22/12 23:04) — contenção da 0.1.12 não
    resolveu o reinício; não pedir pra ele repetir esse teste.
    Diagnóstico da foto dele (23:05): libmpv, h264,
    hwdec mediacodec-copy, 23,976 fps, 607 frames descartados
    no decoder, avsync 15,5, textura 960x540, fonte FenixFlix
    1080p — ou seja, caiu pra reserva libmpv com cópia por CPU,
    o caminho que satura a TV fraca.
    **Estudo SmartTube feito** (`docs/player-smarttube-combinacao.md`):
    a leveza dele é a combinação — app nativo com um ExoPlayer
    só, SurfaceView direta (TextureView só ajuste/Android
    antigo), formato padrão pelo suporte real do decoder e
    formato sem suporte escondido, buffer padrão folgado
    (30 s, sem teto em bytes no nível médio), hardware primeiro
    com software de reserva, dezenas de tweaks desligados por
    padrão e erro degradando em degraus (fonte de dados →
    buffer → qualidade) sem trocar de motor. Parte é da fonte
    (escada adaptativa do YouTube), que extensão não tem: no
    PotePlay a resolução certa se escolhe na fonte. Auditoria
    A/B registrada no estudo, um degrau por vez: Media3 sem
    cair pra libmpv → buffer estilo SmartTube → um limitador
    só → áudio hardware → tela nativa sem Flutter. Regra:
    padrão simples, macete é exceção desligada por padrão.
    **Implementado em 23/12/2026 (degraus A–C juntos, build de
    teste, aguardando teste na TCL — nada provado ainda):**
    na TV o Media3 é caminho único e erro NÃO cai mais pra
    reserva libmpv/`mediacodec-copy` (degrada pra outra
    fonte/qualidade na mesma posição, motivo no diagnóstico);
    buffer folgado janela até 30 s (piso 15 s), arranque 2,5 s,
    retomada 5 s, teto em bytes RAM/18 entre 24–64 MiB
    (≈51 MiB na TCL); um limitador só (resolução na fonte,
    TrackSelector sem teto de bitrate/fps); áudio hardware
    primeiro com exceção provada AAC/MP3 software primeiro
    (hardware AAC falhou na TCL), decoder que engajou e
    política no diagnóstico; saída libera player/superfície
    limpo. Ajustes finos nomeados e ligados no código pra
    subcategoria Avançado (`TvPlayerAdvancedTweaks`:
    permitir reserva libmpv, forçar áudio hardware), desligados
    por padrão e sem UI ainda — auditoria completa das
    configurações é o item 14. Se ainda congelar/reiniciar,
    próximo degrau é a tela nativa sem Flutter (E).
13. **Diagnóstico da TV copiável pelo celular** — print dele
    de 22/12 23:10: em Sobre → Diagnóstico só há Copiar
    diagnóstico (inútil na TV) e Relatar no GitHub. Adicionar
    botão QR que abre página local no celular com o diagnóstico
    completo pra copiar, reaproveitando o padrão seguro já usado
    no relatório de erro e no login por QR.
    **Implementado em 23/12/2026 (aguardando CI + teste na
    TCL com o celular — nada provado ainda):** Sobre →
    Diagnóstico ganha "Copiar pelo celular (QR)" ao lado do
    Copiar; o diálogo mostra a prévia exata do texto que o
    celular recebe (mesmo diagnóstico + cota do botão Copiar,
    passado pela sanitização do relatório — sem dado pessoal
    novo) e o QR abre página local temporária de copiar
    (token de 128 bits, mesma rede, só GET, expira em 10 min
    e fecha com o diálogo; servidor generalizado
    `LocalPhonePageServer`, o mesmo do relatório de erro).
    Sem rede local, o diálogo avisa em vez de mostrar QR que
    não resolve. Teste dele: na TCL, Sobre → Diagnóstico →
    QR → câmera do celular → copiar e colar.
14. **Configurações avançadas escondidas por padrão** (pedido
    dele 22/12 23:38, modelo SmartTube): ter ajuste não obriga
    usar. Auditar todas as configurações e mover o que for
    avançado pra uma subcategoria Avançado dentro do próprio
    grupo; opção de ativar configurações avançadas controla
    ver/editar — desativada, elas nem aparecem. Perfil infantil
    nunca acessa configuração avançada, mesmo com a opção ligada
    no perfil adulto. Padrão de tudo continua simples e nativo.
    Implementado em 23/12/2026 (aguardando CI/teste do
    Leandro, sem release): interruptor geral no topo de
    Configurações (perfil infantil nem vê), subcategoria
    Avançado dentro do grupo — Player e fontes (motor interno,
    decodificador, cache de rede, sincronia, diagnóstico e os
    ajustes TV reserva libmpv/áudio hardware, desligados por
    padrão e ligados de verdade), Aparência (cartazes/linhas/
    layout manual), Armazenamento (percentual/teto do cache) e
    Sobre (atualizações instáveis). Desligado, nem aparece —
    inclusive na busca (termos avançados só casam com o
    interruptor ligado) — e ajuste fino novo do player ligado
    não vale enquanto o interruptor estiver desligado (volta
    ao padrão simples); escolha antiga já feita (ex.:
    atualizações instáveis, layout manual) continua valendo,
    só some da tela, pra não cortar quem já usa. Contas/login/chaves ficam
    fora de propósito: são porta de entrada, não ajuste fino;
    grupos já trancados pro infantil seguem trancados.
    Auditoria completa com critério e lista por grupo em
    `docs/configuracoes-avancadas-auditoria.md`.
15. **Bug: girar o celular zera a pesquisa** — relato dele de
    23/12 00:42: abre uma série a partir da página de pesquisa,
    deita o celular (gira a tela) e, ao voltar, a pesquisa
    zerou. Preservar termo, filtros, resultados e posição da
    rolagem ao girar e ao voltar do detalhe.
    **Implementado em 23/12/2026 (aguardando CI + teste no
    celular — nada provado ainda):** causa era o corpo do
    Shell mudando de lugar na árvore ao cruzar 720px na
    rotação (barra inferior <-> coluna/cabeçalho), o que
    destruía e recriava todas as abas; o corpo ganhou chave
    global e só muda de pai, preservando termo, filtros,
    resultados e rolagem ao girar e ao voltar do detalhe.
    Teste de rotação (400 -> 1000 -> 400, mesmo estado) em
    `app/test/leva_2312_foco_rotacao_test.dart` pra CI.
16. **Filtro do Kototoro como referência** — print dele de
    23/12 00:53 ("agora esse filtro deu uma aula"), entra no
    item 7 (painel de filtros) desta leva. O que copiar do
    desenho, sem copiar código: contador de filtros ativos
    no título e no botão Filters; Tipo em botões segmentados
    grandes; predefinição de idioma em chips com Gerenciar;
    tipo de fonte em chips marcáveis com contador (9/9),
    reunindo os ecossistemas num grupo só; interruptores em
    ilhas com explicação curta embaixo (apenas fontes
    fixadas, esconder fontes vazias, tags bloqueadas com
    Gerenciar e estado); rodapé fixo Resetar / Cancelar /
    Aplicar. Fora da folha, atalho rápido "Esconder fontes
    vazias" ao lado de Filters e resultados agrupados por
    fonte com contagem e "See all". Ligação direta com o
    que já estava na fila: fonte como filtro de verdade,
    fonte vazia (caso King Cine) escondível, e dicionário
    de tipos das extensões (movie=Filme, animes/Anime=Anime).

## P0 — antes de fechar a 0.1.0 (primeira estável)

1. ~~**Teste do Leandro na 0.0.61**~~ — **confirmado
   por ele em 19/12/2026** (salvamento local de título
   TMDB/extensão funcionando).
2. ~~Verificador de atualização~~ — **feito na 0.0.62**
   (decisão do Leandro 19/12/2026, antes da tag).
3. **Pré-requisitos da publicação** (do desenho de canais):
   - Workflow subido pelo Leandro em 19/12/2026 e
     Actions verde nos 3 jobs (APK, AppImage, Windows)
     no run 50564638264, após corrigir abiFilters e o
     ícone launcher vetorial.
   - APK funcionando no celular do Leandro (print
     19/12/2026 à noite); falta confirmar na TV
     (armeabi-v7a) e o EXE do Windows abrindo.
   - ~~Repositório público~~ — **feito em 19/12/2026**
     (conferido: nenhum token/senha/dado pessoal aberto;
     o item do Simkl é só o identificador público do app).
   - GitHub Pages configurado pelo Leandro (main, /docs);
     **falta verificar** se os prints subiram e o site
     está no ar em tavernadopote.github.io/PotePlay.
   - Keystore próprio como secret antes do primeiro APK
     público (trocar de chave depois quebra o update).
   - Workflow: tag `-instavel` vira pre-release sozinha;
     assets com nome padronizado
     (`PotePlay-<versão>-android-arm64-v8a.apk`,
     `-android-armeabi-v7a.apk`, `-linux-x86_64.AppImage`,
     `-windows-x64.zip`) + `SHA256SUMS.txt`.

## P1 — próxima instável: polimento do celular (~10 itens)

Origem: prints do APK no celular do Leandro em
19/12/2026 à noite. Diagnóstico dele: layouts quebrados
no modo celular, navegação inviável em vários pontos,
trocar de fonte assistindo é quase impossível (filtro
ocupa o topo e sobra pouco espaço pra lista), episódios
por último no Detalhe e grade do Descobrir com só
2 colunas em proporção ruim. **Só plano registrado —
não implementar antes do sim/fechamento da leva.**
Bug antes de adição: esta leva vem antes de Contas em
cards.

Plano da leva (ordem sugerida, fundação primeiro):

1. **Auditoria compacta** — varrer Home, Descobrir,
   Detalhe, Minha Lista, streaming, player e
   Configurações em largura de celular (~360–400 dp),
   listando overflow, sobreposição e alvo de toque
   pequeno; prints de referência antes de mexer.
2. **Grade proporcional** — Descobrir/streaming/listas
   deixam de ser 2 colunas fixas: colunas por largura
   (meta 3 no celular comum), capa em proporção
   padronizada, título/ano sem estourar o card.
3. **Ordem do Detalhe compacto** — capa + status,
   Assistir/Fontes, descrição e **episódios logo
   abaixo da descrição**; elenco, informações,
   similares e Mais do TMDB depois.
4. **Cards de episódio no celular** — largura e
   proporção revisadas (não esticar demais), temporada
   em chips roláveis, texto truncado sem quebrar.
5. **Trocar fonte assistindo** — painel de Fontes em
   tela cheia ou folha inferior alta; filtros
   colapsáveis/chips roláveis numa linha só, e a lista
   de fontes ocupando a maior parte da altura.
6. **Painéis do player** — Áudio, Legendas, Formato e
   Velocidade com altura e rolagem próprias no celular
   (retrato e paisagem), sem esconder o conteúdo atrás
   dos controles.
7. **Player retrato/paisagem** — título e relógio sem
   sobrepor barra de status/bateria, áreas seguras
   respeitadas, vídeo e controles proporcionais;
   avaliar girar pra paisagem ao assistir.
8. **Filtros em folha inferior** — Descobrir e página
   de streaming: folha rolável com Limpar/Aplicar fixos
   embaixo, sem cobrir a grade inteira sem saída.
9. **Navegação e toque** — barra inferior, voltar e
   botões com alvo mínimo confortável (~48 dp),
   espaçamentos padronizados, nada colado na borda.
10. **Conferência visual** — goldens/prints em 400
    (além de 1920/1280) olhados de verdade e teste do
    Leandro no aparelho antes de fechar a versão.

Critério de aceite: no celular dá pra navegar sem
layout quebrado, trocar de fonte no meio do filme sem
brigar com o filtro, episódios aparecem após a
descrição e a grade mostra mais títulos por tela sem
apertar as capas.

Também P1 (bug, fora do polimento): **fonte sem ID** —
O Mentalista (TMDB) não achou imdb/kitsu no Simkl;
buscar ID via `external_ids` do TMDB antes de desistir
(print 19/12/2026).

Acrescentado pelo Leandro na madrugada de 20/12/2026
(prints do celular; regra dele: melhoria que claramente
ajuda todos os layouts vale PC/celular/TV sem precisar
repetir):

11. **Cor Sistema no Android** — não respeita a cor do
    aparelho (Android lilás, app caiu no verde reserva);
    usar a cor dinâmica do sistema corretamente.
12. **Cabeçalho da Página de Conteúdo** — título longo
    sobrepõe contagem/estrela no estreito; truncar ou
    empilhar. Grade segue a proporção aprovada da Home
    (3 colunas no celular, não 2 enormes).
13. **Botões do Detalhe estreito** — Assistir/Fontes/
    Trailer quebram de linha conforme a largura;
    padronizar tamanhos no compacto.
14. **Filtros da página de streaming** — quebram em
    várias linhas e tomam a tela; linha rolável compacta
    como os outros painéis.
15. **Seções longas do Detalhe** — títulos alternativos,
    canais e palavras-chave colapsados em no máximo
    2,5 linhas, com seta pra expandir.
16. **Volume pareado no Android** — celular/TV o volume
    do app anda junto com o do aparelho (não separado
    como no PC); configuração liga/desliga, no Android
    já nasce ativado.
17. **Orientação do player configurável** — padrão
    horizontal fixo, opção automático conforme o
    aparelho. Futuro: layout retrato estilo YouTube
    (vídeo limpo no topo, controles/painel abaixo).
18. **Toque repetido na aba ativa** — volta ao início/
    recarrega a seção; em Configurações volta pra raiz,
    e se houver algo pra salvar, o foco vai pra
    salvar/cancelar.
19. **Botão voltar sobe a hierarquia** — de onde estiver,
    volta canto por canto até a Home; na Home, fecha o
    app (importante na TV). Configuração liga/desliga
    pra fechar ao voltar na Home.

Com os acréscimos, a leva passou dos ~10 itens de uma
instável. Proposta pra aprovação do Leandro (fundação
primeiro, bug antes de adição):

- **Leva A (layout quebrado):** itens 1–6, 8, 11–14
  + bug do Mentalista.
- **Leva B (navegação/player):** itens 7, 9, 15–19
  + conferência visual (item 10) fechando as duas.

### P1 seguinte (depois do polimento celular)

- **Contas em cards** (Leandro, 19/12/2026): cada conta
  vira card amigável, card próprio de sincronização
  local × Simkl com validação e detalhes, visual mais
  dinâmico e menos bruto que o Material puro atual.

## Aguardando o sim do Leandro (não implementar antes)

- **Utilidades VLC/MPV + ideias Kototoro avaliadas**
  (20/12/2026, `docs/avaliacao-vlc-kototoro.md`): relevante
  ir pra tempo específico, capítulos (reaproveitar
  chapter-list), normalização com interruptor/prova na TCL
  e lista detalhada nas páginas de conteúdo; descartar
  ciclar faixa, equalizador de bandas, grade em %,
  transição hero e paleta pela capa; estacionar loop A-B,
  foto do quadro, quadro a quadro, marcadores e modo por
  seção, cada um com gatilho. Não fura a fila atual.
  Sim do Leandro em 20/12 pros quatro relevantes +
  grade compacta como 3º modo; o resto segue
  descartado/estacionado como avaliado.

## P2 — depois da beta

- **Temporadas de anime pelos relacionados do Simkl**:
  ícones Temporada 1/2/3 ligando pras entradas
  continuação/prequela, sem remover nada; mesmo botão
  de temporada, por trás dois comportamentos (série
  troca episódios, anime abre a página da temporada).
  Inclui a leva cuidadosa de temporadas unificadas sem
  quebrar a marcação (numeração do Simkl é a verdade).
- **Múltiplos rastreadores** (AniList/MyAnimeList/Trakt/
  Kitsu além do Simkl, aba Local na caixa de rastreio):
  o mais avançado vence (episódio/status/nota maior
  atualiza o menor). Foco atual continua Simkl.
- **Pareamento LAN / servidor / teia de aparelhos**:
  completo + servidor + cliente, mapa dinâmico dos
  aparelhos, sincronização sem nuvem. Desenho registrado
  22/12/2026 em `docs/servidor-cliente-fino.md` (Seanime
  modelo, Jellyfin referência; fases: prova isolada →
  assistir direct → proxy/transcode → teia → servidor Android; painel de configuração + segundo plano, descoberta sem IP manual; seção Servidor no painel pra administrar clientes/perfis/reproduções e relatórios agregados com privacidade local; cliente fino TV = navegador isolado de serviço único/origem única, login aparelho+perfil, um procura o outro por mDNS com QR/IP de reserva, sync WebSocket, D-pad-first, config de perfil no cliente e núcleo/segredo só no servidor; reprodução estilo Jellyfin Android TV: casca nativa Media3/SurfaceView com web suspensa, capacidades medidas e escada direct/proxy/remux/direct-stream/transcode com teto e motivo).
- **Chromecast**: celular vira controle de reprodução.
- **Player Android/TV**: Media3/ExoPlayer padrão no APK,
  libmpv de reserva, cache menor pra TV de ~1 GB.
- **Conta do app / nuvem de configuração**: login,
  pareamento da TV por QR, sincronizar
  configurações/perfis/extensões.

## Futuro distante (só com o app perfeitamente funcional)

- Assinatura opcional baratinha (~R$ 1–2) pela nuvem
  própria de sincronização; o app continua aberto e
  gratuito, o serviço é que se paga.
- PotePlay como launcher/home da TV, começando pelo
  básico (apps instalados).

## Estacionado / descartado (não empurrar)

- **IPTV/Pluto**: de lado a pedido do Leandro; o caminho
  do player ao vivo já provou funcionar com canal de
  extensão, o problema é a lista/sessão do Pluto.
- **Abrir episódio no streaming oficial** sem extensão:
  ideia descartada pelo Leandro, não re-propor.

## Feito recentemente (não repetir na fila)

- 0.0.59: categorias da extensão no Descobrir inteiro,
  Minha Lista no modelo novo com contagem real, colar
  token TMDB funcionando.
- 0.0.60: cor Sistema com variante clara/escura, base
  Windows, workflow completo, guia (`docs/guia.md`) e
  site de apresentação com prints seguros.
- 0.0.61: identidade local por qualquer ID (local
  primeiro, Simkl backup), Assistido marca todos,
  salvamento automático sem botão Salvar.
- Workflow subido no GitHub pelo Leandro (19/12/2026).
- 0.0.62: verificador de atualização + interruptor de
  instável, antes da tag v0.1.0.
- 0.0.63: bug rolagem Home (placeholder exato + fileira viva); Actions diagnosticado (assets PNG ausentes no repo).
Aprovados Leandro (20/12): tempo específico, capítulos,
normalização, lista detalhada e grade compacta (nome
dentro da capa, degradê embaixo) como 3º modo na mesma
leva da lista detalhada. Detalhe:
docs/avaliacao-vlc-kototoro.md.
Auditoria de navegação só com controle (20/12): testes
cobrirem todas as áreas alcançáveis só com setas, OK e
voltar, sem mouse/toque e sem armadilha de foco.
Perfil idade teto para baixo, livre mais restrito. Sem classificação: ocultar em perfil infantil (decisão 20/12, Leandro aprovou); borrão na capa só como opção do adulto responsável.
Buscar listas online Simkl e ativar como carrossel, além catálogos extensões; pesquisar API.
  Pesquisa 20/12/2026 (api.simkl.org/guides/custom-lists e /all-endpoints):
  listas personalizadas existem na API (beta), mas leitura é só PRO/VIP
  (conta grátis recebe premium_only) e NÃO há endpoint de busca global de
  listas — só GET /lists/user/{userId} (listas de um usuário) e
  GET /lists/{id} (uma lista pelo ID). Scraping do site é proibido.
  Ou seja: busca livre de listas pra todo mundo não dá pela API hoje.
  Caminhos possíveis: (a) suporte opcional pra quem tem PRO/VIP colar
  link/ID da lista ou ativar as próprias/seguindo como carrossel;
  (b) deixar engavetado até o Simkl liberar busca/leitura grátis.
  Decisão Leandro 20/12 noite: abordagem integrada dinâmica (existentes
  primeiro, online abaixo; listas também no Descobrir), ciente do limite
  PRO/VIP/sem busca global. Botão ao lado da busca entra de qualquer
  jeito (vale pros catálogos de extensão também).
Botão adicionar catálogo ao lado busca carrosséis ativos, não fundo.
Busca catálogos integrada dinâmica existentes+online abaixo; listas também Descobrir. API Simkl PRO/VIP sem busca global limita.
Traço separador tipos Descobrir sem busca vs só busca.
Detalhe aba Listas onde título aparece, respeitar API PRO/VIP.
Nomes OP/ED anime: Simkl/TMDB não trazem de forma confiável; MyAnimeList tem. Leandro 20/12: não faz falta agora, só reconsiderar se MAL entrar como rastreador. Botão pular abertura segue por AniSkip/IntroDB/capítulos.
Descobrir pesquisar canais/serviços streaming além listas.
Traço separador com espaçamento igual botão dos dois lados.
Janela changelogs GitHub versões recente→antiga, marcador versão atual.
Cartões agrupar configurações sliders, cor leve sombra configurável.
Bolinha Sistema mostrar cor real tema aplicado, não verde fixo.
Seletor temas retângulos em pé prévia 3-4 cores, não pílulas.
Temas lista lateral rolável círculo dividido cores nome baixo.

PENDÊNCIA Trakt (22/12/2026): registrar app oficial do PotePlay — conta Trakt do Leandro + GitHub verificado, app de desenvolvimento e depois pedido de produção somente-leitura; colar o Client ID de produção em `officialTraktClientId` (lib/trakt.dart). Sem isso, busca de listas do Trakt só com Client ID próprio colado em Contas → Trakt. Client Secret nunca no app.
PENDÊNCIA AniList (22/12/2026): termos da API proíbem uso em serviço concorrente de lista/tracker pra todos os dados (docs.anilist.co/guide/terms-of-use). PotePlay é catálogo/tracker: confirmar enquadramento/pedir permissão (contact@anilist.co) antes de divulgar AniList como recurso; uso atual é leitura pública complementar, sem conta, sem coleta em massa.

**Catálogo/rastreio por tipo** (prioridade Leandro 22/12/2026, desenho em `docs/anilist-base-anime.md`): filme/série catálogo TMDB e rastreio Simkl; anime catálogo AniList sem login; rastreio sem exclusividade — Local primeiro e sincroniza com todos os conectados com ponte de ID (chips de destino, revisão Leandro 22/12/2026). Feito na 0.1.11: cache de pares anilist↔mal↔simkl (negativo 7 dias), Descobrir/busca/Detalhe de anime AniList com fallback Simkl, login AniList pela página web de aprovação em Contas (token por perfil, Client ID oficial 61160 embutido — redirect PIN —, sem campo de ID próprio, segredo nunca no app; na TV, QR abre página local no celular que aprova na AniList e envia o token de volta, 0.1.12) e rastreio de anime roteado (status/progresso/nota/remover/player/leitura no Detalhe). Caixa de rastreio com chips de destino (Local sempre; Simkl/Trakt/AniList conectados; AniList nunca filme; ✓ = também salva ali; genérico pra título de extensão Stremio sem ID = Local até parear; login Trakt por código de aparelho com app próprio). Próxima fase: botões Temporada 1/2/3 na UI pela cadeia de relações (anime navega pra página da temporada), Home anime AniList, Minha Lista de anime lendo a lista AniList conectada. Depois: migração de biblioteca em lote com mapa aberto Fribb/anime-lists (ODbL, atribuição) sob demanda pros sem idMal; nunca api.malsync.moe. Termos AniList seguem pendência acima — fallback total existe pra desligar sem quebrar.

Login AniList sem copiar token (pergunta Leandro 23/12/2026): falta redirect próprio registrado no cliente AniList em vez da página PIN — esquema customizado `poteplay://` capturado pelo app no celular/PC (docs oficiais aceitam custom URI scheme; PIN é só pra quem não consegue redirect). Um redirect por cliente: TV continua via celular capturando e enviando local, ou cliente separado localhost pro PC. Troca do redirect na conta AniList é do Leandro; implementar captura/deep link no app.
Layout Detalhe ajuste pós-0.1.13 (prints Leandro PC 23/12): gêneros embaixo aprovados; cartão de rastreio encaixar ao lado no largo (espaço vazio à direita do cabeçalho) em vez de faixa larga; no celular botões Assistir/Fontes empilhados ao lado da capa no espaço sobrando (Assistir em cima, Fontes embaixo, mesma largura), rolagem fácil libera. Conferir também divergência contagem episódios cabeçalho 46 × rastreio/lista 200 no mesmo título e status releasing em inglês.
Correção desenho Leandro 23/12: mobile cartão rastreio continua abaixo do pôster (card grande, adequado ali); Assistir/Fontes no espaço abaixo do título/informações ao lado da capa. Sem botão espelhar por enquanto — lógica futura talvez popup ao clicar Assistir, ainda não decidida. PC cartão rastreio ao lado da capa no espaço sobrando.
Feito acumulando pra 0.1.14 (sem publicar, Leandro 23/12): layout Detalhe acima + contagem única de episódios (maior entre lista real e metadado; 46 AniList × 200 Simkl vira 200 em cabeçalho/rastreio/lista) + status traduzido (releasing/finished/not_yet_released etc.). Aguardando CI/teste dele; goldens 400/1280/1920 a regenerar/olhar na publicação.
Teste TCL 0.1.13 (Leandro 23/12): TV reiniciou antes mesmo do vídeo aparecer. Simplificação A-C não resolveu; próximo degrau E tela player nativa Android sem Flutter/composição híbrida durante reprodução, diagnóstico QR antes/depois sem pedir repetir teste que reinicia.
Segundo teste TCL 0.1.13 (23/12): mais de 1 min carregando, barra/spinner travando constante, vídeo não abriu. Não pedir repetir; tela nativa + diagnóstico arranque/fonte/decoder.
Mesmo teste: TV não respondia controle, respostas só depois de bom tempo — saturação geral, não só vídeo.
Feito acumulando pra 0.1.14: degrau E implementado — tela player nativa Android TV sem Flutter/composição híbrida (NativePlayerActivity, controles D-pad mínimos, mesmo contrato de estado pro Dart, diagnóstico motor/decoder), celular/PC caminho atual. Aguardando CI compilar Kotlin/Dart e teste TCL do Leandro na build nova; se ainda reiniciar, próximo passo é diagnóstico QR da tela nativa e comparar mesma fonte no SmartTube/Arvio.
Repensar player TV após BO 0.1.13 (Leandro 23/12): saturação antes vídeo/controle lento sugere peso processo Flutter residente/cache imagens além composição; avaliar processo separado player, modo TV enxuto, liberar caches antes abrir, comparar mesma fonte SmartTube/Arvio, log diagnóstico QR celular Sobre já existe 0.1.13.
Regra Leandro 23/12: qualquer link aberto ou recebido pela TV precisa cruzamento via QR pro celular (login, diagnóstico, relatório, páginas externas); auditar todos pontos abertura link TV.
Princípio Leandro 23/12: erro que aparece vira registro pra não cometer de novo — checklist release e testes menos frágeis.

Teste TCL 0.1.14 (23/12): AAC hardware falhou não engajou, RAM 98MB livres/917, QR diagnóstico não copiava (caixa não rola), interno caiu player TV. Corrigido na 0.1.15 acima; não repetir teste que reiniciou.
Diagnóstico QR 0.1.15 Leandro: Media3 ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED repetido 3x, reserva recusada. Próxima leva: escolher fonte por container/codec suportado Media3 antes abrir, pular incompatível sem repetir, mensagem formato não suportado trocar fonte; investigar formato fonte FenixFlix.
Correção urgente 0.2.0 (Leandro 23/12 noite): 0.1.15 ainda abria outro player nada a ver; era NativePlayerActivity separada parecendo player da TV, não intent externo com interno (diagnóstico Interno Automático; externo só playerEngine != internal em filme/série/canal). Activity separada desligada no caminho interno via chooseUseNativeTvPlayer=false + teste regressão; volta Media3 PlatformView dentro tela próprio app com HUD PotePlay, erro fica nossa tela trocar fonte. Publicado como 0.2.0-instavel por decisão do Leandro.
Princípio Leandro 23/12 noite: não capar tudo — gerenciar/redirecionar conforme necessário, adaptativo por RAM livre/capacidade, liberar e restaurar, qualidade/fonte compatível, sem remover função. Aplicado no modo desempenho 0.2.0.
Casa 1GB 0.2.0: player manda na memória, catálogo suspende sem destruir estado, foto RAM antes/durante/depois no diagnóstico; conferir no teste TCL se durante sobe livre e voltar não recarrega/trava.
Redesenho Detalhe 0.2.0: celular+PC mesmo cuidado, TV sem piorar nem travar por blur/TCL; hero capa blur/fade #0B0E0C, pôster centralizado, ações horizontais, rastreio preservado, barra inferior celular. Goldens 400/1280/1920 regenerar/olhar antes publicar.
Padronização visual 0.1.16 lotes A Descoberta/B Biblioteca-Agenda/C TV-Sistema implementada a partir das capturas 1000312302–1000312310; regenerar/olhar goldens 400/1280/1920 antes publicar, TV sem piorar.

Temas 0.2.0: tokens semânticos tema ativo, nada #0B0E0C fixo onde tema manda; regenerar/olhar goldens temas 400/1280/1920 antes publicar.
Referência conceito Minha Lista vidro fosco Leandro 23/12: workspace/user/files/1000312313_18_u862.jpg cabeçalho contador busca Filtros grid3 nav vidro rótulos.
Decisão Leandro 23/12 noite: remaquiagem inteira é 0.2, não 0.1.16. Publicar 0.2.0-instavel, versionCode 2000, changelog-0.2.0.md.
Leandro 24/12 gostou Configuração rápida TV, pulga ordem criação usuário antes configuração rápida; avaliar fluxo primeiro uso.
