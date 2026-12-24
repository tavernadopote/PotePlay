# Navegação do player na TV — pesquisa e upgrade (24/12/2026)

Pedido do Leandro após a 0.2.0 tocar sem travar na TCL: upgrade
de interface/navegação do player no controle, pesquisando como
os players de TV fazem — SmartTube tem vários controles na tela
sem engasgar nem deixar a pessoa perdida.

## O que os players bons fazem (padrão comum)

SmartTube, Just Player e guias de player Android TV convergem:

1. **HUD escondido, seta já age**: ←/→ busca direto, ↑/↓ abre
   os controles, OK pausa/toca. Ninguém precisa abrir a barra,
   caçar a timeline e só então buscar.
2. **Busca acumulada, execução única**: apertos rápidos/segurar
   movem um alvo na tela com passo que acelera (10s → 20s →
   30s → 60s); o motor busca uma vez só ao parar (~700 ms) ou
   no OK. Voltar cancela a busca pendente. Dez apertos não
   viram dez seeks — é isso que engasga TV fraca.
3. **Memória de foco**: reabrir o HUD volta pro último botão
   usado, fechar painel devolve o foco a quem abriu.
4. **Foco óbvio e nomeado**: um indicador só, visível de longe;
   com muitos ícones, o nome do botão focado aparece (tooltip
   não existe no controle).
5. **Voltar em camadas**: painel → busca pendente → HUD →
   sair. Nunca sai de surpresa.
6. **Teclas de mídia são básicas**: play/pause/rew/ff do
   controle valem sempre, mesmo com atalhos desligados.
7. **Leveza**: HUD é desenho barato sobre a superfície; o que
   pesa é seek repetido e rebuild — não a quantidade de
   botões. SmartTube prova: muitos controles, zero engasgo,
   porque a navegação é previsível e o motor não é
   bombardeado.

Fontes consultadas: guias de atalhos do SmartTube
(smarttubetv.com), README do Just Player/Just+ Player
(github.com/moneytoo/Player), guia de player Android TV
(optiview.dolby.com) e o estudo local
`player-smarttube-combinacao.md`. Stremio/Arvio seguem o mesmo
molde de barra única embaixo + timeline focável.

## O que entrou no PotePlay (leva acumulando, sem publicar)

- HUD escondido: ←/→ busca acumulada e mostra a timeline
  focada; ↑/↓ acorda no último botão usado; OK curto
  toca/pausa sempre (segurar = opções só com atalhos ligados).
- Timeline focada: ←/→ acumula alvo com passo acelerando,
  relógio/restante mostram o alvo, OK confirma na hora,
  silêncio de 700 ms confirma sozinho, voltar cancela.
- Nome do botão focado acima da barra (altura reservada, sem
  pulo de layout), incluindo topo e timeline.
- Teclas de mídia do controle sempre valem.
- Mantido do conserto anterior: ↑ alcança topo/flutuantes,
  painel foca primeiro item e devolve foco, spinner só em
  travamento real, aviso de RAM só com travamento.

Prova final é o controle na TCL do Leandro; sem SDK Flutter
nesta VM, analyze/testes aguardam a CI ao fechar a leva.
