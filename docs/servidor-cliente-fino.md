# Servidor local + cliente fino (estudo Seanime × Jellyfin, 22/12/2026)

Pedido do Leandro (22/12/2026): "vamos ter que criar quase um app novo onde
ele ao invés de abrir a tela por ele mesmo cria a página online no servidor
local [...] os primeiros que aparecem na minha mente é o Seanime, o melhor
exemplo [...] também o Jellyfin não fica de lado, embora eu ache melhor o
Seanime pois ele é exatamente o que quero, mas ele é apenas anime enquanto
aqui é outro nível".

Contexto: a TCL dele (Android 11, armeabi-v7a, 917 MB de RAM) reiniciou
reproduzindo na 0.1.10 e o player local segue sendo o ponto frágil. As
páginas locais por QR (adicionar extensão, relatório de erro) provaram que
a rede local resolve sem pesar no aparelho. Este documento é o desenho —
**nada implementado ainda**; a seção 6 do `docs/roadmap.md` (modo servidor
como alternativa secundária, 14/12/2026) continua valendo e ganha corpo
aqui. Jellyfin/Plex/Emby como **fonte** seguem recusados (14/12/2026);
Jellyfin aqui é só referência de arquitetura.

## O que Seanime e Jellyfin fazem (e o que copiar de cada um)

### Seanime — o modelo que o Leandro quer

- **Um processo servidor (Go) + interface web (React) embutida no mesmo
  binário.** O app de desktop (Denshi, Electron) é só uma casca que sobe o
  servidor como processo filho e abre a mesma página web, com player libmpv
  nativo por cima. Modo servidor puro = mesmo binário, qualquer navegador
  abre. Três formatos de entrega, **um backend e uma API só**.
- Comunicação: REST `/api/v1/...` + WebSocket de eventos (estado muda no
  servidor, todas as telas atualizam). Tipos da API gerados pros dois lados.
- Persistência: SQLite local (configurações, progresso, estado).
- Playback no navegador: **direct play** (arquivo servido com Range) quando
  o cliente decodifica; **transcodificação HLS com FFmpeg** quando não.
  No desktop, player nativo libmpv (ASS, shaders) — o pesado nunca roda na
  página.
- Extensões rodam **no servidor** (motor JS embutido), não no cliente.
- Sem conta própria: a identidade é o AniList; servidor pensado pra rede
  local/VPN, exposição externa é por conta da pessoa (proxy/VPN).
- Licença GPL-3.0, igual à do PotePlay — método pode ser estudado e
  reaproveitado com atribuição, sem copiar código à toa.

### Jellyfin — a referência de escala e de playback

- Servidor (.NET) expõe **API HTTP como contrato**; cliente web é um repo
  separado servido como arquivo estático pelo próprio servidor, e cada
  plataforma (Android TV, Roku, Kodi...) é um cliente próprio falando a
  mesma API. Versões independentes, API é o que amarra.
- **Negociação de playback por cliente**: o cliente declara capacidades
  (codecs, resolução, bitrate) e o servidor decide entre direct play
  (arquivo intacto), remux (só troca o contêiner), direct stream
  (transcodifica só o áudio) e transcode (reencoda o vídeo) — do mais leve
  pro mais pesado, sempre nessa ordem de preferência.
- **O cliente Android TV do Jellyfin continua sendo um app nativo
  instalado**, com Media3/ExoPlayer e decodificação de hardware da TV
  (mais um decodificador FFmpeg de áudio como reserva). A leveza não vem
  de "o vídeo rodar no servidor": no direct play, quem decodifica é o
  chip da TV e o servidor quase não trabalha. Ela vem de o cliente não
  carregar biblioteca, metadados, busca, extensões e cache pesado — isso
  fica no servidor — e de o formato ser negociado **antes** de tocar.
  Quando o arquivo não combina com a TV, o servidor entrega remux, áudio
  convertido ou vídeo transcodificado num teto que ela aguenta; aí sim o
  PC trabalha pra TV descansar. Legenda queimada na imagem é o caminho
  mais pesado e deve ser o último recurso.
- **Quick Connect**: cliente novo mostra código curto, cliente já logado
  autoriza — pareamento sem digitar senha com controle. É o mesmo gesto do
  QR que o PotePlay já usa.
