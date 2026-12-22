# PotePlay 0.1.8

- **Foco único na TV, sem duplicação:** nos cards da Home apareciam a borda antiga e a sobreposição clareada ao mesmo tempo; nos episódios, dois campos de seleção de raios diferentes, um maior que o card. Agora cada controle tem uma fonte só de foco: card e episódio clareiam exatamente no tamanho/formato deles, sem borda de foco e sem respiro ao redor.
- **Continuar alinhado ao abrir:** o botão de ação clareia pelo próprio tema, sem retângulo global medido antes do layout assentar — o destaque não nasce mais deslocado para a direita.
- Slider e botão de lista no Detalhe também perderam a borda antiga de foco: só a sobreposição clareada marca a seleção, com o texto legível.

- **Seleção de usuário ao iniciar:** sem botão voltar no canto (ainda não há usuário escolhido) e cards sem foco duplicado — só a sobreposição clareada exata, sem a borda antiga por cima.
- **Player não fecha mais o app na TV fraca:** o decodificador sem cópia da 0.1.7 derrubava o app ao abrir episódio na TCL, repetido em outro episódio. Na TV fraca o caminho volta a ser o seguro com cópia (textura 540p, cache curto e descarte de quadros compensando), em qualquer configuração de decodificador.
- **Barra de baixo do player navegável até o fim:** as setas andam na ordem real dos botões e alcançam Episódios, Fontes, Áudio e Legendas do outro lado; pra baixo cai só na barra de tempo, sem passar pelos números.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.7-instavel...v0.1.8-instavel
