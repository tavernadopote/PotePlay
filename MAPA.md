# PotePlay — mapa do projeto (leia isto em vez do código inteiro)

Documento enxuto para qualquer IA/pessoa pegar o projeto sem reler tudo.
Atualizar a cada mudança estrutural. Última atualização: 24/12/2026,
versão **0.2.3** (+2030, instável) (`app/pubspec.yaml`).
Leva **0.2.0-instavel** (remaquiagem inteira decidida pelo Leandro em
23/12/2026, detalhe em `docs/levas.md` e `docs/changelog-0.2.0.md`):
design system único com tokens/componentes, vidro fosco real com
orçamento de blur e fallback, Detalhe redesenhado, telas padronizadas,
acessibilidade e performance revisadas por validadores independentes,
casa de 1 GB e cérebro central de RAM valendo para todo caminho de
player, e player da TV de volta dentro da tela do próprio app
(Media3 PlatformView + HUD PotePlay; a tela nativa separada foi
rejeitada por parecer outro player e saiu do caminho interno).
Fluidez na TCL provada pelo Leandro em 24/12/2026 (vídeo tocando
sem travar); Cast e captura automática AniList ainda pedem prova
em aparelho. Leva acumulando pós-0.2.0: navegação player TV
(SmartTube), voltar em camadas, foco TV preenchimento forte+borda interna 4px sem anel externo (linha de Configurações acende inteira), setas do player só atalho com HUD escondido e Detalhe
TV capa esquerda/descrição direita/ações+rastreio na mesma linha
com ↓ direto nos episódios, foco inicial no Início e barra horizontal minimizada 48 sem borda lateral/cor fraca — leva publicada como 0.2.1-instavel (detalhe em docs/levas.md). Pós-0.2.1: borda única hero/foco Continuar, foco uma pintura só (moldura interna, sem véu somado, raio configurado; ícone curto círculo intencional), botão expansível ícone→nome como regra (ações Detalhe TV + barra superior) e travessia player TV completa (foco Tocar, 1x círculo, timeline ↑ volta, erro fileira própria) e pareamento seguro app↔app (QR dentro do PotePlay, código/confirmação dos dois lados, 5 min/uso único, logins cifrados; primeira tela importa e pula configuração; sob o QR de recebimento, endereço curto pro computador colar arquivo exportado sem logins, com código/expiração/confirmação/prévia) — leva fechada como 0.2.2-instavel. Pós-0.2.2 fechada como 0.2.3-instavel: Detalhe PC 3 colunas (referência Gemini 24/12, PC ≥1100: esquerda fixa 272 pôster sem rolagem, central rolagem própria título/ações/sinopse/gêneros/elenco/notas/informações/alternativos/recomendados/similares/onde assistir, direita episódios 340–380 rolagem própria com compartilhar/salvar no cabeçalho; backdrop esquerda+central ~96% da janela (dobro dos ~48% iniciais, correção Leandro 24/12, pós-0.2.3 sem publicar) sem véu sobre a arte, degradê natural só na borda final (transparente até 84%); filme esquerda+central, <1100 arranjo anterior, celular/TV intactos); Detalhe TV conceito Gemini (pôster esquerda, título/meta/sinopse acima das ações expansíveis, base alinhada, episódios na primeira dobra, backdrop arte da obra); rastreio sem card fixo, popup central pelo botão de status em todos os aparelhos; barra de navegação por perfil esquerda/direita/topo/inferior, ilha sempre flutuante sobre o conteúdo sem espaço reservado atrás em qualquer posição/visibilidade (lateral só ícone, nome em legenda no hover/foco; horizontal expansível); não-ilha fixada reserva espaço inclusive auto-oculta 3–5s; foco preenchimento 0,14 + borda 2px; Home TV cache de um carrossel no modo desempenho (baixo alcança fileiras); cleartext HTTP só mídia/extensão do usuário, HTTPS forçado em domínios de conta.

## O que é

Catálogo de filmes, séries e anime estilo Stremio/Arvio com o **Simkl no
centro** (catálogo, busca, descoberta com filtros combináveis e
rastreamento). Fontes de vídeo só por extensões que o usuário instala
(protocolo de addon do Stremio); canais ao vivo das listas do usuário;
perfis de família. Flutter, um código para PC/celular/tablet/TV,
adaptativo. Licença GPL-3.0. Repo: `tavernadopote/PotePlay`.

Restrição que manda no projeto: a TV TCL do Leandro tem ~1 GB de RAM,
pouco mais de 2 GB de armazenamento e só instala APK **armeabi-v7a**.
Leveza é requisito, não enfeite: poucos pacotes, pôsteres pequenos,
cache enxuto.

## Onde ficam as decisões (não reinventar)

- `docs/roadmap-tempo.md` — roadmap no tempo (Leandro, 22/12/2026):
  todas as ideias organizadas por tempo — implementado por data,
  agora/em fechamento, próximo, futuro desenhado e estacionado.
  Resumo de leitura rápida; atualizar a cada leva fechada e ideia
  nova registrada. Painel do projeto espelha esta lista.
- `docs/roadmap.md` — documento vivo de desenho: princípios, arquitetura
  de dados, filtros, canais, perfis, extensões, configurações, player,
  fases. Decisão nova entra aqui.
- `docs/passos.md` — passo a passo por fases com o que já foi feito e
  notas de cada versão (0.0.15, 0.0.16, 0.0.18...). Atualizar a cada
  entrega.
- `docs/levas.md` — o que entra em cada build + fila das próximas
  levas (temporadas unificadas de anime, carrosséis Home TMDB,
  recomendações mescladas, enriquecimento de episódios, calendário
  TMDB...). Item que não couber numa leva volta pra fila aqui.
- `docs/mockups-indice.md` — índice das 26 telas validadas pelo Leandro
  (estrutura/proporção contam; pôsteres e nomes fictícios dos mockups,
  não).
- `README.md` — apresentação pública e princípios.
- `docs/avaliacao-vlc-kototoro.md` — veredito 20/12/2026 das
  utilidades VLC/MPV e ideias Kototoro contra o app atual:
  relevante (ir pra tempo, capítulos, normalização com prova de
  custo, lista detalhada), redundante/descartar (ciclar faixa,
  equalizador, grade em %, hero, paleta pela capa) e estacionados
  com gatilho. Nada implementado sem sim do Leandro.
- `docs/servidor-cliente-fino.md` — estudo/desenho 22/12/2026
  (pedido do Leandro, Seanime como modelo e Jellyfin de
  referência): app servidor em segundo plano (AppImage/Android)
  com interface só de painel de configuração e acesso pelo
  navegador/launcher, descoberta mDNS/QR sem IP manual, API
  REST+WebSocket e
  página web leve embutida; TV fraca vira cliente fino
  (página navegável por controle, vídeo em player nativo
  Media3, nunca MSE no navegador); pareamento por QR, token
  por aparelho, segredos só no servidor, só rede local;
  painel com seção Servidor própria (visão geral, clientes/
  aparelhos e revogar, perfis/permissões, reproduções agora,
  relatórios agregados exportáveis, rede/logs/manutenção),
  API admin separada do token de cliente e privacidade por
  desenho (dado na casa, detalhe opt-in, retenção/apagar,
  infantil sem relatório comportamental); cliente fino da TV
  como navegador isolado de serviço único (APK casca origem
  única, sem barra de endereço/abas, ponte nativa estreita,
  login aparelho+perfil sem senha no controle, um procura o
  outro por mDNS com QR/IP de reserva, sync por WebSocket sem
  polling, D-pad-first; config de perfil no cliente, núcleo/
  segredo só no servidor); reprodução estilo Jellyfin
  Android TV (casca nativa mínima Media3/SurfaceView, web
  suspensa tocando, capacidades medidas e escada direct →
  proxy → remux → direct-stream → transcode com teto/motivo;
  direct play decodifica na TV, servidor trabalha nas
  conversões), torrent no PC como exceção. Núcleo atual reaproveita quase tudo (clientes só
  importam `foundation`); Flutter web descartado pro cliente
  fino (pesado pra TCL). Nada implementado ainda — desenho
  e fases registrados, app local continua existindo.
- `docs/player-arvio-stremio-nuvio-media3.md` — estudo 22/12/2026
  do player na TV fraca: Arvio (Media3/SurfaceView), NuvioTV
  (Media3 + libmpv nativo de reserva) e Stremio (libmpv nativo +
  VLC/Media3) contra o PotePlay (libmpv via textura do Flutter:
  `mediacodec-copy` congestiona a TCL, zero-copy crashou). Proposta
  registrada: Media3/ExoPlayer padrão no Android TV via
  PlatformView/SurfaceView, libmpv de reserva, buffer com teto em
  bytes por RAM. Implementado na 0.1.9: Media3 padrão no
  Android TV (PlatformView híbrida + SurfaceView, buffer com
  teto em bytes), libmpv de reserva na mesma fonte/posição e
  opção Automático/Media3/libmpv em Configurações → Player;
  fluidez final é o teste na TCL do Leandro.