- Usuários/perfis moram no servidor e aparecem em qualquer cliente.

### A diferença que importa pro PotePlay

Seanime/Jellyfin servem **arquivo local da pessoa**. O PotePlay serve
**catálogo + fontes de extensão** (Stremio): o "arquivo" é uma URL remota
com headers, HLS, torrent/debrid. Isso muda o playback:

- Na maioria dos casos o servidor **não precisa tocar no vídeo**: ele
  resolve a fonte (extensão, filtro, prioridade) e entrega a URL pro
  cliente tocar direto — direct play de verdade, custo zero de CPU.
- Quando a TV não decodifica (HEVC pesado, áudio exótico, legenda ASS que
  o navegador não renderiza), o servidor vira **proxy/remux/transcode**
  com FFmpeg: baixa a fonte, entrega HLS leve pra TV. É também o caminho
  do torrent: motor P2P roda no PC forte, TV recebe HTTP leve (o modo
  "servidor na rede" do Torrent/P2P já prevê isso).
- Headers/User-Agent/Referer da fonte ficam no servidor — resolve fonte
  que bloqueia por origem e tira segredo de configuração da TV.

## Desenho proposto: três papéis, um núcleo

Mesma ideia do Seanime, com os nomes que o Leandro já usa (completo +
servidor + cliente fino, teia de aparelhos):

```
┌──────────────────────────── PC / celular forte ───────────────────────────┐
│  PotePlay Servidor (AppImage/Android, segundo plano)                       │
│    ├─ painel de configuração (ligar, pareados, contas, "Abrir PotePlay")  │
│    └─ núcleo em modo servidor:                                            │
│         API local (REST + WebSocket)  ·  página web embutida              │
│         perfis/config/extensões/tokens moram AQUI                         │
│         resolve fonte, cache, base local, torrent, transcode se precisar  │
└──────────────┬──────────────────────────────────┬─────────────────────────┘
               │ rede local (pareado por QR)       │
     ┌─────────▼─────────┐                ┌────────▼──────────────────────┐
     │ TV fraca          │                │ Celular / outro PC            │
     │ cliente fino:     │                │ navegador ou app completo    │
     │ página leve OU    │                │ (controle, configurar,        │
     │ APK casca mínima  │                │  assistir)                    │
     │ só exibe + player │                └───────────────────────────────┘
     │ nativo (Media3)   │
     └───────────────────┘
```

Decisões do desenho:

1. **Não é um app novo do zero — é o mesmo núcleo com outra entrega.**
   O que hoje é tela Flutter vira, no servidor, resposta de API; a página
   web e o cliente fino consomem. O app completo continua existindo e
   funcionando sozinho (modo local nunca morre — PC desligado não pode
   deixar a TV sem nada; ela volta pro app local ou avisa).
2. **Forma do app servidor (pedido do Leandro, 22/12/2026): programa
   que roda em segundo plano, cuja interface é só o painel de
   configuração.** Não é o app completo com um interruptor escondido, nem
   servidor pelado que a pessoa perde no PC se não souber o IP:
   - **PC (AppImage primeiro):** abrir o PotePlay Servidor mostra um
     painel simples — ligar/desligar o servidor, iniciar com o sistema,
     aparelhos pareados (revogar), perfis/contas, pasta de cache, logs e
     um botão grande **"Abrir o PotePlay"** que abre a página no
     navegador padrão. Fechar a janela **não mata o servidor**: ele fica
     em segundo plano (ícone na bandeja quando o ambiente tiver; sem
     bandeja, o painel reabre pelo launcher e mostra que já está rodando,
     sem subir uma segunda cópia). Sair de verdade é botão explícito
     "Encerrar servidor" no painel.
   - **Android (celular forte):** o mesmo desenho — app servidor com
     painel de configuração, rodando em segundo plano como serviço em
     primeiro plano com notificação discreta (exigência do Android pra
     não ser morto), e o uso do PotePlay é pelo navegador ou pelo
     launcher/cliente fino. É o que o Seanime já faz no Android; a
     diferença que o Leandro quer é ter esse painel também no PC, onde
     no Seanime a administração é pelo navegador.
   - **Acesso ao PotePlay em si** é sempre pela página (navegador) ou
     pelo launcher/cliente fino (TV) — o painel não é o catálogo. Isso
     separa "administrar" de "assistir" e mantém um caminho só de
     interface pra manter.
   - O app completo atual continua existindo (modo local, aparelho
     único); o servidor reaproveita o mesmo núcleo. São duas cascas do
     mesmo código, não dois programas divergindo.
