# Player na TV fraca — Arvio, Stremio, Nuvio × PotePlay

Estudo de 22/12/2026, depois do teste do Leandro na TCL (~1 GB de RAM,
armeabi-v7a): fonte 1080p comum, sem 4K, congelando/congestionando o
aparelho na 0.1.6 e fechando o app ao abrir episódio na 0.1.7.
Objetivo: achar o erro estrutural comparando como Arvio, Stremio e
Nuvio tocam vídeo no Android TV, e registrar a proposta de motor
Media3/ExoPlayer. Nada aqui é implementação; é diagnóstico e desenho.

## Veredito curto

O problema principal do PotePlay na TCL **não é resolução, nem só
cache/buffer**. É o caminho do frame:

```text
PotePlay hoje (Flutter + media_kit/libmpv)
rede → FFmpeg/libmpv → MediaCodec (hwdec mediacodec-copy na TV fraca)
     → frame copiado de volta pra RAM da CPU
     → reenviado como textura do Flutter (SurfaceTexture/texture layer)
     → Flutter compõe HUD + vídeo na mesma árvore
```

Na 0.1.6 o `auto-safe` resolvia pra `mediacodec-copy`: cada frame
decodificado volta pra RAM e sobe de novo como textura. Em TV fraca
isso satura um núcleo e congestiona o aparelho inteiro mesmo em
1080p leve — padrão já medido fora do projeto (Chromecast Google TV
com a thread do codec a ~91% de um núcleo e reprodução a ~0,78×) e
relatado em TV box com `mediacodec-copy` (tela verde/lag).

Na 0.1.7 tentamos o zero-copy `mediacodec` dentro do mesmo caminho
Flutter/textura e ele **derrubou o app** na TCL ao abrir episódio,
repetido em outro episódio. Ou seja: na TCL do Leandro, os dois
caminhos do libmpv via textura do Flutter são ruins — um congestiona,
o outro crasha nativo sem tela de erro. A 0.1.8 voltou pro
`mediacodec-copy` seguro com textura 540p/cache curto como contenção,
mas isso é remendo, não arquitetura.

Os três apps de referência evitam esse beco de jeitos diferentes, mas
com o mesmo princípio: **o frame decodificado vai pra uma Surface
nativa do Android, não pra textura composta pela UI**, e/ou existe
motor alternativo quando o caminho principal falha.

## Como cada um toca

### Arvio — Media3 nativo, um motor só

- App Android nativo (Kotlin + Jetpack Compose for TV), não Flutter.
- Player: **ExoPlayer/Media3** no Android (README oficial), com
  extensão FFmpeg para áudio/codecs que o aparelho não decodifica.
- Superfície: `PlayerView` nativo; na TV o vídeo fica em
  `SurfaceView` (o código comenta explicitamente que, na TV, o vídeo
  está numa SurfaceView e ignora alfa de camada — por isso o fade é
  feito com capa por cima). TextureView aparece só em prévias/trailer
  de card, onde transformar/recortar importa mais que eficiência.
- Buffer: `DefaultLoadControl` com **teto em bytes por orçamento de
  memória do aparelho**, não só tempo. Exemplos do código público:
  prévia da Home 2–8 s / 12 MiB; multiview 6–12 s / 10 MiB por player
  (“quatro players dividem um heap só”); live em TV de pouca memória
  com alvo ≤ 32 MiB e janela ≤ 30 s (teste do repo). Trailer 10–30 s
  com alvo vindo do orçamento de memória.
- Controles: TV-first, foco uniforme, foco × seleção separados,
  restauração de foco e redraw barato (ver
  `docs/navegacao-arvio-tv.md`). O HUD não disputa composição com o
  vídeo: vídeo é camada nativa, controles são Compose por cima.

Lição pro PotePlay: motor do sistema (Media3) + SurfaceView +
buffer com teto em bytes conforme RAM. Nada de frame passando pela
UI.

### NuvioTV — Media3 principal + libmpv de reserva, os dois nativos

