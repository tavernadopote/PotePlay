# Investigação da reprodução na TV Android — atual × 0.2.0 × outros apps

Data: 25/12/2026 (noite). Pedido do Leandro depois de uma sequência de
falhas de reprodução na TCL: a 0.2.0 tocava 1080p, versões seguintes
travaram, reiniciaram a TV e a 0.2.7 tocou áudio com vídeo preto numa
fonte BXStream. Nada aqui foi publicado; as correções estão acumuladas
para a próxima build. Não pedir para repetir fonte/build que reiniciou
a TV.

## Aparelho e log que mandam na investigação

- TCL Android 11, `armeabi-v7a`, RAM total 917 MB, interface em
  1280×720, decoder AVC de hardware declarado até 1920×1088.
- Antes de abrir o app: cerca de 0,6/0,9 GB usados.
- Log 0.2.7 BXStream: vídeo `?x?`, decoder de vídeo não engajou,
  áudio pelo FFmpeg em modo PREFER, buffer do diagnóstico
  `214s/5MiB` com teto de 10 MiB, RAM 120/917 MB livres e erro
  `IO_NETWORK`.
- Leitura correta do buffer: os 214 s eram a **posição absoluta até
  onde tinha carregado**, não 214 s de folga. O diagnóstico agora
  separa folga à frente de posição carregada.
- `?x?` sozinho não prova ausência de faixa: é `player.videoSize`,
  que só existe depois que o decoder/saída informa o tamanho. O
  diagnóstico novo separa grupo de vídeo, faixa selecionada, decoder,
  primeiro frame, Surface criada/destruída/mudou e `videoSize`.

## Veredito

Leandro está certo: é falha do app, não limitação genérica da TV.
A TV decodifica 1080p em outros apps e decodificou na 0.2.0. O que
quebrou foi o empilhamento de contenções pós-0.2.0, cada uma parecendo
prudente isolada, decidindo a mesma coisa em camadas diferentes:
fila Dart, TrackSelector, buffer, FFmpeg, busca em segundo plano e
retry de rede. O padrão dos players que funcionam é o oposto: um
motor, Surface nativa, hardware primeiro, formato escolhido na
origem, buffer folgado com teto em bytes e erro degradando em
degraus sem trocar para um caminho que a TV não aguenta.

## Paralelo 0.2.0 × 0.2.7 × acumulado atual

