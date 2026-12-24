# PotePlay 0.2.3

Detalhe novo no computador e na TV, rastreio em janela central,
barra de navegação do seu jeito, foco mais leve e duas correções
da TCL: os carrosséis do Início voltam a descer e fonte HTTP não
é mais barrada pelo Android. Versão instável, para testar no
celular, no computador e na TV antes de virar estável.

## Detalhe no computador

- **Três colunas:** à esquerda, pôster fixo que não rola; no meio,
  título, botões nomeados, sinopse, gêneros, elenco, notas,
  informações, títulos alternativos, recomendados, similares e
  onde assistir, com rolagem própria; à direita, episódios com
  cabeçalho fixo e rolagem própria. Filme usa esquerda e centro.
- **Fundo da obra sem faixa:** a arte cobre esquerda e centro e
  dissolve para o fundo do tema, com sombra escura nas bordas de
  cima e de baixo em qualquer tema. Sem faixa sólida atrás do
  título e sem atravessar a coluna de episódios.

## Detalhe na TV

- **Layout novo:** pôster à esquerda, título, informações e
  sinopse acima dos botões, base do pôster alinhada com a fileira
  de ações e episódios subindo para a primeira tela, com
  Temporada ao lado do título Episódios.
- **Botões expansíveis mantidos:** Continuar, Fontes, Trailer e
  status são bolinhas de ícone; só o focado expande mostrando o
  nome e empurra os vizinhos, sem quebra de linha.
- **Fundo é a arte da obra:** o verde repetido em toda série,
  filme e anime saiu. O fundo agora é o banner da obra dissolvendo
  para o tema, também na TV fraca.

## Rastreio em janela central

- **Sem card fixo:** o card de rastreio saiu do Detalhe na TV, no
  computador e no celular, liberando espaço para a obra e os
  episódios.
- **Popup pelo botão de status:** tocar ou apertar OK em
  Assistindo, Quero assistir ou Na minha lista abre a janela
  central com status, Disponível em, Salva em, contagem de
  episódios e sua nota. Na TV, ela já abre focada no status atual.

## Barra de navegação do seu jeito

- **Posição:** esquerda, direita, topo ou inferior, em
  Configurações, Aparência, Navegação no PC e na TV.
- **Ilha ou fixada:** ilha flutuante com botões expansíveis, nome
  só no selecionado ou focado, ou barra fixada ocupando a tela.
- **Sempre visível ou auto-ocultar:** auto-ocultar some de 3 a 5
  segundos depois que o foco sai dela e reaparece ao navegar de
  volta. A escolha é de cada perfil e viaja no pareamento.

## Foco e correções da TCL

- **Foco mais leve:** o preenchimento branco do foco ficou bem
  mais transparente e a borda tem metade da grossura, mantendo o
  destaque perceptível pelo contorno.
- **Início desce de novo:** só Continuar assistindo aparecia e os
  outros carrosséis configurados não vinham apertando para baixo,
  porque a fileira seguinte nem era preparada no modo desempenho.
  Agora um carrossel adiante fica pronto para o foco descer.
- **Fonte HTTP não é barrada:** fonte de mídia ou extensão
  escolhida por você em HTTP, inclusive na rede local, volta a
  tocar. Conta e token continuam HTTPS forçado nos serviços
  conhecidos. Se alguma fonte HTTP ainda for barrada, o player
  pula as parecidas e pede outra fonte, de preferência HTTPS.

## Limites honestos desta versão

- Validação por testes automatizados e imagens de referência
  conferidas; a prova final é o controle na TCL, o computador no
  tema claro com capa real e o celular abrindo o popup.
- Transmissão Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de prova
  em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.3-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.3-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.3-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.3-instavel-windows-x64.zip`

Quem já tem a 0.2.2 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.2-instavel...v0.2.3-instavel
