# PotePlay 0.1.7

- **Configurações sem cartão gigante:** saiu o cartão único que agrupava a pasta inteira e espremia o celular. Agora cada configuração mora no seu próprio cartão ilhado, com respiro entre eles, servindo de âncora visual e de navegação por controle. Cabeçalhos de seção ficam fora dos cartões, só orientando.
- **Grupos no estilo lista conectada:** título de grupo leve fora dos cartões; cada configuração é uma linha/cartão próprio, com cantos conectados aos vizinhos do mesmo grupo (primeiro e último arredondados, meio quase reto). Ícones em quadradinho, valor atual visível e seta nas escolhas, que abrem popup com opções em rádio e botão OK. Slider tem título e valor em pílula à direita, com a barra abaixo no mesmo cartão; switch fica à direita da descrição.
- **Sem texto de dica no campo:** saiu a pílula "OK para editar" dos campos de texto na TV. O anel de foco mostra onde você está e o OK edita, como em qualquer controle — o comportamento não mudou.
- **Mais largura útil no celular:** a tela da pasta usa margens menores, então os controles ganham espaço em vez de serem empurrados para baixo.
- **Modelo de card em todas as telas:** a configuração virou **Modelo de card**, com **Card compacto** (título dentro da capa, economiza espaço), **Card confortável** (o padrão de sempre, título embaixo) e **Lista detalhada** nas páginas de conteúdo. Antes o compacto só valia na grade do Descobrir e a Home ficava diferente; agora Home, Descobrir, Minha Lista e páginas de conteúdo usam o mesmo modelo, e as fileiras da Home encolhem junto no compacto.

- **Legendas de extensão com o arquivo atual:** a busca no recurso `subtitles` agora manda `videoHash`, `videoSize` e `filename` quando a fonte realmente informa esses dados, inclusive depois de trocar de fonte no player. Isso ajuda a extensão a casar a legenda com o arquivo certo. URL de legenda fora de HTTP/HTTPS ou com credencial embutida é recusada.
- **Torrent/P2P opcional, desligado por padrão:** nova pasta **Configurações → Torrent/P2P**. Enquanto estiver desligado, fonte P2P nem aparece e nenhum motor roda. Ligando, a fonte P2P só toca por escolha manual em Fontes; o Assistir automático, a fila de reserva e o próximo episódio continuam só com HTTP.
- **Debrid com a chave do usuário:** Real-Debrid, AllDebrid, TorBox e Premiumize usando só a chave colada pelo usuário no aparelho. O torrent vira HTTP leve, bom para TV fraca e Chromecast. Nenhuma chave vem embutida, a chave não é exibida de volta e não entra na exportação de configurações.
- **Servidor na rede:** dá para apontar um servidor de streaming compatível rodando num aparelho forte; ele faz o P2P e a TV só recebe HTTP leve. O endereço é exatamente o que o usuário salvar, sem descoberta automática e sem servidor embutido.
- **Motor local só em aparelho forte:** celular/PC podem baixar sequencial e servir para o player por endereço local temporário com token. Na TV o motor local fica bloqueado para não estourar RAM/armazenamento; na TV, P2P só por debrid ou servidor. O modo local avisa que P2P expõe o IP aos pares e envia pedaços enquanto assiste.
- **Limites reais na pasta Torrent/P2P:** modo, provedor e chave do debrid, endereço do servidor, remover do debrid ao terminar, tamanho máximo do arquivo, tempo de espera e buffer do motor local. Sem opção de enfeite.

- **Tag adulta do Detalhe não abre mais vazio:** clicar em Hentai (ou outra tag fora do vocabulário de gêneros do Simkl) agora busca a tag de verdade na base local e, em anime, completa pelo AniList, voltando ao Simkl pelo ID do MyAnimeList ao abrir o título. É opt-in do perfil adulto naquela página; perfil infantil não vê o chip nem resultado adulto.
- **Filtro de faixa etária:** Descobrir e busca ganharam **Qualquer faixa / Livre / 10 / 12 / 14 / 16 / 18 anos**, pela classificação conhecida do título (sem classificação, fica fora da faixa escolhida). Perfil infantil só oferece faixas até o teto dele; escolher 18 anos é opt-in do perfil adulto, mesmo com ocultar adulto ligado.
- **Cantos e bordas sem corte:** painel de filtros ganhou respiro interno que acompanha o raio (Tipo, estado e Aplicar não encostam mais na curva). Auditoria de arredondamento em todas as geometrias: anel de foco da TV usa o raio exato do controle (chip, campo, botão, card, switch), a moldura não recorta mais a borda de filho com raio maior, raio de painel tem teto pra não engolir o padding e botões/chips ganharam respiro interno.

- **Player da TV sem copiar frame pela CPU:** o decodificador no Android era `auto-safe`, que na prática vira `mediacodec-copy` — cada frame decodificado voltava pra RAM e era reenviado como textura, saturando um núcleo e congelando até vídeo 1080p leve na TCL. Agora pede `mediacodec` (zero-copy, frame fica na GPU) com o caminho de cópia só de reserva. Junto: textura da TV em 540p no Automático (720p só no Alta), cache de rede mais enxuto, capas decodificadas soltas ao abrir o player e interface escondida sem redesenhar a tela a cada segundo.
- **Controles de baixo navegáveis no controle:** seta com a interface escondida acorda os controles já focando o primeiro botão da barra de baixo, e as setas andam entre os botões. Saiu o play/pause central na TV (desnecessário no controle). Voltar em camadas: primeiro voltar só esconde a interface com o vídeo tocando, segundo voltar sai; painel aberto continua fechando antes.
- **Segurar OK espera soltar:** no episódio e no player, segurar OK só marca o toque longo e o menu/comando sai ao soltar — antes o menu abria com o botão apertado e o soltar caía como OK na primeira opção. Menu do episódio abre ancorado no episódio ou no centro, nunca no canto.
- **Foco clareado no app todo:** saiu o anel de foco; agora o botão focado inteiro clareia por sobreposição do tamanho/formato exato dele (navegação, chips, capas, configurações, menu e barra do player), com o texto legível por cima.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.6-instavel...v0.1.7-instavel
