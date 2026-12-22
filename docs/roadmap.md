# App de catálogo com Simkl — documento de criação e roadmap

> Documento vivo. Conforme as ideias forem desenvolvendo, este arquivo é
> atualizado, reorganizado e mantido como a fonte única do projeto, para ser
> entregue futuramente a uma IA especializada em programação (ou a um
> programador) sem perder nenhuma decisão.
>
> Início: 14/12/2026. Autor das ideias e arquiteto do produto: Leandro.
> Papel deste documento: registrar o quê, o porquê e as restrições — o código
> vem depois, seguindo o que está aqui.

---

> **Leitura rápida por tempo:** `docs/roadmap-tempo.md` lista todas as
> ideias organizadas pelo tempo (implementado por data, agora, próximo,
> futuro, estacionado) — pedido do Leandro em 22/12/2026. Este arquivo
> segue sendo o desenho detalhado; a fila viva é `docs/fila-prioridades.md`.

## 1. A ideia em uma frase

Um aplicativo estilo Stremio/Arvio, mas com o **Simkl integrado no coração**:
catálogo, busca e rastreamento de filmes, séries e anime pelo Simkl; imagens e
metadados complementados pelo TMDB; fontes de vídeo por extensões que o
próprio usuário instala; rodando em **PC (Linux e Windows) e TV (Android)**,
leve o bastante para televisões fracas e aparelhos antigos.

## 2. Por que esse app existe (o problema)

- O Stremio puro usa o Cinemeta (base IMDb): anime mal organizado, temporada
  some, OVA não existe, busca fraca.
- O Arvio encantou o Leandro justamente por integrar o Simkl — prova de que a
  tese funciona. A ideia é ir além: o Simkl não como integração, mas como
  espinha dorsal.
- Catálogo precisa alcançar **até as mídias mais nichadas**, incluindo hentai
  e outros tipos excluídos das bases ocidentais. Nada de buraco no catálogo
  por pudor de base de dados.

## 3. Princípios inegociáveis

1. **Leveza é requisito, não otimização futura.** A versão Android/TV tem que
   usar o mínimo possível de RAM, para sobrar memória para o vídeo. TV fraca
   (referência real: TCL do Leandro, que sofre com quase todo app) é o alvo,
   não a exceção.
2. **Compatibilidade com aparelho antigo.** APK pensado para Androids antigos
   e TVs modestas; nada de exigir hardware recente.
3. **Catálogo completo, incluindo nicho e adulto**, com filtro adulto
   desligado por padrão e confirmação de idade para ligar.
4. **Fontes de vídeo só por extensão do usuário.** Nada de fonte embutida no
   app (modelo Stremio). Catálogo e rastreamento são a parte limpa e legal.
5. **Cache agressivo.** A cota gratuita do Simkl (500 requisições/dia por
   usuário) exige cache local de busca/catálogo e busca com debounce.
6. **Um produto, várias telas.** PC e TV com a mesma conta, listas e
   progresso — o Simkl já é a sincronização natural entre eles.
7. **Feito para outras pessoas também.** Não é só para o Leandro: o app deve
   poder ser instalado e usado por qualquer pessoa, por conta dela, em modo
   aberto. Nada de assumir a conta, a TV ou as listas dele como padrão.
8. **Perfis de família.** Várias pessoas na mesma TV/PC, cada uma com seu
   perfil, seu histórico e sua própria conta Simkl. Quem administra o
   aparelho instala as extensões e listas uma vez; os perfis só assistem.

## 4. Plataformas e formatos de entrega

| Plataforma | Formato | Observações |
|---|---|---|
| Linux | **AppImage** e/ou **Flatpak** | Formato preferido do Leandro; sem instalação pesada |
| Windows | Executável instalável/portátil | Mesmo código da versão desktop |
| Android (TV e celular) | **APK** | Extremamente leve; foco em TV fraca e aparelho antigo |
| Navegador (cliente web) | Cliente do modo servidor (seção 6) | Alternativa secundária, não a base |

Interface de TV: navegação por controle remoto (D-pad), foco visível, pouca
animação, imagens em tamanho contido. Interface de PC: mouse/teclado, janelas
e colunas. A lógica é a mesma; a casca muda.

## 5. Arquitetura de dados (quem faz o quê)

| Peça | Serviço | Papel |
|---|---|---|
| Catálogo e busca | Simkl | Espinha dorsal: filme, série, anime por cour (herdado do AniDB) |
| Listas e progresso | Simkl | Assistindo, concluído, planejo assistir, scrobble |
| Imagens e pt-BR | TMDB | Pôster, backdrop, elenco, sinopse traduzida |
| Reserva de nicho | AniList (e MAL) | Quando o Simkl não tem: busca de reserva, guarda o ID externo |
| Último degrau | Entrada manual | Mídia que não existe em base nenhuma |
| Fontes de vídeo | Extensões do usuário | Protocolo de addon estilo Stremio (HTTP + JSON) |
| Legendas | Extensões do usuário | Mesmo modelo |

### Fatos das bases (levantados em 14/12/2026)

- Tamanhos de catálogo de anime (só anime, sem mangá): MAL ~31 mil,
  AniList ~22,7 mil, AniDB ~14,8 mil, Simkl ~14,8 mil (espelha o AniDB),
  TMDB ~8,4 mil animes mapeados.
- AniDB é a base mais antiga (2000) e rigorosa; Simkl herda dela o modelo por
  cour e a cobertura de hentai/OVA (classificação Rx, trava de idade).
- MAL e AniList têm mangá em seção separada (AniList >100 mil, MAL >70 mil);
  Simkl e TMDB não têm mangá. Se um dia o app rastrear mangá, a fonte será
  AniList ou MAL.
- No AniList, conteúdo adulto é opt-in (`isAdult`); a API esconde por padrão
  se o app não pedir explicitamente.
- TMDB é a mais fraca para nicho/adulto; a mais forte em imagem e tradução.

### A ponte de IDs (o coração técnico)

O Simkl guarda os IDs cruzados da obra (TMDB, IMDb, TVDB, MAL, AniList,
AniDB). O app entrega a cada extensão o ID que ela entende, sem a extensão
precisar conhecer o Simkl.

Regra de ouro da API do Simkl: para marcar assistido/scrobblar, **não buscar
antes** — os endpoints de escrita resolvem a obra a partir de IDs + título/ano.
Buscar antes dobra requisições e pode casar o título errado.

### Cotas e cache

- Simkl: grátis 500 req/dia por usuário, PRO 1.000, VIP 10.000;
  velocidade máx. 10 GET/s e 1 POST/s.
- Detalhe de obra e lista de episódios vêm de cache de borda e **não contam**
  na cota diária. Busca e sincronização contam.
- Consequência: cache local obrigatório, debounce na busca, detalhe sem medo.

### Protocolo de extensões

Falar o protocolo de addon do Stremio como cliente (`manifest.json` +
`/catalog`, `/meta`, `/stream`, `/subtitles`) reaproveita o ecossistema de
extensões existente em vez de reinventar fonte de vídeo.

## 6. Modo servidor + cliente web (alternativa secundária)

Ideia do Leandro, 14/12/2026: além dos apps locais, uma **versão servidor**
instalada no computador, que trabalha localmente no PC e entrega as
funcionalidades pela rede; na TV roda só um **cliente web leve**, que recebe
basicamente as imagens/interface pronta.

- **Quando serve:** TV fraca demais para o app local, ou aparelho sem suporte
  ao APK. O PC faz o trabalho pesado (catálogo, cache, extensões, e se
  necessário transcodificação de vídeo); a TV só exibe.
- **Não é a base principal.** O foco é o app local (AppImage/Flatpak, Windows,
  APK leve). O modo servidor é o plano B elegante.
- **Restrições conhecidas dessa rota:**
  - Latência de rede local entra na navegação e no início do vídeo.
  - Vídeo pode precisar de transcodificação no PC se a TV não decodificar o
    formato original (custo de CPU no PC; o Ryzen 4600G do Leandro aguenta
    transcodificação leve/moderada, não milagre).
  - TV aberta (antena) não atravessa: o sintonizador é da TV, não do PC
    (ver seção 8).
  - Segurança: servidor só na rede local por padrão; acesso externo, se um
    dia existir, exige autenticação de verdade. Nunca expor sem senha.
  - O PC precisa estar ligado — óbvio, mas é o custo da alternativa.
- **Desenho sugerido:** o servidor expõe uma API local + cliente web
  (HTML/JS leve, navegável por controle remoto). O mesmo núcleo de catálogo/
  cache/extensões do app desktop é reaproveitado; muda só a entrega.
- **Desenho detalhado (22/12/2026):** estudo Seanime (modelo) × Jellyfin
  (referência) em `docs/servidor-cliente-fino.md` — app servidor em
  segundo plano com painel de configuração (AppImage/Android), acesso pelo
  navegador/launcher, descoberta mDNS/QR sem IP manual, cliente fino na TV
  como navegador isolado de origem única (login aparelho+perfil, D-pad-first,
  config de perfil no cliente, núcleo no servidor) com vídeo nativo, fases
  e riscos. Pedido do Leandro depois de a TCL reiniciar reproduzindo.

## 7. Leveza e desempenho (orçamento)

Metas a validar no protótipo, tendo a TCL fraca como referência:

- APK pequeno, sem bibliotecas pesadas de interface; animações mínimas ou
  desligáveis.
- RAM do app em navegação: o menor possível — a memória é para o player.
  (Meta inicial a medir: dezenas de MB, não centenas.)
- Imagens de pôster em resolução contida e cache em disco com teto.
- Listas virtualizadas (só desenha o que está na tela).
- Nada de processo em segundo plano acordando a TV.
- Funcionar sem conta Google/Play Services quando possível (a TV do Leandro
  roda com Play Services desativado e apps vindos do GitHub — o app tem que
  sobreviver nesse ambiente).

## 8. TV aberta (canais da antena) — com correção registrada