3. **Cliente fino da TV: página web leve primeiro, APK casca depois.**
   - Página web servida pelo servidor, navegável por controle (foco
     visível, gramática seta/OK/voltar igual à do app), sem framework
     pesado. Abre no navegador da TV ou num WebView mínimo.
   - **Vídeo nunca toca dentro da página na TV fraca**: a página pede
     "assistir", o servidor resolve a fonte e devolve a URL; quem toca é
     player nativo (Media3 via APK casca, ou player do sistema por
     intent). Navegador de TV com MSE/hls.js em 917 MB é o caminho do
     sofrimento — Jellyfin web em TV fraca é a prova.
   - APK casca (quando vier): WebView pra interface + Media3 pra vídeo,
     quase nada de lógica. Atualização da interface vem do servidor —
     TV nunca precisa atualizar pra ganhar tela nova.
4. **Pareamento por QR** (gesto já conhecido): TV mostra QR/código, PC ou
   celular aprova, TV recebe token de aparelho revogável. Sem senha
   digitada com controle, sem token de Simkl/AniList/Trakt na TV — eles
   ficam no servidor, cliente só recebe resultado.
5. **Só rede local por padrão.** Nada de porta aberta pra internet;
   acesso de fora, se um dia, é VPN da pessoa (Tailscale) ou nuvem de
   configuração já desenhada — nunca exposição direta sem autenticação.
6. **Perfis e trava infantil valem no servidor**: cliente fino escolhe
   perfil, servidor filtra (adulto, faixa) antes de responder. Criança na
   TV não recebe nem o dado.
