# PotePlay TV — acessibilidade D-pad, OK e Voltar

Registrado em 20/12/2026 a partir do teste do Leandro na TCL.
Gramática implementada na 0.1.2; auditoria de acabamento continua.
Estudos comparativos: Arvio em `docs/navegacao-arvio-tv.md`;
Nuvio/Stremio em `docs/navegacao-nuvio-stremio-tv.md`.

## Problema observado

1. Nas Configurações, ao navegar com o controle, uma barra deslizante
   capturou a direção e alterou o valor quando a intenção era apenas
   descer para outra configuração. Ele ficou preso em **Texto e layout**
   e não conseguiu chegar à configuração desejada.
2. Na Home da TV, os pôsteres estão menores do que o desejado. A meta
   dele é enxergar aproximadamente **3 pôsteres inteiros e metade do
   quarto** na área útil do carrossel, deixando claro que há mais para
   o lado e facilitando leitura/foco à distância.

## O que a pesquisa recomenda

- TV é interface de 10 pés: só direções, OK/centro e Voltar precisam
  alcançar tudo, sem armadilha de foco e sem depender de toque, hover,
  arrastar ou botão Menu.
- O foco é o cursor da TV: precisa ser inconfundível à distância, com
  combinação forte de borda, escala, brilho/sombra e/ou cor — o mesmo
  destaque padrão em navegação, categorias, capas e configurações.
- Cada tela abre com foco inicial previsível; ao voltar/fechar painel,
  o foco retorna ao elemento que chamou.
- Voltar recua **um nível por vez**: edição → controle focado → painel/
  seção → navegação → Home → sair. Nunca pula níveis nem fecha o app
  enquanto ainda há um nível interno aberto.
- Conteúdo e foco respeitam área segura de overscan (referência: 5%
  das bordas; em 960×540 dp, cerca de 48 dp laterais e 27 dp verticais),
  sem texto/controle cortado.
- No Android nativo, `SeekBarPreference` ajustável tradicionalmente usa
  esquerda/direita quando focado. Isso funciona numa lista em que o
  eixo vertical só navega, mas no PotePlay gerou alteração acidental e
  sensação de prisão. Portanto adotamos uma proteção mais explícita,
  pedida pelo Leandro: **focar/navegar nunca altera; OK entra em edição**.

Fontes consultadas:

- Android Developers — sistema de foco para TV:
  https://developer.android.com/design/ui/tv/guides/styles/focus-system
- Android Developers — migração Leanback/Compose TV, D-pad sem
  armadilhas, foco inicial e Voltar saindo da edição de texto:
  https://developer.android.com/agents/skills/tv/leanback-to-compose-tv-migration/skill
- Android Developers — `SeekBarPreference` e ajuste por esquerda/direita:
  https://developer.android.com/reference/android/support/v7/preference/SeekBarPreference
- Amazon Fire TV — navegação D-pad, foco/seleção e zona segura:
  https://developer.amazon.com/docs/fire-tv/design-and-user-experience-guidelines.html?tag=bettesworthconstruction-20

## Regra-mãe do PotePlay TV

> **Seta navega. OK age. Voltar recua um nível.**

Nenhuma seta, sozinha, altera configuração, status, ordem, seleção ou
valor enquanto a pessoa está apenas atravessando a tela. Isso vale para
sliders, segmented controls, chips, steppers, seletores, campos de
texto, reordenação e qualquer controle futuro — não só Texto e layout.

## Dois estados bem visíveis

### 1. Navegando (padrão)

- ↑/↓/←/→ movem o foco e rolam a tela quando necessário.
- O controle focado mostra nome, valor atual e, quando aplicável, a
  dica curta **“OK para ajustar”** ou **“OK para escolher”**.
- Slider é **uma única parada de foco** na linha inteira; a bolinha não
  vira uma parada separada nem captura as setas.
- Passar por cima de qualquer configuração não muda nada, mesmo
  segurando a seta ou repetindo a tecla.

### 2. Editando (só depois do OK)

- OK entra em edição e o visual muda de forma inequívoca: moldura/
  fundo de edição, valor ampliado e dica fixa
  **“← → ajustar · OK confirmar · Voltar cancelar”**.
- ←/→ alteram apenas o valor provisório, em passos do próprio controle.
- ↑/↓ não navegam nem alteram durante a edição; podem mostrar a dica
  de novo, sem prender a pessoa, porque OK e Voltar sempre saem.
- **OK confirma**, salva/aplica e volta ao estado Navegando no mesmo
  controle.
- **Voltar cancela**, restaura exatamente o valor anterior e volta ao
  estado Navegando no mesmo controle. Não sai da tela nesse toque.
