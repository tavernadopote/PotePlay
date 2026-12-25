# PotePlay 0.2.5c

Revisão de correção da 0.2.5: na TV fraca o vídeo ainda abria
pausado, travando a TV inteira antes de reproduzir. A RAM tem
que ir praticamente toda para o player durante a reprodução.

## Player na TV fraca

- **Catálogo e Detalhe desmontam durante o vídeo:** antes, a
  casa de 1 GB só parava animações e soltava caches — as abas
  do catálogo e a página do Detalhe continuavam montadas sob o
  player, segurando camadas de desenho, imagens vivas e listas
  na RAM enquanto o decodificador tentava nascer. Agora, na TV
  fraca, catálogo e Detalhe saem da árvore durante a
  reprodução e só fica o estado mínimo de retorno (aba atual e
  dados do título). Voltar remonta a tela a partir do cache em
  disco, sem perder login, biblioteca nem configuração.
- **Liberação provada antes do decodificador:** a abertura
  espera o quadro que desmonta o catálogo, solta de novo as
  imagens que só ele segurava e registra no diagnóstico a foto
  "liberado" com a RAM livre depois da arrumação e antes de o
  player alocar — dá para conferir o número, não só a promessa.

- **Áudio por software de verdade na TV fraca:** o decoder
  FFmpeg já vinha no app, mas atrás do decoder do aparelho — e
  quando o AAC do aparelho falhava ao iniciar, o erro encerrava
  a reprodução sem nunca tentar o software. Agora, na TV fraca,
  o FFmpeg decodifica o áudio primeiro (AAC, MP3, AC3, DTS) e o
  decoder do aparelho vira reserva. Tunneling de áudio/vídeo
  desligado explicitamente.

## Limites honestos desta versão

- Validação por testes automatizados; a prova final é abrir o
  mesmo episódio na TV fraca e confirmar que reproduz sem
  travar a TV, como acontecia na 0.2.0. Se falhar, o
  diagnóstico novo mostra a RAM antes, liberado, durante e
  depois.
- Voltar do vídeo na TV fraca remonta catálogo e Detalhe do
  cache: a tela pode levar um instante a mais para redesenhar,
  em troca de a RAM ir para o player.
- Transmissão Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.5c-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.5c-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.5c-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.5c-instavel-windows-x64.zip`

Quem já tem a 0.2.5 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.5b-instavel...v0.2.5c-instavel