- App Android TV nativo (Kotlin + Compose for TV).
- **Dois motores lado a lado**: ExoPlayer/Media3 e libmpv
  (`libmpv-android`), escolhidos por arquivo/situação, com troca
  automática em erro e casos como anime/ASS pesado. O libmpv roda
  numa `SurfaceView` própria (`NuvioMpvSurfaceView`), com `hwdec`
  configurável e `vo=gpu`/`gpu-next` nativos — não é textura de
  framework de UI.
- Buffer Media3: `DefaultLoadControl` próprio
  (`BitrateAwareLoadControl` + helper de performance) com alvo em
  bytes ligado ao **orçamento de memória do aparelho**
  (`MemoryBudget`), back-buffer ajustável e perfis por bitrate. O
  modo “performance” opcional é agressivo (alvos grandes, janela
  longa), mas desligado volta ao Media3 padrão — e o teto em bytes
  continua existindo pra heap não explodir em fonte de bitrate alto.
- Controles: profundidade organizada, diálogos de escolha com foco
  inicial/check/cancelar, restauração de foco (ver
  `docs/navegacao-nuvio-stremio-tv.md`). Player pensado pra D-pad
  desde a origem.

Lição pro PotePlay: Media3 como caminho principal na TV e libmpv
como reserva de formato/legenda — mas reserva **nativa em Surface**,
não o caminho de textura que crasha/congestiona na TCL.

### Stremio oficial — libmpv nativo primário + VLC + Media3 de reserva

- O app oficial Android/Android TV não é Flutter; é shell nativo com
  núcleo próprio. As bibliotecas nativas do APK mostram três
  motores: **libmpv primário**, **libVLC** alternativo e
  **Media3/ExoPlayer** (com dav1d pra AV1) como terceiro caminho,
  atrás de uma camada de abstração de player.
- O libmpv deles roda **nativo com Surface** (`vo=gpu`,
  `hwdec=mediacodec`, interop de hardware buffer), não dentro de
  textura de UI. Mesmo assim há bugs de aparelho específico nesse
  caminho (ex.: issue pública de 21/12/2026 com barra verde/crop
  errado em HEVC 4K no Google TV Streamer, onde o ExoPlayer
  renderizava certo) — e é exatamente por isso que existe motor
  alternativo selecionável.
- Controles: poucos destinos/opções, padrões sensatos, D-pad desde a
  origem; contenção em vez de painel de avião (ver
  `docs/navegacao-nuvio-stremio-tv.md`).

Lição pro PotePlay: libmpv em si não é o vilão — **libmpv dentro da
textura do Flutter, numa TV de 1 GB, é**. E nenhum app sério de TV
depende de um caminho só sem reserva.

## Comparação direta

| Eixo | Arvio | NuvioTV | Stremio | PotePlay hoje |
|---|---|---|---|---|
| UI | Kotlin/Compose TV nativo | Kotlin/Compose TV nativo | Shell nativo | Flutter |
| Motor principal | Media3/ExoPlayer | Media3/ExoPlayer | libmpv nativo | libmpv via media_kit |
| Motor reserva | Extensão FFmpeg (áudio) | libmpv em SurfaceView | VLC + Media3 | Nenhum interno (só player externo opcional) |
| Superfície do vídeo | SurfaceView (TV) | SurfaceView/PlayerView nativos | Surface nativa | Textura do Flutter (SurfaceTexture) |
| Hwdec | MediaCodec do sistema via Media3 | MediaCodec via Media3; mpv com hwdec próprio | `hwdec=mediacodec` nativo | TV fraca: `mediacodec-copy` (cópia por frame); zero-copy crashou na TCL |
| Buffer | LoadControl com teto em bytes por RAM | LoadControl com teto em bytes por RAM/bitrate | Cache do motor nativo | Demuxer 16+2 MiB, 20 s, readahead 8 s (já enxuto) |
| HUD/controles | Compose sobre camada nativa, foco TV | Compose TV, diálogos D-pad | Contenção, D-pad | Flutter sobre a textura; travessia explícita da barra de baixo |
| Falha de codec/formato | FFmpeg áudio; erro do Media3 | Troca de motor | Troca de motor | Erro amigável/trocar fonte; crash nativo não tem recuperação |

## O que estamos fazendo de errado

