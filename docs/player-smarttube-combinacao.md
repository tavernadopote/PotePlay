# SmartTube na TV fraca — a combinação, não o macete

Estudo de 22/12/2026 a pedido do Leandro, depois da 0.1.12
travar na TCL dele (áudio andando, imagem congelada, TV
reiniciando ao sair) e do diagnóstico mostrar reserva libmpv
com `mediacodec-copy`, 607 frames descartados e avsync 15,5.

Pergunta dele: o SmartTube roda 1080p liso na mesma TV; o que
ele usa e o que ele **deixa de usar** numa reprodução? Os
estudos anteriores olharam ferramentas de otimização isoladas;
faltava a combinação — ter uma coisa e não ter outra.

Fontes: código do repositório `yuliskov/SmartTube` (arquivos
citados abaixo) e o código atual do PotePlay. Nada aqui foi
implementado ainda; é a base da auditoria A/B da fila.

## Conclusão curta

O SmartTube não é leve por um truque. Ele é leve porque quase
tudo conspira a favor ao mesmo tempo:

1. **Um motor só, nativo** — ExoPlayer (fork antigo
   `exoplayer-amzn-2.10.6`) dentro de app Android TV nativo
   (Java/Leanback). Não há Flutter, não há segundo player de
   reserva, não há textura copiando frame pra RAM.
2. **Superfície direta por padrão** — `SurfaceView` é o caminho
   normal; `TextureView` só entra por ajuste manual, rotação ou
   Android muito antigo (padrão ligado só até SDK 19, em
   `PlayerTweaksData`). O frame vai do decoder de hardware pra
   tela sem passar pela composição da interface.
3. **Formato escolhido pelo que o decoder aguenta** — o preset
   padrão nasce do suporte real do aparelho (VP9 1080p/2160p
   detectado; sem suporte, cai pra AVC 720p30; ver
   `PlayerData.getDefaultVideoFormat` e `FormatItem`), e formato
   sem suporte de decoder é escondido da seleção
   (`Utils.isFormatSupported`, `TrackSelectorManager`). A
   resolução certa é escolhida **na origem**, antes de tocar —
   o princípio que o Leandro apontou.
4. **Buffer folgado, não estrangulado** — padrão "médio":
   30 s mínimo/máximo, começa com 2,5 s e retoma com 5 s, sem
   teto em bytes nesse nível (`ExoPlayerInitializer` +
   `PlayerData`, padrão `BUFFER_MEDIUM`). Buffer alto guarda
   back buffer; o maior limita em RAM/18 (≈51 MB numa TV de
   917 MB). Ou seja: ele prefere gastar um pouco de RAM a ficar
   rebufferizando.
5. **Hardware primeiro, software só de reserva** — renderers de
   extensão ligados em modo `ON` (depois dos de hardware, não
   antes), forçar decoder por software é ajuste desligado por
   padrão, playback tunelado desligado, preferir AVC sobre VP9
   desligado (`CustomOverridesRenderersFactory`,
   `PlayerTweaksData`).
6. **Ajuste fino existe, mas nasce desligado** — o SmartTube tem
   dezenas de tweaks (correção de frame drop por marca, vsync,
   sincronia de áudio, etc.), quase todos `false` por padrão.
   Renderer customizado de áudio/vídeo só entra se o ajuste
   correspondente estiver ligado; desligado, o caminho é o
   renderer padrão, sem cálculo extra por frame. É o oposto de
   empilhar macete: o padrão é o caminho simples, o macete é
   exceção opt-in pra aparelho específico.
7. **Erro degrada em degraus, sem trocar de motor** — no erro, a
   correção automática troca a fonte de dados, depois reduz o
   buffer pra médio, depois baixa a qualidade
   (`ErrorFixerController`). Não existe "caiu pra outro player
   que copia frame por CPU".

## A vantagem que não transfere sozinha

Parte da leveza não é do app, é da fonte: o YouTube entrega
escada adaptativa segmentada (DASH/SABR), vídeo e áudio
separados, codecs previsíveis e várias resoluções do mesmo
vídeo. O SmartTube só precisa escolher o degrau certo.

O PotePlay recebe fonte de extensão: arquivo progressivo ou
HLS, container/codec variado, muitas vezes uma qualidade só,
sem degrau menor pra descer. Copiar o buffer e a superfície do
SmartTube ajuda; não cria a escada que a fonte não tem. Por
isso a escolha natural de resolução no PotePlay é escolher a
**fonte** certa (720p/1080p que a TV aguenta) antes de abrir,
e não tentar consertar depois com limite escondido.