- `docs/player-smarttube-combinacao.md` — estudo 22/12/2026 a
  pedido do Leandro: por que o SmartTube roda 1080p liso na TCL
  fraca. Não é um macete, é a combinação (app nativo, um
  ExoPlayer só, SurfaceView direta, formato pelo suporte do
  decoder, buffer padrão folgado de 30 s, hardware primeiro,
  tweaks desligados por padrão, erro degradando sem trocar de
  motor) contra o empilhamento atual do PotePlay (Flutter
  híbrido + tetos duplicados + buffer apertado + reserva
  libmpv `mediacodec-copy`). Traz hipóteses ordenadas e o
  experimento A/B um degrau por vez pra auditoria do player.
- `docs/configuracoes-avancadas-auditoria.md` — auditoria
  23/12/2026 de todas as configurações: critério do que é
  avançado (mecanismo, padrão já certo, errar quebra,
  diagnóstico) e lista classificada por grupo; configuração
  nova se classifica por ele ao nascer.
- Extensão FFmpeg de áudio Media3 (0.2.0):
  artefato Jellyfin GPL-3.0, `EXTENSION_RENDERER_MODE_ON`
  depois do hardware, AC3/EAC3/DTS/TrueHD por software só
  sem decoder no aparelho (modelo Just Player, creditado).
- Casa de 1 GB (0.2.0, Leandro 23/12 noite):
  `memory_house.dart` — tocando vídeo, catálogo suspende
  (TickerMode nas abas, estado/rolagem intactos), caches
  leves soltam, teto de imagens 8/2MiB, banner/pré-carga
  param; sair restaura sem recarregar. Adaptativo
  full/light/none por RAM real; foto antes/durante/depois
  no diagnóstico.
- Vidro fosco (0.2.0, Leandro escolheu vidro real 23/12): `glass.dart` FrostedSurface BackdropFilter sigma 16 + tokens glass/glassStrong/glassBorder/glassFallback; busca/chips translúcidos/painel filtros/histórico/flutuantes/nav/hero Detalhe; fallback opacidade sem blur TV/fraca/desempenho/RAM apertada; 1 blur por superfície, nunca por chip.
- Redesenho Detalhe (0.2.0): hero celular/PC capa expandida blur/fade pro fundo do tema 3/4 (TV fraca/desempenho gradiente de opacidade), top bar transparente voltar/compartilhar/salvar, pôster centralizado 16–20dp sombra, ações horizontais Continuar/Fontes/Trailer/Na minha lista, rastreio/sinopse/episódios preservados, barra inferior celular Início/Explorar/Minha Lista/Perfil, tokens semânticos do tema ativo (AMOLED preto, escuro suave da paleta, claro scrim leve; accent primary/primaryContainer do preset).
- Cérebro central de RAM (0.2.0): `ram_brain.dart` — uma decisão só (buffer/qualidade/cache/imagens/animações/pré-carga/extensões) por RAM real, histerese, degradação suave durante o vídeo e decisões no diagnóstico.
- Modo desempenho adaptativo (0.2.0, Leandro
  23/12/2026): não capar tudo — RAM real medida
  (`DeviceBridge.memoryInfo`/`AppSettings.weakTv/memoryTight`)
  decide apertar/liberar/restaurar; desempenho força só em
  TV fraca (<=1280 MB/lowRam), pôster no tamanho exibido,
  listas só visível, animações off, extensões sob demanda
  uma por vez, fonte incompatível Media3 fora da fila
  automática (manual intacta) e qualidade por RAM livre.
- `docs/design-system.md` — onda 1 da remaquiagem
  (23/12/2026): tokens em `app/lib/settings/design_system.dart`
  (espaço/margem página 16-24/TV 24, raio semântico da
  geometria, tipo completo com fontScale e piso 12, alfa
  nomeado), componentes PageHeader/SearchFilterBar/ChipRow/
  SectionHeader/PoteButton/PotePanel/PoteStateView, vidro
  fingido em campo/chip/botão pequeno e blur real no máximo
  2 por tela (nav/painel/histórico/flutuante), backdrop do
  Detalhe e capa adulta por decode minúsculo sem shader,
  RamPlan consumido (animações/pôster/altura preferida). Onda 2 (23/12/2026, bloqueios validadores): foco preenchido TV overlay onPrimary+fio exato, piso 12 com clamp e PoteTextScaler único (literal segue escala), geometria nos defaults pill/painel/vidro/nav via PoteGeometry no tema, botão/chip 48 linha única, vidro 0,72 fonte única, orçamento de blur executado (máx. 2, prioridade nav/flutuante), SmartLogo decode 64px/cache LRU, RamPlan janela+bytes no nativo com diagnóstico do aplicado, foco inicial Shell TV, error/branco 0,62/borda AMOLED.
- `docs/checklist-release.md` — checklist de release com os
  erros repetidos de CI (teste de versão fixo, golden, lint,
  rótulo/tamanho frágil); conferir antes de publicar.
- `docs/changelog.md` — processo obrigatório de changelog de
  release: toda release ganha `docs/changelog-<versao>.md` em
  Markdown, pt-BR e sem figurinhas, pronto para colar nas Release
  notes (não confiar no texto automático do GitHub).

Regras de ouro: nenhuma configuração decorativa (o que aparece tem de
funcionar de verdade); nenhuma fonte/lista embutida; nenhuma loja
própria (loja só via catálogo de addon instalado); catálogo padrão é
Simkl, catálogos de extensão são opt-in por perfil; player minimalista
aprovado é fixo. Interface é só Material 3, com Geometria em Aparência
(Quadrado/Suave/Arredondado/Bem redondo padrão de fábrica, por perfil,
aplicada no tema + `geoRadius` nos raios fixos; Texto e
layout é seção de Aparência, não categoria; Contas reúne
Conta do app/Simkl/TMDB em seções; Localização reúne sinopse,
títulos filmes/séries × animes, áudio/legendas e país/idioma;
hierarquia de fontes ordenável; Home com cabeçalho lateral
opcional e pins em qualquer posição) — o tema Vidro antigo foi
descartado na 0.0.19; em 23/12/2026 Leandro escolheu vidro
fosco de verdade nas superfícies (celular/PC, fallback TV).

## Código — `app/lib/`

