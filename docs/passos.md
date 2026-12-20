# PotePlay — passo a passo até o app finalizado

Ordem decidida em 14/12/2026: interface e usabilidade primeiro (testando
pelo AppImage, redimensionando a janela), depois extensões, depois canais,
por último Android/APK.

## Fase 1 — Interface e usabilidade (agora)
- [x] Protótipo: login Simkl, busca, detalhe
- [x] Home real: banner, em alta, calendário, histórico
- [x] Detalhe completo: episódios, marcar assistido, minha lista
- [x] Descobrir completo: filtros combináveis (ano, gênero, país, tipo,
      nota, temporada) com paginação total
- [x] Minha Lista: tela com as listas do Simkl
- [x] Calendário: tela própria Semana/Mês (colunas dom→sáb, grade do mês)
- [x] Configurações de verdade: tema (vidro/Material), cores, fonte,
      tamanho de texto, layout manual
- [x] Perfis de família locais (emoji, Adulto/Infantil, PIN, tema e Simkl por perfil)
- [x] Polimento: animações, foco de teclado/controle, acessibilidade

## Fase 2 — Extensões e player
- [x] Instalar extensão por endereço (protocolo Stremio)
- [x] Botões Assistir (automático) e Fontes (manual, filtro por extensão)
- [x] Tradução de episódios (anime corrido x temporada)
- [x] Player libmpv no PC (media_kit), interface minimalista aprovada,
      pular abertura/encerramento, progresso salvo, marcar assistido
- [ ] Player Android: Media3 ou libmpv, mesma interface
- [x] Fontes em streaming (sequencial padrão/simultânea), hierarquia
      de extensões, Loja via catálogo instalado, Configurar, atualizar
      sem duplicar
- [x] Repositórios instaláveis de extensões (lista por endereço,
      catálogos de extensão opt-in por perfil na Home, só Simkl padrão)
- [x] Esportes ao vivo via extensão (card horizontal, capa dividida,
      escudos, placar e AO VIVO quando a extensão entrega)

## Fase 3 — Canais
- [x] Aba Canais: listas M3U/M3U8 do usuário (URL, arquivo ou colar),
      sem lista embutida
- [x] Grade com logo/número/nome, busca, grupos, favoritos,
      numeração editável, EPG XMLTV opcional (agora/a seguir),
      prévia ligável/desligável (desligada padrão), tocar abre o player
- [x] Xtream Codes (servidor/usuário/senha do usuário, categorias,
      canais ao vivo, EPG curto) e Stalker/MAG (portal + MAC,
      create_link ao abrir) — credenciais só locais
- [x] TV aberta como ponte (PC explica; Android abre o app de TV
      do sistema via intent)

## Fase 4 — Android e distribuição (rumo à 0.1.0)
- [ ] APK celular instalável (workflow do GitHub Actions enviado
      uma vez pelo Leandro) e player Android validado
- [ ] APK na TV fraca (armeabi-v7a), testes na TCL de 1 GB,
      navegação de controle de verdade
- [ ] Login por código na TV (registro Simkl tipo TV)
- [ ] Executável Windows (.exe) compilando no GitHub
- [ ] Keystore próprio, release 0.1.0 no GitHub com
      APK + AppImage + EXE e changelog curto
- [ ] Abrir o repositório ao público
- [ ] Depois da 0.1.0: pareamento/sincronização por rede local
      (LAN, sem internet/nuvem; tela de Aparelhos conectados) e,
      em seguida, Chromecast (celular vira controle, app em
      segundo plano) — ideias do Leandro em 18/12/2026, detalhe
      na fila em docs/levas.md

## Fase 5 — Sustentação (futuro, ideia do Leandro em 17/12/2026)

Só depois do app perfeitamente funcional e rodando bem em tudo —
aí pensar nos upgrades pra o projeto não morrer.

- [ ] Assinatura opcional bem baratinha (tipo R$ 1–2) pela nuvem
      própria: PC/celular/TV sincronizados (perfis, configurações,
      extensões, canais). Pagamento pela exclusividade/comodidade
      do serviço, não por desbloquear o app nem por conteúdo —
      o app é catálogo sobre o Simkl + ferramentas da comunidade,
      aberto e gratuito; o serviço financia o projeto.
- [ ] Com o financiamento, quem sabe uma versão no navegador
      (começando como painel de conta/catálogo sincronizado).

## Versionamento (regra do Leandro, 18/12/2026)
A faixa **0.0.5x é polimento final** no PC; depois pula pra
**0.1.0** (não 0.0.60), a versão que sai com os executáveis
(APK, AppImage e EXE) nas releases do GitHub. Dígitos: primeiro
= versão completa, app 100% fechado e perfeitamente usável em
qualquer plataforma (0→1); segundo = grandes updates/adições;
terceiro = correções e pequenas modificações.

## Notas 0.0.15
- AppImage volta a embutir libmpv + ffmpeg/codecs completos e prefere
  o embutido (libmpv do sistema pode vir sem codecs). Diagnóstico de
  versões em Configurações → Sobre. Smoke test em
  `app/tool/smoke-test.sh` (ldd + Xvfb) rodado e aprovado.
- APK: Android SDK/JDK instalados na VM, mas o Gradle não compila
  aqui porque o sandbox bloqueia o socket TCP do daemon do Gradle
  ("Other TCP connections is turned off"). Caminho: GitHub Actions
  (workflow pronto) ou máquina sem esse bloqueio.

## Notas 0.0.16
- Configurações refeitas em categorias (ícone, título, resumo do
  valor atual), subpágina por categoria, duas colunas em janela
  larga, busca nas configurações; client_id escondido atrás de
  "Avançado" e oculto.
- Player ao vivo blindado (bug: live da Pluto fechava o app): erro
  de stream vira tela amigável com "Tentar de novo", timeout de
  abertura (20s) + watchdog (25s), headers/User-Agent da fonte e
  do canal (#EXTVLCOPT, sufixo |Header=valor, proxyHeaders de
  extensão), prévia de canal protegida e rede de segurança global
  de erros. Smoke test agora também sonda um HLS público.
- Player otimizado pra APU (Ryzen 4600G, vídeo travando com queda de
  FPS): hwdec auto-safe, vo gpu, cache/demuxer de rede maiores
  (150MiB/120s), framedrop, video-sync display-resample, escala
  bilinear no automático. Configurações → Player e fontes:
  decodificação por hardware liga/desliga e qualidade
  Automática/Alta/Leve (leve reduz escala pra 0.75).

## Notas 0.0.17
- Correção: vídeo abria em janela separada ('package:media_kit')
  ao lado do app. Causa: o ajuste 'vo: gpu' da otimização de FPS
  quebrava o embutimento do media_kit (que usa vo=libmpv pra
  desenhar na textura do Flutter). Removido o 'vo' (e o
  video-sync display-resample, que depende dele); hwdec
  auto-safe continua, decodificando na GPU pra textura.
  Teste de regressão trava o retorno do 'vo'.
- Configurações de vídeo completas em Player e fontes, todas com
  efeito real no motor: decodificador (placa de vídeo segura/auto
  x processador), qualidade, cache de rede (30s/2min/5min),
  legendas (tamanho, fonte, cor, fundo), idiomas preferidos de
  áudio e legenda, pular abertura (automático/botão/desligado) e
  continuar de onde parou liga/desliga.
- Reorganização: Configurações → Canais gerencia playlists
  (adicionar M3U, renomear, reordenar, remover); catálogos saíram
  de Extensões pra nova categoria Tela inicial (gerenciador de
  carrosséis: padrões Simkl, Adicionar catálogo Simkl/extensão,
  reordenar/remover, por perfil); Extensões = só gerenciar + Loja.
- BUG Loja corrigido: catálogo de mídia comum não é loja — botão
  e tela só com catálogo tipo addon e itens com manifest.

## 0.0.18 (15/12/2026)
- Idiomas: áudio/legenda primário e secundário com lista grande de
  idiomas; sem primário cai pro secundário, sem nenhum usa a 1ª faixa.
- FPS: hwdec auto-copy (copy-back) no modo placa de vídeo, textura com
  teto na janela, HUD com throttle — vídeo embutido e fluido.
- Configurações > Extensões gerencia direto (sem botão Gerenciar);
  Loja no topo com estado vazio e campo de repositório.
- Detalhe: fanart desce até perto dos botões e some em degradê pro fundo.

## 0.0.19 (15/12/2026)
- Detalhe em janela larga: fanart estende 280px além do banner e o
  degradê dissolve até a cor do fundo, igual ao estreito.
- Barra inferior (estreito): só ícones, sem texto comprimido.
- Tema Vidro descartado: só Material (mais leve, sem blur); quem
  estava em vidro migra automaticamente.
- Versão no título da janela ("PotePlay 0.0.19") pra identificar a
  build ao abrir (Gear Lever/CachyOS). Constante única em
  `lib/app_version.dart` (título, Sobre, User-Agent); título Linux
  em `linux/runner/my_application.cc` em sincronia manual.
- A 0.0.18 saiu com build antiga embutida (libapp.so dizia 0.0.17,
  cache de build). Correção: `flutter clean` antes do build e o
  smoke test agora extrai o AppImage e confere a string da versão
  dentro do libapp.so — pacote com build velha não passa mais.

## 0.0.20 (15/12/2026)
- Loja vira tela própria: categorias filtráveis + busca; repositórios
  moram dentro da loja (remover/adicionar lá), não na tela de
  Extensões (só instalar por endereço + gerenciar). Campo de
  adicionar loja/repositório só dentro da loja.
- Detalhe largo: fanart alinhado ao centro (topCenter mostrava só o
  topo claro da foto), véu escuro atrás do título, degradê depois do
  banner; título/meta legíveis nos dois temas.
