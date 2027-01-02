# PotePlay — levas (o que entra em cada build)

Lista viva pra nada se perder entre builds. Regra do Leandro: a
versão só fecha quando ele diz que a leva acabou; se ele esquecer
de dizer, perguntar "foi tudo pra fechar a próxima versão?" antes
de gerar build. Item que não couber numa leva volta pra fila aqui,
com o motivo.

Nota de cota (Leandro, 18/12/2026): o reset semanal dele só
atualizou à tarde — considerar que a atualização é por volta
das 17h America/Fortaleza (painel: limite redefinido em 25 de
dez, 0% usado, reserva de 2,9 bi intacta).

## Versionamento (decisão do Leandro, 18/12/2026)

A faixa 0.0.5x é polimento final no PC. Depois dela pula pra
**0.1.0** — não 0.0.60: a 0.1.0 é a versão que sai com os
executáveis (APK, AppImage e EXE) e releases no GitHub.
Roteiro combinado: APK instalável no celular → APK na TV
fraca → EXE Windows → release 0.1.0 → pareamento LAN →
Chromecast depois. Regra dos dígitos (Leandro): primeiro =
versão completa, app 100% fechado e perfeitamente usável em
qualquer plataforma (0→1); segundo = grandes updates/adições
(0.0→0.1 nos executáveis); terceiro = correções e pequenas
modificações.

## Leva aberta

0.0.60 gerada em 19/12/2026 (cor Sistema variante
clara/escura + preparação beta). Próximo: Leandro sobe o
workflow uma vez, testa APK/EXE e publica a beta 0.1.0. IPTV/Pluto de
lado a pedido do Leandro; outdoor não reintroduzir (conceito
não rejeitado, implementação anterior é que falhou);
LAN/Chromecast/nuvem/launcher futuros; temporadas unificadas
de anime depois da 0.1.0. Antes de gerar a próxima build,
perguntar "foi tudo pra fechar a próxima versão?" se ele não
fechar a leva.

### Leva em andamento (23/12/2026, sem versão fechada)

- Player da TV simplificado no modelo SmartTube (item 12 da
  fila): Media3 caminho único na TV sem cair pra reserva
  libmpv/`mediacodec-copy`, buffer folgado (janela até 30 s,
  teto RAM/18), um limitador só (resolução na fonte), áudio
  hardware primeiro com exceção AAC/MP3 software primeiro,
  diagnóstico com motor/decoder/motivo e ajustes finos
  nomeados pra subcategoria Avançado desligados por padrão.
  Aguardando teste na TCL do Leandro — não provado, sem
  release ainda.
- Configurações avançadas (item 14): interruptor geral
  desligado de fábrica, subcategoria Avançado por grupo
  (Player/Aparência/Armazenamento/Sobre), busca sem termo
  avançado com interruptor desligado, perfil infantil sem
  acesso nem efeito, ajustes TV do player ligados de verdade.
  Aguardando CI/teste do Leandro.
- Leva inteira de 23/12 (Leandro: tacar tudo no meio):
  rotação não zera pesquisa, foco TV visível/inicial/no
  raio, layout Detalhe/filtros celular+TV, Chromecast no
  menu do episódio direto pro controle (botão do filme
  pendente da fileira de ações), QR do diagnóstico da TV
  pro celular. Bateria local completa: analyze limpo e
  884 testes verdes com goldens atualizados e amostras
  olhadas (400/1280/1920). Kotlin do Cast e comportamento
  na TCL/celular aguardam CI + teste do Leandro; sem
  release ainda.

### 0.0.60 (19/12/2026)

- **Cor Sistema variante clara/escura**: fundo do sistema
  gera as duas variantes da mesma matiz; tema escuro usa a
  escura mesmo com sistema claro (contraste garantido).
- **Preparação beta 0.1.0**: base Windows, workflow com
  APK/AppImage/ZIP Windows/release em tag, guia completo e
  página de apresentação com prints demo seguros.

### 0.0.59 (19/12/2026)

Leva fechada pelo Leandro em 19/12/2026, 3 itens. Entrou tudo:

- **Categorias da extensão no Descobrir**: fonte escolhida
  vale pro Descobrir inteiro (não só pesquisa); categoria
  (catálogo da extensão) selecionável ou Todos; tipo
  unificado por sinônimo/idioma (movies/filme=Filmes,
  series/série=Séries) e extra genre/gênero/categoria é o
  mesmo filtro de gênero do app, sem duplicar dropdown.
- **Minha Lista no modelo novo**: PaginaDeConteudo (busca +
  botão Filtros), Status com Todos no pop-up, contagem real
  (sem teto de 100 no carrossel/grade); Continuar abre
  filtrado Assistindo, Minha Lista abre Todos. Descobrir
  conferido no mesmo molde busca+Filtros.
- **Colar token TMDB**: Ctrl+V e menu Colar funcionam;
  segurança continua só não copiar/visualizar o salvo.

### 0.0.58 (19/12/2026)

Leva fechada pelo Leandro em 19/12/2026, 5 itens (ele quis
menos itens pra sair do alfa/entrar no beta). Entrou tudo:

- **Fallback automático em queda durante a reprodução**:
  sinal caiu no meio, app tenta a próxima fonte sozinho
  seguindo a hierarquia (erro de stream/abertura, travamento
  VOD sem avançar, fim prematuro); fila vazia busca fontes
  alternativas na hora. Troca manual ou automática mantém a
  posição (maior posição conhecida vence o zero do erro),
  nunca recomeça do zero nem perde o Continuar.




- **Menu de episódio ancorado no mouse** (bug do mesmo
  conteúdo): clique direito e esquerdo abrem o menu de
  marcar onde o mouse está, nunca no canto superior
  esquerdo; sem âncora, centro da tela.

### 0.0.57 (19/12/2026)

Leva fechada pelo Leandro em 19/12/2026, 10 itens. Entrou tudo:

- **Chave TMDB enxuta**: link direto pra pegar o token +
  textinho curto; campo menor, token sempre oculto sem
  visualizar/copiar (campo nasce vazio), Salvar ao lado e
  lixeira com confirmação.
- **Selos na capa**: lançamento/episódio novo embaixo dentro
  da capa pra título salvo que acabou de sair (janela de 30
  dias da data conhecida); selo de biblioteca some em
  Continuar assistindo/Minha Lista e fica nos outros;
  biblioteca/fonte/lançamento ligáveis em Aparência.
- **Histórico de pesquisa + busca na Minha Lista**: barra
  expande lista moderada (12, x apaga cada, dentro da
  janela); Minha Lista busca local por título/original/
  alternativos.
- **Organizar separado de filtrar**: seção Organizar própria
  no painel (popularidade, mais recentes/antigos, melhor
  nota, votados/assistidos), combinável com qualquer filtro
  e valendo também na busca.
- **Episódios TMDB/extensão**: Detalhe sem episódios do
  Simkl puxa todas as temporadas do TMDB e/ou videos[] do
  meta da extensão (id do episódio pede a fonte direto);
  rastreio pela ponte Simkl quando resolve.
- **Episódio sem extensão + nota compacta**: clique esquerdo
  abre o menu de marcar sem extensão (PC incluído); Dar nota
  virou estrelinha ao lado do Salvar, apagada sem nota e
  acesa com a nota.
- **Compartilhar por perfil**: token TMDB e extensões com
  compartilhar/só meu; quem recebe e apaga, apaga só pra si,
  nunca pro dono (legado sem dono continua de todos).
- **Primeira abertura em perfis**: app novo abre na escolha
  de usuário com Novo usuário visível.
- **Criar usuário flutuante**: janela pop-up compacta, com
  conectar Simkl já na criação puxando o nome da conta
  (token temporário só vira do perfil ao salvar).

### 0.0.56 (19/12/2026)

Leva fechada pelo Leandro em 19/12/2026, 10 itens — app zerado
utilizável sem login/chave/extensão. Entrou tudo:

- **Sem extensão de fontes**: Assistir/Fontes somem do Detalhe
  e do menu do episódio (Trailer fica; tocar episódio abre o
  menu de marcar); opção "Mostrar Assistir/Fontes sempre" em
  Player e fontes (automático é o padrão). Caixa de rastreio
  sem login não bloqueia: legenda "salvo neste aparelho,
  conecte ao Simkl pra nuvem/sincronizar" + botão Entrar.
- **Ponte de IDs antes das fontes**: `resolveIdsForSources`
  resolve TMDB→Simkl + detalhe completo + busca título+ano
  validada (tipo/ano/nome) antes de Assistir/Fontes — caso
  JoJo via Crunchyroll sem imdb/kitsu.
- **Banner rolável da Home**: destaques Em alta (mistura
  anime/filme/série, até 5) alternando a cada 6 s com
  pontinhos; sem conexão, convites Simkl e TMDB no mesmo
  molde entram na rotação (botões Entrar/Adicionar chave →
  Contas). Caixa de aviso de login da Home saiu. Modo
  econômico não gira sozinho.
- **Minha Lista offline liberada**: lista local com chips e
  aviso agradável sem bloquear; pareamento ao conectar agora
  respeita "mais novo atualiza, falta adiciona" (data local ×
  last_watched/added do Simkl; nota idem). Continuar/Minha
  Lista da Home já eram locais e só aparecem com conteúdo.
- **Descobrir/busca por extensão sem login/chave**: sem
  Simkl/TMDB, Descobrir vem dos catálogos das extensões
  (fora loja e ao vivo), filtrado pelo sistema unificado;
  fonte forçada = extensão também no Descobrir sem texto.
  Aviso do Descobrir atualizado (extensão busca sem login).
- **Painel de filtros compacto**: switches na linha do
  rótulo, rodapé numa linha (estado + Limpar/Aplicar), menos
  respiro redundante. Filtros próprios da extensão (extra
  com opções, ex. genre) só aparecem com ela como fonte,
  como dropdowns no mesmo painel, e valem na busca e no
  Descobrir.
- **QR de configuração**: ícone ao lado de Configurar em
  cada extensão configurável (saiu da barra de endereço);
  colar link /configure de volta normaliza pro manifest
  irmão com a query, reconhece a mesma extensão e pergunta
  se atualiza.
- **Sinopse TMDB em qualquer idioma**: seletor com lista
  completa + Automático (idioma do app/aparelho) padrão pra
  instalação nova; escolha antiga pt/en preservada.
- **Gestos mobile do player (modelo VLC)**: toque
  mostra/oculta HUD com botões grandes no centro no
  compacto; arrastar esquerda=brilho (mpv + véu visual,
  não é o brilho do aparelho), direita=volume,
  horizontal=seek aplicado ao soltar, duplo toque ±10 s.
  Todos os atalhos celular/TV/PC ligáveis/desligáveis em
  Player e fontes; engrenagem no player pula pra tela de
  atalhos e Voltar retorna ao vídeo. Opções/segurar OK na
  TV também abrem atalhos.
- Foco do perfil no cabeçalho reconhecido pela navegação
  (subir da busca pode cair nele).

### 0.0.54 (18/12/2026)

Leva fechada pelo Leandro em 18/12/2026 à noite (feedback da
0.0.53, 4 itens + grade de streamings cheia + molde da grade
pelo formato predominante). Entrou tudo:

- **Home com cache local (stale-while-revalidate)**:
  conteúdo das fileiras de extensão/TMDB/streamings salvo
  localmente por perfil; voltar pra Home mostra o salvo na
  hora e só atualiza posição/ordem, conteúdo renova pelo
  fundo sem esvaziar (TTL 30 min; 6 h no econômico); chaves
  estáveis nas fileiras; imagem de extensão com timeout
  curto e fallback com inicial, sem placeholder cinza
  eterno; card quadrado de verdade (altura acompanha o
  formato); título de Serviços de streaming com tag lateral
  igual aos demais. Grade completa adapta o molde ao
  formato predominante da fileira: horizontal pra capa
  horizontal/esporte, quadrado pra ícone, pôster pra pôster.

- **Filme Continuar**: botão de tamanho fixo (168) nos dois
  estados, rótulo curto "Continuar" quando parado no meio,
  barrinha de progresso embutida no botão e na capa,
  retoma de onde parou; fração estima pelo runtime.
- **Favoritar streaming + grade completa**: grade com todos
  os serviços (busca + filtro tipo/favoritos), favoritar
  pelo menu de opções em qualquer lugar e estrela à direita
  dos filtros na página do serviço; favorito lidera o
  carrossel (teto 20, "Ver tudo" quando passa). Bug da
  0.0.53 corrigido: "abrir grade completa" dos três
  pontinhos abre cheia, não "Nada por aqui ainda".

### 0.0.53 (18/12/2026)

Leva fechada pelo Leandro em 18/12/2026 à noite (9 itens +
2 extras que couberam). Entrou tudo:

- **Clique esquerdo pausa/reproduz**: simples do mouse alterna
  play/pausa com feedback Pausado/Tocando e controles ao
  pausar; duplo continua tela cheia sem piscar (arena de
  gestos segura o simples); toque alterna controles; painel
  aberto, clique só fecha; pergunta continuar/erro bloqueia.
- **Home estática**: ordem congelada enquanto está nela;
  uso/relevância acumulam pelo fundo e a nova organização só
  aplica ao atualizar, sair e voltar ou reabrir. Organizar
  pelo menu do carrossel (mover/ocultar/fixar) reflete na
  hora. Fileira carregando reserva altura (não pula).
- **Formato do card pela imagem real**: proporção detectada
  (cache persistido por URL, teto 600) escolhe pôster 2:3,
  quadrado/logo sem corte (contain + placa de contraste) ou
  capa horizontal 16:9 mais larga no carrossel; grade mantém
  célula fixa com imagem contida. Sem espremer/borrar.
- **Streamings na Home + página do serviço**: carrossel de
  logos do onde assistir (TMDB Brasil, só com chave, entra
  sozinho e sai pelo gerenciador); ícone do streaming no
  Detalhe clicável abrindo a página do serviço no molde da
  do ator (ícone topo esquerdo, nome, filtros básicos no
  espaço vazio: Tudo/Filmes/Séries, Populares/Lançamento/
  Nota, Localizado); mesmos filtros na página do ator. Sem
  chave, explica o limite e a rede do Simkl segue no Detalhe.
- **Check redundante fora** em Adicionar catálogo (só a
  chave; trocar fileira continua onde duplicada; olho
  cortado de ocultar permanece).
- **Nota do usuário**: botão Dar nota/Sua nota no Detalhe
  (card e linha TV), estrelas 1–10 + remover; salva no Simkl
  (`/sync/ratings`, remover `/sync/ratings/remove`), local
  sem login e fila pendente como demais edições; pareia ao
  conectar; nota conhecida lida sem rede extra.
- **Recomendações mescladas Simkl+TMDB** no Detalhe
  (recomendados e similares, Simkl primeiro, sem duplicar
  nem repetir o próprio título).
- **Episódios enriquecidos via TMDB**: foto/sinopse do
  episódio sobre a lista Simkl (card PC e TV), só série de
  TV; numeração/marcação 100% Simkl.
- **Carrosséis TMDB no gerenciador** (por último, reusando a
  base): Serviços de streaming + Populares Filmes/Séries,
  ativar/desativar/pinar/ordenar igual aos outros, dedup por
  sinônimo com Em alta do Simkl/extensões (trocar fileira
  vale), título padronizado, só com chave TMDB.
- **Extra perfis**: opção em Configurações → Perfis de
  sempre abrir "Quem vai assistir?" ao iniciar; cards
  centralizados estilo streaming profissional (tile grande,
  nome embaixo, foco/hover com borda+escala); PIN com teclado
  numérico próprio 0–9 na tela (bolinhas, apagar, confirmar,
  D-pad e teclado físico), sem abrir teclado da TV.
- **Extra organização**: busca/filtro no Adicionar catálogo
  e nos Carrosséis ativos; relevância dinâmica treinada pela
  mídia assistida (anime/filme/série/esporte/ao vivo sobem
  fileiras daquele tipo mesmo sem abrir por elas, somando com
  abertura pela fileira; fixados e ordem manual respeitados;
  só aplica ao sair/voltar, combinando com a Home estática).

### 0.0.52 (18/12/2026)

Leva fechada pelo Leandro em 18/12/2026 à noite (6 itens).
Entrou tudo:

- **Formato de tela no player**: botão na barra + painel
  compacto (atalho R, D-pad navega): Caber, Preencher
  (corta), Esticar, 16:9, 4:3, 21:9 e zoom 100–200%.
  Escolha lembrada por perfil e por mídia (a da mídia vence).
- **Espaçamentos padronizados** na grade 4/8 (gaps 6/10/14/18/20
  normalizados no app inteiro); stepper de episódios com
  respiro entre "de N" e Salvar e campo que cresce pra
  3 dígitos; estreito só intencional (pílula cortada).
- **Painel de informações sem corte**: rótulo mais estreito +
  respiro, valor quebra de linha, coluna 344/400 sem recuo
  interno duplicado; carrossel de relacionados/similares com
  respiro nas pontas (primeiro card não nasce cortado).
- **D-pad pra cima por Relacionados**: de Recomendados/
  Similares, ↑ pousa no relacionado mais perto na horizontal
  antes do elenco, mesmo item afastado.
- **Títulos alternativos + Mais do TMDB embaixo**: saem da
  coluna direita e viram linhas horizontais largura cheia
  abaixo dos carrosséis/painel, chips quebrando; painel de
  informações continua no topo direito; nada descartado.
- **Destaque hover/foco forte e com geometria**: foco/hover
  bem mais visíveis (TV principalmente), overlay forte em
  botões/ícones recortado no raio da geometria, pílula do
  Minha lista com realce recortado no raio (sem sombra
  quadrada) e borda de foco 3px.

### 0.0.51 (18/12/2026)

Leva fechada pelo Leandro em 18/12/2026 (10 itens). Entrou tudo:

- **Carrossel da Home com fim + "Ver tudo"**: 20 itens por
  fileira (Continuar/Minha Lista também), card "Ver tudo" à
  direita abrindo a grade completa; tetos da fonte subiram
  (trending/calendário 60, histórico/biblioteca 100) pra grade
  revelar mais que o carrossel. Esporte idem.
- **Setas de rolagem no PC/mouse**: Home e página da mídia
  (similares, recomendados, relacionados, elenco, episódios,
  trailers, esporte); esquerda some no início, direita no fim
  e sem transbordo não aparece; fora do foco D-pad, TV/toque
  sem seta.
- **Tentativas automáticas por pontos**: fila ordenada pela
  hierarquia (critério atendido soma, peso maior no topo;
  sem informação não é critério atendido — exemplo dele:
  idioma+qualidade, só idioma, só qualidade, sem info).
  Falhou, desce pra próxima mantendo posição, aviso "tentando
  outra fonte…", limite de 5, fonte morta marcada na sessão.
  Vale Assistir automático, item live de extensão e canal de
  extensão multi-fonte. Sem teste leve em segundo plano:
  sondar poderia queimar link assinado/contar view — a
  tentativa real é o teste.
- **Canais desativável** (Configurações → Canais, padrão
  ATIVADO): ícone some do cabeçalho/coluna, nada apagado.
- **Edição completa de lista IPTV**: mesmo formulário da
  criação (M3U URL/arquivo/colar, Xtream, Stalker) na aba
  Canais e nas Configurações, preenchido, mantendo id/posição
  (favoritos/numeração sobrevivem); falha mantém lista antiga.
- **Filtro por fonte em Canais**: seção Fontes (extensão
  específica, M3U, Xtream, Stalker) combinando com
  categoria/busca/favoritos/esportes/recentes, última fonte
  lembrada por perfil; chips no celular.
- **Estilos de visualização em Canais**: lista com EPG, grade
  de quadradinhos, lista compacta; ícone quadrado adaptando
  logo horizontal/vertical; escolha lembrada por perfil
  (também em Configurações → Canais).
- **Contraste automático de ícone** (`smart_logo.dart`):
  amostragem transparência+luminância; logo claro ganha placa
  escura, escuro placa clara, nos dois temas incl. AMOLED;
  imagem opaca sem placa. Canal (lista/grade/compacta/
  assistir), fonte e extensão/loja/emissora.
- **Fora bottom sheet** (`floating.dart`): Fontes/Trailers/
  Listas e EPG/download viram janela flutuante centralizada
  (4 cantos, sem encostar); menu de opções (mídia, episódio,
  carrossel) flutuante ancorado no clique/toque/item focado.
  Esc/voltar/clique fora fecha.
- **Fontes**: filtros rápidos de idioma e qualidade +
  ordenação (hierarquia/qualidade/menor tamanho/melhor
  sinal) sem interferir no automático; última fonte usada
  marcada ("↩ última fonte usada"); topo enxugado numa
  fileira só (status+filtro por extensão).

IPTV/Pluto segue de lado (diagnóstico dele: canal de extensão
funciona, problema é a lista M3U do Pluto). Outdoor: só foi
descartado porque não foi feito certo — não reintroduzido.

### 0.0.50 (18/12/2026)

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
Detalhe (correção do Leandro em 18/12/2026: ele só descartou
porque o Graven não conseguiu fazer da forma correta — não é
rejeição ao conceito; só volta se for feito certo e ele
pedir), preview/trailer autoplay ao focar (decoder/rede da
TCL fraca), glass/blur (custo por frame; Material já decidido),
ações só no hover (TV/celular não têm) e carrossel infinito/
alturas variáveis (confunde D-pad e quebra performance).

Ficou na fila: temporadas unificadas de anime e demais itens
antigos abaixo (não couberam sem prejudicar a listinha);
IPTV/Pluto segue de lado a pedido do Leandro; assinatura/
nuvem, launcher/home da TV e reprodução no streaming oficial
continuam fora (futuro/descartado).

### 0.0.49 (17/12/2026)

- **Configurações reorganizadas** (feedback do Leandro,
  17/12/2026): categorias agrupadas (Conta e perfis,
  Aparência, Reprodução, Canais, Sistema) com cabeçalho de
  grupo na lista; cada categoria com ícone em caixa tonal,
  descrição do que tem dentro (config escondida aparece:
  legendas/downloads/pular abertura em Player e fontes,
  clonar/exportar em Perfis etc.) e estado atual em destaque.
  Subpágina abre com cabeçalho (ícone+título+descrição+estado)
  e largura máxima centrada (820) no largo; dentro, seções
  com cabeçalho visual (ícone+rótulo+resumo) e rótulos de
  campo menores — nada de texto solto, nenhuma opção removida
  nem decorativa. Busca interna casa título, grupo, descrição
  e palavras do miolo ("legenda" → Player e fontes, "cache" →
  Armazenamento; vazio explica com exemplos). Extensões saiu
  de depois de Canais pra junto de Player (grupo Reprodução).
  Testes/goldens novos em `app/test/visual_settings_test.dart`
  (1920/1280/400 + Contas 400 + Tela inicial 1280, olhados;
  ícones viram tofu no golden, fonte de ícones não carregada
  no teste) e goldens de Aparência/Contas/navegação TV
  atualizados e conferidos.

