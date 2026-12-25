# PotePlay 0.2.5b

Revisão de correção da 0.2.5, a partir do teste na TV: abrir
episódio voltou a travar (na 0.2.4 o app chegava a fechar ao
abrir mídia), sendo que na 0.2.0 tocava sem travar na mesma TV.

## Player na TV fraca

- **Casa mais leve antes do vídeo:** o peso residente antes de
  abrir o episódio tinha crescido desde a 0.2.0 (carrosséis da
  Home construídos adiante, arte do Detalhe, imagens maiores).
  No modo desempenho, o cache de rolagem horizontal e das
  grades encolheu, o banner da Home e as miniaturas de episódio
  decodificam menores, e a fila de fontes alternativas retida
  durante o vídeo ficou enxuta na TV fraca.
- **Respiro ao arrumar a casa:** ao entrar no player, depois de
  soltar caches e suspender o catálogo, o app espera um instante
  para a memória voltar de verdade antes de o decodificador e o
  buffer alocarem — a disputa entre limpeza e abertura era parte
  do engasgo.
- **Teto de buffer menor na TV fraca:** de 24 para 16 MiB quando
  a RAM livre está apertada. A janela em segundos continua
  folgada; quem manda no peso é o teto em bytes.
- **Áudio AAC com reserva:** o decoder AAC/MP3 continua por
  software primeiro na TV fraca, mas o de hardware volta a ficar
  na lista como reserva. Antes ele era filtrado fora e, com a
  RAM crítica, o decoder de software falhando ao iniciar repetia
  o erro fonte após fonte sem alternativa. Contêiner que o
  player recusa também não se repete mudando só a extensão.
- **Limite pela capacidade real do aparelho:** o app lê os
  decodificadores e o HDR que o aparelho aguenta de verdade.
  Qualidade acima disso nasce desativada nas Configurações e
  fonte automática com codec (HEVC/AV1/VP9) ou HDR/Dolby Vision
  sem suporte nem entra na fila — a lista manual continua
  mostrando tudo. Áudio AC3/EAC3/DTS não é cortado: a extensão
  FFmpeg decodifica por software quando falta hardware.
- **Falha rápida em vez de tela congelada:** na TV fraca, fonte
  que não carrega tenta uma vez e desce para a próxima; erro
  repetido não enche mais o diagnóstico com a mesma linha.
- **Sincronização não compete com o vídeo:** a conferência da
  biblioteca Simkl não nasce durante a reprodução; a cópia local
  segura as telas e a sincronização acontece fora do player,
  sem perder nada.

## Detalhe legível em qualquer capa

- **Mancha única atrás do texto:** título, metadados e sinopse
  ganham uma única mancha larga e suave atrás do bloco inteiro,
  em vez de duas manchas concentradas com sombra densa na letra
  agrupando nas junções de palavras e números. A sombra do
  texto ficou contida e o outdoor continua visível ao redor,
  sem véu sobre o banner inteiro. Vale para TV, computador e
  celular.

## Limites honestos desta versão

- Validação por testes automatizados; a prova final é abrir o
  mesmo episódio na TV fraca e confirmar que não trava nem
  fecha, como acontecia na 0.2.0.
- Transmissão Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.5b-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.5b-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.5b-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.5b-instavel-windows-x64.zip`

Quem já tem a 0.2.5 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.5-instavel...v0.2.5b-instavel
