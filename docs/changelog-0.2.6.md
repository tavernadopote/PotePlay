# PotePlay 0.2.6

Correções acumuladas depois da 0.2.5c: diálogo de continuar na
TV, degradê do outdoor e mancha de leitura do Detalhe.

## Correções

- **Player da TV fraca mais seguro:** reproduzir anime chegou
  a reiniciar a TV na 0.2.5c. A fila automática da TV fraca
  agora tem teto de 720p sempre (1080p só por escolha manual
  na lista de Fontes), prefere fonte AVC/H.264 antes de
  HEVC/AV1/10-bit, limita bitrate e quadros por segundo da
  variante adaptativa e reduz o teto de buffer. É contenção
  de segurança: menos peso de decodificador e RAM na abertura.

- **RAM é da tela atual na TV fraca:** trocar de aba desmonta
  a tela anterior, abrir o Detalhe desmonta o catálogo atrás
  dele e entrar no player solta também as listas de fontes
  retidas. Antes de o decodificador nascer, a abertura espera
  a RAM livre subir até a meta de 220 MB (com teto de espera)
  e o diagnóstico mostra o número alcançado contra a meta.
- **Diálogo "Continuar de onde parou?" toma a navegação na
  TV:** antes ele abria sem destaque e o controle continuava
  navegando nos botões atrás dele, então não dava para
  continuar o episódio. Agora o botão Continuar nasce focado
  e destacado, as setas alternam entre Continuar e Começar do
  início sem escapar para trás do diálogo, e voltar sai do
  player.
- **Degradê inferior do outdoor sempre fecha no fundo do
  tema:** dependendo da mídia, a parte de baixo da arte
  terminava seca, sem degradê — a faixa larga do AniList
  acabava antes do fim da área do outdoor. Na TV a arte agora
  cobre a área inteira em qualquer formato (fanart 16:9 ou
  faixa do AniList) e o degradê dissolve a borda inferior no
  fundo do tema, sem corte.
- **Mancha de leitura cobre o texto inteiro:** a mancha atrás
  de título, informações rápidas e sinopse morria antes das
  pontas de sinopses longas. Virou um retângulo borrado
  uniforme, cobrindo o bloco de texto de ponta a ponta e
  dissolvendo só fora dele, com a sombra da letra contida.
- **Outdoor da TV mais nítido:** a arte de fundo busca a
  fanart cheia em vez da miniatura de 320px esticada na tela
  grande, com decodificação limitada para não pesar na RAM e
  liberada ao entrar no player.

## Limites honestos desta versão

- Validação por testes automatizados; a prova final é na TV:
  abrir episódio com progresso salvo e conferir o Continuar
  destacado, e abrir títulos com arte clara e faixa do
  AniList conferindo degradê e leitura da sinopse.
- Transmissão Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.6-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.6-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.6-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.6-instavel-windows-x64.zip`

Quem já tem a 0.2.5 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.5c-instavel...v0.2.6-instavel
