# PotePlay — roadmap no tempo

Pedido do Leandro em 22/12/2026: uma lista só com todas as ideias,
organizadas pelo tempo — o que já foi implementado, o que está em
andamento e o que vem no futuro. Este documento é o resumo de
leitura rápida; o detalhe continua em `docs/roadmap.md` (desenho),
`docs/levas.md` (o que entrou em cada build),
`docs/fila-prioridades.md` (fila com prioridade) e nos
`docs/changelog-<versao>.md` de cada release.

Regras que valem pro roadmap inteiro:

- Instável fecha a cada ~10 modificações; estável a cada ~30–50
  estabilizadas (0.1 → 0.2 → 0.3). Versão só fecha quando o
  Leandro diz que a leva acabou.
- Bug sempre na frente de adição. Nada de opção de enfeite: o que
  aparece tem que funcionar de verdade.
- Créditos e direitos: tudo que o app puxa, pega ou se inspira
  leva crédito (Configurações → Sobre → Créditos e README) e
  respeita licença/termos de cada serviço.
- Foco é mídia de assistir (filme, série, anime, OVA, ONA,
  especial). Mangá/light novel não entra.

## Já implementado (por tempo)

### 14/12/2026 — nascimento

- Ideia e desenho: catálogo estilo Stremio/Arvio com Simkl no
  centro, filtros combináveis como diferencial, fontes só por
  extensão do usuário, perfis de família, leve pra TV fraca.
- 26 mockups validados, roadmap de desenho (`docs/roadmap.md`),
  estudos de bases (Simkl/TMDB/AniList/MAL/AniDB) e ponte de IDs.

### 15–16/12/2026 — app de verdade (0.0.x)

- Interface completa: Home (banner, carrosséis), Descobrir com
  filtros combináveis, Detalhe, Minha Lista, Calendário, Canais
  ao vivo (listas do usuário + EPG), Perfis, Configurações.
- Extensões no protocolo Stremio (catálogo, meta, fontes,
  legendas), player interno libmpv, pular abertura/encerramento,
  próximo episódio, progresso e continuar assistindo.
- Login Simkl, biblioteca local primeiro (Simkl como backup),
  base local de texto e cache agressivo pra respeitar a cota.
- TMDB com chave do usuário: sinopse/título pt-BR, elenco,
  onde assistir, busca ampliada (pessoas/estúdios/coleções).
- Layout adaptativo PC/celular/tablet/TV, navegação por controle
  na TV (seta navega, OK age, voltar recua), foco visível.
- Página de apresentação, guia, workflow de builds
  (APK/AppImage/Windows) e verificador de atualização.

### 17–19/12/2026 — amadurecimento (0.0.47–0.0.63)

- Auditoria ampla de fluxos; legendas de extensão, áudio/legenda
  lembrados por série, exportar/importar configuração sem
  segredos, QR próprio, download offline no celular, arquivos
  locais, alerta de episódio novo.
- Home inteligente (relevância pelo que assiste, streamings,
  esporte), modo econômico, páginas de conteúdo padronizadas
  (modelo PaginaDeConteudo), formulário de perfil único.
- App utilizável zerado, sem login e sem extensão; Minha Lista
  local; selos de fonte/biblioteca na capa; histórico de pesquisa.
- Fila por prioridade criada; canais estável/instável definidos.

### 20/12/2026 — primeira beta pública (0.1.0–0.1.2)

- 0.1.0 testada vira a primeira estável; assinatura própria do
  Leandro, releases no GitHub com assets padronizados e
  atualização dentro do app confirmada no celular.
- Login Simkl na TV por QR, layout TV de verdade, voltar sobe a
  hierarquia, foco visível em tudo, gramática D-pad (slider e
  campo de texto em dois estados), sessão ociosa na TV.
- Player: próximo episódio com card/contador, qualidade
  adaptativa, gestos, volume pareado no Android, orientação
  configurável. Estudos Arvio/Nuvio/Stremio/Kototoro registrados.

