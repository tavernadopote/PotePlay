# PotePlay 0.2.13

Leva fechada pelo Leandro depois dos testes da 0.2.12 no
celular, no PC e na TCL: título localizado em toda página,
torrent com informação e filtro de verdade, Cast que espera
a TV aceitar e o radial abrindo para o lado com mais espaço.

## Títulos e interface

- **Título localizado na Atividade e no calendário:**
  "Destined With You" aparece como "Nosso Destino" e
  "Nine to Six" como "Nove às Seis" já na lista, sem
  precisar abrir o Detalhe. Vale para histórico,
  lançamentos recentes, Meu calendário e Anime da semana,
  seguindo o idioma configurado. Em economia de rede, só
  título já conhecido entra, sem chamada nova; sem ponte
  entre as fontes, o nome original fica para não parear a
  obra errada.
- **Ícone próprio para cada formato de tela:** Caber,
  Preencher, Esticar, 16:9, 4:3 e 21:9 ganharam desenho
  próprio no player. O botão da barra mostra o formato em
  uso, cada opção do painel mostra o seu ícone e o aviso
  de troca usa o mesmo desenho — dá para reconhecer o modo
  sem abrir o painel.
- **Blur adulto liso, sem quadriculado:** a capa borrada
  tinha um filtro quadriculado por cima do borrão. Agora é
  só blur: as cores da capa continuam lá, os detalhes
  ficam ilegíveis e nenhum quadradinho aparece. Sem véu
  branco por cima.
- **Voltar e compartilhar na linha abaixo das ilhas:** no
  Detalhe do PC, voltar fica embaixo do perfil e
  compartilhar embaixo da engrenagem, na linha abaixo da
  dock flutuante — nunca atrás dela. Capa, botões e
  episódios descem colados, alinhados com o título.
- **Alinhamento pela dock:** busca, títulos de grupo e
  grade das Configurações começam e terminam na mesma
  linha das ilhas de canto. O carrossel continua livre,
  como deve ser.
- **Radial abrindo para o lado com mais espaço:** segurar
  um card abre as opções em leque para o lado contrário da
  mão — pressão na metade esquerda abre para a direita,
  pressão na direita abre para a esquerda, longe do corpo
  do dedo. O nome da opção fica legível fora da mão e
  arrastar rumo à mão cancela.

## Torrent

- **Desligar torrent no próprio aviso:** na primeira vez
  que uma fonte P2P é escolhida, o aviso de privacidade
  ganhou o botão **Desligar torrent**. Desligar some com
  as fontes P2P da lista na hora; Voltar continua sendo
  só "agora não" e o aviso explica onde religar.
- **Seeds e velocidade no HUD:** durante a reprodução de
  torrent local, uma pílula discreta mostra seeds, peers,
  velocidade de download e upload e a porcentagem do
  arquivo escolhido. Via debrid ou servidor, mostra o
  modo e os seeders que a fonte declarou, sem inventar
  número que não existe aqui dentro.
- **Filtros de torrent nas Fontes:** seeders mínimos
  (qualquer, 1+, 5+, 10+, 25+, 50+, 100+), ordenação por
  **Mais seeders** e isolamento por tipo de fonte. Fonte
  HTTP não depende de seeder e continua na lista; torrent
  sem seeders declarados não prova o mínimo e sai.
- **P2P morto desiste cedo:** fonte sem peers não fica
  mais minutos procurando metadados. O prazo virou um só
  para a preparação inteira, com vigia de travamento de
  30 a 60 segundos, relógio e diagnóstico na tela
  (seeders declarados, trackers, progresso) e queda para
  outra fonte quando desiste. Download lento mas andando
  não é cortado.

## Player e Cast

- **Troca de fonte sem pergunta:** continuar ou começar
  do início só é perguntado na primeira abertura. Troca de
  fonte, nova tentativa e reconexão continuam do mesmo
  ponto, sem zerar a barra e sem acordar o HUD inteiro
  sobre o filme. Fonte boa e tocando não é abandonada sem
  falha real.
- **Tela Transmitir pra TV redesenhada:** a tela usa a
  altura inteira, a capa não vira mais oval, a linha do
  tempo está sempre presente (sem duração informada ela
  diz isso em vez de sumir), o transporte fica alinhado
  pelo centro, carregando mostra indicador no botão
  principal em vez de play falso, e volume tem mudo e
  percentual separados.
- **Cast espera a TV aceitar:** a sessão abria e a tela
  dizia "Transmitindo", mas a TV podia recusar o vídeo em
  silêncio e ficar parada no ícone em 0:00. Agora o app
  espera a resposta real do receptor, tenta de novo de
  forma simplificada quando a primeira tentativa é
  recusada e, se ainda assim não tocar, mostra o motivo
  em vez de fingir que está transmitindo. Apertar play com
  a TV vazia recarrega a última fonte, e a posição no
  celular anda a cada segundo.

## Limites honestos desta versão

- Fonte que exige cabeçalho ou cookie, codec que o
  receptor da TV não aceita ou servidor que recusa a TV
  continua podendo não tocar no Cast — agora com o motivo
  nomeado e o caminho de tentar outra fonte.
- Troca entre arquivos diferentes não é a troca de
  resolução do YouTube, que é o mesmo stream em variantes:
  sem pré-abrir um segundo decodificador disputando a RAM
  da TV fraca, o alcançável é não abandonar fonte provada
  sem falha real, não perguntar, não zerar a barra e
  retomar do mesmo ponto.
- O player continua em prova na TCL: foco do HUD andando,
  voltar em camadas, economia selecionável e 1080p com
  fonte comum segura ainda pedem a prova em aparelho. Não
  repetir fonte ou build que reiniciou a TV.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.13-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.13-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.13-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.13-instavel-windows-x64.zip`

Quem já tem a 0.2.12 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.12-instavel...v0.2.13-instavel