- Botão voltar com fundo atrás (Detalhe e player); botão lateral do
  mouse volta no PC.
- Player interno auditado contra o mpv puro: framedrop voltou ao
  padrão (só vo; decoder+vo só no Leve), skiploopfilter só no Leve,
  filtros de escala forçados fora do Automático, escala dupla do
  Leve corrigida. Sincronia de vídeo exposta (Áudio padrão/Tela).
- Diagnóstico de reprodução: overlay opcional (codec, hwdec real,
  fps, frames descartados) e último resumo em Configurações → Sobre.
- Player alternativo em Configurações → Player: Interno (padrão),
  MPV/VLC do sistema (detecta instalação e avisa se faltar) ou
  player do aparelho (Android intent). Externo abre em janela
  própria com URL/headers/posição; ao voltar, progresso só por
  estimativa perguntada, sem fingir precisão.

## 0.0.21 (15/12/2026)
- Filtro de qualidade das fontes (Configurações → Player e fontes):
  cada qualidade liga/desliga individualmente (4K/1440p/1080p/720p/
  480p/360p ou menor/CAM/sem informação), padrão tudo ligado, nenhum
  teto imposto — teto é desmarcar as maiores. Prioridade: melhor
  qualidade × melhor sinal. Folha de Fontes aplica ao vivo, avisa
  quantas escondeu e tem "Mostrar mesmo assim"; Assistir automático
  respeita filtro+prioridade e avisa se o filtro esconder todas.
- Banner do Detalhe: a suspeita do Leandro estava certa — o fanart
  ficava atrás do fundo da tela, que cobria mais da metade da
  imagem. Agora mora dentro da AppBar, por cima do fundo, degradê
  só como véu transparente no fim do banner, nos dois temas.
- Fontes com a informação completa da extensão: título sem cortar,
  logo, qualidade, HTTP/P2P, seeders, tamanho, dublado/legendado,
  fileIdx, legendas; botão ⓘ abre "Dados da fonte" com todos os
  campos (valores de headers ocultos — podem ter token).
- Configurações → Sobre ganhou "Copiar diagnóstico" (versão, motor,
  decodificador, qualidade, filtro, última reprodução; sem tokens
  nem URLs) pra mandar quando o vídeo travar.

## 0.0.22 (15/12/2026)
- Banner do Detalhe: altura proporcional à largura (21:9 largo,
  16:10 estreito), fundo sólido do tema, capa na frente, título/
  meta abaixo da foto — sem faixa preta nem corte dos olhos.
- Sidebar PC: Configurações separada no fundo da coluna.
- Preto AMOLED opcional no escuro (fundo preto puro, destaque da
  paleta intacto), persistido por perfil.
- Loja: categorias de filtro vindas do repositório/extensão
  (declaradas ou derivadas dos metadados: HTTP, P2P, anime,
  filmes, séries...), com contagem nos chips.
- Qualidades das fontes em chips compactos (ligado = destaque,
  desligado = opaco), em vez de 8 linhas de switch.
- Player com botão Fontes: folha por cima do vídeo, fonte atual
  marcada, trocar abre a nova na mesma posição sem sair do
  player (também na tela de erro: "Trocar de fonte").
- Faixas de áudio/legenda com informação de verdade: idioma por
  extenso, título da faixa, codec, canais, taxa, bitrate e check
  na selecionada. Pseudo-faixas auto/no do mpv fora da lista.
- Atraso/adianto de áudio e legenda ajustável no player
  (−0,5/−0,1/+0,1/+0,5 s, zerar), ao vivo no motor.
- Legenda rápida no player: tamanho, fonte, cor e fundo ao vivo,
  salvos no perfil (mesmos valores das Configurações).

## 0.0.23 (15/12/2026)
- Player: botão de áudio SEMPRE visível, mesmo com uma faixa só —
  o atraso de áudio mora nesse painel e antes ficava inalcançável
  quando não havia escolha de faixa. Atraso de áudio e de legenda
  conferidos presentes e funcionais nos painéis.
- Player: Fontes, Áudio e Legendas agora são painel compacto
  subindo do canto da barra, como extensão do fundo dela — nada de
  folha no meio da tela. Fontes ganhou botão Recarregar: abrir o
  painel reutiliza as fontes já buscadas (cache por título/
  episódio, vale também pra folha do Detalhe); buscar de novo nas
  extensões só quando ele pedir no Recarregar.
- Banner do Detalhe refeito do zero, sem remendo na pilha antiga
  (SliverAppBar/FlexibleSpaceBar/degradê/pôster sobreposto fora):
  fundo do tema atrás de tudo, inclusive atrás do banner; banner
  acima dele, nada sobreposto à capa — nem véu, nem faixa, nem
  degradê, nem botão. Proporção sempre exata (21:9 largo, 16:10
  estreito): a altura é limitada pela janela e a largura acompanha,
  centralizado sobre o fundo quando a janela é larga demais.
  Título/meta e pôster abaixo da imagem, sobre o fundo do tema.
  Causa do defeito no largo: a altura da capa era cortada num teto
  fixo (520px), quebrando a proporção 21:9 em janela larga — o
  cover reduzia a foto a uma faixinha e o degradê + área do título
  viravam um blocão da cor do fundo logo abaixo. No estreito o
  teto não mordia, por isso funcionava. Teste de widget trava
  proporção/altura, ausência de degradê e título abaixo da capa.
- Fluidez/travamento do vídeo NÃO mexidos nesta versão (adiado de
  propósito). Observação do Leandro pra 0.0.24: o vídeo na janela
  separada rodou perfeito, o embutido trava — foco da próxima
  versão é só isso.

## 0.0.24 (15/12/2026)
- Banner do Detalhe esticado: largura inteira da janela sempre,
  altura proporcional (21:9 largo / 16:10 estreito, teto de
  60%/50% da altura da janela; quando o teto morde, o cover apara
  um pouco da vertical sem faixinha nem blocão). Pôster/título/meta
  sobre a parte inferior da imagem, degradê dissolvendo pra cor do
  fundo atrás do texto — atrás do texto aparece o banner, não o
  fundo sólido.
- Detalhe: emissoras/estúdios/diretor e gêneros com limite de 6
  chips + botão "Mais N" com seta pra expandir/recolher, sem
  inundar a tela.
- Fontes fora do player no modo compacto/celular: tela própria
  (filtros em cima, lista rolando embaixo), sem aba deslizante.
  No largo continua folha; dentro do player o painel lateral fica
  como estava (aprovado pelo Leandro).
- Próxima versão: foco só no vídeo embutido travando (na janela
  separada rodou perfeito, embutido trava).

## 0.0.25 (15/12/2026)
- Banner do Detalhe em padrão fixo, independente do formato:
  do topo até a borda entre o pôster e as emissoras. Altura só
  pela altura da janela (52%, piso 360, teto 460) — alargar a
  janela não levanta a borda inferior. Imagem preenchendo o
  espaço todo (cover, sem faixa estreita), descendo atrás do
  pôster e do título/meta e terminando logo abaixo do pôster,
  antes dos chips, nos dois formatos.
- Próxima versão: foco só no vídeo embutido travando (na janela
  separada rodou perfeito, embutido trava).

## 0.0.26 (15/12/2026)
- Detalhe no desenho da referência do Leandro: outdoor grande
  atrás de TODO o bloco superior — pôster à esquerda,
  título/meta/chips (translúcidos)/botões/sinopse sobre a
  imagem, degradê dissolvendo pra cor do fundo só depois da
  sinopse. Faixa do fundo só embaixo, nada cortando a imagem
  no meio do pôster (defeito da 0.0.25 no largo). Elenco e
  episódios fora do bloco, sobre o fundo.
- Próxima versão: foco só no vídeo embutido travando (na janela
  separada rodou perfeito, embutido trava).

## 0.0.27 (15/12/2026)
- Detalhe sem outdoor/banner atrás do bloco superior (decisão
  do Leandro: padrão sem outdoor). Layout limpo sobre o fundo
  do tema: pôster à esquerda, título/meta e logo abaixo
  emissoras/estúdios/diretor e gêneros aproveitando o espaço
  ao lado do pôster, economizando espaço vertical.
  Botões/sinopse/elenco/episódios em largura total embaixo.
- Próxima versão: foco só no vídeo embutido travando (na janela
  separada rodou perfeito, embutido trava).

## 0.0.28 (15/12/2026)

- Detalhe no modo PC: episódios saem do carrossel de baixo e
  viram lista na coluna direita (380px), aproveitando o espaço
  ao lado da sinopse/elenco. Cabeçalho com botões arredondados
  de temporada como filtro (sempre pelo menos Temporada 1,
  inclusive anime), chips em ordem crescente, recolhido em até
  2 linhas com Mostrar mais; expandido mostra todos com
  Mostrar menos; selecionar temporada recolhe sozinho; busca
  de temporada só com mais de 12. Abaixo, lista rolável dos
  episódios da temporada (miniatura, título, data/duração,
  marcar assistido, toque abre Fontes). Compacto e TV seguem
  com o carrossel embaixo. Sem LayoutMode.tv ainda: PC é o
  layout PC ou automático em desktop com janela >= 900px.

## 0.0.29 (15/12/2026)

- Detalhe PC: conjunto conteúdo + coluna de episódios
  centralizado com largura máxima de 1320px. A coluna fica
  logo depois do conteúdo principal, sem o buraco no meio
  que a 0.0.28 criava em janela larga (coluna colada na
  borda direita, sinopse com largura de leitura à esquerda).

## 0.0.30 (15/12/2026)

- Detalhe PC em proporção cheia: fora o teto de 1320px (sobrava
  vazio dos lados). Conteúdo + coluna ocupam a largura toda com
  margem de 24; coluna de episódios proporcional (28% da janela,
  400–540px, miniatura 128), pôster proporcional (152/184/208
  conforme a largura), título headlineSmall, meta/chips maiores,
  sinopse bodyLarge em largura total do conteúdo, elenco maior
  (112) em janela >= 1200.
