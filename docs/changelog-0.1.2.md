# PotePlay 0.1.2

Segunda leva de correções depois da primeira beta pública, focada principalmente na navegação por controle na TV e no player.

## TV e controle remoto

- **Gramática segura do controle:** seta navega, OK age e Voltar recua um nível. Passar por um slider, seletor ou campo de texto não altera mais nada sem querer.
  - Slider: OK entra no modo de edição, ←/→ ajusta, OK confirma e Voltar cancela restaurando o valor anterior.
  - Campos de texto em dois estados: o foco pousa sem editar (dá pra atravessar pro botão de filtro ao lado), OK abre a edição/teclado e Voltar fecha a edição sem sair da tela.
- **Foco visível de verdade:** pastas de Configurações e escolha de tema/aparência agora mostram claramente onde você está, com o mesmo destaque usado no banner.
- **Cartazes configuráveis:** número de colunas no celular e na TV e de linhas na TV editáveis em Aparência → Texto e layout. Padrão na TV: 4 cartazes por fileira. Vale pra Home e pras grades.
- **Navegação mais leve:** menos trabalho a cada movimento do carrossel da Home, pra diminuir a sensação de peso/delay na TV.
- **Sessão ociosa na TV:** depois de um tempo sem uso (padrão 60 min; desligável ou 15/30/120/240 min em Configurações → Perfis), ao reabrir o app ele limpa o cache leve e volta pra tela "Quem vai assistir?", sem apagar login, biblioteca nem dados. Só no layout TV e com 2 ou mais usuários; não interrompe vídeo nem Detalhe.

## Player e próximo episódio

- **Corrigido o bug do próximo episódio:** ao avançar, o app podia tocar o episódio anterior a partir da fonte antiga. Agora ele exige a fonte do episódio certo.
- **Card de próximo episódio:** nos últimos 15 segundos aparece um cardzinho no canto com miniatura, nome e contagem regressiva; ao terminar, avança sozinho (com interruptor pra desligar).
- **Pré-busca de fontes:** enquanto a contagem roda, o app já procura as fontes do próximo episódio em segundo plano, sem atrapalhar a reprodução (com interruptor e respeito ao modo econômico, pra aparelhos fracos).
- **Qualidade do vídeo:** fonte adaptativa (HLS) ganha seletor com Automático + faixas disponíveis; fonte única só informa a resolução atual.
- **Indicador de volume/brilho** vertical, afastado do dedo, com porcentagem.
- **Barra de status do Android** acompanha o HUD do player: aparece e some junto, sem sobrepor.
- **Barra de progresso** afastada da área de gestos do Android, pra arrastar sem trocar de app sem querer.

## Extensões

- **Install in Stremio:** tocar num botão "Install in Stremio" em qualquer site agora pode abrir o PotePlay (se o Stremio também estiver instalado, o Android mostra a escolha). Antes de instalar, aparece uma confirmação com nome, logo e endereço da extensão — nada instala direto. Se já estiver instalada, oferece atualizar/reinstalar.
- **Logo das extensões** nos cards, quando a extensão fornece uma, com alternativa elegante quando não fornece.

## Detalhe e layout

- Botões **Assistir / Fontes / Trailer** dividem a largura igualmente, sem espaço vazio sobrando.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.1.2-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.1.2-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.1.2-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.1.2-windows-x64.zip`

Quem já tem a 0.1.1 instalada pode atualizar por cima, sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.1...v0.1.2