| Eixo | 0.2.0 (tocava) | 0.2.7 (falhou) | Acumulado atual |
|---|---|---|---|
| Motor/superfície | Media3 PlatformView híbrida + SurfaceView, HUD Flutter | Igual | Igual; ciclo de vida da Surface agora no diagnóstico |
| TrackSelector | Tamanho adaptativo, bitrate/fps sem teto, exceder permitido | Teto duro tamanho/bitrate 8 Mbps/fps 30 com exceder proibido: podia deselecionar a única faixa de vídeo e sobrar só áudio sem erro | Exceder sempre permitido; bitrate/fps voltam a sem teto como na 0.2.0; tamanho só prefere variante adaptativa |
| Buffer | Livre/4 preso 8–24 MiB, janela até 30 s | 6–10 MiB estrangulava 1080p e parava a carga antes da janela | Fórmula da 0.2.0 restaurada no RamPlan e no nativo |
| Qualidade automática TV fraca | 720p apertado/crítico, 1080p com folga | Teto permanente de 720p escondia a regressão | Volta o desenho da 0.2.0; HEVC/10-bit/HDR/bitrate alto seguem barrados ou no fim da fila |
| FFmpeg de áudio | `ON`: MediaCodec primeiro, FFmpeg só sem decoder | `PREFER`: FFmpeg na frente de todo áudio, disputando CPU/RAM com o vídeo quando a `.so` passou a carregar | Volta `ON`; hardware do fabricante primeiro em vídeo e áudio, software MediaCodec como reserva e FFmpeg só sem MediaCodec |
| Busca de fontes | Termina antes do player | Reprodução rápida buscava o restante durante o vídeo na TV fraca | Fast-start desligado na TV fraca; busca termina antes do player nascer |
| Retry de carga | Padrão Media3 (3) | 1 retry: soluço `IO_NETWORK` virava troca de fonte e recriação de decoder/Surface | Volta 3, como na 0.2.0 |
| Decoder de vídeo | Hardware pela ordem padrão, fallback ligado | Igual, mas fallback podia tentar decoder de vídeo por software se o hardware falhasse | TV fraca filtra `softwareOnly`: sem hardware, a fonte falha nomeada e a fila desce; nunca decode de vídeo por CPU |
| Vídeo preto | Sem vigia: áudio podia tocar sem imagem | Sem vigia na build publicada | Primeiro frame vigiado: tocando 10 s com faixa de vídeo e sem frame = falha nomeada e próxima fonte |
| Presença de faixa | — | Diagnóstico não separava grupo/selecionada | Nativo manda `hasVideoTrack`/`hasSelectedVideoTrack`; vigia não usa mais a lista da UI, que sempre tem o item sintético “auto” |
| Repetição de irmãs | Contêiner recusado pulava irmãs | Decoder/vídeo preto podia repetir extensão+contêiner+qualidade+codec iguais | Assinatura estreita de falha de decoder pula só a irmã igual; outra extensão/qualidade continua tentável |
| Teto de fonte | Sem trava de aparelho; teto por RAM | UI 720p virava teto da fonte mesmo com AVC hardware 1088p; manual 1080p bloqueado | Teto da fonte separado da tela: UI 720p + hardware ≥1080p libera 1080p; decoder software não libera teto |
| Codec do aparelho | Ordem padrão do MediaCodec | FFmpeg PREFER e contenções empilhadas | Inventário estruturado + `CodecPolicy`: hardware vendor conhecido → hardware vendor → hardware plataforma → vendor provável → plataforma → software vendor → software plataforma → FFmpeg só sem MediaCodec |
| Abertura provada | Comando de play aceito | Buffering eterno/áudio sem frame podia não descer | Prova é primeiro frame ou posição avançando; watchdog 25 s VOD/60 s live; vídeo preto acumula 10 s tocando mesmo com faixa deselecionada |
| Falha/fila | Descia sem condenar formato inteiro | Erro repetido podia consumir várias fontes; host morto queimava a fila; cache parcial/morto reusado | Trava de falha + geração da fonte, morta com TTL de 30 min, mesma URL uma tentativa, cooldown de host após 2 falhas de rede/HTTP, cache só completo/fresco/mesmas extensões |
| PlatformView | Uma Surface | Trocar aspecto recriava PlatformView/ExoPlayer; zap/next recriava player | Estrutura de aspecto fixa, reattach reabre na posição, zap reusa PlayerPage/PlatformView; próximo episódio ainda recria rota |
| Casa/RAM | Catálogo mais leve | JSON de até 12 mil títulos na entrada/saída, painel Fontes rebuscava durante vídeo, HUD oculto montado | Base só grava se suja e volta sob demanda, fonte atual preservada, ordenação de Fontes memoizada, HUD TV oculto desmontado, spinner fraco estático, diagnóstico leve/frequência menor |

## Comparação com outros apps

- **SmartTube**: app nativo, um ExoPlayer, SurfaceView direta, formato
  pelo suporte do decoder, buffer médio folgado (30 s, arranque
  2,5 s, retomada 5 s), hardware primeiro, ajustes finos desligados
  por padrão e erro degradando sem trocar de motor. A vantagem que
  não transfere é a escada adaptativa do YouTube; fonte de extensão
  muitas vezes tem uma qualidade só, então a escolha certa é a fonte.
- **Arvio**: Media3 nativo, PlayerView/SurfaceView na TV, FFmpeg para
  áudio e `DefaultLoadControl` com teto em bytes por orçamento de
  memória. Confirma o caminho; não prova tuning para 917 MB.
- **NuvioTV**: Media3 principal e libmpv de reserva, os dois nativos
  em Surface; buffer por orçamento de memória/bitrate. A reserva
  deles não é textura de UI — é exatamente o caminho que o PotePlay
  não pode repetir na TCL.
- **Stremio**: libmpv nativo primário com Surface, VLC e Media3 de
  reserva; hardware ligado e tunneling desligado por padrão porque
  tunneling ajuda alguns aparelhos e quebra outros.
- **Just Player/Jellyfin**: Media3, decoder do dispositivo primeiro,
  FFmpeg principalmente para áudio sem decoder da plataforma;
  prioridade de decoder é escolha, não software universal.

Regra que fica: padrão simples e nativo; ajuste fino é exceção
desligada por padrão, com nome e motivo. Um limitador só, visível:
a fonte escolhida. Contenção mora na casa limpa e na fila de fontes,
não em matar buffer, deselecionar faixa ou decodificar vídeo por CPU.

## Auditorias integradas e soluções acumuladas

### Seleção de fontes

A auditoria comparou o acumulado com `extensions.dart`, `player.dart`
e `settings.dart` da tag pública `v0.2.0-instavel`. A conclusão não foi
“a TV não aguenta”: a seleção tinha ficado restritiva a ponto de a fila
nascer vazia, curta ou com a fonte errada, e três buracos escondiam a
queda: teto pela UI 720p, automático sem filtrar fonte morta/cache
parcial e “abriu” significando apenas comando aceito.