1. **Frame pela UI.** O vídeo é composto pelo Flutter como textura.
   Isso obriga cópia (`mediacodec-copy`) ou interop frágil
   (`mediacodec` zero-copy, que derrubou a TCL). Arvio/Nuvio/Stremio
   entregam o frame a uma Surface nativa e a UI só desenha controles
   por cima.
2. **Um motor só, sem reserva interna.** Quando o caminho libmpv
   falha na TV, não há segundo motor: ou congestiona, ou fecha o
   app. Nuvio e Stremio trocam de motor; Arvio usa o motor do
   sistema, feito pra esse hardware.
3. **Tuning no lugar de arquitetura.** Textura 540p, cache de
   16 MiB, framedrop, escala bilinear, skiploopfilter e teto HLS
   aliviam, mas não removem a cópia por frame. Continuar apertando
   parafuso de cache não resolve congestionamento de decode.
4. **Buffer certo, pelo motivo errado.** Nosso teto de demuxer já é
   pequeno; o gargalo é CPU/cópia e composição, não rede. Fonte
   1080p de ~300 MB congestionar prova que não é bitrate.
5. **HUD disputando frame com o vídeo.** Já mitigado (HUD escondido
   não redesenha, sem animação na TV, capas soltas ao abrir), mas
   enquanto vídeo e UI dividem a mesma composição Flutter, qualquer
   redesenho compete com o frame.

O que **não** é erro: controles. A gramática atual (seta navega, OK
age, voltar recua um nível; barra de baixo com travessia explícita
alcançando Fontes/Áudio/Legendas; voltar 1 esconde a interface,
voltar 2 sai; sem play central na TV) está alinhada ao que Arvio/
Nuvio fazem bem e deve ser preservada em qualquer troca de motor.

## Proposta: Media3 como motor padrão do Android TV

### Desenho

- **Android TV (e Android fraco): Media3/ExoPlayer primário**,
  embutido como **PlatformView nativa com SurfaceView**
  (hybrid composition), controles continuando em Flutter por cima.
  O frame vai do MediaCodec direto pra Surface; o Flutter nunca
  toca no frame.
- **libmpv vira reserva**, não some: formato/codec que o Media3 não
  abrir, ASS/SSA pesado de anime, capítulos/filtros que só o mpv
  tem. Na TV fraca, a reserva continua sendo o caminho seguro atual
  (`mediacodec-copy`, textura 540p) ou player externo — nunca o
  zero-copy que crashou.
- **PC/Linux/Windows e celular forte**: libmpv atual continua
  padrão (provado no PC do Leandro; no celular o caminho atual não
  é o gargalo relatado).
- Troca automática só em erro de abertura/codec, mantendo posição,
  fonte, faixas e progresso — mesmo contrato de fallback que já
  existe entre fontes, agora entre motores. Manual também: opção
  “Motor do player” em Configurações → Player (Automático / Media3 /
  libmpv), sem opção decorativa: cada escolha muda o motor de
  verdade.

### Buffer no Media3 (TV fraca)

`DefaultLoadControl` com teto em bytes, no espírito Arvio/Nuvio:

- VOD TV fraca: janela ~15–30 s, alvo ~24–32 MiB, back-buffer
  curto (0–5 s), começar com ~1–2,5 s, retomar após rebuffer com
  ~2–5 s. `setPrioritizeTimeOverSizeThresholds(false)` pra o teto
  em bytes mandar em fonte de bitrate alto.
- Live TV fraca: janela menor (~12–20 s) e alvo ≤ 24 MiB.
- Aparelho forte: padrão do Media3 ou janela maior configurável.
- Nada de alvo de centenas de MiB na TCL: o modo agressivo do Nuvio
  é opcional e pensado pra aparelho com RAM; aqui o orçamento é
  ~1 GB total.

### Superfície e Flutter

- `SurfaceView` de verdade via PlatformView com **hybrid
  composition** (`PlatformViewLink` + `AndroidViewSurface`). O
  `AndroidView` comum (texture layer/virtual display) recria o
  problema: renderiza pra textura e compõe no Flutter.
