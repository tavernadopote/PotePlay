# Auditoria das configurações — o que é avançado e o que não é

Feita em 23/12/2026 a pedido do Leandro, antes de fechar a
classificação da subcategoria Avançado (item 14 da fila).
Inventário conferido em `app/lib/settings.dart` (campos de
`AppSettings`) e nas telas de Configurações em
`app/lib/main.dart` (categorias, seções e controles).

## Critério

Uma configuração é **avançada** quando passa em pelo menos
um destes testes:

1. **Exige entender o mecanismo** — a pessoa precisa saber o
   que é decoder, motor, cache em bytes/segundos, sincronia
   de vídeo, buffer P2P ou canal de atualização pra decidir;
   o nome sozinho não explica o efeito.
2. **O padrão já é a resposta certa pra quase todo mundo** —
   mexer é exceção pra aparelho/situação específica (modelo
   SmartTube: ajuste fino nasce desligado, padrão simples).
3. **Errar piora ou quebra** — valor errado congela TV fraca,
   estoura memória/espaço, corta atualização ou deixa a tela
   inutilizável, sem ganho visível quando acerta.
4. **É diagnóstico, não uso** — serve pra relatar problema,
   não pra assistir melhor no dia a dia.

Uma configuração **não é avançada** quando:

- é preferência visível e reversível (tema, cor, geometria,
  modelo de card, selos, ordem da Home, idiomas, legenda);
- é acessibilidade (tamanho do texto, escala da interface);
- é porta de entrada (login, chave que a pessoa cola pra
  ligar um serviço, instalar extensão, adicionar lista) —
  esconder atrás do interruptor travaria quem está chegando;
- é segurança/privacidade que a pessoa precisa achar
  (modo privado, conteúdo adulto, PIN) — essas já moram em
  pastas trancadas pro perfil infantil;
- o efeito é óbvio pelo nome e o padrão não é "o certo",
  é só um gosto (assistir automático, próximo episódio,
  pular abertura, qualidade das fontes, hierarquia).

Regras que valem pra classificação inteira:

- Avançado mora em subcategoria **Avançado dentro do
  próprio grupo**, nunca numa pasta separada longe do
  contexto.
- Interruptor geral desligado: a subcategoria nem aparece,
  inclusive na busca (termos avançados só casam na busca
  com o interruptor ligado).
- Perfil infantil nunca vê nem vale, mesmo com o
  interruptor ligado num perfil adulto.
- Ajuste fino novo ligado não vale com o interruptor
  desligado (volta ao padrão simples). Escolha antiga já
  feita continua valendo e só some da tela — cortar
  atualização instável ou layout manual de quem já usa
  seria punir quem configurou antes da auditoria.
- Grupo já trancado pro infantil (Contas, Perfis,
  Privacidade, Torrent/P2P, Extensões, Canais,
  Armazenamento, Sobre) continua trancado; avançado é
  uma segunda camada dentro dele, não substitui a trava.

## Lista auditada por grupo

### Perfis (trancado pro infantil)

- Normal: quem assiste, idade/PIN, sempre abrir perfis,
  clonar/exportar/importar.
- Avançado: nenhum. Exportar/importar é ação pontual com
  confirmação, não ajuste fino.

### Contas (trancado pro infantil)

- Normal: login Simkl/AniList/Trakt, chave TMDB/MyAnimeList,
  sincronização, cota. Chave que a pessoa cola é porta de
  entrada do serviço (critério acima), não ajuste fino —
  decisão consciente de não esconder.
- Avançado: nenhum nesta leva.

### Aparência (aberto ao infantil; avançado some pra ele)

- Normal: tema, AMOLED, cor de destaque, geometria,
  tamanho do texto, escala da interface (acessibilidade),
  sombras, modelo de card, navegação PC/TV, fechar ao
  voltar, rolagem suave, modo econômico (aparelho fraco
  precisa achar), selos, abas visíveis.
- **Avançado: cartazes visíveis (colunas celular/TV, linhas
  TV) e layout manual (PC/celular/TV forçado)** — padrão
  automático/grade de fábrica é o certo; forçar quebra a
  navegação se errar o aparelho.

### Tela inicial (aberto ao infantil)

- Normal: ordem/pin de carrosséis, cabeçalho lateral,
  catálogos automáticos, esporte primeiro, adicionar
  catálogo, ocultar da biblioteca/localizado.
- Avançado: nenhum — tudo preferência visível e reversível.

### Player e fontes (aberto ao infantil; avançado some pra ele)

- Normal: arquivos locais/downloads, busca de fontes uma
  por vez/simultânea, mostrar Assistir/Fontes sempre,
  assistir automático, normalizar volume, toque no episódio,
  próximo episódio, pré-buscar fontes, volume pareado,
  orientação, atalhos/gestos, qualidades das fontes,
  hierarquia das fontes, player interno/MPV/VLC/aparelho,
  qualidade de reprodução (resolução escolhida na origem é
  o controle natural, princípio do Leandro), legendas
  (tamanho/fonte/cor/fundo), pular abertura, continuar,
  quando marca assistido.
- **Avançado: motor interno (Automático/Media3/libmpv),
  decodificador de vídeo, cache de rede, sincronia de
  vídeo, diagnóstico de reprodução, TV permitir motor de
  reserva libmpv, TV forçar áudio de hardware AAC/MP3** —
  mecanismo, padrão certo e risco de congelar TV fraca.

### Torrent/P2P (trancado pro infantil, desligado de fábrica)

- Normal dentro do grupo: modo, serviço debrid, chave,
  servidor na rede, remover do debrid.
- Avançado por natureza (buffer inicial, tamanho máximo,
  tempo de espera), mas já atrás de duas portas — grupo
  trancado e modo opt-in desligado de fábrica. Não mover
  nesta leva: quem ligou P2P já entrou no avançado; fica
  registrado pra reavaliar se o grupo crescer.

### Localização (aberto ao infantil)

- Normal: idioma de sinopse/títulos, país/idioma, áudio e
  legenda primário/secundário.
- Avançado: nenhum.

### Extensões e Canais (trancados pro infantil)

- Normal dentro do grupo: instalar/ligar/ordenar, loja,
  listas, ligar/desligar Canais, modo de exibição.
- Avançado: nenhum — gerenciar o que instalou é uso, não
  ajuste fino.

### Privacidade e conteúdo adulto (trancado pro infantil)

- Normal dentro do grupo: modo privado, mostrar adulto,
  borrar capas, nunca registrar adulto, apagar histórico.
- Avançado: nenhum — segurança precisa ser achável.

### Armazenamento (trancado pro infantil)

- Normal: uso atual e limpar cache.
- **Avançado: percentual do espaço livre e teto máximo do
  cache em disco** — número sem efeito visível, padrão
  certo, errar ocupa espaço do aparelho fraco.

### Sobre (trancado pro infantil)

- Normal: versão, diagnóstico copiável, verificar
  atualização, novidades, licença, créditos, relatório de
  erro opt-in (consentimento precisa ser achável).
- **Avançado: incluir atualizações instáveis** — canal de
  teste, padrão estável é o certo pra quase todo mundo.

## Estado

Classificação implementada em 23/12/2026 nos grupos
Aparência, Player e fontes, Armazenamento e Sobre, com
interruptor geral, busca e trava infantil. Aguardando CI
e teste do Leandro; sem release ainda. Configuração nova
se classifica por este critério ao nascer — na dúvida,
avançado e desligado por padrão.
