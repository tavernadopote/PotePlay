# PotePlay 0.2.16

Marcar temporada inteira, Canais abrindo na hora, selo de
idade na frente do degradê, fontes na tela de transmitir
e links de TMDB/Simkl/AniList abrindo no app.

## Temporada inteira

- **Menu de contexto na temporada:** segurar, botão
  direito ou tecla de opções no chip da temporada abre
  marcar a temporada como assistida, marcar ela e as
  anteriores, ou desmarcar a temporada. Só episódio já
  exibido entra na marcação.
- **No rastreio também:** a tela de rastreio ganhou a
  seção Temporadas, com marcar esta, esta e as
  anteriores e desmarcar esta, tudo como rascunho que
  aplica uma vez ao fechar, igual ao resto do popup.
- Marcar soma na sincronia; desmarcar é manual e
  propaga. Status acompanha a contagem: tudo que já
  saiu marcado vira Assistido, parcial vira Assistindo.

## Canais

- **Abre na hora:** a última lista boa de canais fica
  guardada no aparelho e a tela de Canais abre com ela,
  sem esperar baixar tudo de novo. A atualização acontece
  por trás e a troca pousa sem piscar; lista igual não
  reconstrói a grade.
- Revalidação só quando vence o prazo de cada fonte, e
  lista que falha ou volta vazia não apaga a última boa.

## Selo de classificação etária

- **Na frente do degradê:** o selo de idade do card
  agora pinta acima do degradê do título, com a cor
  cheia da faixa, na grade e no carrossel.
- **Sem abrir o Detalhe:** a classificação conhecida
  carimba no item da grade e o que falta completa por
  trás, sem travar a tela.
- **Mostrar ou esconder nos cards:** a configuração do
  selo em Selos na capa manda nos cards em geral; na
  página da mídia o selo continua aparecendo sempre.

## Transmitir pra TV

- **Fontes na tela de controle:** fonte que erra não
  obriga mais desconectar. O botão Fontes, igual ao do
  player, troca a fonte na TV continuando de onde
  parou, sem pergunta no meio da reprodução.
- **Continuar só na primeira abertura:** com marcador
  de onde parou, a tela de controle pergunta continuar
  ou começar do início, igual ao reprodutor do app.
- **Só o que a TV declara:** controles de áudio e
  legenda aparecem apenas quando o receptor declara
  suporte a trocar de faixa.

## Links e compartilhar

- **Link abre no PotePlay:** link de obra do TMDB,
  Simkl, AniList, MyAnimeList ou Trakt pode abrir
  direto na página da mídia no app.
- **Compartilhar com os links dos serviços:** o botão
  Compartilhar oferece o link de cada serviço que tem
  aquela mídia, para escolher qual mandar, além de
  copiar o título.
- **Título e sinopse selecionáveis:** dá para selecionar
  o texto e copiar pelo menu de contexto.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.16-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.16-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.16-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.16-instavel-windows-x64.zip`

Quem já tem a 0.2.15a instalada pode atualizar por cima,
sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.15a-instavel...v0.2.16-instavel