Correções acumuladas: teto de fonte separado; automático filtra
HTTP(S), morta e host em cooldown antes de escolher; cache de fontes só
serve ao automático se completo, com menos de 10 min e mesmas extensões
ligadas; busca fraca com prazo total de 25 s, candidato seguinte quando
o lote só tem P2P/morta/incompatível e desempate pela ordem das
extensões, não pela velocidade de resposta; desconhecida entra no grupo
de idioma; CAM não é desconhecida; AVC 8–12 Mbps vai ao fim do grupo;
pesado por último só dentro do primeiro grupo da hierarquia; HLS/DASH
antes de progressive e arquivo minúsculo suspeito no sinal; HTTP com
`infoHash` é HTTP; magnet/esquema estranho não gasta tentativa
automática; `.ts` não é CAM; 540p/576p são conhecidos; título comum não
vira idioma; legenda externa `Portuguese (Brazil)` casa pt. Loader de
fonte manual continua existindo por decisão anterior, mas respeita o
filtro de qualidade e os tetos. Canal mescla com selo de país/idioma,
resolve no máximo 5 tentativas e erro de rede desce variante antes de
reconectar repetido na mesma.

### Flutter, PlatformView, HUD e RAM

A auditoria de superfície encontrou o defeito estrutural mais grave:
trocar Caber ↔ 16:9 mudava a árvore e recriava PlatformView +
ExoPlayer sem reabrir a fonte; formato salvo aplicado depois do
primeiro build podia fazer isso já na abertura. Também havia zap e
próximo episódio recriando player, JSON da base local na entrada/saída,
painel Fontes buscando extensão durante o vídeo, painel reconstruindo
por tick, HUD oculto montado com spinner animado sobre composição
híbrida, diagnóstico pesado por segundo, timers/escritas durante o
vídeo e ausência de pausa em background.

Correções acumuladas: estrutura Media3 sempre `Center + AspectRatio`;
controller cancela assinatura antiga e reabre a última fonte na posição
se houver reattach; zap de canal reusa o mesmo PlayerPage/PlatformView;
base local só grava se suja e não recarrega na saída; falha ao arrumar
a casa não vaza profundidade nem deixa catálogo preto; entrada atual de
Fontes é preservada e a ordenação do painel é memoizada; episódios usam
`ListView.builder`; HUD TV oculto não fica montado; spinner fraco é
estático; estado nativo leve por tick e diagnóstico completo a cada 5;
progresso salva a cada 15 s; volume só com HUD/painel; diagnóstico sem
overlay grava no máximo a cada 2 min; Home/background pausa e salva,
retorno rearma a vigia; recuperação leve durante o vídeo não marca
playback encerrado nem recarrega base/levanta tetos; foto RAM
pós-restauração entra no relatório. Próximo episódio ainda troca de
rota e a separação completa posição/HUD por `ValueListenable` continua
risco estrutural, não correção fingida.

### Sistema inteligente de codecs do aparelho

Pesquisa e implementação seguem a regra do Leandro: codec do aparelho
primeiro, com prioridade do fabricante; FFmpeg só na ausência. O
nativo enumera inventário estruturado por decoder/MIME (nome,
canônico/alias, hardware/software/vendor, limites, perfil, fps,
bitrate, instâncias, adaptive/tunneling/secure e limites de áudio) e o
Dart espelha a mesma escada para decidir fila/teto antes de tentar.

Escada: hardware de família vendor conhecida (`OMX.MS`/MStar/TCL,
MediaTek, Amlogic, Rockchip, Qualcomm, Exynos, HiSilicon, NVIDIA,
Intel, Broadcom, Realtek, Novatek, Unisoc e afins) → hardware vendor →
hardware plataforma → vendor provável → plataforma → software vendor →
software plataforma → FFmpeg do pacote somente quando não há
MediaCodec para o áudio. Nome nunca vence flag: vendor marcado
software continua software. Variantes secure/tunneled/low-latency são
rebaixadas quando não pedidas; alias OMX/Codec2 é deduplicado; na TV
fraca, vídeo software é filtrado e, sem hardware, a fonte falha
nomeada para a fila descer. AVC, HEVC, VP9, AV1, AC3, EAC3, AAC e MP3
seguem a mesma regra. O diagnóstico lista a escada AVC/HEVC/VP9/AV1/
AAC/AC3/EAC3/DTS/TrueHD e separa heap usado/máximo, PSS, viewId e
criações de PlatformView.

Limite honesto: `EXTENSION_RENDERER_MODE_ON` cobre ausência/formato
não suportado; se todos os decoders MediaCodec de áudio falharem na
inicialização em runtime, o FFmpeg não assume automaticamente. Resgate
de runtime recriando o player uma vez com FFmpeg preferido só para
aquele codec/fonte ainda não foi implementado. Também falta memória de
decoder específico que falhou para rebaixá-lo na sessão.