| Arquivo | Linhas | O que faz |
|---|---:|---|
| `main.dart` | ~16000 | App inteiro de telas: `Shell` (sidebar no PC, barra inferior no celular), Home (banner, carrosséis, catálogos de extensão, esportes), Busca, Descobrir (filtros), Minha Lista, Calendário, Detalhe, Extensões/Loja, folha de Fontes, Perfis, Configurações (categorias + subpáginas). |
| `cast.dart` | — | Chromecast sender Android (Default Media Receiver CC1AD845, sem registro/validação/taxa): descoberta MediaRouter com lista própria no Dart (sem AppCompat/FragmentActivity), fila, controles, volume e legenda externa só WebVTT/TTML; avisos honestos pra fonte com header/notWebReady/MKV/legenda recusada. Nativo em `CastBridge.kt` (erro do receiver vira mensagem; sessão que cai resolve o futuro); botão só celular/tablet, PC sem sender oficial. |
| `cast_ui.dart` | — | Transmitir direto do menu do episódio (23/12/2026, aguardando teste celular+TCL): fonte resolve igual ao Assistir automático e cai direto na tela de controle do Cast, sem abrir episódio/carregar local; conferir sender, avisos da fonte, descoberta relida a cada 2 s + checklist do receptor (Cast built-in/Play Services da TV/mesmo Wi-Fi — pré-requisito não presumido), timeout 30 s, controles ao vivo, progresso/assistido pelo receiver, fechar mantém transmitindo. Botão do filme pendente da fileira de ações (layout). |
| `channels.dart` | ~4530 | Canais ao vivo: listas M3U/M3U8 do usuário (URL/arquivo/colar), Xtream Codes, Stalker/MAG, EPG XMLTV (agora/a seguir), grupos, favoritos, numeração editável, prévia ligável (desligada padrão), página TV aberta (ponte). `ChannelStore` persiste. |
| `simkl.dart` | 1181 | Cliente da API Simkl (`api.simkl.com`): busca, detalhe, Home (com cache), calendário semana/mês, biblioteca/histórico, episódios, estado assistido, marcar assistido/lista, Descobrir com filtros e paginação. Modelos `MediaItem`, `EpisodeItem`, `DiscoverFilters`. |
| `anilist.dart` | — | Cliente público AniList sem conta/chave: **base principal de metadado de anime** (decisão Leandro 22/12/2026, `docs/anilist-base-anime.md`) — detalhe por id/idMal com relações/estúdios, tag que o Simkl não serve (Hentai, opt-in adulto), busca de usuário público e listas dele na aba Listas; fonte de pesquisa forçável no Descobrir/busca (chip AniList em Anime/Todos), com gênero/formato/ano/década/nota/país de origem na consulta e semana=trending. Episódios de reserva quando o Simkl devolve vazio: meta da extensão por tipo/id declarado (anime+series × kitsu/mal/anilist/anidb, `metaIdCandidates`), AniList streamingEpisodes/contagem e episódio 1 pra OVA/ONA/especial lançado sem contagem (Muchuu no Tou). Só mídia de assistir: relação mangá/light novel/one-shot (ADAPTATION) é cortada no parse (`type`/`format`) e na mescla/exibição (`isWatchableMedia`), consulta de relações enxuta sem sinopse/banner/tags. Elenco AniList (personagens/dubladores/equipe, `castOf`) completa mídia esparsa sem TMDB. Rastreio sincroniza destinos conectados. ATENÇÃO termos AniList: uso em serviço concorrente de lista/tracker é proibido pra todos os dados — risco registrado, pedir permissão/confirmar enquadramento antes de divulgar como recurso; fallback Simkl total. |
| `anime_pairing.dart` | — | Pareamento anilist↔mal↔simkl: cache local de pares (shared_preferences, teto 2000, negativo 7 dias), `preferAniListMetadata` (metadado AniList vence, identidade intacta, classificação mais restritiva vence) e `seasonChainOf` (cadeia PREQUEL→atual→SEQUEL pros botões de temporada). Interruptor único `aniListAnimeBaseEnabled`. Grade/busca pareiam em lote (`pairAnimeGridItems`, 22/12/2026): duplicado Simkl×AniList do mesmo MAL funde num card, cache completa, base local dá o simklId pelo MAL (`simklIdForMal`, índice `_byMal` — `remember` também casa por MAL em vez de guardar o anime duas vezes) e Simkl com MAL sem AniList entra numa consulta AniList `idMal_in` por página (`anilistIdsByMalIds`), negativo de 7 dias pra quem não tem entrada; falha de rede não grava negativo nem derruba a grade. Prioridade: filme/série catálogo TMDB + rastreio Simkl; anime catálogo AniList sem login; rastreio sincroniza Local + todos os conectados com ponte (chips de destino). |
| `privacy.dart` | — | Privacidade e conteúdo adulto (22/12/2026): `PrivacyGuard` central dos registros automáticos — modo privado de sessão (nunca persiste, trocar de perfil desliga) bloqueia histórico de pesquisa, progresso/continuar, marcação automática, relevância e base local; "nunca registrar conteúdo adulto automaticamente" (ligado de fábrica) faz o mesmo só pro adulto; marcação manual continua valendo. Pasta Configurações → Privacidade e conteúdo adulto (mostrar adulto = `hideAdult` do perfil, borrar capas nos cards/banner, apagar histórico). Perfil infantil não configura pasta global/adulto: classificação `kidAllowed` obrigatória e sem padrão em `_SettingsCategory` (pasta nova não nasce aberta por esquecimento; na dúvida, `false`) — trancadas Perfis, Contas, Privacidade, Torrent/P2P, Extensões, Canais, Armazenamento e Sobre (atualização/instalação do aparelho), resumo da pasta trancada escondido; só aparência/tela inicial/player/localização abertas. Termo na tela: "conteúdo adulto", não NSFW. |
| `credits.dart` | — | Créditos (Leandro, 22/12/2026): tudo que o app puxa/pega/se inspira leva crédito — fontes Simkl/TMDB (com aviso de não-endosso)/AniList/Trakt/MyAnimeList/Fribb-anime-lists (ODbL) e inspirações Stremio/Arvio/Nuvio/Kototoro/Seanime/Jellyfin/MALSync. Lista única em `creditGroups`, exibida em Configurações → Sobre → Créditos (nome com link abre a página) e espelhada no README; fonte nova entra aqui e nos dois lugares. |
| `tracking.dart` | — | Chips de destino da caixa de rastreio (não são abas exclusivas, Leandro 22/12/2026): "Salva em:" Local sempre + Simkl/Trakt/AniList conectados, AniList nunca filme/série; ✓ = também salva ali além do Local, sem ponte de ID fica sem ✓ com motivo embaixo. Toda edição (status, episódios, nota, remover, player, menu rápido) grava no Local e sincroniza com todos os destinos conectados com ponte; falha num não derruba os outros e a tela avisa. `syncTrackingDestinations` em `main.dart`. |
| `trakt_auth.dart` | — | Login Trakt por código de aparelho (trakt.tv/activate, serve TV) com Client ID+Secret próprios enquanto o oficial não registra; token por perfil com refresh, nada exporta. Rastreio em `trakt.dart` (watchlist/histórico/nota; sem Em pausa/Abandonado). |
| `anilist_auth.dart` | — | Login AniList pela página web de aprovação (OAuth implícito; token por perfil, ~1 ano sem refresh, nunca exporta); Client ID oficial 61160 embutido (registrado 22/12/2026, redirect PIN; identificador público, segredo nunca no app; campo de ID próprio some da tela), `extractAniListToken` aceita token puro ou URL PIN colada. Rastreio em `anilist.dart` (`entryOf`/`saveEntry`/`deleteEntry`). |
| `mal_rating.dart` | — | Faixa fina de anime pelo MyAnimeList via idMal (AniList só diz adulto/não): G→Livre, PG→10, PG-13→14, R 17+→18, R+/Rx→18, sempre pra cima. API oficial v2 lê público só com Client ID do app (sem login); oficial pendente de registro do Leandro, campo pra ID próprio em Contas → MyAnimeList, segredo nunca no app. Detalhe completa e guarda na base local; fusão mantém a classificação mais restritiva. Trava adulta: isAdult/tag adulta/Hentai da AniList viram Rx e o corte do perfil vale em grade, carrossel, relacionados do Detalhe, listas AniList e abertura direta no infantil. |
| `anilist_phone_login.dart` | — | Entrar com AniList na TV pelo celular: AniList não tem device flow, então QR abre página local temporária (token 128 bits, 10 min, mesma rede), celular aprova na página oficial, copia o token da página PIN e envia de volta; TV valida no Viewer e conecta, erro volta pro celular sem fechar a espera. Link de aprovação com `noreferrer` (não vaza endereço local). PC também tem o botão; celular abre a aprovação direto. |
| `extensions.dart` | — | Protocolo Stremio: manifesto, catálogos, busca de fontes em streaming (sequencial por hierarquia padrão, simultânea opcional), repositórios instaláveis, loja via catálogo tipo addon. `AddonStore` persiste instaladas/hierarquia. `StreamSource` guarda todos os campos da fonte (filename/videoSize/notWebReady/bingeGroup/trackers/legendas/logo da extensão); qualidade (4K…CAM/sem info) e dublado/legendado são detectados do texto completo, e `filterAndSortSources` aplica filtro+prioridade e esconde P2P quando Torrent está desligado. Recurso `subtitles` manda `videoHash`/`videoSize`/`filename` reais da fonte atual; URL de legenda só HTTP/HTTPS sem credencial. `infoHash` válido (hex/base32 v1) vira fonte P2P manual, nunca automática. |
| `media3_player.dart` | — | Ponte Dart do Media3/ExoPlayer Android: escolha do motor interno, estado/faixas do ExoPlayer nativo; na TV PlatformView híbrida com SurfaceView dentro da tela do próprio app (tela nativa separada rejeitada em 23/12/2026 por parecer outro player). Simplificação modelo SmartTube 23/12/2026 (aguardando teste na TCL, não provado): na TV Media3 é caminho único, erro NÃO cai pra reserva libmpv/`mediacodec-copy` (degrada fonte/qualidade na mesma posição, motivo no diagnóstico); buffer folgado janela até 30 s (piso 15 s), arranque 2,5 s, retomada 5 s, teto RAM/18 entre 24–64 MiB, sem back buffer; um limitador só (resolução na fonte; TrackSelector sem teto bitrate/fps, tamanho 1080p TV/720p Leve); áudio hardware primeiro com exceção AAC/MP3 software primeiro (hardware AAC falhou na TCL); ajustes finos nomeados pra subcategoria Avançado (`TvPlayerAdvancedTweaks`, desligados por padrão, sem UI ainda); ticker 1/s estado leve, diagnóstico motor/decoder que engajou/política de áudio/teto de buffer/RAM/descartados; libmpv preguiçoso (não nasce no Media3), vd-lavc-dr=no, osc=no. |
| `player.dart` | — | Player interno (Media3 caminho único na TV Android sem reserva libmpv, libmpv fora dela e de reserva fora da TV; media_kit) na interface minimalista aprovada: controles pequenos, pular abertura/encerramento (capítulos), progresso salvo (`PlaybackProgress`), erro vira tela amigável com tentar de novo/trocar de fonte. Fontes/Áudio/Legendas são painel compacto subindo do canto da barra (extensão do fundo dela, sem folha modal); Fontes troca sem sair do vídeo (mesma posição, painel `SourcesPanel` de `main.dart` via `sourcesPanelBuilder`, com cache por título/episódio + botão Recarregar — reabrir reutiliza o já buscado). Botão de áudio sempre visível (atraso de áudio mora no painel); faixas com idioma por extenso/codec/canais (pseudo auto/no fora), atraso de áudio/legenda e estilo de legenda rápidos ao vivo. |
| `torrent.dart` | — | Resolve fonte P2P manual para HTTP: debrid com chave do usuário (Real-Debrid/AllDebrid/TorBox/Premiumize), servidor de streaming configurado na rede, ou motor local sequencial em aparelho forte com Range loopback+token e pasta temporária apagada ao sair. Sem conteúdo/extensão/chave embutidos; TV não roda motor local. |
| `settings.dart` | — | `AppSettings` (shared_preferences, prefixo por perfil): paletas Material, fonte/tamanho, layout manual, qualidade/decodificador/cache do player, legendas, idiomas, pular abertura, qualidades de fonte ligadas (cada uma liga/desliga; padrão tudo ligado, sem teto imposto) + prioridade (melhor qualidade × melhor sinal), texto do diagnóstico copiável. Configurações avançadas (23/12/2026): interruptor geral por perfil desligado de fábrica, subcategoria Avançado por grupo só aparece com ele ligado (busca idem), perfil infantil nunca vê nem vale; ajustes TV `tvAllowLibmpvFallback`/`tvForceHardwareAudio` só valem com o interruptor ligado e não exportam. Pasta Torrent/P2P por perfil, suporte ligado de fábrica sob demanda (25/12/2026): fora da TV padrão local, em TV padrão debrid sem chave (fonte aparece, clique pede completar); nenhum motor residente, só nasce no clique manual e morre ao fechar/trocar fonte; automático nunca escolhe P2P, perfil infantil sem P2P, local bloqueado em TV e primeira escolha local confirma aviso de privacidade; modo desligado disponível pra quem não quer, padrão ligado neste aparelho/debrid em TV; chave/servidor/consentimento nunca exportam. |
| `auth.dart` | 317 | Login Simkl AUTH V2: authorization code + PKCE S256, escopo `media:read media:write`; redirects `poteplay://auth` (celular) e `http://127.0.0.1:8765/callback` (PC). Tokens por perfil. |
| `profiles.dart` | 201 | Perfis de família locais: emoji, Adulto/Infantil com teto de idade, PIN opcional, tema e Simkl próprios por perfil. `ProfileStore`. |
| `smart_logo.dart` | ~213 | Logo com placa de contraste automático (amostra transparência+luminância; claro→placa escura, escuro→clara, opaco sem placa). Canal/fonte/extensão. |
| `floating.dart` | ~146 | Janelas flutuantes no lugar de bottom sheet: centralizada (Fontes) e menu ancorado no clique/toque/foco. |
| `app_version.dart` | 12 | Constante única da versão (`appVersion`), título da janela e User-Agent. Subir versão = aqui + `pubspec.yaml` + título em `linux/runner/my_application.cc`. |
| `languages.dart` | — | Lista de idiomas dos seletores primário/secundário. |
| `external_player.dart` | — | Player externo opcional (MPV/VLC do sistema, player do aparelho via intent Android): detecção, args com URL/headers/posição. Interno é o padrão; externo abre em janela própria. |
| `local_base.dart` | — | Base local de texto (até 12 mil títulos compactos em pedaços prioritários no cache; capas otimizadas w342 no mesmo cache limitado): tudo que o app viu + pré-carga TMDB 10 págs/tipo 1×/24 h; busca/Descobrir respondem dela sem cota/rede. |
| `skip_segments.dart` | — | Pular abertura/recap/encerramento por base: AniSkip (anime, MAL) + IntroDB (IMDb), botão no player; capítulo do arquivo vence a base; falha = sem botão. |
| `config_transfer.dart` | — | Exportar/importar configuração JSON sem segredos (allowlist: PIN/token Simkl/chave TMDB/senha nunca viajam; URL com segredo cortada + marcada). |
| `local_media.dart` | — | Arquivos locais de uma pasta + download offline (só Android não-TV; progresso/cancelar/retomar Range, headers da fonte, índice JSON). |
| `episode_alerts.dart` | — | Alerta local de episódio novo a partir do calendário pessoal (banner na Home, sem notificação do sistema, não repete). |
| `error_report.dart` | — | Relatório de erro opt-in pro GitHub sem token embutido: consentimento desligado por padrão (`errorReportsEnabled`, fora da exportação), prévia exata, issue pré-preenchida no navegador, QR na TV pra página local no celular com relatório completo + copiar/Abrir no GitHub (token, mesma rede, fecha com o diálogo; sem rede, QR enxuto ≤213 bytes de reserva) ou copiar; sanitiza URL/e-mail/token/hash e resume a fonte (extensão/qualidade/servidor). Botão no Sobre e na tela de erro do player. Servidor local generalizado (`LocalPhonePageServer`: token 128 bits, só GET, expira/fecha com o diálogo) também serve o **diagnóstico copiável pelo celular** (Sobre → Diagnóstico → "Copiar pelo celular (QR)", 23/12/2026 aguardando teste TCL+celular): prévia exata sanitizada, página só de copiar, sem envio e sem dado pessoal novo. |
| `qr_text.dart` | — | QR próprio (byte mode, EC M, sem dependência) pra mostrar URL/config e ler com o celular; texto grande demais cai pra texto selecionável. |
| `media_merge.dart` | — | Página da mídia unificada (Leandro, 22/12/2026): Detalhe mescla as versões do título por fonte — prioridade é do tipo, não da abertura (anime AniList, filme/série TMDB, Simkl rastreio/reserva, Trakt completa inclusive anime, extensão por último; sem login primeiro — AniList público/extensão/Simkl público — e com login/chave entra o que só existe logado), melhor serviço completa cada dado (sinopse localizada TMDB vence inglês da origem, TMDB achado pelo IMDb quando falta o id, elenco TMDB+extensão, episódios em união extensão/AniList/TMDB/Simkl completando campo que falta e contagem conhecida de anime fechando a lista até o total (`completeEpisodesFromCount`, Mesu wo Karu Mura "2 episódios" com lista vazia; não lançado não ganha episódio), relacionados sem duplicar, classificação mais restritiva vence). Ordem de seções padronizada (`detailSectionOrder`, igual filme/série/anime) e chips **Disponível em:** (`availableSourcesOf`) unificados com o rastreio mostrando as fontes pareadas; TMDB (capa/gêneros/alternativos/nota dos extras), Trakt (`detailOf`) e meta da extensão também absorvem na mescla; título sem ponte de ID procura a fonte pelo título exato + ano (`sameTitleCandidate`, nunca parecido): AniList sem login, Trakt leitura pública, TMDB com a chave do usuário, Simkl logado. Selo de fontes do card em efeito carta de baralho (`cardSourcesOf`/`cardSourceOpacity` + `SourcePill`): um ícone por serviço pareado (conhecido ou provado pelos IDs), prioridade do tipo na frente cheia (anime AniList, filme/série TMDB) e os demais ao lado, atrás, menores e esvanecendo; Trakt (Tr) e MAL (M) ganharam ícone próprio. |
| `trakt.dart` | — | Leitura pública Trakt: busca de listas pelo nome, populares/em alta, itens e catálogo filme/série (chip Trakt em Filmes/Séries/Todos; Mesclado sem TMDB usa Trakt configurado) com gênero/ano/década/nota/faixa/país/emissora como filtro da API e paginação por cabeçalho. Sem login/VIP, mas exige Client ID de app registrado; oficial pendente (conta Trakt + GitHub verificado do Leandro + produção somente-leitura), campo em Contas → Trakt pra Client ID próprio. Client Secret nunca no app. |
| `tmdb.dart` | — | Extras que o Simkl não tem: sinopse/título pt-BR, elenco/filmografia, onde assistir BR, busca ampliada (pessoa/empresa/coleção/palavra-chave/emissora), com a chave TMDB do usuário (opcional) e toggles por recurso. |

