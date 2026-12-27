# PotePlay 0.2.11

Leva grande fechada pelo Leandro depois dos testes da
0.2.10 no celular, no PC e na TCL: foco só quando a
navegação está em uso, salvamento local que nunca é
barrado pela nuvem, status rápido radial, aba Atividade,
hero em carrossel com laterais e vários alinhamentos.

## Navegação e foco

- **Foco oculto por padrão:** o anel de navegação só
  aparece depois de apertar uma tecla de navegação ou do
  controle, fica por 5 segundos renovando a cada tecla e
  some sozinho. Toque e mouse apagam na hora, inclusive
  mouse na TV. Vale para celular, PC, TV e HUD do player.
- **Voltar do Detalhe não trava mais:** na TV fraca,
  voltar de uma mídia podia cair numa tela preta sem
  navegação. Agora o catálogo sempre reaparece e o foco
  pousa na navegação da aba atual.

## Rastreio e biblioteca

- **Local salva sempre primeiro:** se um serviço de
  nuvem não reconhece o título, está fora do ar ou sem
  cota, a edição fica salva no aparelho e pendente para
  subir depois, sem barrar os outros destinos. Conteúdo
  de extensão sem pareamento salva só no Local.
- **Status rápido radial:** segurar um card ou o botão
  Adicionar abre bolinhas em volta do dedo com Quero
  assistir, Assistindo, Assistido, Em pausa, Abandonado
  e Remover. Arrastar aponta e a bolinha expande em
  pílula com o nome ao lado do dedo; soltar confirma,
  soltar no centro cancela. O carrossel embaixo não
  arrasta junto. Botão direito do mouse e tecla de
  opções do controle continuam abrindo o menu em lista.
- **Botão de rastreio mostra o estado atual:** o ícone
  muda conforme o status, em vez de só bandeira vazia ou
  cheia.
- **Continuar assistindo limpo:** só Assistindo com
  episódio esperando ou progresso retomável. Série e
  anime terminados ou em dia saem da fileira, e título
  Assistido nunca entra, nem reassistindo.
- **Minha Lista por adicionado/editado:** a ordem
  "Atualizado recentemente" agora sobe o que foi
  adicionado ou editado por último, não só o último
  assistido.

## Atividade

- **Nova aba Atividade:** o histórico saiu do ícone
  escondido na Minha Lista e virou aba própria na dock,
  ligável e desligável em Abas visíveis.
- **Histórico e lançamentos recentes:** duas seções na
  mesma aba, com capas maiores. Lançamentos recentes
  mostra episódios e filmes do que você acompanha que
  saíram nos últimos 30 dias.
- **Agrupar por mídia:** registros da mesma série viram
  um card só, que expande listando os episódios com data
  e separadores. Dá para desligar e voltar às linhas
  individuais.

## Home e Detalhe

- **Hero em carrossel com laterais:** no formato largo,
  o destaque central fica no formato da arte sem cortar
  o topo, com o anterior e o próximo menores e
  escurecidos dos lados. Clicar num lateral traz ele
  para frente e o carrossel gira sem fim nos dois
  sentidos. No estreito continua um destaque só. Em
  tela muito larga, as laterais dentro do card são a
  própria arte borrada.
- **Card compacto sem pontinha:** o degradê do título
  agora respeita a borda arredondada inferior da capa.
- **Detalhe no PC alinhado:** o voltar fica ao lado do
  ícone de usuário, na mesma linha; a capa e os botões
  descem juntos; a bandeira duplicada da direita saiu e
  o compartilhar fica sozinho alinhado com o botão de
  configurações.

## Privacidade e conteúdo adulto

- **Borrar capas sem véu branco:** a capa adulta fica
  borrada de verdade, com as cores visíveis e o olho
  cortado, sem a sobreposição branca que escondia tudo.
- **Padrão seguro:** mostrar conteúdo adulto nasce
  desligado, enquanto borrar capas e nunca registrar
  adulto automaticamente nascem ligados. Quem já
  desligou alguma proteção continua com a escolha
  respeitada.

## Limites honestos desta versão

- O player continua em prova na TCL: foco do HUD, voltar
  em camadas, economia selecionável e 1080p com fonte
  comum segura ainda pedem a prova em aparelho. Não
  repetir fonte ou build que reiniciou a TV.
- Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando
  de prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.11-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.11-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.11-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.11-instavel-windows-x64.zip`

Quem já tem a 0.2.10 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.10-instavel...v0.2.11-instavel