7. **Ninguém decora IP (pedido do Leandro, 22/12/2026).** A complicação
   clássica de app de servidor — "se não conhecer o endereço IP, perde o
   programa no PC" — é proibida no desenho. Descoberta em camadas, da
   mais automática pra manual:
   - **Descoberta automática na rede local (mDNS/Bonjour):** o servidor
     anuncia `_poteplay._tcp` com nome amigável ("PotePlay do PC da
     sala"); launcher/cliente fino e o app no celular listam os
     servidores achados e a pessoa só escolhe — sem digitar nada. É o
     mesmo mecanismo de Chromecast/Spotify Connect. Ressalva honesta:
     mDNS nem sempre atravessa roteador com isolamento de clientes ou
     rede de convidado; por isso as camadas abaixo existem.
   - **Nome fixo na rede:** `poteplay.local` (mDNS) como endereço que dá
     pra digitar no navegador quando precisar, em vez de `192.168.x.x`.
   - **QR no painel:** o painel de configuração mostra QR + endereço
     atual; celular/TV leem e pareiam. O painel é sempre o lugar de
     "cadê meu servidor?" — ele sabe o endereço mesmo se o IP mudar
     (DHCP), porque é ele quem está servindo.
   - **Launcher/cliente fino lembra o servidor pareado** e redescobre
     pelo anúncio se o IP mudar; IP digitado na mão só como último
     recurso, escondido em "não achei meu servidor".
   - Porta fixa e conhecida (escolher uma alta e estável, ex. na faixa
     8096-like do Jellyfin mas própria) pra endereço nunca virar
     loteria; se ocupada, painel avisa e mostra a alternativa.
8. **Painel do servidor como painel de serviço de streaming da casa
   (pedido do Leandro, 22/12/2026).** Além de todas as configurações
   normais do PotePlay, o app servidor ganha uma seção própria
   **Servidor**, só de administração. Não é uma tela de catálogo nem
   uma cópia das Configurações: é onde a pessoa dona do servidor vê e
   controla quem está conectado, o que está tocando, a saúde do
   servidor e os relatórios — no espírito do painel do Jellyfin/Plex,
   mas local, doméstico e sem vigilância como produto.
   - **Visão geral:** ligado/desligado, versão, tempo ligado, endereço
     `poteplay.local`/QR, clientes online, reproduções ativas, uso de
     CPU/RAM/disco/cache, erros recentes e botão **Abrir o PotePlay**.
     Estado vazio explica o próximo passo (parear a TV, por exemplo),
     sem gráfico de enfeite.
   - **Clientes/aparelhos:** lista de aparelhos pareados e pendentes —
     nome editável, tipo (TV/celular/navegador/launcher), perfis que
     pode usar, online ou último acesso, versão do cliente e
     capacidades declaradas (codecs, resolução e bitrate máximos).
     Ações: aprovar/recusar pareamento, limitar perfis, teto de
     qualidade, modo permitido (direct/proxy/transcode), encerrar
     sessão e **revogar token**. Token nunca aparece no painel; IP
     local só quando ajuda a identificar o aparelho e pode ser
     ocultado. Cliente revogado perde acesso na hora e precisa parear
     de novo.
   - **Usuários/perfis:** criar/editar perfil, faixa etária e trava
     infantil, PIN opcional, contas conectadas por perfil (Simkl,
     AniList, Trakt, TMDB, debrid) mostrando só estado — conectado,
     expirado, reconectar — nunca token/chave. Permissão é por perfil
     **e** por aparelho: a TV da sala pode só abrir perfis da família,
     por exemplo, mesmo com outros perfis existindo no servidor.
   - **Reproduções agora:** quem está assistindo em qual aparelho,
     título/episódio, progresso, qualidade/bitrate, buffer e modo
     (direct, proxy, transcode, torrent/debrid no servidor), com erro
     ou fallback recente. Ações de parar sessão ou mandar aviso só em
     aparelho da própria casa e pareado; nada de controle escondido de
     aparelho alheio. Título pode ser ocultado no painel por
     privacidade (fica “reprodução ativa” + dados técnicos).
   - **Relatórios:** uso agregado por período, perfil e aparelho —
     tempo assistido, sessões, conclusão, direct × proxy × transcode,
     erros/fallbacks, banda na rede local, cache e fontes por
     extensão (nome da extensão, nunca URL completa, header ou
     token). “Mais assistidos” e histórico por título só existem se o
     histórico local detalhado estiver ligado para aquele perfil.
     Exportar CSV/JSON local e apagar relatórios são ações do painel.
   - **Rede e acesso:** nome do servidor, porta, anúncio mDNS,
     QR/pareamentos pendentes com expiração, sessões ativas, somente
     rede local por padrão e estado de VPN/Tailscale quando a pessoa
     usar. Abrir pra internet não é um interruptor casual: sem desenho
     próprio de autenticação, continua fora.
   - **Biblioteca, extensões e manutenção:** extensões instaladas no
     servidor, tamanho/limpeza de cache, backup/exportação de
     configuração **sem segredos**, atualização do servidor, logs e
     diagnóstico sanitizado pra baixar/compartilhar por vontade da
     pessoa.
   - **Papéis separados:** dono/admin administra; perfil assiste;
     aparelho tem token de menor privilégio só pra API de uso
     (catálogo, play, progresso). API de administração é separada
     (`/admin/v1/...`), não aceita token de cliente e o painel só abre
     no próprio aparelho do servidor ou em sessão admin autenticada,
     com PIN/senha opcional e bloqueio por inatividade. Ação sensível
     (revogar, apagar relatório, mudar permissão) pede confirmação e
     entra num registro local de auditoria.
   - **Privacidade é regra do desenho, não rodapé:** dado fica no
     servidor da casa, sem telemetria externa e sem vender/compartilhar
     relatório. Coleta operacional mínima (sessão, erro, modo de
     reprodução) separada de relatório detalhado opcional; busca e
     título detalhado não são registrados por padrão só pra estatística.
     Retenção configurável (ex.: 7/30/90 dias ou desligado), apagar por
     perfil/período e exportar os próprios dados. Perfil infantil não
     gera relatório comportamental. Cada perfil pode ver e apagar o
     que é dele; admin vê agregado por padrão, e detalhe por título só
     com o histórico detalhado ligado e aviso claro na tela. Relatório
     de erro pra fora (GitHub) continua opt-in, com prévia exata, como
     já é no app.

9. **Cliente fino da TV é um navegador isolado de serviço único
   (pedido do Leandro, 22/12/2026).** Não é o navegador geral da TV
   aberto numa página qualquer: é um APK casca mínimo, feito só pra
   achar o servidor PotePlay da casa, logar nele e exibir a interface
   que ele serve. Ele nasce na tela "procurando servidor", sem barra
   de endereço, sem abas, sem histórico de navegação e sem caminho
   pra abrir site arbitrário.
   - **Isolamento do cliente:** WebView em modo quiosque de origem
     única — só carrega a origem do servidor pareado (e os recursos
     que ela serve); navegação pra fora, download, `file://`, intent
     de outro app, popup e janela nova são bloqueados por padrão.
     Sem acesso a arquivos, contatos, microfone/câmera ou
     armazenamento do aparelho além do próprio cofre mínimo (token do
     aparelho, último servidor, perfil lembrado e cache descartável
     de imagens). Cookies/cache de terceiros desligados; limpar o
     cliente apaga cache e pareamento, nunca dado do servidor.
     Ponte JavaScript→nativo estreita e nomeada (tocar vídeo no
     Media3, voltar, volume, sair) — página comprometida não ganha
     comando genérico no aparelho. Segredo de conta (Simkl, AniList,
     Trakt, TMDB, debrid) nunca desce pra TV.
   - **Isolamento do servidor (o outro lado da mesma regra):** escuta
     só na rede local, sem porta pra internet; token por aparelho com
     menor privilégio e revogável; limite de pedidos e de pareamentos
     pendentes; extensão/fonte é dado não confiável (sem SSRF pra
     dentro da rede da casa, sem repassar header/token pra outro
     destino). Cliente e servidor se tratam como vizinhos de rede,
     não como o mesmo programa: tudo passa pela API autenticada.
   - **Um procura o outro:** servidor anuncia `_poteplay._tcp` por
     mDNS com nome amigável e identidade estável (não o IP); cliente
     escuta, lista o que achou e reconecta sozinho no servidor
     pareado mesmo se o DHCP trocar o IP. Não achou: QR do painel,
     `poteplay.local` ou IP digitado como último recurso escondido.
     Servidor também enxerga o cliente quando ele se apresenta no
     pareamento (nome, tipo, capacidades) e o painel aprova/recusa.
   - **Login em duas camadas, sem digitar senha com controle:**
     primeiro o aparelho (pareamento por QR/código aprovado no
     painel, token revogável), depois o perfil ("Quem vai
     assistir?", PIN opcional por perfil). Trocar de perfil não
     repareia o aparelho; revogar o aparelho derruba todos os perfis
     naquela TV na hora.
   - **Sincronização eficiente, servidor trabalhando:** cliente pede
     tela pronta e enxuta (JSON pequeno, imagem já no tamanho de
     exibição, grade virtualizada — meta: mais leve que YouTube no
     navegador); servidor resolve catálogo, fonte, legenda e
     rastreio. WebSocket mantém o canal vivo pra evento (progresso
     de outro aparelho, "tocar isto na TV", servidor encerrando,
     config mudada) sem polling; resposta com ETag/versão pra não
     rebaixar o que não mudou. Progresso de reprodução sobe em
     batidas espaçadas e no pause/sair, não a cada segundo.
   - **Streaming sem pesar na TV (lição do Jellyfin):** a reprodução do
     cliente fino deve ser **mais leve que a do app completo instalado**,
     mas pelo motivo certo. O vídeo nunca toca dentro da WebView/MSE: a
     casca nativa mínima abre o Media3 em `SurfaceView`, com um player só,
     sem libmpv residente, e a interface web fica oculta e suspensa
     durante a reprodução (bitmaps/cache de capas liberados antes de
     tocar, HUD sem redesenho contínuo, progresso em batidas espaçadas).
     Catálogo, extensões, fontes, legenda, rastreio e cache moram no
     servidor; na TV sobram rede, decoder de hardware e controles.
   - **Perfil de capacidades real, não chute:** no pareamento (e quando o
     aparelho mudar), o cliente mede e declara decodificadores de
     vídeo/áudio, resolução/fps/bitrate máximos, HDR, passthrough,
     formatos de legenda, RAM e teto da rede; o painel permite corrigir
     uma detecção errada. Com isso o servidor primeiro **escolhe a fonte
     que já combina** (ex.: H.264/AAC 1080p dentro do teto) em vez de
     aceitar qualquer fonte e transcodificar depois.
   - **Escada de entrega, do mais leve pro mais pesado:** direct (TV toca
     a URL da fonte no Media3; servidor quase ocioso) → proxy local com
     Range (só quando header/CORS exige; vídeo intacto) → remux (troca o
     contêiner) → direct stream (converte só áudio e/ou legenda de texto)
     → transcode de vídeo em HLS num formato fácil e com teto (na TCL:
     H.264/AAC, até 1080p/30 fps e bitrate limitado) → legenda queimada
     só como último recurso. `POST /play` devolve a decisão pronta, com
     modo e motivo legíveis no diagnóstico/painel, como o Jellyfin mostra
     direct play × transcode e a razão da conversão.
   - **Falha replaneja uma vez, sem loop:** erro de decoder, travamento
     ou memória baixa fazem o cliente reportar o motivo e o servidor
     replanejar na mesma posição para o próximo degrau (ou fonte
     compatível menor), com buffer limitado em bytes pela RAM e sem back
     buffer na TV fraca. Se nem direct play compatível couber no decoder
     da TV, cliente fino sozinho não faz milagre: ou o servidor escolhe
     outra fonte, ou transcodifica — e a tela diz qual caminho foi usado.
     Pré-busca da próxima fonte/episódio é trabalho do servidor, com a
     TV só recebendo o pronto.
   - **Navegação por controle é requisito, não adaptação:** foco
     espacial determinístico (seta navega, OK age, voltar recua um
     nível), foco sempre visível e exatamente no tamanho do botão,
     rolagem que acompanha o foco e nenhum elemento alcançável só
     por toque/mouse. A página do cliente fino nasce D-pad-first;
     mouse/toque são o bônus, não o contrário.
   - **Configuração dividida por dono (pedido do Leandro):** no
     cliente/perfil fica só o que é daquela pessoa naquela TV —
     perfil ativo, tema/aparência da tela, tamanho de card/colunas,
     legenda/áudio preferidos, qualidade máxima daquela TV,
     acessibilidade e sair/trocar perfil. No servidor fica o núcleo —
     contas e tokens, extensões, fontes e prioridade, torrent/
     debrid, cache, transcode, rede/porta, pareamentos, permissões
     por perfil/aparelho, relatórios e atualização. Regra prática:
     se mudar a configuração afeta outra pessoa, outro aparelho ou
     guarda segredo, ela mora no servidor; o cliente só mostra o
     resultado. Config de perfil feita na TV grava no servidor (vale
     nos outros aparelhos daquele perfil), config só-daquela-TV fica
     local e some ao desparear.

## O que reaproveita do código atual (conferido em 22/12/2026)

O núcleo já está quase pronto pra isso, porque nasceu separado da tela:

| Peça | Estado | Reaproveitamento |
|---|---|---|
| `simkl.dart`, `tmdb.dart`, `anilist.dart`, `trakt.dart` | clientes de API; só `foundation` (ChangeNotifier) | direto no servidor |
| `extensions.dart` | protocolo Stremio, filtro/prioridade de fonte | direto — extensão resolve no servidor |
| `channels.dart` | M3U/Xtream/Stalker/EPG | direto (EPG pesado sai da TV) |
| `local_base.dart`, `disk_cache.dart` | base local + cache em disco | direto — cache grande mora no PC |
| `anime_pairing.dart`, `tracking.dart` | pareamento e prioridade de rastreio | direto |
| `torrent.dart` | debrid/servidor/local com Range+token | direto — é o embrião do proxy de vídeo |
| `tv_add_extension.dart`, `error_report.dart` | servidor HTTP local com token 128 bits, página pro celular | **prova de conceito viva** do padrão servidor→página |
| `qr_text.dart` | QR próprio sem dependência | pareamento |
| `settings.dart`, `profiles.dart`, `auth.dart` | por perfil, tokens | direto, trocando o armazenamento |
| `main.dart` (~26 mil linhas), `player.dart` | tela e player Flutter | **não** vão pro servidor; viram API + página |

O acoplamento real é pequeno: os clientes importam só
`package:flutter/foundation.dart` (ChangeNotifier/ValueNotifier) e
`shared_preferences` como armazenamento. Pra rodar fora do Flutter
(servidor puro em Dart AOT, executável único via `dart compile exe`),
basta trocar essas duas bordas por equivalentes Dart puros — trabalho
mecânico, não redesenho. Dentro do app completo, nem isso: o servidor
roda no mesmo processo Flutter, com `dart:io` HttpServer, como as páginas
de QR já fazem hoje.

**Flutter web pra interface do cliente fino: não.** CanvasKit/skwasm é
1,5–2,5 MB de motor + canvas pra tudo — pesado pra navegador de TV fraca
e sem DOM de verdade pra foco de controle. A página do cliente fino é
HTML/CSS/JS leve servido pelo servidor (o Seanime usa React; aqui, pelo
orçamento da TCL, o certo é o mínimo que navega bem por D-pad). Flutter
continua onde é forte: app completo e APK casca.

## API local (esboço, versão 1)

REST JSON + WebSocket de eventos, tudo atrás do token de aparelho:

- `GET /api/v1/profiles` · `POST /api/v1/pair` (QR/código) 
- `GET /api/v1/home?profile=` · `GET /api/v1/discover?...` ·
  `GET /api/v1/search?q=` · `GET /api/v1/title/{id}` (detalhe completo)
- `GET /api/v1/title/{id}/sources` (fontes já filtradas/priorizadas)
- `POST /api/v1/play` → `{ url, headers?, mode:
  direct|proxy|remux|direct-stream|transcode, reason, subtitles[],
  startAt }` — o servidor decide o modo pelo perfil de capacidades
  medido do cliente (decodificadores, resolução/fps/bitrate, HDR,
  áudio, legenda, RAM/rede), igual à negociação do Jellyfin, e devolve
  o motivo pra diagnóstico/painel. Erro de decoder/travamento pode
  pedir um replanejamento único na mesma posição.
- `POST /api/v1/progress` · `POST /api/v1/track` (status/nota/episódio —
  servidor distribui pra Simkl/AniList/Trakt/Local pela prioridade)
- `GET /api/v1/channels` · `GET /api/v1/calendar` · `GET /api/v1/library`
- `GET|PUT /api/v1/profile/{id}/settings` — só config do perfil
  (aparência, legenda/áudio, qualidade); núcleo e segredo não têm
  endpoint de cliente, só admin.
- `WS /api/v1/events` — progresso, episódio novo, "tocar isto na TV"
  (celular manda, TV obedece: é o Chromecast caseiro sem Google).
- `GET /` — a página do cliente fino (arquivos estáticos embutidos).

API de administração, separada e atrás de sessão admin (token de
cliente não entra):

- `GET /admin/v1/overview` — estado, saúde, clientes/reproduções ativas.
- `GET /admin/v1/clients` · `POST /admin/v1/clients/{id}/approve|revoke`
  · limites de perfil/qualidade/modo por aparelho.
- `GET /admin/v1/profiles` · permissões, faixa/PIN e estado das contas
  (sem segredo).
- `GET /admin/v1/sessions` · encerrar sessão/reprodução da própria casa.
- `GET /admin/v1/reports?period=&profile=&client=` — agregado por
  padrão; detalhe por título só com histórico detalhado ligado.
  `DELETE` apaga por perfil/período; exportação CSV/JSON local.
- `GET /admin/v1/logs` — diagnóstico sanitizado (sem URL completa,
  query, header, token ou histórico).

Proxy de vídeo quando precisar: `GET /stream/{token}` com Range,
repassando headers da fonte; transcode HLS em `/hls/{token}/...` com
FFmpeg do PC (Ryzen 4600G: 1080p leve/moderado, sem milagre — direct play
continua sendo o caminho padrão e o transcode é exceção avisada).

## Fases sugeridas (sem atropelar o app local)

1. **Prova isolada**: casca servidor mínima (painel de configuração +
   segundo plano no PC) servindo API de leitura (perfis, home, detalhe,
   fontes) + página web mínima navegável por controle, com descoberta
   mDNS e QR no painel. Painel já nasce com a seção Servidor mínima:
   visão geral, clientes pareados/pendentes e revogar. TV abre a
   página e navega o catálogo sem o app local e sem digitar IP.
   Critério: navegar na TCL sem travar nem reiniciar, achar o servidor
   sozinha depois de reiniciar o PC e revogar um cliente pelo painel.
   O APK casca isolado (origem única, sem barra de endereço) entra já
   nesta prova se a página no navegador da TV se mostrar instável;
   senão, é o primeiro passo da fase 2.
2. **Assistir**: `POST /play` direct + player nativo na TV (intent/APK
   casca mínima), interface web suspensa durante a reprodução e
   progresso voltando pro servidor. Painel ganha reproduções agora e
   relatório operacional básico (sessões, modo/motivo, erros), com
   retenção e apagar desde o começo. Critério: mesmo episódio 1080p que
   reiniciou a TV toca inteiro, com RAM livre/frames descartados no
   diagnóstico e sem o app completo rodando na TV.
3. **Proxy/remux/direct-stream/transcode sob demanda** pela escada de
   entrega + torrent no servidor pra TV. Critério: fonte incompatível
   com a TCL toca pelo degrau mais leve possível, o painel mostra o
   motivo e uma falha de decoder replaneja uma vez sem loop.
4. **Teia e painel completo**: celular como controle ("tocar na TV"),
   sincronização de perfis/config entre aparelhos pareados, mapa de
   aparelhos, permissões por perfil/aparelho, relatórios agregados
   exportáveis e logs sanitizados.
5. **Servidor no Android** (serviço em primeiro plano + mesmo painel) e,
   só se fizer sentido, nuvem de configuração por cima — nunca no lugar
   do local. Binário sem janela só se alguém pedir; o painel é o padrão.

## Riscos e honestidade

- Segundo plano tem custo honesto: no Android, serviço em primeiro
  plano com notificação e algum consumo de bateria; no PC, processo
  residente leve (sem janela, sem renderizar nada) e opção de iniciar
  com o sistema desligável. Painel mostra estado e permite encerrar.
- PC desligado = cliente fino sem servidor. Modo local do app na TV
  continua existindo como reserva; cliente fino é opção, não prisão.
- Transcode queima CPU do PC e pode não acompanhar fonte pesada;
  direct play primeiro, sempre, com aviso quando transcodificar.
- Página em navegador de TV varia muito (WebView velho, foco estranho);
  por isso o APK casca com Media3 é o destino, página é a prova rápida.
- Segurança: token por aparelho, revogável, só rede local, segredo
  (Simkl/AniList/Trakt/TMDB/debrid) nunca sai do servidor. Painel
  admin é superfície sensível: sessão própria, menor privilégio,
  confirmação em ação destrutiva e auditoria local. Cliente fino
  isolado de origem única reduz a superfície da TV, mas não substitui
  autenticação: rede local continua sendo rede compartilhada, e
  HTTP puro nela é legível por quem já está dentro — token curto,
  revogável e sem segredo de conta é o que limita o estrago; HTTPS
  local com certificado próprio é estudo da fase de pareamento, sem
  prometer o que navegador de TV velho não aceita.
- Relatório de usuário pode virar vigilância se nascer errado: por
  isso agregado por padrão, detalhe opt-in por perfil, retenção curta
  configurável, apagar/exportar no painel, infantil sem relatório
  comportamental e nada saindo da casa sem a pessoa mandar.
- AniList: termos proíbem uso em serviço concorrente de tracker — o
  risco já registrado vale igual aqui; servidor é da pessoa, na casa
  dela, mas divulgar como recurso pede a mesma confirmação.

## Fontes

- Seanime: README e docs oficiais (servidor Go + web React, Denshi
  Electron com libmpv, direct play/transcode FFmpeg) —
  https://github.com/5rahim/seanime/blob/main/README.md ·
  https://seanime.app/docs/transcode
- Jellyfin: docs oficiais de transcodificação (direct play/remux/direct
  stream/transcode, perfil de capacidades do cliente), suporte a codecs
  e Quick Connect; cliente Android TV oficial nativo com Media3/ExoPlayer
  e decodificador FFmpeg de reserva —
  https://jellyfin.org/docs/general/post-install/transcoding/ ·
  https://jellyfin.org/docs/general/clients/codec-support/ ·
  https://jellyfin.org/docs/general/server/quick-connect/ ·
  https://github.com/jellyfin/jellyfin-androidtv