Fora de `lib/`: `app/android/` e `app/linux/` (plataformas Flutter),
`app/test/` (`widget_test.dart`, `channels_extensions_test.dart`, `source_quality_test.dart`, `languages_test.dart`, `player_tracks_test.dart`),
`app/tool/` (build/smoke, abaixo), `.github/workflows/build.yml`
(APK via GitHub Actions — o Leandro sobe o workflow ele mesmo; a
integração não empurra workflows).

Dependências (`app/pubspec.yaml`): `http`, `shared_preferences`,
`crypto`, `media_kit` + `media_kit_video` + `media_kit_libs_video`,
`material_ui`, `cupertino_icons`. Só isso — manter enxuto.

## Como as partes se conectam (fluxo)

1. **Perfis primeiro**: `ProfileStore` define o perfil ativo; tema,
   configurações, tokens Simkl e catálogos da Home são por perfil
   (prefixo nas chaves do shared_preferences). Extensões, listas de
   canais e fontes são globais.
2. **Simkl**: `auth.dart` loga (AUTH V2 exige login até para busca;
   só resumo por ID/episódios/em alta são anônimos) → `simkl.dart`
   alimenta Home, Busca, Descobrir, Detalhe, Minha Lista, Calendário.
   `client_id` público embutido e fixo, sem UI de troca
   (0.0.32, decisão do Leandro pelo risco de mau uso;
   override salvo antigo é limpo na abertura).
   `tmdb.dart` só complementa sinopse/elenco se houver chave do usuário.
