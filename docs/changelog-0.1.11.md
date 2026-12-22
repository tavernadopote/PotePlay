# PotePlay 0.1.11

- **Grade do Descobrir não fica mais vazia com contagem cheia:** na página da tag Hentai (e na faixa 18), a contagem mostrava os títulos carregados mas a grade vinha em branco — a grade filtrava o conteúdo adulto de novo, sem saber do opt-in da página. Agora o opt-in atravessa até a grade; perfil infantil continua sem ver nada disso.
- **Filtro de faixa etária busca na fonte:** filme e série agora pedem ao TMDB a certificação brasileira exata da faixa escolhida (Livre, 10, 12, 14, 16 ou 18 anos), e anime na faixa 18 vem da AniList com o filtro adulto dela. Antes a lista chegava sem classificação e o corte local esvaziava a grade, principalmente em Todos + 18 anos.
- **Classificação conhecida completa o item:** título já visto no aparelho mantém a classificação guardada na base local ao passar pelo filtro de faixa.
- **Paginação automática quando o corte local esvazia a página:** com faixa etária, Localizado ou Ocultar biblioteca ligados, se a página carregada sobra com poucos títulos visíveis, o app busca as páginas seguintes sozinho em vez de parar numa grade vazia com botão de carregar mais.
- A contagem do topo avisa quando a faixa está contando só os títulos já carregados, e a tela vazia da faixa explica que só entra classificação conhecida.
- **Descobrir continua carregando no fim da grade:** trocar de filtro com a mesma quantidade de títulos da grade anterior (ex.: 100 de 30539 em Coreia do Sul) travava a paginação — o gatilho do fim lembrava só a contagem. Agora ele reconhece a lista, o pedido de carregar mais durante um carregamento entra na fila em vez de se perder, e o botão **Carregar mais** fica sempre no fim da grade enquanto houver próxima página, como reserva.

- **"Mais recentes" mesclado por data real:** a data de lançamento do TMDB agora atravessa até a grade (antes a mescla ordenava só pelo ano), lançamento futuro não lidera mais a lista, e anime de outro país não entra em filtro de país — Todos + Coreia do Sul vinha misturando 2027/2026 ainda não lançado com anime japonês antigo.

- **Listas do Simkl sem fingir busca:** a API do Simkl não busca listas por nome (só abre uma lista pelo link/ID, e só pra conta PRO/VIP), então digitar "anime" em Listas não cai mais em "Nada encontrado" — a tela explica o limite e o campo pede link ou ID. Colando o link da lista, ela abre com os títulos (conta PRO/VIP); conta gratuita recebe o aviso honesto do Simkl.

- **Listas ganha Trakt e AniList:** buscar em Listas agora procura lista pública pelo nome no Trakt e usuário público na AniList (abrindo as listas dele, personalizadas e de status, sem login). O Trakt exige o Client ID de um app registrado: o oficial do PotePlay ainda está pendente de registro, então por enquanto dá pra colar um Client ID próprio em Configurações → Contas → Trakt. Link/ID de lista do Simkl continua abrindo pra conta PRO/VIP.

- **AniList vira a base principal de anime:** Descobrir, busca e Detalhe de anime vêm da AniList, sem precisar de login — título, sinopse, gêneros, tags, capa, estúdios e nota dela. Filme e série continuam vindo do TMDB. O pareamento entre AniList, MyAnimeList e Simkl fica guardado no aparelho, então cada título pareia uma vez só. Sem AniList ou sem pareamento, volta a ser só Simkl, sem quebrar nada.
- **Rastreio de anime na AniList (opcional):** em Configurações → Contas → AniList dá pra conectar a conta pelo PIN. Conectado, status, progresso e nota de anime moram na sua lista AniList; sem conectar, continuam no Simkl, como antes. Filme e série sempre no Simkl. O registro oficial do PotePlay na AniList ainda está pendente, então por enquanto é preciso um Client ID próprio (a tela explica); o token fica só no aparelho e nunca é exportado.

- **Caixa de rastreio com abas dinâmicas:** no Detalhe, a caixa Minha lista ganha abas conforme o que está conectado — Local (sempre), Simkl, Trakt e AniList (só anime, nunca filme/série). Editar status, episódios ou nota vai pra aba escolhida; a aba que abre é a da prioridade (anime conectado na AniList, senão Simkl, senão Local). Título vindo de extensão Stremio sem ID conhecido rastreia no Local e a aba sem ponte explica o motivo, sem fingir que salvou lá.
- **Trakt também rastreia:** em Contas → Trakt dá pra conectar a conta pelo código de aparelho (aprova em trakt.tv/activate, serve pra TV). Conectado, a aba Trakt grava watchlist, histórico e nota — o Trakt não tem Em pausa/Abandonado, e a tela avisa. Precisa do Client ID e Secret de um app próprio enquanto o registro oficial não sai; ficam só no aparelho.

- **Player da TV mais leve (contenção):** reproduzindo na TCL a TV chegou a reiniciar. O libmpv não nasce mais quando o motor é o Media3, a tela do player não reconstrói com os controles escondidos, o buffer do Media3 na TV fraca caiu pra no máximo 12 MiB sem guardar trecho pra trás, e nem a qualidade Alta libera 4K/60 fps nela (teto 1080p/30 fps). O diagnóstico do player agora mostra decoder, buffer em MiB, RAM livre e frames descartados pra próxima investigação ser com número, não chute.

- **Áudio da TV não derruba mais o vídeo:** o decoder AAC de hardware da TCL falhava ao iniciar e jogava a reprodução pra reserva, que também falhava. Agora o áudio na TV decodifica por software primeiro (barato pra AAC/MP3), decoder que morre não fica repetindo o erro a cada fonte, e a reserva tenta uma vez em CPU antes de desistir da fonte.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.10-instavel...v0.1.11-instavel
