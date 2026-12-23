# PotePlay 0.1.13

Leva de teste focada na TV fraca e no layout: player simplificado no modelo SmartTube, configurações avançadas auditadas e escondidas por padrão, foco de navegação, Detalhe e filtros alinhados. É build instável, pra provar na TCL e no celular antes de estabilizar.

## Player da TV

- **Um caminho simples só:** na Android TV o Media3 é o motor e erro não cai mais pra reserva que copiava cada frame pra memória e congelava aparelho fraco. Se uma fonte falhar, o app troca de fonte ou qualidade mantendo a posição; sem alternativa, mostra erro honesto com botão pra trocar de fonte.
- **Buffer folgado:** janela de até 30 segundos com teto pela memória do aparelho, em vez do buffer apertado que estrangulava a reprodução. Saiu também o limitador duplicado de bitrate/fps: fica um só, a resolução escolhida na fonte.
- **Diagnóstico honesto:** diz qual motor e quais decoders realmente tocaram, buffer, memória e descartados — e na TV dá pra copiar o diagnóstico pelo celular via QR, sem fotografar a tela.

## Configurações avançadas

- **Auditoria completa:** todas as configurações existentes foram estudadas e classificadas — o que é avançado foi pra subcategoria Avançado dentro do próprio grupo; o que é do dia a dia continua visível.
- **Escondido por padrão:** ajuste avançado só aparece com a opção de configurações avançadas ligada. Desligada, nem aparece, inclusive na busca. Perfil infantil nunca acessa, mesmo com a opção ligada no perfil adulto.
- **Ajustes do player da TV:** os ajustes finos (como permitir a reserva antiga ou forçar áudio por hardware) moram no Avançado do grupo Player, desligados por padrão. Ter o ajuste não obriga usar: o padrão continua simples.

## Navegação e layout

- **Foco na TV:** destaque visível em todas as interfaces, exatamente do tamanho e formato do botão, seguindo o arredondamento configurado — nada de foco redondão com borda quase quadrada, nem foco sumindo na tela de fontes. Ao abrir uma tela, o foco nasce visível num item óbvio.
- **Detalhe alinhado:** ações importantes sobem pra perto do título, sem título duplicado, botões da mesma altura sem quebrar palavra, tags e gêneros compactos e cartão Disponível/Salva enxuto sem fileira órfã — no celular e na TV, mesma ordem.
- **Filtros contidos:** painel moderno em grupos claros, listas enormes contidas no próprio grupo com busca e rolagem interna, sem quebrar o layout ao abrir; alvos de toque generosos e rodapé sem truncar.
- **Girar o celular não zera a pesquisa:** termo, filtros, resultados e posição sobrevivem à rotação e à volta do detalhe.

## Chromecast

- **Direto do episódio:** o menu do episódio ganha a opção de reproduzir no Chromecast sem abrir o episódio no aparelho — a fonte resolve e já abre na tela de controle do Cast. O botão equivalente na página do filme ainda não entrou; fica pra próxima leva.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.1.13-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.1.13-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.1.13-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.1.13-instavel-windows-x64.zip`

Quem já tem a 0.1.12 instalada pode atualizar por cima, sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.12-instavel...v0.1.13-instavel