Pergunta do Leandro: o app, instalado na Android TV, poderia mostrar os canais
abertos usando o conversor da própria TV, de forma legal?

Resposta conferida na documentação do Android (corrige uma primeira resposta
otimista demais): **legal sim, mas embutir o sintonizador interno num app
comum, em geral, o Android barra.**

- O TV Input Framework (TIF) e o `TvView.tune()` existem, e listar entradas
  (`TvInputManager`) é livre.
- Porém app de terceiro só enxerga no banco de canais as linhas do próprio
  pacote; ler grade/EPG do sintonizador é só para app do sistema/fabricante.
- App de terceiro exibe o próprio conteúdo ou entradas passthrough (HDMI),
  **não** o sintonizador interno.
- O que launchers como o Monet mostram são canais de recomendação da tela
  inicial, não o sinal da antena.

Rotas reais, da simples à ambiciosa:

1. **Aba "TV aberta" como ponte (v1)** — favoritos cadastrados pelo usuário
   (número + nome); ao tocar, abre o app de TV do sistema. Um toque, legal,
   funciona em qualquer TV. Ao voltar, oferece marcar assistido no Simkl.
2. **HDMI embutido** — receptor externo numa HDMI é passthrough e pode ser
   exibido dentro do app via `TvView`.
3. **Caminho inverso** — o app vira `TvInputService` e publica os próprios
   "canais" (ex.: Continuar assistindo) na grade do app de TV do sistema.
4. **Teste na TCL do Leandro** antes de descartar: listar entradas, tentar
   consultar canais (esperado: vazio), testar abrir a entrada da antena.
   Fabricante às vezes afrouxa; o teste decide.

Nada de gravar, retransmitir ou capturar sinal: mesmo onde exibir é
permitido, é só exibição local do que a antena da casa já recebe.

## 8.1 Descoberta e filtros avançados (o diferencial)

Pedido central do Leandro: não basta buscar por nome — o app precisa de uma
**descoberta de verdade**, superior à do Arvio/Stremio, explorando a
integração profunda com o Simkl e as bases de anime (MAL/AniList como apoio).

Problema real relatado no Arvio: filtrar animes recentes pelo ano de 2026 e
ordenar por data mostra só uma fração (nem um quinto) dos animes que saíram
no ano. Filtro limitado e/ou paginação curta escondem o catálogo. Neste app,
isso é defeito a não repetir: **resultado filtrado tem que ser completo, com
paginação até o fim**, e a tela deve dizer quantos resultados existem.

### Organização da descoberta

Três territórios separados, cada um com seus filtros próprios:

1. **Filmes**
2. **Séries / TV em geral** (inclui dorama de qualquer país)
3. **Anime** (separado, com filtros próprios de anime)

Mais a busca unificada por texto nos três ao mesmo tempo.

### Filtros desejados

- **Ano** (ano exato, intervalo, década) e ordenação por data de lançamento,
  popularidade, nota, mais assistidos, rank.
- **Gênero** — incluindo gêneros próprios de anime (isekai, shounen, seinen,
  slice of life, mecha etc.) e de TV (korean-drama etc.).
- **País de origem** — dorama não é só Coreia: Japão, Taiwan, China, Hong
  Kong e qualquer outro país, de forma livre e precisa.
- **Idioma** original.
- **Serviço de streaming / emissora (network)** — ex.: doramas de tal
  serviço, animes de tal emissora.
- **Tipo/formato** — no anime: TV, filme, OVA, ONA, especial, música;
  em séries: série, minissérie etc.
- **Nota mínima, status** (em exibição, concluído), **temporada do ano**
  (inverno/primavera/verão/outono, essencial para anime).
- Combinação livre de filtros (ex.: anime + 2026 + isekai + ordenado por
  data; série + drama + Taiwan + serviço X).
- **Filtros salvos / coleções inteligentes** do usuário, que atualizam
  sozinhas (ex.: "animes desta temporada que ainda não vi").

### O que a API do Simkl já oferece (conferido em 14/12/2026)

- Browse por gênero com filtros embutidos na rota:
  - Filmes: `/movies/genres/{genre}/{type}/{country}/{year}/{sort}`
  - Séries: `/tv/genres/{genre}/{type}/{country}/{network}/{year}/{sort}`
  - Anime: `/anime/genres/{genre}/{type}/{network}/{year}/{sort}`
  - `sort` inclui `release-date`, popularidade da semana/mês, rank, votos,
    assistidos. País em ISO alpha-2; ano exato ou década.
- `/search/random` com filtros de gênero, ano, país, nota e **serviço**
  (netflix, crunchy, hulu) — útil para "me surpreenda".
- Gêneros próprios por território: 20 de filmes, 38 de TV (inclui
  `korean-drama`), 46 de anime (isekai, shounen, seinen, ecchi etc.).
- Trending e calendário por arquivos CDN (`data.simkl.in`), sem custo de cota.

### Armadilha registrada

A própria documentação do Simkl avisa que os endpoints de browse V1 retornam
itens "magros" (título, ano, pôster, IDs, notas, rank) e **não são
recomendados para apps de TV/console**, porque montar a grade exigiria buscar
o detalhe item a item; eles pedem para aguardar a **API V2 Beta**, com itens
ricos numa chamada só. Decisão a tomar na Fase 1: começar com V1 + cache de
detalhes (aceitável no desktop) e migrar para V2 quando sair, sem desenhar a
interface em volta da limitação da V1.

## 8.2 Área de Canais (TV ao vivo)

Pedido do Leandro: além da TV aberta da antena (seção 8), uma **área de
Canais separada**, reunindo TV ao vivo de todas as fontes que o usuário
trouxer:

- **Listas IPTV / M3U** adicionadas pelo próprio usuário (o app lê a lista,
  organiza por grupo/categoria, guarda favoritos e EPG quando a lista traz
  guia — XMLTV).
- **Canais vindos de extensões** de streaming que oferecem canais ao vivo,
  pelo mesmo protocolo de addon.
- **TV aberta da antena** entra aqui também, na forma que a seção 8 permite
  (ponte para o app de TV do sistema, ou HDMI embutido).
- Favoritos de canal, últimos assistidos, busca dentro dos canais e grade de
  programação (EPG) quando houver fonte de guia.

Regra legal registrada: o app **não embute nem indica lista de canais**. Quem
adiciona a lista é o usuário, por conta dele — mesmo modelo das extensões de
vídeo. Canais abertos/públicos e listas que o usuário já possui são o uso
previsto.

### Grade, numeração única e pastas (desenho do Leandro)

A área de Canais é uma **grade de TV de verdade**, mesclando todas as fontes
numa numeração só, como TV a cabo antiga:

- **Numeração unificada e editável**: canais abertos mantêm o número da
  antena (ex.: Globo 11, Record 8); canais de IPTV/FAST ocupam faixas altas
  (ex.: Pluto TV nos 200+: 203, 214, 215...). O usuário pode renumerar.
- **Pastas/grupos filtráveis**, no espírito dos filtros do Pluto TV:
  Filmes de ação, Suspense, Romance, Animes, canais de YouTube, JoJo etc. —
  vindos dos grupos da lista M3U e/ou criados pelo usuário.
- **Pasta "TV aberta" condicional**: só aparece se o app conseguir capturar
  os canais da antena naquela TV (teste da seção 8). Se não conseguir, a
  pasta não existe e nada quebra — os abertos podem entrar via lista pública
  de canais abertos, se o usuário adicionar.
- Grade com "agora / a seguir", favoritos primeiro se o usuário quiser, e
  busca por nome ou número (digitar o número no controle pula pro canal).

### EPG: de onde vem a grade de horários

O Simkl não é fonte de EPG de canal linear (ele sabe de episódios/estreias,
não da grade da Globo). Fontes reais, em ordem de preferência:

1. **EPG que acompanha a lista do usuário** (URL XMLTV da própria lista;
   casamento por `tvg-id`).
2. **Fontes públicas de XMLTV brasileiro**, ex.: projeto BrazilTVEPG no
   GitHub (grades de canais abertos, pagos e FAST, atualizadas várias vezes
   ao dia) e o gerador aberto iptv-org/epg. São projetos comunitários:
   qualidade e continuidade não são garantidas, então o app trata EPG como
   enfeite bem-vindo, nunca como requisito — canal sem grade continua
   assistível, só mostra "sem programação".
3. **Sinal da antena (ISDB-Tb)**: o guia viaja dentro do próprio sinal
   (tabela EIT), mas ler isso é do app de TV do sistema — volta à limitação
   da seção 8. Se o teste na TCL liberar algo, aproveita; senão, XMLTV cobre.

Atualização do EPG em segundo plano com teto de frequência e cache, para não
pesar em TV fraca.

EPG é **opcional e secundário** — não trava nada. Nas configurações, dentro
da aba de Canais, uma opção "buscar EPG da sua região": a pessoa informa o
país/região dela e o app sugere fontes de XMLTV daquela zona (ex.: Brasil →
fontes brasileiras), sem a pessoa precisar caçar URL na mão. Quem quiser,
cola a própria URL.

E quando um programa/filme assistido num canal puder ser identificado
(pelo EPG ou manualmente), o app oferece **anotar no Simkl da pessoa**:
"você assistiu X no canal Y, marco como assistido?" — sempre com confirmação,
nunca marcando sozinho.

## 8.3 Perfis e contas

Modelo de contas (desenho do Leandro, 14/12/2026) — três camadas:

1. **Conta do app (Firebase), uma só**: é a conta "administradora"/global do
   aplicativo naquela casa. Guarda o bloco de configuração: os perfis
   (nome, ID do avatar), as configurações gerais e personalizadas de cada
   perfil, e as **extensões com seus links e configurações — compartilhadas
   por todos os perfis**, instaladas uma vez só.
2. **Perfis de usuário, vários**: cada pessoa da família tem o seu, dentro
   da conta do app, com nome, avatar por ID, idade/teto, PIN opcional,
   tema, carrosséis e ajustes próprios.
