# PotePlay 0.1.12

Esta versão junta a leva 0.1.11 (filtros, AniList/Trakt, rastreio e contenção do player da TV) com os itens abaixo.

- **Relatório de erro da TV pelo celular:** o QR não leva mais só um resumo enxuto direto pro GitHub — ele abre uma página local no celular (mesma rede, só enquanto o diálogo estiver aberto na TV) com o relatório completo, botão pra copiar e botão pra abrir a issue já preenchida. Sem rede local, o QR de resumo continua como reserva.

- **AniList sem registrar app próprio:** o PotePlay agora já vem com o Client ID oficial da AniList embutido (identificador público do app; nenhum segredo vai no aplicativo). Em Contas → AniList é só entrar e aprovar — acabou o passo de registrar um app e colar Client ID.

- **Entrar com AniList pelo celular:** a AniList tem página web de aprovação, mas devolve um token pra copiar — e copiar token com controle na TV ninguém merece. Agora, em Contas → AniList, a TV mostra um QR: o celular abre a página de aprovação da AniList, você aprova lá e envia o token de volta pra TV, que conecta sozinha. No PC o botão abre a aprovação direto (QR também disponível) e colar o token na mão continua como reserva.

- **Chromecast:** no celular, o botão Cast no player descobre Chromecast/TV com Cast na rede e transmite pra TV pelo receiver padrão do Google (sem registro nem taxa), já na posição atual. O celular vira controle: tocar/pausar, voltar/avançar 10s, volume/mudo, legenda externa WebVTT/TTML e encerrar retomando no celular de onde a TV parou. Fonte que exige cabeçalho, MKV ou legenda em outro formato avisa antes, porque o Chromecast busca o vídeo sozinho e pode recusar.

- **Trava adulta e faixa fina de anime:** o sinal adulto da AniList (isAdult, tag adulta ou gênero Hentai) agora restringe em todas as telas — grade, carrosséis, relacionados do Detalhe, listas da AniList e abertura direta em perfil infantil. E a faixa fina do MyAnimeList (G, PG, PG-13, R, R+, Rx) mapeia pra faixa brasileira arredondando pra cima; com um Client ID do MAL em Contas, o Detalhe completa a classificação pelo idMal. O registro oficial do PotePlay no MAL ainda está pendente.

- **Rastreio sem aba exclusiva:** os chips da caixa de rastreio agora só identificam onde a edição também vai ser salva, além do Local. Status, episódios, nota e remoção salvam no Local e sincronizam junto com Simkl, Trakt e AniList conectados (AniList só em anime); serviço conectado sem ponte de ID pro título aparece sem o sinal de confirmação e com o motivo embaixo, sem fingir que salvou lá. Se um serviço falhar, os outros continuam e o aviso diz qual não acompanhou.

- **AniList e Trakt como fonte de pesquisa:** no painel de filtros, Anime ganha o chip AniList e Filmes/Séries ganham o chip Trakt (em Todos os dois aparecem). Forçar uma fonte é só ela, sem outra entrando disfarçada; no Mesclado continua a prioridade filme/série TMDB, anime AniList e Simkl de reserva — e sem chave TMDB, filme/série usam o Trakt quando ele está configurado. Os filtros unificados (gênero, ano/década, nota, faixa, país) aplicam na fonte escolhida, e filtro específico só aparece onde existe: formato de anime na AniList/Simkl, emissora de anime só no Simkl, país de origem do anime na AniList, Localizado só onde há título pt-BR (TMDB/Simkl). Gênero que o Trakt não tem nem é oferecido com ele selecionado.

- **Histórico de busca flutuante:** o histórico agora abre sobre a grade, sem empurrar os resultados pra baixo, e com a mesma largura da barra de busca — acompanha a janela ao redimensionar.

- **Episódios de anime que o Simkl não lista:** OVA em lançamento com contagem desconhecida (o caso do Muchuu no Tou) abria com "Sem episódios por aqui ainda" mesmo com episódio já lançado, e Assistir/Fontes pediam a fonte sem número. Agora a reserva pergunta o meta às extensões do jeito que cada uma declara atender (tipo anime/série com kitsu/mal/anilist/anidb), depois busca os episódios na AniList (lista de streaming e contagem) e, sem contagem nenhuma, OVA/ONA/especial já lançado ganha o episódio 1 pra fonte ser pedida com número.

- **Página da mídia unificada:** o Detalhe não fica mais refém da fonte que abriu o título. A prioridade é do tipo, não de onde você clicou: anime é AniList na frente, filme e série são TMDB, Simkl é rastreio e reserva, Trakt completa (inclusive anime) e a extensão entra por último — sem login primeiro, e o que só existe logado entra quando a conta está conectada. O que o serviço prioritário não tem — ou tem pior — vem do melhor serviço daquele dado: sinopse em português do TMDB vence a em inglês do Simkl/AniList (o TMDB agora é achado pelo IMDb quando o título foi aberto por outra fonte sem o id dele, e título sem ponte de ID nenhuma procura AniList, Trakt, TMDB e Simkl pelo título exato e ano), elenco do TMDB completa com nomes da extensão, episódio que uma fonte não lista entra pela outra (extensão, AniList, TMDB) com título/sinopse/foto completados entre elas, e relacionados/recomendados unem sem duplicar. Classificação adulta continua nunca afrouxando na mescla.