## O que o PotePlay empilha hoje (o contraste)

Na TV, uma reprodução pode atravessar tudo isto ao mesmo tempo:

- Flutter com PlatformView de composição híbrida sobre a
  `SurfaceView` do Media3 (a interface e o vídeo disputam a
  mesma composição; o SmartTube não tem essa camada);
- teto de fonte/qualidade automática **e** teto do
  TrackSelector (1080p/30fps, 8–12 Mbps) — dois limitadores
  decidindo a mesma coisa;
- buffer apertado em duas dimensões ao mesmo tempo: janela
  10–15 s **e** teto de 12 MiB priorizando tamanho sobre tempo,
  zero back buffer (o SmartTube padrão usa 30 s sem teto em
  bytes);
- áudio AAC/MP3 forçado por software na TV fraca;
- fallback de decoder, vigia de travamento, troca de fonte e
  troca de motor — e o motor de reserva na TV é libmpv com
  `mediacodec-copy`, o caminho que copia cada frame pra RAM e
  que o diagnóstico da 0.1.12 provou ser onde a reprodução
  dele foi parar;
- ticker de estado, HUD, progresso, pular abertura e painéis
  por cima do vídeo.

Nenhum item sozinho é absurdo. O problema é a combinação sem
prova individual — exatamente a analogia do Leandro com mods
de otimização de Minecraft que não se conversam.

## Hipóteses ordenadas pra auditoria

1. **Reserva libmpv/`mediacodec-copy` é o estrangulamento
   provado** — foi onde a 0.1.12 tocou. Antes de qualquer
   outro ajuste: descobrir por que o Media3 desistiu (erro de
   decoder de áudio? de vídeo? de fonte?) e impedir que a TV
   fraca caia num caminho que ela não aguenta. Se o Media3 não
   tocar, trocar de fonte/qualidade é melhor que trocar pra
   cópia por CPU.
2. **Composição híbrida do Flutter** — mesmo com SurfaceView,
   a PlatformView híbrida junta raster/plataforma. O teste
   definitivo é uma tela de player nativa Android (Activity
   própria, sem Flutter por cima durante a reprodução), como o
   desenho do cliente fino já prevê.
3. **Buffer apertado demais** — 12 MiB com prioridade pra
   tamanho pode rebufferizar e descartar frame em fonte
   1080p de bitrate alto. O padrão do SmartTube sugere testar
   janela maior (30 s) e teto em bytes mais folgado ou só por
   tempo, medindo RAM em vez de chutar.
4. **Limitador duplicado** — teto de fonte + teto de
   TrackSelector + teto de fps/bitrate podem rejeitar a faixa
   boa e forçar caminho pior. Um limitador só, visível:
   resolução escolhida na fonte.
5. **Áudio por software** — barato, mas é CPU a mais numa TV
   saturada; testar hardware de volta se o erro original de
   AAC não se repetir com o restante simplificado.

## Experimento A/B proposto (um degrau por vez)

Mesma TV, mesmo episódio/fonte 1080p que travou, medindo
arranque, frames descartados, avsync, buffer, RAM e se
reinicia ao sair. Não pedir pro Leandro repetir a 0.1.12 como
está; cada degrau é build de teste nova.

- **A — base honesta:** Media3 sozinho na TV, sem cair pra
  libmpv (erro mostra e oferece outra fonte/qualidade).
  Prova se o motor certo aguenta quando não desiste.
- **B — buffer estilo SmartTube:** janela 30 s, sem teto em
  bytes apertado (ou teto por RAM bem mais folgado), resto
  igual. Prova se o estrangulamento era buffer.
- **C — um limitador só:** tirar teto de bitrate/fps do
  TrackSelector, manter escolha de resolução na fonte.
- **D — áudio hardware de volta**, se A–C estiverem estáveis.
- **E — tela nativa sem Flutter** durante a reprodução, se
  ainda houver congelamento com A–D.

Critério de aceite: episódio inteiro sem congelar, sem
reiniciar ao sair, frames descartados perto de zero. O que
não provar ganho sai do caminho — otimização que fica é a que
mediu melhor, não a que parece esperta.

## Regra que fica

Padrão simples e nativo; ajuste fino é exceção desligada por
padrão, pra aparelho específico, com nome e motivo. Um motor
na TV, formato/resolução escolhidos na origem pelo que o
decoder aguenta, buffer folgado medido, erro degradando em
degraus (fonte → qualidade → buffer) antes de qualquer troca
de motor. Se alguma peça do SmartTube for adotada, entra nos
créditos do app e do README, como as outras inspirações.
