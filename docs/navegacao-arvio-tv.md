# Navegação e Configurações TV — estudo do Arvio

Registrado em 20/12/2026 a pedido do Leandro. O Arvio já era uma das
inspirações do PotePlay e, no uso real dele na TV, a tela de
configurações é referência de navegação por controle. Este documento
estuda **comportamento e desenho de interação**, sem copiar código,
textos, ícones ou identidade visual. O repositório público do Arvio é
Apache-2.0, mas a regra do PotePlay continua sendo implementar do zero
na nossa gramática. Complemento posterior: Nuvio/Stremio em
`docs/navegacao-nuvio-stremio-tv.md`.

## Método e limites da evidência

Fontes públicas consultadas:

- Repositório e README do Arvio:
  https://github.com/ProdigyV21/ARVIO
- Guias oficiais de Android TV, extensões, perfis/aparência:
  https://arvio.tv/android-tv-media-hub/
  https://arvio.tv/stremio-addons-android-tv/
  https://arvio.tv/profiles-sync-personalize/
- Notas públicas de versões 2.2, 2.3, 2.4 e 2.5, que descrevem
  correções concretas de foco, Configurações, menus e desempenho:
  https://newreleases.io/project/github/ProdigyV21/ARVIO/release/v2.2
  https://newreleases.io/project/github/ProdigyV21/ARVIO/release/v2.3
  https://newreleases.io/project/github/ProdigyV21/ARVIO/release/v2.4

Não foi feita auditoria linha a linha do código do Arvio nem teste
instrumentado do APK nesta leva. Portanto:

- **Confirmado por fonte oficial/nota de versão:** estrutura de
  categorias, anel de foco, cor de destaque, QR para digitar/login,
  restauração de foco, redução de redraws e separação foco × seleção.
- **Inferência de desenho:** como esses elementos provavelmente se
  combinam na experiência que o Leandro elogia.
- **Não confirmado:** comportamento exato de slider, stepper,
  segmented e Voltar em cada controle do Arvio. Não devemos afirmar
  que ele usa a mesma transação OK/confirmar/cancelar do PotePlay sem
  teste direto ou fonte específica.

## O que o Arvio faz bem

### 1. TV é o formato principal, não um celular esticado

O Arvio se apresenta como hub Android TV/Google TV/Fire TV, com Home
de fileiras, pôsteres de tamanho consistente, billboard e **anel de
foco claro**. A navegação principal e as Configurações foram pensadas
para D-pad desde o desenho, não adaptadas depois do toque.

Lição: no PotePlay, layout TV precisa ter componentes próprios de
foco e travessia. Reaproveitar a mesma tela do celular/PC só mudando
a largura reproduz os problemas relatados: pastas sem destaque,
temas difíceis de localizar e slider capturando a navegação.

### 2. Configurações por categorias nomeadas pelo assunto

Os guias oficiais mostram caminhos curtos e previsíveis, por exemplo:

- Configurações → Interface → Cor de destaque / Navegação
- Configurações → Contas
- Configurações → Extensões → Adicionar extensão
- Configurações → Catálogos
- Configurações → TV / Servidor doméstico
- Configurações → Idioma e áudio

A pessoa procura pelo **assunto**, não pela implementação. Cada
categoria reúne ações relacionadas e o caminho pode ser ensinado em
uma frase.

Lição: manter categorias estáveis, nomes humanos e profundidade
curta. Evitar esconder uma opção importante em subpasta genérica ou
espalhar o mesmo assunto em três lugares.

### 3. Linha de configuração legível sem abrir

As notas da versão 2.2 destacam escolhas de Configurações com
**valor atual, chevron, interruptor e estado de conexão mais claros**.
Isso permite varrer a tela com o controle e saber o estado antes de
pressionar OK.

Anatomia recomendada para cada linha TV do PotePlay:

```text
[ícone] Nome da opção              Valor atual  ›
        Descrição curta, só se ajudar
```

- Nome sempre à esquerda.
- Valor/estado sempre alinhado à direita.
- Chevron só quando OK abre outra tela/escolha.
- Interruptor só quando OK liga/desliga.
- Estado de conexão/erro com texto, nunca só cor.
- Descrição curta não pode empurrar o valor para fora da área segura.

### 4. Foco uniforme e temático

O Arvio permite escolher a cor de destaque e ela muda anéis de foco,
botões e itens selecionados. A versão 2.5 registra explicitamente
uma **borda de foco uniforme e temática nas Configurações da TV**.
Antes disso, versões anteriores já corrigiam bordas em busca,
filtros, coleções, lista e Detalhe.

Lição: foco não pode ser um efeito diferente por tela. No PotePlay,
o destaque padrão do banner deve virar um componente/modelo único
para:

