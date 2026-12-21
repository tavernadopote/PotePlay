# PotePlay 0.1.3

Leva de correções da TV, a partir do teste do Leandro na TCL em 21/12/2026: foco visível em tudo, banner inteiro focável, calendário por dia, Configurações mais compactas e performance na navegação. Correções seguem na linha 0.1.x (0.1.3/0.1.4); recursos grandes como LAN ficam pra 0.2.

## TV e controle remoto

- **Barra horizontal é o padrão** na TV e no PC. Quem já escolheu a coluna lateral continua com ela; perfil novo nasce com o cabeçalho no topo.
- **Anel de foco visível de verdade** no Descobrir (filtros, busca, navegação), nos filtros das outras abas e no Detalhe (temporada, gêneros, relacionados, recomendados, similares, elenco). A causa era a moldura de foco não acender quando o foco estava no campo de busca.
- **Busca sem sobreposição:** a dica "OK para editar" virou uma pílula ao lado da seta, no mesmo tamanho do texto do campo, e só aparece com o campo focado.
- **Banner inteiro focável:** o foco pousa no banner todo, não nos botões dentro dele. Esquerda/direita troca o banner; no limite, sai pra navegação. Cima vai pra navegação, baixo vai pra primeira fileira e OK abre o título.
- **Detalhe sem capa cortada:** voltar pras ações (Assistir/Fontes/Trailer) mostra o pôster inteiro de novo, sem o Trailer travado no topo.
- **Calendário por dia:** navega pelos dias, OK abre um popup com as mídias daquele dia e Voltar fecha o popup voltando pro dia. Vale pra semana e mês.
- **Cards menores por padrão na TV:** 7 colunas (era 4), como o Leandro testou e gostou. Continua editável em Aparência; janela estreita limita as colunas pra não espremer o card.

## Configurações

- Título no topo e **pastas fixas do lado** na TV, sempre no modelo mestre-detalhe.
- Pastas compactas na TV: sem descrição longa, resumo curto — mais pastas visíveis sem rolar.
- **Selo "fora do padrão"** em cada pasta com configurações alteradas, com a quantidade, e filtro **"Só modificadas"** pra ver só essas pastas.
- No topo ou no fim de uma pasta, cima/baixo param ali: não pulam pra coluna do lado. Pra trocar de coluna é esquerda/direita.
- Seletor de **Layout** com moldura de foco visível em cada opção; busca das Configurações com anel visível.
- **Cards das Configurações preenchidos com cor leve** em todo aparelho; o anel lilás de foco é só do controle na TV — no celular ele não acende mais em vários cards ao mesmo tempo.
- **Celular: pastas das Configurações em grade de botões** (ícone, nome e resumo); tocar abre a tela da pasta espaçosa. Na TV continua o mestre-detalhe com as pastas fixas do lado.
- O interruptor de versões instáveis agora se chama **"Incluir atualizações instáveis"**.

## Performance na TV fraca

- Moldura de foco refeita: um coordenador único em vez de cada chip/card varrer a árvore a cada tecla — era parte do enrijecimento da navegação.
- Slider (escala da interface, fonte, colunas) agora ajusta em rascunho e só aplica/salva no OK: antes cada seta rebuildava o app inteiro, o travamento pior das Configurações.
- Cliques rápidos não acumulam mais: OK/Voltar repetido e rajada de setas enfileirada após um travamento são descartados, sem o app "andar sozinho" depois.
- Banner decodifica imagem menor na TV, gastando menos memória na TCL de 1 GB.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.1.3-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.1.3-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.1.3-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.1.3-windows-x64.zip`

Quem já tem a 0.1.2 instalada pode atualizar por cima, sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.2...v0.1.3
