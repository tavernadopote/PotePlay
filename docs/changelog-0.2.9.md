# PotePlay 0.2.9

Leva acumulada depois da 0.2.8, a partir da prova do Leandro
na TCL e no PC: navegação da TV sem congelar ao sair do
player, economias combináveis, resgate do áudio AAC,
navegação do player no padrão de TV, calendários separados
e capas/outdoors escolhidos pela melhor fonte.

## TV fraca e memória

- **Sair do player não congela mais o Descobrir:** voltar
  para a grade não relê a base local inteira na thread da
  interface. Itens novos esperam em fila e a releitura cede
  o quadro em pedaços.
- **Economias Rede, Hardware e Total:** em Sistema >
  Otimização, com listas expansíveis do que cada uma corta.
  Rede corta download e dado extra; Hardware corta custo de
  desenhar; Total soma as duas. Aparelho com menos de 1 GB
  de RAM recebe a recomendação do Total, e TV fraca medida
  mantém o Total ligado.
- **Principal preservado:** rastreio, imagens no tamanho da
  tela, player e busca continuam em todos os modos.

## Player na TV

- **Resgate do AAC:** se o decodificador AAC do aparelho
  reivindica a faixa e falha tocando, o FFmpeg do pacote
  assume a mesma fonte, na mesma posição, sem descer a
  fila. O padrão continua sendo o codec do aparelho
  primeiro.
- **Voltar em camadas:** com o HUD visível, voltar oculta o
  HUD; com o HUD oculto, voltar sai. Painel aberto fecha
  primeiro.
- **Setas no padrão de TV:** HUD oculto, esquerda/direita
  busca no tempo com prévia e OK toca/pausa; cima/baixo
  acorda o HUD com foco bem visível e nome do botão; HUD
  visível, as setas navegam e só a linha do tempo busca.

## Calendário

- **Meu calendário e Anime da semana separados:** a aba
  mostra só o que a pessoa acompanha; o carrossel da Home
  abre o calendário geral de estreias, sem gastar cota da
  conta.
- **Filtros Todos, Assistindo e Quero assistir** nos dois
  calendários, com o ícone do estado em cada título.
- **Minha lista liga/desliga** no calendário geral: ligado,
  só a biblioteca da pessoa; desligado, todas as estreias
  por data.

## Capas e outdoor

- **Capa no formato certo:** capa horizontal que cortaria
  no molde pôster desce na fila e outra fonte entra; só
  sem alternativa ela é adaptada inteira, sem corte.
- **Outdoor pela melhor fonte:** proporção e resolução
  decidem entre as fontes; imagem borrada só como último
  recurso, nunca vencendo uma fanart boa.

## Detalhe no PC

- **Voltar clicável abaixo do perfil:** só o ícone, com o
  bloco do pôster, botões e informação descendo junto até
  alinhar com o topo do título. Compartilhar e salvar
  alinham com o canto das Configurações.

## Limites honestos desta versão

- O player continua em prova na TCL do Leandro: 720p tocou
  com decodificador de hardware e primeiro frame na 0.2.8,
  travando um pouco; 1080p e o resgate AAC ainda pedem
  prova com fonte comum diferente das que reiniciaram a TV.
- Não repetir a fonte ou a build que reiniciou a TCL.
- Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.9-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.9-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.9-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.9-instavel-windows-x64.zip`

Quem já tem a 0.2.8 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.8-instavel...v0.2.9-instavel