3. **Detalhe → assistir**: botões **Assistir** (automático: primeira
   fonte HTTP depois do filtro de qualidade + prioridade do perfil;
   se o filtro esconder todas, usa a melhor disponível avisando) e
   **Fontes** (folha com filtro por extensão, aviso de quantas o
   filtro de qualidade escondeu + "mostrar mesmo assim", e a
   informação completa de cada fonte, sem cortar linha; busca
   cacheada por título/episódio, Recarregar busca de novo; no
   compacto/celular Fontes é tela própria, no largo é folha, e
   dentro do player é o painel lateral). Detalhe SEM
   outdoor/banner (decisão do Leandro, 15/12/2026, 0.0.27):
   layout limpo sobre o fundo do tema, pôster à esquerda,
   título/meta e logo abaixo emissoras/estúdios/diretor e
   gêneros (limite de 6 chips + expandir) aproveitando o
   espaço ao lado do pôster. Outdoor só foi descartado porque a implementação não ficou certa (correção do Leandro, 18/12/2026) — não é rejeição ao conceito; não reintroduzir sem ele pedir e sem fazer certo.
   Minha lista (rastreio Simkl completo: estados + caixa de
   episódios) mora compacta nesse mesmo espaço, abaixo dos
   gêneros (0.0.32, largura máx. 640), não mais em faixa
   inteira embaixo.
   Modo PC (0.0.28): episódios em lista na coluna direita
   ao lado da sinopse/elenco. Proporção cheia (0.0.30):
   sem teto de largura nem vazio lateral, margem 24,
   coluna proporcional (28%, 400–540px), pôster
   152/184/208 por largura; prints golden do Detalhe em
   1920/1280/400 em `app/test/goldens/` (verificação
   visual obrigatória, skill professional_app_ui).
   Cabeçalho com chips
   arredondados de temporada (sempre pelo menos Temporada 1,
   até 2 linhas recolhido, Mostrar mais/menos, selecionar
   recolhe, busca só com >12 temporadas) e lista rolável da
   temporada. Compacto/TV: carrossel embaixo como antes.
   LayoutMode.tv existe (0.0.33): sidebar, foco visível,
   carrossel de episódios, segurar OK abre menu de assistido;
   coluna direita é só PC/automático desktop >= 900px.
   `extensions.dart` pergunta às extensões instaladas pelo ID da mídia
   (tradução de número de episódio anime corrido × temporada inclusa)
   e devolve `StreamSource`s em streaming.
4. **Player**: `player.dart` toca a fonte/canal com libmpv; salva
   progresso local, marca assistido no Simkl ao terminar, pula
   abertura/encerramento pelos capítulos. Headers/User-Agent da fonte
   e do canal são respeitados (live).
5. **Canais**: `channels.dart` lê as listas do usuário, monta grade
   com EPG; tocar abre o mesmo player. Prévia desligada por padrão
   (leveza na TV). TV aberta é ponte para o app do sistema.
6. **Configurações**: categorias com subpáginas em `main.dart`,
   valores em `settings.dart`; playlists de canais moram em
   Configurações → Canais, carrosséis em → Tela inicial, Extensões =
   gerenciar + Loja.

## Modelos de página (nomear pra mudar num lugar só)

Pedido do Leandro (19/12/2026): página repetida vira modelo
nomeado no código e aqui — modificação no modelo vale pra
todos os usos, sem caçar tela por tela.

- **PaginaDeConteudo** (`main.dart`, comentários `MODELO:`):
  Minha Lista, ator/atriz/diretor, streaming, emissora/rede,
  estúdio, coleção, palavra-chave, listas Simkl/AniList/
  Trakt e grade de carrossel. Topo é o padrão do Descobrir
  (Leandro, 29/12/2026 — era o padrão, fracionou, igualado
  de novo): identidade (ícone/foto + nome + subtítulo) no
  largo à esquerda, topo alinhado com o topo da busca
  (mockup Prime do Leandro, 29/12/2026 — sem terceira
  linha e sem AppBar duplicando o nome; voltar ao lado da
  identidade nas páginas empurradas), no estreito acima da
  busca; à direita, busca larga +
  Todos/Filmes/Séries/Anime + **Mais filtros** (badge =
  filtros ativos, rascunho/Limpar/Aplicar; gaveta alinhada
  à grade, bottom sheet no celular) e camada 3 só com
  pílulas removíveis + Limpar tudo quando há filtro —
  sem linha fixa de dropdowns. Modo global/provider/person
  (`PoteCatalogMode`): painel global 3 colunas semânticas,
  provider/person 2 sem Fonte/Escopo.
  Gênero soma com E, opções dos gêneros presentes na grade.
  O visual do topo é a peça única do mural
  `PoteCatalogTopBar` (UI kit, 29/12/2026; identidade/
  voltar/busca/tipos/Mais filtros/rápidos/resumo/contagem
  e slot `actions` no
  espaço livre antes da contagem — favorito/atualizar),
  usada também pelo Descobrir e pela grade de serviços:
  mudar a peça muda todas juntas. Peças: `TitleListFilters`
  (+`activeCount`/`toggleGenre`/`cleared`),
  `titleGenreOptions`, `poteListDropdown` (compartilhado
  com o Descobrir), `TitleListFiltersBar` (só estado/
  painel/rápidos sobre a peça), `_TitleListFiltersPanel`,
  `ContentPageHeader`. Grade de mídia nova entra neste
  modelo, nunca layout próprio.
- **FormularioDePerfil** (`main.dart`, comentário `MODELO:`):
  criar usuário e editar perfil são a MESMA tela flutuante
  (`ProfileEditPage`), sem linha de título; botão
  Criar usuário/Salvar. Ícones em círculos (borda verde no
  selecionado, sem setinha), rostinhos masculino/feminino
  atrás de dois botões-base (idade × cor de pele, só rosto),
  conectar Simkl grande acima do nome puxando nome e
  maioridade, idades do infantil numa linha.

## Build, teste e entrega

```bash
cd app
flutter analyze
flutter test
flutter build linux --release
tool/make-appimage.sh        # gera PotePlay-x86_64.AppImage (~101 MB)
tool/smoke-test.sh           # OBRIGATÓRIO antes de entregar
```

- **Smoke test é regra**: nenhuma versão sai sem `tool/smoke-test.sh`
  passar (extrai o AppImage, confere a string da versão dentro do
  libapp.so — a 0.0.18 saiu com build antiga embutida por cache,
  então build de entrega começa com `flutter clean` —, `ldd` sem
  "not found" em poteplay/libmpv/libavcodec, sobe no Xvfb por 10s,
  sonda HLS público). Se falhar, voltar e ajustar. AppImage de
  entrega vai nomeado com a versão: `PotePlay-0.0.xxx-x86_64.AppImage`
  (nome igual confundia os downloads do Leandro).
- AppImage embute libmpv + ffmpeg/codecs **completos** e prefere o
  embutido. Enxugar para ~40 MB já quebrou codecs no PC do Leandro —
  não repetir. Não usar `vo: gpu` no player (quebra o embutimento do
  media_kit e abre janela separada; há teste de regressão).
- **Versionamento**: beta `0.0.xxx`, sobe o xxx a cada entrega;
  1.0 só com tudo pronto, incluindo APK. Atualizar `app/pubspec.yaml`
  e as notas em `docs/passos.md`.
- **APK** (celular e TV armeabi-v7a) ainda não compila na VM: o
  sandbox bloqueia o socket do daemon do Gradle. Caminho: workflow
  do GitHub Actions pronto em `.github/workflows/build.yml` (Leandro
  sobe) ou outra máquina. Foco atual é só o AppImage; ele testa
  redimensionando a janela para ver o layout de celular.
- **Commits**: Leandro deu aprovação permanente — toda modificação
  vira commit no repo, sem perguntar.

## Estado e próximos passos

Fases 1–3 do `docs/passos.md` feitas (interface, extensões/player,
canais). Falta a fase 4: APK celular/TV v7a e teste na TCL, login por
código na TV, keystore/releases, abrir o repo. Pendente do teste dele
na 0.0.20: FPS do player interno (auditoria vs mpv puro + diagnóstico), live da Pluto, idiomas
primário/secundário, título da janela com versão. **Próxima versão (observação
do Leandro, 15/12/2026): o vídeo na janela separada rodou perfeito, o
embutido trava — foco é só isso** (fluidez não foi mexida na
0.0.23/0.0.24 de propósito). Conta do app/nuvem (Firebase candidato) é desenho no
roadmap, ainda não implementada — perfis hoje são locais.

