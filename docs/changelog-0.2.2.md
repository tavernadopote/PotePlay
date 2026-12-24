# PotePlay 0.2.2

Correções acumuladas depois do teste da 0.2.1 na TCL: borda do
destaque, foco que não some, botões que expandem com o nome,
navegação do player linha por linha e pareamento seguro entre
aparelhos. Versão instável, para testar no celular, no computador
e na TV antes de virar estável.

## Início e Detalhe na TV

- **Uma borda só no destaque:** o herói da tela inicial tinha duas
  bordas com arredondamentos diferentes, uma por dentro da outra.
  Agora é uma borda única, no arredondamento exato decidido no app,
  e a regra vale para qualquer tela com o mesmo padrão.
- **Continuar não some no foco:** ao sair de Assistindo para o botão
  Continuar verde, o foco clareia o botão e ganha borda clara,
  perceptível mesmo para olho distraído.
- **Uma pintura de foco só:** molduras aninhadas e o realce padrão
  do tema somavam o véu branco duas, três ou quatro vezes, com uma
  borda para cada raio. Agora só a moldura mais interna pinta,
  preenchimento e borda uma vez, no raio configurado do controle.
  Card largo sem raio declarado usa o raio de card da Geometria,
  nunca oval de botão; botão curtinho de ícone continua círculo,
  como desenhado. Nos cards da própria Geometria, cada opção usa
  o raio dela: Quadrado quadrado, Bem redondo bem redondo.
- **Botões expansíveis:** Continuar, Fontes, Trailer e Assistindo no
  Detalhe, e Início, Descobrir, Minha Lista, Calendário, Canais e
  Configurações na barra superior, viraram bolinhas de ícone. O
  botão focado ou selecionado expande mostrando o nome e empurra os
  vizinhos, sem quebra de linha. O título Configurações duplicado ao
  lado da busca saiu, porque o nome já aparece no botão expandido.
  Isso virou regra do app para grupos de botões com ícone próprio.

## Player na TV

- **Abre focado no Tocar:** ao iniciar a mídia com a interface
  visível, a navegação já nasce sobre o botão de tocar, sem apertar
  para o lado para descobrir onde está.
- **Velocidade em círculo:** o botão 1x segue o mesmo círculo dos
  outros botões, sem virar uma pílula em pé ao receber foco.
- **Linha do tempo previsível:** descer da fileira de botões cai na
  linha do tempo com o destaque no ponto do tempo atual, esquerda e
  direita movem a busca, e subir volta para a fileira de botões. Sem
  legenda pedindo OK para confirmar.
- **Erro sem pular o meio:** Tentar de novo, Trocar de fonte e
  Voltar são uma fileira própria da navegação. Subir do erro vai
  para Pular abertura quando ele está visível, ou para a barra de
  cima; descer do topo e do Pular abertura passa pelo erro antes da
  barra de baixo. Nada de ignorar os três botões do meio.

## Parear celular com TV e primeira tela

- **Opção separada, fora do avançado:** Configurações, em Conta e
  perfis, ganhou Parear celular com TV. Importar e exportar o
  arquivo JSON continua intacto onde já estava.
- **QR dentro do PotePlay:** um aparelho mostra o QR e o outro
  escaneia dentro do próprio app, conectando direto na mesma rede,
  sem navegador e sem nuvem. A tela identifica claramente quem
  envia e quem recebe.
- **Código igual e confirmação dos dois lados:** os dois aparelhos
  mostram o mesmo código de 6 dígitos. Quem escaneia confirma o
  envio ou recebimento, quem mostrou o QR confirma ou cancela, e
  quem recebe ainda confere a prévia antes de importar. Cancelar
  em qualquer lado não transfere nada.
- **Sessão temporária e cifrada:** vale por 5 minutos, aceita um
  pareamento e uma entrega. Perfis, configurações, extensões,
  listas de canais e logins viajam cifrados na rede local. PIN de
  perfil não viaja.
- **Primeira tela importa e pula a configuração:** no app zerado,
  Importar de outro aparelho já abre recebendo. Ao importar do
  celular, os perfis e logins chegam e a criação de usuário e a
  configuração rápida são puladas, sem usuário fantasma.
- **Endereço curto sob o QR:** ao receber, embaixo do QR aparece um
  endereço curto da rede local. No computador, ele abre uma página
  para colar ou escolher o arquivo de configuração exportado. A
  página pede o mesmo código de 6 dígitos, expira junto com a
  sessão, aceita uma vez e nada importa antes da confirmação e da
  prévia no aparelho do QR. Esse caminho manual leva perfis e
  configurações, sem logins; logins vão pelo QR escaneado dentro
  do PotePlay.

## Limites honestos desta versão

- Validação por testes automatizados e imagens de referência
  conferidas; a prova final é o controle na TCL.
- Transmissão Cast e captura automática de token do AniList
  continuam precisando de prova em aparelho.
- O pareamento foi provado em testes locais de sessão, código,
  expiração, uso único, cifra e importação; a prova final é
  celular e TV reais na mesma rede, inclusive o tamanho e a
  instalação do APK armeabi-v7a na TCL.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.2-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.2-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.2-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.2-instavel-windows-x64.zip`

Quem já tem a 0.2.1 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.1-instavel...v0.2.2-instavel