- Verificação visual obrigatória (skill professional_app_ui):
  novo `test/visual_detail_test.dart` com prints golden do
  Detalhe em 1920/1280/400 (`test/goldens/`) e asserções de
  geometria (margem 24, coluna na margem direita, pôster
  proporcional); prints olhados antes de fechar.

## 0.0.31 (15/12/2026)

- Detalhe usando tudo que o Simkl oferece (app de rastreio):
  notas separadas com votos (Simkl/IMDb/MAL), rank, taxa de
  abandono, estatísticas da comunidade (assistindo/querem/
  assistiram/pausa/abandonaram/total), duração, país, idioma
  original, classificação etária na tela, título em inglês,
  títulos alternativos, datas (estreia/último episódio/
  lançamento/Brasil + todas as regiões), horário de exibição
  (airs), temporada/anos, orçamento e bilheteria (filme),
  trailers e vídeos do YouTube, relacionados, recomendados
  pela comunidade e similares (carrosséis clicáveis).
- Minha lista vira controle completo de rastreio: chips de
  estado (Quero assistir/Assistindo/Assistido/Em pausa/
  Abandonado) + caixa editável de episódios assistidos
  (-/+, digitar e Salvar, barra de progresso), sincronizando
  no Simkl (marca os primeiros N, desmarca o resto, ajusta o
  estado para Assistindo/Assistido conforme o progresso).
- TMDB embaixo ("Mais do TMDB") só com o que não repete o
  Simkl: onde assistir no Brasil (streaming/grátis/aluguel/
  compra com logo), criação, coleção/franquia, palavras-chave
  e tagline. Sinopse localizada e elenco do TMDB ficam.
- Verificação visual 1920/1280/400 olhada (topo + rolado);
  a foto do 400 pegou estouro da linha do contador, corrigido
  com Wrap antes de fechar.

## 0.0.32 (15/12/2026)

- Minha lista sai da faixa inteira embaixo dos botões e vai
  compacta pro espaço vazio abaixo dos gêneros, ao lado do
  pôster (largura máxima 640, chips menores, padding 12),
  sem perder estados nem a caixa de episódios. No estreito
  (400) o rótulo "Episódios:" fica em cima e o stepper numa
  linha só, com Salvar virando botão de ícone (✓).
- Verificação visual 1920/1280/400 olhada; teste de
  geometria trava Minha lista à direita do pôster e abaixo
  dos gêneros. A foto do 400 pegou quebra feia/overflow do
  stepper, corrigido antes de fechar.
- Removido o "Avançado"/client_id editável de Conta Simkl
  (risco de uso mal-intencionado): client_id embutido fixo,
  override salvo antigo ignorado e limpo na abertura.
- Aparência ganha a seção Geometria: botões grandes de
  pré-configuração com símbolo da forma dentro (Quadrado /
  Suave / Arredondado — padrão atual / Bem redondo),
  aplicando de verdade em botões, chips, cards, campos,
  painéis/diálogos/folhas e nos raios fixos do código
  (pôsteres, miniaturas), por perfil. Texto e layout deixa
  de ser categoria própria e vira seção dentro de
  Aparência. Print golden da Aparência olhado
  (`test/goldens/aparencia-geometria.png`).
- Configurações: "Conta Simkl" vira "Contas", com seções
  Conta do app (ainda local, sem conta — texto honesto),
  Conta Simkl e Conta TMDB (sinopse/elenco/chave moram na
  seção TMDB; a categoria "Sinopse e elenco" some). Contas
  futuras entram ali como seção nova.

## 0.0.33 (16/12/2026)

- Geometria padrão de fábrica = Bem redondo, já ativado sem
  precisar clicar (quem escolheu outra mantém a escolha).
- Layout ganha TV (Automático/PC/Celular/TV): barra lateral,
  foco bem visível pra direcionais+OK+voltar, episódios em
  carrossel embaixo (coluna direita é só do PC). Segurar OK
  (ou toque longo) num episódio abre menu: marcar este e
  todos os anteriores como assistidos, ou marcar/desmarcar
  só este — sem caçar o botãozinho.
- Bug do Início corrigido: um arquivo do CDN do Simkl
  falhando não derruba mais a Home inteira (antes o
  Future.wait fazia tudo dar "não deu para carregar o
  catálogo", nem catálogo de extensão aparecia). Agora cada
  arquivo é independente, cache velho serve de reserva e,
  se o Simkl cair, histórico + catálogos de extensão
  continuam na tela com aviso e tentar de novo.
- Pular abertura/encerramento só com tempos reais
  (capítulos do arquivo); sem essa informação, nenhum botão
  e nenhum chute de 90s.
- Tema claro: textos brancos fixos viraram cores do tema
  (filtros do Descobrir, meta dos cards, placeholders);
  branco só sobre imagem/vídeo. Print golden em claro.

## 0.0.34 (16/12/2026)

- Bug grave do Início, causa real achada: nos arquivos do
  CDN (data.simkl.in), `runtime` vem em texto ("25m",
  "2h 9m") e o cast pra número lançava exceção no parse,
  fora do try — derrubava a Home inteira sempre (entrou na
  0.0.31 com o campo duração; a 0.0.33 tratou rede, não o
  parse). Correção: parse defensivo de todos os campos
  (runtime texto→minutos, tipos errados não lançam), item
  malformado é pulado, arquivo malformado não derruba o
  outro. Tela de falha mostra o erro real com botão
  "Copiar erro". Validado no app rodando com rede real:
  Home carregou banner + carrosséis (20 filmes, 20 séries,
  20 anime, 20 calendário) e salvou cache; print em
  `app/home-validacao-0034.png`. Testes novos em
  `test/home_cdn_test.dart` (formato real do CDN, JSON
  quebrado, rede caindo com diagnóstico).

## 0.0.35 (16/12/2026)

- Logo oficial do Leandro (pote verde + play dourado): ícone
  Android/AppImage, sidebar, Sobre e README.
- Banner da Home: degradê suave em qualquer largura (sem faixa
  preta no largo) + sombra no texto; hover do card recortado no
  próprio card (não vaza pros filtros do Descobrir).
- Clicar num ator abre a filmografia (`PersonPage`); título da
  filmografia resolve no Simkl pelo id TMDB.
- Busca com modos TMDB — Títulos (Simkl) / Pessoas / Estúdios /
  Coleções / Palavras-chave — e cliques do Detalhe
  (emissora/estúdio/diretor/criador/coleção/palavra-chave)
  abrindo a lista certa; gênero abre o Descobrir filtrado.
- Sem chave TMDB: busca normal do Simkl. Com chave: tudo do
  TMDB ativado por padrão, com toggles em Contas → TMDB
  (sinopse localizada, títulos em português, elenco e
  filmografia, extras do Detalhe, busca ampliada) e texto
  explicando as vantagens. Desligar títulos em português volta
  ao título do Simkl.

## 0.0.36 (16/12/2026)

- Busca e Descobrir numa aba só (Descobrir): campo de busca no
  topo (lupa só no campo), chips Todos/Filmes/Séries/Anime +
  Pessoas/Estúdios/Coleções/Palavras-chave (TMDB) na mesma
  fileira; filtros do Descobrir valem também pros resultados da
  busca (aplicados localmente). Aba Busca removida; Ctrl+K, `/` e
  ícone da Home focam o campo.
- 429 do Simkl tratado: fila serializada, espaçamento entre
  chamadas, GETs iguais coalescidos, Retry-After + backoff,
  cooldown global, mensagem amigável e cache (RAM + disco)
  servindo resultado vencido com aviso em vez de erro.
- Cache em armazenamento local com limite (% do espaço livre
  com teto, reserva de 200 MB, LRU), padrão 5%/50 MB,
  configurável em Configurações → Armazenamento.
- Minha lista vira split button (estado | seta) com opção
  "Não adicionado" pra remover da lista/histórico;
  episódios+Salvar ao lado, ocupando menos espaço.
- Correção EGL do player no Linux (media-kit PR #1466 via
  dependency_override fixado no commit): volta o H/W rendering
  que o Flutter 3.38+ tinha quebrado (S/W rendering =
  engasgo no vídeo embutido).

## 0.0.37 (16/12/2026)

- Cota diária do Simkl (500 consultas/dia no free) tratada de
  verdade: mensagem humana com o tempo até liberar (sem
  "40550 s" cru), cooldown só bloqueia chamada autenticada
  (episódios/detalhe públicos não ficam presos), token só
  onde é exigido (consulta pública não gasta cota) e cache
  agressivo (histórico/biblioteca 5 min, detalhe 24 h,
  episódios 6 h, busca/descobrir 15 min).
- Detalhe no modo TV: episódios logo abaixo da descrição e
  acima do elenco (linha de temporadas + linha de episódios);
  foco só de episódio em episódio (ícone de assistido vira
  indicador); OK rápido assiste direto se "Assistir
  automático" estiver ligado (novo interruptor em
  Configurações → Player e fontes, ligado por padrão), senão
  abre Fontes; segurar OK ou botão de opções abre o menu do
  episódio (assistir, fontes, marcar/desmarcar, marcar
  anteriores).
- Navegação sem barra superior solta: Home perde
  atualizar/busca/calendário/perfil do topo — Calendário vira
  destino da navegação (entre Minha Lista e Canais, carrega
  só na primeira abertura), busca mora no Descobrir, perfil
  fica na coluna/cabeçalho e atualizar é re-clicar no Início
  (idem Calendário). Modo TV escolhe em Aparência →
  Navegação na TV (botões grandes com desenho, estilo
  Geometria): coluna à esquerda ou cabeçalho no topo
  (perfil à esquerda, destinos no meio com ícone + nome,
  Configurações no canto); PC mantém a coluna, celular a
  barra inferior.