- **Home fixada + ocultar biblioteca no Descobrir** (feedback do
  Leandro, 17/12/2026): Continuar assistindo e Minha Lista são
  SEMPRE os dois primeiros carrosséis da Home, nessa ordem —
  acima de esporte ao vivo e da ordenação adaptativa, mesmo se
  reordenados/removidos no gerenciador (`pinnedHomeRows` em
  `effectiveHomeRows`; sem conteúdo o carrossel não aparece).
  Minha Lista é carrossel novo (união local+Simkl, recentes,
  título leva pra aba); os dois funcionam sem login pela
  biblioteca local. Banner/alerta de episódio continuam acima
  dos carrosséis. Descobrir/busca ganham o toggle "Ocultar o
  que já está na minha biblioteca" no painel de filtros
  (rascunho/aplicar/limpar como os demais, conta no badge e no
  resumo, persistido por perfil e no exportar/importar): corte
  local na exibição pela união local+Simkl (mesmo selo da capa,
  agora também casando id TMDB com tipo), vale Simkl/TMDB/base
  local e seção "Nas extensões", sem consulta nova ao ligar
  sozinho; página inteira ocultada mostra saída (Carregar
  mais). No gerenciador (Configurações → Tela inicial) as
  duas aparecem como fixas no topo (alfinete + selo "Fixa",
  sem subir/descer/remover; "Continuar assistindo"/"Minha
  Lista"; esporte = depois das fixas). Testes novos em
  `app/test/home_pinned_hide_library_test.dart` (9) + goldens
  do painel de filtros atualizados (1920/1280/400, conferidos).

- **Canal: gate + carregamento, logo sem corte, 24h ao vivo**
  (feedback do Leandro, 17/12/2026; IPTV/Pluto de lado a pedido
  dele — investigação parada, nada meio-caminho no código):
  abrir canal (lista, Esportes, recentes, extensão, celular)
  usa o MESMO PlayerGate + PlayLoadingPage do Assistir
  ("Abrindo o canal…", Cancelar/voltar descarta a resolução);
  a resolução da URL agora roda DENTRO do gate (antes rodava
  antes e clique repetido resolvia várias vezes/empilhava
  player), com trava de reentrada na aba Canais; troca de
  canal dentro do player inalterada. PlayLoadingPage mudou do
  main pro player.dart (reexportada no main). Logo de canal ao
  vivo no card respeita o formato original (contain + respiro
  sobre fundo neutro, sem recorte 2:3; card de esportes sem
  fanart idem; lista de canais já era contain). Canal 24h/
  personalizado de extensão é identificado como ao vivo e toca
  direto: tipo channel/tv/live do protocolo, contexto de
  catálogo live (Home/busca) e nome 24h/24-7/ao vivo/canal no
  `mediaItemFromMeta`. Testes novos em
  `app/test/channel_open_gate_test.dart` (3).

## Fila (próximas levas, sem ordem fechada)

- **Sincronização por rede local (LAN)** (ideia do Leandro,
  18/12/2026, futuro): aparelhos na mesma rede se descobrem
  (mDNS), pareiam por QR/código e sincronizam configurações/
  perfis/extensões e biblioteca local sem internet nem nuvem,
  reusando a lógica local-primeiro + fila de pendências que já
  existe pro Simkl. Tela de "Aparelhos conectados" estilo
  Telegram/WhatsApp nas Configurações, mostrando aparelho
  visível/pareado na rede. Cuidados: pareamento autenticado e
  criptografado, mescla sem atropelar edição dos dois lados,
  TV/celular com app fechado não sincroniza até abrir.
- **Chromecast: jogar pra TV + celular vira controle** (ideia
  do Leandro, 18/12/2026, futuro): nem toda TV instala app, mas
  a pessoa pode ter Chromecast — botão de transmitir encontra
  o aparelho e joga o vídeo pra TV; o celular não fica sem
  função, vira interface de controle da reprodução (play/
  pausa, avançar/voltar, legenda/áudio, fila/próximo episódio,
  informações da mídia) sem reproduzir o vídeo localmente.
  Cuidados: fonte precisa ser acessível pelo Chromecast
  (URL pública/headers), codec compatível, DRM não vai. Com o
  vídeo na TV, o app pode ir pra segundo plano e a pessoa usa
  o celular como quiser. São dois sistemas diferentes e ambos
  relevantes: pareamento/sincronização LAN × Chromecast.
- **Clique esquerdo no vídeo pausa/reproduz** (pedido do
  Leandro, 18/12/2026): um clique simples na área do vídeo
  alterna play/pausa, convivendo com o clique duplo de tela
  cheia sem piscar play/pausa à toa.
- **Home estática enquanto está nela** (feedback do Leandro,
  18/12/2026): carrosséis dinâmicos ficam pulando na frente
  durante a rolagem. Ajustes de organização só pelo fundo:
  enquanto está na tela inicial nada se move, os valores que
  definem os carrosséis só acumulam; a nova organização entra
  ao atualizar, sair e voltar de aba, ou fechar e abrir.
- **Formato do card pela imagem real** (feedback do Leandro,
  18/12/2026, print): carrossel com logo de canal espremido em
  pôster vertical e capa de esporte horizontal cortada/
  borrada. Detectar a proporção real da imagem e escolher o
  formato do card — pôster 2:3, capa horizontal, logo quadrado
  sem corte (contain + placa de contraste) — em vez de forçar
  tudo no mesmo molde; pode ser culpa da extensão, mas o app
  se adapta.
- **Categoria/carrossel de serviços de streaming** (ideia do
  Leandro, 18/12/2026): carrossel só com os streamings (Prime
  Video, Prime com anúncios etc., do "onde assistir" do TMDB);
  clicar num serviço abre um Descobrir já filtrado só com o
  conteúdo dele, com filtros de lançamento, série/filme,
  categorias. Categoria especial do app; sem chave TMDB,
  explicar o limite ou usar emissora/rede do Simkl onde der.
  O ícone do streaming na página da mídia também vira clicável
  (hoje não é) e abre a página do serviço no mesmo molde da
  página do ator: ícone no topo esquerdo, nome, e o espaço
  vazio da linha do cabeçalho vira filtros básicos (tipo
  série/filme, ordenação por lançamento, localização). Os
  mesmos filtros entram na página do ator.
- **Remover check redundante em Adicionar catálogo** (feedback
  do Leandro, 18/12/2026, print Sports Streams): o ✓ à
  esquerda diz o mesmo que a chave à direita, ocupa espaço sem
  relevância. Manter só a chave; botão de trocar fileira
  continua onde há duplicada.




- **Seletor Simkl×TMDB mata a mesclagem** (dúvida do Leandro,
  19/12/2026): só há dois botões e um fica sempre ativo; o
  automático/mesclado existe por dentro mas não aparece nem
  dá pra voltar a ele depois de tocar. Corrigir: terceiro
  estado visível "Mesclado" como padrão (ou remover o seletor
  da barra), forçar fonte só como escolha explícita. Desenho
  do Leandro: seletor dentro dos filtros, três botões
  Mesclado/Simkl/TMDB, padrão sempre Mesclado; e na mesma
  brincadeira fontes de pesquisa das extensões como opção.
  Busca de extensão também mescla/unifica pelo ID (IMDb/
  Kitsu) com Simkl/TMDB e recebe o filtro completo do app por
  cima (metadados da base local/cache primeiro, fora só o que
  faltar, sem gastar cota à toa); filtro apertado busca mais
  páginas da extensão até encher a grade. Conteúdo de
  extensão sem metadado Simkl/TMDB também entra no resultado:
  extensão de busca normalmente oferece o meta básico da
  página, então o card/Detalhe nasce dele (honesto "sem
  rastreio" até casar com o Simkl), em vez de sumir da busca.
  Hierarquia de metadado (Leandro): TMDB → Simkl → extensão;
  anime mantém Simkl na frente, como já decidido.
- **Tags do Simkl (anime)** (dúvida do Leandro, 19/12/2026):
  palavras-chave atuais são do TMDB (clicáveis e pesquisáveis
  no Descobrir); tags de anime do Simkl ainda não são
  puxadas. Investigar a API: mostrar no Detalhe e usar como
  pesquisa/filtro se o Simkl deixar. Uso dele: clicando numa
  tag (ex. num hentai) descobrir outras obras parecidas pelo
  Descobrir filtrado, respeitando opt-in adulto/teto de idade
  do perfil.
- **Ícones de fonte na capa** (ideia do Leandro, 19/12/2026
  madrugada): igual ao selo de biblioteca, pílula com até 3
  círculos sobrepostos tipo cartas na mão, cada um ícone de
  uma fonte (Simkl/TMDB/extensão com ícone próprio); o da
  frente é quem fornece o metadado da página.
- **Versão servidor LAN + navegador** (ideia antiga do Leandro,
  retomada 19/12/2026 madrugada, futuro): além de PC/celular,
  um app servidor cria host na rede local e os outros
  aparelhos acessam pelo navegador, casando com o pareamento
  LAN; é modelo de solução a mais, não tira o app de funcionar
  sozinho em cada aparelho. Referência dele: Sea Anime ×
  SeaAnime Seven — versão servidor fica ligada sempre num
  PC/celular e serve o conteúdo como página web local.
  Pareamento em teia de aranha (Leandro): app normal também
  pode ser host (celular→TV); com server, configurações ficam
  nele e ele hospeda todos (família inteira, dono fora de casa
  não despareia); sem server, qualquer aparelho vira ponto da
  teia e o sinal repassa de um pro próximo até todos na mesma
  frequência/estado, sem depender de login em cada aparelho.
  Dois apps de TV: cliente completo (roda tudo nela) e cliente
  fino do server (só procura a rede e entra por endereço/IP,
  atalho web pro servidor) pra otimizar ao máximo o consumo
  na TV fraca. Três apps (Leandro): completo, servidor e
  cliente do servidor. Mobile/Windows/Linux: completo +
  servidor, cliente pelo navegador. TV: completo + cliente
  do servidor. Interface do app servidor: só configurações,
  com mapa 3D dos aparelhos conectados, cada um com seu visual
  (celular, TV, PC).
- **Cores do sistema** (Leandro, 19/12/2026, ao abrir a
  0.0.54 pra testar): além das paletas do app, seguir o tema
  do aparelho. Linux: ler arquivo de paleta JSON tipo Irori
  (wallust/matugen ou ~/.cache/wal/colors.json do pywal;
  Noctalia dele repassa cores e tem plugins), caminho
  configurável e recarregar quando mudar. Sem ajuste manual:
  ele teve de criar o colors.json via OpenBot pro Irori e não
  quer isso pra ninguém — app detecta sozinho os lugares
  conhecidos (Noctalia ~/.config/noctalia/colors.json,
  pywal/wallust ~/.cache/wal/colors.json — conferido
  19/12: wallust escreve no formato/caminho do pywal, não
  existe ~/.cache/wallust/colors.json padrão; matugen não
  tem arquivo de saída padrão, só via template configurado
  pela pessoa, então não dá pra detectar sozinho — no
  máximo oferecer template pronto de um clique, nunca
  exigir ajuste manual), caminho manual só como reserva.
  Android: cor dinâmica do Material You. Windows: cor de
  destaque do sistema. Atalho conferido 19/12: pacote
  Flutter dynamic_color (fork mantido:
  dynamic_system_colors) já entrega Android 12+ (Material
  You), Windows (accent) e Linux (GTK
  @theme_selected_bg_color) num lugar só — usar como base
  e somar a leitura dos JSON de Noctalia/pywal por cima no
  Linux. Opção "Sistema" junto das paletas, por perfil.
- **Limite de streamings favoritos = tamanho do carrossel**
  (Leandro, 19/12/2026 testando a 0.0.54): favorito existe pra
  aparecer no carrossel (um só, 20 itens), então limitar
  favoritos a 20 e mostrar contador "X de 20 favoritos" na
  grade de serviços, junto dos filtros/busca/contagem.
  Contadores só-texto ("97 serviços", "X de 20 favoritos")
  alinhados à direita na mesma linha da busca/filtros.
- **Padronizar páginas de ator/serviço/emissora** (Leandro,
  19/12/2026 testando): hoje são três layouts diferentes;
  emissora (ex. Jiangsu Television, iQIYI) na cabeça dele é o
  mesmo que serviço de streaming e deve abrir a mesma página
  padronizada, com busca e filtros iguais aos do serviço;
  página de ator também padronizar busca/filtros nesse molde.
  Molde é o da grade de serviços: busca + filtros numa linha
  só, organizado, bom de controle e mouse; vale pra serviço,
  emissora, ator e toda página de conteúdo, com filtro preciso
  (data/ano, tipo, nota, localizado) pra redescobrir obra
  esquecida e ver obras recentes de um ator. Quebra de layout
  prejudica navegação e qualidade de busca (Leandro).
- **Unificar emissora × onde assistir no Detalhe** (Leandro,
  19/12/2026, fila da build seguinte à 0.0.55): chips de
  emissora no topo (Netflix/TOKYO MX/BS11 no JoJo) duplicam o
  "Onde assistir" de baixo e abrem página diferente; jogar
  tudo pra baixo numa coisa só, agrupado streaming/TV/grátis
  com anúncios, sem perder emissora que só existe em cima;
  topo fica só gênero numa linha, economiza espaço e clique.

- **Compartilhar compacto** (Leandro, 19/12/2026, fila
  seguinte): botão compartilhar com outros perfis enorme;
  menor, na mesma linha de remover/atualizar/configurar, e
  visual diferente do liga/desliga pra não confundir.
- **Filtros das páginas de conteúdo em pop-up** (Leandro,
  19/12/2026, fila seguinte): botões quebram pra segunda
  linha desalinhados; trocar por um botão Filtros com janela
  pop-up igual Descobrir, uma linha só, padronizado pra
  ator/streaming/emissora/estúdio/coleção/palavra-chave.
  Nomear/identificar os modelos de página no código e no
  MAPA pra modificação num modelo valer pra todos os usos.
- **Primeira abertura sem usuário fantasma** (Leandro,
  19/12/2026, fila seguinte): app zerado já nasce com um
  usuário e botão voltar entra nele sem criar; primeira vez
  deve pedir criar usuário, sem voltar pra usuário não
  criado. Opção iniciar sempre na escolha de usuário.
- **Novo usuário polido** (Leandro, 19/12/2026, fila
  seguinte): ícones em círculos, selecionado com borda verde
  destacada sem setinha; idades infantil numa linha só (só
  números se preciso); conectar Simkl maior, acima do nome e
  abaixo dos ícones, puxando nome e maioridade da conta.
  Editar perfil reusa a mesma tela (descarta a antiga), sem
  linha de título, botão vira Salvar.
- **Múltiplos rastreadores** (Leandro, 19/12/2026, fila
  seguinte/futuro): AniList/MAL/Trakt/Kitsu além do Simkl;
  prioridade sempre o mais avançado (episódio/status/nota
  maior atualiza o menor; nota diferente nos dois pode subir
  pra maior ou manter). Caixa de rastreio ganha linha de
  abas por fonte de rastreio, incluindo aba Local. Futuro,
  foco atual Simkl; prioridade total às funções híbridas,
  nichadas de cada serviço em segundo plano.
- **Temporadas de anime por relacionados** (Leandro,
  19/12/2026, futuro pós-beta): ícones Temporada 1/2/3
  ligando pras entradas relacionadas do Simkl
  (continuação/prequela), sem remover nada do que já existe.
- **Beta 0.1.0** (Leandro, 19/12/2026): se 0.0.59 validar
  sem erro, ela vira cópia renomeada 0.1.0 publicada no
  GitHub com AppImage + APK celular/TV + EXE; daí 0.1.1 em
  diante até 0.2. APK depende workflow que ele sobe uma vez.
- **Cor Sistema variante clara/escura** (Leandro,
  19/12/2026, 0.0.60): capturar cor sistema e gerar variante
  clara e escura; tema escuro usa escura mesmo sistema claro,
  contraste garantido. 0.0.60 fecha pra beta 0.1.0 APK/EXE.
- **Canais estável/instável + update** (Leandro, 19/12/2026,
  beta): app identifica se tem atualização; vertente instável
  (terceiro dígito, acesso antecipado, mais bugs) e estável
  beta fechada; 0.0.60 foi a instável, 0.1.0 primeira estável.
  Configurações com opção de receber instáveis e atualizar pelo
  próprio app pra testar no aparelho. Desenho pronto em
  `docs/canais-atualizacao.md` (GitHub Releases: estável normal,
  instável pre-release com tag `-instavel`; assets padronizados;
  repo público + keystore antes do APK público). **O verificador
  entra antes da tag v0.1.0**, senão a primeira estável nasce
  sem caminho de update.

- **Contas em cards** (Leandro, 19/12/2026, futuro): cada
  conta vira card amigável, card próprio de sincronização
  local × Simkl com validação/detalhes, visual dinâmico
  menos bruto que Material puro.
- **PotePlay como launcher de mídia (futuro distante, ideia do
  Leandro, 17/12/2026)**: depois da versão final planejada,
  opção de usar o app como home da TV — front-end de streaming
  leve, um app só em vez de launcher + app de mídia. Começar
  pelo básico (fileira/suporte a aplicativos instalados) e
  crescer com o tempo. Não é pra agora nem pra versão final
  atual.
- **Temporadas unificadas de anime**: juntar as entradas separadas
  do Simkl/AniDB (uma por temporada/obra) numa visão só com
  temporadas, sem quebrar a marcação de episódios (numeração
  corrida do Simkl continua a verdade do rastreio).
- **Carrosséis da Home via TMDB**: filme/série comum puxando do
  TMDB (com chave), Simkl no exclusivo/anime — mesmo desenho da
  busca híbrida, pra economizar cota do Simkl.
- **Recomendações mescladas**: juntar recomendações Simkl + TMDB
  no Detalhe sem repetir título.
- **Enriquecimento de episódios de série via TMDB**: foto/sinopse
  do episódio vindas do TMDB por cima da lista do Simkl
  (numeração/marcação continuam Simkl).
- **APK via GitHub Actions**: subir o workflow
  `.github/workflows/build.yml` (o Leandro precisa enviar uma vez,
  a integração não tem permissão de workflow) e validar APK no
  celular + TV armeabi-v7a. Pré-requisito da 0.1.0 (executáveis
  APK + AppImage + EXE nas releases do GitHub; vídeo interno no
  PC já ok ✓, falta APK instalando e repo público).
- **Player Android/TV**: motor Media3/ExoPlayer como padrão no
  APK com libmpv de reserva (pesquisa de 16/12/2026), cache/
  demuxer menores pra TV de ~1 GB.
- **Contas/nuvem**: conta do app (Firebase/e-mail), QR de
  pareamento da TV, sincronizar configurações/perfis/extensões.
  Hoje perfis são locais.
- **Sustentação futura (ideia do Leandro, 17/12/2026 — NÃO é
  pra agora)**: só pensar nisso quando o app estiver
  perfeitamente funcional e rodando bem em tudo; aí vêm os
  upgrades pra o projeto não morrer. Modelo que ele desenhou:
  assinatura opcional bem baratinha (tipo R$ 1–2) pela nuvem
  própria, pra usar PC/celular/TV sincronizados — o pagamento é
  pela exclusividade/comodidade do serviço, ponto final, e é
  assim que o projeto se financia (servidor, manutenção e,
  quem sabe, uma versão no navegador). O app em si continua
  sendo um catálogo que usa o Simkl, com as conveniências das
  ferramentas da comunidade que a pessoa instalar; assinatura
  não desbloqueia o app nem vende filme/série/canal — app
  aberto e gratuito, serviço é que se paga. (Sugestões do
  Graven na conversa, ainda não decididas: plano anual pra
  taxa de pagamento não comer R$ 1–2/mês, exportar config e
  apagar dados da nuvem mesmo sem assinar, web começando como
  painel de conta/catálogo antes de tentar reproduzir.)
- **Nota do usuário**: UI pra dar nota (hoje sem tela, por isso a
  fila de pendências não cobre nota).
- **Descartado pelo Leandro (17/12/2026)**: botão de abrir/
  reproduzir o episódio no streaming oficial quando não há
  extensão — ele perguntou por curiosidade e concluiu "não é
  uma boa mesmo, deixe como apenas uma ideia descartada". Não
  re-propor nem entrar na fila.

## Fechadas

### 0.0.48 (17/12/2026)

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


### 0.0.47 (17/12/2026)

- **Auditoria ampla de fluxos (17/12/2026, pedido do Leandro:
  "mais testes severos")** — corrigidos e fechados na 0.0.47:
  navegação TV (abas escondidas focáveis, Ctrl+K/`/` atrás de rota,
  ↑ no Descobrir empilhado, Esc furando PopScope, foco invisível do
  split button), Detalhe/Descobrir (setState após dispose, cancelar
  trailer ignorado, rascunho de filtro vazando, vazio com hasMore sem
  saída, dedupe colidindo ID entre tipos), PIN contornável pela
  edição de perfil (+ validação 4–8 dígitos), player (progresso
  apagado em abertura lenta, `_open` sem geração, erro VOD engolido,
  live reconectando em loop, painel de episódios rolando sozinho,
  faixas preferidas, troca de fonte, próximo episódio não lançado),
  fontes/extensões (legendas externas agora entram no player, parse
  defensivo por stream, teto de bytes, `supports()` completo, query
  do manifesto preservada, diagnóstico sem token, progresso por
  perfil), player externo (pipe drenado, exit code, detecção),
  auth (refresh transitório não desloga), fila pendente (sessão
  expirada não descarta edições), configurações (idioma "Nenhum"
  persiste, `channelPreview` morto removido, corrida de perfil nos
  saves), cache em disco (priority relida, eviction, órfãos, dados
  pessoais protegidos), base local (match por id, sem status pessoal,
  índices), canais (EPG limpar/TTL Xtream/token Stalker+paginação,
  XMLTV sem fuso, M3U vírgula/aspas/gz, órfãos ao remover lista),
  Simkl (calendário fim exclusivo, force sem gastar cota, CDN
  coalescido, cota por escopo/dia). 273/273 testes, analyze limpo,
  app rodando validado (HOME limpo, Xvfb). Confirmação final é o
  teste do Leandro (canal Pluto, trailer, PIN, retomada).

Recomendações Nuvio/Arvio/Stremio aprovadas e implementadas:

Leandro aprovou todas (vale muito + talvez): "gostei de todas elas
e pode adicionar". Implementado e validado em loop (aplicar →
bateria → corrigir → nova bateria) até convergir:

- Pular abertura/recap/encerramento por base (AniSkip p/ anime via
  MAL, IntroDB via IMDb), modo botão; capítulo do arquivo vence a
  base. Busca atrás, player não espera a rede.
- Próximo episódio preferindo mesmo bingeGroup/fonte/qualidade;
  mesmo episódio reusa o último link fresco (2 h) sem buscar.
- Legendas das extensões buscáveis dentro do painel do player.
- Áudio/legenda lembrados por série e por perfil (LRU 200).
- Exportar/importar configuração JSON sem segredos (PIN, token
  Simkl, chave TMDB e senha de lista nunca viajam; URL com segredo
  é cortada e marcada pra reconfigurar; Xtream/Stalker pedem
  reautenticação) + clonar perfil (sem PIN/login).
- QR pra URLs (extensão, loja/repositório, lista M3U, config
  exportada) — ler com o celular em vez de digitar na TV.
- Canais: recentes, limite de conexões local (1–4, sessão
  adquirida/liberada ao abrir/fechar canal) e catch-up (bloco de
  EPG passado tocável "voltar no tempo" quando a fonte declara).
- Player: relógio + hora que termina no HUD, velocidade 0,5–2x
  persistida, downmix 5.1→estéreo persistido, ajuste fino de
  legenda (auto-sync leve por fala quando viável).
- Episódio novo: banner local na Home a partir do calendário
  pessoal (sem notificação do sistema, não repete).
- Abas visíveis por perfil (Configurações sempre; mínimo uma).
- Busca também nos catálogos das extensões (seção "Nas extensões"
  no Descobrir, em paralelo à busca principal).
- Download offline só celular (Android fora da TV, fonte HTTP,
  progresso/cancelar/retomar, headers da fonte) + arquivos locais
  de uma pasta do aparelho.

Loop: rodada 1 analyze limpo, 386/388 testes (golden da Aparência
com a seção nova de abas + trava do cache de última fonte segurando
a busca — corrigidos); rodada 2 analyze limpo, 388/388, build Linux
release ok, app rodando em HOME limpo/Xvfb com rede real (Home
carregou). Confirmação final é o teste do Leandro no aparelho
(catch-up/download/QR/legenda de extensão dependem das fontes dele).
Não vale (mantido fora): Jellyfin/Plex/Trakt, plugins JS locais,
torrent embutido, debrid nativo, preview de trailer ao focar,
cast/iOS.

### 0.0.46 (17/12/2026)

- **Canal Pluto tela preta com spinner** (EPG e mídia errada
  confirmados resolvidos pelo Leandro): lista M3U por URL
  nunca era rebuscada e o JWT da URL de cada canal (~24 h)
  vencia na cópia salva. Rebusca automática na abertura,
  token vencido detectado ao tocar (rebusca e devolve URL
  fresca), botão Atualizar pra M3U por URL, chave estável
  do canal (favorito/numeração sobrevivem à troca de token,
  migração das chaves por URL), UA/Referer nas propriedades
  próprias do mpv, log do motor sem token no diagnóstico
  copiável. Confirmação é o canal dele tocando.
- **Esportes contagem × lista vazia**: filtros compunham em
  E (pasta + Esportes = vazio). Categoria é escolha única;
  contagem de Favoritos só do que a lista mostra.
- **Delay trocando de aba / Descobrir recarregando**:
  `IndexedStack` com `ValueKey(_index)` recriava todas as
  páginas a cada troca. Sem a chave, abas mantêm estado e
  trocam na hora; Início/Lista/Calendário atualizam atrás
  do dado já na tela, sem spinner. Teste severo: chave por
  perfil nas páginas e UA de navegador no player externo.

### 0.0.45 (17/12/2026)

- **Detalhe abria outra mídia** (teste 17/12/2026, vários
  doramas): clicar na série "As Células de Yumi" (2021)
  abria o filme "¡Olé torero!" com a capa da série. Causa
  raiz: id TMDB não é único entre filme e série (sequências
  separadas; doc do Simkl exige `type` junto do `tmdb`) e a
  ponte TMDB→Simkl (`byTmdbId`) não mandava o tipo nem
  conferia o candidato — pegava o 1º resultado e cacheava
  a obra errada pra sempre (chave só pelo id). Correção:
  ponte manda `type=movie|tv`, valida tipo (série TMDB pode
  ser anime no Simkl) e ano (±1) de todos os candidatos e
  escolhe o melhor — sem candidato válido, fica sem
  rastreio em vez de abrir a obra errada. Cache da ponte
  virou `bytmdb-v2|tipo|id` (o envenenado é abandonado,
  nunca lido). Extras/título localizado do TMDB não caem
  mais pra outra rota (tv→movie era outra obra de mesmo
  número; filme de anime usa rota movie pelo `animeType`).
  Base local descarta entrada envenenada já salva (ano do
  item longe do lançamento/estreia do registro, >2) e não
  mescla mesmo id Simkl com tipo diferente; chaves de
  dedupe da busca/Descobrir ganharam o tipo junto do id
  TMDB. Confirmação é o teste dele reabrindo os doramas.
- **Live Pluto não abria + EPG vazio** (teste 17/12/2026):
  canal ao vivo sem UA próprio usa UA de navegador (servidor
  de live barra UA desconhecido; Arvio abre na hora), vigia
  de travamento conta buffering (spinner >1 min nunca mais),
  `cache-pause-initial: no`. EPG: `.xml.gz` descomprimido
  (`decodeEpgBytes`), `x-tvg-url` da lista adotado sozinho se
  não há EPG configurado, casamento canal×EPG sem
  acento/caixa/pontuação, título CDATA. Confirmação é o teste no PC do Leandro.

### 0.0.44 (16/12/2026)

- Paginação do Descobrir não apaga o carregado + base local
  offline reforçada (texto em pedaços prioritários, 12 mil
  títulos, capas otimizadas w342 dentro do limite do cache).
- Carrosséis param nas pontas (`CarouselEndStop`): Home,
  relacionados/recomendados/similares, elenco, episódios,
  temporadas, esportes e trailers sem vazar foco ao segurar
  ←/→ no primeiro/último item.
- Busca exibe no idioma configurado: título alternativo acha,
  card mostra o localizado (TMDB, cacheado); nome buscado
  fica como alternativo pesquisável na base local.
- Canais: EPG como continuação da linha do canal (botão 1/4
  + EPG no restante, régua compartilhada), sem coluna
  separada; Esportes como agregador automático além de
  Todos/Favoritos (TV/PC e celular).

### 0.0.43 (16/12/2026)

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

### 0.0.42 (16/12/2026)

- Descobrir: filtros viram rascunho — mexer no painel não
  consulta nem muda a grade; só **Aplicar filtros** (rodapé
  fixo do painel, sempre visível) confirma de uma vez.
  Fechar sem aplicar descarta. Causa do "Séries + Japão
  mostrando tudo": com a cota do Simkl estourada, a queda pra
  base local ignorava país/formato; `LocalBase.browse` agora
  respeita tipo/gênero/ano/década/nota/país/formato/emissora
  (país desconhecido não passa; idioma só infere país quando
  inequívoco). Auditoria de filtros: gêneros completos do
  Simkl, mais países, **emissora/plataforma** (só slugs
  documentados), **década**, anos até atual+1, Nota 5+;
  busca com texto filtra país/formato localmente. Resposta
  velha não pinta a grade; troca durante busca não se perde.
- Calendário pessoal: só o que a pessoa acompanha
  (assistindo/quero assistir/em pausa), anime + série +
  filme, semana e mês, cruzando a biblioteca local com os
  arquivos CDN do Simkl (0 cota, só baixa tipo seguido).
  Colunas dos dias roláveis na altura da tela; capas do
  cache local em disco (`LocalPoster`, baixa uma vez).
- Crash canais/Pluto: prévia de canal removida (era um
  segundo player libmpv vivo sob o player cheio; vídeo só no
  player). Player ao vivo blindado: cache/demuxer enxutos
  (30s/32MiB/8MiB), teto de variante HLS, hwdec só codecs
  seguros, sem seek no live, textura redimensionada com
  coalescência e dimensões pares, erro/fim/travamento do
  live reconecta até 3× e depois erro amigável — nunca
  fecha o app.
- Canais em 3 colunas na tela inteira: categorias (com
  contagem) | canais | grade de horários do selecionado
  (EPG/agora-a seguir + Assistir). Toque seleciona; nada
  toca na lista. Compacto mantém chips + toque abre.

### 0.0.41 (16/12/2026)

- Descobrir: Filtros logo ao lado da busca (base local fora
  do caminho); foco preso no painel de filtros — setas/Tab
  só dentro dele, voltar/Esc fecha, descer além da última
  fileira fecha e cai nos resultados.
- Detalhe: relacionados/recomendados/similares restaurados
  (cache em disco do detalhe não guardava as listas e a 2ª
  visita servia o cache sem elas; agora forma completa +
  chave `detail-v2`, aviso com tentar de novo quando o
  detalhe completo falha). Abaixo do elenco no TV:
  relacionados primeiro à esquerda, notas/informações e
  extras do TMDB à direita, nada removido.

### 0.0.40 (16/12/2026)

- Descobrir: topo compactado de 3 linhas pra 1 linha fixa
  (busca + resumo/contagem + aviso discreto da base local +
  botão Filtros com badge de filtros ativos), sem título
  próprio (cabeçalho já identifica). Filtros abrem em painel
  flutuante sobre os resultados (grupos Tipo/Refinar/Formato),
  sem empurrar conteúdo e sem abrir/fechar sozinho ao rolar
  ou navegar; fecha clicando de novo, voltando ou tocando
  fora. Abrir restaura o foco no chip selecionado; fechar
  devolve o foco ao botão. Referências: Netflix (barra
  persistente no topo, categorias dentro da busca), Stremio
  (filtros de acesso fácil no Descobrir), YouTube TV
  (categorias/filtros no topo), Plex (estado do filtro
  visível) e guias 10-foot (foco restaurado, voltar um nível
  por vez, sem armadilha de foco).
- Detalhe TV: Minha lista (split button + stepper) na mesma
  linha de Assistir/Fontes/Trailer, só botões sem caixa
  grande, 48 de altura; stepper com − e + focáveis
  separadamente, contagem no meio, OK aplica na hora.
  Episódios perto do topo (~2 cliques), emissoras/gêneros
  abaixo dos episódios, carrossel para nas pontas sem vazar
  foco pro elenco. Abaixo do elenco: relacionados/
  recomendados/similares à esquerda, caixa de notas/
  comunidade/informações em coluna à direita (≥1100px, uma
  parada de foco; estreito empilha). Painel lateral do topo
  removido.

### 0.0.39 (16/12/2026)

- Trava de player único (`PlayerGate`) + `_play` sem reentrada:
  clique repetido não empilha players nem gera outra chamada.
- Tela de carregamento própria ao clicar episódio/Assistir
  (`PlayLoadingPage`, logo pulsando, Cancelar); player substitui
  a tela na pilha; cancelar descarta o resultado.
- Navegação TV: trocar coluna ↔ cabeçalho aplica na hora;
  cabeçalho persiste na página do título.
- Descobrir: filtros encolhem ao rolar/navegar nos resultados
  (barrinha com busca + resumo + botão Filtros); voltar uma vez
  reabre, voltar de novo vai ao cabeçalho; foco não prende na
  barra de pesquisa (setas saem do campo).
- Detalhe TV pensado pra 16:9: ações + sinopse na coluna
  central com foco inicial no Assistir; painel lateral de
  notas/comunidade/informações como uma parada só de foco
  (largura ≥ 1100); seções só de informação viram parada própria
  em vez de serem puladas; stepper de episódios em pílula única
  (←/→ ajusta, OK salva), split button em pílula mantido.
- Player: dois cliques do mouse = tela cheia (botão e tecla F
  também; canal nativo `poteplay/window` no Linux, imersivo no
  Android); toque duplo nos lados avança/volta 10s, no centro
  pausa; atalhos de teclado (espaço/K, J/L, setas fora da TV,
  M mudo, N próximo, E episódios, S fontes, A áudio, C legendas,
  Esc sai de painel/tela cheia, teclas de mídia); botão Próximo
  episódio e painel de Episódios subindo do canto da barra como
  o de Fontes (escolher devolve o episódio pra quem abriu tocar).

### 0.0.38 (16/12/2026)

Requisições mínimas do Simkl (biblioteca local + delta, contador
de cota), base local de texto, busca híbrida TMDB × Simkl, fila
local de alterações pendentes. Detalhe em `docs/passos.md`.

### 0.0.37 (16/12/2026)

Cota diária do Simkl tratada, Detalhe TV com episódios abaixo da
descrição, navegação sem barra solta, coluna × cabeçalho na TV.

### Anteriores

Ver `docs/passos.md` (histórico completo por versão) e `MAPA.md`.
- **Relevância por pontos invisíveis**: assistido 5, abrir grade/Ver tudo 3, clique no item 2 (clique conta porque histórico não guarda canal/jogo — esporte/ao vivo não perde relevância); semeadura da Minha Lista/histórico na primeira abertura (teto 20/tipo, uma vez por perfil); decaimento pela metade a cada 30 dias; fixados/manual respeitados, Home estática. Adicionar catálogo: espaço do ícone de trocar reservado mesmo sem ele, texto alinhado. Player: setas do PC corrigidas (foco da barra consumia; handler global fora do modo TV/painel), scroll livre=volume, sobre barra do tempo=tempo, sobre barra de volume=volume, cursor some com o HUD. Contas: cópia completa do Simkl x editados aqui, números separados.

### Proposta aguardando aprovação: utilidades de player (VLC/MPV)

Pesquisa 18/12/2026, NÃO implementar sem o sim do Leandro.
Avaliação contra o app atual em 20/12/2026:
`docs/avaliacao-vlc-kototoro.md` (relevante/redundante/
descartar/estacionar por item; esta lista é a origem).
Já temos: play/pausa, seek ±5/10s, volume/mudo, tela cheia,
velocidade, formato/zoom, faixas áudio/legenda + atraso,
legenda externa/busca, pular abertura/encerramento, próximo/
anterior, episódios, fontes, relógio/fim, downmix, atalhos.

Falta e valeria (ordem sugerida):
1. **Ir pra tempo específico** (Ctrl+T do VLC): digitar
   42:10 e pular — barato, útil quando sabe onde parou.
2. **Capítulos** (MPV PgUp/PgDn, VLC): navegar capítulos do
   arquivo além de abertura/encerramento.
3. **Loop A-B** (VLC/MPV): repetir trecho — estudo de cena/
   idioma; barato com seek.
4. **Foto do quadro** (MPV s, VLC Shift+S): salvar imagem da
   cena; libmpv já sabe, falta destino/UI.
5. **Atalhos de faixa** (MPV #/j, VLC B/V): trocar áudio/
   legenda sem abrir painel.
6. **Quadro a quadro** (MPV ./,, VLC E): pausado, avançar
   1 frame — nicho, barato.
7. **Equalizador/normalização de volume** (VLC): diálogo
   baixo x explosão alta; médio, libmpv tem filtros.
8. **Marcadores/bookmarks** (VLC Ctrl+B): guardar momentos
   do título; médio (persistência por título).

Não vale agora: conversão/gravação de stream, efeitos de
vídeo (brilho/contraste já é do aparelho), playlist genérica
(episódios já cumprem), skins.

## 0.0.61 (19/12/2026) — bug severo status
- Identidade local por qualquer ID (Simkl/TMDB/IMDb/extensão/título+ano): status/episódios/nota persistem local primeiro p/ TMDB/extensão sem ponte; Simkl é backup quando reconhece. Assistido marca todos exibidos. Salvamento automático, botão Salvar removido.

## 0.0.62 (19/12/2026) — verificador de atualização
- GitHub Releases sem token: estável release normal, instável pre-release `-instavel`; interruptor "Receber versões instáveis" (aparelho) em Configurações → Sobre → Atualizações, verificar manual, aviso automático 1x/12h dispensável, listinha da versão e download do asset certo da plataforma. Workflow local: assets padronizados + SHA256SUMS + pre-release automática (Leandro re-sobe o build.yml atualizado).

## 0.1.1 — Leva A (20/12/2026, sobre a 0.1.0 beta)
Grade 3 colunas celular proporção Home; episódios abaixo descrição; botões Detalhe compactos; cabeçalho sem sobreposição; filtros streaming roláveis; Fontes assistindo painel alto+filtros colapsados; painéis player roláveis; cor Sistema Android CorePalette; Mentalista external_ids TMDB; TextField TV/PC ↑/↓ sai e voltar desfoca; login TV QR device flow Simkl.


## 0.1.1 — Leva B (20/12/2026, revisão +1011)
Android TV detectado em Automático (layout TV de verdade); voltar sobe hierarquia até Home focada na navegação e só fecha com setting; barra lateral/topo alcançável; foco visível padrão banner em navegação/categorias/capas; sem setas de carrossel na TV; foco no banner rola Home ao topo; volume Android pareado com toggle (auto ligado); orientação player horizontal fixo/automático; seções longas Detalhe colapsadas ~2,5 linhas com seta; toque repetido aba volta início/recarrega, Configurações raiz ou foco Salvar pendente; cartão Assistindo/status+episódios+nota largura inteira só celular vertical (status sozinho linha cima largo igual caixa; PC/TV compacto), sinopse sem HTML cru (`<br>` etc.); player celular em pé respeita status bar (título/voltar/engrenagem abaixo da área segura superior); painel Fontes rola inteiro (título/chips/filtros junto); Pular abertura some com painel aberto; painéis player: lista lateral só PC, Android celular/TV tela inteira vídeo atrás sem pausar auto, roláveis, TV direcionais/OK/voltar fecha painel.


## 0.1.2 (20/12/2026)

17 itens da fila: foco TV (pastas/temas), gramática D-pad (slider/seletores/TextField dois estados), cartazes configuráveis (colunas celular/TV, linhas TV, padrão TV 4), leveza carrossel, player (gestos, status bar, indicador vertical, qualidade adaptativa/única), próximo episódio (bug da fonte anterior corrigido, card com thumb/contador 15s, pré-busca com setting/modo econômico), Install in Stremio com confirmação, logo das extensões e botões Assistir/Fontes/Trailer dividindo largura igualmente.

Sessão ociosa TV (20/12/2026, entra na 0.1.2): tempo configurável (desligado/15/30/60 padrão/120/240 min) em Configurações → Perfis; segundo plano/fechar grava instante em disco (Android pode matar sem aviso), voltar/abrir após o tempo limpa cache leve (imagens + caches de leitura em memória, sem login/biblioteca/disco) e reabre em "Quem vai assistir?"; parado na frente conta sem tecla/toque, sem interromper player/detalhe. Só TV e 2+ usuários.

Estudo Arvio TV (20/12/2026): referência de navegação/configurações por controle registrada em `docs/navegacao-arvio-tv.md`, comparada à gramática atual, sem copiar código.

Estudo Nuvio/Stremio TV (20/12/2026): referências complementares registradas em `docs/navegacao-nuvio-stremio-tv.md` e comparadas ao Arvio/gramática atual — mestre-detalhe e profundidade organizada do Nuvio, contenção do Stremio, sem copiar código e sem adotar slider que altera ao focar.

Confirmado Leandro 2026-12-20: QR Simkl TV conectou bem; Windows colega abriu assistiu sem problemas relatados.
Confirmado Leandro 2026-12-20: atualização pelo app deu certo.

## 0.1.3 — TV parte 1+2 + performance (21/12/2026, +1030 instável)

Teste do Leandro na TCL: barra horizontal padrão (coluna só explícita), anel de foco visível Descobrir/filtros/busca/navegação/Detalhe (temporada, gêneros via chips colapsáveis, relacionados/recomendados/similares/elenco) — causa raiz: TvFocusFrame escutava Focus filho e não acendia com foco ancestral (busca); dica OK vira pílula antes da seta, 13px, só com foco; banner inteiro focável (lados trocam, limite/cima sai navegação, baixo fileira, OK abre); Detalhe voltar pras ações rola ao topo (capa inteira); Calendário dia focável + popup de mídias, voltar fecha; Configurações TV mestre-detalhe sempre, pastas compactas sem descrição, selo "N fora do padrão" + filtro Só modificadas, ↑/↓ nas pontas não pulam de coluna, seletor Layout em chips com moldura, busca com anel; padrão TV 7 colunas (janela estreita limita). Performance: coordenador único de molduras de foco (sem varrer árvore por tecla), slider em rascunho só aplica no OK (escala/fonte não rebuilda app a cada seta), descarte de OK/voltar repetido e rajada de setas enfileirada, banner decode 960 na TV. Versionamento (Leandro 21/12): correções 0.1.3/0.1.4, features grandes (LAN etc.) só 0.2; ~34 frentes autorizadas, divididas em levas, bugs/performance TV primeiro, changelog por release.

## 0.1.7 — pendências do teste na TV (noite de 21/12/2026, relatadas no chat principal)

Registrado para nada se perder; a 0.1.7 segue acumulando e só
publica quando o Leandro fechar a leva. Já entraram nela (chat
especializado): ilhas de Configurações, card
compacto/confortável, legendas de extensão, Torrent/P2P
desligado por padrão com debrid, tag Hentai, cantos dos
filtros, auditoria de arredondamento/foco e filtro de faixa
etária. Pendente do teste dele na 0.1.6, em ordem:

1. **Player TV (prioridade máxima):** reprodução trava e
   congestiona o aparelho inteiro, mesmo em 1080p com arquivo
   de pouco mais de 300 MB (não era o 4K; ele desativou 4K e
   144p e travou igual). Sem navegação pelo controle nos
   controles de baixo; tirar o play/pause gigante do centro
   na TV (controles já ficam embaixo). Ao despausar, acumula
   informação no centro da tela. Voltar: 1º toque esconde a
   interface e o vídeo continua; 2º toque sai do player
   (hoje o 1º toque já sai).
2. **Menu de contexto do episódio:** abrir onde está o
   episódio selecionado ou no centro da tela, nunca no canto
   superior. Segurar OK para abrir o contexto não pode dar
   play: esperar soltar o botão antes de aceitar o próximo
   comando.
3. **Fonte de pesquisa como filtro de verdade:** selecionar
   uma extensão (ex.: King Cine, que não mostrou nada e ficou
   como Mesclado) troca o catálogo na hora, sem precisar
   clicar em Descobrir para atualizar; nem todas as fontes
   funcionam hoje. Ele vai confirmar no Stremio se o King
   Cine isolado entrega catálogo, mas o pedido vale de
   qualquer jeito. Com "Todos", mostrar tudo da extensão.
4. **Dicionário de tipos:** unificar como cada extensão
   nomeia os tipos — "movie" é Filme; "animes"/"Anime"/
   "Animes" é Anime; idem variações de escrita/idioma para
   Série — para Filmes/Séries/Anime identificarem o conteúdo
   dentro de qualquer extensão.
5. **Dois anéis de navegação na TV:** ao mudar a força do
   arredondamento, aparecem dois anéis de foco sobrepostos
   com raios diferentes, perceptível nos cantos (ex.: botões
   da página de uma série). Um anel só, seguindo o
   arredondamento escolhido, em toda tela — sintoma exato da
   auditoria de arredondamento já feita, a reverificar no
   aparelho.

## 0.1.14-instavel (publicada 23/12/2026)

- Layout Detalhe: PC/largo cartão de rastreio ao lado da capa
  no espaço do cabeçalho; mobile Assistir/Fontes empilhados
  abaixo do título/meta ao lado da capa, mesma largura/altura,
  cartão de rastreio abaixo do pôster como estava; sem botão
  espelhar (lógica futura não decidida); gêneros embaixo.
- Contagem de episódios única na tela (maior entre lista real
  e metadado) e status traduzido pt-BR.
- Painel de filtros (prints Leandro 0.1.13): largura contida
  a 720 no PC, Organizar dropdown de 260 em vez de largura
  inteira, switches Filtrar lado a lado no largo/empilhados
  no estreito, barra de rolagem sempre visível e rodapé fixo
  fora da área rolável com fundo próprio, sem cobrir conteúdo.
- Correção Leandro 23/12: PC painel de filtros usa o espaço
  sobrando (até 1120) com grupos em 2-3 colunas, todos os
  filtros visíveis sem rolagem quando couber; mobile ficou
  muito bom organizadinho, sem mexer; TV mantém layout padrão
  compacto fácil no controle — colunas na TV só se ele aprovar
  o resultado depois.
- Rodapé dos filtros compacto de uma linha (estado curto +
  Limpar/Aplicar de 40, sem bloco alto) no mobile e PC;
  mobile com respiro menor, grupos mais juntos e selo
  "role para ver mais" deixando a rolagem clara.
- Continuar assistindo/Minha Lista por último assistido de
  verdade (episódio marcado, filme concluído, progresso do
  player, last_watched_at do Simkl); só adicionado/editado não
  sobe. Organizador ganha "Atualizado recentemente" com essa
  base e é o padrão da Minha Lista.
- Histórico de assistidos além da Minha Lista (entrada no
  topo da Minha Lista): episódios/filmes recentes com
  data/hora, abrir título/continuar, apagar item/limpar com
  confirmação, respeita perfil infantil/adulto oculto e
  registro automático privado/adulto; local primeiro, apagar
  não desmarca nem inventa sincronização.
- Animes da temporada na Home via AniList público sem login
  (season/year atual, popularidade, adulto fora, idade do
  perfil, cache leve 6 h, grade completa pelo carrossel,
  ativar/desativar no gerenciador de carrosséis).
- Configuração rápida guiada (após criar perfil e em
  Configurações pra refazer): interesses anime/série/filme/
  esporte/canais pré-configuram carrosséis/abas, logins
  opcionais, permissões só as realmente usadas explicadas e
  pedidas no momento certo, pular possível, infantil seguro.
- Botão Continuar do Detalhe (print Leandro 11/12): alvo é
  progresso real ou próximo regular não assistido mesmo ainda
  não lançado (T1:E12, nunca volta E1); botão mais largo
  (212) numa linha sem encolher Fontes (mínimo 112), mobile
  primário proporcional maior. Teste `continue_target_test`.
- Validação local 23/12: analyze limpo; bateria completa
  886 verdes + 7 goldens/rótulos atualizados e reverdes nos
  arquivos afetados; goldens 400/1280/1920 olhados (Detalhe,
  filtros, configurações). Sem publicar; prova final é CI +
  teste do Leandro nos aparelhos.
- Player TV degrau E (SmartTube): a 0.1.13 reiniciou a TCL
  antes do vídeo aparecer, então Media3 na TV agora toca numa
  tela nativa Android (Activity sem Flutter durante a
  reprodução, SurfaceView direta, controles D-pad mínimos:
  voltar em camadas, play/pausa, ±10 s, barra de tempo,
  Áudio/Legendas, Fontes, Pular quando há segmento). O Dart
  continua dono de fila de fontes, progresso, marcar
  assistido e próximo episódio pelo mesmo contrato de estado;
  erro sai da frente e degrada como antes (outra fonte ou
  tela honesta), pergunta continuar é na própria tela nativa,
  diagnóstico diz "tela nativa sem Flutter" + decoder que
  engajou. Celular/PC no caminho atual. Sem SDK Flutter/Kotlin
  nesta VM: testes da ponte escritos
  (`native_player_tv_test.dart`), compilação e fluidez
  aguardam CI + TCL do Leandro — não pedir pra repetir o
  teste que reiniciou na 0.1.13, é build nova.
- Botão Continuar só com o rótulo "Continuar" (Leandro,
  23/12/2026): episódio alvo/minutagem fora do botão como
  texto secundário ("Próximo: T1:E12" / "Parado em N%"),
  largura espaçada estável (192) em PC/mobile/TV — episódio
  de 4 dígitos ou filme de 2h+ não quebra a fileira. Alvo
  correto mantido (11/12 → E12).

0.1.15 (23/12 noite, última do dia): otimização máxima RAM abrir vídeo TV — AAC/MP3 software-only, buffer teto pelo livre real 8-24MiB, caches liberados antes player, cache imagens menor, interno nunca cai player TV, diagnóstico QR grande primeiro + código curto + caixa rolável controle. Aguardando CI/TCL.

0.2.0 (sem publicar): volta player próprio app na TV — Activity nativa separada rejeitada por parecer outro player; interno sempre Media3 PlatformView + HUD PotePlay, externo só escolha explícita MPV/VLC/aparelho, erro na nossa tela com trocar fonte. Teste regressão chooseUseNativeTvPlayer.

0.2.0 (sem publicar): modo desempenho adaptativo
(Leandro 23/12 noite: não capar tudo, gerenciar/redirecionar
conforme necessário). RAM real medida pelo canal nativo
(total/livre/lowMemory/lowRam): desempenho força só em TV
fraca de verdade (<=1280 MB/lowRam, TCL 917), TV forte mantém
escolha; pôster decodifica no tamanho exibido (teto 256
desempenho/342 normal, banner 720), listas/carrosséis só
visível (cacheExtent 0), animações/transições desligadas,
sem pré-carga/próximo episódio adiantado, extensões uma por
vez só quando chamadas (teto 200 fontes/extensão), caches
liberados antes do vídeo só com RAM apertada e restaurados
do disco ao voltar (cache de imagens volta ao tamanho com
folga). Fonte incompatível Media3 (contêiner avi/wmv/flv/rm/
vob/iso/divx/mpg, codec xvid/divx/wmv/vc-1 declarado) sai da
fila automática antes de abrir, manual continua mostrando;
erro PARSING_CONTAINER marca assinatura extensão+formato e
pula irmãs sem repetir 3x; qualidade adaptativa por RAM
livre (<180 MB prefere 720p se existir, folga mantém 1080p).
Player próprio do app e diagnóstico mantidos. Teste novo
performance_mode_test; sem SDK nesta VM, CI + TCL confirmam.

0.2.0 (sem publicar): extensão FFmpeg de áudio do
Media3 (modelo Just Player, Leandro 23/12 noite) — artefato
`org.jellyfin.media3:media3-ffmpeg-decoder:1.9.0+1` (GPL-3.0,
compatível com o app; Google não publica o módulo, construído
contra Media3 1.9.0 e compatível em binário com 1.11.x),
`EXTENSION_RENDERER_MODE_ON` (depois do hardware, nunca na
frente): AC3/EAC3/DTS/TrueHD por software só quando a TV não
tem decoder; AAC/MP3 seguem software-first provado na TCL.
Crédito Just Player + FFmpeg em Créditos/README e teste.
Tamanho: lib nativa de áudio só (sem vídeo), APK armeabi-v7a
cresce o tamanho dela — medir no CI comparando asset 0.1.15
(36,6 MB) e registrar; RAM residente não muda (só carrega
quando faixa precisa), CPU de áudio é o custo, igual AAC.
Auditoria leveza residente conferida: imagens cache 24/4MiB
apertado × 40/8MiB normal e pôster no tamanho exibido,
listas só visível no desempenho, animações off, extensões
sob demanda uma por vez, caches liberam/restauram por RAM
real — gerenciar adaptativo, sem capar função. Fonte
compatível antes de abrir e um caminho só na TV já em curso
nesta leva. Sem SDK nesta VM: CI + TCL confirmam som AC3/DTS.

0.2.0 (sem publicar): casa de 1 GB (Leandro,
23/12 noite — "se tá no player não tem pq tá na memória
outras coisas"). Auditoria: antes só soltava cache leve se
fraca/apertada; catálogo seguia vivo no IndexedStack
(todas as abas), banner/timers/pré-carga sem suspensão e
diagnóstico só durante. Agora `memory_house.dart` decide
adaptativo (TV fraca=full, apertado/desempenho=light,
folga=none, sem capar função): entrar no player interno
solta imagens/caches leves, suspende catálogo via
TickerMode nas abas (animações/tickers param; estado,
rolagem e dados carregados ficam — suspender não é matar),
banner não gira, pré-carga da base não roda e teto de
imagens cai pra 8/2MiB durante o vídeo; sair restaura
teto/suspensão sem recarregar nada (caches voltam do disco
sob demanda). Foto de RAM antes/durante(5s)/depois no
diagnóstico copiável ("Memória: casa 1GB (full): antes
98/917MB → durante … → depois …"). Idempotente em troca
de fonte/episódio. Teste memory_house_test; sem SDK nesta
VM, CI + TCL confirmam números reais.

- Cérebro central de RAM (0.2.0, Leandro 23/12 noite): `ram_brain.dart` decide num lugar só buffer (janela/teto pelo livre real), qualidade preferida (720 apertado/1080 folga), cache/imagens, pôster, animações, pré-carga e concorrência de extensões conforme RAM livre/total/lowMemory; histerese anti-oscilação (piorar imediato, recuperar com margem), durante o vídeo degrada suave em degraus sem matar nada e recupera com folga; decisões no diagnóstico copiável. Integra casa de 1 GB e modo desempenho; sem capar função.

- Redesenho Detalhe (0.2.0, Leandro 23/12 noite):
  celular e PC com mesmo cuidado, TV mantém funcionando sem
  piorar (sem travar por TCL/blur). Fundo capa expandida com
  blur suave e fade pro fundo do tema em 3/4 da altura (TV fraca/
  desempenho: gradiente de opacidade, sem imagem/blur), top bar
  transparente voltar/compartilhar (copia título)/salvar com
  scrim de contraste, pôster centralizado raio 16–20dp com
  sombra, título/meta centralizados com respiro, ações
  horizontais Continuar accent do preset em destaque + Fontes/
  Trailer/Na minha lista secundários (celular: destaque numa
  linha, secundários na de baixo), Material 3 nos tokens do tema. Preservados Disponível em/Salva em,
  dropdown Assistindo e demais status, stepper de episódios
  (ex. 7 de 12), avaliação, sinopse e episódios. Barra
  inferior no celular: Início/Explorar/Minha Lista/Perfil.
  Teste detail_redesign_0116 (400/1280/1920, golden quando
  PNG existir); sem SDK nesta VM, goldens/screenshots a
  regenerar e olhar no CI/local antes de publicar.

Padronização telas 0.2.0 (capturas Leandro 23/12, lotes A/B/C): M3 nos tokens do tema ativo, bottom nav 6 destinos pill ativo com rótulo do selecionado, pôster título único com scrim forte e badges discretos, Início herói imersivo fade 3/4 Em alta Assistir/Detalhes indicadores (TV mantém margem/altura/foco), Descobrir busca/filtros sheet preservando fontes/opções, Minha Lista cabeçalho contador histórico atualizar busca grid3 modal com superfície visível, Calendário Semana/Mês hoje destacado semana sem coluna infinita no celular mês com indicadores e painel do dia, Canais busca chips categorias play à direita, Configurações busca avançadas grids badges ícones. Dados/fontes/contadores/sync/filtros preservados. Goldens banner 400/1280/1920 a regenerar/olhar no CI (sem SDK nesta VM).

- Temas/tokens 0.2.0: `PoteThemeTokens` no tema ativo governa fade/fundos/bordas/botões/pills/nav/diálogos; #0B0E0C só como fundo do preset Verde, nunca fixo em tela. AMOLED preto puro, escuro suave fundo da paleta, claro scrim leve com texto escuro; scrims top bar/banner/pôster com contraste WCAG; accent primary/primaryContainer do preset. Blur adulto/detalhe em aparelho fraco/desempenho cai pra opacidade+scrim. Teste theme_tokens_0116 (claro/escuro/AMOLED 400/1280/1920, golden quando PNG existir); sem SDK nesta VM, regenerar/olhar screenshots no CI/local antes publicar.

- Vidro fosco de verdade 0.2.0 (Leandro escolheu
  vidro real 23/12, conceitos Início/Explorar): `glass.dart`
  FrostedSurface com BackdropFilter sigma 16, superfície
  translúcida/borda fina dos tokens do tema (claro/escuro/
  AMOLED/preset). Aplicado busca (TvTextField fora da TV),
  chips translúcidos no tema (sem blur por chip), painel de
  filtros/histórico, janelas flutuantes/menus, navegação
  inferior/lateral/topo, hero Em alta/Detalhes, botões do
  topo e barra do Detalhe; diálogos/sheets/menu no tema
  glassStrong. Explorar conceito: filtro verde sólido,
  chips Todos/Filmes/Séries/Anime aplicados na hora, pill
  da nav accent com ícone onAccent. Fallback opacidade
  0.96 sem blur em TV, TV fraca, modo desempenho ou RAM
  apertada. Custo medido por construção/teste: 1
  BackdropFilter por superfície (cena busca+selo+nav = 3;
  tela típica 2–4, sheet aberta +1), RepaintBoundary por
  superfície, sigma fixo 16 — FPS/RAM reais só CI/aparelho
  confirmam (sem SDK nesta VM). Teste glass_0116
  (decisão/tokens/cena 400/1280/1920 golden quando PNG
  existir/fallback/flutuante).

- Remaquiagem swarm ondas 1–2 (0.2.0, Leandro
  23/12 noite, validadores em hierarquia): design system
  único em `app/lib/settings/design_system.dart` +
  `docs/design-system.md` — tokens espaço/margem/raio/tipo
  (piso 12 com clamp e PoteTextScaler único)/alfa, componentes
  PageHeader/SearchFilterBar/ChipRow/SectionHeader/PoteButton/
  PotePanel/PoteStateView, vidro fingido em superfície pequena
  e blur real com orçamento executado de no máximo 2 por tela
  (prioridade nav/flutuante; supersede a contagem 2–4 da
  entrada do vidro acima), backdrop Detalhe/capa adulta por
  decode minúsculo sem shader, foco TV preenchido visível
  (onPrimary + fio na forma exata), geometria nos defaults,
  botão/chip 48 linha única, SmartLogo decode 64px/cache LRU,
  RamPlan consumido de verdade (animações/pôster/altura/
  janela+bytes nativo com diagnóstico do aplicado), foco
  inicial Shell TV. Testes design_system_onda1 (6) e onda2
  (10). Verificação de integração 24/12: balanceamento de
  chaves/parênteses conferido nos arquivos centrais, nenhum
  fontSize literal abaixo de 12, BackdropFilter só em
  glass.dart. Sem SDK Flutter/Dart nesta VM: analyze, testes,
  goldens/screenshots 400/1280/1920 regenerados e olhados e
  prova em aparelho aguardam CI/local — nada publicado,
  versão segue 0.1.15. Próximas ondas: migrar literais
  restantes tela a tela e adotar componentes nas telas
  grandes (Home/Descobrir/Configurações).
Teste Leandro TCL 24/12 0.2.0: vídeo tocando, não está mais travando.

## Próxima leva (acumulando, sem publicar)
- Player TV controle (24/12/2026, teste Leandro TCL 0.2.0 tocando sem travar): HUD inteiro alcançável no controle — ↑ da barra de baixo sobe pro flutuante visível (Pular abertura/próximo episódio/aviso de RAM) ou barra de cima (voltar/Cast/engrenagem), ↓ volta pra onde estava, ←/→ no topo; painel foca primeiro item (escopo próprio) e devolve foco a quem abriu; erro com foco inicial em Tentar de novo.
- Spinner só travamento real: buffer normal com posição avançando não mostra roda; só abertura ou posição congelada ≥1,5 s (reavaliação 2x/s enquanto carrega, sem rebuild sem mudança).
- Aviso RAM apertada/fonte leve só com pressão crítica sustentada + travamento real (posição congelada ≥3 s); tocando bem silêncio; dispensável no controle/toque e não repete na sessão.
- Teste `player_tv_hud_020_test.dart`. Sem SDK na VM: analyze/testes/goldens aguardam CI da leva; prova final é o controle na TCL do Leandro.
Upgrade navegação player TV (24/12, pedido Leandro, pesquisa SmartTube/Just Player em docs/player-navegacao-tv.md): HUD escondido ←/→ busca acumulada passo acelerando execução única 700ms/OK, voltar cancela, ↑/↓ acorda no último botão, nome do botão focado acima da barra, OK/mídia básicos sempre. Sem publicar.
- Voltar/foco/Detalhe TV (24/12/2026, relato Leandro na TCL): voltar do controle (goBack/browserBack/Esc) em camadas no player — painel fecha, busca pendente cancela, HUD visível só esconde a interface, segundo voltar sai da mídia (sistema já fazia pelo PopScope). Foco perceptível em toda tela TV: véu focusTv + borda de 3px na forma exata (TvFocusOverlayPainter, episódio, split Minha lista), botões do tema com overlay focusTv e fio de 3px (preenchido/contornado/texto/ícone); auditoria dos focusColor transparentes = moldura/overlay próprio ou overlay global. Detalhe TV novo topo: capa à esquerda, título/meta/descrição (4 linhas) à direita, Continuar/Fontes/Trailer/Assistindo à esquerda e card de rastreio (360) à direita na mesma linha; ↓ uma vez dessa linha cai direto no primeiro episódio (nó próprio), temporada única vira rótulo sem foco, ↑ do episódio volta pra temporada/ações. Teste `detail_tv_focus_020_test.dart`; goldens detalhe-tv 1280/1920 mudam com o topo novo e precisam regenerar/olhar na CI (sem SDK na VM). Sem publicar.
- Foco TV sem anel (24/12/2026, relato Leandro: anel quebra a interface e o foco sumia pulando em Configurações): preenchimento focusTv 0,42 + borda interna de 4px pintada na forma exata (deflate, nunca por fora) + escala sutil só visual (TvFocusFrame 1,015/FocusBorderInkWell 1,02). Causa em Configurações: SwitchListTile tem duas paradas (linha + interruptorzinho) e a segunda acendia só o interruptor — overlay global agora acende a linha inteira (idem Checkbox/Radio; botão de ação no fim da linha acende só ele). Dropdown ganhou overlay global (só tinha sublinhado). Tema: todo botão (preenchido/texto/elevado/contornado/ícone/segmentado) com borda interna 4px + overlay forte na TV, focusColor focusTv, switch/caixa/radio/campo reforçados. Destaques próprios fracos corrigidos: navegação lateral/topo, slider TV, portão de seletor, menu ancorado, episódio, HUD do player (botões anulavam a borda do tema com side:null; timeline focada com trilha/polegar maiores). Auditoria: todo focusColor transparente tem pintura própria ou overlay global. Teste `focus_tv_020_test.dart` (linha inteira, dropdown, tema, cena Configurações 400/1280/1920 com golden quando PNG existir — regenerar/olhar na CI, sem SDK na VM).
- Player, regra das setas (24/12/2026, Leandro): atalho direcional só com HUD escondido (←/→ busca acumulada, ↑/↓ acorda). HUD visível: setas são navegação normal de foco nas barras, sem seek/volume; sem botão focado, seta só entra nos controles. Vale também fora da TV (teclado). Timeline focada continua buscando com ←/→ (é o controle de busca, nomeado na tela). Voltar com HUD visível só esconde a interface (já fechado antes, timing conferido). Teste em `player_tv_hud_020_test.dart`. Sem publicar.
- Barra/foco Home (24/12/2026, Leandro): app TV abre com foco no botão Início (causa: condição antiga nunca focava, escopo raiz sempre tem contexto); barra horizontal 64→48 (3/4), botões 40, esticada ponta a ponta, FrostedSurface borderless+subtle (sem borda lateral cortada/clareando, cor fraca página no fallback TV). Teste `nav_bar_021_test.dart` (altura/largura/sem borda/cor/foco Home, golden barra-tv-1280 quando PNG existir); teste círculo atualizado 48→40.
- Leva fechada pelo Leandro 24/12/2026: publicada como **0.2.1-instavel** (0.2.1+2010), changelog `docs/changelog-0.2.1.md` sem figurinhas.
- Borda duplicada do hero + foco do Continuar (24/12/2026, foto Leandro na TCL, pós-0.2.1, sem publicar): hero tinha DUAS bordas de raios diferentes — a moldura de foco (raio do banner) e o overlay global pintando oval por dentro. Causa: banner é Focus por fora e TvFocusFrame por dentro; o global só procurava moldura nos ancestrais, não via a descendente e pintava a segunda com raio padrão de botão (pílula 999 no Bem redondo = oval). Correção: global não pinta se houver moldura descendente no mesmo retângulo do foco (regra geral, qualquer tela com esse padrão); raio do hero virou token único `PoteRadius.hero` (base 14 escalada pela Geometria) lido pelo recorte da capa, convite Simkl/TMDB e moldura de foco. Auditoria de bordas: demais Border.all são borda única da superfície (seleção/configurações com moldura no mesmo raio geoRadius igual), sem duplicação deslocada. Foco do botão preenchido (Continuar verde): overlay/borda eram onPrimary (escuro no tema escuro), escurecendo o verde e sumindo no fundo ao sair do Assistindo — agora onSurface clareando + borda interna 4px clara (preto no tema claro), igual ao split Assistindo. Testes: `hero_borda_unica_021_test.dart` (cena com foco global + Bem redondo: um pintor só, raio do token, recorte igual), travessia Assistindo→Continuar em `focus_tv_020_test.dart`, expectativa atualizada em `design_system_onda2_test.dart`. Goldens banner-home 400/1280/1920 regenerados e olhados (estavam velhos na altura 316×340, anterior a esta correção). Analyze limpo nos arquivos tocados.
- Botão expansível ícone→nome (24/12/2026, pós-0.2.1, sem publicar): regra do design system — grupo horizontal com ícone próprio recolhe pra bolinha e expande com nome no foco/seleção, empurrando vizinhos sem quebra, animação 160ms (off no desempenho), nome sempre no Semantics/tooltip. Detalhe TV: Continuar/Fontes/Trailer/Assistindo bolinhas 48, focada expande. Barra superior: Início/Descobrir/Minha Lista/Calendário/Canais/Configurações (+perfil) bolinhas 40, selecionado/focado expandem, compacto <720 pra não estourar. Título "Configurações" ao lado da busca removido quando o cabeçalho já mostra o nome (fica coluna lateral/celular). Auditoria: barra inferior celular já só-selecionado; player já nomeia o focado; coluna lateral fixa não expande (empurraria conteúdo/recorte); chips/cartões/episódios/fontes mantêm nome (rótulo é dado). Testes: travessia completa em `detail_tv_focus_020_test.dart`, barra+título em `nav_bar_021_test.dart`; goldens detalhe-tv 1280/1920 regenerados e olhados.
- Player TV travessia completa (24/12/2026, relato Leandro TCL): HUD abre foco visível no Tocar; velocidade 1x círculo 40 padrão (não pílula vertical); timeline intercepta setas antes do Slider via HardwareKeyboard (Slider consumia ↑/↓), ↓ ponto atual destacado sem legenda OK confirma, ←/→ busca acumulada, ↑ volta fileira botões; erro fileira própria topo→flutuante→Tentar/Trocar/Voltar→baixo, sem ignorar meio. Testes player_tv_hud_020. Leva fechada pelo Leandro: publicar **0.2.2-instavel** (0.2.2+2020), changelog docs/changelog-0.2.2.md sem figurinhas.
- Parear celular com TV + primeira tela (24/12/2026, pedido Leandro, entra na 0.2.2): opção separada não avançada em Conta e perfis, importar/exportar JSON avançado intacto. TV/celular mostra QR, outro escaneia dentro do PotePlay e conecta direto automatizado na mesma rede, sem navegador/nuvem; enviar/receber identificados, código 6 dígitos igual, confirmação/cancelamento dos dois lados + prévia antes de importar, sessão 5 min uso único, ChaCha20+HMAC, chave só no QR, PIN não viaja. Primeira tela do app zerado: Importar de outro aparelho já nasce recebendo e, ao importar, pula criação/configuração rápida sem placeholder fantasma (primeiro perfil importado vira padrão ativo). Sob o QR de recebimento: endereço curto manual pro computador colar/escolher arquivo de configuração exportado (sem logins), exigindo código, expirando com a sessão, uso único, teto de tentativas e confirmação+prévia no aparelho do QR antes de importar. Testes secure_transfer (sessão/cifra/manual/primeira tela), leva_0058 e goldens perfis-0058 400/1280/1920 regenerados e olhados. Prova pendente: celular/TV reais e APK armeabi-v7a na TCL.
- Foco uma pintura só (24/12/2026, hipótese Leandro confirmada na auditoria): TvFocusFrame aninhada acendia todas as molduras (véu 0,42 somado 2x/3x/4x, borda por raio) e ThemeData.focusColor forte somava segundo véu em InkWell/ListTile/chip sobre moldura/global; interruptor pintava dentro da linha, portão de edição pintava junto do controle interno, episódio/próximo episódio tinham focusColor explícito sobre o global. Correção: só moldura mais interna pinta preenchimento+borda no raio configurado; focusColor/overlay de switch-checkbox-radio transparentes na TV (fora da TV teclado mantém); portão editando não pinta; global desconhecido largo usa radii.card e curtinho quase quadrado mantém círculo intencional; InkWells Ver tudo/canais/próximo episódio declaram raio do card; card de Geometria usa g.scale(12) da opção em repouso/InkWell/foco. Testes focus_tv_020 (aninhadas=1 pintor raio interno, global card/círculo, geometria por opção, tema sem segundo véu), golden aparencia-geometria regenerado e olhado.
- Detalhe PC banner (24/12/2026, print Leandro 0.2.2 tema claro): fundo parava cortado no topo e atravessava a coluna de episódios; conteúdo com teto fixo 980 parecia estreitar ao alargar a janela. Correção: backdrop para na linha antes dos episódios (rightInset = coluna+divisor+respiro), altura 1,18×janela (720–1120) com fade dissolvendo só no fim (stop 0,72), larguras de conteúdo/rastreio/sinopse proporcionais à coluna disponível com teto de leitura. Teste detail_redesign_0116 com retângulo do backdrop; goldens detalhe-redesenho 1280/1920 regenerados e olhados. Sem publicar.
- Detalhe PC como TV (24/12/2026, pedido Leandro): pôster à esquerda, título/meta/descrição à direita, botões nomeados em linha e rastreio junto (mesma linha no PC largo, logo abaixo no estreito com coluna de episódios), episódios na coluna direita; principal na primeira tela, rolagem só pros extras (gêneros/elenco/relacionados). Celular segue centralizado. Testes detail_redesign_0116 (hero PC, ações à direita do pôster e dentro da primeira tela 1280/1920) e visual_detail atualizados; goldens detalhe-redesenho/detalhe 1280/1920 regenerados e olhados. Sem publicar.
- Detalhe PC 3 colunas (24/12/2026, referência Gemini aprovada pelo Leandro, sem publicar): PC ≥1100 vira esquerda fixa 272 sem rolagem (voltar flutuante, pôster 2:3, card Rastreamento com Disponível/Salva, stepper episódios, nota e Próximo T:E), central com rolagem própria (título/meta, ações nomeadas numa linha — encolhem em 1280 —, Sinopse, Gêneros e tags, Elenco foto 3:4, Notas e comunidade, Informações, Títulos alternativos, Relacionados/Recomendados/Similares, Onde assistir e mais; seção sem dado não nasce, nada inventado) e direita episódios 340–380 com cabeçalho fixo (compartilhar/salvar nele) e rolagem própria com scrollbar discreta; sem scroll global. Filme: esquerda+central. Abaixo de 1100 segue o arranjo anterior; celular/TV intactos. Backdrop atmosférico cobre esquerda+central, ~48% da altura, fade pro fundo do tema (claro/escuro/AMOLED) + sombra/gradiente escuro nas bordas de cima/baixo independente do tema realçando voltar/título/informações, sem faixa sólida atrás do título; decode 640 sem shader (blur do desenho por decode+fade, orçamento de blur preservado). Tokens/geometria do tema em tudo. Testes detail_redesign_0116/visual_detail (geometria 3 colunas, esquerda parada ao rolar central, backdrop) e theme_tokens; goldens detalhe/detalhe-redesenho/tema 1280/1920 regenerados e olhados lado a lado com a referência (proporções/espaçamentos conferidos; 1280 botões numa linha). Prova final: PC do Leandro no tema claro com capa real.
- Fundo Detalhe TV (24/12/2026, foto Leandro TCL 0.2.2): verde repetido em toda obra porque TV fraca/modo desempenho trocava o backdrop por gradiente accentContainer→page sem imagem. Correção: backdrop é sempre a arte da obra (fanartThumb, senão pôster) com fade pro fundo do tema, decode 256px (~150 KB, sem shader) em qualquer aparelho; thumb Simkl 160→320px pra arte ficar reconhecível; gradiente neutro raised→page só sem imagem nenhuma, erro de rede cai pra page. Card/botões não reorganizados (aguardando conceito Gemini do Leandro). Teste novo em visual_detail_tv (weakTv 917MB + fanart = Image 256 + só fade), goldens detalhe-tv regenerados e olhados. Sem publicar.
- Detalhe TV conceito Gemini + rastreio popup + barra configurável + foco leve (24/12/2026, conceito aprovado pelo Leandro mantendo botões expansíveis): TV pôster esquerda, título/meta/sinopse acima das ações, base pôster/botões alinhada, episódios sobem com cabeçalho+temporada na mesma linha e fileira visível na primeira dobra 1920/1280, backdrop arte da obra; card de rastreio fixo removido de TV/PC/celular/3 colunas e vira popup central pelo botão de status (status, Disponível em, Salva em, episódios, nota; foco inicial no status atual na TV). Barra de navegação por perfil: posição esquerda/direita/topo/inferior, ilha flutuante expansível ou fixada ocupando a tela, sempre visível ou auto-oculta 3–5s após o foco sair e reaparece ao navegar de volta; persiste e viaja na transferência. Foco: preenchimento 0,42→0,14 e borda 4→2px (tema/player/menus idem), perceptível pela borda sólida. Testes tracking_popup_023, nav_settings_023, detail_tv_focus_020, focus_tv_020; goldens detalhe-tv/detalhe-redesenho/aparencia-navegacao/nav regenerados e olhados 400/1280/1920.
- Bug Home TV só Continuar (24/12/2026, relato Leandro: 12 carrosséis configurados não apareciam apertando baixo): scrollCacheExtent 0 no modo desempenho não construía a fileira abaixo da dobra, foco sem destino. Correção: cache 800 nas listas da Home (um carrossel adiante), 500 em grades/listas/carrossel horizontal. Teste home_tv_rows_023 (guarda de fonte + travessia abaixo da dobra).
- Cleartext fonte HTTP (24/12/2026, diagnóstico Leandro ERROR_CODE_IO_CLEARTEXT_NOT_PERMITTED): network_security_config libera HTTP pra mídia/extensão escolhida pelo usuário (inclusive rede local) e força HTTPS nos domínios de conta/token (Simkl, AniList, TMDB, Trakt, MAL, GitHub, debrids, TorBox); se barrar mesmo assim, fila pula fontes HTTP irmãs e erro amigável manda trocar de fonte (preferência HTTPS). Teste cleartext_023. Leva fechada: publicar **0.2.3-instavel** (0.2.3+2030), changelog docs/changelog-0.2.3.md sem figurinhas.
- Fundo Detalhe sem véu (24/12/2026, print Leandro PC 0.2.3 tema claro): o que cobria a capa eram duas camadas sobre a arte em `_detailBackdrop` — gradiente da cor da página (alfa 0,18→0,58→1 no claro) sobre a imagem inteira e, no PC 3 colunas, gradiente preto nas bordas de cima/baixo (0,38/0,2). Removidas as duas: arte limpa, só dissolução transparente→página no fim do backdrop (55%→100% PC, 72%→100% demais). Teste novo `detail_backdrop_fade_test.dart` (gradiente transparente, nenhum preto sobre a arte); goldens detalhe/tema/visual regenerados e olhados claro/escuro 1280 — bandas pretas sumiram. Sem publicar; prova final PC do Leandro com capa real.
- Outdoor Detalhe PC alto (24/12/2026, correção Leandro ao print 0.2.3): não era só véu — o backdrop do PC 3 colunas tinha ~48% da janela e fade desde 55%, deixando só faixa estreita do outdoor. Altura dobrada pra ~96% da janela (720–1120) atrás de esquerda+central (e no PC com coluna de episódios), arte limpa sem véu/gradiente preto e degradê natural só na borda final (transparente até 84%, dissolvendo pra página nos últimos ~16%). Testes detail_backdrop_fade (claro 1280/1920: altura 0,96×janela, stops [0,0,84,1], nenhum preto sobre a arte) e detail_redesign_0116 atualizados; goldens detalhe-redesenho/tema regenerados e olhados claro 1280/1920. Sem publicar; prova final PC do Leandro com capa real.
- Barra lateral só ícone + flutuante sem reserva (24/12/2026, print Leandro PC 0.2.3): nome expandindo na ilha lateral sobrepunha desbalanceado e atrás da barra flutuante sobrava faixa vazia reservada. Correção: esquerda/direita (ilha ou fixada) só ícone em largura fixa, nome vira legenda ao lado do botão no hover do mouse e no foco do controle/teclado (Tooltip posicionado pra dentro da tela, some ao sair); NavShell flutuante/auto-oculta não reserva mais respiro — conteúdo em tela cheia por baixo da barra em toda posição. Testes nav_settings_023 (ilha 60px, botão 48 focado/selecionado, legenda fora da ilha no foco e no hover, conteúdo 1280×720 sem reserva nas 4 posições); goldens nav-coluna/cabecalho 1280/1920 regenerados e olhados (coluna uniforme só ícone). Sem publicar; prova final PC/TV do Leandro.
- Ilha sempre flutuante (24/12/2026, esclarecimento Leandro pós-0.2.3): estilo e visibilidade são eixos separados. Barra ilha fica sobre o conteúdo sem espaço reservado atrás em qualquer posição (esquerda/direita/topo/inferior) e visibilidade (sempre/auto-oculta), com conteúdo passando por baixo ao rolar; barra não-ilha fixada reserva espaço no fluxo inclusive auto-oculta (some da pintura sem conteúdo pular). Antes, fixada+auto-oculta também flutuava. Testes nav_settings_023 em matriz 4 posições × 2 visibilidades × ilha/fixada conferindo retângulo do conteúdo antes/depois de ocultar; goldens nav regenerados e olhados. Sem publicar; prova final PC/TV do Leandro.
- Leva fechada pelo Leandro 24/12/2026: publicar **0.2.4-instavel** (0.2.4+2040), changelog docs/changelog-0.2.4.md sem figurinhas.
- Outdoor 16:9 (24/12/2026, antes da 0.2.4): backdrop é fundo Positioned sem empurrar conteúdo, altura derivada da largura no formato ~16:9 da arte (teto 96% da janela), arte digna visível sem faixa estreita. Testes detail_backdrop_fade/detail_redesign_0116 atualizados.
- Faixa AniList no outdoor (24/12/2026, pós-push 0.2.4): banner ~1900x400 adapta fitWidth alinhado ao topo sem espremer/cortar, fundo da página colado abaixo como um fundo só; arte 16:9 cobre. Teste detail_backdrop_fade.
- Sem camada sobre o banner (24/12/2026, print Leandro 0.2.4 tema claro): o degradê da cor da página pintado por cima do outdoor cortava a arte no meio do título. Removido por completo — banner 16:9 visível inteiro (fanart 960px no PC), fundo da página atrás colando abaixo como um fundo só, nenhuma DecoratedBox/gradiente sobre a imagem. Teste detail_backdrop_fade atualizado (findsNothing no fade, altura 16:9). Sem publicar release; AppImage local de teste gerado pro Leandro conferir.
- Halo de contraste + degradê inferior (24/12/2026, print Leandro PC tema claro, banner encaixou): textos do Detalhe PC sobre a arte ganham brilho claro atrás do texto escuro (tema claro) / sombra escura atrás do texto claro (tema escuro) via DefaultTextStyle.merge no conteúdo PC; degradê transparente->fundo só nos últimos ~16% do banner, sem cortar o meio. Teste detail_backdrop_fade (fade só embaixo, halo claro/escuro). Leva fechada como revisão **0.2.4b-instavel** (0.2.4+2042), changelog docs/changelog-0.2.4b.md sem figurinhas.
- Regra da revisão com letra (Leandro, 24/12/2026): correção pequena da mesma versão ganha letra — a, b, até c (no máximo 3 correções com letra); depois sobe o patch. Letra vive em appVersion/título/tag, pubspec fica na base numérica e o versionCode sobe a revisão (a=1, b=2, c=3). ReleaseVersion parseia/ordena a letra pro verificador de atualização enxergar a revisão.
- Superfícies de leitura Detalhe PC (24/12/2026, prints Leandro tema claro pós-0.2.4b, sem publicar): texto de Sinopse, Gêneros e tags, Informações, Títulos alternativos e Onde assistir e mais sobre o outdoor perdia contraste onde a arte escurecia/plaquinha disputava. Cada seção de texto da coluna central vira painel FrostedSurface strong (blur + fundo 0,85, fallback 0,96 no orçamento de blur, borda sutil do tema) via `_detailReadingPanel`; backdrop continua inteiro atrás/ao redor, layout 3 colunas, episódios e carrosséis de cards intactos. Chips de gênero/tag sólidos no PC (surfaceContainer 0,94 + borda outlineVariant). "Próximo: T:E" da esquerda vira pill de vidro forte com texto onSurface semibold. Teste novo em detail_backdrop_fade (painéis por seção, chip ≥0,92, pill); goldens detalhe/detalhe-redesenho 1280/1920 regenerados e olhados. AppImage local de teste pro Leandro; prova final PC tema claro/escuro com capa real.
- Outdoor com prazo + botões na esquerda (24/12/2026, prints Leandro PC tema claro pós-0.2.4b; opinião profissional aceita: sem cartão único do Elenco pra baixo): backdrop PC acompanha a rolagem central pra cima e dissolve por completo em ~680px de conteúdo, antes do Elenco — abaixo fundo limpo do tema, carrosséis soltos, painel só em texto corrido; título de seção solto ganha pill de fundo (dentro de painel não); ações do PC 3 colunas saem da central pra coluna esquerda fixa sob o pôster — Continuar largura toda em destaque, Fontes/Trailer/status em fileira de ícones com legenda no tooltip (status abre o popup de rastreio); título/meta respiram sobre o outdoor e o painel da sinopse nasce alinhado ao fundo do pôster. Testes detail_backdrop_fade (dissolução/pill/rolagem/botões esquerda/alinhamento sinopse), detail_redesign_0116 e visual_detail atualizados; goldens detalhe/detalhe-redesenho 1280/1920 regenerados e olhados. Leva fechada como revisão **0.2.4c-instavel** (0.2.4+2043), changelog docs/changelog-0.2.4c.md sem figurinhas.
- Ilhas próprias perfil/Configurações (24/12/2026, print Leandro PC 0.2.4c, sem publicar): no estilo ilha, perfil e Configurações ganham ilha própria separada da central nas 4 posições — horizontal perfil à esquerda e Configurações à direita da pílula central (antes bolinhas soltas sem fundo sobre a arte), lateral perfil no canto de cima, destinos no centro e Configurações no canto de baixo (antes tudo dentro da ilha única). Ilhas pequenas em vidro fingido forte (mesma cor da central, sem shader): três blurs reais estourariam o orçamento de 2 por tela e uma cairia pro fallback opaco. Barra fixada segue uma barra só reservando espaço. Testes nav_settings_023 (3 ilhas sem sobreposição e cantos opostos nas 4 posições); goldens nav-cabecalho/nav-coluna 1280/1920 regenerados e olhados, prints temporários inferior/direita 1280 conferidos. Prova final: PC/TV do Leandro.
- Título/meta Detalhe PC contraste localizado (24/12/2026, acumulando sem publicar): halo forte só em título+meta (núcleo denso colado na letra + halo largo, claro no tema claro/escuro no escuro) e scrim elíptico da cor da página atrás só do bloco título+meta, dissolvendo pras bordas (alfa 0,45→0) e transbordando sem empurrar layout — título não desce, banner continua inteiro ao redor, nenhum véu no outdoor todo. Meta sobe de onSurfaceVariant pra onSurface 0,88 semibold. Vale 3 colunas e PC com episódios. De quebra, ilha no topo não cobre mais voltar/compartilhar do Detalhe (entram pra dentro dos cantos) nem o cabeçalho de episódios (desce 72). Testes detail_backdrop_fade (halo forte claro/escuro, scrim localizado alfa zero na borda, título na mesma altura); goldens detalhe 1280/1920 regenerados e olhados. Prova final: PC do Leandro com capa real ruidosa atrás do título.
- Ilha topo x botões do Detalhe (25/12/2026, print Leandro 0.2.4c, acumulando sem publicar): ilhas de canto (perfil/Configurações) ficavam sobre voltar/compartilhar/bandeira e ainda expandiam com nome no foco/seleção invadindo os cantos. Correção: ilha de canto é só ícone com nome na legenda (`iconOnly`, nunca expande — igual barra lateral), voltar/compartilhar/bandeira entram pra dentro com respiro real de 88px dos cantos (ilha de canto tem 76px com margem) e cabeçalho de episódios desce 72 sob a ilha de Configurações; inferior/lateral sem conflito (lateral nem persiste no Detalhe, só horizontal). Teste novo em nav_settings_023 nas 4 posições conferindo retângulos ilha x botões da página sem sobreposição e largura fixa dos cantos no topo; analyze limpo, nav_settings_023 33/33 e detail_backdrop_fade/visual_nav verdes. Prova final: PC do Leandro.
- Ilha flutuante no celular (25/12/2026, print Leandro celular 0.2.4c, acumulando sem publicar): barra inferior do celular vira ilha flutuante sobre o conteúdo quando o estilo é ilha (pílula de vidro forte centrada, sem espaço reservado atrás, conteúdo passa por baixo), só ícones — texto embaixo de um só desalinhava por falta de espaço; nome vive na legenda acima do botão (toque longo/hover/foco) e na semântica. Barra fixada segue no fluxo, também só ícones (alwaysHide). Auto-ocultar vale no celular: ilha some após o tempo configurado (3–5s) ou ao rolar pra baixo, e volta com toque no conteúdo, rolagem pra cima ou toque/hover na borda inferior (faixa com semântica "Mostrar navegação"); oculta sai da semântica e do toque. Testes visual_nav celular 400 (ilha sem NavigationBar, nenhum texto visível, nome em tooltip/semântica) e auto-ocultar (some, volta na borda e no toque); golden nav-celular-400 regenerado e olhado. Prova final: celular do Leandro.
- Outdoor Detalhe celular com prazo (25/12/2026, prints Leandro celular 0.2.4c tema escuro arte clara, acumulando sem publicar): outdoor do celular tinha 720–1120px fixo atrás de tudo e título/meta/sinopse claros sumiam sobre a arte clara. Agora termina logo abaixo do pôster (328px: topo 64 + pôster 160x240 + respiro), dissolve pro fundo do tema nos últimos 110px fechando antes do título — título, meta, botões e sinopse nascem sobre fundo limpo — e sobe junto com a rolagem da página (mesmo controller), saindo de cena; abaixo, fundo limpo do tema. PC/TV intactos. Teste novo em detail_backdrop_fade (celular 400: altura 328, fade fecha antes do título, fundo limpo abaixo, outdoor sobe ao rolar); golden detalhe-400 regenerado e olhado (placeholder sem arte real, título/sinopse legíveis). Prova final: celular do Leandro com capa real.
- Rótulo rastreamento sem status (25/12/2026, prints Leandro celular, acumulando sem publicar): mídia não salva mostrava "Na minha lista" truncado ("Na minha li..."), dando a entender que já estava na lista. Botão de status sem status agora diz "Adicionar" com ícone bookmark_add (celular/PC tooltip/TV pílula expansível; semântica "Adicionar à minha lista"), curto o bastante pra não truncar; com status segue o nome do status. Seta do split colada na pílula (vão de 2px removido, padding apertado) em celular/PC — na TV já era interna à pílula. No celular a fileira secundária dá metade da largura ao rastreio (flex 4 contra 2 de Fontes/Trailer) pra "Adicionar"/"Quero assistir" caberem inteiros mesmo com Trailer. Testes detail_redesign_0116/layout_detalhe_filtros_2312/visual_detail/tracking_popup_023 atualizados e verdes; goldens detalhe 400/1280/1920 regenerados e olhados (400: Adicionar inteiro, seta colada). Prova final: celular/PC/TV do Leandro.
- Configurações celular compacta (25/12/2026, print Leandro celular, acumulando sem publicar): card grande "Configurações avançadas" saiu da grade e virou chip "Avançado" na linha da busca (estado pelo preenchimento, explicação no tooltip, perfil infantil nem vê; largo/TV chip ao lado do campo). No celular a busca nasce só ícone e expande ao tocar já focada; fechar (X) recolhe, limpa a busca e tira o foco — toque repetido em Configurações também recolhe. Espaço da faixa do card liberado pros grupos. Teste novo em advanced_settings_test (400: sem card/campo, chip na linha do ícone, chip liga, lupa expande focada, fechar limpa foco); goldens configuracoes-400/1920 regenerados e olhados. Prova final: celular do Leandro.
- Configurações celular busca visível (25/12/2026, decisão UX sênior Material, acumulando sem publicar; substitui a busca-ícone do item anterior): busca é a ação principal da tela e nunca fica escondida atrás de ícone — no celular o campo nasce visível em largura total e, abaixo, linha compacta com chip "Avançado" + filtro "Só modificadas"; limpar esvazia sem recolher. Largo/TV seguem numa linha só. Teste advanced_settings_test atualizado (400: sem ícone de busca escondido, campo >340px, chip e filtro na mesma linha abaixo do campo, chip liga, limpar mantém campo); golden configuracoes-400 regenerado e olhado. Prova final: celular do Leandro.
- Alinhamento vertical dos campos (25/12/2026, print Leandro celular página do ator, acumulando sem publicar): texto da busca nascia acima do ícone porque cada campo herdava padding/caixa de ícone do padrão. Normalização central: TvTextField de linha única centra na vertical (textAlignVertical), padding simétrico 16x14 e caixa de ícone 48x48 (prefixo/sufixo) quando quem chama não define; tema (inputDecorationTheme) repete o mesmo pros campos crus de canais/player/transferência. Auditoria: todos os campos de busca/input passam por um dos dois caminhos. Teste novo search_alignment_test (centro do texto x centro do ícone <3px em campo do app e campo cru, 400) e golden busca-alinhamento-400 gerado e olhado; analyze limpo. Goldens glass_0116 (cena com busca) precisam regenerar na próxima rodada — altura do campo mudou com o padding novo. Prova final: celular do Leandro.
- Navegação TV duplicada + carregamento (25/12/2026, fotos Leandro na TCL, acumulando sem publicar): botão expansível da barra (Minha Lista/Descobrir) pintava duas pílulas desalinhadas — pintor próprio acompanhando a animação de largura e overlay global medido antes de expandir. Correção: overlay global não pinta sobre quem já tem pintor próprio expansível (_HeaderNavButton, _SideNavButton, _TvExpandingPill nos ancestrais; _TvPillSurface descendente), uma pintura só em qualquer tela com esse padrão, inclusive ações do Detalhe. Carregamento: retângulos de esqueleto (pôster vertical + banner horizontal) não diziam "carregando" de longe — PoteStateView.loading vira spinner Material 40 com respiro leve de escala (0,92↔1,0, 900ms), sem controlador extra com animações desligadas; vale pra todas as telas que usam o componente. Teste novo nav_focus_loading_025 (foco Minha Lista = 1 pintor, spinner sem AspectRatio), nav_bar_021 atualizado (ilha de canto Configurações só ícone), goldens design-system-onda3 regenerados e olhados; analyze limpo. Prova final: TCL do Leandro.
- Outdoor Detalhe TV com prazo (25/12/2026, foto Leandro TCL arte clara, acumulando sem publicar): outdoor da TV tinha 720–1120px fixo atrás de tudo e título/meta/sinopse claros sumiam sobre a arte clara, sem sair de cena ao descer. Mesma solução do celular/PC adaptada ao hero TV: arte forte atrás de pôster/título/meta, dissolução longa começando logo abaixo de título/meta, atravessando sinopse/ações e fechando na base do hero (topo 56 + pôster + respiro), antes dos episódios — abaixo fundo limpo do tema. Outdoor sobe junto com a rolagem da página (mesmo controller) e sai de cena. Título/meta ganham halo forte + scrim localizado (tratamento do PC, meta onSurface 0,88 semibold) e a sinopse idem sobre a dissolução. Teste novo em detail_backdrop_fade (TV 1920x540: backdrop fecha na base do hero, fade longo, fundo limpo abaixo, halo/scrim, outdoor sobe ao rolar); goldens detalhe-tv 1280/1920/abaixo regenerados e olhados (placeholder sem arte real); expectativa velha de semântica "Minha lista:" em detail_tv_focus_020 atualizada pro rótulo "Adicionar". Prova final: TCL do Leandro com capa clara real.
- Sync bidirecional aditivo Simkl/AniList (25/12/2026, relato Leandro TV desatualizada): reabrir o app sempre confere activities uma vez (portão 15 min só dentro da sessão); watchState mescla união local+remoto dos episódios e status do maior progresso, remoto menor/vazio nunca diminui nem remove local, erro segura o local; Detalhe AniList soma progresso ao local sem substituir; escrita AniList envia maior progresso/status salvo redução explícita (remover/desmarcar/baixar contagem propagam); fila persistida AniList/Trakt com retry na abertura, segurada no modo privado. Testes simkl_sync_aditivo + tracking_queue. Leva fechada: publicar **0.2.5-instavel** (0.2.5+2050), changelog docs/changelog-0.2.5.md sem figurinhas.
- Popup rastreamento rascunho (25/12/2026, CI 140 falhou nos testes funcionais antigos, entra na republicação da 0.2.5): status/contagem/nota mexem só local dentro do popup e aplicam uma vez ao fechar (X/voltar/fora), numa única sincronização com os destinos; redução de contagem/remover segue explícita. Teste tracking_popup_023 atualizado.
- Mancha única Detalhe (25/12/2026, foto Leandro TCL 0.2.5, acumulando sem publicar): duas manchas concentradas (título/meta e sinopse) + sombra densa na letra agrupavam nas junções de palavras/números. Agora uma mancha só, larga e suave (elipse da cor da página, alfa 0,38→0, transborda 72x36 sem empurrar layout), atrás de título, meta e sinopse juntos na TV, no PC (3 colunas inclui o painel da sinopse; hero inclui a sinopse) e no celular; sombra do texto reduzida (2 camadas, alfa ≤0,45) e outdoor preservado ao redor, sem véu no banner todo. Testes detail_backdrop_fade atualizados (mancha única contendo a sinopse nos três formatos, sombra contida). Prova final: TCL/PC/celular do Leandro com capa clara real.
- Regressão player TV + mancha única (25/12/2026, relato/log Leandro TCL 0.2.5: abrir episódio travando, 0.2.4 fechava, 0.2.0 tocava; AAC mp4a.40.2 DECODER_INIT_FAILED repetido, contêiner não suportado repetido, RAM 99–152/917 MB crítica): causa composta — peso residente antes do player cresceu desde a 0.2.0 (cache rolagem Home/grades 500–800, banner/thumbs maiores), seletor AAC/MP3 filtrava o hardware fora (software-ONLY, sem reserva: software falhando ao iniciar com RAM crítica repetia o erro fonte após fonte), assinatura de contêiner por extensão repetia o mesmo contêiner de outra fonte, sync de biblioteca podia nascer durante o vídeo e teto de buffer 24 MiB disputava com ~100 MB livres. Correção: AAC/MP3 software PRIMEIRO com hardware atrás na lista (fallback de decoder tenta em seguida), assinatura de contêiner conhecido vale pra qualquer extensão, caches de rolagem do desempenho 500→300 (grades/lista) e 500→240 (carrossel horizontal; Home vertical 800 fica pro foco descer), banner desempenho 720→512, thumb episódio 420→320 no desempenho, fila de tentativas enxuta (12) na TV fraca, respiro de 150 ms após arrumar a casa antes do decoder alocar, teto de buffer TV fraca/apertada 24→16 MiB (plano + nativo) e sync Simkl não nasce durante a reprodução (SimklApi.playbackActive ligado na suspensão da casa). Junto entra a mancha única do Detalhe já acumulada. Teste player_regressao_025b. Leva fechada: publicar **0.2.5b-instavel** (0.2.5+2052), changelog docs/changelog-0.2.5b.md sem figurinhas. Prova final: TCL do Leandro abrir o mesmo episódio.
- Capacidade real do aparelho + itens da análise Gemini (25/12/2026, pedido Leandro): leitura única na abertura dos decodificadores/HDR (MediaCodecList + Display.HdrCapabilities, sem instanciar decoder) via canal poteplay/device; opção de qualidade acima do decoder nasce desativada nas Configurações (legenda explica), fila automática corta fonte com HEVC/AV1/VP9/HDR/Dolby Vision declarados sem suporte e teto de qualidade segue o aparelho (manual intacta; AC3/EAC3/DTS/TrueHD não cortam, FFmpeg é a reserva); capacidade entra no diagnóstico. Da análise: decoder fallback já ligado (agora com hardware na lista), tunneling desligado (padrão, nunca ligado), retry de carga 1 na TV fraca (DefaultLoadErrorHandlingPolicy), probe de contêiner por rede recusado (link assinado/contagem — probe é o declarado no texto + capacidade), fallback seletivo de áudio AAC/MP3 software-primeiro com reserva, teto de cache 16 MiB, log do motor deduplicado em sequência. Entra na 0.2.5b.
- Casa cheia desmonta catálogo/Detalhe (25/12/2026, teste Leandro TCL 0.2.5b: vídeo abria pausado travando a TV inteira): causa — casa de 1 GB só parava ticker e soltava caches; IndexedStack (abas ativadas) e rota do Detalhe seguiam montados sob o player segurando render layers/imagens vivas/listas. Correção 0.2.5c: `playerHouseFullActive` (TV fraca) desmonta corpo do Shell e Detalhe durante o vídeo, estado mínimo de retorno fica (aba + dados do título no State), voltar remonta do cache em disco; coordenador espera o frame da desmontagem, solta imagens de novo e foto "liberado" no diagnóstico prova RAM antes do decoder. Analyze limpo, memory_house/ram_brain/player_regressao_025b verdes. Prova final: TCL do Leandro, mesmo episódio.
- Mancha ponta a ponta + outdoor TV nítido (25/12/2026, foto Leandro TCL, acumulando sem publicar): mancha única do Detalhe com raio radial 1,6 e alfa sustentado até 70% — chega forte de ponta a ponta da sinopse em vez de morrer no meio. Auditoria do borrão: não era pôster (fanart tem prioridade, pôster só sem fanart), era a variante thumb de 320px com decode 256 esticada em 1920. TV agora busca a fanart cheia (960/TMDB w780) com decode 640 (~0,9 MB, liberado no player) e filtro medium; celular segue thumb/256. Analyze limpo, detail_backdrop_fade 7/7.
- Diálogo continuar toma a navegação TV (25/12/2026, foto Leandro TCL: Continuar sem destaque, controle não chegava): causa — só `autofocus` não rouba foco já preso num botão do HUD atrás do diálogo, e IgnorePointer bloqueia toque mas não travessia de foco. Correção: nós próprios Continuar/Começar com pedido explícito de foco no Continuar após o frame que monta o diálogo, HUD em ExcludeFocus enquanto a pergunta está aberta, setas alternam os dois botões sem escapar pro HUD, borda branca 3px no focado, voltar com pergunta aberta sai do player (PopScope libera). Analyze limpo, player_tv_hud_020 19/19. Acumulando sem publicar; prova final TCL do Leandro.
- Degradê/mancha Detalhe TV + fechar 0.2.6 (25/12/2026, fotos Leandro TCL): faixa AniList em fitWidth terminava antes do fim do degradê e a borda inferior da arte cortava seca; TV agora cover sempre (fanart/faixa), degradê com parada intermediária fechando no fundo do tema. Mancha radial morria antes das pontas da sinopse longa (raio relativo ao lado curto) — virou retângulo borrado uniforme cobrindo título/meta/sinopse inteiros. Junto: diálogo continuar toma navegação e outdoor TV nítido já acumulados. Leva fechada: publicar **0.2.6-instavel** (0.2.6+2060), changelog docs/changelog-0.2.6.md sem figurinhas. Prova final TCL do Leandro.
- Reinício TCL anime 0.2.5c (25/12/2026, prioridade máxima, sem pedir repetir): auditoria — automática podia escolher 1080p com folga momentânea, sem teto bitrate/fps e sem preferência de codec; anime HEVC/10-bit pesado é caminho de reinício em 917 MB. Contenção segura na 0.2.6: TV fraca automática teto 720p sempre (1080 só manual), AVC antes HEVC/AV1/VP9/10-bit na fila, TrackSelector weakTv 8 Mbps/30fps, buffer teto 12 MiB. Não declarar provado sem uso real posterior; não pedir repetir teste que reiniciou.
- RAM tela atual TV fraca (25/12/2026): Shell monta só aba atual (IndexedStack só aparelho forte), Detalhe aberto desmonta catálogo atrás (detailHouseActive) e limpa imagens da anterior, player solta fontes retidas/base/EPG, meta mensurável 220MB livres antes do decoder com espera curta e diagnóstico liberado (meta 220MB). Estado mínimo: aba + dados do título; listas remontam do disco. Entra na 0.2.6.
- Dock flutuante x topo das telas (25/12/2026, foto Leandro TCL Configurações: busca/ícones nasciam sob a ilha central): ilha não tinha sido pensada junto dos cabeçalhos fixos. Correção sem espaço dedicado: NavShell publica o respiro da ilha como inset dinâmico no MediaQuery da borda onde ela flutua (topo/inferior 64, lateral 76) — AppBar (Configurações/Calendário/Canais), SafeArea e cabeçalhos próprios (busca Descobrir, ContentPageHeader de Minha Lista/modelo de página, convites de login) reposicionam sozinhos pra fora da dock em qualquer posição; conteúdo rolável continua tela cheia passando por baixo dela ao rolar. Barra fixada segue reservando espaço no fluxo. Teste novo em nav_settings_023 (busca em AppBar nasce abaixo da ilha sem sobrepor, corpo tela cheia); suíte 34/34, analyze limpo. Acumulando sem publicar; prova final TCL do Leandro em Configurações/Descobrir/Minha Lista.
- Escala da interface verdadeira + dock minimalista (25/12/2026, Leandro: escala nunca funcionou, dock flutuante consome faixa demais do topo): uiScale deixou de ser só texto (PoteTextScaler agora é fonte x sistema) e virou densidade — PoteUiScaleViewport na raiz muda a janela lógica inversa (80% em 1920 enxerga 2400 e cabe mais com tudo menor; 150% enxerga 1280 e tudo cresce: dock, botões, cards, campos, texto, breakpoints), padding/insets divididos e devicePixelRatio multiplicado pra imagem não borrar nem desperdiçar RAM; slider 80–150% em passos de 5 com explicação. Dock menor na base em qualquer estilo/posição (token PoteDock): ilha/fixada horizontal 44 de altura e inset 52 (era 52/64), lateral 48 de largura e inset 56 (era 60/76), fixada lateral 56, celular ilha botão 40 e fixada 56 (era 64); quem quer maior sobe a escala. De quebra, texto explicativo com dois-pontos não vira mais selo de slider estourando em Configurações. Teste novo ui_scale_density (80/150/dock), goldens nav regenerados e olhados 400/1280/1920, bateria focada 63/63, analyze limpo. Acumulando sem publicar; prova final TCL/celular do Leandro.
- Auditoria codecs/contêineres/dependências internas (25/12/2026, princípio Flatpak do Leandro; detalhe em docs/auditoria-codecs-dependencias.md): dentro do pacote com prioridade interna — Media3 HLS/DASH + SmoothStreaming/RTSP que faltavam (módulos Java pequenos), extractors MP4/MKV/WebM/TS/PS/FLV/Ogg/MP3/ADTS/WAV/AC3/AC4/AMR/FLAC, fonte local file/content pelo DefaultDataSource, FFmpeg de áudio Jellyfin primeiro na TV fraca (AAC/AC3/EAC3/DTS/TrueHD/ALAC/FLAC/MLP/MP3/PCM), libmpv+FFmpeg completos fora da TV fraca, ML Kit do scanner embutido. FLV/MPG/MPEG/F4V/3GP liberados da fila automática (têm extractor). Continua do aparelho: vídeo por hardware (sem decoder de vídeo por software pra TV fraca), HDR/Dolby Vision/tela, áudio Opus/Vorbis/MP2/AMR/AC-4/IAMF/WMA no Media3, contêiner AVI/WMV/RM/VOB/ISO/DivX na TV fraca, DRM, saída de áudio/vídeo, câmera e receptor Cast. Kotlin novo sem compilar local (sem SDK Android): CI é a prova. Acumulando sem publicar.
- FFmpeg armeabi + RAM pré-play (25/12/2026, log 0.2.6 TCL: FFmpeg do pacote indisponível, RAM ~80 MB, decoder não engajou; análise Gemini avaliada): dependência Jellyfin já existia desde a 0.2.0, mas nada provava a .so dentro de cada APK split nem forçava a classe no dex. Agora `useLegacyPackaging=true` (extrai .so na instalação, sem depender de mmap/alinhamento do APK na TV antiga), referência direta a `FfmpegLibrary` com diagnóstico separando classe presente de libffmpegJNI que não carregou (erro nomeado), e passo no CI que falha se qualquer APK não tiver `lib/<abi>/libffmpegJNI.so` da sua ABI. Cérebro de RAM recalcula o plano com a leitura pós-limpeza da casa (antes o plano nascia da leitura cheia; com ~80 MB o plano crítico 720p/buffer mínimo é o vigente). Buffer 0 no diagnóstico é foto do allocator antes de a fonte entregar bytes — sozinho não prova fonte morta; sustentado com decoder sem engajar aponta rede/contêiner. Fallback MediaCodec segue reserva (software AAC primeiro + hardware atrás), nunca caminho principal na TV fraca. Sem SDK local: CI prova empacotamento, TCL prova carga. Acumulando sem publicar; não repetir a fonte manual 1080p que reiniciou.
- Capacidades Android TV antiga (25/12/2026, pedido Leandro; detalhe em docs/capacidades-android-tv-antiga.md): piso CDD/plataforma não basta — decisão por contêiner+codec+perfil/nível+resolução/fps/bitrate/cor/HDR+áudio+instâncias+RAM+apresentação, com leitura real do aparelho mandando. TCL provou AVC/HEVC até 2048p declarados, VP9 1280p, HDR10/HLG e AAC software que já falhou sob RAM crítica; teto declarado absurdo (32768p) não é capacidade real. Leitura atual guarda só maior altura por MIME/áudio/HDR/tela; próxima leitura recomendada registra decoder nome/hw-sw/perfil/nível/fps/bitrate/instâncias/cor/HDR/áudio/display/API/ABI/RAM sem instanciar decoder. Escada: interno do pacote → vídeo hardware SurfaceView → áudio aparelho só reserva → degradar fonte → libmpv fora da TV fraca → erro nomeando o que falta. Pesquisa/documentação, sem publicar.
- Diagnóstico de capacidades completo (25/12/2026, pedido Leandro; acumulando sem publicar): `mediaCapabilities()` agora registra por decoder/MIME nome, hw/sw/vendor, perfil/nível, resolução declarada (irreal marcada), fps genérico e em 720p/1080p, bitrate, instâncias, cor, adaptive/tunneling/secure e limites de áudio (canais/taxas/bitrate), além de modos/refresh e luminância HDR da tela, API, ABIs e RAM total/livre/low-RAM. Sem instanciar decoder. Diagnóstico copiável mostra resumo + lista completa pra decidir o que falta trazer dentro do app; decisão rápida segue nos mapas resumidos. Kotlin sem prova local (sem SDK Android na VM): CI da próxima publicação e TCL provam.
- HEVC fim da fila + fechar 0.2.7 (25/12/2026): fila automática da TV fraca excluía HEVC/10-bit de alto risco mesmo com decoder no aparelho (teste contraditório: um esperava no fim, outro fora). Correção: alto risco só por resolução+codec pesado/10-bit vai pro fim das tentativas (capSourcesForWeakTv + orderSourceAttempts heavyCodecLast na TV), não pra fora; fora só sem decoder, HDR, 50/60fps, bitrate alto ou acima do teto. Junto fecha a leva acumulada pós-0.2.6: dock x topo, escala verdadeira + dock minimalista, auditoria de codecs internos, FFmpeg armeabi provado por APK, teto de resolução com desbloqueio avançado, cérebro de RAM pós-limpeza e diagnóstico de capacidades completo. Publicar **0.2.7-instavel** (0.2.7+2070), changelog docs/changelog-0.2.7.md sem figurinhas. Prova final TCL: fonte 720p comum, linha FFmpeg e RAM liberada no diagnóstico; não repetir a fonte manual 1080p que reiniciou.
- Pareamento celular→PC timeout (25/12/2026, print Leandro; acumulando sem publicar): QR anunciava um único IP escolhido pela primeira interface privada, no PC podendo ser virtual/VPN/container inalcançável, e o celular mostrava SocketException crua. Correção: candidatos LAN ranqueados (físico Wi-Fi/cabo antes de virtual/VPN), QR leva até 5 endereços privados, cliente tenta todos no claim e fixa o que respondeu, servidor segue escutando em qualquer IPv4 e a tela mostra endereços/porta + aviso de firewall/rede privada. Timeout/recusa vira diagnóstico amigável (mesmo Wi-Fi, tela aberta, firewall do PC, VPN) sem exceção crua. Analyze limpo; secure_transfer + tv_add_extension 13/13. Prova final: Leandro parear celular→PC na mesma rede; se falhar, a mensagem nova diz endereços tentados.
- Menu de contexto colar nos campos (25/12/2026, print Leandro PC token AniList; acumulando sem publicar): clique direito do mouse no campo oculto não oferecia Colar (Ctrl+V funcionava) — menu padrão do Flutter só oferece Colar depois de consultar a área de transferência, e campo sem foco nascia sem. Menu único `poteTextContextMenu` (lib/text_context_menu.dart): campo editável sempre oferece Colar; campo oculto (token/senha/PIN) só Colar, nunca copiar/recortar segredo; campo comum mantém itens padrão com Colar garantido. TvTextField usa por padrão (AniList/Trakt/TMDB/debrid/PIN e buscas) e campos crus de canais/player/transferência ligam direto; builders duplicados TMDB/debrid removidos. Teste novo text_context_menu (clique direito sem foco prévio cola em campo oculto e comum), leva_0059 verde, analyze limpo. Prova final: PC do Leandro, clique direito no token da AniList.
- Degradê hero Home (25/12/2026, print Leandro PC; acumulando sem publicar): faixa escura cobria metade inferior do outdoor (alfa 0,72 já aos 62% da altura, 0,95 embaixo, mais 0,35 no topo). Curva por zonas igual ao Detalhe: transparente até 45%, ~30% no título (62%), 55% nos botões (82%), 88% na base; outdoor visível em cima, texto legível com sombra. Analyze limpo; visual_home_banner 3/3 com goldens 400/1280/1920 regenerados e olhados (pior caso imagem branca, título legível, sem faixa). Prova final: PC do Leandro com arte real.
- Sinopse Detalhe PC sem caixa (25/12/2026, print Leandro PC; acumulando sem publicar): degradê + mancha única já deixavam título/meta perfeitamente legíveis, então a caixa da sinopse saiu e ela subiu pro bloco título/meta (antes descia até a base do pôster e desalinhava). Sinopse direta sobre o degradê com halo forte (claro no tema claro, escuro no escuro), alinhada à esquerda com título/meta; botões seguem na coluna fixa do pôster. Seções profundas mantêm painel de leitura. Analyze limpo; detail_backdrop_fade 7/7 e visual_detail 3/3 com goldens regenerados e olhados. Prova final: PC do Leandro com arte real nos temas claro/escuro.
- Sem sombra na letra do Detalhe (25/12/2026, print Leandro PC tema claro; acumulando sem publicar): a iluminação clara atrás do texto escuro (sombra escura no tema escuro) criava manchinhas concentradas nas palavras, perceptíveis sobretudo no claro. Halo removido de título/meta/sinopse em PC/TV/celular; contraste só do degradê do outdoor + mancha uniforme atrás do bloco, reforçada de 0,44 pra 0,52 pra compensar. Testes detail_backdrop_fade atualizados (sem shadows nos dois temas). Prova final: PC/TV do Leandro com arte real nos temas claro/escuro.
- Torrent/P2P ligado de fábrica sob demanda (25/12/2026, pedido Leandro; acumulando sem publicar): suporte padrão local fora da TV e debrid em TV (sem chave a fonte aparece e o clique pede completar, em vez de esconder); nenhum motor residente — só nasce na escolha manual e a sessão local é encerrada ao fechar/trocar fonte; automático/fallback/próximo episódio continuam nunca escolhendo P2P; contenção: motor local bloqueado em TV, perfil infantil sem P2P, primeira escolha local confirma aviso de privacidade (IP/upload/UPnP) e consentimento não exporta; desligar explícito salvo continua desligado. Correção profissional registrada: ligado não pesa parado, mas local expõe IP/envia upload enquanto toca e debrid/servidor dependem de chave/endereço do usuário. Testes torrent_subtitles atualizados (padrão local/TV/infantil/desligado explícito). Prova final: PC/celular fonte P2P manual e TCL fonte P2P pedindo chave sem motor local.
- Popup torrent aparelho fraco (25/12/2026; acumulando sem publicar): escolher fonte P2P na mão em aparelho fraco/TV fraca/RAM apertada relê a RAM e abre popup central com RAM livre/total, onde o trabalho acontece (local consome RAM/armazenamento/upload e morre ao fechar; debrid/servidor trabalho fora e aparelho só toca HTTP), motivos de risco/privacidade juntos sem diálogo duplicado, Cancelar com foco inicial e Continuar alcançável por seta do controle; voltar cancela sem iniciar nada. Teste popup em torrent_subtitles (122/917 MB, foco Cancelar, seta+Enter Continuar). Prova final: TCL escolhendo fonte P2P.
- Limites torrent Ilimitado seguro (25/12/2026, lembrança Leandro Arvio; acumulando sem publicar): auditoria achou buffer inicial 16–128 MB, tamanho máximo 2–50 GB e espera 1–20 min já existentes, sem Ilimitado. Tamanho máximo ganha chip Ilimitado (0 salvo/importado): aparelho forte vale sem teto (local segue checagem de disco livre com reserva; debrid/servidor seguem limite do serviço), aparelho fraco sem opções avançadas segura teto efetivo em 20 GB e avançado ligado libera na mão, preferência salva intacta. Buffer sem Ilimitado de propósito (zona crítica gigante só atrasa começo e pressiona RAM/disco): ganha 256 MB e aparelho fraco sem avançado segura efetivo em 32 MB. Espera ganha 30 min, sem Ilimitado pra não pendurar. Analyze limpo; torrent_subtitles 19/19 com teste forte/fraco/avançado. Prova final: Leandro PC/TCL pasta Torrent/P2P.

- Torrent/P2P sem modo desligado (25/12/2026, pedido Leandro; acumulando sem publicar): modos são só Debrid/Servidor na rede/Neste aparelho; padrão neste aparelho fora da TV, debrid em TV, perfil infantil sem P2P e motor local bloqueado em TV. Valor antigo `off` salvo/importado migra pro padrão do aparelho. Justificativa: suporte parado não roda motor nem pesa; desligado só escondia fonte de quem queria usar. Mensagens de indisponibilidade nomeiam perfil/aparelho, não um desligado que não existe mais.
- Torrent/P2P modo desligado restaurado (25/12/2026, correção Leandro; acumulando sem publicar): ele prefere painel com configuração a mais que faltando. Modos Desligado/Debrid/Servidor na rede/Neste aparelho; padrão neste aparelho fora da TV, debrid em TV; 'off' salvo é respeitado, desligado esconde fonte P2P e nenhum motor roda; perfil infantil sem P2P e motor local bloqueado em TV seguem.
- Menu Colar endereço de extensão (25/12/2026, relato Leandro PC; acumulando sem publicar): campo já é TvTextField e recebe poteTextContextMenu por padrão como os demais; guarda nova monta ExtensionsManager real, clique direito sem foco oferece Paste e cola manifest. Auditoria de campos crus restantes: TextField crus em canais/player/transferência já ligam poteTextContextMenu (oculto onde segredo), nenhum TextFormField/SearchBar/Cupertino; teste de fonte varre lib e falha se campo cru futuro nascer sem contextMenuBuilder. Analyze limpo; text_context_menu 4/4. Prova final: PC do Leandro na próxima build acumulada.
- Mescla de canais e categorias (25/12/2026, ideia Leandro; acumulando sem publicar): mesmo canal em variantes de qualidade/codec/fonte ("Pluto TV Esporte", "Full HD", "4K", "H265", outra extensão) vira UM canal na lista, nome limpo, variantes na fila de tentativa — se a primeira fonte cair, o player desce pra próxima do mesmo canal sozinho (inclusive trocando de canal dentro da página de assistir no celular). Resolução acima do teto do aparelho fica fora da fila e canal só com variante acima do teto some da lista enquanto opções avançadas desligadas; avançado ligado libera na mão. Altura desconhecida nunca corta; codec sem decoder vai pro fim da fila. Favorito/recente/fonte/busca enxergam qualquer variante, identidade estável herdada do representante. Categorias equivalentes mesclam igual ("Esportes/ESPORTES/Sports", "[BR] Filmes/BR | Movies HD", "Séries/series"), canal conta uma vez e pertence à categoria de qualquer variante; linha agregadora Esportes cobre a pasta esportes sem duplicar. "Todas as fontes" removida da coluna de categorias e do chip do celular: a categoria Todos já é isso e limpa o filtro de fonte (contagem de Todos é o total mesclado). Testes channel_merge (mescla, teto, avançado, codec, fallback, favorito, categorias) + bateria de canais/validator verdes, analyze limpo. Prova final: TCL/celular do Leandro com listas reais repetindo canal e categoria.
- Fechar 0.2.7 com todo o acumulado (25/12/2026): CI 155/156/157 falharam nos três jobs porque o push isolado do main.dart referenciava arquivos novos ainda não empurrados (torrent_warning, text_context_menu e afins) — snapshot parcial quebra compilação em todo job. Publicar a 0.2.7 (nunca saiu) com o conjunto inteiro: escala/dock/FFmpeg/diagnóstico/HEVC fim da fila + pareamento, colar, hero, sinopse, torrent e mescla de canais, changelog expandido. Prova final nos aparelhos do Leandro.
- Canais Todos × fonte específica (25/12/2026, refinamento Leandro; acumulando sem publicar): em Todos/Recentes/Favoritos/Esportes as categorias são as mescladas pelo dicionário (sinônimos PT/EN e palavra conhecida no fim da pasta: "FonteX Destaques", "Pluto TV Documentários", Movies/Kids/Music viram Filmes/Infantil/Música; "Anime & Geek" continua categoria própria) e o canal unificado dança de fonte no fallback. Clicando numa fonte (A/B/C), canais, categorias, contagem de Esportes e fila de fallback são só daquela fonte (`channelForSource`): variante e pasta de outra fonte não vazam pra tela dela. Testes channel_merge novos (dicionário + fonte específica) e bateria de canais 51/51, analyze limpo. Prova final: TCL/celular do Leandro com 3 fontes reais.
- CI 1022 passou, detalhe alinhado 1920/1280 e barra TV 400 falharam (25/12/2026): goldens antigos no repo comparados direto com matchesGoldenFile em visual_detail/visual_nav/visual_home_banner — PNG velho + fonte da CI = pixel diferente. Convertidos pra expectPoteGolden com nomes novos 027 (CI sem PNG pula, local gera e compara; prints 1920 olhados, sinopse alinhada sem caixa). Republicar 0.2.7.
- Clique no episódio automático x fontes (25/12/2026, dúvida Leandro PC; acumulando sem publicar): a opção Assistir automático já existia e nasce ligada, mas só valia pro OK da TV — no PC o clique esquerdo caía sempre na folha de Fontes e o automático só vinha pelo menu do botão direito. Ação principal única `_primaryEpisodeAction` na coluna de episódios do PC, no card (celular/tablet) e na linha da TV: sem botões de fonte abre menu de marcar, no celular o menu ligável manda, senão Assistir automático ligado reproduz direto pela regra das configurações e desligado abre Fontes. Botão direito/segurar continua oferecendo Assistir e Fontes. Textos da opção atualizados (clique/toque/OK) e dica de acessibilidade acompanha a opção. Teste novo episode_primary_action (padrão/persistência + guarda de fonte dos três lugares). Sem Flutter local nesta VM: CI prova. Prova final: PC do Leandro, clique esquerdo reproduzindo direto e opção desligada abrindo Fontes.
- Assistir automático no botão Assistir/Continuar (25/12/2026, refinamento Leandro; acumulando sem publicar): a opção vale em qualquer aparelho e também pro botão principal do Detalhe, não só pro clique no episódio — ligado reproduz direto pela regra das configurações, desligado abre a folha de Fontes do episódio alvo (filme sem episódio) pra escolher na mão. Ação única `_primaryWatchAction` na coluna PC, na TV e na fileira celular/PC (Semantics incluído); botão Fontes continua abrindo Fontes sempre e o menu explícito Assistir este episódio continua direto. Textos da opção e do settings atualizados. Teste episode_primary_action estendido (guarda: nenhum botão Assistir chama `_play()` direto). Sem Flutter local nesta VM: CI prova. Prova final: PC/TV/celular do Leandro, opção desligada abrindo Fontes pelo botão Assistir e ligada reproduzindo direto.
- Outdoor Detalhe PC cortado pela faixa AniList (25/12/2026, prints Leandro PC série x JoJo; acumulando sem publicar): no carregamento a fanart 16:9 cobria a altura inteira, mas o enriquecimento AniList substituía o outdoor pelo banner ~1900x400 e o PC desenhava a faixa em fitWidth — ela terminava seca no meio, antes do degradê fechar. Correção dupla: banner AniList nunca rebaixa outdoor existente em `preferAniListMetadata` (só entra como reserva sem outdoor nenhum) e, quando a faixa é a única arte, PC/TV desenham cover na caixa inteira pro degradê fechar no fundo do tema (celular mantém fitWidth na caixa curta). Testes: detail_backdrop_fade (faixa cover + base do degradê na base da imagem) e anime_pairing (banner não substitui fanart, entra sem outdoor). Sem Flutter local nesta VM: CI prova. Prova final: PC do Leandro no JoJo, outdoor inteiro dissolvendo.
- CI 159 mesmos 3 (25/12/2026): detalhe alinhado 1920/1280 era asserção velha (sinopse alinhada ao fundo do pôster, diff 203 depois que ela subiu sem caixa) — teste atualizado pro desenho novo + golden renomeado 027. Barra TV 400: destino só ícone abaixo de 560 de largura e pumpAndSettle no teste. Republicar 0.2.7.
- Clique duplo no HUD + atalhos por contexto + setas PC (25/12/2026, print/relato Leandro PC Oppenheimer; acumulando sem publicar): o GestureDetector do vídeo envolvia a pilha inteira, então clicar várias vezes no tocar/pausar (caçando frame) disparava o duplo clique do mouse e alternava tela cheia em vez de só pausar/tocar. Gesto do vídeo (toque, duplo, scroll-volume) desceu pra camada do vídeo, primeiro filho da pilha: barra/painel/botões por cima acertam o toque antes e não entregam pra baixo; área livre do meio atravessa e segue pausando (clique), tela cheia (duplo mouse), ±10s/pausa (duplo toque) e volume (scroll). Regra de contexto do Leandro aplicada aos atalhos: painel/pergunta continuar/erro aberto bloqueia duplo clique e atalho atrás (só Esc em camadas e tecla de alternar painel), digitando no campo ir-pra-tempo letra é texto, espaço com botão/slider focado ativa o controle em vez de pausar atrás (K/mídia seguem pausando), Home/End com HUD visível são da timeline. Setas no PC/teclado buscam/volume independente do HUD aberto ou fechado; na TV nada muda — HUD visível seta navega no foco, escondido busca (playerTvArrowAction intacto). Testes: player_shortcuts (contexto completo + duplo com overlay) e player_tv_hud_020 (assinatura TV x PC). Sem Flutter local nesta VM: CI prova. Prova final: PC do Leandro clicando repetido no pausar sem tela cheia, setas avançando com HUD aberto; TCL setas navegando com HUD visível.
- CI160 1023 passaram 2 falharam (25/12/2026): barra TV círculo 40 velho (dock agora 36, token PoteDock.button) e stepper TV procurando chaves do stepper antigo (popup usa Um a menos/mais, rascunho aplica ao fechar); detalhe alinhado Mais N dependente de fonte relaxado. Junto o acumulado dos ajudantes (pareamento anime, ação primária episódio, player). Republicar 0.2.7.
- Hierarquia estrita + busca simultânea limitada (25/12/2026, relato Leandro: automático escolheu inglês com português disponível; acumulando sem publicar): padrão de fábrica idioma > qualidade > sinal com agrupamento estrito de verdade — comparador único `compareSourcesByHierarchy` pra lista de Fontes, automático, fallback, Cast, canais e próximo episódio (antes a fila automática pontuava diferente da lista: idioma desconhecido valia igual a outro idioma e sinal ignorava tamanho/seeders reais). Grupo do idioma primeiro, qualidade dentro do grupo, sinal (HTTP > seeders > menor arquivo) dentro da mesma qualidade; sem declaração fica entre secundário e outro idioma. Detecção ampliada (Portuguese/Brazilian/PT no fim/bandeira). Continuidade da última fonte/bingeGroup virou só desempate dentro do grupo empatado e o reuso direto do último link saiu — os dois furavam a hierarquia. Variantes de canal mesclado e fontes resolvidas seguem a mesma ordem. Busca de fontes nasce simultânea com concorrência limitada configurável (2/3/4/6/8, padrão 4; exporta/importa), aparelho fraco/econômico segura em lote pequeno (2, cérebro de RAM idem), RAM apertada cai pra 1 sem apagar a escolha; pool na busca (nunca todas de uma vez), item ao vivo de extensão no mesmo teto, resultado coletado na hierarquia das extensões e ordenação final sempre pela hierarquia — chegar antes não fura grupo. Testes: novo source_hierarchy_search (grupo/sinal/continuidade/padrões/tetos/concorrência em voo medida), leva_0051, extensions_features, leva_0054, performance_mode, ram_brain e widget atualizados. Sem Flutter local nesta VM: CI prova. Prova final: PC do Leandro no filme que escolheu inglês e TCL buscando em lote pequeno.
- Reprodução rápida + reserva em segundo plano (25/12/2026, ideia Leandro; acumulando sem publicar): Assistir automático não espera mais todas as extensões — busca progressiva por lotes (`fetchSourcesStream`), cada lote julgado pela mesma régua final (filtro, teto TV, hierarquia estrita) e a primeira fonte boa o bastante toca na hora (`sourceIsFastStartReady`: idioma primário quando idioma manda, qualidade no teto útil 1080p ou teto do aparelho/filtro, HTTP direto, bitrate estimado sem exagero, codec pesado não libera na TV, P2P/morta nunca). Fonte mediana (720p com teto 1080, inglês, CAM) não rouba a vez: sem fonte boa cedo, espera tudo e escolhe com o conjunto completo. O restante da busca continua em segundo plano durante o vídeo e vira a reserva: se a fonte rápida cair, o player recebe a fila do conjunto completo já ordenada pela hierarquia (`fallbackLoaderOverride`), nunca o resto do primeiro lote na frente de fonte melhor que chegou depois. Player externo cancela a busca de fundo (sem reserva pra ele); fechar o player/desistir também cancela. Testes: grupo novo em source_hierarchy_search (libera pt 1080/4K, espera inglês/720/CAM/sem qualidade, teto 720 libera 720, bitrate absurdo/HEVC TV/P2P esperam). Sem Flutter local nesta VM: CI prova. Prova final: PC/TCL do Leandro clicando e tocando antes de todas as extensões responderem, e queda da primeira descendo pra melhor reserva.
- CI161 Kotlin (25/12/2026): trimNumber(Float) recebia Double de getSupportedFrameRatesFor na linha 417 do MainActivity — virou Number/toDouble. Republicar acumulado 0.2.7.
- CI163 1044 passaram 4 falharam (25/12/2026): próximo episódio rank (bingeGroup sem qualidade no título caía pro fim — teste declara 1080p), fila TV (hierarquia preservada na metade leve, pesado no fim — asserção atualizada), payload (concorrência importada como double quebrava getInt — leitura num tolerante). Republicar 0.2.7.
- CI164 1047 passaram 1 falhou (25/12/2026): source_quality esperava hierarquia antiga 1.Qualidade/2.Idioma; padrão atual idioma>qualidade>sinal, teste atualizado. Republicar 0.2.7.
- CI165 calendário seta Semana (25/12/2026): tvFocusableRects só via Focus com focusNode explícito; InkWell cria nó interno, item focado sumia da travessia por linhas e ↑ caía na travessia padrão (Mês). Agora lê o nó interno do FocusState. Republicar 0.2.7.
- 0.2.7 PUBLICADA (25/12/2026 21:28 America/Fortaleza): CI 166 verde em 12m38s, commit c8f942f, pré-release v0.2.7-instavel com 5 assets verificados — APK arm64 23.564.349 bytes, APK armeabi-v7a/TCL 22.867.485, AppImage 104.696.312, Windows zip 36.412.292, SHA256SUMS 444. Painel atualizado (itens 126–130). Ressalva: notas públicas da release saíram sem os itens tardios da leva (assistir automático em qualquer aparelho, outdoor AniList, atalhos por contexto, hierarquia estrita, reprodução rápida) — changelog local completado depois, entra no próximo push; não republicar só por isso. Prova final nos aparelhos: TCL fonte 720p comum + diagnóstico FFmpeg/RAM, sem repetir a manual 1080p que reiniciou.
- Canais Fontes + navegação rápida lateral (25/12/2026, pedido/estudo Leandro modelo Pluto/IPTV; acumulando sem publicar): botão Fontes na barra do player de canal lista as variantes mescladas do mesmo canal pra trocar na mão sem sair do vídeo (fonte única diz isso, sem fingir escolha); botão Canais (tecla G) abre painel lateral com os canais do contexto de onde veio (categoria/fonte/busca; sem contexto, Todos mesclado), EPG de agora por linha, tocando marcado e com foco, tocar troca sem voltar pra grade (ChannelPlayerPage resolve variantes do novo canal, recente/EPG acompanham). Celular mantém página de assistir com lista embaixo e ganha Fontes no player embutido. TV fraca: lista já mesclada em memória, sem prévia de vídeo. FUTURO registrado: rastreio por EPG — filme/anime do EPG pareado (Simkl/AniList/Trakt) e assistido do início ao fim no canal marca assistido sozinho; exige pareamento confiável título+ano, janela assistida medida e confirmação na primeira vez, nada implementado ainda. Prova final: PC/TCL do Leandro trocando canal e fonte dentro do player.
- Sinopse Detalhe rebaixada por fonte cruzada (25/12/2026, relato Leandro; acumulando sem publicar): página abria com sinopse longa/detalhada e, ao terminar de carregar, fonte prioritária (AniList no anime, localizada curta do TMDB) trocava por uma bem encurtada — mesmo defeito do outdoor. Correção: `betterOverview` (simkl.dart) escolhe a mais completa no idioma preferido (pt curto vence inglês longo; mesmo idioma, completa vence curta venha de onde vier; truncada perde; empate fica a exibida), aplicado em `mergedWith` (toda fusão), `mergeMediaSources` (localizada é candidata com idioma declarado, não vencedora automática), `preferAniListMetadata` e na exibição da sinopse; `_absorbSource` preserva a sinopse já na tela como candidata e passa o idioma preferido. Testes novos em media_merge/anime_pairing. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro na mídia que encurtava.
- Nota do popup numa linha só (25/12/2026, print/pedido Leandro; acumulando sem publicar): chips grandes de Sem nota + 1..10 quebravam em duas fileiras. Viraram barra segmentada compacta dividindo a largura do popup — traço = sem nota (legenda/leitor de tela dizem "Sem nota"), números 1..10, altura 44, selecionado preenchido com borda, foco do controle pintado no segmento (`_trackingRatingOption`, Semantics button+selected, tooltip). Vale TV/celular/PC; teste tracking_popup_023 confere mesma linha e altura 44 nos três tamanhos + rótulos acessíveis. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: aparelhos do Leandro no popup de rastreio.
- Nota do popup em bolinhas de frequência (25/12/2026, ideia Leandro; acumulando sem publicar): substitui a barra segmentada — círculo com risco = sem nota e 1..10 em bolinhas pequenas (24, número legível), a selecionada expande animada em pílula maior preenchida (40 de altura, até 40 de largura) como frequência acesa. Acessibilidade preservada: alvo de toque/foco segue 44 de altura na largura da posição (só o desenho encolhe), Semantics button+selected com "Sem nota"/"Nota N de 10", tooltip e foco do controle pintado na posição (`_trackingRatingOption`). Teste tracking_popup_023 confere linha única, alvo 44, bolinha selecionada expandida e toque trocando a expansão nos três tamanhos. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: aparelhos do Leandro no popup de rastreio.
- Botões enormes fora da TV (25/12/2026, relato Leandro PC/celular; acumulando sem publicar): auditoria achou a causa no tema — todo botão/chip/ícone/segmentado desenhava 48 com padding largo em qualquer aparelho, e overrides locais repetiam 48/52/56 (ações do Detalhe, PC esquerda, split de rastreio, estrela de nota, compartilhar, painéis do player, menu ancorado, Simkl do perfil, emoji). Correção de proporção separando desenho de alvo: fora da TV botão/ícone/segmentado desenham 40 e chip até 36 (padding 12/8), ocupando o que desenha (alvo padded reservava 48 invisível no layout); na TV desenho, alvo e pintura do foco seguem 48. Detalhe Continuar 192→168 de largura (144 estreito) e Fontes 112→104, menu ancorado 42, campo/linha de lista compactam fora da TV. Grandes de propósito ficam: centro do player, teclado PIN e retomar na TV (52). Teste design_system_onda2 confere 40/36 fora da TV e 48 nela. Prova final: PC/celular do Leandro na próxima build, TCL foco intacto.
- Foco desalinhado na folha de Fontes TV (25/12/2026, fotos Leandro TCL; acumulando sem publicar): overlay global de foco só media em troca de foco/rolagem — busca terminando (linha "Buscando…" some, contagens mudam largura dos chips, janela flutuante recentra) movia o chip focado sem trocar o foco e o destaque ficava pintado no retângulo antigo, sobre o Filtros. Correção em camadas: overlay global confere a cada quadro desenhado se o nó focado se moveu e remede só então; chips da folha de Fontes (Todas/extensões/filtros rápidos/ordenar) ganham TvFocusFrame própria que acompanha o layout; busca terminando só com fontes escondidas pelo filtro desce o foco pra "Mostrar mesmo assim" (sem roubar de quem já navegou); fonte ganha chave e nó de foco pela identidade (com ocorrência pra duplicada), então reordenar durante a busca move o foco junto com a mesma fonte em vez de pular pra nova primeira. Testes novos em leva_2312_foco_rotacao (overlay acompanha layout sem troca de foco; escondida-only foca Mostrar mesmo assim e chip com moldura). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: TCL do Leandro abrindo Fontes e esperando a busca terminar.
- Regressão 1080p/vídeo preto desde a 0.2.0 (25/12/2026, Leandro: TV suporta 1080p, só o app não; 0.2.7 áudio tocando com vídeo preto em fonte BXStream; acumulando sem publicar, NÃO pedir repetir fonte que reiniciou): diff estrutural contra a tag v0.2.0-instavel achou contenções pós-0.2.0 que viraram causa — (1) TrackSelector com teto duro tamanho/bitrate 8Mbps/fps30 + exceedVideoConstraintsIfNecessary=false DESELECIONA a única faixa de vídeo quando o arquivo real passa do declarado (rotulado 720p, real 1080p/>8Mbps/60fps): sobra áudio sem erro, o vídeo preto. Correção: exceder permitido sempre (tamanho/bitrate/fps só preferem variante adaptativa; quem barra fonte pesada é a fila Dart antes de abrir, como na 0.2.0). (2) Buffer estrangulado 6–10 MiB (0.2.0: livre/4 preso 8–24 MiB) com prioritizeTimeOverSize=false parava a carga antes da janela de 15s: rebuffer/decoder faminto em 1080p. Restaurada a fórmula da 0.2.0 no RamPlan e no nativo. (3) Teto automático permanente de 720p na TV fraca escondia a regressão: volta o da 0.2.0 (apertado/crítico 720p, com folga 1080p; HEVC/10-bit/HDR/bitrate alto seguem barrados/fim de fila na avaliação). (4) FFmpeg PREFER punha decode de áudio por software na frente de todo áudio, disputando CPU/RAM com o vídeo quando a .so passou a carregar (0.2.7): volta ON da 0.2.0 (MediaCodec AAC/MP3 software primeiro com hardware de reserva; FFmpeg só pro codec sem decoder). (5) Reprodução rápida buscava o restante em segundo plano DURANTE o vídeo na TV fraca: desligada nela, busca termina antes do player nascer. (6) Vídeo preto vira falha nomeada: nativo reporta primeiro frame renderizado (onRenderedFirstFrame), SurfaceView válida/tamanho e faixa selecionada (codec/dimensões/bitrate/fps/suporte) no diagnóstico; tocando 10s com faixa de vídeo e sem primeiro frame desce a fila de fontes em vez de tocar o filme inteiro sem imagem. Analyze limpo nos arquivos tocados; player_regressao_025b + ram_brain 19/19. Kotlin sem compilar local (sem SDK Android): CI prova. Prova final: TCL do Leandro em fonte 720p/1080p comum diferente das que reiniciaram, diagnóstico com primeiro frame sim e faixa selecionada; nunca repetir a manual 1080p que reiniciou.
- Investigação reprodução TV 0.2.0 × 0.2.7 × acumulado (25–26/12/2026, sem publicar): log BXStream vídeo `?x?`, decoder sem engajar, áudio FFmpeg PREFER, buffer 214s/5MiB teto 10, RAM 120/917, IO_NETWORK, UI 1280×720 e AVC hardware até 1920×1088 tratado como falha do app, não limitação da TV. Restaurados caminho 0.2.0 onde a contenção tinha empilhado (TrackSelector exceder permitido/bitrate/fps sem teto, buffer livre/4 8–24 MiB, 1080p com folga, FFmpeg ON, retry 3, busca termina antes do player na TV fraca) e corrigidos seleção/fila (teto fonte separado da UI, morta/host/cache, prova por primeiro frame/posição, watchdog, assinatura estreita, desconhecida no grupo, CAM fora, 8–12 Mbps fim do grupo, HLS sinal, rótulos/idioma), PlatformView/HUD/RAM (aspecto fixo, zap reusa player, base só suja/sem recarga na saída, Fontes atual preservada/memoizada, HUD oculto desmontado, diagnóstico leve, background pausa) e sistema inteligente de codecs (inventário estruturado, CodecPolicy hardware vendor primeiro — OMX.MS AVC/HEVC/VP9/AV1/AC3/EAC3 — software MediaCodec reserva, FFmpeg só ausência; TV fraca sem vídeo software). Validação local: analyze dos Dart principais sem issues nas rodadas executadas; 57 testes estreitos passaram (`investigacao_tv_027`, `player_regressao_025b`, `performance_mode`, `leva_0058`). Kotlin sem prova local, CI é a prova. Player NÃO declarado corrigido: falta prova segura na TCL, sem repetir fonte/build que reiniciou. Detalhe em `docs/investigacao-reproducao-tv-020-vs-atual.md`.
- Escala do celular invertida + ilha pequena (25/12/2026, print Leandro Moto G84; acumulando sem publicar): a escala era densidade de viewport também no celular — subir a proporção encolhia a janela lógica, rearranjava a tela e cancelava o ganho nos elementos proporcionais à largura. Correção: no celular (layout phone ou automático estreito <720) a janela lógica fica intacta e a escala multiplica os ELEMENTOS — texto (PoteTextScaler com uiScale), controles/campos/listas/barra do tema (theme elementScale) e ilha/barra fixa; PC/TV seguem na densidade de viewport. Ilha do celular deixou o dock minimalista (botão 40/ícone 18, 268x48) e virou ilha de dedo: botão 48, ícone 22, respiro 6 (320x60 em 100%), escalando com a proporção e com teto pra caber na largura. Texto da configuração reescrito sem falar em resolução lógica. Testes ui_scale_density (elementScaleForWidth, texto 125%, tema 40->50, tokens da ilha) e visual_nav (ilha 320x60). Sem Flutter nesta VM: analyze/teste e regeneração do golden nav-027-celular-400 na CI/próxima publicação; prova final no Moto G84 do Leandro subindo a escala e vendo elementos maiores sem a tela encolher.
- Detalhe celular fileira secundária alinhada ao Continuar (25/12/2026, print Leandro; acumulando sem publicar): Fontes/Trailer/Assistindo já dividiam a largura por Expanded (flex 2/2/4), mas o botão dividido de rastreio nascia sem fullWidth — a metade do status ficava no tamanho do texto, a seta não encostava na borda direita e a fileira terminava antes do Continuar, com vão dentro do espaço do Assistindo. Correção: no compacto o dividido recebe fullWidth e ocupa o espaço inteiro do Expanded; somados, os três fecham exatamente a largura do Continuar (mesmas bordas, vãos de 8). Chaves novas detail-action-play/sources/trailer/list e teste de geometria em detail_redesign_0116 (400px: bordas e vãos conferidos). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: celular do Leandro no Detalhe.
- Ilha do celular virava barra fixa no Detalhe (25/12/2026, print Leandro; acumulando sem publicar): a página da mídia inventava a própria barra inferior fixa com rótulos (Início/Explorar/Minha Lista/Perfil), ignorando estilo e visibilidade escolhidos — ilha no Shell, barra ao abrir um título. Correção de raiz: navegação inferior do celular extraída pra widgets compartilhados `_PhoneNavIsland`/`_PhoneNavFixed` usados por Shell e Detalhe, mesmos destinos (abas visíveis do perfil + Configurações), só ícones, ilha flutuante sem espaço reservado com respiro no fim da rolagem do Detalhe, auto-ocultar com toque/rolagem/borda inferior igual ao Shell, fixada só quando essa é a escolha. Barra própria do Detalhe removida. Teste layout_detalhe_filtros_2312: ilha no Detalhe 400 sem NavigationBar + fixada só quando escolhida. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: celular do Leandro abrindo uma mídia com ilha escolhida.
- Barra fixa do celular unificada Home × Detalhe (25/12/2026, prints Leandro; acumulando sem publicar): com fixada escolhida havia duas barras — Home só ícones com todos os destinos, Detalhe com rótulos e só Início/Explorar/Minha Lista/Perfil. A barra compartilhada `_PhoneNavFixed` (ilha/fixada extraídas na correção anterior) ganhou fonte única de destinos `phoneNavDestinationIndices()` (abas visíveis do perfil + Configurações) usada por Shell e Detalhe, sem lista duplicada pra divergir. Proporção ajustável pela Escala da interface: altura 56 e ícone 22 multiplicam juntos pela mesma conta nas duas telas (antes o ícone dependia só do tema). Teste novo em layout_detalhe_filtros_2312 monta Shell e Detalhe em 400px com fixada a 125% e confere mesmos rótulos/destinos, altura 70 e ícone 27,5 nas duas; analyze limpo nos arquivos tocados e teste estreito verde local. Prova final: Moto G84 do Leandro com fixada, Home e mídia com a mesma barra, subindo/descendo a escala.
- Ícone do AppImage da CI (26/12/2026, print Leandro Gear Lever com ícone genérico; acumulando sem publicar): causa — `tool/make-appimage.sh` usava o launcher Android (`mipmap-xxxhdpi/ic_launcher.png`), binário fora do snapshot do GitHub, e pulava em silêncio quando ausente; local tinha ícone, CI não. Correção: ícone oficial versionado `app/assets/icon.png` (512x512) obrigatório — ausente derruba o empacotamento — em `poteplay.png`, `.DirIcon` (symlink) e `usr/share/icons/hicolor/512x512/apps/`, desktop `Icon=poteplay` conferido no script. Prova local: AppImage gerado e extraído com os três arquivos e PNG 512. Prova final: Gear Lever do Leandro na próxima build do GitHub.
- Hero da Home sem faixa preta (26/12/2026, print Leandro PC Harry Potter; acumulando sem publicar): o degradê preso à altura do hero (transparente até 45%, 88% de preto na base) lia como faixa semitransparente cobrindo a metade de baixo do outdoor. Correção: degradê mora no bloco de texto — nasce transparente logo acima do "Em alta" (respiro de 36) e dissolve pra baixo através de título/meta/botões (38% no chip, 60% no título, 82% nos botões) até o fundo da página na base; outdoor acima do bloco 100% visível, em TV/celular/PC (altura acompanha o bloco, título de 2 linhas e TV sem botões incluídos). Teste visual_home_banner atualizado: paradas novas + geometria (degradê colado acima do chip, <70% da altura do banner) em 1920/1280/400; goldens banner-home-027 regeneram na CI. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro no hero.
- Outdoor do hero desce sob a ilha do topo (26/12/2026, print Leandro PC; acumulando sem publicar): a dock em ilha flutuante no topo caía sobre o rosto dos personagens — a ilha publica inset dinâmico no MediaQuery (NavShell), mas a Home é ListView e não consome esse padding, então o banner nascia no topo absoluto. Correção: HomeBannerCarousel desce pelo inset publicado (margem superior = padding.top do MediaQuery) só com ilha no topo em layout largo/TV; rolando, o conteúdo continua passando por baixo da ilha sem espaço reservado, barra fixa e celular (ilha embaixo) intactos, auto-ocultar não faz o hero pular. Teste novo em visual_home_banner: inset 52 → banner nasce em 52, inset 0 → topo. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro com ilha no topo olhando o hero.
- Ícones de status de rastreio (26/12/2026, print Leandro popup; acumulando sem publicar): recomendação aplicada — marcador vazio = Não adicionado, marcador+ = Quero assistir, play = Assistindo, check = Assistido, pause = Em pausa, cancel = Abandonado; selecionado na versão preenchida, texto sempre ao lado (ícone não substitui rótulo). Fonte única `trackingStatusOptions`/`trackingStatusIcon` em main.dart valendo popup de rastreio (avatar no chip, sem checkmark duplicado), menu da mídia, filtro de status e botão de status do Detalhe (ícone do estado atual). Teste tracking_popup_023 confere os ícones nos três aparelhos. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: popup nos aparelhos do Leandro.
- Card com ícone do status (26/12/2026, Leandro; acumulando sem publicar): selo redondo da capa trocou a bandeirinha genérica pelo desenho do estado (quero/assistindo/assistido/em pausa/abandonado, mesma fonte Material do popup), com rótulo acessível. `SimklApi.libraryStatusNotifier` publica status por chave (local vence cópia Simkl) junto das chaves da biblioteca; sem status conhecido (só episódios marcados) volta o marcador. Teste em hybrid_library_test. Prova final: cards nos aparelhos do Leandro distinguindo assistindo de abandonado.
- Selo de status em Recomendados/Similares (26/12/2026, print Leandro PC; acumulando sem publicar): os cards próprios de Relacionados/Recomendados/Similares do Detalhe nasciam sem o selo da biblioteca — título já na lista parecia fora dela. Correção de raiz: selo extraído pra peça única `LibraryStatusBadge` (escuta chaves e status, repinta ao trocar Assistindo por Abandonado, respeita o interruptor Selo de biblioteca e a supressão pelo selo de lançamento no card comum), usada pelo PosterCard e pelo carrossel do Detalhe, com ícone do estado e rótulo acessível. Teste novo em tracking_popup_023: selo aparece, repinta na troca de estado e some fora da biblioteca. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro nos Recomendados/Similares.
- Voltar do Detalhe no PC ao lado do perfil (26/12/2026, print Leandro Shingeki; acumulando sem publicar): a pílula de vidro do voltar flutuava sobre a borda do pôster. Avaliação UX/UI (skills professional_app_ui + material-design-3-ui): abaixo do perfil empurrava o pôster 36px e isolava o voltar sobre a arte; ao lado do perfil, na mesma linha do canto, é o agrupamento de navegação esperado, sem custo de layout. Implementado só ícone (sem pílula/borda), alvo 40, tooltip/semântica, sombra suave do scrim do tema pra contraste sobre arte qualquer e camada circular só no hover/foco (foco visível sem container parado). Celular/TV mantêm botão de vidro (dedo/controle). Teste detail_redesign_0116: geometria 40x40, centro (96,28) ao lado da ilha do perfil, sem FakeGlassSurface ancestral e sem sobrepor o pôster. Analyze limpo local; geometria nova passou e print do teste olhado (perfil + voltar discreto ao lado, pôster livre), mas o arquivo de teste segue vermelho por golden detalhe-redesenho desatualizado da leva acumulada (diff ~32-39%) e expectativa antiga de rótulos da barra do celular no 400 — regenerar/consertar no fechamento da leva, não no escuro. Prova final: PC do Leandro no Detalhe.
- Descobrir compacto com tipos inline (26/12/2026, prints Leandro PC; acumulando sem publicar): busca/Filtros/tipos eram exagerados perto dos chips pequenos do painel e da dock. Causa raiz parcial: `TvTextField` forçava caixa de ícone 48 e padding vertical 14 em qualquer aparelho, por cima do tema compacto — agora 48 só na TV, fora dela 40 do tema. Cabeçalho do Descobrir no largo fora da TV na proporção do painel/dock: 36 de altura, ícone 18, fonte 13 nos tipos e no botão; celular mantém alvo de dedo e TV mantém 48. Tipos (Todos/Filmes/Séries/Anime) na mesma linha da busca a partir de 1100px, botão vira **Mais filtros** (badge segue contando só o restante, tipo fora da contagem); abaixo de 1100 tipos voltam pra fileira própria rolável e no estreito Mais filtros é só ícone com tooltip. Resumo/contagem só a partir de 1500px pra não espremer a busca. Painel aberto: tipos inline visíveis mas desabilitados, sem aplicar por fora do rascunho. Teste de geometria em `visual_search_test.dart` (1280 inline a 36 na mesma linha; 400 fileira abaixo e botão só ícone); testes do Descobrir atualizados pro novo rótulo, Minha Lista/páginas de conteúdo mantêm "Filtros". Sem Flutter nesta VM: analyze/teste e regeneração dos goldens `descobrir-busca-tmdb-*` na CI da próxima publicação. Prova final: PC do Leandro no Descobrir.
- Filtros rápidos + Refinar em uma linha (26/12/2026, Leandro PC; acumulando sem publicar): tipos já inline são o filtro rápido e, no largo ≥1100 com painel fechado, Organizar/Gênero/Ano/Nota aparecem compactos (36) na própria tela aplicando na hora pelo mesmo caminho do painel; o restante (fonte, outras buscas, switches, país/faixa/formato) fica no Mais filtros completo. No painel PC o grupo Refinar ocupa a largura inteira e seus 5 dropdowns (gênero/ano/país/faixa/nota; 6 com emissora quando aplicável) ficam numa linha só a partir de 820px de largura do grupo, em vez de 2 colunas × 3 linhas; estreito/celular/TV mantêm a grade 2-3 colunas. Teste de geometria em visual_search_test (rápidos mesma linha ≤36; Refinar ano/país/faixa/nota mesmo centro vertical). Sem Flutter nesta VM: analyze/teste na CI. Prova final: PC do Leandro no Descobrir.
- Resumo do Descobrir só com filtros ocultos (26/12/2026, Leandro PC; acumulando sem publicar): o texto ao lado da busca repetia o que já estava visível ("Todos · Popularidade (mês) · contagem") e espremia a barra. Recomendação UX aplicada: nenhuma faixa nova no PC — resumo pequeno (12, cor secundária, tooltip com texto inteiro) mora à direita da própria linha dos filtros rápidos, abaixo da busca, nomeando só o que está no Mais filtros ("Também: Japão · 12 anos · Ocultando minha biblioteca · Localizado") + contagem quando houver; tipo/Organizar/Gênero/Ano/Nota visíveis não repetem, padrão/desligado não entra. Abaixo de 1100 (sem rápidos) gênero/ano/nota/ordenação fora do padrão voltam a ser ocultos e entram na linha pequena abaixo dos tipos, alinhada à esquerda. Badge do Mais filtros conta só ocultos do layout atual e chips removíveis não duplicam controle rápido visível. Teste novo em visual_search_test (PC: texto exato sem visíveis, mesma linha dos rápidos, badge 4, sem chip de gênero/ano; 400: ocultos incluem gênero/ano/ordenação, abaixo dos tipos) passou; analyze limpo nos arquivos tocados. Arquivo inteiro segue com goldens descobrir-busca-tmdb desatualizados da leva e altura 40 onde teste antigo espera 36 — regenerar/consertar no fechamento. Prova final: PC do Leandro no Descobrir.
- Aplicar fonte de extensão no Descobrir não atualizava + chips redundantes (26/12/2026, prints Leandro PC Sports Streams/Iracema; acumulando sem publicar): causa — `_confirmFilters` calculava `onlyHideChanged` sem excluir troca de fonte/categoria/extra da extensão; trocar só a fonte (filtros iguais) caía no caminho local de "ocultar biblioteca" e nenhuma consulta saía, grade só mudava ao alternar o tipo. Correção: fonte/categoria/extra entram no `scopeChanged` do Aplicar (recarrega na hora, sem alternar tipo) e `_loadDiscover` fotografa fonte/extra/categoria pra resposta velha de outra fonte não pintar a grade. Terceira fileira de chips removíveis de filtro ativo removida inteira (`_activeFilterChips`): repetia o resumo pequeno dos ocultos e os controles rápidos, ocupando espaço da grade; tirar filtro segue pelo Mais filtros/Limpar. Testes visual_search/layout_detalhe_filtros atualizados (sem chips, resumo no estreito). Prova final: PC do Leandro trocando a fonte no painel e apertando Aplicar, grade troca sem mexer no tipo.
- Leva fechada pelo Leandro 26/12/2026: publicar **0.2.8-instavel** (0.2.8+2080), changelog docs/changelog-0.2.8.md sem figurinhas. CI 167 vermelha (10 expectativas velhas detail/layout/tracking) corrigida sem mascarar bug; goldens locais regenerados e olhados; Descobrir acumulado pós-CI167 incluído no push de correção.
- Navegação TV pesada/congelou no Descobrir após player 0.2.8 (26/12/2026, Leandro TCL; acumulando sem publicar): vídeo 720p forçado tocou com hardware, mas sair do player congelou no Descobrir e navegação geral pesada. Causa principal achada: casa do player solta a base local residente (até 12 mil títulos) e, ao voltar, Descobrir remontado (TV fraca só aba atual montada) chamava `localBase.remember` + enriquecimento com `ensureLoaded`, relendo/decodificando a base inteira em JSON na thread da interface só pra guardar poucos itens/parear cards. Correção: `remember` com base fora da RAM enfileira (teto 600) sem carregar, entra no próximo carregamento real; gravação com base descarregada nunca apaga o disco; `ensureLoaded` cede o quadro entre pedaços de 400 e na reconstrução de índices; enriquecimento do Descobrir e pareamento da busca na TV fraca usam só o residente, sem reler a base. Teste novo em local_hybrid_test (remember enfileira sem carregar, busca carrega e acha). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: TCL do Leandro sair do player e navegar Descobrir/abas. Ressalva honesta: remontagem de aba a cada troca na TV fraca (só aba atual) continua custando rede/pôster; se ainda pesar, próximo passo é cache de grade da última visita pintando na hora.
- Economia máxima de memória (26/12/2026, Leandro; acumulando sem publicar): modo desempenho/TV fraca mantém o principal — rastreio, imagens no tamanho exibido, player e busca — e corta dado extra que não leva a resultado: sem alerta de episódio novo na abertura, Home só enriquece título localizado de Continuar/Minha Lista (12) e só guarda essas na base local, banner com 1 destaque, fileira da Home com 12 cards, Descobrir sem enriquecimento atrás da grade, busca enriquecendo só os 24 primeiros, Detalhe sem elenco AniList, recomendados/similares TMDB nem foto/sinopse extra de episódio. Seção sem dado extra não aparece, como em falha de rede; sinopse, episódios, rastreio e fontes intactos. Teste de limites em performance_mode_test; analyze/teste na CI da próxima publicação, prova final na TCL navegando Home/Descobrir/Detalhe.
- Modo Normal/Econômico na tela principal das Configurações (26/12/2026, Leandro; acumulando sem publicar): seletor segmentado Normal/Econômico acima da grade de pastas, mesmo ajuste `economicMode` do interruptor em Aparência (renomeado de Modo desempenho pra Modo econômico); aparelho com menos de 1 GB de RAM medida ou lowRam recebe recomendação do Econômico com a RAM nomeada, TV fraca medida mantém Econômico ligado com Normal desabilitado e motivo. Busca em Configurações acha por econômico/normal/memória. Testes: recomendação pura em performance_mode_test (917 recomenda, 1024/4096 não, lowRam sim) e seletor na raiz em settings_cards_017; analyze limpo nos arquivos tocados e 11 testes estreitos verdes local. Prova final: TCL/celular do Leandro abrindo Configurações.
- Economias combináveis Rede/Hardware/Geral (26/12/2026, Leandro; acumulando sem publicar): o interruptor único virou dois eixos — Rede corta download/dado extra (pré-carga, enriquecimento/alerta/elenco/recomendado/foto extra, pré-busca do próximo episódio, capas menores, rolagem infinita vira Carregar mais, cache da Home reaproveitado, busca de fontes em lote pequeno) sem tocar em desenho; Hardware corta custo de desenhar (animação, blur, sombra, rolagem suave, listas só visível, caches de imagem, casa do player) sem cortar download. Geral é os dois, Normal nenhum; seletor na tela principal das Configurações com Normal/Rede/Hardware/Geral combináveis e interruptores separados em Aparência. Recomendação: menos de 1 GB/lowRam pede Geral com RAM nomeada; TV fraca medida força Geral com chips desabilitados. Compatibilidade: perfil antigo com `economic_mode` migra pra Rede+Hardware, exportação/importação leva as chaves novas e a antiga. Testes em performance_mode_test (Rede não corta desenho, Hardware não corta extra, Geral/Normal) e settings_cards_017 (seletor tocando Rede depois Geral).
- Otimização vira categoria do Sistema + nome Total (26/12/2026, Leandro; acumulando sem publicar): o modo combinado Rede+Hardware chama **Total** (não Geral); categoria **Otimização** no grupo Sistema, junto de Armazenamento e Sobre, com seletor combinável, interruptores Rede/Hardware separados (saíram de Aparência) e listas expansíveis ocultas resumindo o que cada economia corta; seletor rápido continua na tela principal das Configurações e recomendação de menos de 1 GB/lowRam pede o Total. Busca acha por otimização/econômico/rede/hardware/total.
- Resgate FFmpeg de áudio em runtime + contêiner não suportado (26/12/2026, log TCL 0.2.8 do Leandro; acumulando sem publicar): o AAC da TCL só tem decoder MediaCodec de software (`c2.android.aac.decoder`; o hardware `OMX.MS.AAC` é `audio/mp4a-latm-hw`, fora da rota) e ele falhou tocando (`MediaCodecAudioRenderer ERROR_CODE_DECODING_FAILED`, AAC 48 kHz e 44,1 kHz). Com `EXTENSION_RENDERER_MODE_ON` o FFmpeg fica atrás do renderer inteiro e nunca era tentado quando o MediaCodec reivindicava a faixa e quebrava. Correção em `Media3PlayerView.kt`: erro de decoder de áudio (init/decoding/capacidade, causa nomeando `MediaCodecAudioRenderer`/mime de áudio, nunca vídeo) absorve o erro uma vez, solta o ExoPlayer antigo antes de nascer o novo (917 MB), recria com `EXTENSION_RENDERER_MODE_PREFER` só nesse resgate e reabre a MESMA fonte na mesma posição/playWhenReady, sem descer a fila; a sessão do player lembra e a próxima fonte já nasce com FFmpeg na frente, sem repetir falha/recriação. Padrão continua ON/hardware primeiro (PREFER como padrão foi a regressão 0.2.5c). Diagnóstico nomeia `FFmpeg do pacote (resgate)` e o motivo. Contêiner não suportado não entra no resgate (FFmpeg de áudio não conserta extractor): Dart desce a fila e marca assinatura, agora sempre por extensão+contêiner+altura+codec (antes, com codec declarado, a assinatura era global e condenava o mesmo formato de outra extensão); falha de áudio também não marca mais assinatura de decoder de vídeo. Testes de guarda em player_regressao_025b (PREFER uma única ocorrência atrás do resgate) e performance_mode (áudio fora da assinatura de vídeo, contêiner por extensão). Sem Flutter/SDK Android nesta VM: analyze/teste e compilação Kotlin na CI da próxima publicação. Prova final: TCL do Leandro numa fonte AAC comum diferente das que reiniciaram, diagnóstico mostrando resgate FFmpeg e áudio tocando; não declarar player corrigido antes disso.
- Voltar do player na TV em camadas com guarda anti-entrega-dupla (26/12/2026, relato Leandro 0.2.8; acumulando sem publicar): HUD visível + voltar fechava o player em vez de só ocultar. A lógica em camadas já existia (tecla goBack/browserBack/Esc e PopScope), mas o mesmo aperto pode chegar pelos dois caminhos — o primeiro sinal escondia o HUD e o segundo já encontrava HUD oculto e saía. Correção: decisão única `playerBackAction` (busca pendente cancela, painel fecha, TV com HUD visível oculta, HUD oculto sai, pergunta de continuar sai direto) consumida por `_consumeBackLayer`, que arma `PlayerBackGuard` (400 ms) — sinal repetido na janela é o mesmo aperto e é ignorado nos dois caminhos, com `canPop` fechado durante a janela e timer reabrindo pro segundo voltar de verdade. Testes em `player_shortcuts_test.dart` (camadas + guarda). Prova final: TCL do Leandro, HUD visível voltar oculta, voltar de novo sai, painel aberto voltar fecha só o painel.
- HUD da TV: foco visível e setas no padrão YouTube TV (26/12/2026, relato Leandro 0.2.8; acumulando sem publicar): ele apertava ↑/↓ e não achava onde estava — a pintura de foco dos botões do HUD era o overlay alfa 0,14 do IconButton, que some sobre o vídeo na TCL. Agora `_hudFocusFrame` pinta preenchimento branco 0,30 + borda branca 2px no formato exato do botão (barra de baixo, barra de cima via `_topIconButton` e velocidade via `_speedButton`), com o nome do botão focado aparecendo na hora ao acordar o HUD. Regras conferidas contra o padrão YouTube TV e mantidas onde o Leandro definiu melhor: HUD oculto ←/→ busca acumulada com prévia executando uma vez (700 ms), ↑/↓ acorda o HUD já com foco visível no último botão, OK oculto toca/pausa (não só mostra controles); HUD visível ←/→ só busca na timeline focada, nos botões navega. Correção da rajada: com busca pendente, ←/→ continua buscando mesmo com o HUD já acordado e o foco a caminho da timeline (antes o segundo aperto caía na navegação e ele se perdia/travava). Esconder o HUD limpa o rótulo e refoca o player depois da desmontagem, pra OK/setas nunca caírem no vazio. Testes em `player_tv_hud_020_test.dart` (rajada + pintura forte). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: TCL do Leandro, ↑/↓ acordando com foco visível, ←/→ buscando só oculto/timeline, OK oculto pausando.
- Voltar do Detalhe PC clicável abaixo do perfil (26/12/2026, prints Leandro; acumulando sem publicar): ao lado do perfil ele ficava sob a AppBar transparente estendida sobre o corpo e não recebia clique. PC não usa mais AppBar no Detalhe; voltar só ícone abaixo da ilha do perfil (centro alinhado, alvo 40), pôster desce de 72 pra 102 só o respiro do botão, compartilhar/salvar na mesma linha com borda direita alinhada à ilha de Configurações (cabeçalho de episódios idem). Teste detail_redesign_0116: geometria nova, alinhamento direito e toque no voltar. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro clicando voltar e conferindo os cantos.
- Bloco esquerdo do Detalhe PC desce inteiro até o título (26/12/2026, Leandro; acumulando sem publicar): com ilha no topo, pôster estava em 102 e título em 120. Pôster, botões e pill "Próximo" descem juntos os 18 até o topo do pôster alinhar com o topo do título, mantendo os respiros; tamanho do pôster segue calculado pelo topo anterior (a reserva de ações absorve a descida) pra janela baixa não encolher o pôster e cancelar a descida dos botões. Teste detail_redesign_0116 confere poster.top == title.top e respiros de 16 até botões e pill. Prova final: PC do Leandro no Detalhe.
- Meu calendário × Anime da semana separados (26/12/2026, prints Leandro PC; acumulando sem publicar): o carrossel da Home mostrava ~60 animes gerais da semana, mas clicar no título caía na aba Calendário, que só lista o que a pessoa acompanha — o conteúdo sumia e parecia conflito. Correção: aba e página pessoal renomeadas **Meu calendário** (navegação, Configurações de abas e título); carrossel vira **Anime da semana** e o clique abre página própria geral (`CalendarScope.animeWeek`, mesmo arquivo CDN da Home, semana domingo→sábado e mês, sem filtro pessoal, sem depender de login, botão Atualizar próprio), reaproveitando a grade Semana/Mês. Alerta de episódio novo continua abrindo o Meu calendário. Textos de dia vazio distinguem os dois ("nada seu" × "sem estreia"). Teste novo em calendar_channels_test (Anime da semana geral sem "nada seu") e rótulos atualizados nos testes de navegação. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro clicando no carrossel e vendo o geral, e a aba mostrando só os dele.
- Filtros do calendário Todos/Assistindo/Quero assistir + Minha lista (26/12/2026, Leandro; acumulando sem publicar): chips com o ícone do estado (trackingStatusOptions) abaixo de Semana/Mês nos dois calendários — no Meu calendário separa o que já vem (assistindo/quero/em pausa), no Anime da semana (geral de estreias, arquivo CDN público, 0 cota) mostra só os dele naquele estado. Linha do título ganha o ícone do estado (assistindo/quero/em pausa) pra distinguir no Todos. No geral, liga/desliga **Minha lista** (marcador) filtra só a biblioteca dele e combina com o chip de status; no pessoal não aparece, lá já é só a lista dele. Assistido/abandonado sem chip: calendário é do que ainda vai sair. Vazio do filtro nomeado com Mostrar todos limpando status e Minha lista; trocar status/biblioteca refiltra sem sair da tela (libraryStatusNotifier + libraryKeysNotifier); ↑ dos dias cai no chip selecionado. Testes novos em calendar_channels_test (pessoal filtra, geral filtra pelos status, Minha lista liga/desliga combinando) verdes local e analyze limpo. Prova final: PC/TV do Leandro nos dois calendários.
- Capa pôster em formato inadequado busca outra fonte (26/12/2026, print Leandro Descobrir Anime; acumulando sem publicar): capa AniList horizontal cortava no molde pôster e a fusão descartava a capa do Simkl. Correção: `posterCandidates` (principal > Simkl > reservas) guardado na fusão/cache/base local, `preferAniListMetadata` mantém o caminho Simkl como reserva, capa do MAL (`main_picture`, mesma chamada da faixa, só com Client ID configurado) entra como reserva no Detalhe, e o card/Detalhe escolhem a primeira candidata que cabe (`choosePosterCandidate`: horizontal conhecida desce, quadrada contida vale, desconhecida tenta e aprende); só com todas horizontais a primeira é adaptada inteira (contain sobre ela mesma expandida/apagada, sem blur caro) em vez de cortada. Carrossel adaptativo e ao vivo intactos. Teste novo `poster_backdrop_source_test.dart`. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro no Descobrir Anime.
- Outdoor do Detalhe pela melhor fonte (26/12/2026, Leandro; acumulando sem publicar): externa vencia sempre (faixa AniList ~1900x400 sobre fanart 16:9, TMDB w780 sobre Simkl) e decode fixo (960 PC/256 celular) borrava. Correção: `backdropCandidateScore`/`betterBackdropUrl` pontuam largura útil no molde 16:9 (faixa AniList ≈711, TMDB pelo tamanho declarado, Simkl pelo pedido wsrv), `fanartUrl` e a mescla ficam com a melhor, TMDB entra em w1280, o Detalhe pede o tamanho da tela (wsrv/TMDB até 1280, economia de rede segura menor) e decodifica pela largura real x dpr com teto por aparelho (PC 1600/TV 960/celular 720, filtro medium). Borrado só último recurso nomeado: sem fanart de fonte nenhuma, pôster vira fundo atmosférico apagado com decode 96. Teste no mesmo `poster_backdrop_source_test.dart`. Sem Flutter nesta VM: analyze/teste na CI. Prova final: PC/TCL do Leandro no Detalhe.
- Leva fechada pelo Leandro 26/12/2026: publicar **0.2.9-instavel** (0.2.9+2090), changelog docs/changelog-0.2.9.md sem figurinhas.
- HUD TV foco invisível/setas mortas (26/12/2026, TCL 0.2.9; acumulando sem publicar): vídeo 720p tocando perfeito e voltar em camadas acabou ocultando o HUD, mas o foco sumia (rótulo velho, sem pintura) e setas não davam resultado — foco caía fora dos botões numa transição (pergunta/erro/troca de fonte/PlatformView nascendo). Correção: PlatformView Media3 fora da travessia Flutter (`ExcludeFocus`) e PlayerView nativo com `FOCUS_BLOCK_DESCENDANTS`; recuperação de foco pós-frame quando o primário não é botão/timeline/flutuante válido (HUD visível volta ao último botão, oculto volta ao player, painel/pergunta/erro têm destino próprio); handler global de reserva só quando o foco caiu fora do player (setas/voltar/OK recuperam sem roubar travessia válida nem diálogo acima); pintura de foco reforçada (alfa 0,38 + borda 3); janela anti-entrega-dupla do voltar 400→700ms pra TV fraca; timer de esconder HUD reagendado na transição pra tocando (abertura lenta vencia em buffering e HUD nunca sumia). Testes player_tv_hud_020/player_shortcuts atualizados. Prova final: TCL do Leandro, foco visível andando no HUD, voltar oculta e segundo voltar sai.
- Foco inicial do HUD no play/pause (26/12/2026, TCL 0.2.9; acumulando sem publicar): OK com HUD oculto pausou/tocou certo, mas a navegação não aparecia — pausando de novo, só na terceira ← a pintura surgiu, como se a travessia passasse por paradas ocultas. Causa: pausar/tocar só dava `_poke()` (HUD visível, foco no nó invisível do player) e acordar/recuperar voltava pro "último botão" lembrado, que a travessia ←/→ nem registrava. Correção em `player.dart`: `_focusPlayPause()` é o pouso de abertura, OK pausar/tocar (pós-frame, rótulo Tocar/Pausar novo), acordar HUD com ↑/↓ e recuperação de foco perdido — sempre play/pause pintado e nomeado; memória de botão só voltando de outra fileira (topo/timeline/painel/aviso), com retorno exigindo nó vivo (`context != null`) e ←/→ registrando `_lastBottomNode`. Testes de guarda em `player_tv_hud_020_test.dart`. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: TCL do Leandro pausando com OK e vendo a navegação já sobre o play/pause, sem caçar com setas.
- Tolerância do voltar-reflexo pós-HUD automático (26/12/2026, TCL 0.2.9; acumulando sem publicar): Leandro suspeitou que o voltar que fechou o episódio foi apertado no exato momento em que o HUD sumiu sozinho — o aperto era pra esconder a interface, mas ela já tinha sumido e o player saiu. Pedido: timer de ~3s depois do sumir automático tolerando o voltar como reflexo. Correção em `player.dart`: `HudAutoHideBackReflex` (janela 3s) arma só no timer de `_scheduleHide` e só na TV; `playerBackAction` ganha `absorbAutoHideReflex` (depois de pergunta/busca/painel/HUD visível, antes de sair) e `_consumeBackLayer` absorve sem fechar, desarmando — próximo voltar de verdade sai, com a guarda de 700ms cobrindo a entrega dupla. Esconder pelo próprio voltar NÃO arma (segundo voltar continua saindo), acordar o HUD (`_poke`) desarma, e o `canPop` fecha durante a janela (timer reabre ao vencer) pro voltar do sistema passar pela camada em vez de sair direto. Testes em `player_shortcuts_test.dart` (ação + janela 2,9s/3,1s + limpar) e guarda de fonte em `player_tv_hud_020_test.dart` (arma só no timer, canPop fechado). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: TCL do Leandro apertando voltar logo depois do HUD sumir sozinho (não fecha) e de novo depois (sai).
- Economia só em Otimização, selecionável na TV (26/12/2026, relato Leandro na 0.2.9; acumulando sem publicar): o seletor Normal/Rede/Hardware/Total aparecia duplicado no topo da tela principal das Configurações e dentro de Otimização, e na TCL nenhum modo selecionava — causa: TV fraca somava `weakTv` no efetivo e desabilitava chips e interruptores, seleção decorativa (e Rede/Hardware/Total acendiam juntos). Correção: seletor removido da tela principal, mora só em Otimização; um modo selecionado por vez nos chips (combinar continua nos interruptores, agora também habilitados), com `TvFocusFrame` pro foco do controle; efetivo é a escolha salva, sem soma escondida. Contenção preservada como padrão, não trava: sem escolha salva no perfil, TV fraca medida nasce no Total uma vez quando a RAM real chega (`applyWeakTvEconomyDefault` em `refreshDeviceMemory`, `economyChoiceSaved` distingue Normal salvo de nunca escolheu); escolha explícita — inclusive Normal na TCL — nunca é sobrescrita, com recomendação do Total escrita embaixo. Testes: `settings_cards_017_test` (principal sem seletor, Otimização seleciona os quatro modos na TV fraca) e `performance_mode_test` (padrão Total sem escolha, Normal explícito respeitado). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: TCL do Leandro em Configurações → Sistema → Otimização trocando de modo pelo controle.
- Continuar assistindo sem filme Assistido vazando (26/12/2026, print Leandro celular; acumulando sem publicar): a fileira encheu de filmes marcados Assistido (A Chegada, O Senhor dos Anéis etc.). Causa: `SimklApi.history()` incluía de propósito filme `completed` ("últimos assistidos"), então a biblioteca inteira de filmes concluídos entrava no Continuar. Correção: entra só status Assistindo ou progresso local retomável (`belongsInContinueWatching`/`isResumableProgress` em `simkl.dart` — ≥30s e antes dos 95% da duração/runtime; reassistindo um Assistido no meio volta pelo progresso, filme começado em Quero assistir entra, progresso no finzinho não). Progresso lido só do perfil ativo (prefixo igual ao de `PlaybackProgress`; antes o carimbo de horário casava progresso de outro perfil). Histórico de assistidos (`historyEntries`) intacto. Testes: `continue_watching_order_test` (regra pura + history com Assistido fora, começado/reassistindo/Assistindo dentro, outro perfil fora) e `widget_test` atualizado (Filme Visto fora da fileira, dentro da biblioteca). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: celular do Leandro na Home, Continuar só com o que está no meio.
- Ajuste da tolerância do voltar-reflexo (27/12/2026, Leandro; acumulando sem publicar): janela pós-HUD automático reduzida de 3s pra **2s** (`HudAutoHideBackReflex.window`). A tolerância é só do HUD que some sozinho pelo timer; esconder pelo voltar manual não arma nada e o segundo voltar fecha sempre, mesmo logo em seguida — dois voltares manuais são desejo de sair. Testes atualizados (1,9s tolera, 2,1s não) em `player_shortcuts_test` e guarda de fonte em `player_tv_hud_020_test`.
- Leva fechada pelo Leandro 27/12/2026: publicar **0.2.10-instavel** (0.2.10+2100), changelog docs/changelog-0.2.10.md sem figurinhas, com as 5 modificações pós-0.2.9 (foco HUD recuperado/visível, foco nasce no play/pause, tolerância do voltar-reflexo de 2s só pós-HUD automático, economia só em Otimização selecionável na TV, Continuar sem filme Assistido). Player não declarado corrigido: prova na TCL desta build (foco andando, voltar oculta/sai, 1080p fonte segura).
- Anel de foco oculto por padrão + timeout (27/12/2026, print Leandro celular Descobrir; acumulando sem publicar): chip Filmes ganhava oval branco maior que o botão no toque — causa dupla: condição antiga (layout != celular + navigationMode traditional) vazava no layout automático do celular/PC, e a moldura envolvia caixa de 48 em volta de chip visual ~36. Regra nova em todo aparelho (`focusRingKeyboardNotifier`/`showFocusRing` em settings.dart, `FocusRingInputTracker` na raiz): oculto por padrão, tecla de navegação/controle mostra por 5s renovando a cada tecla (inclusive repetição), toque/mouse apagam na hora — inclusive mouse na TV. Vale pra moldura, anel global, navegação, card, episódio, menu ancorado, tema (borda/overlay/focusColor), HUD/timeline/diálogos do player. Chip de filtro virou `PoteChoiceChip`: caixa de alvo 48 TV/40 fora, moldura pintando só o retângulo exato do chip. Teste novo focus_ring_modality_test (automático sem anel, tecla acende no retângulo exato, toque apaga, timeout apaga, TV idem, tema só com teclado); testes antigos de foco TV marcam a janela pós-tecla. Analyze limpo nos tocados; prova final: celular tocando nos filtros sem oval, PC mouse idem, TCL seta mostra e some em 5s parado.
- Salvar local sempre, nuvem que falha pula (27/12/2026, prints Leandro celular anime em breve; acumulando sem publicar): adicionar título que o Simkl ainda não reconhece lançava "O Simkl não reconheceu este título" ANTES de gravar o Local — nada salvava e AniList nem era tentado. Causa: `_writeSync` relançava erro permanente e todas as escritas subiam pra nuvem antes do `_afterWrite`. Correção em `simkl.dart`: Local grava primeiro em status/episódio(s)/filme/remover/nota; `_writeSync` nunca lança — qualquer falha (not_found, cota, rede, sessão, recusa) entra na fila persistida de pendentes e os outros destinos seguem; flush guarda o título sem par e pula pra próxima alteração (não trava a fila nem descarta), cota/rede/sessão continuam pausando; quando o título entrar no Simkl/servidor voltar/atualização corrigir, a mesma edição sobe no próximo flush. Conteúdo de extensão sem ponte nenhuma já salvava só Local e continua. Testes: `pending_sync_test` (not_found salva local + fila + pareia depois; sem par não trava o resto) e `auth_queue_cache_fixes_test` (not_found guarda). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: celular do Leandro adicionando o anime em breve — salva, sem erro barrando.
- Status rápido radial segurar-e-arrastar (27/12/2026, ideia Leandro; acumulando sem publicar): segurar o card dos carrosséis/grade (`PosterCard`) ou o Adicionar/status do Detalhe (pílula celular/TV e ícone PC) abre radial em volta do dedo/mouse com Quero assistir/Assistindo/Assistido/Em pausa/Abandonado (+ Remover quando já está na lista), arrastar aponta com destaque e nome no centro, soltar aplica na hora (Local primeiro, destinos depois; Assistido em série pelo Detalhe marca episódios pelo rascunho do popup), soltar no centro cancela. Clique/toque normal intacto (card abre, Adicionar abre popup completo de rastreio). Menu ancorado acessível mantido: botão direito do mouse e tecla de opções do controle/TV abrem a lista de sempre (card: Abrir e assistir/status/remover; Detalhe: status/remover), sem depender de arrastar. Peça única `RadialStatusHold` + `applyMediaStatusChoice` em main.dart; relacionados do Detalhe seguem no menu ancorado ao segurar. Testes em tracking_popup_023 (radial no Adicionar aplicando, cancelar no centro e aplicar no card, botão direito PC no menu, clique normal no popup) verdes local e analyze limpo nos tocados. Prova final: celular do Leandro segurando card da Home e Adicionar, TCL pela tecla de opções.
- Radial: bolinha expande em pílula (27/12/2026, ideia Leandro com print Pinterest; acumulando sem publicar): bolinhas do radial só com ícone (status atual em primaryContainer); a apontada expande em pílula 196×56 pro lado livre (longe do centro; topo/base pro lado com mais tela, clamp na borda), nome+ícone na ponta longe do dedo e ponta seca de uma bolinha sob o dedo — nada escondido embaixo dele, nome sai do centro (centro só diz onde cancela). Animação 130ms de posição/largura. Teste em tracking_popup_023 atualizado: nenhum nome antes de apontar, pílula larga e centro do nome a >40px do dedo. Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: celular do Leandro segurando card/Adicionar e arrastando entre as bolinhas.
- Radial captura o gesto, carrossel não arrasta (27/12/2026, Leandro; acumulando sem publicar): segurar card de carrossel e arrastar pro lado podia, em tese, arrastar junto o carrossel embaixo do radial. Conferido no código e provado em teste novo com carrossel horizontal de verdade (`tracking_popup_023_test`, "card em carrossel: radial captura o arrastar"): o long-press vence a arena de gestos, o Scrollable é rejeitado e o offset fica em 0 durante e depois do arrastar; soltar no centro/sem arrastar cancela sem aplicar (já era o comportamento, agora com regressão cobrindo). Comentário do `RadialStatusHold` registra a regra. Prova final: celular do Leandro segurando card da Home e arrastando.
- Voltar do Detalhe caía em Descobrir preto sem navegação (27/12/2026, foto Leandro TCL 0.2.10; acumulando sem publicar): corpo do Shell preto com navegação viva — caixa preta da casa (catálogo desmontado atrás do Detalhe/player na TV fraca) sem garantia de saída e foco morando no card desmontado, caindo no escopo vazio com setas mortas. Correção estrutural: corpo preto só com rota acima do Shell (`shellHouseBlackBody` + `routeStackObserver`/`routeStackTick` no MaterialApp; Shell no topo mostra o catálogo mesmo com flag da casa vazada), contador do Detalhe com dono (`_houseCounted`: soma/tirar uma vez, capacidade relida não vaza nem rouba contagem) e pouso de foco na navegação da aba quando o conteúdo volta sem controle focado. Teste novo shell_house_black_return_test (invariante, contador equilibrado com capacidade mudando no meio, guardas de fonte). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: TCL do Leandro Descobrir → filme → voltar, grade visível e setas andando.
- Hipótese do Leandro confirmada no código (27/12/2026): dock do Detalhe funciona porque troca a aba (`shellTabNotifier`, Shell reconstrói/remonta a página) e faz `popUntil` até a primeira rota, com foco vivo na navegação; voltar só faz pop e dependia da flag da casa zerar no dispose e do foco do card desmontado. A correção acumulada cobre os dois caminhos: `routeStackObserver` reconstrói o corpo no pop, Shell no topo nunca fica preto mesmo com flag vazada, e o foco pousa na navegação da aba ao voltar. Prova continua sendo a TCL na próxima build.
- Continuar assistindo sem série/anime terminado (27/12/2026, foto Leandro TCL: fileira com 210 itens e séries já terminadas; acumulando sem publicar): só Assistindo com episódio esperando ou progresso retomável de título não concluído. Assistido nunca entra (nem reassistindo — revoga a exceção de 26/12); série/anime que o Simkl mantém em Assistindo mas sem próximo episódio (terminado/em dia) sai pelas contagens da entrada do all-items (`watched_episodes_count`/`total_episodes_count`/`not_aired_episodes_count`/`next_to_watch` em `parseLibraryBucket`, campos novos `watchedEpisodeCount`/`unairedEpisodeCount`/`hasNextEpisode` no `MediaItem`, dado pessoal fora da base local) ou pela contagem local de episódios marcados; progresso salvo de episódio já assistido não conta como retomável. Cópia salva antiga relê a biblioteca inteira uma vez (marca `_episodeCounts` no snapshot) pra trazer as contagens. Sem contagem conhecida, Assistindo continua entrando. Testes em continue_watching_order_test (regra, parse das contagens, history sem Assistido). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: TCL/celular do Leandro, Continuar só com o que tem episódio esperando.
- Minha Lista/Todos por adicionado/editado recente (27/12/2026, Leandro; acumulando sem publicar): "Atualizado recentemente" era só último assistido e título recém-adicionado não subia. Novo carimbo `libraryAt` no `MediaItem` (mais recente entre `added_at`/`last_watched_at` do Simkl e `updatedAt` da edição local, fusão fica com o maior, fora da base local) e `compareLibraryRecent` na ordenação; Minha Lista já nasce nessa ordem com status Todos, demais status idem. Edição só de status feita em outro aparelho pode não trazer carimbo novo do Simkl (a entrada não tem updated_at) — sobe quando assistir/adicionar ou editar neste aparelho. Teste em continue_watching_order_test (adicionado > editado > assistido antigo > sem carimbo; added_at vira libraryAt no parse). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: celular/TCL do Leandro adicionando um título e vendo ele no topo da Minha Lista.
- Hero da Home largo cortava o topo do outdoor (27/12/2026, prints Leandro PC 0.2.8 estreito × largo; acumulando sem publicar): altura fixa 340 em janela larga = faixa ~3,8:1 sobre arte 16:9, `cover` centrado mostrava a fatia do meio e cortava as cabeças; no estreito a proporção menor mostrava o topo. Correção sem faixa/letterbox: altura do hero proporcional à largura no largo (`homeBannerHeight`, PC 32% da largura entre 340–480, TV 27% entre 300–360, celular 300) e foco do recorte ancorado no topo conforme a proporção (`homeBannerAlignment`, -0,35 estreito até -0,85 bem largo), onde moram os rostos — a base cortada é a parte que o degradê do texto já dissolve. Vale carrossel, convite Simkl/TMDB e banner (mesma altura, PageView consistente) e os três caminhos de imagem (rede, teste, adulto borrado). Teste em visual_home_banner (altura/foco por largura + Image ancorada no topo no 1920). Prova final: PC do Leandro largo e estreito no hero.
- Botão de rastreio com ícone do status atual (27/12/2026, prints Leandro PC: popup Assistindo × botão só-ícone com marcador genérico; acumulando sem publicar): não é problema, é a leitura certa — marcador cheio não distinguia Assistindo de Abandonado. Todas as superfícies do Detalhe usam `trackingStatusIcon(_listStatus, selected:)` da biblioteca única: botão só-ícone do PC sob o pôster, pílula expansível da TV e salvar do cabeçalho (3 colunas, AppBar celular/TV e linha do voltar no PC); fora da lista, marcador vazio. A pílula com rótulo já fazia isso. Tooltip/semântica já nomeavam o status e continuam. Teste em tracking_popup_023 (mapa de ícones + botão PC Assistindo com play, sem marcador). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC/TV/celular do Leandro no Detalhe de título Assistindo e de título fora da lista.
- Capa adulta borrada sem véu branco (27/12/2026, print Leandro PC tema claro; acumulando sem publicar): com adulto + borrar capas ligados, o card virava sobreposição branca sem dar pra saber a capa. Causa: `adultCoverFallback` punha a arte em opacidade 0,16 sobre fundo `raised` claro + scrim do tema por cima — no tema claro isso lava tudo de branco; borrão de verdade já vinha do decode minúsculo (24px) esticado. Correção: arte em opacidade cheia (cores lá, ilegíveis), sem caixa de cor nem scrim sobre a capa inteira; olho cortado mantido, agora num círculo pequeno de scrim só atrás do ícone pra ler sobre qualquer arte. Vale card e banner da Home (únicos chamadores). Teste em theme_tokens_0116 atualizado (sem Opacity, único ColoredBox é a capa, ícone presente, tema claro). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro no tema claro com borrar capas ligado.
- Padrão seguro de conteúdo adulto (27/12/2026, print Leandro PC; acumulando sem publicar): mostrar conteúdo adulto continua desligado de fábrica (`hideAdult` do perfil), enquanto borrar capas e nunca registrar adulto automaticamente nascem ligados. Migração por chave ausente em `settings.dart`: perfil antigo que nunca escolheu ganha as duas proteções ao carregar; `false` já persistido é escolha explícita e não é religado por cima. Teste em `privacy_adult_test` cobre padrão novo, perfil antigo sem `hideAdult`, migração sem chaves e respeito aos dois desligamentos salvos. Prova final: PC/celular do Leandro em Configurações → Privacidade e conteúdo adulto, ligando Mostrar e vendo as duas proteções já ativas num perfil sem escolha anterior.
- Histórico vira aba + lançamentos recentes (27/12/2026, Leandro, referência Tachiyomi; acumulando sem publicar): o histórico era ícone solto na Minha Lista (ele só viu depois) e linhas com capa 44×66. Agora é aba própria em Abas visíveis (quem tinha todas as antigas ganha a nova; quem escondeu alguma liga na mão; Configurações passa ao índice 6) e o ícone saiu da Minha Lista. Página redesenhada em card com capa pôster maior (76×114, TV 88×132) e duas seções: Histórico e Lançamentos recentes (episódios/filmes do que acompanha que saíram nos últimos 30 dias, calendário pessoal CDN 0 cota mês atual+anterior, sem repetir). Opção Agrupar por mídia (nasce ligada): registros da mesma mídia viram um card com "N registros · último ..." e botão que lista os episódios dentro; desligar volta às linhas; apagar o grupo apaga os registros locais dele, sem desmarcar assistido. Aba embutida preguiçosa (só busca ao ativar/voltar). Testes em history_test (agrupamento em ordem, janela de 30 dias sem futuro/repetido, aba/rótulo/índice). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC/TV/celular do Leandro na aba Histórico agrupando e nos lançamentos recentes.
- Aba Histórico renomeada **Atividade** (27/12/2026, Leandro; acumulando sem publicar): nome aprovado por ele pra aba que junta histórico + lançamentos recentes. Dock (`shellDestinations`), rótulo em Abas visíveis (`AppTab.historico.label`) e título da página viram Atividade; a seção interna continua "Histórico" ao lado de "Lançamentos recentes", e o nome interno `historico` fica pra não quebrar abas visíveis já salvas nos perfis. Teste em history_test atualizado. Prova final: dock e Configurações → Abas visíveis mostrando Atividade.
- Atividade: card de dois quadradinhos + grupo expandindo com separadores (27/12/2026, Leandro; acumulando sem publicar): o card não precisa ser o card grande da Minha Lista — tamanho ideal é o equivalente a uns dois quadradinhos do histórico antigo, com espaço pra série e data. Pôster desceu de 76×114 pra 72×108 (TV 80×120; card ~132 de altura) em Histórico e Lançamentos recentes. Agrupado, uma linha única ("Ver os N episódios", largura inteira do card, alvo 40/48 TV) expande abaixo do título: cada episódio em sua linha com a data/hora à direita e um separador (Divider) entre eles; recolher volta à linha única. Detalhe do card passou a ocupar a largura inteira abaixo do cabeçalho pôster+título. Teste de widget novo em history_test (pôster 72×108, recolhido sem episódios, expandido com 3 episódios+datas e 2 separadores, título acima da lista, recolher limpa) verde local e analyze limpo nos tocados. Prova final: PC/celular/TV do Leandro na Atividade agrupando uma série.
- Card compacto: degradê recortado no raio inferior da capa (27/12/2026, Leandro; acumulando sem publicar): a capa tinha borda arredondada em cima, mas o degradê do título dentro da capa (card compacto) vazava ponta quadrada nos dois cantos inferiores — só o pôster tinha ClipRRect, o degradê era um Container quadrado por cima. Correção estrutural em main.dart: recorte único (ClipRRect `poster-clip`, raio geoRadius(10)) na pilha inteira da capa, substituindo o recorte interno do pôster (sem custo extra de clip na TV fraca) — pôster, degradê do título, selos e barrinha de progresso respeitam o mesmo raio. Teste de guarda em leva_017_test (clip com o raio da capa e título dentro dele). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro no tema claro, card compacto, cantos inferiores seguindo a curva da capa.
- Hero largo: arte encaixada na altura com laterais borradas (27/12/2026, Leandro; acumulando sem publicar): em vez de só expandir um pouco e seguir cortando o topo no formato largo, a arte agora encaixa inteira na altura do hero (contain centrado) quando a faixa passa de 2,4:1, e as laterais são a própria arte repetida e borrada (borrão médio-forte). Custo avaliado pra TV fraca: nada de blur real/shader em tela cheia — o fundo é decode minúsculo de 48px esticado (PoteBlur.tinyDecodeWidth, mesmo truque da capa adulta), uma decodificação pequena + uma camada; arte principal encaixada decodifica 960 fora do desempenho (512 no desempenho/TV). Estreito/celular intacto: cover ancorado no topo, sem camada extra. Capa adulta borrada segue borrada nos dois planos. Teste visual_home_banner atualizado (largo: fundo borrado + contain; estreito: cover único ancorado). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC largo e TCL do Leandro — arte inteira sem corte de topo, laterais borradas da própria arte, sem engasgo na troca de foco.
- Hero vira carrossel infinito com laterais (27/12/2026, Leandro, referência de leitor de quadrinhos + exemplo Gemini como régua de gosto; acumulando sem publicar): no largo, o card central nasce no formato da arte 16:9 (`homeBannerViewportFraction`, altura × 16/9 + respiro, piso 0,44 ultrawide/teto 0,86) em vez de esticar pela janela e cortar o topo; anterior/próximo aparecem dos lados menores (escala 0,90) e escurecidos (véu preto 42% recortado no raio), só com a imagem — degradê/título/botões somem conforme o card sai do centro. Clicar/tocar num lateral traz ele pra frente (semântica "Mostrar próximo/anterior destaque: título", foco próprio no PC); arrastar e timer seguem, timer não gira sob foco/hover/toque e cada card ganha os 6s inteiros. Infinito nos dois sentidos (páginas virtuais, pontinhos pela página lógica): depois do último volta o primeiro rolando pra frente, antes do primeiro vem o último pra trás; convites Simkl/TMDB giram junto no mesmo molde. Estreito abaixo de 720 (celular ou PC redimensionado) e card único seguem tela cheia, sem lateral espremido. TV: carrossel inteiro continua uma parada de foco, ←/→ gira sem ponta (sair é ↑ navegação/↓ fileira), OK abre o central, moldura de foco colada só no card central (`litOverride`/`suppressGlobalFocus` no TvFocusFrame, sem segunda borda global ao redor dos três). Decode pelo tamanho do card (960, 1280 só card bem largo, 512 desempenho); lateral usa o mesmo decode pra não recarregar ao vir pra frente; laterais borradas dentro do card só restam no ultrawide. Testes: visual_home_banner (fração largo/estreito/único, escala/sombra, centro 16:9, lateral sem conteúdo clicável, volta infinita pelos dois lados, golden banner-carousel-laterais-1280 olhado; goldens banner-home-027 regenerados e olhados em 1920/1280/400, inset da ilha corrigido no harness), tv_bugs_2112 (setas giram infinito, moldura no central), hero_borda_unica_021, leva_0056 (rotação com convites), focus_ring_modality/focus_tv_020 — verdes locais, analyze limpo nos tocados. Prova final: PC largo/estreito e TCL do Leandro girando o hero e clicando nos laterais.
- Detalhe PC: voltar alinhado ao perfil, bandeira da direita fora (27/12/2026, print Leandro; acumulando sem publicar): o voltar discreto saiu de baixo do perfil pra ao lado dele, centro na mesma linha da ilha (alvo 40, respiro 8 da ilha de 44), e o bloco esquerdo inteiro (capa, botões abaixo do Assistir e pill do próximo) desceu junto um respiro — pôster em 136, um respiro abaixo do topo do título (120), tamanho calculado pelo topo descido pra janela baixa encolher em vez de estourar; sem 3 colunas o bloco desce igual (118). A bandeira/status do lado direito (cabeçalho de episódios e canto do filme) foi removida por duplicar o status que já mora abaixo do Assistir; compartilhar ficou sozinho no lado direito, ao lado e na mesma linha da ilha de Configurações. Celular/TV mantêm salvar na AppBar. Testes: detail_redesign_0116 (geometria voltar/compartilhar/pôster, bandeira ausente no PC e presente no celular) e nav_settings_023 (ilhas sem cobrir voltar/compartilhar em toda posição, sem bandeira). Sem Flutter nesta VM: analyze/teste e goldens detalhe-redesenho 1920/1280 rodam/regeneram na CI da próxima publicação. Prova final: PC do Leandro no Detalhe de série e filme, voltar na linha do perfil, compartilhar na linha da engrenagem, bloco esquerdo descido junto.
- Leva fechada pelo Leandro 27/12/2026: publicar **0.2.11-instavel** (0.2.11+2110), changelog docs/changelog-0.2.11.md sem figurinhas, com as 19 modificações pós-0.2.10 listadas acima (foco por modalidade, local primeiro, radial, voltar preto, Continuar/Minha Lista, hero, ícone de status, adulto, Atividade, card compacto, alinhamento do Detalhe). Player não declarado corrigido: prova na TCL desta build.
- Atividade: título e chips fora da dock flutuante (27/12/2026, print Leandro PC 0.2.11; acumulando sem publicar): a aba nova nasceu sem consumir o inset dinâmico que o NavShell publica no MediaQuery — "Atividade" ficava atrás da ilha do perfil e os chips Histórico/Lançamentos/Agrupar sob a dock. Correção no molde do ContentPageHeader: embutida no Shell, a página soma inset.top/left/right ao padding do cabeçalho fixo (título, limpar, chips descem juntos; lista rolável segue tela cheia por baixo); fora do Shell a AppBar já cuida do topo e nada soma. Teste novo em history_test (embutida com padding top 52: título abaixo da faixa da dock e chips abaixo do título). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC do Leandro na Atividade com dock no topo — título inteiro visível e chips clicáveis sem a ilha por cima.
- Hero da TV sem laterais borradas, cards vizinhos sempre (27/12/2026, foto Leandro TCL 0.2.11; acumulando sem publicar): na TV o outdoor voltou com a arte encaixada no meio e as laterais borradas, sem card vizinho — ele achou que esse desenho tinha sido descartado, e foi. Causa: economia de rede/Total limitava o banner a 1 destaque; com um card só a fração do trilho vira tela cheia (proporção >2,4:1) e o fundo borrado de ultrawide assumia. Correção em três frentes: na TV a economia mantém no mínimo 3 destaques (centro + anterior + próximo, títulos já carregados nas listas em alta, sem chamada nova; fora da TV segue 1), a fração do trilho na TV abre os laterais em qualquer largura lógica com 2+ destaques, e `HomeBanner` nunca desenha laterais borradas no layout TV (card único restante cobre ancorado no topo). Lista de cortes da economia de rede atualizada pra dizer isso. Testes: performance_mode (TV em Rede = 3 destaques), visual_home_banner (fração TV abaixo de 720 com laterais) e tv_bugs_2112 (sem `home-banner-blurred-sides`, véus dos vizinhos presentes, centro 16:9). Prova final: TCL do Leandro na Home em economia Total — card central 16:9 com vizinhos menores/escuros dos lados, setas girando.
- Atividade na TV: uma parada por card, OK expande, segurar exclui, borda exata (27/12/2026, foto Leandro TCL 0.2.11; acumulando sem publicar): a navegação parava no card, na lixeira e no "Ver os episódios" — três paradas num card só — e a borda de foco sobrava abaixo do painel. Causa da borda: o respiro de baixo morava dentro do InkWell focado e o raio declarado era geoRadius(16), diferente do radii.panel do PotePanel. Correção: `_activityShell` único pros três tipos de card (agrupado, linha, lançamento) com respiro fora da moldura, TvFocusFrame no retângulo/raio exatos do painel sem escala; lixeira e linha de expandir fora da travessia (ExcludeFocus, clicáveis no toque/mouse); OK/clique no grupo expande e recolhe (grupo de um registro abre a mídia), segurar/tecla de opções/botão direito abre menu Abrir mídia/Excluir do histórico com confirmação ao excluir. Teste novo em history_test (TV 1280×720: Tab chega no card sem parar nos botões internos, ↓ vai direto ao próximo card, OK expande/recolhe, segurar abre o menu e excluir pede confirmação, moldura = retângulo do PotePanel com exactRadius radii.panel e sem escala) verde local (8 testes) e analyze limpo no main. Prova final: TCL do Leandro na Atividade descendo pelos cards, OK expandindo e segurar excluindo, borda colada no card.
- Botões na proporção da dock em toda a interface (27/12/2026, foto Leandro TCL Meu calendário; acumulando sem publicar): dock aprovada mede 36 de altura, ícone 18, texto 14 e respiro horizontal curto, mas calendário/Detalhe herdavam 48 + padding TV maior (chip vertical 16) e pareciam gigantes. Régua única em `PoteSpace`/`AppSettings.theme`: `controlHeight` 48→36, botão/chip TV com mesmo padding do resto (horizontal 12; chip fecha 36 desenhados), ícone 18 e texto 14 nos temas Filled/Elevated/Outlined/Text/Segmented/IconButton, tap target shrinkWrap sem reserva invisível de 48. Chips crus do calendário (Todos/Quero assistir/Assistindo, Minha lista, Semana/Mês) e temporada do Detalhe explícitos no mesmo molde; ações expansíveis do Detalhe TV, stepper de episódios, voltar/compartilhar do topo em 36×36/ícone 18. Celular mantém alvo de dedo 40 fora da TV. Testes atualizados e verdes local: design_system_onda2, detail_tv_focus_020, validator_fixes_020, calendar_channels (36 testes), analyze limpo nos tocados. Prova final: TCL do Leandro no Meu calendário e Detalhe comparando botões com a dock.
- Design system vira mural de componentes únicos + foco exato (27/12/2026, Leandro, lógica de componentes do Figma; acumulando sem publicar): tokens já existiam, mas chip/foco/card selecionável nasciam copiados em cada tela, com objeto por cima tentando imitar o padrão — daí borda desalinhada/apertada e, em Aparência com Preto AMOLED selecionado, curva passando sobre o texto ao mexer na escala. Mural canônico em `settings/design_system.dart`: `PoteControlMetrics`, `PoteFocusPainter`/`PoteExactFocus` (véu+borda interna no retângulo/raio exatos do componente, sem escala nem retângulo medido de outro elemento), `PoteChoiceChip` (alvo pode ser maior, pintura só no chip desenhado), `PoteSelectableCard` (fundo/borda/InkWell/foco num raio só, altura mínima que cresce com a escala e respiro vertical acompanhando a curva) e `PoteDesignMural` com amostras vivas pra teste/golden, fora da navegação. `TvFocusFrame`/`FocusBorderInkWell` delegam a pintura ao mural e perderam a escala de foco; overlay global reconhece as peças e não pinta segunda borda. Migração completa de Aparência: paleta/AMOLED (fileira cresce com a escala de texto), geometria, modelo de navegação, modelo de card, estilo/visibilidade da barra; chip de filtro local removido em favor do mural. Regra registrada em `docs/design-system.md`: tela nova/tocada usa peça do mural, controle cru só quando o tema é a peça canônica ou com motivo; resto migra ao ser tocado, sem reescrever o app inteiro. Teste novo `design_mural_test` (peças do mural, foco AMOLED exato sem AnimatedScale e texto fora da curva, card crescendo em 150%, foco do chip só no chip). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: TCL/PC do Leandro em Aparência com AMOLED selecionado e escala menor/maior — borda colada no card, texto legível, navegação sem objeto torto por cima.
- Continuar assistindo por atividade recente + episódio novo em destaque (27/12/2026, Leandro; acumulando sem publicar): a fileira tinha muitos Assistindo antigos e a ordem era só `lastWatchedAt` — sem carimbo, a ordenação não-estável do Dart deixava os velhos em ordem arbitrária, e episódio que acabava de sair não mexia na posição. Nova atividade em `simkl.dart` (`continueWatchingActivityAt`/`compareContinueWatchingActivity`): vale o instante mais recente entre último assistido, progresso retomável salvo e histórico local, ou lançamento de episódio depois disso (`lastAired` preservado no parse do all-items, `airDate` já lançado e data guardada do calendário pessoal); lançamento antigo/futuro não inventa atividade. Só adicionado/editado continua abaixo de quem tem atividade (regra de 23/12 preservada), mas entre os sem atividade o adicionado/editado recente vem primeiro, com desempate determinístico por título/tipo/id. Calendário pessoal (semana/mês, CDN público 0 cota) guarda em SharedPreferences por perfil só a data do lançamento mais recente de cada título acompanhado (45 dias, teto 500, chave `continue_release_dates`); a Home fora da economia de rede confere o calendário da semana com espera máxima de 3s (cache CDN 6h, falha/lentidão não segura a tela e o que chegar ordena na próxima abertura), e em economia usa a data já guardada sem baixar nada. Testes em `continue_watching_order_test` (atividade com episódio novo/antigo/futuro, progresso/histórico local, ordem completa, `last_aired` no parse, `history()` destacando série com lançamento guardado) e `auth_queue_cache_fixes_test` (calendário pessoal guardando a data). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: Home do Leandro — série assistida há dias com episódio novo na frente dos animes assistidos depois dela, e Assistindo antigos atrás dos recentes.
- Hero da TV gira na otimização, sem outdoor fixo (27/12/2026, Leandro TCL; acumulando sem publicar): além de a economia limitar a 1 destaque na 0.2.11 (corrigido acima pra 3 com laterais), o timer do carrossel desligava inteiro com `performanceMode` (economia de hardware/Total) — mesmo com os três cards, o hero ficava parado num só e não pulava pra nenhum outro. Correção: `homeBannerAutoRotateInterval` em main.dart — Normal gira a cada 6s, otimização fora da TV segue sem giro automático, e na TV gira devagar a cada 10s (sem chamada nova, pausando sob foco/hover/toque e fora da Home como sempre; ←/→ manual infinito intacto). Listas de cortes de Rede/Hardware dizem isso. Testes: performance_mode (intervalo por modo/aparelho) e tv_bugs_2112 novo (TV em Total: parado aos 9s, gira aos 10s, sem laterais borradas e com véus dos vizinhos). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: TCL do Leandro na Home em economia Total — hero com laterais girando sozinho devagar e pelas setas.
- Radial redesenhado: arco superior + nome longe da mão (27/12/2026, prints Leandro celular; acumulando sem publicar): a pílula expansível punha o nome sob a ponta e o corpo do dedo (polegar cobre o quadrante da mão inteira, não só a ponta) e bolinhas moravam atrás do dedo. Agora as opções vivem só em arco na metade de cima (-160° a -20°, esquerda pra direita, nenhuma embaixo), bolinha só com ícone que cresce ao apontar, e o nome mora em pílula separada acima do arco deslocada pro lado oposto da mão — pressão na metade esquerda é polegar esquerdo (corpo cobre o sudoeste, nome no nordeste), na direita o contrário, como o Pinterest separa o nome. Direção do arrastar sai do ponto real de pressão (centro visual grampeado não desvia a escolha); voltar ao centro ou descer rumo à mão desmarca e soltar cancela. Teste novo em tracking_popup_023 (pressão esquerda/direita: nome acima e no lado oposto, bolinhas todas acima do dedo, descer cancela) e testes do radial atualizados pro arco. Analyze limpo nos tocados e testes do radial verdes local (arquivo tem 1 falha vizinha pré-existente do dot de nota no celular, fora do radial); import de ValueListenable que faltava no design_system entrou pra compilar. Prova final: celular do Leandro segurando card com cada polegar e arrastando entre as opções, nome sempre legível.
- Título localizado já no carrossel do Detalhe (28/12/2026, prints Leandro celular; acumulando sem publicar): Recomendados mostrava "Spice Up Our Love" e só ao abrir virava "Amor Apimentado" — o enriquecimento de título localizado rodava pro item aberto e pra busca, nunca pros Relacionados/Recomendados/Similares. Agora os três carrosséis localizam antes de abrir: duplicado Simkl×TMDB vira um card só absorvendo o nome localizado do TMDB (mescla reconhece a ponte de id entre fontes, inclusive Simkl anime × TMDB tv), versão já conhecida na base local entrega nome/ponte sem rede, item do Simkl sem id TMDB resolve pela ponte IMDb→TMDB (cacheada) e o resto usa a consulta leve de título localizado em lotes com cache; o que localizou entra na base pra próxima visita. Sem ponte nenhuma fica o nome do Simkl (parear por busca parecida erraria a obra). Economia de rede não chama: carrossel fica com o nome do Simkl, mesma regra da fileira da Home. Testes novos: leva_0053 (duplicado absorve localizado, mantém simklId/usersPercent) e local_hybrid (recomendado com ponte TMDB, similar só com IMDb e sem ponte intacto). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: celular do Leandro num Detalhe com recomendados em inglês — nome localizado já no carrossel, igual ao abrir.
- Leva fechada pelo Leandro 28/12/2026: publicar **0.2.12-instavel** (0.2.12+2120), changelog docs/changelog-0.2.12.md sem figurinhas, com as 9 modificações pós-0.2.11 listadas acima (Atividade fora da dock e uma parada por card na TV, hero da TV com laterais e girando na otimização, botões na régua da dock, mural de componentes com foco exato, Continuar por atividade recente, radial em arco longe da mão, título localizado já no carrossel do Detalhe). Player não declarado corrigido: prova na TCL desta build.
- CI 180 verde (28/12/2026, 9m3s, 3 artifacts) no commit da leva 0.2.12; publicação autorizada pelo Leandro na sequência.
- Título localizado na Atividade e no calendário (28/12/2026, prints Leandro PC; acumulando sem publicar): Atividade mostrava "Destined With You" e o Meu calendário "Nine to Six", e só ao abrir viravam "Nosso Destino"/"Nove às Seis" — a localização dos carrosséis do Detalhe não alcançava essas duas páginas. A localização virou peça única (`localizeMediaTitles`/`localizeMediaTitlesDeduped` em main.dart: base local conhecida primeiro, ponte IMDb→TMDB, consulta leve cacheada em lotes; repetição da mesma mídia consulta uma vez e cada ocorrência mantém data/episódio). Atividade (histórico + lançamentos recentes) e calendário (semana/mês, pessoal e Anime da semana) localizam atrás da tela já aberta, sem segurar a abertura e com geração pra carga velha não sobrescrever recarga. Economia de rede só usa a base local, sem chamada nova — mesma regra da Home/carrosséis. Sem ponte nenhuma fica o nome do Simkl. Teste novo em local_hybrid (repetição na Atividade/calendário, ponte IMDb, data/episódio intactos, 3 consultas). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC do Leandro na Atividade e no Meu calendário — nome já localizado, igual ao abrir.
- Ícone próprio por formato de tela do player (28/12/2026, prints/pedido Leandro PC; acumulando sem publicar): o botão da barra mostrava sempre o mesmo `Icons.aspect_ratio` e os chips do painel eram só texto, sem dizer qual formato estava em uso. Material não tem glifo pra 4:3 nem 21:9, então o desenho é nosso (`PlayerAspectModeIcon`/`playerAspectIconRect` em player.dart, CustomPaint sem pacote novo): Caber = vídeo menor dentro da moldura com faixas, Preencher = moldura cheia com marcas de corte nos cantos, Esticar = moldura cheia com seta de puxar pros lados, 16:9/4:3/21:9 = retângulo na razão exata com play dentro (alturas distintas, não um retângulo genérico). O botão da barra agora mostra o ícone do modo atual e a legenda nomeia os dois ("Formato de tela: Caber"), cada chip do painel ganhou o ícone do seu modo e o aviso rápido ao trocar usa o mesmo desenho. Teste novo em leva_0052 (proporção exata de cada retângulo, Caber menor que a moldura, escala 20→40 e um ícone renderizável por modo). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/TV do Leandro no player trocando de formato e reconhecendo o modo pelo botão sem abrir o painel.
- Borrão da capa adulta sem quadriculado (28/12/2026, print Leandro PC grade de OVAs; acumulando sem publicar): não era impressão — além do borrão havia um filtro quadriculado. Causa: o borrão vem de decodificar a capa em 24px (`PoteBlur.adultDecodeWidth`) e esticar, mas a amostragem simples (`FilterQuality.low`, padrão do `Image`) desenhava cada pixel do decode minúsculo como um quadradinho visível sobre o borrão. Correção sem shader por capa (grade cheia na TV fraca continua barata): token único `PoteBlur.tinyFilterQuality = FilterQuality.high` (bicúbica dissolve a transição entre pixels vizinhos e o borrão fica liso) aplicado na capa adulta do card (`LocalPoster` ganhou `filterQuality`, padrão simples intacto pras capas normais), na capa adulta do banner da Home e nas laterais borradas do ultrawide — todo decode minúsculo esticado amostra igual. De quebra, o caminho de teste do banner adulto (`imageProvider`) mostrava a arte em resolução cheia sem borrão nenhum; agora passa pelo mesmo `ResizeImage` minúsculo. Teste em design_system_onda1 (token bicúbico). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC do Leandro na grade com borrar capas ligado — borrão liso, sem quadradinhos, cores da capa ainda lá e ilegíveis.
- Recusar o aviso de torrent pode desligar o torrent (28/12/2026, pergunta Leandro PC; acumulando sem publicar): o aviso da primeira vez do motor local ("Usar torrent neste aparelho?") só tinha Voltar/Entendi, tocar — Voltar cancelava aquela vez e o aviso voltava no próximo clique em fonte P2P, sem caminho pra quem não quer torrent além de caçar Configurações → Torrent/P2P. Agora o aviso ganha **Desligar torrent** (também no popup de aparelho fraco quando o aviso de privacidade está pendente, via `onDisableTorrent` em torrent_warning.dart): desliga o modo neste perfil (`setTorrentMode(off)`, persiste), não toca a fonte e o painel de Fontes reconstrói na hora pra fonte P2P sumir da lista sem fechar/reabrir. Voltar/Cancelar continua só desta vez — recusar uma vez não desliga sozinho ("agora não" não é "nunca"); o texto do aviso diz isso e onde religar. Teste novo em torrent_subtitles (botão só aparece com aviso pendente, desligar chama o callback e retorna sem tocar). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC do Leandro clicando fonte P2P sem ter aceitado o aviso — Desligar torrent some com as fontes P2P da lista.
- Seeds/peers/velocidade do torrent no HUD (28/12/2026, pedido Leandro PC; acumulando sem publicar): durante a reprodução de fonte P2P, pílula compacta acima da barra de baixo do player (só com HUD visível, fora da travessia do controle, sem roubar toque) mostra o estado do torrent. Motor local: números vivos de 1 em 1 segundo (`TorrentLiveStats` em torrent.dart, timer da sessão morre no cleanup ao trocar de fonte/fechar) — seeds conectados, peers conectados, download ↓, upload ↑ e % baixada do arquivo escolhido (não do torrent inteiro, pra não enganar em torrent com vários episódios). O aviso enquanto o começo baixa ganhou seeds junto e a velocidade corrigida (o motor entrega KiB/s; antes dividia por 1024 e rotulava KB/s). Debrid/servidor devolvem HTTP pronto e não têm esses números aqui: a pílula mostra o modo + seeders que a fonte declarou, sem inventar velocidade/peers. Teste novo em torrent_subtitles (formatação KB/MB e rótulo completo). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC do Leandro tocando fonte P2P local e vendo seeds/peers/velocidade andando no HUD.
- Filtros de torrent na janela de Fontes (28/12/2026, print/pedido Leandro PC; acumulando sem publicar): a janela só filtrava idioma/qualidade e a ordenação "Melhor sinal" põe HTTP na frente, sem jeito de exigir seeders nem de organizar pela quantidade. Agora, dentro de Filtros: chip "Seeders" com mínimo qualquer/1+ (com seeders)/5+/10+/25+/50+/100+ — vale só pro torrent, HTTP não depende de seeder e fica na lista, torrent sem seeders declarados não prova o mínimo e sai; ordenação nova "Mais seeders" (quantidade manda: torrent com mais primeiro, sem declaração depois, HTTP por último; empate arquivo menor, depois qualidade), separada do Melhor sinal; e chip de tipo Todas/Só torrent/Só HTTP quando os dois tipos estão na lista, pra isolar torrent sem desligar nas Configurações. Chip de seeders/ordenação só aparece com torrent na lista (nada decorativo), badge de Filtros conta os novos e o estado vazio cobre filtro que esconde tudo. Peers não entram: a fonte só declara seeders, inventar peers seria chute. Lógica pura em extensions.dart (`sourcePassesMinSeeders`/`compareSourcesBySeeders`), UI em main.dart (`_SourceTypeFilter`/`_minSeeders`/`_SourceSort.seeders`), testes novos em source_quality_test (mínimo cortando só torrent e ordenação por quantidade). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC do Leandro nas Fontes do print — Seeders 1+ some com o de 0, Mais seeders põe o de 4 na frente do de 2.
- Detalhe PC: voltar/compartilhar embaixo das ilhas, capa e botões colados (28/12/2026, print Leandro; acumulando sem publicar): na 0.2.12 os dois ficaram alinhados mas ao lado do perfil/Configurações, e a capa tinha descido sem os botões colarem embaixo das ilhas. Agora, com ilha no topo, voltar nasce embaixo da ilha do perfil e compartilhar embaixo da de Configurações — centro alinhado com o da ilha, 8 abaixo da base dela (topo 58, alvo 36 na régua da dock) — e o bloco esquerdo desce colado embaixo do voltar: topo da capa na mesma linha do título (120, antes 136), botões abaixo do Assistir e pill do próximo descendo junto com os mesmos respiros; cabeçalho de episódios idem embaixo do compartilhar (120, antes 54), sem disputar a linha do canto. Sem ilha no topo, cantos de sempre; celular/TV intactos, bandeira da direita segue fora. Testes: detail_redesign_0116 (centro/topo embaixo das ilhas, capa = topo do título, botões colados) e nav_settings_023 (ilhas sem cobrir em toda posição). Sem Flutter nesta VM: analyze/teste e goldens detalhe-redesenho 1920/1280 rodam/regeneram na CI da próxima publicação. Prova final: PC do Leandro no Detalhe de série e filme — voltar embaixo do perfil, compartilhar embaixo da engrenagem, capa/botões colados embaixo.
- P2P preso em peers/metadados desiste cedo com diagnóstico (28/12/2026, print Leandro PC Mob Psycho 100 AnimeSub+; acumulando sem publicar): a tela ficava em "Procurando peers e metadados…" sem relógio e sem sair do lugar — causa dupla: cada etapa do motor local (metadados, ligar o motor, começo do vídeo) tinha o prazo cheio da pasta Torrent/P2P (5 min padrão), ou seja fonte morta segurava até ~15 min, e nada detectava avanço zero. Agora: prazo ÚNICO pra preparação inteira; vigia de travamento (`torrentStallWindow`: um quinto do prazo, 30–90 s; fonte que declarou 0 seeders, 30 s) — metadados sem progresso ou começo sem peça nova e sem velocidade pela janela desistem cedo e o player desce pra próxima fonte/busca HTTP pelo fallback que já existia (`_handleSourceFailure`), em vez de spinner morto; download lento mas andando (peça nova ou velocidade viva) zera a vigia e não é cortado. Espera ganha relógio e diagnóstico na tela (`torrentMetadataLabel`/`formatTorrentElapsed`: tempo, % dos metadados, seeders declarados pela fonte, trackers ou "sem trackers (só DHT)" — peers conectados não são inventados, o baixador de metadados não expõe) e o erro nomeia tempo/progresso/seeders/trackers (começo: seeds/peers conectados e peças prontas), sugerindo outra fonte ou filtro Seeders 1+. Teste novo em torrent_subtitles (relógio, janela de stall por prazo/0 seeders, rótulos). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC do Leandro numa fonte P2P morta — relógio andando com diagnóstico, desistência em ~30–60 s e queda pra outra fonte sem fechar o player.
- Troca de fonte é continuação silenciosa, sem pergunta e sem perder o ponto (28/12/2026, relato Leandro: série tocando de boas, travou, provavelmente pulou pra outra fonte e apareceu continuar/começar do início; acumulando sem publicar): investigação — não existe troca por "fonte melhor" com a atual tocando (a reserva da busca em segundo plano só entra em falha/travamento pelo `_handleSourceFailure`); a cadeia do bug era a âncora se perder: `_open` limpava `_errorResumeAt` no comando play aceito e zerava posição/`_lastPosition`, então uma fonte nova que engasgava antes de provar reprodução caía pra próxima com posição nula, recarregava o progresso salvo e tratava a sessão como abertura nova — pergunta no meio do episódio. Correção: pergunta continuar/começar só na primeira abertura (`resumePromptAllowed`; troca de fonte/motor, retry e reconexão são `continuation: true` e continuam do ponto sem perguntar, mesmo se a posição explícita se perder); âncora de continuação da sessão (`_continuationAt`, atualizada no avanço e no seek pra trás nos dois motores) sobrevive a erro/troca e só limpa com prova de reprodução (frame/avanço), nunca no comando play; continuação usa a âncora, nunca o progresso salvo de sessão anterior; timeline não volta a zero na troca (posição/duração ficam até a fonte nova responder) e troca automática não força o HUD inteiro, só a pílula de aviso — manual segue acordando. Limite honesto: troca entre arquivos/hosts diferentes não é a troca de resolução do YouTube (mesmo stream, variantes); sem pré-abrir um segundo decoder disputando RAM (TV fraca), o que dá é não abandonar fonte provada sem falha real, não perguntar, não zerar a barra e retomar do mesmo ponto. Testes novos em leva_0058 (política da pergunta + guardas de âncora/HUD/timeline). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/TV do Leandro numa fonte que cai no meio — troca sem pergunta, barra no mesmo ponto e HUD sem acordar inteiro.
- Configurações alinhadas à linha da dock (28/12/2026, prints Leandro PC com linhas vermelhas das ilhas; acumulando sem publicar): a busca nascia a 16 da borda e a grade/títulos de grupo a 24, enquanto as ilhas de canto (perfil/Configurações) nascem a 24 no largo — três margens na mesma tela. Agora a margem lateral das ilhas é token único (`PoteDock.edgeMargin`: 24 no largo ≥1200, 16 no médio, 8 no estreito), a própria dock lê dele e busca/título de grupo/grade das Configurações começam e terminam nessa linha; estreito mantém a margem de página do celular, onde a dock é ilha central. Teste novo em settings_cards_017 (1366: busca/grupo/grade a 24, grade terminando a 24 da direita). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC do Leandro nas Configurações conferindo busca e grade alinhadas com perfil/engrenagem.
- Controle remoto da transmissão redesenhado (28/12/2026, print Leandro celular transmitindo pra Android TV; acumulando sem publicar): a tela de transmitir direto centralizava tudo como diálogo (metade vazia em cima/embaixo), a capa estreita virava oval pelo raio de card da geometria, sem duração da TV a linha do tempo sumia deixando "Posição 0:00" solto, e o play de 52 vazava pra cima do slider de volume com -10s/+10s desalinhados porque o tema aperta IconButton pra régua da dock (36). Agora a tela usa a altura inteira (mídia no topo em painel com capa 72×108 e raio com teto, status do aparelho nomeando tocando/pausado/carregando, fechar/encerrar no fim, rolando em janela baixa) e o controle virou peça única `CastRemoteControls` (cast_ui.dart), usada também no diálogo do player: linha do tempo sempre presente (sem duração fica desligada com "A TV ainda não informou a duração" e --:--; arrastar mostra o ponto alvo e o restante), transporte com tamanhos explícitos alinhados pelo centro (-10s/+10s 56, play/pausa 72, fila 48 quando há), carregando mostra spinner no botão principal em vez de play falso, volume com mudo/percentual separados do transporte e legenda em chips do mural. O diálogo do player ganhou a linha do tempo que não tinha e passou a ler o estado ao vivo (StreamBuilder) em vez de uma foto ao abrir. Testes novos em cast_direct_test (geometria 400px: tamanhos, centros na mesma linha, volume abaixo do play, timeline desligada nomeada, spinner; transporte chama seek/play) — analyze limpo nos tocados e 9 testes verdes local; prévia renderizada e olhada em design/cast-controles-previa.png. Prova final: celular do Leandro transmitindo pra TCL — controles alinhados, posição andando e fechar/encerrar no fim da tela.
- Radial abre pro lado oposto da mão, não só pra cima (28/12/2026, print Leandro celular Minha Lista; acumulando sem publicar): o arco redesenhado na 0.2.12 ficou só pra cima, quando o pedido era abrir pra direita ou esquerda conforme a posição do dedo. Agora pressão na metade esquerda (polegar esquerdo) abre o leque pra direita (-95° no topo até +45° embaixo-direita, longe do corpo do dedo que desce pro sudoeste) e pressão na direita abre o espelho pra esquerda (-85° até -225°); centro grampeado pra caber arco lateral + pílula do nome, que segue acima e deslocada pro lado do arco. Arrastar rumo à mão desmarca pela distância angular e soltar cancela; descer pro lado do arco é a última opção válida (antes qualquer descida desmarcava). Testes do radial em tracking_popup_023 atualizados (leque lateral nos dois lados, nome oposto, cancelar rumo à mão). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: celular do Leandro segurando card da esquerda e da direita — leque abrindo pro lado contrário da mão, nome legível.
- Cast conectado sem reproduzir, TV parada no ícone e 0:00 (28/12/2026, teste Leandro celular→TCL, Nosso Destino T1:E3 FenixFlix 1080p; acumulando sem publicar): a sessão abria e a tela dizia "Transmitindo", mas nada tocava e nenhum erro aparecia. Causas no sender: o load resolvia "ok" no comando sem esperar a resposta do receiver (PendingResult ignorado — recusa virava sucesso silencioso), a URL inteira ia no contentId (teto de 1k no protocolo Cast; URL assinada de extensão passa disso e o load é recusado) e duração desconhecida era declarada como 0. Correção em CastBridge.kt: contentId curto nosso + URL inteira em contentUrl, duração só quando conhecida, load espera o receiver aceitar/recusar (20 s por tentativa) e recusa tenta de novo simplificado (sem legenda externa/capa/duração) e por último como MP4 se o contêiner não é HLS/DASH/MP4; falha final nomeia código/motivo/tipo/servidor (sem URL/token) e viaja junto do resultado pro Dart (`castConnectResult`/`lastConnectError`, tela direta e player mostram sem corrida com o evento de estado); idle por erro também nomeia o motivo; play com a TV idle/sem mídia recarrega a última fonte em vez de tocar um player vazio; relógio de 1 s enquanto conectado pra posição não congelar no celular. Limite honesto: fonte que exige header/cookie, codec que o receiver não tem ou servidor que recusa a TV continua sem tocar — agora com erro nomeado e caminho (outra fonte), não silêncio; proxy/remux é o servidor da casa. Teste novo em cast_test (resultado com erro junto, bool antigo aceito). Sem Flutter/Kotlin nesta VM: analyze/teste/compile na CI da próxima publicação. Prova final: celular do Leandro transmitindo o mesmo episódio pra TCL — toca, ou o erro nomeia o motivo; posição andando no controle.
- Oito carrosséis novos na Home das APIs que já temos (28/12/2026, pedido Leandro: padrão com pouco carrossel, mais integrações que Simkl/TMDB; das 10 opções ele aprovou as 8 recomendadas — **Em breve · Filmes** e **Doramas mais bem avaliados** ficaram fora e foram removidas do código, com `removedHomeRows` filtrando ordem salva que as contenha pra não voltarem mortas; acumulando sem publicar): **Lançamentos recentes** (Simkl, episódio/filme novo do que acompanha nos últimos 30 dias, um card por mídia, título localizado igual à Atividade, logo depois das fixas), **Em cartaz · Filmes** (TMDB, janela de data 45 dias atrás), **Filmes/Séries mais bem avaliados** (TMDB, nota com voto mínimo 500 pra não liderar obscuro), **Séries em exibição** (TMDB, episódio na última semana), **Doramas em alta / em exibição** (TMDB origem KR + idioma ko, sem animação/notícia/reality/talk — "dorama" no TMDB é filtro país/idioma, não categoria oficial, pode escapar um ou outro) e **Animes em alta** (AniList TRENDING_DESC público, pega antigo que voltou a bombar, diferente da temporada). Tudo no sistema que já existe: fixar/ocultar/reordenar no gerenciador e no menu do carrossel, ordem salva antiga ganha as novas na âncora do assunto e oculta não volta sozinha; sem chave TMDB as 6 do TMDB nem aparecem (opção morta fora), Simkl/AniList entram sem chave/login; descoberta não repete o que já está no Continuar assistindo (ponte Simkl/TMDB/AniList/MAL + título/ano) nem a si mesma; cache local primeiro igual às outras fileiras de API (molde único `_ApiCatalogRow`, Populares TMDB migraram pra ele); economia de rede corta os 7 de descoberta (nem carregam) e mantém Continuar + Lançamentos recentes, com a linha nova na lista de cortes da Otimização; afinidade por tipo (anime/filme/série) alimenta a organização dinâmica. Teste em home_carousels_api_test (8 no padrão com título, removidas fora do padrão/rótulos e de ordem salva, sem/com chave, ordem salva antiga + oculta, parâmetros TMDB janela/voto/dorama, sem repetir Continuar, um card por mídia, afinidade) e expectativa atualizada em home_pinned_hide_library (tudo removido agora traz Lançamentos/temporada/em alta). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular do Leandro na Home com chave TMDB — 8 fileiras novas, dorama sem repetir o Continuar, gerenciador ocultando/fixando e economia de rede só com Continuar/Lançamentos de descoberta.
- Filtros de gênero somam (28/12/2026, pedido Leandro: romance e comédia juntos; acumulando sem publicar): antes era um gênero só — escolher outro trocava. Agora gêneros somam com E (a obra precisa ter todos): no painel, grupo "Gêneros (somam)" em chips liga/desliga sem apagar o outro e Todos limpa; no filtro rápido, escolher outro gênero adiciona (✓ marca os somados), escolher um somado tira ele. Principal vai no caminho da API e os extras junto onde a fonte aceita vários (TMDB with_genres com vírgula, AniList genre_in, Trakt genres) e cortam localmente onde não aceita (Simkl, extensão, busca e base local) — sem o gênero extra conhecido, fora, somar não é enfeite. Resumo nomeia "Romance + Comédia"; tag adulta continua opt-in sozinha. Teste novo em genre_sum_test (soma/tira/promove/limpa e parâmetro Trakt). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular do Leandro no Descobrir somando Romance + Comédia — só comédia romântica na grade, nos dois sentidos de tirar um deles.
- Filtros de país somam (28/12/2026, dúvida/pedido Leandro: gêneros e países só davam pra escolher um, as APIs suportam múltipla seleção?; acumulando sem publicar): suportam, mas desigual — e país soma como OU (Coreia do Sul + Japão entra obra de qualquer um dos dois), diferente de gênero, que exige todos. No painel, o dropdown de país virou múltipla seleção: escolher outro adiciona (✓ marca os somados), escolher um somado tira ele, Qualquer país limpa, e com vários o fechado nomeia todos ("Países: Coreia do Sul / Japão") em vez de fingir um só; resumo nomeia "Coreia do Sul / Japão". Por fonte: TMDB aceita vários no `with_origin_country` com barra vertical (OU; vírgula seria E), Trakt aceita vários em `countries` separados por vírgula; AniList (`countryOfOrigin`) e Simkl (segmento do caminho) só um por consulta, então o app faz uma consulta por país e une intercalado sem duplicar (AniList só pros que ela conhece JP/KR/CN/TW — com algum desconhecido, nenhum vai na consulta e o corte OU é local, pra não esconder o desconhecido; Simkl falha de um país não derruba os outros). Busca, extensão e base local cortam por OU; país desconhecido continua fora. Teste novo em country_sum_test (soma/tira/promove/limpa, parâmetro Trakt kr,jp, TMDB KR|JP e união AniList com uma consulta por país). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular do Leandro no Descobrir somando Coreia do Sul + Japão em Séries e em Anime — grade com os dois países, tirar um volta a abrir o outro sozinho.
- 0.2.13 FECHADA pelo Leandro (28/12/2026, 13 modificações pós-0.2.12): título localizado na Atividade/calendário, ícones de formato de tela, blur adulto liso, voltar/compartilhar abaixo das ilhas, alinhamento pela dock (busca das Configurações na linha da dock, corrigido no fechamento), radial pro lado com mais espaço, desligar torrent no aviso, seeds/velocidade no HUD, filtros de torrent, P2P morto desiste cedo, troca de fonte sem pergunta, tela Transmitir redesenhada e Cast esperando a TV aceitar. Changelog em docs/changelog-0.2.13.md; CI 182 verde antes do gatilho de publicação. Provas em aparelho pendentes: TCL (hero/HUD/voltar/economia/1080p seguem abertos), celular (radial dos dois lados, Cast pro mesmo episódio, Atividade/calendário localizados) e PC (Detalhe abaixo das ilhas, Configurações alinhadas, torrent HUD/filtros).
- Pesquisa de gêneros e tags no Descobrir (28/12/2026, dúvida/pedido Leandro: o filtro mostra todos? tags do Detalhe — Nudity, Monster Girl, Slapstick — não apareciam pra pesquisar; acumulando sem publicar): não mostrava — o Descobrir tinha só os gêneros curados por tipo (anime ~46 do vocabulário Simkl + Hentai como tag) e as centenas de tags do AniList só existiam no Detalhe. Agora o grupo do painel virou "Gêneros (somam) e tags" com barra de pesquisa: filtra os chips de gênero em qualquer tipo e, em Anime, busca na coleção inteira de tags do AniList (`MediaTagCollection` pública, sem login, cacheada na sessão; sem procura mostra as 48 primeiras com contagem, procurando acha qualquer uma). Tag escolhida é opt-in sozinha igual Hentai (não soma com gênero), tocar de novo limpa, selecionada fica visível mesmo fora da procura; perfil infantil não vê tag adulta e tag adulta da coleção (Nudity, Hypersexuality...) conta como opt-in adulto. Nome exato da tag vai como veio na consulta (CGI não vira Cgi); slug minúsculo continua capitalizado. Falha ao carregar tags nomeia o erro e os gêneros seguem valendo. Teste novo em genre_tag_search_test (coleção parseia/dedup/ordena, nome exato x slug, opt-in adulto). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular do Leandro no Descobrir Anime procurando "monster" — tag aparece, aplica e a grade filtra por ela.
- Lista básica + pesquisa de gêneros/tags/países (28/12/2026, pedido Leandro: lista com o básico, barra de pesquisa em cima pra procurar tags/gêneros e marcar, e o mesmo em países, que não apareciam todos; acumulando sem publicar): país era dropdown com ~55 opções e sem procura — fora da lista, não existia pra filtrar. Agora `countries.dart` traz os 249 países ISO 3166-1 alpha-2 (nome em português pra tela, em inglês pra casar com a fonte, apelidos tipo USA/Korea/Holland): grupo "Países (somam)" no painel com lista básica de 20 chips (Brasil, EUA, Japão, Coreia do Sul...) visível sem procurar e barra em cima que acha qualquer um pelo nome com/sem acento, nome em inglês ou código (código exato primeiro: "kr" é Coreia do Sul, não Ucrânia); Qualquer país limpa, somar continua OU, escolhido fora da básica fica visível pra desmarcar, procura com muitos resultados mostra 48 e nomeia o total. Gêneros no mesmo desenho: sem procura só a lista básica (ação, comédia, drama, romance, dorama coreano...), barra acha qualquer gênero do tipo e, em Anime, qualquer tag do AniList — tag não despeja mais as 48 primeiras arbitrárias sem procura, só a escolhida + contagem convidando a procurar. Procura dobra acento de verdade ("japao" acha Japão; a normalização antiga apagava a letra acentuada). Base local resolve país por código/nome/apelido dos 249 (`countryCodeOf`), não só do mapa antigo de ~20 nomes. Teste novo em country_search_test (249 sem repetido, básica sem procura, procura com/sem acento/inglês/código, casamento de nome da fonte). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular do Leandro no Descobrir — gêneros básicos sem procurar, "monster" achando a tag, país básico marcando e "filipinas" achando fora da básica, somando com outro país.
- Dropdown desenrola do botão com procura no topo (28/12/2026, prints Leandro: fechado é pílula arredondada, aberto era retângulo seco sem respeitar borda nem forma anterior; proposta dele: desenrolar pra baixo como histórico de pesquisa, topo virando barra de procura; acumulando sem publicar): peça nova do mural `PoteUnrollDropdown` em design_system.dart substitui o DropdownButton do Material em todos os dropdowns do Descobrir (rápidos Organizar/Gênero/Ano/Nota, painel Organizar/Refinar ano/emissora/faixa/nota, categoria e extras de extensão). Aberto nasce na mesma largura, mesmo raio da geometria e mesma borda do botão fechado, ancorado nele (LayerLink), desenrolando com animação curta; sem espaço embaixo desenrola pra cima mantendo a procura no topo. Lista longa (>8: gênero, ano, emissora, categoria/extra) ganha barra de procura no topo filtrando com/sem acento ("comedia" acha Comédia), campo injetado é o TvTextField da casa (foco/edição da TV preservados; fora da TV foca direto, na TV pousa na opção marcada e a procura é uma seta acima, Enter na procura escolhe o primeiro resultado, Esc/voltar fecha e devolve o foco ao botão); lista curta (organizar, nota, faixa) abre direto sem campo decorativo. Gênero rápido que soma mantém a lista aberta ao marcar outro (Todos/tag fecha), ✓ marca todos os somados e o botão fechado nomeia a soma ("Romance + Comédia"). Toque fora fecha; opção marcada destacada com ✓. Mural ganhou amostra da peça. Testes novos em design_mural_test (mesma largura/topo/raio/borda, procura sem acento escolhendo e fechando; soma mantendo aberto com 2 ✓ e Todos fechando) e visual_search_test passa a procurar PoteUnrollDropdown. Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular/TV do Leandro no Descobrir abrindo Gênero/Ano — lista desenrolando do botão, procura no topo achando pelo nome, gênero somando sem reabrir.
- Blur adulto falso em anime PG-13 (28/12/2026, prints Leandro: Me and the Alien MuMu 14 anos/PG-13 no Detalhe, capa borrada no Continuar; acumulando sem publicar): causa era a tag AniList "Primarily Adult Cast" (elenco adulto = demografia, não conteúdo adulto) casando com o `contains('adult')` do `looksAdult` — o card nem tinha classificação, só a tag. Correção: peça única `isAdultContentLabel` em simkl.dart exclui "adult cast"/"adult protagonist" em todo lugar que lia o sinal (looksAdult, opt-in de tag do Descobrir e chip adulto do Detalhe), e classificação conhecida abaixo de 18 (PG-13/TV-14) vence sinal fraco de gênero/tag (ecchi/erótico em obra PG-13 não borra); hentai e "18 restricted" continuam adultos mesmo com classificação errada, e ecchi sem classificação continua sinal. Teste novo em adult_tag_test (MuMu sem/com PG-13, chip e opt-in demográficos, ecchi PG-13 x sem faixa, hentai PG-13). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: celular do Leandro no Continuar — capa do MuMu limpa, sem olho cortado.
- Selos de classificação etária por país (29/12/2026, pedido Leandro após o blur falso do MuMu: ícones/selos em vez da faixa perdida no texto, convertidos pro país da pessoa, BR no caso dele; acumulando sem publicar): conversão pura em `age_rating.dart` pela idade mínima conhecida, sempre arredondando pra cima pra próxima faixa local (PG-13→14, R→18 no BR), sistemas BR ClassInd com cores oficiais (L verde/10 azul/12 amarelo/14 laranja/16 vermelho/18 preto), PT/ES/DE FSK/GB BBFC/IE/FR/IT/JP/KR/MX/AR e EUA filme×TV; país sem sistema mapeado cai no selo numérico "12+", sem idade conhecida nenhum selo inventado. País vem da localização configurada/aparelho (mesmo alvo do título localizado), sem país conhecido BR. Peça única `PoteAgeRatingSeal` no mural (`design_system.dart`, amostra no mural), canto inferior direito da capa do card (título compacto ganha respiro pra não passar por baixo) e na frente da linha de metadados do Detalhe nos quatro arranjos (PC 3 colunas, TV, PC hero, celular centralizado) — a faixa saiu do texto de metadados, linha de informações mantém "14 anos (PG-13)" com o código original, tooltip/Semantics idem. Card completa classificação conhecida da base local. Interruptor "Selo de classificação etária" em Selos na capa (ligado de fábrica, exporta/importa). Teste novo `age_rating_test.dart` (ClassInd/cores, arredondar pra cima, sistemas por país, numérico honesto, MuMu PG-13, selo desenhado na cor da faixa). Sem Flutter nesta VM: analyze/teste e goldens do Detalhe/card rodam/regeneram na CI da próxima publicação. Prova final: celular/PC do Leandro — selo 14 laranja no card e no Detalhe do MuMu, L verde em título livre.
- Classificação etária automática pelo aparelho + país próprio (29/12/2026, Leandro: "por padrão vem no automático o app vê de que país é a pessoa que nem é feito no idioma, aí se a pessoa quiser pode mudar a localização das faixas etária"; acumulando sem publicar): o país do selo não segue mais a localização geral — preferência própria `ageRatingCountryPref` nasce 'device' (automático pelo país que o aparelho informa, sem país informado BR) e a escolha manual em Configurações → Localização → Classificação etária oferece os países com sistema mapeado (BR/PT/ES/DE/GB/IE/FR/IT/JP/KR/MX/AR/US), mudando só a faixa etária, sem mexer em idioma/título localizado. A tela nomeia o automático com o país resolvido ("Automático · Brasil (país do aparelho)"). Conversão continua pela idade mínima da fonte arredondando pra cima pro sistema do país escolhido; país do aparelho sem sistema mapeado segue no selo numérico honesto. Preferência por perfil, exporta/importa com validação (`age_rating_country`). Teste em `age_rating_test.dart` (automático segue aparelho, manual vence, inválida volta pro automático). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: celular/PC do Leandro em Localização — automático mostrando Brasil, trocar pra Portugal/EUA mudando o selo do MuMu (M/16 / PG-13) sem mudar título.
- Título do carrossel abre a Minha Lista pré-configurada (29/12/2026, Leandro: além do Continuar ficar na ordem de atualizado mais recentemente, apertar o título deve ir pra Minha Lista devidamente pré-configurada, e o mesmo vale pra qualquer carrossel que jogue pra Minha Lista; acumulando sem publicar): antes o clique só trocava o status (Continuar→Assistindo) e vazava filtro/busca anterior — a página mostrava Assistindo em dia que a fileira não mostra, na ordem de adicionado/editado, não na de atividade. Agora o pedido é um preset nomeado (`LibraryCarouselPreset` em main.dart): Continuar lê a mesma fonte da fileira (`api.history`, mesmo conjunto — Assistindo com episódio esperando ou progresso retomável, Assistido/em dia fora — e mesma ordem de atividade com episódio novo destacando fora da economia de rede), status Assistindo e ordenação `TitleSortFilter.activity` preservando a ordem da fonte sem derrubar quem entrou por progresso em Quero assistir; Minha Lista abre Todos por atualizado recente. Os dois limpam tipo/busca/ano/nota/localizado anteriores (cabeçalho recriado, busca visível nasce vazia) e o subtítulo nomeia o preset ("· Continuar assistindo"); trocar o status na mão sai do preset e volta pra biblioteca inteira naquele status. Carrossel novo que jogue pra Minha Lista entra com preset próprio, nunca só trocando status. Teste novo em library_carousel_preset_test (conjunto/ordem do Continuar preservados, Todos por recente). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular do Leandro apertando "Continuar assistindo >" — mesma ordem da fileira, sem título em dia; e "Minha Lista >" voltando pra Todos recente mesmo depois de filtrar.
- Grades de mídia igualadas ao Descobrir (29/12/2026, Leandro, print do Descobrir: o topo de busca/filtros era o padrão, foi fracionado entre as páginas e nada mais se igualava; acumulando sem publicar): o modelo PaginaDeConteudo agora tem o topo do Descobrir em largura inteira — busca larga + Todos/Filmes/Séries/Anime + Mais filtros (badge só do escondido) numa linha e, no largo (>=1100, mesmos cortes), Organizar/Gênero/Ano/Nota rápidos embaixo com contagem "X de Y títulos" à direita; identidade (nome/logo/foto) numa linha acima, sem espremer a busca no canto. Vale pra Minha Lista (Status segue no Mais filtros, preset Continuar intacto), serviço de streaming, ator, emissora/estúdio/coleção/palavra-chave e, novas no modelo, grade de carrossel da Home e listas Simkl/AniList/Trakt, que antes eram só AppBar + grade sem busca/filtro. Gênero entra no filtro das grades somando com E igual ao Descobrir (opções nascem dos gêneros presentes na grade; PersonCredit passou a guardar genre_ids do TMDB), dropdown único poteListDropdown compartilhado com o Descobrir, Limpar volta ao padrão de ordenação da página e grade de serviços alinhada (margem de página, chips do mural). Calendário/Atividade/canais não são grade de pôsteres e seguem próprios. Teste novo em grid_standard_test (gênero somando, largo/estreito, carrossel filtrando) e expectativas velhas atualizadas (Filtros→Mais filtros, Tudo→Todos). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular do Leandro na Minha Lista e num serviço comparando com o Descobrir — mesmo topo, gênero somando, contagem à direita; grade de carrossel e lista externa com busca.
- Topo de catálogo vira peça única do UI kit (29/12/2026, Leandro, prints do Descobrir com estrela no espaço livre antes da contagem + referência UI Kit/Design System do Figma; acumulando sem publicar): já estava igualado no desenho, mas Descobrir e PaginaDeConteudo ainda eram dois arranjos copiados — mudar a busca num não mudava o outro. Agora `PoteCatalogTopBar` em design_system.dart é a instância única (busca larga + tipos + Mais filtros com badge do escondido + rápidos no largo + resumo/contagem à direita, cortes 1100/900/600 e régua 36/18 num lugar só; decoração da busca em `searchDecoration`, chip de tipo do mural compacto na linha). Descobrir, Minha Lista, serviço, ator, emissora/estúdio/coleção/palavra-chave, grade de carrossel, listas externas e grade de serviços montam a mesma peça; TitleListFiltersBar virou só estado/painel/rápidos sobre ela. Botão extra da página entra no slot `actions`, no vazio da linha rápida imediatamente antes da contagem (estrela de favorito do serviço e atualizar da Minha Lista saíram da linha da identidade; no estreito, à direita do resumo sem espremer a busca). Amostra viva no PoteDesignMural. Testes: design_mural (peça + estrela + contagem na amostra) e grid_standard (peça única, estrela antes da contagem na mesma linha no largo e acessível no estreito). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação. Prova final: PC/celular do Leandro comparando Descobrir, Minha Lista e um serviço — mesmo topo, estrela no espaço livre antes da contagem.
- Identidade à esquerda nas duas linhas do catálogo (29/12/2026, mockup Prime do Leandro depois de perguntar se identidade acima consumiria três linhas; refinamento dos itens de página de catálogo/UI kit, acumulando sem publicar): identidade (logo/foto + nome + subtítulo) virou slot `identity` da peça única `PoteCatalogTopBar` — no largo (>=1100 de largura útil) mora à esquerda, centrada entre a linha da busca e a dos rápidos, com coluna de 260–360 (24% da largura) e rápidos encolhendo quando a coluna de controles aperta pra contagem/ação não estourarem; no estreito vai acima da busca. Página empurrada (serviço, ator, emissora/estúdio/coleção/palavra-chave, grade de carrossel, listas Simkl/AniList/Trakt e grade de serviços) perdeu a AppBar que duplicava o nome e ganhou o voltar ao lado da identidade (`onBack`/`showBack`, alvo na régua do cabeçalho, foco de TV preservado); Minha Lista (aba) fica sem voltar e Descobrir sem identidade. Nome/subtítulo longos cortam com reticências dentro da coluna. Testes novos em grid_standard (largo: identidade à esquerda centrada entre busca e rápidos, busca larga, sem exceção; estreito: identidade acima; serviço empurrado sem AppBar, nome uma vez, voltar retornando). Sem Flutter nesta VM: analyze/teste rodam na CI da próxima publicação; goldens conteudo-0058 1280/1920 regeneram fora da CI. Prova final: PC do Leandro num serviço/ator comparando com o mockup — voltar + logo/nome à esquerda nas duas linhas, busca/tipos/Mais filtros e rápidos/contagem à direita; celular com identidade acima da busca.
- UI kit catálogo 3 camadas (29/12/2026, spec Leandro com mockups; acumulando sem publicar): `PoteCatalogMode` global/provider/person na peça única `PoteCatalogTopBar` (identidade/contexto, busca+tipos+Mais filtros, refinamento/status); linha fixa de 4 dropdowns removida do Descobrir e das grades — fechado sem filtro oculta a camada 3, com filtro só pílulas removíveis + Limpar tudo + contagem/ação à direita; Tipos não repetem no painel. Painel Descobrir virou gaveta full-width alinhada às margens da grade com 3 colunas semânticas (Ordenação e preferências / Refinar atributos / Fontes e escopo da busca) e bottom sheet no celular; painel das grades (provider/person/global de grade) 2 colunas no largo sem Fonte/Escopo e bottom sheet no celular. Placeholder contextual no serviço/ator/emissora. Identidade larga continua à esquerda nas duas linhas (mockup Prime aprovado antes, sem terceira linha); estreito acima da busca, tipos em fileira rolável. Seguir artista não inventado (sem função real); favorito do serviço continua estrela real no espaço da página. Colapso da identidade ao rolar não entrou (cabeçalho é irmão da grade, sem ouvinte de rolagem). Testes grid_standard/visual_search/filter_panel_padding/layout_detalhe_filtros atualizados (pílulas, sem rápidos, colunas). Sem Flutter nesta VM: analyze/teste na CI da próxima publicação. Prova final: PC Descobrir/serviço/ator comparando mockups, celular bottom sheet e pílulas rolando, TV foco no painel.
- Leva 0.2.14 fechada e publicada (29/12/2026, Leandro autorizou fechar e dar início): carrosséis novos, gêneros/países somando e pesquisáveis, dropdown desenrolando, blur adulto corrigido, selos de classificação por país, preset dos carrosséis, página de catálogo igualada e topo de busca/filtros como peça única do UI kit em 3 camadas. CI #184 falhou por sintaxe no painel (variável sombreada + fechamento a mais), #185 por 4 testes (tags AniList com erro async solto, switches lado a lado no largo, mock sem UTF-8) — corrigidos e CI #186 verde antes do gatilho de publicação. Changelog em docs/changelog-0.2.14.md, só com o que entrou; limite e prova pendente ficam no chat.
- Pós-0.2.14 fechado como revisão **0.2.14a-instavel** (0.2.14+2141, 29/12/2026, prints do Leandro; changelog docs/changelog-0.2.14a.md, só com o que entrou): painel de filtros desalinhado corrigido — gêneros/tags e países do Descobrir viraram dropdown desenrolando do próprio botão igual ao ano (todos os gêneros, todas as tags do AniList em Anime e os 249 países na lista, busca travada no topo/canto do botão fechado sem pílula própria deslocada), painel encolheu sem parede de chips; painel das grades ganhou Países (somam, OU) e Faixa etária reais (opções dos itens da página) e seções em fileiras de 2 alinhadas pelo topo em vez de colunas divididas ao meio com vazio; identidade do provedor compacta (logo 52, nome titleMedium, lado só ≥1200) sem truncar "Amazon Prime Video" nem espremer a busca; busca do topo travada na régua 36. Teste novo filter_dropdown_alignment_test (país/faixa na grade, busca rente ao canto, tag achada pelo nome). Analyze limpo, 35 testes das frentes verdes local; visual_search local segue falhando golden/altura por fonte DejaVu da VM (CI pula golden sem PNG). CI #188 verde (14m06s, 3 artifacts) antes do gatilho de publicação. Prova final: PC Prime/Descobrir comparando prints — nome inteiro, painel alinhado, gênero/país desenrolando como ano.
- Arco do dropdown desenrolado encaixando no botão (30/12/2026, print Leandro na 0.2.14a; acumulando sem publicar): a borda arredondada da lista aberta não encaixava na do fundo — segunda borda aparecendo nos cantos de cima. Causa: Bem redondo pede raio 32 (geoRadius(20)) num botão de 48 de altura; fechado, o arco é cortado pra metade da altura (24), mas a lista aberta, alta, usava os 32 inteiros, e a borda do botão fechado aparecia atrás nos cantos. Correção na peça única `PoteUnrollDropdown`: raio efetivo com teto na metade da altura do botão, igual fechado e aberto (recorte interno um pixel menor, face interna da borda) — vale pra todo dropdown do app. Reproduzido em golden local antes/depois (arco duplo → arco único) e teste novo em filter_dropdown_alignment_test (raio aberto = fechado ≤ 24) verde, analyze limpo. Tags conferidas na mesma passada: funcionam só no tipo Anime (rótulo "Gêneros (somam) e tags", busca "Procurar gênero ou tag", coleção completa do AniList, página da tag via AniList + base local); em Todos/Filmes/Séries o dropdown é só gêneros, como no print. Prova final: PC do Leandro abrindo Gêneros no Descobrir — um arco só nos cantos.
- Painel padrão + alinhamento + palavras-chave mescladas (30/12/2026, prints Leandro na 0.2.14a; fechada como 0.2.15): Minha Lista/provedor/outras grades abriam modal centralizado com chips, diferente do padrão Descobrir — agora `_TitleListFiltersPanel` é a mesma gaveta larga sobre o catálogo alinhada às margens da grade (overlay ancorado no topo, bottom sheet no celular), 2 colunas semânticas, ordenação/ano/faixa/nota em dropdown desenrolando, rodapé estado+Limpar/Aplicar, sem título de modal. Identidade à esquerda alinhada pelo TOPO com a busca (antes centrada, topo dela acima do topo da busca; linhas de identidade também pelo topo). Palavras-chave TMDB saíram de "Outras buscas" e moram na lista de gêneros/tags do Descobrir: digitar na procura do dropdown pergunta ao TMDB (debounce, `onQueryChanged` na peça única), nome igual a gênero/tag mescla num item só (componentes juntos, ex. tag Hentai + palavra hentai), escolher busca nas duas fontes e une na grade/busca sem duplicar (`DiscoverFilters.keywordId/keywordName`, perna TMDB `with_keywords` com filtros híbridos, título marcado com a palavra pro corte local, adulto só opt-in e nunca infantil). Arco do dropdown da passada anterior entra junto. Teste novo panel_padrao_keyword_test (gaveta alinhada/aplica, topo alinhado, modelo da palavra) + expectativas velhas atualizadas (Aplicar, ordenação dropdown, respiro mobile 16).
- Lista interseção × pesquisa união (30/12/2026, teste do Leandro com Hentai em Todos × Anime; fechada como revisão **0.2.15a-instavel**, 0.2.15+2151): em Todos a tag do AniList nem entrava na procura (só a palavra-chave do TMDB), e em Anime todas as tags apareciam na lista sem pesquisar. Agora a lista apresentável sem digitar é a interseção das fontes do escopo (Todos: gênero comum a filme/série/anime; Filmes/Séries: Simkl ∩ TMDB; Anime: Simkl ∩ gêneros AniList) e a pesquisa é a união — tag do AniList (em Todos e Anime), palavra-chave do TMDB e gênero específico de série/anime só aparecem digitando, nome igual mescla num item só e a perna da tag busca no AniList também em Todos (base local dos três tipos), unida à palavra-chave na grade. Peça única ganhou `searchOnlyValues` (escolhido continua visível); de quebra, opções novas com a lista aberta não marcam rebuild durante o build. Teste novo lista_intersecao_pesquisa_uniao_test (dropdown + Descobrir em Todos achando Hentai e Dorama coreano pela procura, fora da lista apresentável).
- Leva 0.2.16-instavel (31/12/2026, fechada pelo Leandro): marcar temporada inteira (menu de contexto no chip + seção Temporadas no popup de rastreio, rascunho aplica ao fechar, só episódio exibido); Canais instantâneo (última lista boa em cache persistente sem URL/segredo de extensão, abre na hora, revalida por trás só no vencimento, troca sem piscar por fingerprint); selo de idade na frente do degradê do card, classificação carimbada/enriquecida sem abrir Detalhe, toggle Selos na capa mandando só nos cards (Detalhe sempre); Transmitir pra TV com Fontes igual ao player (troca continuando, sem pergunta no meio, continuar só na primeira abertura com marcador, áudio/legenda só se receptor declarar EDIT_TRACKS/faixas); deep links TMDB/Simkl/AniList/MAL/Trakt abrindo a obra (sem autoVerify — domínios dos serviços, Android mostra seletor), Compartilhar com link de cada serviço com ID conhecido, título/sinopse selecionáveis com Copiar (TV texto comum). Limites: DLNA/UPnP não existe no app — capacidades são do Cast; segurar OK no chip TV não abre menu (tecla de opções/popup); EPG sem cache persistente.
- Fechamento 0.2.16: CI #194 verde (9m01s, 3 artifacts) antes do gatilho de publicação.

- **0.2.17a-instavel (31/12/2026)**: botão redondo de transmissão separado ao lado da dock do celular (depois de Configurações; ícone parado, capa da mídia transmitindo com anel de progresso, toque abre o controle), barra minimizada removida (uma barra só) e canal ao vivo vai direto pra TV quando conectado. CI #204 verde antes do gatilho de publicação. Prova no celular/TV do Leandro aberta; player segue não declarado corrigido e versão estável não declarada.
- **0.2.17b-instavel (31/12/2026)**: conectar na TV sem mídia — toque no botão da dock/topo sem transmissão abre a escolha de aparelho e pareia vazio (antes só avisava pra abrir mídia antes, desenho invertido apontado pelo Leandro); conectado sem mídia, botão mostra conectado e reproduzir filme/episódio/canal carrega direto na sessão aberta, sem escolher aparelho de novo (pergunta continuar/começar continua só na primeira abertura). Nativo ganha método `connect` (sessão sem load); sessão ganha `connectToDevice`/`connectedWithoutMedia`. CI #206 verde (11m30s, 3 artifacts) antes do gatilho de publicação. Prova no celular/TV do Leandro aberta; player segue não declarado corrigido.
- 0.2.17c-instavel (31/12/2026, prints Leandro celular): painel de filtros colado embaixo da barra de pesquisa+botão em toda página de catálogo (celular incluso, sem bottom sheet encaixado embaixo), descendo no máximo até um pouco acima da dock (`poteFilterPanelMaxHeight` no mural, Descobrir + grades TitleList); ícone do botão de filtros centrado no estreito (FilledButton.icon com rótulo vazio mantinha o vão e deslocava o ícone); reabrir o controle da transmissão pela dock/topo não recarrega a mídia (`reopenExisting`/`castReopenSkipsLoad` — antes reiniciava do zero e perdia o progresso). Prova no celular/TV do Leandro aberta; player segue não declarado corrigido.
- Publicação 0.2.17c: CI #208 verde antes do gatilho (analyze + testes funcionais + APK/AppImage/Windows).
- **0.2.18 ESTÁVEL (31/12/2026, fechamento do Leandro — release sem prerelease)**: botão de cast do topo removido (dock redonda é o único lugar; Detalhe sem duplicado, rastreio no topo só fora do celular Android); painel de filtros termina acima da dock de verdade (`_dockBottomReserve` usa altura real da ilha do celular 60 escalado+8, inset publicado de 52 era menor e o painel topava na parte de baixo da dock) e em Minha Lista/grades encosta na borda de baixo dos chips (contagem/pílulas/ações somem com painel aberto, âncora termina nos chips); censura diferenciada pelo sinal — ecchi/erótico sozinho não borra mais (Even the Student Council), adulto explícito borra por Rx/isAdult AniList, hentai, 18 restricted ou tema sexual forte (I'm Dating a Dark Summoner), ecchi continua adulto pro perfil; título/sinopse selecionáveis via SelectionArea+Text (SelectableText tinha rolagem própria e roubava o arrasto da página); sinopse do celular adaptável — linhas que sobram depois de capa/título/ações com carrossel de episódios visível sem rolar (mínimo 3, máximo 8), botão Mostrar tudo/Mostrar menos, nunca rolável por dentro; canal/esporte ao vivo da Home (`openLiveExtensionItem`) vai direto pra TV conectada como live, igual aba Canais. Prova no celular/TV do Leandro aberta; player interno segue não declarado corrigido na TCL.
- Publicação 0.2.18 estável: CI #211 verde antes do gatilho (analyze + testes funcionais + APK/AppImage/Windows); release sem prerelease.
- **0.2.18a (01/01/2027, correção fechada pelo Leandro)**: painel de filtros ainda passava atrás da dock no celular porque `_dockBottomReserve` exigia posição inferior (padrão é topo, posição de PC/TV) — reserva virou peça do mural `poteFilterBottomReserve` (celular ilha sempre reserva altura real da ilha via `_phoneIslandGeometry`, mesma conta da ilha; fixada só sistema; largo ilha inferior inset publicado) com teste de regressão; outdoor do Detalhe no celular perdia degradê e virava listrinha quando enriquecimento trocava pra faixa AniList (`fitWidth` só no celular) — cover sempre em todo aparelho, geometria estável na troca, teste celular novo. Prova no celular do Leandro aberta.
- Publicação 0.2.18a: CI #213 verde antes do gatilho (analyze + testes funcionais + APK/AppImage/Windows).
- **0.2.18b (01/01/2027, correção após print do Leandro)**: painel de filtros ancorado por construção — Descobrir com borda inferior amarrada acima da dock (top+bottom), grades com altura explícita até o topo da dock; prova visual renderizada e olhada em 411x914 (proporção do celular) com Aplicar inteiro acima da dock. Outdoor do Detalhe: imagem que falha não apaga mais o fundo — cadeia de reserva (outra arte, fanart do Simkl, capa borrada) mantendo altura fixa de 328 no celular e degradê fechando na mesma borda, independente do formato da imagem. Prova no celular do Leandro aberta.
- Publicação 0.2.18b: CI #215 verde antes do gatilho (analyze + testes funcionais + APK/AppImage/Windows).
- **0.2.19 (02/01/2027, fila de 01/01 fechada pelo Leandro, 9 itens)**: (1) cast troca automática de fonte — formato/codec troca na hora, timeout ganha 2ª/3ª tentativa, sessão não queima a fila, aviso honesto; (2) anime só AniList sem imdb/kitsu busca fonte pela ponte título+ano nas extensões; (3) faixa 18 combinada não descarta ano/gênero/etc na consulta AniList; (4) galeria sob a capa (capa primeira, trailer dentro sem botão separado, popup grande com setas); (5) elenco hierárquico Direção/Elenco/Roteiro/Produção/Fotografia/Montagem/Trilha com tetos, papel "como X", função traduzida e Criação sem duplicar; (6) selo Episódio novo só lançado + não assistido + série ainda lançando; (7) botão Outros/Outras opções (Pessoas/Estúdios/Coleções/Streaming/Listas, Todos reseta); (8) Continuar pela última atualização real; (9) Atividade agrupada dizendo o que mudou e quando, sem fingir distinguir assistido de marcado. Prova visual renderizada e olhada: Detalhe celular 411x914 (galeria sob a capa sem overflow, elenco hierárquico), TV 1280x720 (overflow de sinopse de 7,5px achado e corrigido — Spacer dividia o espaço com a sinopse), PC 1920x1080, Descobrir celular "Outros" e PC menu "Outras opções" aberto com as cinco, Atividade celular/PC. Home/Continuar pede rede no harness: ordenação coberta por teste funcional. Prova nos aparelhos do Leandro aberta.