- **Página de conteúdo padronizada:** filme, série e anime abrem na mesma ordem de seções — capa/título, tags/gêneros, rastreio, ações, sinopse, episódios, elenco, relacionados, recomendados, similares, notas e comunidade, informações, títulos alternativos, onde assistir e palavras-chave. Seção que a fonte de abertura não tem é preenchida pela fonte pareada melhor naquele dado (anime AniList, metadado e sinopse em português TMDB, rastreio Simkl/AniList; Trakt e meta da extensão também alimentam a página), e junto do rastreio agora aparecem os chips **Disponível em:** mostrando em quais serviços aquele título está pareado.

- **Selo de fontes do card em carta de baralho:** o ícone no canto da capa agora mostra todos os serviços em que aquele título está pareado — três fontes, três ícones sobrepostos como cartas na mão. O da frente, cheio, é a prioridade do tipo (anime AniList, filme/série TMDB); os demais seguem ao lado, atrás, cada vez mais transparentes. Antes um anime pareado com AniList e TMDB mostrava só o ícone do Simkl. Clicando no card, a página unificada entrega a melhor informação daquelas fontes, como o selo anuncia.

- **Só mídia de assistir:** mangá, light novel e one-shot não aparecem mais nos relacionados — a relação de adaptação da AniList apontava pra obra de leitura e ela entrava como se fosse anime. O PotePlay é pra assistir (anime, filme, série, OVA, ONA, especial); leitura fica fora, e a consulta de relacionados ficou mais leve, sem sinopse e banner de cada título relacionado.

- **Ícones de fonte do card completos na grade:** anime conhecido no Simkl e na AniList mostrava só um ícone, porque cada lista trazia só os IDs dela. Agora a grade e a busca pareiam em lote pelo id do MyAnimeList: o mesmo título vindo das duas fontes vira um card só, o cache de pareamentos e a base local completam o que já se sabia e o restante entra numa consulta única à AniList por página — sem uma chamada por título e sem gastar cota do Simkl. Quem não tem entrada na AniList continua só com o ícone do Simkl, sem ícone inventado.

- **Contagem de episódios completa a lista:** anime cujo cabeçalho já dizia quantos episódios tem (o caso do Mesu wo Karu Mura, "2 episódios") abria com a lista vazia quando nenhuma fonte listava um a um. Agora a contagem conhecida gera os episódios numerados na hora, sem rede, e extensão/AniList/TMDB completam título, sinopse e foto por cima; lista que uma fonte traz incompleta também fecha até a contagem. Título ainda não lançado continua sem episódio inventado.

- Mídia esparsa completa melhor: elenco de anime vem também da AniList (personagens, dubladores e equipe), e título ainda não lançado avisa isso em vez de só dizer que não tem episódio.

- **Privacidade e conteúdo adulto:** nova pasta em Configurações agrupando a segurança do perfil adulto. O **modo privado** (só da sessão; fechar o app ou trocar de perfil desliga) faz nada ser registrado automaticamente enquanto estiver ligado: sem histórico de pesquisa, sem continuar de onde parou, sem marcar assistido sozinho e sem guardar o título na base local — o que você marcar de propósito continua valendo, e dá pra apagar o histórico de pesquisa na hora. No mesmo lugar: **mostrar conteúdo adulto** (desligado, ele some de recomendações, busca e Descobrir), **borrar capas de conteúdo adulto** nos cards e no banner (título legível, página abre normal) e **nunca registrar conteúdo adulto automaticamente** (ligado de fábrica: assistir não salva progresso nem marca sozinho). E o **perfil infantil não configura** o que mexe no app inteiro ou em conteúdo adulto: Perfis, Contas, Privacidade e conteúdo adulto, Torrent/P2P, Extensões, Canais, Armazenamento e Sobre (atualização e instalação do aparelho) ficam bloqueados nele, com explicação na tela e sem mostrar o resumo da pasta; aparência, tela inicial, player e localização continuam dele. E a trava é por padrão: pasta nova de configurações não nasce aberta pro perfil infantil por esquecimento — cada uma precisa ser liberada de propósito.

- **Créditos:** tudo que o PotePlay puxa, pega ou se inspira agora leva crédito visível em Configurações → Sobre → Créditos (e no README): Simkl, TMDB, AniList, Trakt, MyAnimeList e Fribb/anime-lists nas fontes de dados; Stremio, Arvio, Nuvio, Kototoro, Seanime, Jellyfin e MALSync nas inspirações. Nome com link abre a página do projeto.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.10-instavel...v0.1.12-instavel