## 0.0.38 (16/12/2026)

- Simkl continua a base; requisições reduzidas ao máximo:
  biblioteca/histórico viram cópia local completa sincronizada
  pelo modelo oficial de duas fases (`/sync/activities` como
  portão, no máximo 1×/15 min; fase 1 uma chamada
  `/sync/all-items`; fase 2 delta `date_from` só se balde de
  lista mexeu; remoção só via `removed_from_list` +
  `extended=simkl_ids_only`). Trocar status/tipo = 0 chamadas.
  Escrita própria reflete na cópia na hora. Caches mais longos
  (busca 24 h, Descobrir 6 h, detalhe 72 h, episódios 24 h,
  estado assistido 24 h, CDN trending/calendário 6 h
  compartilhado Home×Calendário), stale servido em qualquer
  erro. Contador de consultas restantes no Sobre (headers
  X-RateLimit-*, persistido).
- Base local de texto pré-carregada automaticamente
  (`lib/local_base.dart`, até 6000 títulos, capas só
  caminho/URL — imagem sob demanda): alimenta de Home,
  Descobrir, busca, Detalhe, biblioteca e, com chave TMDB,
  populares TMDB 1×/24 h. Sem cota/rede, busca e Descobrir
  respondem da base local.
- Busca híbrida fechada pelo Leandro: com TMDB, filme/série
  puxa do TMDB (o que existe nos dois) e a base local
  complementa com o que só o Simkl tem; anime sempre Simkl;
  sem TMDB, tudo Simkl. Filtros da busca só os comuns aos
  dois (tipo, gênero comum, ano, nota); país/formato/ordem
  ficam na navegação do Descobrir. Rastreamento sempre Simkl:
  item TMDB resolve pro Simkl no Detalhe antes de episódios/
  marcação; anime resolvido adota o tipo anime do Simkl
  (numeração corrida, sem temporada).
- Fila local de alterações pendentes: toda edição (estado da
  lista, episódio marcado/desmarcado, filme assistido, remoção)
  vale na hora no aparelho (cópia local + estado salvo) e, se o
  Simkl estiver indisponível (cota diária, rede, 5xx), o POST
  fica guardado numa fila persistida por conta (SharedPreferences,
  não o cache em disco que pode estar desligado) e sobe sozinho
  antes da próxima sincronização da biblioteca. Mesma alteração
  de novo substitui a anterior; remover o título limpa as
  pendências dele; erro permanente (título não reconhecido,
  sessão expirada) não entra na fila e aparece na tela. Contas →
  Simkl mostra o que falta subir (título + o que é) e o botão
  "Forçar sincronização" (sobe a fila + relê a biblioteca sem o
  portão de 15 min). Progresso de reprodução já era local
  (`PlaybackProgress`); nota do usuário ainda não tem UI, então
  não há o que enfileirar dela por ora.

## 0.0.39 (16/12/2026)

- EGL confirmado no PC do Leandro: player embutido não trava
  mais. Bug novo: abrir episódio empilhou ~5 players tocando ao
  mesmo tempo (áudio simultâneo). Causa: `_play` sem trava de
  reentrada — busca de fontes leva segundos, toque no episódio
  sem feedback, cada clique repetido disparava outro player.
  Correção em camadas: `_play` ignora reentrada com aviso
  ("Já estou abrindo"), `PlayerGate` em `player.dart` garante um
  player por vez no app inteiro (interno/externo, filme/
  episódio/canal), folha de Fontes e menu do episódio também
  não empilham, clique duplo numa fonte não abre dois players.
  Teste novo `test/player_gate_test.dart`; 158/158.
- Tela de carregamento ao clicar em episódio/Assistir (pedido
  do Leandro ao testar a correção acima: ele clicava várias
  vezes porque nada na tela dizia que estava carregando — o
  "Procurando…" só aparecia no botão do topo). Agora o clique
  pula na hora pra `PlayLoadingPage` (logo pulsando, título +
  temporada/episódio, barra indeterminada, "Procurando a
  melhor fonte…", botão Cancelar alcançável pelas setas, sem
  foco inicial pra OK repetido não cancelar sem querer;
  respeita reduzir animações). Ao achar fonte, o player
  substitui a tela de carregamento na pilha
  (`openPlayer(replaceCurrent: true)`) — voltar do vídeo cai
  no Detalhe; sem fonte/só P2P, a folha de Fontes entra no
  lugar; player externo fecha a tela antes de abrir. Voltar/
  Cancelar desiste da abertura: a busca em andamento termina
  em segundo plano mas o resultado é descartado, e a trava do
  `_play` só solta quando ela acaba (re-clique nesse meio
  só avisa "Já estou abrindo", sem outra chamada). Sem
  extensão instalada vai direto pra Fontes, sem piscar
  carregamento. Teste novo `test/play_loading_test.dart`
  (fluxo com HTTP falso com portão + goldens 1920/1280/400 e
  1280 claro, olhados).
- Navegação TV: trocar coluna ↔ cabeçalho aplica na hora
  (Shell e Detalhe escutam `appSettings`; antes só trocando de
  modo e voltando). Cabeçalho persiste na página do título
  (`TvTopNavBar` reusado no Detalhe, destinos navegam e voltam
  pra aba; coluna lateral não persiste, só o cabeçalho foi
  pedido). Cabeçalho estreito (<640) esconde a logo pra caber.
- Descobrir: filtros encolhem pra barrinha (busca + resumo dos
  filtros ativos + botão Filtros) ao rolar os resultados ou
  focar neles; reabrem no voltar, no botão Filtros ou ao focar
  a busca. Voltar em dois passos no modo TV (aba ativa): 1º
  reabre os filtros focando o primeiro chip, 2º vai pra
  navegação; já na navegação, voltar é o normal. Foco não
  prende na barra de pesquisa: ↑/↓ saem do campo (←/→ editam).
  Enviar a busca no TV encolhe e foca o primeiro resultado.
- Detalhe TV 16:9: ações (Assistir/Fontes/Trailer) e sinopse
  sobem pra coluna central ao lado do pôster, Assistir com
  foco inicial; chips e rastreio abaixo da sinopse; episódios
  logo depois. Painel lateral à direita (≥1100px) com notas/
  comunidade + informações como UMA parada de foco, sem
  repetir as seções embaixo (títulos alternativos e datas por
  região continuam embaixo). Sem painel, notas/informações e
  o bloco TMDB viram parada de foco própria
  (`DetailSectionFocus`): descer rola até a seção em vez de
  pular por cima, sem passar informação por informação.
  Stepper de episódios adaptado pro controle: pílula única
  focável, ←/→ ajusta o número localmente (PageUp/PageDown
  ±5), OK salva de uma vez, ↑/↓ sai; sem campo de texto nem
  cinco paradas. Split button em pílula mantido (aprovado).
- Player: dois cliques do mouse = tela cheia (antes pausava);
  botão de tela cheia na barra e tecla F; Linux pelo canal
  nativo `poteplay/window` no runner GTK
  (`gtk_window_fullscreen`), Android pelo modo imersivo; sair
  do player sai da tela cheia. Gestos de celular: toque duplo
  nos lados volta/avança 10s, no centro pausa/toca, com aviso
  visual rápido. Atalhos de teclado: espaço/K tocar-pausar,
  J/L ±10s, setas ±5s e volume (só fora do modo TV — na TV as
  setas navegam nos controles), M mudo, N próximo episódio,
  E episódios, S fontes, A áudio, C legendas, Esc fecha painel
  ou sai da tela cheia, Home/End início/fim, teclas de mídia.
  Botão Próximo episódio na barra e painel de Episódios
  subindo do canto como o de Fontes (temporadas agrupadas,
  atual destacado, assistido marcado, abre rolado até o
  atual). Escolher episódio fecha o player devolvendo o
  episódio (`openPlayer` retorna `EpisodeItem?`) e o Detalhe
  toca pelo `_play` (com tela de carregamento); a folha de
  Fontes agora devolve a fonte escolhida e quem abre o player
  é o Detalhe, então o próximo funciona igual no caminho
  manual. Sem lista de episódios (filme/canal), os botões não
  aparecem.
- `docs/levas.md` criado: o que entra em cada build + fila
  (temporadas unificadas de anime, carrosséis Home TMDB,
  recomendações mescladas, enriquecimento de episódios de
  série, calendário TMDB, APK/Actions, player Android,
  contas/nuvem, nota do usuário).
- Testes novos `test/tv_navigation_test.dart` (coluna↔
  cabeçalho na hora, cabeçalho no título, foco do Detalhe TV,
  painel único, stepper, Descobrir encolhe/voltar em 2 passos
  + goldens descobrir-encolhido 1280/400 olhados) e
  `test/player_shortcuts_test.dart` (gestos, atalhos, próximo
  episódio, canal de tela cheia). Goldens detalhe-tv
  1920/1280 atualizados e olhados.

## 0.0.40 (16/12/2026)

- Descobrir: topo de 3 linhas virou 1 linha fixa (busca +
  resumo/contagem + aviso discreto da base local + botão
  Filtros com badge de filtros ativos), sem título próprio
  (o cabeçalho já identifica a aba). Filtros abrem em painel
  flutuante sobre os resultados (grupos Tipo/Refinar/Formato),
  sem empurrar conteúdo e sem abrir/fechar sozinho ao rolar
  ou navegar; fecha clicando de novo, voltando ou tocando
  fora. Abrir restaura o foco no chip selecionado; fechar
  devolve o foco ao botão; voltar fecha o painel antes de ir
  pra navegação. Referências pesquisadas: Netflix (barra
  persistente, categorias na busca), Stremio (filtros de
  acesso fácil, tipo primeiro), YouTube TV (filter-first),
  Plex (estado do filtro visível sem abrir) e guias 10-foot
  (foco restaurado, voltar um nível por vez, sem armadilha).
