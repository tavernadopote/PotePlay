# PotePlay 0.2.15

Painel de filtros igual em toda página de catálogo,
alinhamento do topo corrigido e palavras-chave do TMDB
mescladas à lista de gêneros e tags.

## Filtros

- **Painel padrão em todas as páginas de catálogo:**
  Minha Lista, serviço de streaming, ator, emissora,
  estúdio, coleção, grade de carrossel e listas externas
  agora abrem o mesmo painel do Descobrir — gaveta larga
  sobre o catálogo, alinhada às margens da grade, sem
  empurrar o conteúdo e sem virar janela centralizada.
  No celular, o mesmo painel sobe como folha inferior.
- **Mesmas seções, mesmos controles:** ordenação e
  preferências, status onde a página tem status,
  gêneros que somam, países que somam e refinamento de
  ano, faixa etária e nota mínima em dropdowns que
  desenrolam do próprio botão. O rodapé é o mesmo:
  estado dos filtros, Limpar e Aplicar.
- **Arco do dropdown encaixado:** a borda arredondada da
  lista aberta agora casa com a do botão fechado, sem a
  segunda borda aparecendo nos cantos de cima. Vale para
  todo dropdown do app.

## Gêneros, tags e palavras-chave

- **Palavra-chave na mesma lista:** as palavras-chave do
  TMDB entraram na lista de gêneros e tags do Descobrir.
  Digitar na pesquisa do dropdown procura gênero, tag e
  palavra-chave juntos; não existe mais a lista separada
  de palavras-chave para abrir de novo.
- **Nome igual não duplica, mescla:** se uma palavra-chave
  tem o mesmo nome de um gênero ou de uma tag, aparece um
  item só. Escolher ele busca nas duas fontes e junta o
  resultado na mesma grade, sem repetir título.
- **Resultado dentro da busca:** o conteúdo da
  palavra-chave entra nos resultados do Descobrir e da
  busca, junto com o restante e filtrável pelo mesmo
  painel, em vez de abrir uma grade separada.

## Topo de catálogo

- **Topo alinhado:** a identidade da página à esquerda
  agora nasce na mesma linha do topo da barra de busca,
  com logo, nome e controles alinhados pelo topo.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.15-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.15-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.15-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.15-instavel-windows-x64.zip`

Quem já tem a 0.2.14a instalada pode atualizar por cima,
sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.14a-instavel...v0.2.15-instavel
