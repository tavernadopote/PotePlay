# Capacidades de Android TV antiga e fallback

Data: 25/12/2026. Pedido do Leandro: pesquisar o que aparelhos
antigos oferecem para o PotePlay usar quando não dá para trazer
tudo dentro do app, levando aparelhos como a TCL dele em conta.

## Regra principal

Codec com o mesmo nome não significa capacidade igual. A decisão
tem de considerar, juntos: contêiner, codec, perfil, nível,
resolução, fps, bitrate, profundidade de cor, HDR, canais e taxa
do áudio, instâncias simultâneas, RAM livre e caminho de
apresentação. Resolução sozinha não prova que a fonte toca.

O piso da plataforma é referência, não promessa do aparelho. O
que manda é a leitura real do aparelho; sem leitura, o app não
condena a fonte automaticamente.

## Piso conhecido do Android/Android TV

- Android TV deve decodificar MPEG-4 SP, H.264/AVC, H.265/HEVC,
  VP8 e VP9; MPEG-2 é fortemente recomendado. Para H.264, o piso
  de TV inclui 1080p60 Baseline/Main e High Profile Level 4.2.
  Com decoder HEVC de hardware, o piso inclui Main Profile
  Level 4.1 em 1080p60. VP8 e VP9 Profile 0 também têm piso de
  1080p60 quando o decoder correspondente existe.
- Na plataforma Android em geral: AVC Baseline é antigo; AVC Main
  é exigido do decoder em versões mais novas; HEVC existe desde
  Android 5, com Main Level 3 no móvel e Main Level 4.1 no
  Android TV; VP9 desde Android 4.4; AV1 desde Android 10 e
  obrigatório em versões recentes. Isso não garante perfil,
  nível, fps ou bitrate de uma TV específica.
- Áudio de plataforma normalmente inclui AAC/HE-AAC, MP3, FLAC,
  Vorbis, Opus em versões mais novas, AMR e PCM. AC-3, E-AC-3,
  DTS e TrueHD não são piso universal: dependem de licença e do
  fabricante. Por isso o FFmpeg de áudio dentro do pacote é a
  garantia do PotePlay para esses formatos.
- Contêiner de plataforma não é o mesmo que extractor do app. O
  Media3 traz extractors próprios para MP4/M4A/fMP4, Matroska,
  WebM, MPEG-TS/PS, FLV, Ogg e outros; AVI/WMV/RM/VOB/ISO/DivX
  continuam fora do caminho Media3 da TV fraca.

Fontes oficiais consultadas:

- CDD Android TV:
  https://android.googlesource.com/platform/compatibility/cdd/+/6a7d9427bac3349bd04e0d3358be8f8cc484bdb6/2_device-types/2_3_television-reqs.md
- Formatos do Media3/ExoPlayer:
  https://developer.android.com/media/media3/exoplayer/supported-formats
- Capacidades de codec:
  https://developer.android.com/reference/kotlin/android/media/MediaCodecInfo.CodecCapabilities
- Capacidade Media3 por formato:
  https://developer.android.com/reference/androidx/media3/exoplayer/mediacodec/MediaCodecInfo

## O que a TCL do Leandro já provou

Leitura de diagnóstico em 25/12/2026, Android 11, armeabi-v7a,
917 MB de RAM total útil:

- AV1 até 1088p, AVC até 2048p, HEVC até 2048p, VP8 até 2048p,
  VP9 até 1280p, MPEG-2 até 1088p, MPEG-4 até 896p e H.263 até
  576p, além de entradas legadas com teto declarado absurdo
  (32768p), que não deve ser tratado como capacidade real.
- HDR10 e HLG declarados; Dolby Vision não apareceu.
- AAC do aparelho já falhou ao iniciar sob RAM crítica; declarar
  suporte não basta. A política atual tenta hardware do fabricante
  primeiro, depois as demais rotas MediaCodec, e FFmpeg só sem
  MediaCodec.
- RAM livre caiu para 80–152 MB durante tentativas. Com esse
  nível, decoder pode falhar ao nascer mesmo com formato
  suportado. SmartTube/Stremio tocando 1080p provam que o
  hardware consegue; não provam que qualquer fonte progressiva,
  buffer ou composição do PotePlay seja segura.

