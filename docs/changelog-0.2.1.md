# PotePlay 0.2.1

Correções de navegação na TV depois do teste da 0.2.0 na TCL, onde o
vídeo tocou sem travar. Esta é uma versão instável, feita para testar
no celular, no computador e na TV antes de virar a versão estável.

## Player na TV

- **Controle alcança tudo:** subir da barra de baixo vai para o
  botão flutuante visível (Pular abertura, próximo episódio, aviso de
  memória) ou para a barra de cima (voltar, Cast, engrenagem);
  descer volta para onde estava. Painel abre focando o primeiro item
  e, ao fechar, devolve o foco para o botão que abriu. A tela de erro
  já nasce focada em Tentar de novo.
- **Navegação no padrão dos players de TV:** com a interface
  escondida, esquerda e direita buscam direto com passo que acelera
  (10, 10, 20, 30, 60 segundos) e o motor busca uma vez só, sem
  engasgar a cada aperto; voltar cancela a busca pendente. Cima e
  baixo acordam a interface no último botão usado, e o nome do botão
  focado aparece acima da barra, para ninguém se perder entre os
  ícones. OK curto toca e pausa sempre; teclas de mídia do controle
  valem sempre.
- **Atalho só com a interface escondida:** com a interface visível,
  as setas são só navegação normal de foco, sem buscar nem mudar
  volume por acidente.
- **Voltar em camadas:** com a interface visível, voltar uma vez só
  esconde a interface e o vídeo continua; voltar de novo sai da
  mídia. Painel aberto fecha o painel antes.
- **Rodinha só em travamento de verdade:** baixar mais vídeo com a
  posição avançando não mostra mais o indicador de carregamento sobre
  o vídeo tocando bem. Ele só aparece na abertura ou com a posição
  congelada.
- **Aviso de memória sem interromper:** o aviso de memória apertada
  e fonte mais leve só aparece com aperto sustentado e travamento
  real. Tocando bem, silêncio. Dá para dispensar pelo controle e ele
  não repete na mesma sessão.

## Foco e navegação na TV

- **Foco forte sem anel quebrando a interface:** preenchimento forte
  e borda interna de 4 pixels pintada na forma exata do controle,
  sem crescer nem deslocar o vizinho. Em Configurações, a linha
  inteira acende ao navegar, inclusive nas linhas com interruptor,
  caixa de seleção e lista suspensa, que antes faziam o foco sumir.
- **App abre no botão Início:** ao abrir na TV, a navegação já nasce
  sobre o Início, sem apertar para todo lado procurando onde está.
- **Barra horizontal minimizada:** o cabeçalho de navegação caiu de
  64 para 48 de altura, esticado de ponta a ponta, sem borda lateral
  cortada de um lado e clareando do outro, e com cor mais fraca para
  não tomar o destaque da tela.
- **Detalhe reorganizado para TV:** capa no canto esquerdo, título,
  metadados e descrição à direita dela, Continuar, Fontes, Trailer e
  o card de rastreio na mesma linha. Descer uma vez dessa linha cai
  direto no primeiro episódio; editar o rastreio é andar para a
  direita até o card. Temporada única vira só rótulo, sem gastar
  aperto de foco.

## Limites honestos desta versão

- As correções foram validadas por testes automatizados; a prova
  final da navegação é o controle na TCL. Se algo ainda se perder,
  o diagnóstico pode ser copiado pelo celular pelo QR.
- A transmissão Cast e a captura automática de token do AniList
  continuam precisando de prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.1-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.1-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.1-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.1-instavel-windows-x64.zip`

Quem já tem a 0.2.0 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.0-instavel...v0.2.1-instavel