- Detalhe TV: Minha lista saiu da caixa grande abaixo dos
  episódios e subiu pra mesma linha de Assistir/Fontes/
  Trailer — split button (pílula aprovada) + stepper, só
  botões, todos com 48 de altura. Do Assistir, direita anda
  botão a botão (Fontes → Trailer → estado → − → +) e baixo
  cai nos episódios em ~2 cliques. Stepper refeito: − e +
  são botões focáveis separadamente, contagem "N de M" no
  meio sem ser parada de foco, OK aplica na hora (fila local
  segura se o Simkl estiver fora; sem campo de texto, sem
  etapa de salvar, sem barra de progresso na TV). Card de
  rastreio continua só nos modos PC/celular.
- Detalhe TV: emissoras/gêneros abaixo dos episódios;
  carrossel de episódios (e temporadas) para nas pontas —
  segurar ←/→ no primeiro/último não vaza pro elenco.
- Detalhe TV abaixo do elenco em duas colunas (≥1100px):
  relacionados/recomendados/similares, trailers e extras do
  TMDB na esquerda; caixa de notas/comunidade/informações
  (layout aprovado) na coluna da direita como uma parada só
  de foco, títulos alternativos/datas alinhados abaixo dela
  sem repetir o título "Informações". Estreito empilha com a
  informação primeiro, sem buraco. O painel lateral que
  ocupava a direita do topo na 0.0.39 foi removido; pôster
  do TV um pouco menor (184/160) pra episódios subirem.
- Testes: `tv_navigation_test` atualizado (Minha lista na
  linha das ações, stepper −/+ separados, colunas abaixo do
  elenco) e golden novo `detalhe-tv-abaixo-1920.png`;
  goldens detalhe-tv 1920/1280 e Descobrir atualizados e
  olhados.

## 0.0.41 (16/12/2026)

- Descobrir: botão Filtros logo ao lado da barra de busca
  (o aviso de base local e o resumo vêm depois dele, fora do
  caminho). Painel de filtros com foco preso: escopo próprio
  (`discover-filters-panel`) e handler de teclas — setas e
  Tab andam só entre os controles do painel, sem vazar pros
  resultados atrás; Esc/voltar fecha e devolve o foco ao
  botão; descer além da última fileira (Formato) fecha o
  painel automaticamente e cai no primeiro resultado.
- Detalhe TV: relacionados/recomendados/similares tinham
  sumido — causa achada no cache: `toCacheJson` não guardava
  essas listas, então a segunda visita servia o cache em
  disco fresco (72 h) sem elas e sem nova consulta. Cache do
  Detalhe agora grava a forma completa (`full: true`, com
  relacionados/recomendados/similares, notas, trailers,
  datas) sob chave nova `detail-v2` (entradas antigas são
  ignoradas); base local/busca continuam na forma enxuta.
  Carregando ou falha do detalhe completo mostram aviso
  "Relacionados e similares" com "Tentar de novo" em vez de
  a seção sumir em silêncio.
- Detalhe TV abaixo do elenco reorganizado sem remover nada:
  relacionados/recomendados/similares primeiro na esquerda;
  notas/comunidade/informações e extras do TMDB (onde
  assistir, criação, coleção, palavras-chave) na coluna da
  direita; estreito empilha na mesma ordem.
- Testes: cache completo ida-e-volta em `detail_full_test`,
  foco preso/ordem da barra e relacionados antes do TMDB em
  `tv_navigation_test`; goldens descobrir 1280 atualizados e
  olhados (Filtros ao lado da busca).

## 0.0.42 (16/12/2026)

- Descobrir — botão Aplicar + causa do filtro que não
  atualizava: o painel virou rascunho (`_draft`); mexer em
  tipo/gênero/ano/país/emissora/nota/ordenação/formato não
  consulta nem muda grade/resumo, só **Aplicar filtros**
  (rodapé fixo, sempre visível inclusive no compacto)
  confirma tudo numa consulta só; fechar sem aplicar
  (voltar/Esc, tocar fora, Filtros de novo, descer além da
  última fileira) descarta. Causa do "Séries + Japão
  mostrando tudo": caminho da API estava certo; com a cota
  diária estourada a queda pra base local (`LocalBase.browse`)
  ignorava país e formato e devolvia qualquer série. Base
  local agora filtra tudo (país por código/nome, idioma só
  infere país inequívoco ja→jp etc., formato singular/plural,
  emissora, década); TMDB parseia `origin_country`. Auditoria
  híbrida Simkl×TMDB: gêneros completos, países expandidos,
  emissora/plataforma só com slug documentado (série:
  Netflix/HBO/Prime/Apple; anime: TV Tokyo/Crunchyroll/
  Netflix — slug chutado o Simkl trata como `all` em
  silêncio), década (`2010s`), anos até atual+1, Nota 5+,
  busca com texto filtra país/formato localmente. Idioma
  original NÃO virou filtro: item fino do endpoint não traz
  idioma confiável e filtro decorativo é proibido. Resposta
  velha não pinta a grade; aplicar durante busca enfileira.
- Calendário pessoal (`SimklApi.personalCalendar`): só
  assistindo/quero assistir/em pausa da biblioteca local,
  anime+série+filme, semana (arquivo rolante CDN) e mês
  (arquivo do mês), 0 cota e só baixa o arquivo dos tipos
  seguidos; capa da biblioteca primeiro. Semana com colunas
  dos dias roláveis na altura inteira; capas via
  `LocalPoster` (memória → disco → rede uma vez, LRU do
  `diskCache.getBytes/putBytes`), trocar de aba não rebaixa.
- Crash do canal Pluto (app fechava): token público da VM
  deu 401, reprodução exata do stream não foi possível aqui;
  blindagem pelo caminho do código — prévia de canal
  removida de vez (segundo libmpv/textura vivo sob o player
  cheio, mesma sessão JWT), perfil live enxuto no mpv
  (cache ≤30s, demuxer 32MiB/8MiB, readahead 10s, teto HLS
  4Mbps/1,5 no Leve, hwdec só codecs seguros), sem seek/
  capítulos no live, `setSize` da textura coalescido (600ms)
  com dimensões pares (troca de resolução do anúncio),
  erro/`completed`/travamento >20s reconecta até 3× com
  espera e depois erro amigável, dispose para antes e nunca
  propaga. Só o teste no PC do Leandro confirma o Pluto.
- Canais 3 colunas (≥1000px): categorias com contagem |
  canais | grade de horários do selecionado (EPG completo
  via `Epg.programmesFor`, agora/a seguir curto, botão
  Assistir); toque só seleciona, nada toca na lista;
  680–1000 categorias+canais; compacto chips + toque abre.
- Testes: rascunho/Aplicar/descartar e goldens painel
  1920/1280/400 olhados (rodapé fixo no 400), base local
  país/formato/emissora/década, caminho Simkl com
  país+emissora+década, calendário pessoal 3 tipos +
  semana, canais 3 colunas sem tocar, bytes de capa no
  cache. `calendar_channels_test` novo.

## 0.0.43 (16/12/2026)

- Calendário: botão Semana/Mês com metades iguais e fixas
  (sem o ✓ de selecionado, que empurrava a divisória e fazia
  a largura pular ao alternar).
- Canais TV/PC na organização da referência: categorias 1/4,
  canais 1/4, EPG 1/2 da tela. Grade vira linha do tempo
  larga (régua de horas, blocos proporcionais à duração,
  linha do agora com progresso no programa atual) + restante
  em lista abaixo; Assistir/opções no cabeçalho da grade,
  tile do canal só com estrela no largo.
- Canais mobile estilo YouTube: categorias (Todos/Favoritos/
  pastas da lista) com busca; tocar na categoria vai direto
  pro player no topo (16:9, ~1/4+ da tela, primeiro canal
  dela — sem lista intermediária), voltar fixo no topo
  esquerdo, favorito/opções logo abaixo do vídeo e lista
  rolável com o dedo ocupando a metade de baixo (uma linha
  por canal da categoria com EPG de agora/a seguir e
  progresso; tocar troca o canal sem sair da página).
  PlayerPage ganhou modo `embedded` (sem voltar próprio).
- Descobrir: padrão **Todos** (filme+série+anime misturados;
  limpar filtros volta pra Todos, não Anime). Paginação
  corrigida (grade parava em ~5 linhas: página cheia encolhia
  no filtro local de nota e parecia fim; `rawHasMore` +
  rolagem perto do fim carrega a próxima). Com TMDB, o
  Descobrir usa TMDB também (filtros híbridos mapeados;
  gênero/emissora sem mapa cai pro Simkl naquele tipo, sem
  fingir filtro; anime sempre Simkl); base local só quando
  tudo falha (sem rede/cota), com aviso.
- Seletor visível de fonte no Descobrir (Simkl/TMDB): padrão
  segue a configuração, tocar fixa a escolha (persistida);
  pontinho de acesso sem gastar chamadas (login/cota última
  lida do Simkl; chave/última resposta do TMDB). Vale pra
  busca por título e modos TMDB também.
- Detalhe TV: painel notas/informações/onde assistir **sem
  parada de foco** (só leitura; controle pula pros clicáveis).
  Títulos alternativos abaixo do painel, clicáveis pra buscar
  pelo nome como ele é (romaji/original/outro idioma — Simkl
  e TMDB casam busca por título alternativo).