3. **Conta Simkl, uma por perfil**: é a identidade de streaming de cada
   pessoa — histórico, favoritos, listas e progresso vivem nela, únicos por
   perfil. A conta do app não duplica isso.

- **Perfil por pessoa da família**: avatar/nome, histórico próprio, listas
  próprias, favoritos de canal próprios, filtro adulto por perfil (perfil de
  criança nasce travado).
- **Administrador do aparelho**: quem detém a conta do app instala
  extensões, adiciona listas M3U/EPG e mexe nas configurações sensíveis.
  Os outros perfis usam o que já está instalado, sem precisar configurar
  nada — importante para família não-técnica.

### Global × perfil (hierarquia)

Regra do Leandro: **o que não é global é o que está dentro do perfil de
usuário** — configurações particulares daquela pessoa. Todo o resto é
global, organizado dentro da conta única do app.

**Global (conta do app / administrador):**
- Extensões instaladas, links, configuração delas e repositórios.
- Listas M3U/Xtream/Stalker, EPG, grade e numeração de canais.
- Fontes e reprodução: torrent/P2P, debrid, motor do player padrão,
  qualidade/cache.
- A lista de perfis em si (criar, apagar, teto de idade de perfil infantil).
- Aparelhos pareados e sincronização.

**Do perfil (particular de cada pessoa):**
- Nome, avatar por ID, PIN, idade/teto de classificação.
- Conta Simkl conectada — e com ela histórico, favoritos e listas.
- Tela inicial: carrosséis, ordem e listas ativadas.
- Tema, cor de destaque, fonte e escala (se o tema for por perfil —
  decisão anotada na seção de temas).
- Prioridades de áudio/legenda, filtro de conteúdo adulto nas
  recomendações, favoritos de canal e ajustes pessoais do player
  (pulos automáticos, velocidade).

Na dúvida sobre um ajuste novo, a pergunta é: "isso é da casa ou da pessoa?"
Da casa, global e só o administrador mexe; da pessoa, dentro do perfil.

**Herança de configuração**: são duas contas — a do app (Firebase, global)
e a de usuário/perfil (ligada ao Simkl dela). Configuração que a pessoa
**não mexeu** no perfil usa o valor global. Quando ela mexe numa
configuração particular — ex.: pôr esporte nos primeiros carrosséis da
Home dela — nasce um grupo de configuração pessoal só dela, que passa por
cima do global naquele ponto, sem afetar os outros perfis. Voltar ao
padrão é apagar a configuração pessoal e herdar o global de novo.
- Troca de perfil rápida na abertura e no menu, estilo streaming; PIN
  opcional por perfil.
- No modo servidor, os perfis moram no servidor e aparecem em qualquer
  cliente da casa.

## 8.4 Tela inicial montável por perfil

A Home não é fixa: cada perfil monta a própria, nas configurações
("configurar tela inicial"), escolhendo quais fileiras/carrosséis aparecem e
em que ordem. O Simkl oferece muitas listas prontas para ativar; somam-se a
elas as fileiras do próprio app e das extensões.

Fileiras possíveis (exemplos):

- **Banner de destaques** — lançamentos e em alta (filmes, séries, desenhos/
  anime), grande no topo.
- **Continuar assistindo** e **histórico** do perfil.
- **Listas do Simkl** ativáveis: em alta, estreias, próximos episódios,
  recomendações, listas do usuário e listas públicas.
- **Coleções inteligentes** dos filtros salvos (seção 8.1) como fileira.
- **Fileiras de extensões** — catálogos que as extensões oferecem entram como
  carrossel, na posição que o perfil quiser.

**Modelo de cartão**: o padrão do app inteiro é **vertical** (pôster/capa)
para mídias — busca, descoberta, listas — e **quadrado só para canais**.
A exceção configurável é o carrossel da Home: nele a pessoa pode trocar
para horizontal (thumbnail de episódio) ou outro modelo, fileira a fileira.
Fora do carrossel, mantém-se o padrão, sem cada tela inventar o seu.

Exemplo do Leandro: uma pessoa que gosta de esporte coloca, logo abaixo do
histórico, a fileira de canais/jogos de esporte da extensão dela, com os
próximos jogos e horários — a Home dela vira a Home dela, não a de todo
mundo.

### Esporte e jogos ao vivo (suporte a extensões)

