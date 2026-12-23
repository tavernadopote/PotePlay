# PotePlay 0.1.14-instavel

Leva focada no player da TV fraca, no layout do Detalhe e dos
filtros, e em recursos que faltavam: histórico, animes da
temporada e configuração rápida guiada.

## Player na TV

- **Tela de player nativa na TV:** o vídeo agora toca numa tela
  própria do Android, sem a interface do app por cima durante a
  reprodução, com controles pelo controle remoto (voltar em
  camadas, play/pausa, pular 10 segundos, barra de tempo, áudio,
  legendas, fontes e pular abertura quando houver). Na versão
  anterior a TV podia travar ou reiniciar antes mesmo do vídeo
  aparecer; esta é a tentativa de resolver na raiz, e a prova é
  o teste em TV fraca de verdade.
- **Diagnóstico mais claro:** diz qual motor e qual decodificador
  realmente tocaram.

## Detalhe e layout

- **Cartão de rastreio no lugar certo:** no computador ele fica ao
  lado da capa, aproveitando o espaço do cabeçalho; no celular
  continua abaixo do pôster, com Assistir e Fontes empilhados ao
  lado da capa.
- **Botão Continuar corrigido:** aponta o próximo episódio certo
  (quem assistiu 11 de 12 continua no 12, mesmo ainda não
  lançado) e o rótulo é só "Continuar", com o alvo como texto
  pequeno fora do botão, para episódio de muitos dígitos ou
  filme longo não quebrarem a fileira.
- **Contagem de episódios única** na tela e **status em
  português** (nada de "releasing").
- **Filtros:** no computador os grupos se dividem em colunas e
  cabem sem rolagem; no celular a rolagem ficou clara, com aviso
  para rolar; rodapé de Limpar/Aplicar compacto numa linha só,
  sem ocupar um quarto da tela. Na TV o painel continua compacto
  e fácil no controle.

## Biblioteca e Home

- **Continuar assistindo pelo último assistido de verdade:**
  item só adicionado, sem assistir, não pula mais para o topo.
  Novo organizador "Atualizado recentemente" com essa base.
- **Histórico:** tela com episódios e filmes assistidos, do mais
  recente para o mais antigo, com data e hora, abrir de novo e
  apagar item ou limpar, respeitando modo privado, conteúdo
  adulto e perfil infantil.
- **Animes da temporada:** carrossel na Home com os animes da
  temporada atual, grade completa ao abrir e opção de ativar ou
  desativar no gerenciador de carrosséis.
- **Configuração rápida guiada:** ao criar um perfil (e depois,
  nas Configurações, para refazer), um passo a passo simples
  pergunta o que a pessoa gosta de ver, oferece login nos
  serviços e já deixa carrosséis e abas pré-configurados.
  Permissões só as que o aplicativo realmente usa, explicadas.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.1.14-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.1.14-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.1.14-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.1.14-instavel-windows-x64.zip`

Quem já tem a 0.1.13-instavel instalada pode atualizar por cima,
sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.13-instavel...v0.1.14-instavel