- Trailer: sai a linha própria do Detalhe; botão Trailer abre
  popup estilo Fontes (folha no largo, tela própria no
  compacto) com carrossel de trailers/vídeos; tocar resolve o
  stream do YouTube (`lib/trailers.dart`, youtube_explode_dart:
  melhor vídeo até 720p + melhor áudio juntados pelo libmpv
  via `audio-file`; reserva muxado 360p) e toca **dentro do
  app** (PlayerPage `ephemeral`: sem progresso/retomar/marcar;
  PlayerGate respeitado). Sem stream: aviso honesto.

## 0.0.44 (16/12/2026)

- Paginação do Descobrir/busca não apaga o carregado: gatilho
  uma vez por tamanho de lista, repetir "mais" carregando é
  ignorado, falha paginando mantém a grade (botão vira nova
  tentativa), página anexada deduplica, cards com chave estável.
- Base local offline reforçada: texto completo compacto em
  pedaços de 400 com prioridade (capa nunca expulsa texto),
  teto 12 mil títulos, pré-carga TMDB 10 páginas/tipo/dia;
  capas da grade otimizadas (TMDB w342, Simkl wsrv w=342 q=75)
  dentro do limite do cache.
- Carrosséis param nas pontas (`CarouselEndStop`): segurar
  ←/→ no primeiro/último item não vaza o foco pra fora da
  lista — Home, relacionados/recomendados/similares, elenco,
  episódios, temporadas, esportes e trailers (episódios TV já
  tinham; recomendados vazavam pros títulos alternativos).
- Busca exibe no idioma configurado: título alternativo acha
  a obra ("Nine to Six"), card mostra o localizado
  ("Das Nove às Seis" em pt-BR). `MediaItem.localizedTitle` +
  idioma guardados e cacheados; resultado Simkl/base local
  ganha o título localizado do TMDB (consulta leve cacheada,
  lotes de 8), nome buscado fica como alternativo pesquisável
  na base local; recurso desligado ou idioma trocado não
  exibe título velho.
- Canais TV/PC como a referência de verdade: categorias 1/4
  e cada linha é botão do canal (1/4 da tela) + EPG dele no
  restante da linha (régua de horas compartilhada, blocos
  proporcionais, linha do agora) — sem coluna separada de
  grade; tocar/OK no canal abre o player. Categorias ganham
  **Esportes** como agregador automático (grupo/nome) além de
  Todos/Favoritos, também no celular.

## 0.0.45 (17/12/2026)

- Canal ao vivo (Pluto) não reproduzia: servidor de live
  barrava o UA do app — canal sem UA próprio agora usa UA de
  navegador (UA da lista/canal sempre vence; VOD mantém o do
  app). Vigia de travamento conta buffering (spinner infinito
  nunca mais: reconecta ou erro amigável) e
  `cache-pause-initial: no` no live.
- EPG vazio: XMLTV `.xml.gz` descomprimido (antes virava lixo
  silencioso), `x-tvg-url` declarado na lista adotado sozinho
  se não há EPG configurado (o do usuário vence; lista antiga
  só ganha ao readicionar ou colar a URL), casamento
  canal×EPG sem acento/caixa/pontuação, título CDATA.
- Detalhe abria outra mídia (vários doramas; "As Células de
  Yumi" 2021 abria o filme "¡Olé torero!" com a capa da
  série): id TMDB não é único entre filme e série e a ponte
  TMDB→Simkl não mandava o tipo nem conferia o candidato,
  cacheando a obra errada. Agora manda `type=movie|tv`,
  valida tipo (série TMDB pode ser anime no Simkl) e ano
  (±1), escolhe o melhor candidato — sem válido, fica sem
  rastreio. Cache da ponte `bytmdb-v2|tipo|id` (envenenado
  abandonado); extras/título TMDB sem queda pra outra rota
  (filme de anime usa rota movie); base local descarta
  entrada envenenada (ano longe do lançamento) e dedupes
  ganharam o tipo junto do id TMDB.

## 0.0.46 (17/12/2026)

- Canal Pluto ainda não reproduzia (EPG e mídia errada
  confirmados resolvidos): a lista M3U por URL **nunca era
  rebuscada** — o token dentro da URL de cada canal (JWT de
  ~24 h nas listas geradas do GitHub) vencia na cópia salva
  e o canal ficava em tela preta com spinner, enquanto o
  Arvio abria na hora por buscar a lista de novo. Agora lista
  M3U por URL rebusca sozinha na abertura (falha mantém a
  cópia), tocar em canal com token vencido rebusca antes e
  devolve a URL fresca do mesmo canal, e o botão Atualizar
  existe também pra M3U por URL. Chave do canal virou
  estável (lista + tvg-id/nome, não a URL) pra favorito e
  numeração sobreviverem à troca de token, com migração das
  chaves antigas. User-Agent/Referer vão nas propriedades
  próprias do mpv (`user-agent`/`referrer`), não em
  `http-header-fields` (lá viravam segundo cabeçalho ao lado
  do UA padrão do libmpv). Log do motor (últimas 30 linhas,
  sem query/token) vai pro diagnóstico copiável do Sobre
  quando um canal não abre.
- Esportes mostrava contagem (12) mas lista vazia: os
  filtros compunham em E — pasta selecionada + Esportes =
  interseção vazia, com a contagem global ao lado do nome.
  Categoria virou escolha única (Esportes/Favoritos/pasta
  limpa as outras e a busca; clicar de novo volta pra
  Todos) e a contagem de Favoritos conta só canais que a
  lista mostra.
- Troca de aba com delay de segundos e Descobrir carregando
  de novo: o `IndexedStack` tinha `key: ValueKey(_index)`,
  então cada troca destruía e recriava todas as páginas.
  Sem a chave (e sem AnimatedSwitcher), cada aba mantém
  estado/rolagem/dados e troca na hora; Início/Lista/
  Calendário atualizam em segundo plano ao voltar pra aba,
  mantendo o último dado na tela (sem spinner, sem apagar
  se a rede falhar). Teste severo antes de fechar: páginas
  com chave por perfil (trocar de perfil recria, dados do
  anterior não vazam) e UA de navegador também no player
  externo.

## 0.0.47 (17/12/2026)

Auditoria ampla de fluxos (pedido do Leandro: testes severos)
+ todas as recomendações da comparação Nuvio/Arvio/Stremio
aprovadas por ele, aplicadas em loop (aplicar → bateria de
testes → corrigir → nova bateria) até convergir: 388/388
testes, analyze limpo, app rodando validado (HOME limpo/Xvfb,
Home com catálogo real), AppImage com smoke OK.

- Auditoria corrigida: navegação TV (abas escondidas focáveis,
  Ctrl+K/`/` atrás de rota ou digitando, Esc furando o voltar
  em dois passos, foco invisível do split button), Detalhe/
  Descobrir (setState após dispose, cancelar trailer ignorado,
  rascunho de filtro vazando, vazio com mais páginas sem saída,
  dedupe colidindo ID TMDB entre filme/série), PIN contornável
  pela edição de perfil (agora exige PIN, valida 4–8 dígitos),
  player (progresso apagado em abertura lenta/falha, `_open`
  sem geração trocando fonte errada, erro VOD engolido, live
  reconectando em loop, painel de episódios rolando sozinho,
  próximo episódio não lançado), fontes/extensões (legendas
  externas da fonte entram no player, stream malformado não
  derruba a extensão, teto de bytes, query do manifesto
  preservada, diagnóstico sem token, progresso por perfil),
  player externo (pipe drenado, exit code), auth (refresh
  transitório não desloga), fila pendente (sessão expirada não
  descarta edições), cache em disco/base local (texto offline
  protegido, dados pessoais fora do "limpar cache", match por
  id sem vazar status entre perfis), canais (EPG limpar/TTL
  Xtream/token Stalker + paginação, XMLTV sem fuso +3h, M3U
  vírgula/gz), Simkl (calendário fim exclusivo, force sem
  gastar cota, CDN coalescido, cota por escopo/dia).
- Pular abertura/recap/encerramento por base de dados
  (`lib/skip_segments.dart`): AniSkip (anime, via MAL) +
  IntroDB (via IMDb), modo botão com marcas na timeline;
  capítulo do arquivo vence a base; busca atrás, player não
  espera a rede; falha = sem botão.
- Próximo episódio preferindo mesmo bingeGroup/extensão/
  qualidade; mesmo episódio reusa o último link fresco (2 h)
  sem buscar; link morto cai no erro com Fontes.
- Legendas das extensões buscáveis dentro do painel do player
  (ordenadas por idioma preferido, sub-add + seleção, erro por
  extensão sem derrubar o resto). Áudio/legenda lembrados por
  série e por perfil (LRU 200, inclui "legenda desligada").
- Exportar/importar configuração JSON sem segredos
  (`lib/config_transfer.dart`): PIN (nem hash), token Simkl,
  chave TMDB e senha de lista nunca viajam; URL com segredo é
  cortada e marcada pra reconfigurar; Xtream/Stalker pedem
  reautenticação; import não sobrescreve existente nem
  PIN/login. Clonar perfil sem PIN/login.
- QR pra URLs (`lib/qr_text.dart`, encoder próprio sem
  dependência, validado contra python-qrcode): extensão,
  loja/repositório, lista M3U e config exportada; texto acima
  de 213 bytes cai pra texto selecionável.
- Canais: categoria Recentes (teto 20, ordem assistida),
  limite de conexões local 1–4 (sessão adquirida/liberada,
  avisa em vez de derrubar), catch-up em bloco de EPG passado
  quando a fonte declara (template M3U/flussonic/append/
  Xtream timeshift; Stalker = null honesto).
- Player: relógio + hora que termina no HUD (respeitando a
  velocidade), velocidade 0,5–2x persistida por perfil,
  downmix 5.1/7.1→estéreo persistido, auto-sync leve de
  legenda ("alinhar pela fala atual" + ajuste fino ±0,5/±0,1
  com reset; diferença >10 s avisa e não mexe).