### 21/12/2026 — TV fraca no centro (0.1.3–0.1.6)

- Teste na TCL guiando as levas: foco em todas as telas,
  calendário por dia com popup, Configurações em grade de cards,
  perfil infantil filtrando em toda tela, banner sem botões
  internos na TV, extensão adicionada pelo celular via QR.
- Ilhas de Configurações estilo Kototoro, card
  compacto/confortável, legendas de extensão com dados reais da
  fonte, Torrent/P2P desligado por padrão (debrid com chave do
  usuário, servidor na rede, local bloqueado na TV), tag Hentai,
  filtro de faixa etária, foco em sobreposição clareada do
  tamanho exato do botão.

### 22/12/2026 — player nativo e fontes unificadas (0.1.7–0.1.12)

- Player da TV refeito: Media3/ExoPlayer em SurfaceView nativa
  (vídeo fora da textura do Flutter, que congestionava a TCL),
  libmpv de reserva na mesma fonte/posição, buffer com teto em
  bytes; contenção depois de a TV reiniciar (áudio AAC por
  software, buffer menor, sem loop de reserva, diagnóstico de
  decoder/RAM).
- Relatório de erro opt-in pro GitHub, sem token embutido, com
  prévia exata e QR na TV abrindo página local no celular.
- AniList como base principal de anime (catálogo sem login),
  Trakt pra listas/catálogo/rastreio, faixa fina pelo MAL,
  pareamento anilist↔mal↔simkl com cache e em lote na grade.
- Prioridade por tipo: filme/série catálogo TMDB e rastreio
  Simkl; anime catálogo AniList; rastreio sincroniza Local +
  todos os serviços conectados (chips "Salva em:", sem abas
  exclusivas). Login AniList oficial (QR pelo celular na TV) e
  Trakt por código de aparelho.
- Página da mídia unificada e padronizada: melhor informação de
  cada fonte pareada (sinopse pt-BR do TMDB vence inglês,
  episódios/elenco completados de onde tiver, contagem fechando
  a lista), chips "Disponível em:" e selo de fontes no card em
  efeito carta de baralho (prioridade na frente, demais
  esvanecendo). Só mídia de assistir: mangá/novel fora.
- Filtros com AniList/Trakt como fonte, unificado × específico
  revisado; histórico de busca flutuante na largura da barra.
- Chromecast pelo receiver padrão do Google (sem registro nem
  taxa), controles e legenda compatível no celular.
- Modo privado (nada registra), grupo Privacidade e conteúdo
  adulto (mostrar/borrar/nunca registrar adulto), perfil
  infantil sem acesso a configuração sensível — pasta nova
  nasce bloqueada pro infantil.
- Créditos de fontes e inspirações no app e no README.
- Desenhos registrados (sem implementar ainda): servidor da
  casa + cliente fino (`docs/servidor-cliente-fino.md`).

## Agora / em fechamento

- Publicar a leva acumulada (0.1.12, juntando a 0.1.11) e teste
  do Leandro na TCL: fluidez do Media3 no mesmo episódio que
  reiniciou a TV, foco único, controles do player, grades de
  filtro, listas AniList/Trakt, modo privado, perfil infantil.
- Se o player ainda reiniciar/congestionar a TCL: próximo passo
  é tela nativa Android do player, fora da PlatformView.
- Registros pendentes do Leandro: app oficial no Trakt (conta +
  GitHub verificado + produção somente-leitura) e no
  MyAnimeList (faixa fina pra todo mundo). Segredo nunca no app.
- Permissão/enquadramento da AniList: os termos proíbem uso em
  serviço concorrente de lista/tracker; confirmar antes de
  divulgar como recurso. Fallback Simkl total existe.
- Workflow endurecido de release aguardando upload do Leandro
  quando conveniente (confere os assets antes de publicar).
- GitHub 2FA da conta tavernadopote antes de 07/01/2027, guiado
  passo a passo.

## Próximo (fila combinada)

- **Contas em cards**: cada conta um card amigável, card próprio
  de sincronização local × serviços com validação e detalhes.
