# PotePlay 0.2.5

Versão instável com a leva acumulada desde a 0.2.4c, a partir
dos testes no computador, no celular e na TV. Para testar nos
três antes de virar estável.

## Sincronização Simkl e AniList

- **Ao abrir, o app confere a nuvem:** reabrir o PotePlay sempre
  consulta o Simkl uma vez, mesmo dentro do intervalo de 15
  minutos — episódio marcado no celular aparece na TV ao abrir.
- **Mescla aditiva, nunca reduzindo:** o progresso local e o da
  nuvem se somam (união dos episódios assistidos) e vence o
  maior progresso. Remoto menor ou vazio nunca diminui nem
  remove o que já está no aparelho. Redução só acontece por
  ação manual explícita — remover da lista, desmarcar episódio
  ou baixar a contagem — e aí sim propaga para a nuvem.
- **AniList nos dois sentidos:** progresso dela soma ao local
  ao abrir o Detalhe, e assistir/marcar envia de volta sem
  nunca baixar o progresso que já está lá.
- **Popup de rastreamento com rascunho:** mexer em status,
  contagem de episódios e nota dentro do popup acumula local e
  aplica uma vez só ao fechar (X, voltar ou tocar fora), numa
  única sincronização com a nuvem.
- **Fila offline:** edição feita sem rede vale no Local na hora
  e sobe sozinha na próxima abertura (Simkl já tinha fila
  própria; AniList e Trakt ganharam a delas). O modo privado
  segura a fila: nada sobe enquanto ele estiver ligado, e o
  registro automático continua respeitando a privacidade.

## Navegação e ilhas

- **Ilhas próprias de perfil e Configurações:** no estilo ilha,
  perfil e Configurações ganham ilha separada da central nas
  quatro posições, só com ícone e nome na legenda, sem cobrir
  os botões da página (voltar, compartilhar, bandeira).
- **Ilha flutuante no celular:** a barra inferior vira ilha
  sobre o conteúdo, só com ícones, e o auto-ocultar funciona
  como navegador: rolou para baixo some, rolou para cima volta.
- **Navegação da TV sem duplicar:** o botão expansível pintava
  duas pílulas desalinhadas ao expandir; agora é uma pintura só.
- **Carregamento reconhecível:** os retângulos de esqueleto
  viraram o círculo girando padrão, leve para a TV fraca.

## Detalhe legível em qualquer capa

- **Outdoor com prazo no celular e na TV:** a arte termina
  abaixo do pôster (celular) ou dissolve antes dos episódios
  (TV), sobe junto na rolagem e sai de cena. Título, sinopse e
  episódios ficam sobre o fundo limpo do tema — texto claro não
  some mais sobre capa clara.
- **Título e metadados no computador:** halo e sombra
  localizados atrás só desse bloco, sem véu sobre o banner
  inteiro e sem empurrar o layout.
- **Botão de rastreamento honesto:** mídia não salva diz
  "Adicionar" (antes mostrava "Na minha lista" truncado,
  parecendo já salva), com a seta colada na pílula.

## Configurações e campos

- **Configurações compacta no celular:** o cartão grande de
  configurações avançadas virou chip "Avançado" em linha
  compacta abaixo da busca, que continua visível em largura
  total por ser a ação principal da tela.
- **Buscas alinhadas:** texto e ícone na mesma linha em todos
  os campos de busca do app, com correção central para não
  repetir em cada tela.

## Limites honestos desta versão

- Validação por testes automatizados e imagens de referência
  conferidas em 400, 1280 e 1920; a prova final é celular,
  computador e TV com capa real e contas conectadas.
- Transmissão Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.5-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.5-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.5-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.5-instavel-windows-x64.zip`

Quem já tem a 0.2.4c instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.4c-instavel...v0.2.5-instavel