0.0.35 (16/12/2026): clicar num ator abre a filmografia
(`PersonPage`, TMDB combined_credits; título resolve no Simkl via
`/search/id?tmdb=`). Banner da Home com degradê suave em 4 pontos +
sombra no texto (sem faixa preta no largo) e hover do `PosterCard`
recortado no próprio card. Busca com modos TMDB
(Títulos/Pessoas/Estúdios/Coleções/Palavras-chave) e cliques do
Detalhe (emissora/estúdio/diretor/criador/coleção/palavra-chave)
abrindo a lista certa (`TmdbRefPage`); gênero abre o Descobrir
filtrado. Sem chave TMDB: busca normal Simkl. Com chave: tudo do
TMDB ativado por padrão, com toggles em Contas → TMDB
(sinopse/títulos em português/elenco/extras/busca ampliada,
`TmdbFeatures`) e texto das vantagens. Logo oficial aplicada
(ícone/sidebar/Sobre/README).

0.0.36 (16/12/2026): Busca e Descobrir viraram uma aba só
(Descobrir, ícone explore; lupa só no campo). Campo de busca no
topo + fileira única de chips Todos/Filmes/Séries/Anime e, com
chave TMDB + busca ampliada, Pessoas/Estúdios/Coleções/
Palavras-chave ao lado. Sem texto: grade do Descobrir com
filtros; com texto: busca de títulos com os filtros aplicados
localmente nos resultados. `SearchPage` removida; Ctrl+K/`/` e
ícone da Home focam o campo. Conexão Simkl reforçada contra 429:
fila serializada (nunca 2 chamadas juntas), espaçamento mínimo
350 ms, coalescing de GETs iguais, Retry-After respeitado com
backoff (máx. 2 tentativas), cooldown global após 429, mensagem
amigável, cache RAM+disco (fresco 5 min; vencido até 6 h servido
com aviso quando o Simkl pede pausa). Cache em disco
(`lib/disk_cache.dart`): JSON por entrada + índice, LRU, limite =
menor entre teto e % do espaço livre, reserva de 200 MB nunca
ocupada; padrão 5%/50 MB, configurável em Configurações →
Armazenamento (global do aparelho). Minha lista no Detalhe vira
split button: esquerda estado atual, direita seta abre escolha
única incluindo "Não adicionado" (remove da lista/histórico via
`/sync/history/remove`, com confirmação); episódios+Salvar ao
lado na mesma linha. Correção EGL Linux: override do
`media_kit_video` pro commit do PR #1466 (freeKC/fix-linux-egl)
— sem ela, Flutter 3.38+ caía pra S/W rendering e o vídeo
embutido engasgava; remover o override quando sair release.

Regra de fluxo (Leandro, 15/12/2026): se ele não disser que a leva acabou,
perguntar "foi tudo pra fechar a próxima versão?" antes de gerar build.

- Logo oficial (2026-12-16, feita pelo Leandro no Gemini): pote verde + play dourado em `assets/` (icon/logo/logo-mark, fundo branco removido por flood-fill); ícone Android/AppImage, sidebar e Sobre usam; README com logo.

0.0.37 (16/12/2026): cota diária do Simkl (500/dia free)
com mensagem humana, cooldown só pra chamada autenticada,
token só onde exigido e cache agressivo (histórico 5 min,
detalhe 24 h, episódios 6 h). Detalhe TV: episódios abaixo
da descrição/acima do elenco, foco episódio→episódio, OK
rápido = assistir automático (interruptor novo, ligado por
padrão) ou Fontes, segurar OK/opções = menu do episódio.
Navegação sem barra superior solta na Home: Calendário é
destino (índice 3, entre Minha Lista e Canais, lazy),
atualizar = re-clicar no Início/Calendário; modo TV escolhe
coluna à esquerda × cabeçalho no topo em Aparência →
Navegação na TV (`NavPlacement`, por perfil; PC coluna,
celular barra inferior).

0.0.38 (16/12/2026): requisições mínimas (biblioteca local
sincronizada por `/sync/activities` + delta, contador de cota
no Sobre), base local de texto pré-carregada
(`lib/local_base.dart`) e busca híbrida (TMDB no comum de
filme/série, Simkl no exclusivo e em todo anime, filtros só
os comuns). Fila local de alterações pendentes
(`PendingSyncChange` em `simkl.dart`, persistida por conta):
edição com o Simkl fora vale local na hora e sobe sozinha
antes da próxima sincronização; Contas → Simkl lista o que
falta e tem "Forçar sincronização" (`forceSync`).

0.0.39 (16/12/2026): EGL confirmado no PC do Leandro (player
não trava). Bug dos players empilhados corrigido em camadas
(`_play` sem reentrada, `PlayerGate` um player por vez,
Fontes/menu sem empilhar). Clique em episódio/Assistir abre na
hora a tela de carregamento (`PlayLoadingPage`, logo pulsando,
Cancelar sem foco inicial); player substitui a tela na pilha,
cancelar descarta o resultado sem gerar outra chamada.
Navegação TV: coluna ↔ cabeçalho aplica na hora (Shell/Detalhe
escutam `appSettings`), cabeçalho (`TvTopNavBar`) persiste na
página do título. Descobrir: filtros encolhem pra barrinha
(busca + resumo + Filtros) ao rolar/navegar nos resultados,
voltar uma vez reabre focando o primeiro chip, voltar de novo
vai pra navegação (`PopScope` só na aba ativa do modo TV);
setas ↑/↓ saem do campo de busca. Detalhe TV 16:9: ações +
sinopse na coluna central (foco inicial no Assistir), painel
lateral notas/comunidade/informações como uma parada só de
foco (≥1100px, sem repetir embaixo), seções só de informação
com parada própria (`DetailSectionFocus`), stepper de
episódios em pílula única (←/→ ajusta local, OK salva, sem
campo de texto). Player: dois cliques do mouse = tela cheia
(botão/F também; canal `poteplay/window` no runner Linux GTK,
imersivo no Android, sai ao fechar), toque duplo nos lados
±10s e centro pausa, atalhos de teclado (espaço/K, J/L, setas
só fora do modo TV, M/N/E/S/A/C, Esc, teclas de mídia), botão
Próximo episódio + painel Episódios como o de Fontes —
escolher devolve o episódio (`openPlayer` retorna
`EpisodeItem?`) e o Detalhe toca pelo `_play`; folha de Fontes
devolve a fonte escolhida e o Detalhe abre o player.
Testes: `play_loading`, `player_gate`, `tv_navigation`,
`player_shortcuts` + goldens detalhe-tv/descobrir-encolhido.

0.0.40 (16/12/2026): Descobrir com barra fixa de uma linha
(busca + resumo/contagem + aviso discreto + Filtros com badge),
sem título próprio; filtros em painel flutuante sobre os
resultados (Tipo/Refinar/Formato), abre/fecha só pelo botão,
voltar ou tocar fora — nada automático ao rolar/navegar,
conteúdo nunca é empurrado; abrir restaura o foco no chip
selecionado, fechar devolve ao botão (referências Netflix/
Stremio/YouTube TV/Plex/guias 10-foot). Detalhe TV: Minha
lista (split button + stepper) na mesma linha de
Assistir/Fontes/Trailer, só botões sem caixa grande, botões
com 48 de altura; stepper é dois botões de verdade (− e +
focáveis separadamente, contagem no meio sem parada, OK
aplica na hora via fila local). Episódios perto do topo
(~2 cliques), emissoras/gêneros abaixo dos episódios,
carrossel para nas pontas sem vazar foco pro elenco. Abaixo
do elenco: relacionados/recomendados/similares (+ trailers/
extras TMDB) na coluna da esquerda e a caixa de
notas/comunidade/informações na coluna da direita (≥1100px,
uma parada de foco; estreito empilha informação primeiro).
Painel lateral do topo da 0.0.39 não existe mais.

0.0.41 (16/12/2026): Descobrir com botão Filtros logo ao lado
da busca (base local/resumo depois dele) e foco preso no
painel de filtros (`FocusScope` próprio + `_onPanelKey`):
setas/Tab andam só dentro do painel, Esc/voltar fecha e
volta pro botão, descer além da última fileira fecha o
painel e cai no primeiro resultado. Detalhe: relacionados/
recomendados/similares tinham sumido porque o cache em disco
do detalhe (`toCacheJson`) não guardava essas listas e a
segunda visita servia o cache fresco de 72 h sem elas —
cache do Detalhe agora é `full: true` (chave `detail-v2`,
entradas antigas ignoradas; base local continua enxuta) e
carregando/falha do detalhe completo viram aviso com
"Tentar de novo" em vez de seção sumida. Abaixo do elenco
no TV: relacionados primeiro à esquerda, notas/informações
e extras do TMDB na coluna da direita; empilhado na mesma
ordem.

