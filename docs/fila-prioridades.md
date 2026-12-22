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
