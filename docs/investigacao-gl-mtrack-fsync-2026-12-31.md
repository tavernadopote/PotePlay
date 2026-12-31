# GL mtrack 206 MB + fsync — investigação no código (2026-12-31)

Contexto: medição ao vivo do Antigravity por ADB na TCL real
(917 MB, build #196): `GL mtrack` 206 MB mesmo após o áudio parar,
PSS 296–313 MB, 84–88 MB em swap, 95,92% dos frames com travada,
GPU Mali-G31 a 7 ms/frame, >120 fsyncs do `FlutterSharedPreferences.xml`
travando 512 ms–2.048 ms, duas SurfaceView simultâneas e
CastWebContentsActivity viva atrás do app. Pergunta: os 206 MB nascem
na abertura do app ou só ao abrir o vídeo (e vazam ao sair)?

## O que o código diz

### Impeller: ligado, sem interruptor
- `AndroidManifest.xml` não tem meta-data `io.flutter.embedding.android.EnableImpeller`
  → Impeller é o padrão (CI fixa Flutter 3.50.3; nessa geração o
  Impeller GLES é o caminho no Android e o Skia saiu de cena).
- Ou seja: "desligar o Impeller pra testar" pode nem existir mais
  nessa versão — confirmar na doc da 3.50.3 antes de prometer o A/B.
  Se não der pra desligar, o A/B vira: reduzir superfícies/texturas
  que o Impeller mantém vivas (abaixo).

### Cache de imagens NÃO explica 206 MB
- `ram_brain.dart`: TV fraca normal = 24 imagens / 4 MiB; apertado
  16/3 MiB; crítico 8/2 MiB. Pôster decodifica a 185px sob pressão.
- Casa de 1 GB já corta pra 8 imagens/2 MiB tocando vídeo
  (`main.dart` ~1393) e limpa cache na troca de tela (~38042).
- Logo: 206 MB de GL não é pôster guardado. Suspeitos reais, em ordem:
  1. **Texturas/superfícies do próprio Impeller GLES** na Mali-G31
     (atlas de glifos, superfícies de composição, buffers da janela
     1280×720 em múltiplas cópias).
  2. **Composição híbrida do player**: `initSurfaceAndroidView`
     (`media3_player.dart:730`) — cada PlatformView híbrida soma
     buffers; a medição viu **duas SurfaceView** vivas. Se a segunda
     é resíduo de abertura anterior (próximo episódio recria
     player/PlatformView — risco já registrado), é vazamento de
     superfície, e explicaria GL alto **depois** do áudio parar.
  3. **Backdrop/hero em resolução alta** virando textura cheia
     (cacheWidth só aparece em 29 lugares; conferir decode do
     backdrop do Detalhe/Home na TV).
  4. **Blur de vidro**: orçamento de 2 BackdropFilter por tela e
     fallback sem blur em TV fraca (`glass.dart`) — improvável como
     causa principal na TCL, mas cada blur vivo é superfície extra.

### fsync: escrita pequena e frequente no arquivo inteiro
- `SharedPreferences` no Android reescreve o XML inteiro + fsync a
  cada `set*`. O app grava muito e picado:
  - Progresso do player a cada **15 s** (`player.dart:3224`), e cada
    save são **3 escritas** (posição, `_at`, duração) = 3 fsyncs do
    arquivo inteiro, durante o vídeo, na flash lenta da TV.
  - Diagnóstico salvo em prefs (`saveLastDiagnostic`), throttle de
    2 min — texto grande no mesmo XML.
  - Cada setter de `settings.dart` (33 pontos de escrita) grava na
    hora; pareamento anime guarda mapa de até 2.000 pares no mesmo
    arquivo; histórico, aspectos de pôster, uso de fileiras idem.
- Resultado: XML grande + escrita frequente = os >120 fsyncs de
  0,5–2 s medidos. Isso trava a main thread junto com o GC.

## Correções que dá pra fazer sem a TV (próxima leva)
1. **Progresso fora do SharedPreferences** (arquivo próprio pequeno,
   escrita com debounce, sem fsync por save; ou 1 escrita só a cada
   30–60 s + no pause/sair). Idem diagnóstico: arquivo, não prefs.
2. **Agrupar escritas de prefs**: setter marca sujo, grava em lote
   com debounce curto; nada de 3 set* seguidos pro mesmo fato.
3. **Tirar mapa grande de prefs** (pareamento 2.000 pares) pra
   arquivo próprio — encolhe o XML que cada fsync reescreve.
4. **Uma SurfaceView só**: garantir dispose da PlatformView antiga
   antes de criar a do próximo episódio/fonte; diagnóstico contar
   SurfaceViews vivas.
5. **Backdrop com teto de decode na TV** (largura da tela, nunca
   original).

## Medição que separa abertura × vídeo (precisa da TV livre)
Quem tem ADB na TCL é o Antigravity (ou o Leandro liberando);
desta VM não há acesso à TV. Roteiro de 1 minuto, só leitura,
`dumpsys meminfo <pacote>` em 4 momentos:
1. App recém-aberto, parado na Home (sem abrir Detalhe).
2. Depois de navegar Home→Descobrir→Detalhe e voltar.
3. Vídeo 1080p tocando há 1 min.
4. Saiu do vídeo, de volta ao catálogo, esperar 30 s.
Se (1) já vier ~200 MB de GL → nasce na abertura (Impeller/
superfícies da UI). Se só (3) sobe e (4) não desce → vazamento de
superfície do player. Comparar também com o CastWebContentsActivity
fechado, pra não medir resíduo de outro app/processo.