0.0.42 (16/12/2026): Descobrir com filtros em rascunho +
**Aplicar filtros** (rodapé fixo do painel; fechar descarta;
uma consulta por confirmação) — causa do "Japão mostrando
tudo" era a base local ignorando país/formato na queda por
cota, agora `LocalBase.browse` filtra tudo e TMDB alimenta
país via `origin_country`; auditoria híbrida: gêneros
completos, mais países, emissora (só slug documentado),
década, Nota 5+, busca filtra país/formato. Calendário
pessoal (só assistindo/quero/em pausa; anime/série/filme;
semana/mês via CDN cruzado com biblioteca local, 0 cota;
colunas roláveis; capas `LocalPoster` do disco). Canais em
3 colunas categorias|canais|grade, sem reprodução na lista
— prévia removida (segundo libmpv vivo era suspeito do
crash Pluto) e player live blindado (cache enxuto, teto
HLS, hwdec seguro, sem seek, textura coalescida/par,
reconexão até 3×, erro amigável; nunca fecha o app).

0.0.43 (16/12/2026): Semana/Mês metades fixas; canais TV/PC
1/4+1/4+EPG 1/2 com linha do tempo e linha do agora, mobile
estilo YouTube (categoria → player no topo + EPG rolável
embaixo); Descobrir padrão Todos, paginação corrigida,
TMDB alimentando o Descobrir com filtros híbridos (base
local só sem rede/cota) e seletor visível Simkl/TMDB com
indicador de acesso sem gastar chamadas; Detalhe TV painel
de notas/informações/onde assistir sem parada de foco,
títulos alternativos abaixo clicáveis pra buscar; trailer
sem linha própria — botão abre popup estilo Fontes com
carrossel e toca dentro do app (stream YouTube resolvido em
`lib/trailers.dart`, vídeo até 720p + áudio via `audio-file`
do libmpv, PlayerPage `ephemeral`).

0.0.44 (16/12/2026): paginação do Descobrir/busca sem apagar
o carregado (gatilho único por tamanho, falha mantém a grade)
e base local offline reforçada (texto em pedaços prioritários
de 400, teto 12 mil, capas w342 no limite do cache).
`CarouselEndStop` em todos os carrosséis (Home, relacionados/
recomendados/similares, elenco, episódios, temporadas,
esportes, trailers): segurar ←/→ na ponta não vaza o foco.
Busca exibe no idioma configurado (`localizedTitle` +
`localizedTitleLanguage` no `MediaItem`, `displayTitleOf`,
enriquecimento leve/cacheado do TMDB pros resultados Simkl/
base local; alternativo continua pesquisável). Canais TV/PC:
categorias 1/4, linha = botão do canal 1/4 + EPG dele no
restante (régua compartilhada), sem coluna de grade; Esportes
agregador automático (`channelLooksSports`) além de Todos/
Favoritos, também no celular.

0.0.45 (17/12/2026): live Pluto (UA de navegador no
canal sem UA próprio, vigia conta buffering) + EPG
(`.xml.gz`, `x-tvg-url`, casamento sem acento). Bug
"Detalhe abre outra mídia" (doramas): id TMDB não é único
entre filme/série — ponte `byTmdbId` agora manda
`type=movie|tv` no `/search/id`, valida tipo+ano (±1) do
candidato e cacheia em `bytmdb-v2|tipo|id` (cache antigo
envenenado abandonado); extras/título TMDB sem queda pra
outra rota (`TmdbApi.kindOf`, filme de anime = movie);
base local descarta entrada envenenada (ano ≠ lançamento
por >2, `LocalBase.looksPoisoned`).

0.0.46 (17/12/2026): lista M3U por URL rebuscada sozinha
(token/JWT da URL do canal vence em ~24 h — Pluto em tela
preta com spinner; tocar com token vencido rebusca e devolve
URL fresca, `channelTokenExpired`), chave estável do canal
(lista+tvg-id/nome) com migração, UA/Referer nas propriedades
`user-agent`/`referrer` do mpv (`playbackIdentity`), log do
motor sem token no diagnóstico. Categoria de canais é
escolha única (pasta+Esportes compunha em E = lista vazia com
contagem). Shell: `IndexedStack` sem `ValueKey(_index)` —
abas mantêm estado, troca instantânea, atualização em
segundo plano mantendo o último dado (sem spinner).

0.0.47 (17/12/2026): auditoria ampla de fluxos + recomendações
Nuvio/Arvio/Stremio aprovadas pelo Leandro, em loop
(aplicar → bateria → corrigir → nova bateria, 388/388 testes).
Auditoria: abas escondidas sem foco, Ctrl+K/`/` só com Shell no
topo, PIN exigido na edição de perfil, progresso não apagado em
abertura lenta, `_open` com geração, legendas externas da fonte
no player, erro VOD com saída, parse defensivo de extensões com
teto de bytes, refresh transitório não desloga, fila pendente
não descartada em sessão expirada, cache/base local protegendo
dados pessoais, canais (EPG TTL/token Stalker/XMLTV fuso/M3U
gz), cota por escopo/dia. Recomendações: pular
abertura/recap/encerramento por base (`skip_segments.dart`,
AniSkip+IntroDB, botão), próximo episódio mesma fonte/bingeGroup
+ reuso de link fresco, legendas das extensões no player,
áudio/legenda lembrados por série, exportar/importar config sem
segredos (`config_transfer.dart`) + clonar perfil, QR próprio
(`qr_text.dart`), canais recentes/limite de conexões/catch-up,
relógio/hora que termina/velocidade/downmix no player, banner
de episódio novo (`episode_alerts.dart`), auto-sync leve de
legenda, abas visíveis por perfil, busca nos catálogos das
extensões, download offline só celular + arquivos locais
(`local_media.dart`). Fora de propósito: Jellyfin/Plex/Trakt,
plugins JS, torrent embutido, debrid nativo, preview de trailer
ao focar, cast/iOS. Confirmação final é o teste do Leandro
(canal Pluto, catch-up, download, QR, legenda de extensão).

0.0.48 (17/12/2026): Pluto com sessão do próprio aparelho;
biblioteca híbrida local+Simkl (sem login, união, pareamento
automático, selo na capa, bug Quero assistir); posição Simkl
por porcentagem (scrobble/playback) como reserva da local exata;
trailer com clientes alternativos; episódio anterior; canais de
extensões live/TV/esporte mesclados em Canais (toque direto, sem
Detalhe vazio); Home inteligente (auto + sinônimos + duplicada
ativável/trocável + esporte no topo agrupado por modalidade +
ordenação adaptativa por uso); capas 2:3 uniformes. 398/398.

0.0.52 (18/12/2026): formato de tela no player
(`PlayerAspectMode` caber/preencher/esticar/16:9/4:3/21:9 +
zoom, painel/atalho R, prefs por perfil+mídia);
espaçamentos grade 4/8; Detalhe TV com títulos
alternativos/TMDB em linhas embaixo e painel só informações;
D-pad ↑ de similares por relacionados; destaque hover/foco
forte com geometria no tema (`strongOverlay`).

0.0.53 (18/12/2026): clique esquerdo pausa/reproduz (duplo =
tela cheia sem piscar); Home estática (ordem congelada nela,
reorganiza ao sair/voltar; menu do carrossel na hora); card
pela proporção real da imagem (pôster 2:3 × logo quadrado
contain+placa × capa horizontal, cache de proporção);
streamings na Home + página do serviço (molde do ator,
filtros tipo/ordenação/localização nos dois, ícone do
Detalhe clicável); nota do usuário Simkl/local/fila;
recomendações mescladas Simkl+TMDB; foto/sinopse de episódio
TMDB sobre lista Simkl (só TV); carrosséis TMDB no
gerenciador com dedup por sinônimo; perfis: abrir ao iniciar
opcional, cards centralizados, PIN com teclado próprio;
busca em Adicionar catálogo/Carrosséis ativos; relevância
dinâmica treinada pelo que assiste (tipo) + abertura.
494/494. Detalhe em `docs/levas.md`.

0.0.54 (18/12/2026): Home com cache local das fileiras
(extensão/TMDB/streamings, stale-while-revalidate, chaves
estáveis, fallback rápido de imagem, card quadrado de
verdade, tag lateral nos streamings, grade com molde pelo
formato predominante); carregamento automático nas grades +
modo econômico (`economicMode`: sem rolagem infinita, capas
w185, sem pré-carga, TTL de fileira 6 h, sem pré-busca,
animações reduzidas, fontes sequenciais); respiro do
destaque; filme Continuar (botão fixo 168 + barrinha);
favoritar streaming (`favoriteProviders`, menu de opções,
estrela na página do serviço, grade completa cheia com
busca/filtros, favorito lidera o carrossel teto 20).
Relevância 0.0.54: pontos invisíveis assistido 5/grade 3/clique 2, semeadura única da Minha Lista/histórico, decaimento 30 dias.