- Hybrid composition tem custo conhecido (threads de raster e
  plataforma se fundem, FPS da UI pode cair). Na prática do player
  isso é aceitável: HUD é simples, fica escondido a maior parte do
  tempo e já não redesenha à toa. Precisa ser medido na TCL, não
  assumido.
- Alternativa mais radical, só se a PlatformView não render na TCL:
  tela de player nativa Android (Activity/Fragment com PlayerView)
  chamada do Flutter, devolvendo posição/faixas/erro por canal.
  Mais trabalho, isolamento total do frame. Fica como plano B
  registrado.

### O que o Media3 não cobre sozinho

- **ASS/SSA estilizado** de anime: Media3 não renderiza como o
  libass do mpv. Reserva libmpv ou legenda externa simples.
- **Áudio exótico** (DTS/TrueHD sem decoder do aparelho): extensão
  FFmpeg do Media3 cobre áudio, mas precisa ser compilada/incluída
  — avaliar peso no APK armeabi-v7a antes. Sem ela, reserva libmpv.
- **Normalização de volume, atraso fino, capítulos, velocidade**:
  mapear um a um pro Media3 (AudioProcessor, seek, track selection)
  ou manter só no libmpv e esconder/desabilitar com explicação no
  Media3. Nada de botão que não faz nada.
- **Headers/User-Agent da fonte, HLS/DASH/progressivo, MKV**:
  Media3 cobre (extractors incluem Matroska/WebM/MP4/TS; HLS/DASH
  nativos), mas cada fonte real do Leandro precisa entrar na
  bateria de teste da TCL.

### Ordem de execução sugerida

1. Prova de conceito isolada: PlatformView Media3 + SurfaceView
   tocando uma fonte 1080p na TCL, sem trocar o player oficial.
   Critério: sem congestionar o aparelho, controles respondendo,
   voltar em camadas funcionando.
2. Ponte completa: posição/duração/buffer, play/pausa/seek,
   faixas de áudio/legenda, erro → fallback libmpv na mesma
   posição, progresso salvo igual ao atual.
3. Buffer por orçamento de RAM + opção de motor nas Configurações.
4. Bateria na TCL: episódio 1080p, filme, live, legenda externa,
   troca de fonte, próximo episódio, perfil infantil, voltar.
5. Só então Media3 vira padrão na TV; libmpv segue reserva e padrão
   fora da TV.

## Fontes

- Arvio (repo oficial): https://github.com/ProdigyV21/ARVIO
  (README: Media3 no Android; código: PlayerView/SurfaceView na TV,
  DefaultLoadControl com teto em bytes por memória).
- NuvioTV (repo oficial): https://github.com/NuvioMedia/NuvioTV
  (Media3 + libmpv-android; `BitrateAwareLoadControl`,
  `NuvioMpvSurfaceView`, orçamento de memória).
- Stremio: bibliotecas nativas do APK (libmpv primário, libVLC,
  Media3) e issue pública do player MPV no Android TV:
  https://github.com/Stremio/stremio-bugs/issues/3053
- Cópia por frame no Android/media_kit:
  https://github.com/getmydia/mydia/commit/c9fa1d3acf0aa616ec6d9df23624e79b17807071
  e https://github.com/mpv-android/mpv-android/issues/1088
- Media3, tipos de superfície (SurfaceView preferida):
  https://developer.android.com/media/media3/ui/surface
- Media3, formatos suportados:
  https://developer.android.com/media/media3/exoplayer/supported-formats
- Media3, DefaultLoadControl:
  https://developer.android.com/reference/kotlin/androidx/media3/exoplayer/DefaultLoadControl
- Flutter, Platform Views (texture layer × hybrid composition):
  https://docs.flutter.dev/platform-integration/android/platform-views
- mpv, `vo=mediacodec_embed` e limites:
  https://github.com/mpv-player/mpv/blob/master/DOCS/man/vo.rst

Ressalva: detalhes internos do Stremio oficial vêm das bibliotecas
do APK e de relatos públicos, não de código-fonte aberto do shell;
Arvio e Nuvio foram conferidos no código público. Fluidez real de
qualquer proposta só o teste na TCL do Leandro confirma.