- navegação principal;
- pastas e linhas de Configurações;
- temas e amostras de cor;
- chips, segmented e seletores;
- capas, episódios, elenco e relacionados;
- painéis do player;
- diálogos e menus.

A cor pode acompanhar o tema/perfil, mas a forma do foco continua a
mesma. Foco precisa continuar visível mesmo se a cor escolhida for
parecida com o fundo: borda grossa + fundo/elevação/escala leve, sem
depender só de cor.

### 5. Foco não é seleção

Nas notas da 2.2, menus focados têm linha branca com conteúdo preto e
o **check indica a seleção real**, não apenas onde o foco está.
Essa separação é crucial em temas, idiomas, qualidade, legendas e
qualquer lista de escolha.

No PotePlay, três estados precisam ser visualmente distintos:

| Estado | Significado | Sinal visual |
|---|---|---|
| Focado | “estou aqui com o controle” | borda/destaque padrão |
| Selecionado | “este é o valor salvo” | check, ponto ou selo persistente |
| Editando | “setas agora mudam valor provisório” | moldura/fundo de edição + dica de teclas |

Nunca usar o mesmo preenchimento para focado e selecionado. Ao mover
o foco por uma lista de temas, por exemplo, o tema salvo continua
marcado; só muda depois da confirmação prevista na gramática.

### 6. Foco restaurado e sem saltos ao rolar

Versões recentes do Arvio corrigiram:

- restauração de foco ao rolar Configurações e voltar de controles;
- foco da lista de fontes permanecendo na linha pretendida;
- saltos verticais e perda de foco no Detalhe;
- indicadores de foco em busca/filtros;
- foco preservado ao expandir cards e ao entrar/sair de faixas.

Lição: foco é estado de navegação, não efeito colateral da rolagem.
Cada tela/painel do PotePlay deve lembrar a última parada válida e
restaurá-la ao voltar, fechar diálogo, terminar carregamento ou
reordenar conteúdo. Se o item sumir, o foco vai para o vizinho
lógico mais próximo — nunca para o nada nem para o topo sem motivo.

### 7. Menos redraw, sensação de leveza

A 2.4 reduziu redraws e trabalho de foco desnecessários na Home e
nas Configurações sem remover animações. A 2.5 fala em listas/foco
mais suaves e menos trabalho ocioso. Isso conversa diretamente com
o delay percebido pelo Leandro na TCL.

Lição: mover o foco deve redesenhar só o item que perdeu foco, o que
ganhou foco e, no máximo, a faixa que rola. Evitar reconstruir a
página inteira, recarregar imagens ou recalcular catálogos a cada
seta. Animação de foco curta e barata; em modo econômico/TV fraca,
reduzir ou desligar expansão e blur.

### 8. Digitar na TV é exceção, não caminho principal

O Arvio usa QR para login e para digitar em campos suportados das
Configurações pelo celular, além de QR para configurar extensão.
Isso reduz teclado na tela e erro de controle.

O PotePlay já segue essa direção no login Simkl por QR. Estender o
princípio quando fizer sentido: URL de extensão/lista, chave/token e
outros textos longos devem oferecer QR/celular ou colar de forma
assistida, mantendo digitação manual como reserva. Nunca mostrar
segredo no QR, log ou print.

### 9. Reordenar e organizar sem sair do controle

Em Catálogos, o Arvio lista as fileiras da Home e permite mover,
renomear ou remover. A operação importante fica no mesmo lugar onde
a pessoa vê o resultado.

Lição: organizar Home, extensões e canais precisa de uma gramática
única de “pegar → mover → soltar/cancelar”, com foco preso no item
pego e restauração ao terminar. Não depender de arrastar, hover ou
botões pequenos demais para o sofá.

## Comparação com a gramática atual do PotePlay

Gramática vigente em `docs/tv-dpad-acessibilidade.md` e na 0.1.2:

> **Seta navega. OK age. Voltar recua um nível.**
> Navegar nunca altera valor; OK entra em edição; ←/→ ajusta valor
> provisório; OK confirma; Voltar cancela/restaura.

