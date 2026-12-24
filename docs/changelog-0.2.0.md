# PotePlay 0.2.0

A remaquiagem inteira do PotePlay: visual novo de ponta a ponta,
mais leve para aparelho fraco e com o player da TV de volta dentro
da tela do próprio aplicativo. Esta é uma versão instável, feita
para testar no celular, no computador e na TV antes de virar a
versão estável.

## Visual novo

- **Remaquiagem completa:** Início, Explorar, Minha Lista,
  Calendário, Canais, Configurações e a página do título foram
  refeitos no mesmo desenho, com margens, botões, chips, painéis e
  estados padronizados. Nada de cada tela com um tamanho e um
  alinhamento diferente.
- **Detalhe novo:** capa expandida com desfoque suave e fade para o
  fundo do tema, pôster centralizado, título e metadados no centro,
  Continuar/Assistir em destaque e Fontes, Trailer e Na minha lista
  logo abaixo. Rastreio, sinopse, episódios, gêneros, elenco e
  relacionados continuam todos lá.
- **Vidro fosco de verdade:** busca, navegação, painéis de filtro,
  histórico, janelas flutuantes e botões do Detalhe usam vidro
  fosco real no celular e no computador. Na TV, no modo desempenho
  ou com a memória apertada, cai para superfície opaca sem desfoque,
  para não pesar.
- **Temas respeitados em tudo:** claro, escuro suave e AMOLED preto
  puro mandam em fundos, bordas, botões, navegação, diálogos e
  vidro. A cor de destaque vem da paleta escolhida, sem verde fixo
  vazando para tema claro ou AMOLED.
- **Navegação inferior com seis destinos:** Início, Explorar, Minha
  Lista, Calendário, Canais e Configurações, com o destino ativo em
  pílula da cor do tema e rótulo visível.
- **Início com herói imersivo:** Em alta com fade, Assistir e
  Detalhes, indicadores de página, Continuar assistindo e Minha
  Lista em carrosséis alinhados na mesma margem.
- **Explorar e filtros:** busca com botão Filtros, chips de tipo,
  grade de três colunas no celular e painel de filtros em colunas no
  computador, usando o espaço que sobra sem rolagem desnecessária.
  Todas as fontes e opções de filtro foram preservadas.
- **Minha Lista, Calendário, Canais e Configurações:** cabeçalhos,
  contadores, busca, grade, Semana/Mês com hoje destacado e
  indicadores no mês, canais com play à direita e configurações com
  busca, interruptor de avançadas e cartões padronizados.

## Acessibilidade e consistência

- **Contraste conferido:** navegação, selos de fonte, texto
  secundário, bordas do AMOLED e destaque do player foram corrigidos
  e testados em todas as paletas, nos temas claro, escuro e AMOLED.
- **Alvos de toque de 48:** chips, botões de filtro, rodapé
  Limpar/Aplicar, botões do Detalhe e controles do player não ficam
  mais abaixo do tamanho mínimo.
- **Fonte do sistema respeitada:** o tamanho de fonte do aparelho
  multiplica o ajuste do aplicativo, com piso de leitura, e os
  cartões crescem junto em vez de cortar título e metadados.
- **Foco da TV visível e exato:** sobreposição neutra no tamanho e
  formato do controle, perfis e configuração rápida nascem com foco,
  e o foco por teclado no computador também aparece nos cartões.
- **Leitura por acessibilidade:** perfil anuncia nome, PIN e perfil
  atual; calendário anuncia o dia de hoje; botões principais não
  duplicam mais o rótulo.

## Player e TV fraca

- **Player dentro do PotePlay:** a tela separada que parecia outro
  player foi removida do caminho interno. Na TV o vídeo toca na tela
  do próprio aplicativo, com os controles do PotePlay. Player
  externo continua existindo só quando a pessoa escolhe MPV, VLC ou
  o player do aparelho.
- **Casa de 1 GB:** ao abrir vídeo, o catálogo suspende sem perder
  estado, caches leves soltam, a base local e o guia de canais saem
  da memória depois de gravar e voltam do disco ao sair. Vale para
  episódio, filme, trailer, canal ao vivo e canal embutido.
- **Cérebro central de memória:** uma decisão só para buffer,
  qualidade, imagens, animações, pré-carga, extensões e desfoque,
  conforme a memória livre real. Apertou, degrada suave durante o
  vídeo e avisa quando uma fonte mais leve pode tocar melhor; sobrou,
  restaura sem recarregar o catálogo.
- **Fonte compatível antes de abrir:** fonte que o Media3 não toca
  sai da fila automática, erro de formato não repete fontes irmãs e
  qualidade desconhecida não finge ser leve. A lista manual de
  Fontes continua mostrando tudo.
- **Áudio por software quando falta decoder:** AC3, EAC3, DTS e
  TrueHD ganham caminho por software depois do hardware, para TV
  sem decoder desses formatos.
- **Capacidade pelo aparelho, não pelo nome:** celular fraco recebe
  o mesmo cuidado de TV fraca; TV forte não é capada como se fosse
  fraca.
- **Diagnóstico por QR:** Sobre, Diagnóstico, Copiar pelo celular
  mostra QR grande e código curto, com prévia exata do que vai ser
  copiado e sem token ou dado pessoal.

## Biblioteca, descoberta e serviços

- **Histórico:** episódios e filmes recentes com data e hora, abrir,
  continuar, apagar um item ou limpar tudo, respeitando modo
  privado, adulto e perfil infantil.
- **Animes da temporada:** carrossel da temporada atual pelo AniList
  público, com grade completa e opção de ligar ou desligar.
- **Configuração rápida guiada:** depois de criar perfil e também
  pelas Configurações, com permissões explicadas na hora certa,
  logins opcionais e interesses que já arrumam carrosséis e abas.
  Dá para pular e refazer.
- **Configurações avançadas:** interruptor geral por perfil,
  desligado por padrão; a subcategoria Avançado aparece dentro de
  cada grupo só com o interruptor ligado e nunca em perfil infantil.
- **Continuar assistindo pela ordem certa:** ordenado pelo que foi
  assistido por último de verdade, não pelo que entrou por último
  na lista.
- **Cast pelo episódio:** enviar episódio para Chromecast pelo menu,
  sem tocar local antes. A transmissão real ainda precisa do teste
  no aparelho e na rede da casa.
- **Base local mais segura:** pôster baixado tem teto de tamanho,
  cache de imagens tem teto em bytes e a base de texto grava mesmo
  com pouco espaço livre, para liberar memória no player sem perder
  a busca offline.

## Limites honestos desta versão

- A fluidez na TCL fraca, a transmissão Cast e a captura automática
  de token do AniList ainda precisam de prova em aparelho. O login
  do AniList continua pelo fluxo atual até o redirecionamento próprio
  ser registrado.
- Se o vídeo falhar na TV, o erro fica na tela do PotePlay com a
  opção de trocar de fonte e o diagnóstico pode ser copiado pelo
  celular pelo QR.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.0-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.0-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.0-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.0-instavel-windows-x64.zip`

Quem já tem a 0.1.15 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.15-instavel...v0.2.0-instavel
