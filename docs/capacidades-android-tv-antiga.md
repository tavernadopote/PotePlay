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
- AAC do aparelho: `c2.android.aac.decoder` por software. Ele já
  falhou ao iniciar sob RAM crítica; declarar suporte não basta.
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
`MediaCodecList` sem instanciar decoder. Resumo pra decisão:
maior altura declarada por MIME de vídeo, MIMEs de áudio, tipos
HDR do display e resolução física máxima. O Dart usa isso para
teto padrão pela tela/decoder, desativar qualidade acima do
aparelho e tirar da fila automática tecnologia sem suporte.
Opções avançadas podem desbloquear qualidade manual maior.

Diagnóstico completo (25/12/2026): por decoder/MIME, nome,
hardware/software/vendor, perfil/nível, largura/altura
declaradas (teto irreal marcado), fps genérico e em 720p/1080p,
bitrate, instâncias, formatos de cor, adaptive/tunneling/secure
e limites de áudio (canais, taxas, bitrate); tela com modos/
refresh e luminância HDR; aparelho com API, ABIs e RAM
total/livre/low-RAM. É essa leitura que mostra o que falta
trazer dentro do app em vez de presumir o aparelho.

Limites que continuam:

- Maior altura por MIME mistura decoders diferentes; o detalhe
  por decoder é que separa quem aguenta o quê.
- Declarar capacidade não prova inicializar com a RAM livre do
  momento (AAC da TCL já provou isso).

## Escada de fallback

1. **Dentro do app primeiro:** extractor Media3 e FFmpeg de áudio
   do pacote quando ele realmente carregou.
2. **Vídeo pelo aparelho:** MediaCodec de hardware com SurfaceView
   direta; sem copiar frame pela CPU na TV fraca.
3. **Áudio pelo aparelho:** só como reserva quando o FFmpeg do
   pacote não existe/carregou ou não cobre o codec. Se o decoder
   do aparelho já falhou naquele formato, marcar a assinatura e
   não repetir em loop.
4. **Degradar a fonte:** menor resolução/bitrate/fps, AVC antes
   de HEVC/AV1/VP9/10-bit na TV fraca, outra fonte na mesma
   posição. Não trocar para libmpv `mediacodec-copy` na TCL.
5. **Fora da TV fraca:** libmpv/FFmpeg completos do pacote cobrem
   contêineres e codecs que o Media3 não cobre.
6. **Sem caminho seguro:** dizer exatamente o que falta
   (contêiner, codec/perfil, HDR, decoder ou RAM) e oferecer
   trocar fonte/qualidade; nunca fingir suporte.

## Critério de aceite

- Nenhuma fonte automática acima de tela, perfil/nível, fps ou
  bitrate provados do decoder escolhido.
- Falha de inicialização não repete o mesmo decoder/formato em
  loop e entra no diagnóstico com RAM e decoder tentado.
- FFmpeg ausente no APK ou sem carregar muda a política na hora;
  prioridade máxima só para componente presente de verdade.
- Prova final continua sendo aparelho real antigo, não só tabela
  de capacidade ou teste unitário.