- **Temporadas de anime**: botões Temporada 1/2/3 pela cadeia de
  relações (anime abre a página da temporada, série troca os
  episódios), sem quebrar a marcação.
- Home de anime vindo da AniList e Minha Lista de anime lendo a
  lista AniList conectada.
- Fonte de pesquisa como filtro de verdade com dicionário de
  tipos (movie = Filme, animes/Anime = Anime); confirmar o
  King Cine no Stremio.
- Botão de doação/Pix (chave aleatória, quando o Leandro passar).
- Post no Reddit quando o app estiver usável em todas as
  plataformas (Graven prepara texto/prints, Leandro posta).
- Limpeza da fila de prioridades e painel do projeto sempre
  atualizado a cada leva.

## Futuro (desenhado, sem data)
- Rastreio por EPG de canal (Leandro, 25/12/2026): programa do EPG pareado com filme/anime (Simkl/AniList/Trakt) e assistido do início ao fim no canal marca assistido automaticamente; pareamento título+ano confiável, janela medida, confirmação na primeira vez. Desenhado, sem implementar.

- **Servidor da casa + cliente fino** (Seanime como modelo,
  Jellyfin de referência): app servidor em segundo plano com
  painel de configuração e seção Servidor (clientes, perfis,
  reproduções agora, relatórios com privacidade local),
  descoberta automática sem decorar IP, TV como navegador
  isolado de serviço único — mais leve que YouTube no navegador,
  servidor trabalhando e vídeo nativo; escada direct → proxy →
  remux → transcode. Fases: prova isolada → assistir direct →
  proxy/transcode/torrent no servidor → teia de aparelhos
  (celular manda tocar na TV) → servidor no Android.
- **Loja interna de fontes** (ideia 22/12/2026, inspirada no
  Kototoro e nos apps nascidos do Tachiyomi/Aniyomi): repositório
  adicionado pelo usuário vira catálogo de fontes ativáveis e
  removíveis dentro do app, sem instalar APK de terceiro.
  Formato preferido: pacote declarativo ou script em sandbox com
  API limitada, sem acesso a tokens/contas. Compatibilidade com
  o padrão Aniyomi (código Kotlin de terceiro) só no
  servidor/celular forte isolado, com confiança explícita e
  nenhum repositório embutido ou promovido.
- Migração de biblioteca em lote (AniList → Simkl e afins) com
  mapa aberto Fribb/anime-lists (ODbL, com atribuição) baixado
  sob demanda; método do MALSync como referência, sem depender
  da API dele.
- Múltiplos rastreadores completos (Kitsu e outros além de
  Simkl/AniList/Trakt/MAL), o estado mais avançado vencendo.
- Conta do app / nuvem barata de sincronização (login, QR na TV,
  configurações/perfis/extensões), opcional; assinatura
  baratinha (~R$ 1–2) só com o app perfeitamente funcional, o
  app continua aberto e gratuito.
- PotePlay como launcher/home da TV, começando pelos apps
  instalados. Flatpak, outros idiomas de interface, PiP,
  busca por voz, importação de configuração de outros apps e
  demais candidatos do `docs/roadmap.md` conforme a fila andar.

## Estacionado / descartado (não empurrar)

- IPTV/Pluto embutido e links de TV paga: esquecido a pedido do
  Leandro; só conteúdo gratuito e público.
- Abrir episódio no streaming oficial: descartado.
- Outdoor/banner no Detalhe: só volta se o Leandro pedir e
  feito certo (foi implementação errada, não rejeição).
- Jellyfin/Plex/Emby como fonte e coleções importáveis:
  recusados, foco no catálogo/rastreio próprio.
- Tema Vidro, equalizador de bandas, paleta pela capa e demais
  descartados nas avaliações registradas.
- Nomes de abertura/encerramento (OP/ED): sem falta por agora;
  só reconsiderar se o MAL virar rastreador completo.
- Futuro: TV Linux/Vewd HTML5 leve, só planejamento (26/12/2026).