0.0.55 (19/12/2026): Mesclado nos filtros + busca de extensão
mesclada/unificada/filtrada, tags clicáveis, selo de fontes
na capa, cores do sistema (`lib/system_colors.dart` +
dynamic_system_colors), favoritos streaming teto 20 +
contadores, páginas de conteúdo padronizadas busca+filtros,
emissora×onde assistir unificados embaixo no Detalhe.

0.0.56 (19/12/2026): app zerado utilizável — sem extensão
somem Assistir/Fontes (opção sempre visível), ponte
TMDB→Simkl+título/ano antes das fontes, banner rolável da
Home com convites Simkl/TMDB na rotação, Minha Lista local
sem login (pareamento mais-novo-vence), Descobrir/busca por
extensão sem login/chave, painel de filtros compacto +
filtros próprios da extensão só com ela como fonte, QR ao
lado de Configurar (+ /configure colado reconhece/atualiza),
sinopse TMDB lista completa + Automático padrão, gestos
mobile VLC + todos os atalhos ligáveis/desligáveis e
engrenagem do player pra tela de atalhos.

- Regra de leva (Leandro, 19/12/2026): margem de ~10 itens por build; ao fechar 10, lembrar de iniciar; muito mais que isso, separar em levas de 10 (alicerce primeiro); muito menos, juntar mais antes de gerar.

- Ao entregar build, mandar junto a listinha do que entrou nela (Leandro esquece; pedido 19/12/2026).

0.0.57 (19/12/2026): chave TMDB enxuta/compartilhável e
extensões compartilhar/só meu por perfil (apagar só pra si;
legado sem dono de todos), selos biblioteca/fonte/lançamento
ligáveis (biblioteca some em Continuar/Minha Lista;
lançamento/episódio novo embaixo, 30 dias), histórico de
pesquisa + busca na Minha Lista, Organizar separado de
filtrar, episódios TMDB/extensão no Detalhe, clique sem
extensão abre menu de marcar, nota em estrelinha ao lado do
Salvar, primeira abertura na escolha de usuário e criar
usuário flutuante com Simkl puxando o nome.

0.0.58 (19/12/2026): fallback automático também em queda
durante a reprodução (erro, travamento VOD, fim prematuro),
seguindo a hierarquia e mantendo a posição — troca manual
idem, nunca recomeça do zero; compartilhar com outros
perfis virou chip compacto Compartilhado/Só meu na mesma
linha das ações; páginas de conteúdo com botão Filtros em
pop-up numa linha (modelo PaginaDeConteudo); primeira
abertura sem usuário fantasma (zerado pede criar, sem
voltar; "sempre abrir perfis" ligada por padrão, pergunta
só com 2+ usuários, 1 só pula, desligada entra no
anterior);
novo usuário polido + rostinhos masculino/feminino e
editar reusando a mesma tela sem título com Salvar (modelo
FormularioDePerfil); menu de episódio ancora no ponto do
mouse nos dois cliques, nunca no canto.

- Item novo durante build: se ainda desenvolvendo funcionalidades, pode entrar na mesma; se já em testes/finalizando, vai pra próxima pra não refazer bateria (Leandro, 19/12/2026).

0.0.59 (19/12/2026): categorias da extensão no Descobrir
(fonte vale pro Descobrir inteiro, categoria/Todos, tipo e
gênero unificados por sinônimo sem duplicar filtro); Minha
Lista no PaginaDeConteudo (busca+Filtros, Status com Todos,
contagem real sem teto 100, Continuar abre Assistindo e
Minha Lista abre Todos); colar token TMDB funciona
(Ctrl+V e menu só Colar; copiar/visualizar salvo não).

0.0.60 (19/12/2026): cor Sistema com variante clara/escura
derivada da mesma matiz (tema escuro usa a escura mesmo com
sistema claro; contraste garantido); base Windows gerada
(`app/windows/`); workflow completo (APK split, AppImage,
ZIP Windows, release em tag v*) pronto pra Leandro subir
uma vez (`docs/beta-010.md`); guia completo
(`docs/guia.md`) e página de apresentação (`site/`, prints
com HOME limpo/demo, sem login nem chave).

- Meta beta: instável ~10 modificações/versão; estável fecha a cada ~30–50 modificações estabilizadas (0.1→0.2→0.3), Leandro 19/12/2026.

- Fila com prioridade (Leandro, 19/12/2026): bugs primeiro, depois adições; metas por prioridade em `docs/fila-prioridades.md` (P0 antes da 0.1.0, P1 próxima instável, aguardando sim, P2 pós-beta, futuro, estacionado/descartado).

0.0.61 (19/12/2026): bug severo — status/episódios de TMDB/extensão sem simklId não persistiam (biblioteca local exigia simklId; nota vazava pelo cache de estado com chave nula). Identidade local por qualquer ID/alias, local primeiro e Simkl backup; Assistido marca todos; salvamento automático sem botão Salvar.

0.0.62 (19/12/2026): verificador de atualização GitHub Releases (`lib/update_check.dart`) + interruptor receber instáveis (aparelho) no Sobre; estável normal, instável pre-release -instavel, sem token, aviso 1x/12h dispensável, asset por plataforma. Workflow local padroniza assets/SHA256SUMS/pre-release — Leandro re-sobe build.yml.

0.0.63 (19/12/2026): bug P0 rolagem Home sobe/desce em loop — placeholder de fileira com altura diferente da carregada (streaming/esporte encolhiam ao carregar) + fileira descartada fora da tela recriando o ciclo. Altura reservada exata por tipo (`HomeRowKind`) e fileiras de extensão/TMDB/streaming mantidas vivas (`AutomaticKeepAlive`). Actions: 3 jobs falhavam porque logos PNG de `app/assets/` nunca subiram pro repo + Flutter sem pin; workflow corrigido fixa Flutter 3.50.3, Leandro sobe workflow + 3 PNGs numa ida só.

0.1.1 (20/12/2026, Leva A): grade PaginaDeConteudo/Descobrir na proporção da Home (3 colunas celular, aspecto sem overflow), episódios logo abaixo da descrição no compacto (card 200), botões Detalhe compactos sem quebrar linha, cabeçalho título longo sem sobrepor contagem/estrela, filtros streaming em linha rolável, painel Fontes alto no celular com filtros colapsados (lista respira) e painéis player roláveis, cor Sistema Android via CorePalette Material You, Mentalista/fontes sem ID via TMDB external_ids, TextField global TV/PC (↑/↓ sai, voltar desfoca primeiro), login Simkl TV por QR device flow RFC8628 (POST /oauth2/device + polling, código manual fallback).

0.1.2 (20/12/2026): 17 itens — foco TV pastas/temas, D-pad slider/seletores/TextField dois estados, cartazes configuráveis padrão TV 4, delay carrossel, gestos/status player, próximo episódio (bug fonte anterior, card contador, pré-busca), qualidade adaptativa, indicador vertical, Install in Stremio, logo extensões, botões Detalhe iguais.

0.1.2 extra (20/12/2026): sessão ociosa TV configurável (padrão 60 min, desligável) reabre escolha de usuário + limpa cache leve; estudo layout Kototoro em docs/layout-kototoro.md.

Estudo Arvio TV (20/12/2026): navegação/configurações como referência de comportamento em `docs/navegacao-arvio-tv.md` — foco uniforme, foco×seleção×edição separados, restauração de foco, linha de opção padronizada e redraw barato; gramática PotePlay mantida.

Estudo Nuvio/Stremio TV (20/12/2026): `docs/navegacao-nuvio-stremio-tv.md` — Nuvio como profundidade organizada (mestre-detalhe, categorias agrupadas, taxonomia de linhas), Stremio como contenção (poucos destinos/opções, padrões sensatos), comparados ao Arvio; slider direto do Nuvio não adotado, gramática PotePlay mantida.
0.1.11 (22/12/2026): Listas com três origens — Trakt busca lista pública pelo nome (Client ID oficial pendente de registro; campo pra ID próprio em Contas), AniList busca usuário público e abre listas dele sem login, Simkl só link/ID PRO/VIP. Filtros Descobrir — PosterGrid recebe explicitAdultOptIn (grade Hentai contava 103/5000 vazia), faixa etária na fonte (TMDB certificação BR exata + include_adult só 18; anime 18 via AniList isAdult; Simkl não tem Hentai nem filtro de faixa e lista fina sem classificação), classificação completada da base local, paginação automática quando corte local esvazia página; gatilho do fim da grade por assinatura da lista (mesma contagem em outro filtro travava), "mais" durante carregamento enfileira e botão Carregar mais sempre de reserva no fim havendo próxima página; "Mais recentes" mesclado por data real das fontes (TMDB atravessa releaseDate, futuro afunda, anime fora do país filtrado não entra).