### Validação local desta leva

- `flutter analyze` nos arquivos Dart tocados principais
  (`device`, `extensions`, `player`, `main`, `channels`, `local_base`,
  `ram_brain`, `memory_house`): sem issues nas rodadas executadas.
- Testes estreitos executados: `investigacao_tv_027_test.dart`,
  `player_regressao_025b_test.dart`, `performance_mode_test.dart` e
  `leva_0058_test.dart`: **57 testes passaram**.
- Kotlin (`CodecPolicy.kt`, inventário em `MainActivity.kt`,
  `Media3PlayerView.kt`) **não foi compilado localmente**; a prova
  continua sendo a CI. Nada foi publicado nesta investigação.

## Riscos que continuam abertos (sem fingir prova)

1. **Prova na TCL ainda falta.** Nenhuma correção acumulada está
   provada no aparelho. Prova segura: fonte comum diferente das que
   reiniciaram, primeiro 720p e depois 1080p AVC comum, conferindo no
   diagnóstico decoder de hardware, primeiro frame sim, faixa
   selecionada, Surface válida/criada e RAM liberada.
2. **Version skew Media3 × FFmpeg.** Core 1.11.2 com Jellyfin FFmpeg
   `1.9.0+1`, compilado contra Media3 1.9.0. Já era assim na 0.2.0 e
   o FFmpeg decodificou na TCL, então não é a causa da regressão;
   mas a extensão usa API instável e é descoberta por reflexão, logo
   o risco é falha silenciosa futura. Não fazer downgrade cego para
   1.9.0: médio prazo é compilar a extensão contra a mesma versão do
   core ou usar distribuição com versões casadas.
3. **Flutter/hybrid composition.** Outros apps não têm essa camada.
   A casa cheia desmonta catálogo/Detalhe e o HUD é simples, mas se
   ainda houver congelamento com o caminho Media3 igual ao da 0.2.0,
   o próximo degrau é medir uma tela de player nativa sem Flutter
   durante a reprodução — sem trocar o player oficial às cegas.
4. **HLS com metadado mentiroso.** Chunkless preparation é o padrão e
   acelera usando o playlist; playlist que declara codec/resolução
   errados pode induzir seleção ruim. Não desligar globalmente sem
   medir: se um HLS específico der `?x?`/preto, o A/B é desligar só
   nele e comparar tracks/decoder/tempo de início.
5. **Estrutural restante**: próximo episódio ainda recria rota/player;
   painel/HUD ainda podem reconstruir a página em tick visível;
   Sources/Chapters não estão totalmente em builder; resgate FFmpeg
   após falha runtime de todos os MediaCodec e demérito de decoder
   específico ainda não existem; hierarquia efetiva salva ainda não
   aparece no diagnóstico.
6. **Não mudar**: FFmpeg `PREFER` como padrão, decoder de vídeo por
   software 1080p, TextureView definitivo, tunneling ligado por
   padrão, buffer gigante copiado de aparelho de 2 GB, trocar a pilha
   HTTP esperando corrigir decoder que não engaja.

## Fontes públicas consultadas

- Media3, tipos de superfície: https://developer.android.com/media/media3/ui/surface
- Media3 FFmpeg: https://github.com/androidx/media/tree/release/libraries/decoder_ffmpeg
- Media3 `MediaCodecInfo`: https://developer.android.com/reference/androidx/media3/exoplayer/mediacodec/MediaCodecInfo
- Media3 `MediaCodecSelector`: https://developer.android.com/reference/androidx/media3/exoplayer/mediacodec/MediaCodecSelector
- Media3 `DefaultRenderersFactory`: https://developer.android.com/reference/kotlin/androidx/media3/exoplayer/DefaultRenderersFactory
- CDD Android TV: https://android.googlesource.com/platform/compatibility/cdd/+/6a7d9427bac3349bd04e0d3358be8f8cc484bdb6/2_device-types/2_3_television-reqs.md
- Jellyfin FFmpeg no Maven Central: https://central.sonatype.com/artifact/org.jellyfin.media3/media3-ffmpeg-decoder
- SmartTube: https://github.com/yuliskov/smarttube
- Arvio: https://github.com/ProdigyV21/ARVIO
- Just Player: https://github.com/moneytoo/Player
- Stremio Android TV: https://blog.stremio.com/stremio-for-android-tv-now-in-google-play-store/
- Estudos internos anteriores: `docs/player-smarttube-combinacao.md`
  e `docs/player-arvio-stremio-nuvio-media3.md`.
