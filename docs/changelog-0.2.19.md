# PotePlay 0.2.19

## Adições e correções

- **Transmissão troca de fonte sozinha**: se a TV recusa uma fonte por formato ou codec, o PotePlay avisa e tenta a próxima da fila sem você precisar recomeçar. Se a TV só demora a responder, ele tenta a mesma fonte de novo antes de trocar. Falha de conexão não queima a fila: para e avisa.
- **Anime só do AniList encontra fontes**: anime que só existe no AniList, sem código IMDb ou Kitsu, agora busca fontes nas extensões pela ponte de título e ano, em vez de ficar sem botão de assistir.
- **Filtro adulto combinado sem vazar**: combinar a faixa 18+ com ano, gênero ou outro filtro não descarta mais os outros critérios — 2026 + 18+ mostra só títulos de 2026, sem trazer outros anos junto.
- **Galeria na capa do Detalhe**: embaixo da capa mora um mini-carrossel com a capa primeiro, o trailer logo em seguida e as artes da obra. Tocar abre a arte grande, com setas pra navegar e botão pra assistir ao trailer — o botão de trailer separado saiu da fileira de ações.
- **Elenco e equipe hierárquicos**: os créditos do Detalhe vêm agrupados por importância — Direção, Elenco, Roteiro, Produção, Fotografia, Montagem e Trilha sonora — cada pessoa com o papel no card ("como Heroína") e a função traduzida. Tocar numa pessoa abre a filmografia dela.
- **Selo "Episódio novo" só quando é novo de verdade**: o selo aparece só pra episódio já lançado, ainda não assistido e de série que continua lançando. Série encerrada, episódio futuro ou já assistido não ganha selo.
- **Outras buscas viraram botão**: Todos, Filmes, Séries e Anime ficam sempre visíveis, e o botão "Outras opções" (no celular, "Outros") abre Pessoas, Estúdios, Coleções, Streaming e Listas. Escolher uma troca o nome do botão; tocar em Todos volta pras buscas de títulos.
- **Continuar pela última atualização real**: o carrossel Continuar assistindo ordena pelo que você mexeu por último de verdade — assistiu, marcou ou entrou episódio novo — em vez de uma ordem que não refletia o uso.
- **Atividade mais rica**: a Atividade agrupa os registros por obra e diz o que mudou e quando ("Último: Temporada 1 · Episódio 3 · hoje"), com os dias separados e a lista de episódios a um toque, sem fingir distinguir o que foi assistido do que foi só marcado.
- **Sinopse do Detalhe na TV sem estourar**: em TV 1280x720 a sinopse podia passar da altura do topo e ficar cortada; agora ela usa o espaço livre inteiro e os botões seguem alinhados na base da capa.

## Qual arquivo baixar?

- Celular Android: APK arm64.
- TV Android fraca (armeabi-v7a): APK armeabi-v7a.
- Computador Linux: AppImage.
- Computador Windows: ZIP.

Full Changelog: https://github.com/tavernadopote/PotePlay/compare/v0.2.18b...v0.2.19