Inspirado no que o Arvio faz bem na área de TV: além dos canais IPTV, uma
área/fileira de **jogos** (partidas) separada por modalidade/estilo, onde cada
jogo mostra o canal/fonte disponível para assistir ("está passando tal jogo,
canal X disponível"), com horário dos próximos.

Isso depende das extensões — são elas que oferecem esse tipo de dado. O papel
do app é dar **suporte apropriado** para esse conteúdo: tipo de catálogo
"evento/jogo ao vivo" com horário, modalidade, times e fontes, exibível na
Home, na área de Canais e no Calendário. Extensão que oferecer, aparece;
quem não oferecer, nada quebra.

## 8.5 Extensões e repositórios (lojas)

Decisão do Leandro: o app **não divulga nenhuma extensão** e **não tem
repositório próprio**. Caçar repositório solto por aí não é seguro nem é
trabalho do app. O desenho é:

- **Protocolo compatível com o do Stremio** (manifest.json + recursos
  catalog/meta/stream/subtitles, inclusive tipos `channel`/`tv`): o
  ecossistema de addons que já existe funciona sem ninguém reescrever nada.
  É o caminho "repositório que não tem tanto problema" — protocolo aberto e
  documentado, addon é só um serviço HTTP que responde JSON, não roda código
  no aparelho da pessoa.
- **Instalar extensão por endereço** (colar a URL do manifest), como o
  Stremio faz. Quem traz a extensão é o usuário/administrador.
- **Repositórios instaláveis**: o app aceita adicionar **catálogos de
  addons** (o protocolo tem recurso `addon_catalog` — uma lista de outras
  extensões). Assim, quem quiser o **repositório da comunidade do Stremio**
  instala ele como uma extensão/catálogo, e é isso que libera a navegação e
  busca de extensões dentro do app. Outros repositórios podem ser adicionados
  do mesmo jeito, por endereço.
- Ou seja: **a "loja" não vem no app; ela é instalável**. O app de fábrica não
  recomenda, não lista e não promove extensão nenhuma — só dá o suporte para
  a pessoa procurar extensões do agrado dela nos repositórios que ela mesma
  escolher instalar. Isso protege o app (legal e nas lojas) e protege a
  pessoa (nada entra sem ela pedir).
- Avisos de segurança ao instalar por endereço/repositório de terceiros:
  mostrar de onde vem, o que a extensão declara fazer, e que o conteúdo é
  responsabilidade de quem publica e de quem instala.

## 8.6 Fontes de catálogo: Simkl por padrão, extensões por escolha

- O catálogo **padrão é o do Simkl**, no padrão dele (filmes, séries/TV,
  anime separados, filtros da seção 8.1).
- Catálogos oferecidos pelas **extensões** podem ser adicionados pessoa por
  pessoa/perfil, mas **não vêm ativados por padrão** — a pessoa ativa os que
  quiser, onde quiser (Home, Descoberta, busca).
- **Chave rápida** de ligar/desligar os catálogos de extensões de uma vez,
  ex.: "usar apenas o catálogo do Simkl" — útil para limpar a interface,
  testar o que uma extensão está trazendo, ou voltar ao básico sem
  desinstalar nada.

## 8.7 Configurações (abas)

Há muito mais configuração por vir; as abas já definidas:

- **Vídeo** — ajuste de tela (proporção, cortar/esticar, zoom), qualidade
  preferida/máxima por tipo de conexão, e no futuro **shaders** de imagem
  para aparelhos fortes. Shader nasce **desativado por padrão** e nem é
  oferecido em aparelho fraco.
- **Idiomas e legendas** — idioma do app (português primeiro, mas suporte ao
  máximo de idiomas que der: inglês, espanhol, francês, italiano, russo,
  chinês, japonês...), e **prioridades de mídia**:
  - áudio/dublagem: idioma primário e secundário (ex.: português, senão
    inglês);
  - legendas: primária e secundária, na mesma lógica de queda;
  - essas prioridades valem para ordenar/filtrar fontes e escolher faixa
    automaticamente ao dar play.
- **Legendas (busca)** — além das extensões de legenda do protocolo Stremio,
  suporte a buscar em **serviços de legenda** que cobrem todo tipo de mídia
  (conta da própria pessoa quando o serviço exigir), com ajuste de
  sincronia/tamanho/cor da legenda na tela.
- **Interface** — temas (abaixo), tamanho de fonte/cartões, densidade da grade,
  animações ligadas/desligadas (aparelho fraco agradece), tela inicial
  montável (seção 8.4) e **layout adaptativo** (abaixo).

### Temas e personalização

- **Modo escuro por padrão, com verde como cor padrão de destaque**
  (fundo preto; a pessoa troca para outras cores/paletas quando quiser),
  com **modo claro** disponível para quem prefere, no celular e no PC —
  liberdade de escolher, incluindo seguir o sistema.
- **Cores base de destaque**: vermelho, verde, azul, amarelo, laranja e as
  outras cores padrão — a pessoa escolhe a cor e o app inteiro acompanha
  (foco, botões, destaques), combinando com escuro ou claro.
- **Logo abaixo, paletas prontas** dos conjuntos de cores mais conhecidos,
  como temas nomeados: **Dracula, Catppuccin, Tokyo Night, Gruvbox, Nord,
  Rosé Pine, Everforest, Solarized** — escolher e pronto, sem montar cor
  por cor.
- **Fonte e escala**: escolha/tamanho da fonte e **escala da interface**
  (aumentar/diminuir tudo junto), além do tamanho de cartões e densidade da
  grade. Conversa com acessibilidade e com TV longe do sofá.
- **No PC, pegar as cores do próprio computador**: ler a paleta gerada por
  ferramentas como **pywal** e sistemas de cores de dotfiles (ex.: Noctalia),
  para o app combinar com o resto do sistema da pessoa. Se o arquivo de
  cores mudar, o app acompanha. É o mesmo espírito do app de chat com pywal
  que o Leandro quer para o Linux dele.
- **No Android**, cor dinâmica do sistema (Material You) como opção, ao lado
  das paletas fixas.
- **Dois estilos de interface escolhíveis** (decidido em 14/12/2026):
  **vidro** — blur equilibrado, vidro escuro no tema escuro e vidro claro no
  tema claro, pegada macOS/iOS, nunca totalmente transparente — e
  **Material** (Material 3 / Material You, do Google), respeitando a lógica
  de cor dinâmica do sistema. Mesmas telas, duas peles. Blur custa
  processamento: em aparelho fraco ele precisa ser leve ou desligável.
- **O player não muda com o estilo**: a interface de vídeo aprovada
  (minimalista, vidro escuro translúcido, pular abertura/encerramento
  flutuante à direita, sombra degradê só no topo) é fixa, seja o restante do
  app Material ou vidro.
- **Ícones e texto**: ícones SVG de uma cor só, livres inclusive para uso
  comercial (família tipo Lucide), e fonte aberta completa (cedilha, til,
  suporte real a vários idiomas), com tamanho configurável e padrão
  compacto, sem tomar espaço.
- Tema é por perfil ou por aparelho? A decidir — gosto é da pessoa, mas a TV
  da sala é de todo mundo.

### Layout adaptativo: um app, quatro interfaces

Nada de um aplicativo para TV, outro para celular, outro para tablet: é o
**mesmo app**, com layouts de interface por tipo de aparelho.

- **Automático por padrão**: o app identifica o aparelho/espaço de tela e se
  ajusta sozinho.
- **Manual nas configurações de aparência**: a pessoa pode forçar
  **celular, tablet, TV ou computador**, se o automático não agradar.
- Trocar de layout **não remove nada**: mesmas telas, catálogos, perfis e
  funções — só reajusta a apresentação e a usabilidade ao aparelho.
- **TV** = controle remoto: foco grande e visível, navegação
  cima/baixo/esquerda/direita + botão do meio, texto legível de longe.
  Gramática registrada em `docs/tv-dpad-acessibilidade.md`:
  seta só navega e nunca altera valor; OK entra em edição/age;
  Voltar cancela edição ou recua um nível. Cartazes visíveis
  configuráveis (padrão TV 4). Referência de comportamento do
  Arvio em `docs/navegacao-arvio-tv.md` e Nuvio/Stremio em
  `docs/navegacao-nuvio-stremio-tv.md`, sem copiar código/layout:
  Nuvio organiza profundidade, Stremio contém o caminho, Arvio
  refina o foco.
- **Computador tem interface própria, não é "TV grande"**: mouse e teclado
  mudam tudo — hover, clique direito, atalhos, rolagem, janelas/painéis
  lado a lado, densidade maior de informação. Erro comum de outros apps é
  ver a tela grande do PC e entregar interface de TV; aqui é proibido.
- **Celular** = toque, uma coluna, navegação inferior; **tablet** = toque
  com mais espaço, grade mais larga e painéis quando couber.
- **Reprodução / fontes** — suporte a **torrent/P2P** e a **serviços de
  debrid** (conta da própria pessoa), ligar/desligar cada tipo de fonte,
  limites de banda/cache. Nada disso vem pré-configurado com conta de
  ninguém.
- **Canais** — listas M3U, EPG por região (seção 8.2), numeração.
- **Perfis e contas** — Simkl por perfil, administrador, PIN (seção 8.3).
- **Extensões e repositórios** — instalar por endereço, catálogos instaláveis
  (seção 8.5), chave rápida de catálogos de extensão (seção 8.6).

Localização é princípio, não enfeite: app brasileiro em português, mas
preparado para o mundo — idiomas da interface, EPG por região, prioridades de
áudio/legenda e filtros por país andam juntos.

## 8.8 O que Stremio, Nuvio e Arvio têm e ainda não estava aqui

Pesquisa feita em 14/12/2026 a pedido do Leandro, comparando os três com este
documento. Itens abaixo são **candidatos** — entram no desenho, mas a
prioridade de cada um é decisão dele:

**Player e reprodução**
- Pular abertura/recap/encerramento (dados tipo IntroDB/AniSkip), automático
  ou por botão; cartão "a seguir" com contagem nos créditos e autoplay do
  próximo episódio ligável/desligável.
- Lembrar áudio e legenda escolhidos **por série**, aplicando no próximo
  episódio.
- Decodificação por hardware, casamento de taxa de quadros com a TV
  (frame-rate matching), tamanho de cache configurável, player externo
  opcional, estatísticas de reprodução ("stats for nerds").
- Trailers na página do título e prévia opcional ao focar o cartão.
- Mini-player/Picture-in-Picture: canal ou vídeo continua enquanto navega.
- Transmitir para TV (Chromecast e afins) a partir do celular/PC.

**Biblioteca e fontes pessoais**
- Arquivos locais e de rede (pasta do PC/NAS) como fonte.
- ~~Servidores de mídia pessoais (Jellyfin, Plex, Emby)~~ — **recusado pelo
  Leandro em 14/12/2026**: foco total no Simkl, sem espalhar.
- ~~Coleções importáveis de TMDB, Trakt, MDBList~~ — **recusado** pelo mesmo
  motivo: só Simkl. (Notas/avaliações nos pôsteres continuam possíveis com
  dados do próprio Simkl.)
- Notificações de episódio novo do que a pessoa acompanha.
- Download para assistir offline (celular/tablet), onde a fonte permitir.

**Canais/IPTV**
- Além de M3U: Xtream Codes e portal Stalker, catch-up/replay quando o
  provedor oferece, categorias ocultáveis, limite de conexões por lista
  (respeitar conta com 1 conexão), prévia do canal ao navegar na grade.

**Conta, sincronização e família**
- Sincronização entre aparelhos além do Simkl: perfis, extensões, ordem dos
  catálogos e configurações — opcional, com opção auto-hospedada (modo
  servidor já cobre parte disso). Pareamento por QR code para não digitar
  senha com controle remoto.
- Celular como controle/teclado da TV (QR code abre controle no navegador).
- Controle parental de verdade: aprovar título/coleção por perfil de
  criança, além do filtro adulto.
- Abas visíveis configuráveis por perfil; cor de destaque do app.
- Backup/exportação e importação da configuração inteira (arquivo), para
  trocar de aparelho sem refazer tudo.
- Protetor de tela com pôsteres do continuar assistindo/em alta (nunca
  canal ao vivo).
- Privacidade: telemetria/relatório de erro **desligados por padrão**,
  ligáveis por escolha; página "sobre" com licenças e créditos.

**Fontes avançadas**
- Usenet como tipo de fonte, ao lado de torrent/P2P e debrid.
- Ordenação/filtro de fontes por regras da pessoa (qualidade, idioma,
  tamanho, provedor) e escolha automática da melhor fonte ("smart choice")
  para quem não quer ver lista.

## 8.9 Conta, modo anônimo e o problema da sincronização

Decisões do Leandro (14/12/2026):

- **Foco só no Simkl.** Nada de Jellyfin/Plex/Emby, TMDB, Trakt ou MDBList
  como serviços do app. (TMDB só como fonte de imagens/metadados de apoio,
  como já estava — não como conta/catálogo do usuário.)
- **Primeira abertura** (ordem refinada mais abaixo, na conta do app
  primeiro): conta do app ou modo anônimo primeiro; conectar o Simkl é
  opcional e destrava biblioteca/histórico.
- **Modo anônimo**: opção de usar sem conta; histórico e progresso ficam
  **só no aparelho**, sem serviço de nuvem nenhum. A ideia não é oferecer
  nuvem como produto — é oferecer o app.
- **O problema**: o Simkl guarda listas/progresso, mas **não guarda a
  configuração do app** — perfis, extensões instaladas e principalmente a
  **configuração das extensões**, que se faz pelo celular (configurar pela
  TV, com controle remoto, não dá certo) e precisa chegar pronta na TV.
  E a sincronização tem que ser **nos dois sentidos**: mudou na TV, muda no
  celular; mudou no celular, muda na TV.

Caminhos, do mais simples ao ideal (decisão em aberto):

1. **Pareamento local celular ↔ TV** (QR code, mesma rede): o celular vira
   a "conta" da casa — configura tudo nele e envia para a TV; a TV pode até
   exigir parear com o celular na primeira abertura. Sincronização direta
   entre aparelhos, sem nuvem e sem custo. Limite: aparelhos precisam se
   encontrar na rede de vez em quando.
2. **Exportar/importar configuração** (arquivo ou QR/link): resolve a
   instalação inicial, não a sincronização contínua. Bom complemento.
3. **Modo servidor** (seção do servidor): o PC da casa guarda perfis e
   configurações; celular e TV são clientes. É a nuvem da própria casa.
4. **Serviço de nuvem próprio** (como o Nuvio tem): o ideal de uso — conta
   do app, tudo sincroniza de qualquer lugar. Refinamento do Leandro
   (14/12/2026): a nuvem **não guarda nada pesado** — é literalmente um
   **bloco de texto (JSON) com as configurações de cada perfil**: extensões,
   configuração delas, ordem dos carrosséis, favoritos de canal, ajustes.
   Isso é minúsculo (dezenas de KB por perfil), então um plano gratuito de
   backend pode sustentar o começo por muito tempo. Continua opcional: modo
   anônimo e pareamento local funcionam sem ele.

### Conta do app primeiro, Simkl depois (desenho do Leandro)

- A pessoa cria **login do próprio aplicativo** primeiro. Essa conta é a
  identidade dela no app: perfis, configurações e catálogo particular dela
  sincronizam por ela, em qualquer aparelho.
- O **Simkl entra depois, como conexão opcional**: catálogo, capas, textos,
  listas e progresso. Sem conectar o Simkl, o app já funciona com a conta
  própria para navegar e assistir; conectando, ganha a biblioteca e o
  histórico, que vivem no Simkl — que a pessoa pode usar em outros
  aplicativos, sem depender deste. Nada fica refém: sair do app não apaga
  a vida dela no Simkl, e vice-versa.
- Modo anônimo continua existindo para quem não quer conta nenhuma.
- **Login com Google** como caminho principal da conta do app (Firebase
  oferece isso nativo; o Leandro já usou Firebase em projetos de plataforma
  de RPG e conhece o plano gratuito). E-mail/senha como alternativa.
- **Trava do Simkl para a biblioteca** (ideia do Leandro, 14/12/2026):
  histórico, favoritos, episódios assistidos e listas são **exclusivos do
  Simkl** — para ter perfil de streaming com histórico, a pessoa conecta o
  Simkl. Assim o arquivo na nuvem do app encolhe para **só configuração**
  (perfis, extensões e configuração delas, ajustes, carrosséis): nada de
  histórico duplicado em dois lugares, nada de sincronizar o que o Simkl já
  sincroniza. Sem Simkl conectado: navega e assiste, mas sem biblioteca/
  histórico salvos (ou só o continuar-assistindo local do aparelho, a
  decidir).
- **Perfil com idade**: cada perfil declara se é infantil ou adulto e, se
  infantil, o teto de classificação (Livre, 10, 12, 14, 16) — perfil
  "Livre" só vê Livre, perfil de 10 anos só vê até 10, e assim por diante,
  em catálogo, busca, canais e recomendações. Perfil **adulto vê tudo**,
  incluindo 18+. Classificação vem dos metadados (Simkl/TMDB de apoio);
  título sem classificação conhecida fica fora do perfil infantil por
  padrão (seguro antes de completo), com liberação manual do administrador
  se ele quiser.
- **Filtro de conteúdo adulto por perfil** (pornografia, hentai e afins):
  por padrão **não mostrar nas recomendações**/Home/descoberta; a pessoa pode
  ativar nas configurações do perfil se quiser receber. A **busca não é
  restringida** no perfil adulto — só aparece o que a pessoa pesquisou, ela
  sabe o que está procurando. Histórico, favoritos e "planejo assistir"
  também não são restringidos: se a pessoa marcou, é responsabilidade dela,
  não do app. O filtro é sobre o que o app **empurra** (recomendação), não
  sobre o que a pessoa **puxa** (busca e biblioteca dela).
- **PIN por perfil, opcional**: desligado por padrão; quem quiser coloca um
  PIN no próprio perfil e ninguém mais entra nele, mesmo com a conta do app
  compartilhada pela família na mesma TV. Não é cofre de banco — é privacidade
  doméstica: cada um com seu perfil, seu PIN se quiser, seu histórico.
- **Avatar por ID, sem upload**: a foto do perfil vem de um conjunto de
  avatares oferecido pelo próprio app; na nuvem guarda-se só o identificador
  ("avatar X"), e cada aparelho já sabe qual imagem é. Zero arquivo de imagem
  sincronizado, bloco de configuração ainda menor. (Foto própria enviada
  pela pessoa fica fora do desenho por enquanto — é o que engorda nuvem e
  traz moderação junto.)

### Login na TV sem Play Services (conexão conferida em 14/12/2026)

Armadilha que cruza três decisões já tomadas: **login com Google como
caminho principal** da conta do app, **funcionar sem Play Services** (a TCL
do Leandro roda com ele desativado) e **código aberto**. No Android, o
login com Google do Firebase passa pelo Credential Manager com a biblioteca
de autenticação do Play Services — ou seja, ele não pode ser o único
caminho na TV. Desenho registrado:

- **Simkl já resolve a parte dele**: a AUTH V2 tem fluxo de dispositivo
  (RFC 8628) feito para TV — a TV mostra QR code/código de 8 caracteres, a
  pessoa aprova no celular, a TV recebe os tokens. Sem `client_secret`,
  sem navegador na TV, sem Play Services. Pedir escopo `media:write` para
  scrobble/marcar assistido. Ao registrar o app no Simkl, escolher o tipo
  **Mobile, desktop & browser apps** (não o tipo só-TV): ele permite os
  dois fluxos, navegador no celular/PC e código na TV, e o tipo não pode
  ser trocado depois.
- **Conta do app na TV entra por pareamento — caminho principal decidido
  pelo Leandro em 14/12/2026**: na primeira abertura, o app pede acessar,
  criar conta ou entrar anônimo. No celular, criar conta é com Google (ou
  e-mail/senha). Na TV, ele mostra QR code e pede para configurar pelo
  celular; a pessoa cria/entrar na conta de usuário no celular e aprova o
  pareamento — o mesmo gesto do Simkl, sem digitar senha com controle
  remoto. O pareamento precisa autorizar a TV
  sem transferir token de atualização em texto puro; o desenho fino disso
  (sessão efêmera cifrada, validade, revogar aparelho) é decisão de
  implementação registrada nas decisões em aberto.
- **E-mail/senha como reserva** em qualquer aparelho, inclusive TV: a API
  REST do Firebase Auth aceita login e-mail/senha por HTTPS, sem depender
  do login com Google do aparelho. Digitar no controle é ruim, mas é a
  saída para quem não tem celular por perto.
- **Não usar o fluxo de código do Google como base**: ele existe para TVs
  (código digitado no navegador), mas a troca do código exige
  `client_secret` — e segredo embutido em app aberto e distribuído não é
  segredo. Só valeria com um backend mínimo fazendo essa troca, o que
  contraria a nuvem leve/gratuita; fica como último recurso, não desenho.

### Viabilidade do "bloco de texto" em plano gratuito (checagem 14/12/2026)

- **Supabase Free**: 500 MB de banco, 50 mil usuários ativos/mês, login
  pronto. A 50 KB por perfil, 500 MB ≈ 10 mil perfis. Pegadinhas: projeto
  pausa após 1 semana sem atividade, sem backup automático, e-mail de login
  limitado (precisa SMTP próprio para cadastro de verdade).
- **Cloudflare Workers + D1 Free**: 100 mil requisições/dia, banco de 5 GB
  (500 MB por banco), sem pausa por inatividade. Login precisa ser montado.
- **Firebase Spark**: 1 GiB, 50 mil leituras/20 mil escritas por dia, login
  pronto para 50 mil usuários/mês. Pegadinha: estourou a cota do dia, para
  até virar o dia.
- Ou seja: **dá certo de graça no começo**, com folga para milhares de
  pessoas. O custo aparece se crescer — e aí o desenho precisa prever saída
  (exportar tudo, auto-hospedar o mesmo serviço) para ninguém ficar refém
  de plano gratuito que muda de regra.
- Segurança: o bloco de configurações vai **cifrado**; ideal é cifragem de
  ponta a ponta (a nuvem guarda texto ilegível, chave derivada da senha da
  pessoa). Troca honesta: esqueceu a senha, a configuração cifrada não se
  recupera — só recomeça. Decidir isso antes de lançar.

Em qualquer caminho: configuração de extensão pode conter chave/conta da
pessoa — transferência sempre cifrada e só entre aparelhos dela, nunca em
texto puro, nunca para servidor de terceiros sem ela saber.

## 8.10 Profundidade de configuração (não é só o resumo)

Registro do Leandro: muita coisa neste documento foi citada por cima, mas na
hora de construir precisa da configuração **precisa e completa** de cada
área. Exemplos que ele nomeou:

- **IPTV/canais**: M3U, Xtream Codes, Stalker e catch-up cada um com suas
  telas próprias — servidor, usuário, qualidade/formato de saída, EPG,
  limite de conexões, categorias, atualização da lista. Nada de campo único
  genérico fingindo que serve para tudo.
- **Player**: automação de pulo de abertura, recapitulação e encerramento
  (automático, por botão ou desligado, por perfil e por série), **marcas na
  barra de progresso** mostrando onde começa/termina cada trecho, botão
  "pular" aparecendo no trecho, além de tudo da seção 8.7/8.8.
- Regra geral: quando este documento disser "configuração de X", leia-se a
  configuração inteira que um usuário avançado esperaria de X, com padrão
  simples para quem não quer mexer. Simples por fora, completo por dentro.

### Lacunas restantes lembradas na revisão de 14/12/2026

Para decidir quando quiser, sem pressa:

- **Acessibilidade**: fonte grande, alto contraste, leitor de tela, reduzir
  movimento — conversa com layout adaptativo e aparelho fraco.
- **Busca por voz** no controle/celular, onde o aparelho oferece.
- **Atualização do app** fora de loja (APK/AppImage): aviso e caminho seguro
  de atualização, sem quebrar configuração.
- **Diagnóstico**: tela de "o que está acontecendo" (extensão falhou, lista
  caiu, EPG velho) e log exportável para pedir ajuda, sem vazar chave.
- **Importar de outros apps**: trazer extensões/configuração de Stremio,
  Nuvio ou Arvio por arquivo/endereço, para a pessoa não começar do zero.
- **Nome do app** e identidade visual — ainda em aberto nas decisões.
- **Primeira configuração guiada**: conta do app, conectar Simkl, perfis,
  extensões/listas — sem transformar a abertura num formulário infinito.
- **Página de detalhe completa**: sinopse, elenco, temporadas/episódios,
  relacionados, onde assistir, avaliações e ações de lista num lugar só.
- **Busca com sugestões e histórico** por perfil, respeitando o teto de
  idade do perfil infantil.

## 8.11 Motor do player (pesquisa e recomendação, 14/12/2026)

Pedido do Leandro: player local, aberto, extremamente leve e que pegue o
máximo de tipos de mídia — ao vivo de lista M3U, arquivos comuns (MP4, WebM,
MKV...), streaming adaptativo e o que mais aparecer.

Não existe um motor único perfeito; o desenho recomendado é **dois motores
atrás de uma interface só**, com troca automática:

- **Android/TV — Media3 (ExoPlayer) como padrão**: aberto (Apache), leve,
  usa os decodificadores de hardware do aparelho (poupa RAM/CPU/bateria —
  essencial na TV fraca), e é o melhor em streaming adaptativo: **HLS
  (M3U8), DASH, SmoothStreaming, RTSP**, além de MP4/MKV/WebM/TS e DRM
  Widevine quando a fonte legítima exigir. Limite: codec que o aparelho não
  tem, ele não inventa (DTS/TrueHD e formatos raros podem falhar).
- **Android/TV — libmpv (FFmpeg) como reserva**: aberto, carrega os próprios
  decodificadores e toca praticamente tudo que o FFmpeg conhece — container
  e codec raros, áudio DTS/TrueHD, legenda ASS/SSA com estilo completo via
  libass (anime/fansub agradece), shaders GLSL no futuro. Pesa mais no APK e
  pode gastar mais CPU; por isso é reserva, não padrão. Se o Media3 falhar
  num arquivo, o app tenta o libmpv sozinho, sem a pessoa ver erro.
- **Desktop Linux/Windows — libmpv**: mesmo motor da reserva, uma base só,
  formatos máximos, shaders e configuração fina. No PC o peso dele não é
  problema.
- **Cliente web (modo servidor)**: player do navegador (MSE + hls.js/dash.js)
  — o mais limitado em formato; quando o navegador não der conta, o servidor
  transcodifica (restrição já registrada na seção 6).
- **Player externo** continua como opção nas configurações, para quem
  preferir o seu.
- **Escolha do motor nas configurações**: Automático (padrão — o app decide
  pelo arquivo/fonte e troca sozinho se falhar), Media3, libmpv ou externo,
  para quem sabe o que quer ou precisa contornar um aparelho específico.

Cuidados registrados: licença do libmpv/FFmpeg depende de como é compilado
(LGPL/GPL) — escolher compilação compatível com a licença que o app tiver;
decodificação por software em TV fraca engasga em 4K/HEVC pesado em qualquer
motor, então hardware primeiro sempre; medir RAM e abertura na TCL com os
dois motores antes de fechar.

## 9. Telas do MVP

Navegação principal (inspirada no que Arvio/Stremio fazem bem, sem copiar):
**Início · Busca/Descoberta · Canais · Calendário · Minha lista · Perfil/
Ajustes**.

1. **Início** — montável por perfil (seção 8.4): banner de destaques,
   continuar assistindo, histórico, listas do Simkl ativáveis, fileiras de
   extensões e de esporte, na ordem que o perfil escolher.
2. **Busca e Descoberta** — busca por texto nos três territórios ou separado
   (Filmes / Séries-TV / Anime), com os filtros avançados da seção 8.1,
   paginação completa e contagem de resultados.
3. **Detalhe** — pôster/backdrop, sinopse, episódios por cour no anime,
   botão de lista, fontes das extensões.
4. **Minha lista** — listas do Simkl, sem duplicar estado local.
5. **Canais** — área de TV ao vivo da seção 8.2: listas M3U do usuário,
   canais de extensões, favoritos, EPG e a ponte da TV aberta (seção 8).
6. **Calendário** — estreias e episódios por dia/semana, a partir do Simkl
   (anime e séries que o usuário acompanha + estreias em geral). O Simkl tem
   endpoints de "no ar hoje/amanhã" e estreias para anime e TV, e arquivos
   CDN de calendário — custo de cota baixo ou zero.
7. **Perfil/Ajustes** — troca de perfil e abas de configuração da seção 8.7
   (vídeo, idiomas/legendas com prioridades primária/secundária, interface,
   reprodução/P2P/debrid, canais, perfis/contas, extensões/repositórios).

## 10. Roadmap por fases

### Fase 0 — Atalho de validação (opcional, barato)
Addon de catálogo Simkl para o Stremio/Arvio existente, testando a busca
melhor dentro do que já funciona. Se encantar, o app próprio é o passo
seguinte; se não, economizou o projeto inteiro.

### Fase 1 — Protótipo de busca e descoberta
Buscar no Simkl e mostrar resultado com status, numa plataforma só (sugestão:
desktop), já com os filtros da seção 8.1. Prova a tese "buscador melhor" sem
player nenhum.
Critérios de pronto: (a) buscar anime nichado e filme pelo mesmo campo e
achar, com o status da lista do Leandro aparecendo; (b) filtrar animes de
2026 ordenados por data e ver o catálogo completo do ano, paginando até o
fim — o caso que o Arvio falha; (c) filtrar doramas por país além da Coreia
(Japão, Taiwan, China, Hong Kong).

### Fase 2 — Detalhe + listas
Abrir obra, episódios (cour no anime), marcar assistido, scrobble manual.
Cache local funcionando e cota sob controle.

### Fase 3 — Extensões e player no desktop
Cliente do protocolo de addon, fontes e legendas, player embutido.
AppImage/Flatpak para Linux e build Windows.

### Fase 4 — APK leve para TV/Android
Interface de controle remoto, orçamento de RAM da seção 7, teste real na TCL
fraca e em aparelho antigo. Área de Canais (M3U do usuário + extensões) e
ponte da TV aberta + teste do TIF na TCL. Calendário entra aqui ou na Fase 2,
conforme o custo — os dados já vêm do Simkl.

### Fase 5 — Modo servidor + cliente web
Servidor local no PC reaproveitando o núcleo; cliente web leve para TV fraca.
Só rede local, com autenticação.

### Fase 6 — Refinos
Busca de reserva AniList/MAL para nicho, entrada manual, filtro adulto com
confirmação de idade, caminho inverso do TIF (canais próprios na grade),
talvez mangá via AniList.

## 11. Riscos e armadilhas conhecidas

- **Numeração de episódio:** cour (Simkl/AniDB) × temporada (TMDB) nunca casa
  1 para 1; temporada dividida em dois cours é o caso que quebra. No anime, o
  modelo principal da tela é o cour.
- **Mapeamento entre bases:** nem todo título tem todos os IDs; fonte que só
  entende IMDb fica sem resultado para anime sem IMDb. Mostrar com
  honestidade, sem fingir que não há fonte.
- **Parte legal:** catálogo/rastreamento limpos; fonte de vídeo só por
  extensão do usuário. Publicação em loja exige filtro adulto desligado por
  padrão.
- **Cota do Simkl:** cache mal feito transforma 500/dia em teto rápido.
- **TV fraca:** qualquer biblioteca pesada de interface mata a proposta.
  Medir RAM e tempo de abertura na TCL desde o primeiro APK.
- **Sem Play Services:** não depender de serviços do Google para funcionar.

## 12. Decisões em aberto

- [ ] Stack: núcleo compartilhado (ex.: Rust ou Kotlin Multiplatform) com
      cascas nativas leves, ou código separado por plataforma? Critério:
      leveza no Android e reaproveitamento no desktop/servidor.
- [~] Player: recomendação registrada na seção 8.11 (Android Media3 padrão
      + libmpv reserva, desktop libmpv, web MSE). Falta validar na TCL fraca
      e fechar licença da compilação.
- [ ] Nome do app.
- [ ] Conta Simkl de desenvolvedor e registro do app na API (AUTH V2,
      tipo Mobile/desktop/browser para ter fluxo de navegador e de código
      na TV; escopo `media:write`).
- [ ] O atalho da Fase 0 (addon) vem antes ou pula direto para o app?
- [ ] Sincronização: pareamento local, nuvem leve (Firebase) ou os dois —
      e cifragem de ponta a ponta com o risco de senha esquecida?
- [ ] Pareamento da TV na conta do app (seção 8.9): como autorizar a TV a
      partir do celular/PC já logado sem transferir token em texto puro —
      sessão efêmera cifrada, validade e revogação de aparelho.
- [ ] Sem Simkl conectado, existe "continuar assistindo" só local?
- [x] Licença: **código aberto**, decidido pelo Leandro em 14/12/2026.
      Falta escolher qual licença exata, casando com libmpv/FFmpeg.
- [ ] Canal de distribuição exato (lojas, GitHub, site próprio).
- [ ] Prioridade dos candidatos da seção 8.8 — o que é essencial, o que é
      enfeite para depois.
- [x] Uso pessoal ou publicar? **Decidido em 14/12/2026:** feito para outras
      pessoas instalarem e usarem por conta delas, em modo aberto — não é
      só para o Leandro. (Canal de distribuição exato ainda em aberto.)

## 13. Fontes consultadas

- Simkl API — busca: https://api.simkl.org/api-reference/simkl/search-by-text
- Simkl API — limites: https://api.simkl.org/resources/rate-limits
- Simkl API — endpoints: https://api.simkl.org/all-endpoints
- Protocolo de addon do Stremio: https://stremio.github.io/stremio-addon-sdk/protocol.html
- AniList API — isAdult: https://docs.anilist.co/reference/object/media
- TV Input Framework — limites de terceiros:
  https://android.googlesource.com/platform/docs/source.android.com/+/1edb35fb296ebfaabe765a1839765f8a43336def/src/devices/tv/index.jd
- Build TV input services: https://d.android.com/training/tv/tif
- TvContract: https://developer.android.com/reference/android/media/tv/TvContract
- Simkl API — fluxo de dispositivo/PIN (AUTH V2):
  https://api.simkl.org/api-reference/oauth2-device
- Firebase Authentication — login com Google no Android:
  https://firebase.google.com/docs/auth/android/google-signin
- Google Sign-In para TVs e aparelhos de entrada limitada:
  https://developers.google.com/identity/gsi/web/guides/devices

## 14. Histórico de mudanças deste documento

- **14/12/2026** — Criação. Consolida: ideia do app com Simkl, comparação de
  bases (MAL/AniList/AniDB/Simkl/TMDB), nicho/adulto, cotas e cache, ponte de
  IDs, protocolo de extensões, TV aberta (com correção sobre o TIF), e os
  pedidos novos do Leandro: documento vivo para IA de programação, PC + TV,
  modo servidor com cliente web como alternativa secundária, AppImage/Flatpak
  + Windows + APK para aparelhos antigos, Android extremamente leve para
  sobrar RAM para o vídeo.
- **14/12/2026 (tarde)** — Seção 8.1: descoberta e filtros avançados como
  diferencial (territórios separados Filmes / Séries-TV / Anime; filtros de
  ano, gênero, país, idioma, serviço/emissora, tipo, nota, temporada;
  paginação completa), a partir do problema real do Arvio ao filtrar animes
  de 2026. Registrado o que a API do Simkl já oferece e o aviso dela sobre
  os endpoints de browse V1 não serem ideais para TV (aguardar V2 Beta).
- **14/12/2026 (tarde)** — Área de Canais separada (listas IPTV/M3U do
  usuário, canais de extensões, EPG, favoritos; app não embute lista),
  navegação principal definida (Início, Busca/Descoberta, Canais, Calendário,
  Minha lista, Perfil/Ajustes) e tela de Calendário a partir dos dados do
  Simkl.
- **14/12/2026 (tarde)** — Grade de canais mesclada com numeração única
  editável (abertos no número da antena, IPTV/FAST nas faixas altas),
  pastas/filtros estilo Pluto TV, pasta "TV aberta" condicional à captura
  funcionar na TV, e fontes de EPG (XMLTV da lista, projetos públicos
  brasileiros como BrazilTVEPG; Simkl não é fonte de EPG linear).
- **14/12/2026 (tarde)** — App pensado para outras pessoas instalarem e
  usarem por conta delas (modo aberto); perfis de família com histórico e
  conta Simkl próprios, administrador instala extensões/listas uma vez;
  EPG opcional com busca por país/região nas configurações de Canais;
  programa de canal identificado pode ser anotado no Simkl com confirmação.
- **14/12/2026 (tarde)** — Tela inicial montável por perfil (banner de
  destaques/lançamentos, continuar assistindo, histórico, listas do Simkl
  ativáveis nas configurações, carrosséis ordenáveis por perfil) e suporte a
  extensões de esporte/jogos ao vivo (modalidades, horários, canal
  disponível), inspirado na área de jogos do Arvio.
- **14/12/2026 (tarde)** — Lojas de extensões: app não divulga extensão nem
  tem repositório próprio; protocolo compatível com o do Stremio, instalação
  por endereço e repositórios/catálogos de addons instaláveis (inclusive o
  da comunidade do Stremio) liberando a busca de extensões dentro do app.
- **14/12/2026 (tarde)** — Catálogo padrão Simkl; catálogos de extensões
  opt-in por perfil com chave rápida "só Simkl". Abas de configuração:
  vídeo (ajuste de tela, shaders futuros desativados por padrão), idiomas
  (app multilíngue, português primeiro; prioridades de áudio e legenda
  primária/secundária), busca de legendas em serviços além das extensões,
  interface, reprodução com suporte a torrent/P2P e debrid, canais, perfis,
  extensões.
- **14/12/2026 (tarde)** — Layout adaptativo num app só: automático por
  padrão, manual nas configurações de aparência (celular/tablet/TV/
  computador), sem remover função nenhuma; interface de computador própria
  para mouse/teclado, nunca "TV grande".
- **14/12/2026 (tarde)** — Pesquisa comparativa Stremio/Nuvio/Arvio: lista de
  candidatos que faltavam (pular abertura, lembrar áudio/legenda por série,
  trailers, mini-player, cast, arquivos locais, Jellyfin/Plex/Emby, coleções
  importáveis, notificações, offline, Xtream/Stalker/catch-up, sincronização
  com QR, celular-controle, controle parental, backup de configuração,
  protetor de tela, privacidade desligada por padrão, Usenet, escolha
  automática de fonte). Prioridade de cada um é decisão do Leandro.
- **14/12/2026 (tarde)** — Foco só no Simkl: recusados Jellyfin/Plex/Emby e
  TMDB/Trakt/MDBList como serviços. Primeira abertura pede conectar o Simkl,
  com modo anônimo local sem nuvem. Problema aberto: sincronizar perfis e
  configuração de extensões celular↔TV nos dois sentidos (Simkl não guarda
  isso); caminhos registrados — pareamento local por QR, exportar/importar,
  modo servidor, nuvem própria como horizonte opcional.
- **14/12/2026 (tarde)** — Nuvem leve: só um bloco de texto (JSON) de
  configurações por perfil, viável em plano gratuito (Supabase/Cloudflare/
  Firebase checados, com pegadinhas anotadas). Login do próprio app
  primeiro; Simkl como conexão opcional depois, portátil para outros apps;
  anônimo continua. Bloco cifrado, ideal ponta a ponta.
- **14/12/2026 (tarde)** — Firebase como candidato forte (Leandro já usou,
  login com Google nativo). Biblioteca/histórico/favoritos exclusivos do
  Simkl, com trava: sem conectar o Simkl, sem perfil de streaming salvo;
  nuvem do app guarda só o arquivo de configuração.
- **14/12/2026 (tarde)** — Avatar de perfil por ID de um conjunto do próprio
  app, sem upload de foto: sincroniza só o identificador.
- **14/12/2026 (tarde)** — Perfil infantil com idade e teto de classificação
  (só mostra daquela idade para baixo; sem classificação fica fora por
  padrão). Profundidade de configuração registrada: IPTV (M3U/Xtream/
  Stalker/catch-up) e player (pulos automáticos com marcas na barra e botão)
  precisam das configurações completas, não do resumo.
- **14/12/2026 (tarde)** — Tetos Livre/10/12/14/16 e adulto vê tudo,
  incluindo 18+. Filtro de pornografia/hentai por perfil, desligado nas
  recomendações por padrão e ativável; busca, histórico e favoritos do
  perfil adulto sem restrição — filtro é sobre recomendação, não sobre a
  pessoa. PIN por perfil opcional, desligado por padrão.
- **14/12/2026 (tarde)** — Motor do player pesquisado: dois motores atrás de
  uma interface (Media3 padrão no Android/TV pela leveza e hardware, libmpv
  de reserva pelos formatos e legenda ASS; libmpv no desktop; MSE na web),
  troca automática quando um falha.
- **14/12/2026 (tarde)** — Motor do player automático por padrão com escolha
  manual nas configurações (Automático/Media3/libmpv/externo). App será de
  código aberto. Nome continua sem ideia séria por enquanto.
- **14/12/2026 (tarde)** — Temas: escuro com cor de destaque variável,
  paletas prontas (Dracula, Catppuccin, Tokyo Night, Gruvbox, Nord, Rosé
  Pine, Everforest, Solarized), no PC ler cores do sistema (pywal/dotfiles/
  Noctalia), no Android cor dinâmica como opção.
- **14/12/2026 (tarde)** — Temas refinados: escuro/preto por padrão, claro
  opcional, cores base de destaque (vermelho, verde, azul, amarelo,
  laranja...), paletas nomeadas logo abaixo, fonte/tamanho e escala da
  interface nas personalizações.
- **14/12/2026 (tarde)** — Login na TV sem Play Services: o login com
  Google do Firebase não pode ser o único caminho na TV (a TCL do Leandro
  roda sem Play Services). Simkl AUTH V2 resolve a parte dele com fluxo de
  dispositivo por QR/código, sem client_secret; conta do app na TV entra
  por pareamento aprovado no celular/PC, com e-mail/senha de reserva; o
  fluxo de código do Google fica fora da base por exigir client_secret em
  app aberto. Ordem da primeira abertura alinhada: conta do app/anônimo
  primeiro, Simkl opcional destravando biblioteca/histórico.
- **14/12/2026 (tarde)** — Primeira abertura decidida: acessar, criar conta
  ou anônimo; no celular, conta com Google; na TV, QR code para configurar
  pelo celular, onde a conta de usuário é criada/aprovada. Pareamento pelo
  celular é o caminho principal na TV.
- **14/12/2026 (tarde)** — Modelo de contas em três camadas: uma conta do
  app (Firebase, administradora/global) guardando perfis, configurações e
  extensões compartilhadas com links/configuração; vários perfis de usuário
  dentro dela; uma conta Simkl por perfil como identidade de streaming.
- **14/12/2026 (tarde)** — Hierarquia global × perfil definida: global é da
  conta única do app (extensões, listas/EPG/canais, fontes, perfis,
  aparelhos); o que não é global vive dentro do perfil (Simkl, carrosséis,
  tema, prioridades, filtro adulto, PIN). Na dúvida: é da casa ou da pessoa?
- **14/12/2026 (tarde)** — Herança de configuração: perfil que não mexeu usa
  o global; ao mexer numa configuração particular, nasce um grupo pessoal
  que passa por cima do global só naquele ponto, sem afetar os outros.
- **14/12/2026 (tarde)** — Mockups v1 (TV início/descoberta/canais em
  `workspace/your_files/app-simkl-mockups/`). Correções do Leandro: na TV,
  barra lateral estreita só com ícones; tema padrão verde sobre escuro,
  pessoa troca para outras cores/paletas. Mockup de celular criado na mesma
  identidade.
- **14/12/2026 (tarde)** — Modelo de cartão configurável por carrossel:
  vertical (pôster, padrão), horizontal (thumbnail de episódio) e quadrado
  (canais). Mockup com cartões verticais gerado.
- **14/12/2026 (tarde)** — Mockup com os três modelos de cartão na mesma
  Home aprovado pelo Leandro ("ficou perfeito"): continuar horizontal, em
  alta vertical, canais quadrados com logo.
- **14/12/2026 (tarde)** — Tela "Quem está assistindo?" limpa: só cartões de
  usuário, sem barra lateral nem textos; editar só via botão de opções ou
  apertar e segurar o perfil. Mockup limpo gerado.
- **14/12/2026 (tarde)** — Padrão de cartão: vertical para mídias em todo o
  app, quadrado só para canais; só o carrossel da Home permite trocar o
  modelo por fileira.
- **14/12/2026 (tarde)** — Esportes em duas lógicas (referência visual do
  Arvio enviada pelo Leandro, sem imitar): canal esportivo dentro das
  categorias de canais ao vivo; e evento esportivo como mídia própria, com
  capa da partida, escudos, placar e ao vivo agora, em área de Esportes
  separada. Mockup de celular gerado na identidade verde.
- **14/12/2026 (tarde)** — Capa e placar do evento esportivo vêm da
  extensão, que já oferece isso; o app só precisa suportar o tipo de
  conteúdo evento ao vivo e exibir o que a extensão entregar, sem obrigação
  de gerar placar por conta própria.
- **14/12/2026 (tarde)** — Mockups organizados como base de referência
  datada em `workspace/your_files/app-simkl-mockups/` (índice no README,
  vigentes em `aprovados/2026-12-14/`, substituídos marcados). Configurações
  ficam por último na fila de telas.
- **14/12/2026 (tarde)** — Esportes corrigido: capa horizontal padrão com
  valores/placar dentro da capa, texto do evento abaixo, categorias ao vivo
  agora/futebol/basquete/vôlei conforme extensões e IPTV oferecerem.
  Mockup v2 substituiu o anterior na base datada.
- **14/12/2026 (tarde)** — Capa de evento esportivo no estilo da referência:
  horizontal dividida na diagonal nas cores dos dois times, escudos nas
  pontas, placar no centro, selo ao vivo; texto abaixo. Mockup v3 vigente.
- **14/12/2026 (tarde)** — Eventos esportivos são cartões normais em
  carrossel dentro da categoria deles (três jogos de futebol = três cartões
  rolando na fileira Futebol). Mockup v4 vigente.
- **14/12/2026 (tarde)** — Cartões de esporte todos do mesmo tamanho e
  proporção em todas as categorias, inclusive "ao vivo agora" (a capa vem
  do arquivo/extensão, não é destaque criado pelo app). Mockup v5 vigente.
- **14/12/2026 (tarde)** — Esportes v7 validado pelo Leandro: fileiras 1, 3
  e 4 na proporção certa de pôster horizontal normal; só a 2ª fileira saiu
  larga demais no mockup (erro do gerador, não do desenho).
- **14/12/2026 (tarde)** — Prévia de canal configurável nas configurações:
  ativar/desativar. Desativada, a lista abre leve, sem vídeo rodando no mudo;
  a mídia ao vivo só carrega quando a pessoa aperta no canal que quer
  assistir. Referência: no Arvio a prévia automática pesa na TV fraca.
- **14/12/2026 (tarde)** — Canais com EPG em linha do tempo (referência
  Arvio adaptada): cartão do canal selecionado em cima, grade abaixo com
  horários, blocos por duração e linha do agora; sem vídeo na prévia quando
  desativada. Mockup celular gerado.
- **14/12/2026 (tarde)** — Lista de canais em tela cheia, duas colunas:
  esquerda fixa com número/logo/nome do canal, direita EPG rolável na
  horizontal. Sem parte espaçosa em cima e sem canal aberto ao entrar (o
  problema do Arvio); no celular, depois de escolher, o vídeo pode abrir na
  parte de cima. Mockup corrigido vigente.
- **14/12/2026 (tarde)** — Minha lista TV/PC aprovada pelo Leandro sem
  mexer; EPG TV/PC gerado na mesma lógica de duas colunas do celular.
- **14/12/2026 (tarde)** — Detalhe navegável: ator, atriz, diretor, serviço
  de streaming (ícone clicável) e estúdio são clicáveis e abrem busca/
  catálogo filtrado por aquela pessoa/serviço/estúdio, mesmo sem a pessoa
  ter o serviço — catalogar e descobrir continua valendo.
- **14/12/2026 (tarde)** — Botão de trailer na tela de detalhe.
- **14/12/2026 (tarde)** — Dois botões de reprodução no detalhe:
  **Assistir** automático (procura nas extensões e reproduz a fonte que
  funcionar) e **Fontes** (abre janela com as fontes encontradas pelo ID da
  mídia nas extensões e na lista IPTV, com informações, para a pessoa
  escolher qual reproduzir).
- **14/12/2026 (tarde)** — Primeira abertura minimalista: botão compacto
  Acessar conta, link menor Criar conta, Continuar sem conta discreto
  embaixo; nada preenchendo a tela.
- **14/12/2026 (tarde)** — Fundo da primeira abertura: grade diagonal de
  pôsteres escurecida, estilo vitrine; botões minimalistas por cima.
- **14/12/2026 (tarde)** — QR da TV aprovado; só o "Continuar sem conta"
  vira botãozinho um pouco mais destacado, por ser TV/controle remoto.
- **14/12/2026 (tarde)** — Perfil: alternância Adulto/Infantil; escolhendo
  Infantil aparece a faixa etária/idade. Economiza espaço no celular; na
  TV/PC a faixa pode ficar visível, perfil novo já vem Adulto por padrão.
  Avatar com emojis padronizados (todo aparelho tem), tão bom quanto imagem
  própria e mais leve.
- **14/12/2026 (tarde)** — Fontes: nem tudo é P2P; fontes HTTP (as que o
  Leandro usa hoje, melhores) não mostram sementes. Janela de fontes ganha
  filtro por extensão (chips em cima ou ao lado com as extensões que
  retornaram resultado) para filtrar entre múltiplas extensões.
- **14/12/2026 (tarde)** — Tipografia padronizada no app inteiro; tamanho
  de fonte configurável, mas o padrão é compacto, sem tomar espaço demais
  (mockup de fontes aprovado, só a fonte estava grande).
- **14/12/2026 (tarde)** — Fontes abertas pré-disponibilizadas no app (ou
  baixáveis por ele): uma normal padrão e opções estilizadas, todas
  completas, com cedilha, til e suporte real a múltiplos idiomas
  (candidatas: Inter, Noto Sans e família).
- **14/12/2026 (tarde)** — Player minimalista: controles pequenos nos
  cantos, fileira de botões (play, pular abertura/encerramento, fontes,
  áudio, legenda, qualidade, episódios) acima da barra; barra de tempo com
  linha própria no canto de baixo, tempos e marcações. Botões fora da linha
  da barra para não brigar com avançar/voltar no controle.
- **14/12/2026 (tarde)** — Pular abertura/encerramento é botão flutuante
  preenchido à direita, sobre o vídeo, acima da barra; linhas de baixo bem
  finas. Player v3 vigente.
- **14/12/2026 (tarde)** — HUD do player com sombra degradê no topo para
  contraste do título; botão pular com fundo cinza escuro translúcido,
  igual ao fundo dos controles de baixo.
- **14/12/2026 (tarde)** — Sombra degradê do HUD só no topo; embaixo o
  fundo da própria interface já dá contraste, sem borrão extra.
- **14/12/2026 (tarde)** — Configurações completas desenhadas: Vídeo,
  Idiomas e legendas, Interface, Reprodução e fontes, Canais, Perfis e
  contas, Extensões, Acessibilidade, Armazenamento, Sobre; incluindo o que
  não foi falado (cache, downloads, notificações, backup/exportar,
  atualização, restaurar padrões).
- **14/12/2026 (tarde)** — Configurações: organização aprovada, mas fonte
  padrão menor e respiro maior (nada espremido/bruto). Ícones SVG de uma
  cor só, livres inclusive para uso comercial (família tipo Lucide), em
  todo o app e principalmente nas configurações.
- **14/12/2026 (tarde)** — Linguagem visual do app: minimalista como o
  player aprovado, vidro escuro translúcido com blur equilibrado (pegada
  macOS/iOS, mas vidro escuro, não claro nem totalmente transparente),
  ícones Lucide de uma cor, texto em proporção compacta.
- **14/12/2026 (tarde)** — Dois estilos de interface escolhíveis: vidro
  (blur, escuro no tema escuro e claro no tema claro, pegada macOS/iOS) e
  Material (Material 3 / Material You, do Google, com cor dinâmica do
  sistema de cores).
- **14/12/2026 (tarde)** — A interface do player é fixa, a aprovada, em
  qualquer tema; Material × vidro vale para o restante do aplicativo.
- **14/12/2026 (tarde)** — No player, só a cor de destaque acompanha o tema
  (barra e destaques na cor escolhida); o fundo escuro aprovado nunca muda.
- **14/12/2026 (tarde)** — Nome do app: **PotePlay** (brincadeira com
  Taverna do Pote). Projeto vai para o GitHub do Leandro
  (tavernadopote/poteplay), commit a cada modificação.
- **14/12/2026 (tarde)** — Licença **GPL-3.0** (pode usar/modificar, código
  continua aberto) e repositório tavernadopote/PotePlay criado; primeiro
  commit com README, licença, roadmap e índice de mockups.
- **14/12/2026 (tarde)** — Começo do desenvolvimento: **PC + celular
  primeiro** (ele testa nos dois; TV depois, mais complicada de testar).
  Mesma interface adaptável/configurável. Protótipo inicial só com
  informações do Simkl, extensões e player depois. Tecnologia: **Flutter**.
- **14/12/2026 (tarde)** — TV TCL do Leandro só instala APK **armeabi-v7a**
  (arm64-v8a não instala): builds Android split-per-abi incluindo v7a.
- **14/12/2026 (tarde)** — Hardware da TV: **1 GB de RAM** (quase toda
  consumida pelo Android) e pouco mais de **2 GB de armazenamento** total.
  Leveza extrema é a razão de existir do PotePlay: manter o acervo amplo
  sem o peso que derruba o Arvio nessa TV.