| Dimensão | Arvio (evidência pública) | PotePlay atual | Avaliação |
|---|---|---|---|
| Formato TV | TV-first, fileiras e anel de foco | Layout TV próprio, sidebar/topo, foco padrão banner | Alinhado; falta uniformidade total |
| Categorias | Assuntos curtos: Interface, Contas, Extensões, Catálogos, TV | Categorias + subpáginas em Configurações | Alinhado; auditar nomes/profundidade |
| Linha de opção | Valor, chevron, switch e conexão claros | Valor aparece em muitas linhas, mas nem sempre padronizado | Adotar anatomia única |
| Foco | Borda uniforme temática em Configurações; cor configurável | Destaque banner padronizado na 0.1.1/0.1.2, ainda com relatos em pastas/temas | Prioridade máxima |
| Foco × seleção | Check = seleção; linha focada é outro sinal | Seleção e foco ainda podem se confundir em temas/seletores | Separar explicitamente |
| Slider/stepper | Comportamento exato não confirmado nas fontes | OK entra, setas ajustam provisório, OK confirma, Voltar cancela | Manter; é mais seguro para o problema relatado |
| Texto | QR para login/campos/extensão | QR Simkl; TextField TV em dois estados | Expandir QR com cuidado |
| Voltar | Não detalhado nas fontes consultadas | Recua um nível; edição cancela antes de sair | Manter regra do PotePlay |
| Restauração | Correções frequentes de foco ao rolar/voltar | Regra registrada, implementação precisa de auditoria tela a tela | Criar testes de travessia |
| Desempenho | Menos redraw/foco ocioso | Delay percebido na TCL; carrossel aliviado na 0.1.2 | Medir Configurações e temas |
| Home | Pôsteres consistentes, billboard, expansão opcional | Cartazes configuráveis, padrão TV 4; banner próprio | Não copiar expansão pesada |
| Player | Menus focados e HUD consistente nas notas | Painéis tela inteira Android, voltar fecha painel | Aplicar foco/seleção uniformes |

## O que adotar

1. **Modelo único de linha de Configurações TV** com nome, descrição
   opcional, valor à direita e affordance correta (chevron, switch,
   check ou “OK para ajustar”).
2. **Componente único de foco TV**, usado sem exceção em pastas,
   temas, linhas, chips, capas e painéis. Nada de foco invisível ou
   só mudança sutil de cor.
3. **Separação foco × selecionado × editando** em toda escolha.
4. **Memória de foco por tela/painel**, com restauração ao voltar,
   fechar, carregar e reordenar.
5. **Travessia previsível**: cima/baixo percorrem a coluna; esquerda
   volta para categorias/navegação quando estiver na borda; direita
   entra no conteúdo; nenhuma seta fica sem resposta se há destino
   visual naquela direção.
6. **QR para texto longo/login**, sem expor segredo.
7. **Orçamento de redraw por tecla**: foco não reconstrói a tela
   inteira nem dispara rede/imagem nova.

## O que adaptar, não copiar

- **Cor de destaque:** o PotePlay já tem paletas por perfil e cor do
  sistema. A lição é o foco acompanhar o tema com contraste
  garantido, não criar outra lista de cores concorrente.
- **Cards expansíveis/billboard:** bonito, mas pode pesar na TCL de
  ~1 GB. Só com interruptor, desligado por padrão na TV fraca e sem
  roubar foco.
- **Categorias do Arvio:** usar o princípio de assunto curto, não a
  mesma árvore. O PotePlay tem Simkl no centro, perfis, canais,
  extensões e localização próprios.
- **Menus brancos:** o princípio é contraste e check de seleção; a
  aparência continua Material 3/PotePlay.

## O que não trazer

- Código, assets, textos ou layout pixel a pixel do Arvio.
- Alteração de valor só por focar/atravessar uma configuração.
- Slider capturando cima/baixo ou prendendo a travessia.
- Foco que some após rolagem, carregamento ou fechamento de painel.
- Expansão, blur, trailer automático ou prévia pesada como padrão na
  TCL fraca.
- Dependência de Menu, toque, hover, arrastar ou teclado físico.

## Critérios de aceite para a próxima auditoria TV

1. Abrir Configurações na TCL e atravessar todas as pastas só com
   setas: sempre dá para dizer onde o foco está, inclusive Temas.
2. Entrar numa pasta, descer até o fim e voltar: foco retorna à pasta
   ou linha que chamou, sem salto para o topo.
3. Passar por slider, segmented, chips, stepper, texto e reordenar
   sem alterar nada.
4. Em cada controle editável: OK entra, setas ajustam, OK confirma;
   repetir e Voltar restaura o valor anterior sem sair da tela.
5. Numa lista de temas/opções, foco, seleção salva e edição são três
   sinais diferentes e legíveis do sofá.
6. Esquerda na borda do conteúdo alcança categorias/navegação;
   direita retorna ao conteúdo na última linha lembrada.
7. Fechar diálogo/painel devolve o foco a quem abriu.
8. Segurar seta rola sem perder foco, sem alterar valores e sem
   sensação de peso; soltar para no item visível esperado.
9. Campo longo oferece QR/celular quando aplicável e continua
   utilizável só com controle.
10. Teste automatizado de travessia/teclas + goldens TV + teste do
    Leandro na TCL antes de declarar resolvido.

## Decisão registrada

O Arvio entra como **referência de comportamento de navegação e
Configurações TV**, ao lado dos guias Android TV/Fire TV. A gramática
do PotePlay não muda: **seta navega, OK age, Voltar recua um nível**.
O que muda é o acabamento exigido: linha padronizada, foco uniforme,
seleção separada, restauração confiável e redraw barato.