- Episódio novo: banner local na Home a partir do calendário
  pessoal (`lib/episode_alerts.dart`, sem notificação do
  sistema, não repete). Abas visíveis por perfil
  (Configurações sempre, mínimo uma). Busca também nos
  catálogos das extensões (seção "Nas extensões" no Descobrir;
  manifesto antigo sem `extra` atualizado 1×/sessão).
- Download offline só celular (`lib/local_media.dart`):
  Android fora da TV, fonte HTTP, progresso/cancelar/retomar
  via Range, headers da fonte, fora do cache; arquivos locais
  de uma pasta do aparelho.
- Fora de propósito (não vale): Jellyfin/Plex/Trakt, plugins
  JS locais, torrent embutido, debrid nativo, preview de
  trailer ao focar card, Chromecast/iOS.
- Limites honestos: catch-up/download/QR/legenda de
  extensão/pular por base/downmix ao vivo dependem das
  fontes/listas/aparelho reais — confirmação é o teste do
  Leandro (junto do canal Pluto e do trailer, pendentes).
  Limite de conexões é local do aparelho; alerta de episódio
  é banner no app, sem notificação do sistema; import
  Xtream/Stalker chega vazio até reautenticar.

## 0.0.48 (17/12/2026)

Leva fechada a pedido do Leandro após teste da 0.0.47 (pular
abertura perfeito, próximo episódio rápido, QR e exportar config
ok). 398/398 testes, analyze limpo, build limpa, Home validada
rodando (HOME limpo/Xvfb, `home-validacao-0048.png`), AppImage
`PotePlay-0.0.48-x86_64.AppImage` com smoke OK. Sem push.

- **IPTV/Pluto tela preta**: sessão compartilhada da lista
  (JWT com IP de outra cidade) invalidava no meio; canal Pluto
  abre com sessão do próprio aparelho (`boot.pluto.tv/v4/start`,
  cache 3 h, reconexão pede sessão nova), watchdog live 60 s,
  sem troca automática de faixa/slang no live. Confirmação final
  é o canal tocando no PC dele.