Conclusão para esta TV: AVC 720p/1080p é capacidade esperada,
mas a fila automática continua conservadora enquanto o caminho
do PotePlay não provar estabilidade. Manual continua existindo,
com aviso quando o risco é alto.

## Leitura que o app já faz

`MainActivity.mediaCapabilities()` enumera decoders regulares do
`MediaCodecList` sem instanciar decoder e devolve também inventário
estruturado por decoder/MIME: nome, canônico/alias,
hardware/software/vendor, limites, perfil, fps, bitrate,
instâncias, adaptive/tunneling/secure e limites de áudio. O Dart usa
isso para rota de codec, teto de fonte separado do teto da tela,
desativar qualidade acima do aparelho e tirar da fila automática
tecnologia sem hardware quando a contenção fraca manda. Opções
avançadas podem desbloquear qualidade manual maior. Famílias vendor
reconhecidas incluem MStar/TCL (`OMX.MS`), MediaTek, Amlogic,
Rockchip, Qualcomm, Exynos, HiSilicon, NVIDIA, Intel, Broadcom,
Realtek, Novatek e Unisoc; vendor novo entra pela flag, sem depender
da lista de nomes.

Diagnóstico completo (25/12/2026): por decoder/MIME, nome,
hardware/software/vendor, perfil/nível, largura/altura
declaradas (teto irreal marcado), fps genérico e em 720p/1080p,
bitrate, instâncias, formatos de cor, adaptive/tunneling/secure
e limites de áudio (canais, taxas, bitrate); tela com modos/
refresh e luminância HDR; aparelho com API, ABIs e RAM
total/livre/low-RAM. É essa leitura que mostra o que falta
trazer dentro do app em vez de presumir o aparelho.

Limites que continuam:

- Declarar capacidade não prova inicializar com a RAM livre do
  momento (AAC da TCL já provou isso).
- Alias OMX/Codec2 e flags aproximadas antes da API 29 exigem
  leitura conservadora: nome nunca vence flag de software.
- Se todos os MediaCodec de áudio falharem em runtime, o FFmpeg em
  modo `ON` não assume sozinho; resgate de runtime ainda é pendência.

## Escada de fallback

1. **Hardware do fabricante:** família vendor conhecida primeiro
   (`OMX.MS` na TCL; MediaTek/Amlogic/Rockchip/Qualcomm/Exynos e
   afins em outras TVs), para AVC/HEVC/VP9/AV1 e AC3/EAC3/AAC/MP3.
2. **Hardware da plataforma:** MediaCodec hardware sem selo vendor.
3. **Software MediaCodec:** fabricante primeiro, plataforma depois.
   Na TV fraca, vídeo software é filtrado; sem hardware, a fonte
   falha nomeada e a fila desce.
4. **FFmpeg do pacote:** só quando não há MediaCodec para o áudio
   (`EXTENSION_RENDERER_MODE_ON`), nunca na frente do hardware.
5. **Degradar a fonte:** menor resolução/bitrate/fps, AVC antes de
   HEVC/AV1/VP9/10-bit dentro do grupo da hierarquia, outra fonte na
   mesma posição. Não trocar para libmpv `mediacodec-copy` na TCL.
6. **Fora da TV fraca:** libmpv/FFmpeg completos do pacote cobrem
   contêineres e codecs que o Media3 não cobre.
7. **Sem caminho seguro:** dizer exatamente o que falta
   (contêiner, codec/perfil, HDR, decoder ou RAM) e oferecer trocar
   fonte/qualidade; nunca fingir suporte.

## Critério de aceite

- Nenhuma fonte automática acima de tela, perfil/nível, fps ou
  bitrate provados do decoder escolhido.
- Falha de inicialização não repete o mesmo decoder/formato em
  loop e entra no diagnóstico com RAM e decoder tentado.
- FFmpeg ausente no APK ou sem carregar muda a política na hora;
  prioridade máxima só para componente presente de verdade.
- Prova final continua sendo aparelho real antigo, não só tabela
  de capacidade ou teste unitário.
