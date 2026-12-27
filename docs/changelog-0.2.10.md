# PotePlay 0.2.10

Leva fechada pelo Leandro com as cinco modificações
acumuladas depois da prova da 0.2.9 na TCL e no celular:
foco do player na TV, voltar com tolerância de reflexo,
economia selecionável e Continuar assistindo limpo.

## Player na TV

- **Foco do HUD visível e andando:** a superfície de vídeo
  não rouba mais o foco do controle. HUD visível com foco
  perdido volta sozinho para os botões, com pintura forte
  e o nome do botão focado.
- **Foco nasce no play/pause:** abrir o player, pausar ou
  tocar com OK e acordar o HUD com cima/baixo pousam a
  navegação já sobre o botão de tocar/pausar, sem precisar
  caçar com as setas.
- **Voltar com tolerância de reflexo:** se o HUD some
  sozinho e o voltar é apertado em até 2 segundos, o
  player não fecha — o aperto é absorvido como reflexo.
  Esconder o HUD pelo próprio voltar não arma a
  tolerância: o segundo voltar fecha sempre.
- **HUD some sozinho de verdade:** o timer de esconder
  reagenda quando o vídeo começa a tocar, então abertura
  lenta não deixa o HUD preso na tela.

## Economia

- **Só em Sistema > Otimização:** o seletor Normal, Rede,
  Hardware e Total saiu da tela principal das
  Configurações, onde estava duplicado.
- **Selecionável também na TV fraca:** o modo escolhido é
  o que vale, inclusive Normal na TCL, com a recomendação
  do Total escrita embaixo. Sem escolha salva, TV fraca
  medida nasce no Total uma vez.

## Continuar assistindo

- **Sem filme Assistido vazando:** a fileira mostra só o
  que está em Assistindo ou com progresso local retomável.
  Filme concluído continua no histórico e na Minha Lista;
  reassistindo um Assistido no meio, ele volta pelo
  progresso.

## Limites honestos desta versão

- O player continua em prova na TCL do Leandro: na 0.2.9
  o vídeo (provável 720p) tocou perfeitamente, mas foco
  do HUD, voltar em camadas e 1080p ainda pedem a prova
  desta build com fonte comum diferente das que
  reiniciaram a TV.
- Não repetir a fonte ou a build que reiniciou a TCL.
- Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.10-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.10-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.10-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.10-instavel-windows-x64.zip`

Quem já tem a 0.2.9 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.9-instavel...v0.2.10-instavel
