# PotePlay 0.2.7

Leva acumulada depois da 0.2.6: escala de interface de
verdade, dock menor sem conflitar com o topo das telas,
dependências de mídia dentro do pacote, diagnóstico
completo do aparelho, canais mesclados, torrent sob demanda,
sinopse e hero sem faixa escura, colar com clique direito e
pareamento celular com PC mais confiável.

## Correções e melhorias

- **Escala da interface verdadeira:** a escala só mudava o
  texto; agora é densidade da interface inteira. Em 80% cabe
  mais conteúdo com tudo menor, como se a tela ganhasse
  espaço; em 150% tudo cresce junto — dock, botões, cards,
  campos, texto e pontos de quebra de layout.
- **Dock flutuante menor e sem conflito com o topo:** a ilha
  consumia faixa demais da parte superior e nascia por cima
  da busca e dos ícones de Configurações e outras telas.
  Agora ela é menor na base (flutuante ou fixada) e os
  elementos fixos de topo se reposicionam sozinhos para fora
  dela em qualquer posição, sem espaço dedicado atrás: o
  conteúdo rolável continua passando por baixo da ilha.
- **HEVC vai pro fim da fila, não pra fora:** na TV fraca, a
  fila automática excluía fonte HEVC/10-bit de alto risco
  mesmo quando o aparelho tem o decodificador. Agora ela
  fica por último nas tentativas; fora do automático só sem
  decodificador no aparelho, com HDR, 50/60 fps, bitrate
  alto ou acima do teto de resolução.
- **FFmpeg de áudio provado dentro de cada APK:** na TCL o
  diagnóstico mostrou o FFmpeg do pacote indisponível e o
  áudio caía no decodificador do aparelho. As bibliotecas
  agora são extraídas na instalação (sem depender de carga
  direta do APK em TV antiga) e a publicação falha se algum
  APK não tiver a biblioteca da sua arquitetura.
- **Mais formatos dentro do pacote:** SmoothStreaming e
  RTSP entraram, fonte local toca pelo mesmo caminho das
  outras, e contêineres com extrator interno (FLV, MPG,
  MPEG, F4V, 3GP) voltaram à fila automática. O princípio é
  o app trazer o que precisa, como um pacote autossuficiente;
  vídeo por hardware e HDR continuam sendo do aparelho.
- **Teto de resolução do aparelho com desbloqueio avançado:**
  sem opções avançadas, a reprodução limita pela resolução
  da tela e do decodificador; ligando o avançado, a pessoa
  pode liberar qualidade maior na mão, sem apagar a
  preferência salva.
- **Cérebro de RAM recalcula depois da limpeza:** o plano de
  buffer e qualidade nascia da leitura de RAM antes de soltar
  a tela anterior. Agora ele usa a leitura depois da limpeza,
  então o número que manda é o real na hora de abrir o vídeo.
- **Diagnóstico completo do aparelho:** o diagnóstico
  copiável lista cada decodificador (nome, hardware ou
  software, perfil e nível, resolução, quadros por segundo,
  bitrate, instâncias, cor), limites de áudio, modos da tela
  e HDR, versão do Android, arquiteturas e RAM. É com esses
  dados que se decide o que falta trazer dentro do app para
  aparelhos antigos e novos.

- **Canais mesclados por variante:** o mesmo canal em
  qualidades, codecs ou fontes diferentes vira um canal só na
  lista, com as variantes na fila de tentativa — se a primeira
  fonte cair, o player desce para a próxima do mesmo canal
  sozinho. Resolução acima do teto do aparelho fica fora da
  fila e canal só com variante acima do teto some da lista
  sem opções avançadas; avançado ligado libera na mão.
  Categorias equivalentes também mesclam, e a categoria
  Todos limpa o filtro de fonte.
- **Torrent/P2P sob demanda, com modo desligado:** modos
  Desligado, Debrid, Servidor na rede e Neste aparelho;
  padrão neste aparelho fora da TV e debrid em TV, nenhum
  motor residente parado, automático nunca escolhe P2P e
  perfil infantil sem P2P. Escolher fonte P2P em aparelho
  fraco abre popup com RAM livre, onde o trabalho acontece
  e riscos de privacidade, com Cancelar focado. Limites
  ganham Ilimitado seguro no tamanho máximo, com teto
  efetivo em aparelho fraco sem opções avançadas.
- **Sinopse do Detalhe sem caixa e sem sombra na letra:** a
  sinopse subiu para o bloco de título e informações, direta
  sobre o degradê do outdoor, alinhada à esquerda; a sombra
  que criava manchinhas nas palavras saiu e o contraste fica
  por conta do degradê e da mancha uniforme.
- **Degradê do hero da Home por zonas:** a faixa escura que
  cobria metade do outdoor virou curva suave — transparente
  em cima, leve no título, mais forte nos botões e fechando
  na base, com o outdoor visível.
- **Colar com clique direito em qualquer campo:** campo
  editável sempre oferece Colar no menu de contexto, mesmo
  sem foco prévio; campo oculto de token, senha ou PIN só
  oferece Colar, nunca copiar o segredo.
- **Pareamento celular com PC mais confiável:** o QR leva
  até cinco endereços da rede local ranqueados, o celular
  tenta todos e fixa o que respondeu, e timeout vira
  diagnóstico amigável com endereços tentados, sem exceção
  crua na tela.

- **Assistir automático em qualquer aparelho:** clique,
  toque ou OK no episódio e o botão Assistir/Continuar
  seguem a opção — ligada reproduz direto pela regra das
  configurações, desligada abre a folha de Fontes.
- **Outdoor do Detalhe sem corte da faixa AniList:** a
  faixa larga da AniList não substitui mais a arte 16:9 que
  já estava na tela; sem arte nenhuma, ela cobre a caixa
  inteira e o degradê fecha sem borda seca.
- **Atalhos do player por contexto:** clique duplo sobre o
  HUD não alterna tela cheia, painel ou pergunta aberta
  bloqueia atalho atrás, e as setas do teclado no PC buscam
  com o HUD aberto ou fechado. Na TV, HUD visível continua
  sendo navegação por foco.
- **Hierarquia de fontes estrita:** idioma, qualidade e
  sinal agrupam de verdade — fonte em inglês não passa na
  frente de português quando idioma é a prioridade. Busca
  simultânea com concorrência limitada pelo aparelho.
- **Reprodução rápida com reserva:** a primeira fonte boa
  o bastante toca sem esperar todas as extensões; o resto
  da busca continua em segundo plano e vira a reserva
  ordenada se a primeira cair.

## Limites honestos desta versão

- O código Android novo (FFmpeg, formatos, diagnóstico) é
  provado pela compilação da publicação; a carga real do
  FFmpeg e a reprodução só se provam na TV.
- Não repetir a fonte manual 1080p que reiniciou a TCL:
  testar com fonte 720p comum e conferir no diagnóstico a
  linha do FFmpeg e a RAM liberada antes do vídeo.
- Transmissão Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.7-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.7-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.7-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.7-instavel-windows-x64.zip`

Quem já tem a 0.2.6 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.6-instavel...v0.2.7-instavel
