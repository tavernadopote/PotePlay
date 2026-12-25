# Auditoria de codecs, contêineres e dependências internas

Data: 25/12/2026. Princípio do Leandro: o app deve ser
autossuficiente, como um Flatpak — o que dá pra garantir dentro do
pacote fica dentro do pacote, com uso interno tendo prioridade; o
aparelho entra onde só ele pode (decodificação de vídeo por
hardware, tela/HDR, DRM, saída de áudio, câmera, receptor Cast).

## Dentro do pacote, com prioridade de uso interno

### Media3/ExoPlayer 1.11.2 (Android, motor da TV)

- Protocolos: HLS, DASH, SmoothStreaming e RTSP (módulos
  `media3-exoplayer-hls/-dash/-smoothstreaming/-rtsp`; os dois
  últimos entraram nesta auditoria — faltavam).
- Contêineres por extractor interno (`DefaultExtractorsFactory`):
  MP4/M4A/fMP4/MOV, Matroska/WebM, MPEG-TS, MPEG-PS (MPG/MPEG),
  FLV, Ogg, MP3, ADTS/AAC, WAV, AC3, AC4, AMR, FLAC e WebP.
  FLV/MPG/MPEG/F4V/3GP estavam cortados da fila automática por
  engano e foram liberados nesta auditoria.
- Fonte local `file://`/`content://` pelo `DefaultDataSource`
  interno (antes só HTTP era roteado).
- Legendas: SRT, WebVTT, TTML/DFXP e SSA/ASS por parser interno.

### FFmpeg de áudio do pacote (Jellyfin `media3-ffmpeg-decoder`)

- Decodificadores de áudio embutidos: AAC, AAC-LATM, AC3, ALAC,
  DTS (DCA), E-AC3, FLAC, MLP, MP3, PCM A-law/μ-law e TrueHD.
- Na TV fraca ele entra primeiro
  (`EXTENSION_RENDERER_MODE_PREFER`): áudio não depende do decoder
  do aparelho, que já falhou no AAC da TCL. Fora da TV fraca entra
  depois do hardware (`ON`), como reserva.
- Não cobre Opus, Vorbis, MP2, AMR, AC-4, IAMF/MPEG-H nem WMA:
  esses seguem pelo decoder do aparelho quando existe.

### libmpv + FFmpeg completos (media_kit)

- Dentro do pacote em todas as plataformas (Android armeabi-v7a,
  arm64 e x86_64; Linux/Windows/macOS/iOS pelos pacotes
  `media_kit_libs_*`), com FFmpeg ligado estaticamente no Android.
- É o motor do PC/celular e a reserva fora da TV fraca: contêiner
  e codec praticamente universais (AVI, WMV, RM, VOB, Xvid, VC-1,
  Theora, MPEG-2 etc. abrem por ele).
- Na TV fraca ele é recusado de propósito: o frame volta pela CPU
  (`mediacodec-copy`) e congela/reinicia a TCL. Não é falta de
  codec no pacote, é o caminho de apresentação.

### Outras dependências embutidas

- Flutter/material_ui, http, shared_preferences, crypto,
  youtube_explode_dart, dynamic_system_colors, dtorrent_task_v2,
  b_encode_decode: código Dart dentro do pacote.
- mobile_scanner: modelo ML Kit de código de barras embutido
  (`com.google.mlkit:barcode-scanning`, variante bundled; a
  variante via Play Services está desligada) e CameraX no pacote.
  A câmera em si é do aparelho.
- Cast: SDK sender no pacote; o receptor é o aparelho/TV de
  destino, e a descoberta usa o MediaRouter do sistema.

## O que continua dependendo do aparelho

- **Vídeo por hardware**: H.264, HEVC, VP8/VP9, AV1, MPEG-4,
  H.263 e afins decodificam no MediaCodec do aparelho no caminho
  Media3. Não há decodificador de vídeo por software no pacote
  para a TV (AV1/VP9 por software existem como extensão Media3,
  mas pesam demais pra TCL de 1 GB; o teto de capacidade já tira
  da fila automática o que o aparelho não decodifica).
- **HDR/Dolby Vision e tela**: capacidade e apresentação são do
  painel/decoder; o app lê e respeita o teto.
- **Áudio fora do FFmpeg embutido**: Opus, Vorbis, MP2, AMR, AC-4,
  IAMF/MPEG-H e WMA dependem de decoder do aparelho no Media3
  (no libmpv, fora da TV fraca, abrem pelo FFmpeg completo).
- **Contêiner sem extractor Media3**: AVI, WMV/ASF, RM/RMVB, VOB,
  ISO e DivX não abrem na TV fraca; fora dela, o libmpv embutido
  abre. Extractor AVI próprio seria o próximo passo se fonte
  assim aparecer com frequência.
- **DRM**: Widevine/ClearKey/PlayReady são do sistema/aparelho.
- **Saída**: AudioTrack, SurfaceView/GPU, rede e armazenamento
  são do aparelho, como em qualquer app.

## Verificação

- Diagnóstico do app prova na TV: FFmpeg do pacote disponível e
  versão, decodificadores AAC do aparelho em ordem, capacidade de
  mídia (codecs/HDR) e RAM antes/liberado/durante/depois.
- Kotlin novo (SmoothStreaming/RTSP/DefaultDataSource) precisa da
  CI pra compilar: sem SDK Android na VM, a prova é o build.

## Aparelhos antigos

Piso do Android TV, capacidades provadas da TCL, limites da
leitura atual e escada de fallback estão em
`docs/capacidades-android-tv-antiga.md`.