- **Biblioteca híbrida local+Simkl**: local funciona sem login
  (status/episódios em SharedPreferences, nunca no cache
  evictável — era o bug "Quero assistir volta pra Não
  adicionado"), Minha Lista única (união sem duplicar), ao
  conectar pareia automático pela fila, Simkl fora usa local e
  sincroniza ao voltar (Simkl = backup); Contas mostra total/
  não pareados + Sincronizar agora. Selo redondo na capa quando
  já está na biblioteca.
- **Continuar de onde parou**: posição exata local (config
  ativar/desativar já existia em Fontes/Reprodução); Simkl
  guarda porcentagem via `/scrobble/pause` (pausar/fechar, uma
  chamada por ação, trava 20 s) e `GET /sync/playback` é a
  reserva quando não há posição local (retenção grátis 7 dias).
- **Trailer**: tenta clientes alternativos do YouTube
  (androidVr/androidSdkless) quando o padrão é barrado, headers
  de navegador na fonte, erro real na tela.
- **Episódio anterior** no player, ao lado do Próximo.
- **Canais de extensões**: catálogos live/TV/esporte do
  protocolo Stremio mesclados na área de Canais (grupo =
  modalidade nos esportes), stream resolvido ao abrir; item
  ao vivo de extensão toca direto, sem Detalhe vazio.
- **Home inteligente**: catálogos de extensão entram
  automaticamente deduplicados por dicionário de sinônimos
  (em alta/trending/populares, novas/lançamentos = conceito já
  coberto pelo Simkl, prioridade ao padrão); duplicada fica
  desativada mas ativável/trocável em Tela inicial; esporte
  ao vivo com prioridade no topo (config), modalidades
  agrupadas; ordenação adaptativa por uso do perfil
  (relevância em degraus, sobe aos poucos).
- **Capas padronizadas**: pôster sempre 2:3 com recorte
  uniforme e textos de altura fixa (carrosséis desalinhados).


## 0.0.49 (17/12/2026)

- Home: Continuar assistindo e Minha Lista sempre os dois
  primeiros carrosséis (fixos, nessa ordem); inteligentes depois.
- Descobrir: filtro "Ocultar o que já está na minha biblioteca".
- Configurações reorganizadas visualmente (grupos, ícones,
  descrições, estado; busca interna por conteúdo).
- Canal ao vivo com gate único + tela de carregamento do
  Assistir (clique repetido não empilha players); logo de canal
  sem corte (formato original); canal 24h de extensão
  identificado como ao vivo e tocando direto.
- IPTV/Pluto de lado a pedido do Leandro (tela preta persiste
  no PC dele; retomar quando ele pedir).

## 0.0.50 (18/12/2026)

Leva da fila montada pelo Leandro na noite de 17/12/2026,
implementada na retomada agendada de 18/12/2026. Entrou tudo
da listinha:

- **Títulos padronizados + categoria Localização**: mesmo título
  no card, Detalhe, busca, fontes, player e calendário
  (`displayTitleOf` como fonte única); padrão idioma do
  aparelho, configuração separada filmes/séries × animes
  (anime aceita romaji/original), busca por alternativos
  continua. Localização reúne sinopse TMDB, títulos,
  dublagem/áudio, legendas e país/idioma de localização —
  movido, não duplicado; busca interna atualizada.
- **Cabeçalho horizontal no PC e na TV**: posição da barra vale
  pros dois; celular mantém barra inferior.
- **Hierarquia ordenável de fontes** (idioma/qualidade/sinal,
  arrastar ou subir/descer): vale Assistir automático, folha de
  Fontes, canal de extensão multi-fonte e canal M3U multi-fonte.
  Idioma inferido do texto da fonte/legendas externas, nunca
  prometido pelo catálogo.
- **Filtro Localizado no Descobrir**: título localizado pro
  país/idioma de Localização, independente do idioma de
  exibição; TMDB `with_name_translation`; Simkl/base local só
  com sinal conhecido (`localizedSignalLanguages`), nunca
  inventado. Descrição honesta: pista, não garantia de
  dublagem/legenda.
- **Menu de opções geral da mídia** (segurar, botão opções do
  controle, botão direito): assistir/abrir, status e remover;
  episódios também com botão direito nas três superfícies.
- **Voltar = cancelar + spinner fantasma corrigido**: Esc,
  voltar do controle e botão lateral cancelam o carregamento;
  cancelar reseta o Assistir na hora e geração invalida o
  resultado tardio (re-clique busca de novo sem a antiga abrir).
- **Home estilo Tanix (lógica)**: cabeçalho lateral opcional
  (ligado por padrão), OK abre grade completa, opções
  oculta/move/fixa; ordem manual respeitada pela adaptativa.
- **Rolagem suave configurável** (ligada por padrão): carrosséis,
  listas, páginas e mouse; desligada = salto instantâneo e sem
  arrastar com mouse, pra aparelho fraco.
- **Quando marca assistido configurável**: porcentagem
  (50–100, padrão 90) e/ou minutos restantes (0–60), o que vier
  primeiro.
- **Status automático Assistindo**: marcar episódio a partir de
  Quero assistir/Não adicionado conhecido move pra Assistindo
  (manual e automático). Regra documentada: Em pausa,
  Abandonado e Assistido são escolha explícita e não são
  atropelados; status desconhecido não mexe (Simkl não
  documenta automação pra hold/dropped).
- **Retomar corrigido**: posição local exata + porcentagem
  Simkl com espera da duração, seek antes do play e verificação
  com re-seek até pousar. Barra de progresso no card do
  episódio (100% verde) e no pôster; pergunta
  continuar/começar do início dentro do player antes de tocar,
  com config perguntar sempre/continuar automaticamente/
  começar do início junto de Continuar de onde parou.
- **Gerenciador de carrosséis padronizado**: cards com alça de
  6 pontinhos (arrastar mouse/toque; controle: focar alça, OK
  levanta, setas movem, OK solta, Esc cancela), pin em qualquer
  posição (pinada fica, livres adaptam — organização dinâmica
  visível), lista principal só ativadas, ativar/desativar em
  Adicionar catálogo com indicador de ativas e duplicadas por
  sinônimo trocáveis; Continuar/Minha Lista nascem pinados
  1º/2º e não desfixam.

Pesquisa UX/UI (Material 3 + 10-foot/streaming) aplicada:
foco visível com escala/contorno, menu de opções único
(segurar = botão direito = Options), barra de progresso fina
na base do card, pergunta de retomada só com progresso real,
gerenciador com alça explícita + alternativa D-pad, cabeçalho
lateral com OK=grade, Localização como categoria própria,
hierarquia como lista ordenável explicada e Back cancelando
busca de verdade. Descartadas com motivo: outdoor/banner no
Detalhe (correção do Leandro em 18/12/2026: só descartado
porque não foi feito da forma correta — não é rejeição ao
conceito; só volta se for feito certo e ele pedir), preview/trailer autoplay ao focar (decoder/rede da
TCL fraca), glass/blur (custo por frame; Material já decidido),
ações só no hover (TV/celular não têm) e carrossel infinito/
alturas variáveis (confunde D-pad e quebra performance).

Ficou na fila: temporadas unificadas de anime e demais itens
antigos abaixo (não couberam sem prejudicar a listinha);
IPTV/Pluto segue de lado a pedido do Leandro; assinatura/
nuvem, launcher/home da TV e reprodução no streaming oficial
continuam fora (futuro/descartado).



## 0.0.51 (18/12/2026)

Leva de 10 itens fechada pelo Leandro: carrossel da Home
finito (20) + card "Ver tudo"; setas de rolagem PC em todos
os carrosséis; tentativas automáticas de fonte por pontos da
hierarquia (limite 5, morta na sessão, aviso, sem sondagem em
segundo plano pra não queimar link assinado); Canais
desativável (padrão ativado); edição completa de lista IPTV
com o mesmo formulário nos dois lugares; filtro por fonte em
Canais; estilos lista EPG/grade/compacta lembrados por
perfil; contraste automático de logo (`smart_logo.dart`);
fora bottom sheet (`floating.dart`: Fontes centralizada,
opções ancoradas); Fontes com filtros idioma/qualidade,
ordenação, última fonte marcada e topo numa fileira só.
IPTV/Pluto de lado; outdoor não reintroduzido (conceito não
rejeitado). Detalhe em `docs/levas.md`.

## 0.0.52 (18/12/2026)

Leva de 6 itens fechada pelo Leandro à noite: formato de
tela no player (Caber/Preencher/Esticar/16:9/4:3/21:9 +
zoom, botão/painel/atalho R, lembrado por perfil e mídia);
espaçamentos na grade 4/8 com stepper respirando pra
3 dígitos; painel de informações do Detalhe sem corte e
carrossel com respiro nas pontas; D-pad pra cima de
Similares/Recomendados passando por Relacionados; títulos
alternativos + Mais do TMDB em linhas largura cheia embaixo
(coluna direita só com o painel); destaque hover/foco forte
recortado na geometria (pílula sem sombra quadrada).
IPTV/Pluto de lado; outdoor não reintroduzido. Detalhe em
`docs/levas.md`.

## 0.0.53 (18/12/2026)

Leva de 9 itens + 2 extras fechada pelo Leandro à noite:
clique esquerdo pausa/reproduz convivendo com duplo tela
cheia; Home estática (organização só ao sair/voltar, menu do
carrossel na hora, altura reservada carregando); card pelo
formato real da imagem (pôster/quadrado-logo/horizontal sem
corte); carrossel de streamings + página do serviço no molde
do ator com filtros básicos nos dois; check redundante fora
do Adicionar catálogo; nota do usuário 1–10 no Simkl/local/
fila; recomendações mescladas Simkl+TMDB sem duplicar;
foto/sinopse de episódio TMDB sobre lista Simkl; carrosséis
TMDB no gerenciador com dedup por sinônimo; perfis com
abertura opcional ao iniciar, cards centralizados e PIN com
teclado numérico próprio; busca em Adicionar catálogo/
Carrosséis ativos e relevância treinada pelo que assiste.
494/494 testes, analyze limpo. IPTV/Pluto de lado; outdoor
não reintroduzido. Detalhe em `docs/levas.md`.

## 0.0.54 (18/12/2026)

Feedback da 0.0.53 fechado pelo Leandro à noite: Home com
cache local das fileiras (extensão/TMDB/streamings) em
stale-while-revalidate — voltar mostra o salvo e renova pelo
fundo sem esvaziar; card quadrado de verdade e grade completa
com molde pelo formato predominante (horizontal/quadrado/
pôster); carregamento automático ao rolar nas grades e modo
econômico de um interruptor só (sem rolagem infinita, capas
menores, menos chamadas/pré-carga, cache mais longo, sem
pré-busca, animações reduzidas, fontes sequenciais); respiro
do destaque; filme com botão fixo Assistir/Continuar e
barrinha embutida; favoritar streaming (menu de opções,
estrela na página do serviço, favorito lidera o carrossel) e
grade completa cheia com busca/filtros — corrigido o "abrir
grade completa" vazio da 0.0.53. IPTV/Pluto de lado; outdoor
não reintroduzido. Detalhe em `docs/levas.md`.
Relevância por pontos invisíveis (assistido 5, grade 3, clique 2, semeadura da biblioteca, decaimento 30 dias) e alinhamento no Adicionar catálogo.

## 0.0.55 (19/12/2026)

Leva fechada pelo Leandro: seletor de fonte dentro dos
filtros (Mesclado padrão sempre/Simkl/TMDB/extensões), busca
de extensão mesclada e unificada pelo ID com filtro completo
e hierarquia de metadado TMDB→Simkl→extensão (anime Simkl na
frente), conteúdo só da extensão com meta dela sem rastreio;
tags do Simkl no Detalhe clicáveis pro Descobrir filtrado
(API não expõe tags separadas além de `tags` defensivo —
gêneros de anime já clicáveis fazem o papel); selo de fontes
na capa (pílula, até 3 círculos sobrepostos, frente =
metadado); cores do sistema (paleta Sistema, detecção
automática Noctalia/pywal-wallust + dynamic_system_colors
Android/Windows/GTK, watcher, caminho manual reserva);
favoritos de streaming limitados a 20 com contadores à
direita; páginas de conteúdo padronizadas (serviço/emissora/
ator/estúdio/coleção/palavra-chave: busca + filtros numa
linha, ano/nota precisos); emissora × onde assistir
unificados embaixo no Detalhe, topo só gênero/tags.
IPTV/Pluto de lado; outdoor não reintroduzido.

## 0.0.56 (19/12/2026)

Leva de 10 itens fechada pelo Leandro: app zerado utilizável.
Sem extensão de fontes, Assistir/Fontes somem do Detalhe e do
menu do episódio (Trailer fica; opção automático/sempre em
Player e fontes) e a caixa de rastreio sem login só avisa que
está salvo no aparelho e conectar sincroniza. IDs resolvidos
via ponte TMDB→Simkl (+ detalhe + título/ano validado) antes
de pedir fontes. Banner da Home rolável com timer alternando
destaques Em alta e, sem conexão, convites Simkl/TMDB no
mesmo molde — caixa de aviso saiu. Minha Lista local liberada
sem login com aviso agradável; pareamento mais-novo-vence.
Descobrir e busca por extensão funcionam sem login Simkl e
sem chave TMDB, aviso atualizado. Painel de filtros compacto
(switches na linha, rodapé uma linha) e filtros próprios da
extensão só quando ela é a fonte. QR ao lado de Configurar;
link /configure colado reconhece e pergunta se atualiza.
Sinopse TMDB com lista completa de idiomas + Automático
padrão. Gestos mobile do player no modelo VLC (brilho é do
mpv + véu, não do aparelho), todos os atalhos
celular/TV/PC ligáveis/desligáveis, engrenagem do player pra
tela de atalhos com Voltar retornando ao vídeo.
IPTV/Pluto de lado; outdoor não reintroduzido. Detalhe em
`docs/levas.md`.

## 0.0.57 (19/12/2026)

Leva de 10 itens fechada pelo Leandro. Chave TMDB enxuta
(link direto, campo menor, token sempre oculto, Salvar ao
lado, lixeira com confirmação) e compartilhável por perfil,
igual às extensões: compartilhar ou só meu, apagar só pra
si. Selos na capa: lançamento/episódio novo embaixo (30
dias), biblioteca some em Continuar/Minha Lista, todos
ligáveis em Aparência. Histórico de pesquisa expansível com
x por item e busca na Minha Lista. Organizar separado de
filtrar no Descobrir (popularidade/recentes/antigos/nota),
combinável com filtros e valendo na busca. Detalhe de origem
TMDB/extensão puxa episódios do TMDB (todas as temporadas) e
da extensão (videos[]), rastreio pela ponte Simkl. Sem
extensão, clique no episódio abre menu de marcar; nota virou
estrelinha ao lado do Salvar. Primeira abertura de app novo
na escolha de usuário; criar usuário em janela flutuante
compacta com conectar Simkl puxando o nome da conta.
IPTV/Pluto de lado; outdoor não reintroduzido. Detalhe em
`docs/levas.md`.

## 0.0.58 (19/12/2026)

Leva de 5 itens fechada pelo Leandro (+ rostinhos e âncora
do menu de episódio, mesmo conteúdo). Fallback automático
de fonte também em queda durante a reprodução, seguindo a
hierarquia e mantendo a posição (manual idem, nunca do
zero). Compartilhar com outros perfis compacto
(Compartilhado/Só meu, sem interruptor). Páginas de
conteúdo (ator/streaming/emissora/estúdio/coleção/
palavra-chave) com botão Filtros em pop-up numa linha —
modelo PaginaDeConteudo nomeado no código e no MAPA.
Primeira abertura sem usuário fantasma: zerado pede criar,
sem voltar. Novo usuário polido (círculos com borda verde,
idades numa linha, Simkl grande puxando nome/maioridade,
rostinhos masculino/feminino por idade/cor) e editar
perfil reusando a mesma tela sem título, botão Salvar —
modelo FormularioDePerfil. Menu de episódio ancora no
mouse nos dois cliques. IPTV/Pluto de lado; outdoor não
reintroduzido. Detalhe em `docs/levas.md`.

## 0.0.59 (19/12/2026)

Categorias da extensão no Descobrir (fonte pro Descobrir
inteiro, categoria/Todos, tipo/gênero unificados), Minha
Lista no PaginaDeConteudo (Todos, contagem real, carrossel
filtrado) e colar token TMDB liberado (menu só Colar).

## 0.0.60 (19/12/2026)

Cor Sistema com variante clara/escura e contraste garantido;
preparação da beta 0.1.0 (Windows, workflow completo, guia e
site). Passo do Leandro em `docs/beta-010.md`.

- 0.0.61: persistência local p/ qualquer origem (status/episódios/nota), Assistido marca todos, salvamento automático.


## 0.1.2 (20/12/2026)

17 itens da fila: foco TV (pastas/temas), gramática D-pad (slider/seletores/TextField dois estados), cartazes configuráveis (colunas celular/TV, linhas TV, padrão TV 4), leveza carrossel, player (gestos, status bar, indicador vertical, qualidade adaptativa/única), próximo episódio (bug da fonte anterior corrigido, card com thumb/contador 15s, pré-busca com setting/modo econômico), Install in Stremio com confirmação, logo das extensões e botões Assistir/Fontes/Trailer dividindo largura igualmente.