- Se o ajuste tiver prévia ao vivo (fonte/escala/legenda), a prévia pode
  acompanhar o valor provisório, mas cancelar restaura a anterior e só
  confirmar persiste.

## Comportamento por tipo de controle

| Controle | Navegando | OK | Editando / aberto | Voltar |
|---|---|---|---|---|
| Slider | setas só movem foco | entra em edição | ←/→ passo a passo; OK confirma | cancela e restaura |
| Segmented/chips/seletor | setas só movem foco | abre opções ou entra em edição | setas movem escolha provisória; OK confirma | cancela e restaura |
| Interruptor | setas só movem foco | liga/desliga explicitamente | não precisa modo edição | recua um nível |
| Stepper −/+ | linha é uma parada; setas navegam | entra em edição | ←/→ diminui/aumenta; OK confirma | cancela e restaura |
| Campo de texto | setas navegam ao redor | abre teclado/edição | direções editam conforme teclado/cursor | sai da edição antes de sair da tela |
| Reordenar lista | setas movem foco | “pega” o item | ↑/↓ move provisoriamente; OK solta/confirma | cancela e restaura ordem |
| Botão/link/card | setas movem foco | executa/abre | — | recua um nível |
| Painel/modal | foco preso só dentro dele | confirma/escolhe | setas navegam opções | fecha e devolve foco a quem abriu |

Exceções conscientes, porque a ação é o próprio contexto e não uma
configuração atravessada por acidente:

- Player sem controles abertos: ←/→ podem retroceder/avançar e OK
  pausa/retoma, conforme o padrão de TV. Com painel/slider aberto,
  volta a valer Navegando × Editando.
- Carrossel: ←/→ movem entre capas; ↑/↓ trocam de fileira/seção.
  Nenhuma capa muda estado só por receber foco.

## Foco, rolagem e acessibilidade

- Destaque único e forte do banner em tudo: borda grossa + leve escala/
  brilho, sem ícone invisível e sem mudar o layout ao focar.
- Ao focar, o item inteiro entra na área segura visível; a rolagem
  acompanha antes de o foco encostar na borda.
- Foco inicial previsível em cada tela/painel e restauração ao voltar.
- Nenhum elemento acionável fora do alcance do D-pad; nenhuma armadilha
  sem saída por Voltar.
- Semântica para TalkBack/leitor: nome, valor, estado
  (navegando/editando), mínimo/máximo quando houver e dica de ação.
- Não depender só de cor para distinguir foco, edição e seleção.
- Alvos e textos legíveis do sofá; espaçamento padronizado para o foco
  não colidir com vizinhos.

## Pôsteres da Home TV: cerca de 3,5 visíveis

Meta visual do Leandro: **3 capas inteiras + metade da quarta** dentro
da largura útil do carrossel, depois de descontar barra lateral/
cabeçalho, título da fileira quando ele ocupar coluna, margens de
overscan e espaçamentos.

Regra de cálculo para a implementação:

```text
largura da capa ≈ (largura útil do carrossel − espaços entre capas) / 3,5
altura da capa = largura × 1,5   (pôster 2:3)
```

- Aplicar ao carrossel TV como modelo único da Home; não inventar um
  tamanho por fileira. Capas horizontais/quadradas seguem a mesma
  largura de coluna, com altura própria do formato.
- Reservar altura fixa para título + metadados abaixo da capa, para a
  fileira não pular ao carregar nem cortar o destaque do foco.
- A metade da quarta capa é sinal de rolagem; sem setas laterais de
  carrossel no layout TV.
- Conferir em golden/print TV e na TCL real: foco inteiro visível,
  título legível, fileira seguinte sem sobreposição e rolagem vertical
  previsível. Se a escala de interface/fonte do perfil mudar, manter a
  meta de ~3,5 na área útil sempre que couber sem esmagar texto.

## Critério de aceite da leva

1. Atravessar todas as Configurações só com setas não altera nenhum
   valor, seleção, interruptor ou ordem.
2. Em cada slider: OK entra, ←/→ ajusta, OK confirma; repetir e usar
   Voltar restaura o valor anterior sem sair da tela.
3. Segmented/chips/stepper/campo/reordenar seguem a mesma gramática.
4. Voltar sempre recua exatamente um nível e devolve o foco ao lugar
   certo; só fecha na Home conforme a configuração já combinada.
5. Home TV mostra aproximadamente 3,5 pôsteres por carrossel, com foco
   forte, metade da próxima capa visível e nada cortado nas bordas.
6. Teste automatizado de travessia/teclas + goldens TV olhados; teste
   final do Leandro com o controle da TCL.
