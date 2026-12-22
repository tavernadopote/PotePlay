# AniList base principal de anime, Simkl rastreio

Decisão do Leandro (22/12/2026): a biblioteca de anime da
AniList é parruda demais pra ser coadjuvante. Anime passa a
ter **AniList como base principal de metadado** e **Simkl
como rastreio** (status, episódios marcados, nota, biblioteca,
calendário pessoal). Filme/série continuam Simkl (+TMDB
complemento), sem mudança.

## Quem manda em quê (anime)

| Campo | Fonte que vence | Por quê |
|---|---|---|
| Título romaji/inglês/nativo, sinônimos | AniList | vocabulário de anime completo |
| Sinopse, gêneros, tags/temas | AniList | tags são o diferencial (Hentai, etc.) |
| Capa, banner | AniList | capa grande e consistente |
| Estúdios, formato, duração, temporada/ano | AniList | dado estruturado de anime |
| Nota média/popularidade | AniList | base de votos de anime |
| Relações (sequência/prequela/spin-off) | AniList | grafo de temporadas pronto |
| simklId, episódios e numeração | Simkl | marcação é numeração corrida do Simkl |
| Status/nota do usuário, biblioteca | Simkl (+local primeiro) | rastreio é do Simkl, decisão mantida |
| Classificação indicativa (trava infantil) | Simkl; AniList `isAdult`→Rx soma | segurança: o mais restritivo vence |
| Fontes de vídeo (extensões) | IDs (imdb/kitsu/mal) | extensão pede pelo ID que conhece |

Regra de fusão: `preferAniListMetadata` em
`lib/anime_pairing.dart` — metadado AniList por cima,
identidade/rastreio Simkl intactos. AniList fora do ar,
sem pareamento ou sem ID: cai no Simkl puro, como hoje.
Nada quebra sem AniList (interruptor único
`aniListAnimeBaseEnabled`).

## Pareamento de IDs (o trabalho chato, uma vez só)

Chaves: `anilist`, `mal`, `simkl` (+ `anidb`/`kitsu` quando
vierem). Cadeia de resolução, do mais barato pro mais caro:

1. **Cache local de pares** (`AnimePairingCache`,
   shared_preferences, teto 2000 pares, LRU simples):
   anilist↔mal↔simkl já resolvidos não chamam rede de novo.
   Negativo (não achou) vale 7 dias — anime novo ganha
   entrada no Simkl com o tempo, não fica condenado.
2. **ID exato**: AniList entrega `idMal`; Simkl resolve
   `/search/id?mal=` e também `?anilist=` direto
   (`byExternalId`). Eco contraditório descarta candidato.
3. **Escrita resolve sozinha**: marcar no Simkl mandando
   `ids.mal`/`ids.anilist` faz o servidor parear sem
   chamada de tradução por título (`_idsPayload` já manda).
4. **Fallback título+ano** (`titleYearMatches`, já existe):
   só quando não há ID nenhum, com ano ±1 e título
   normalizado igual — nunca chute.
5. **Massa/migração** (futuro, fila): mapa aberto
   Fribb/anime-lists (ODbL, atribuição) reduzido só com
   IDs, baixado sob demanda e guardado em disco — nunca
   embutido no APK (TV fraca) e nunca `api.malsync.moe`
   (não é API pública; MALSync é referência de método,
   GPL-3.0 igual à nossa).

Todo pareamento resolvido grava no cache na hora, venha de
onde vier (Detalhe, lista, busca). É isso que torna o custo
amortizado: pareia uma vez, vale pra sempre no aparelho.

## Temporadas

AniList modela cada temporada como entrada própria ligada
por `relations` (SEQUEL/PREQUEL/SIDE_STORY/SPIN_OFF/
PARENT/ALTERNATIVE). Desenho:

- Botões Temporada 1/2/3 = cadeia PREQUEL←atual→SEQUEL
  ordenada (`seasonChainOf` em `anime_pairing.dart`),
  cada botão abre a página daquela temporada (comportamento
  anime já decidido na fila P2; série troca episódios no
  mesmo botão, anime navega).
- SIDE_STORY/SPIN_OFF/ALTERNATIVE vão pra fileira
  Relacionados, não viram "temporada".
- Marcação continua por entrada Simkl pareada de cada
  temporada; numeração corrida do Simkl é a verdade,
  AniList nunca renumera episódio.
- Sem relações AniList: volta pros relacionados do Simkl.

## Fases

1. **Feito nesta leva (0.1.11)**: cache de pares +
   resolução mal/anilist no Detalhe gravando o par,
   detalhe AniList por id/idMal com relações/estúdios,
   metadado AniList preferido no Detalhe de anime com
   fallback Simkl, cadeia de temporadas como modelo
   testado.
2. **Próxima**: Descobrir/busca de anime com AniList na
   frente (filtros dela: temporada, formato, tag) e
   Simkl pareando por trás; botões de temporada na UI
   usando a cadeia; Home anime (em alta/temporada) da
   AniList.
3. **Depois**: migração de biblioteca AniList→Simkl em
   lote (lista pública ou login futuro), mapa Fribb sob
   demanda pros sem `idMal`.

## Risco registrado (não esconder)

Termos da AniList proíbem uso em serviço concorrente de
lista/tracker pra todos os dados. PotePlay é catálogo/
tracker com rastreio no Simkl; AniList entra como base de
metadado de anime. Antes de divulgar como recurso, pedir
permissão/confirmar enquadramento (contact@anilist.co) —
pendência já na fila. O desenho com fallback total existe
também pra isso: desligar AniList não quebra o app.
