# Navegação e Configurações TV — estudo do Nuvio e do Stremio

Registrado em 20/12/2026 a pedido do Leandro, como complemento ao
estudo do Arvio em `docs/navegacao-arvio-tv.md`. Objetivo: usar os três
como referências de **comportamento**, sem copiar código, textos,
ícones, identidade visual ou layout pixel a pixel.

Resumo da leitura:

- **Nuvio** é a referência de profundidade organizada: muitas opções,
  mas agrupadas em categorias/seções, com painel mestre-detalhe e
  componentes de configuração padronizados.
- **Stremio** é a referência de contenção: poucos destinos, poucas
  configurações, padrões sensatos e o essencial perto da reprodução.
- **Arvio** continua sendo a referência de acabamento TV: foco
  uniforme, foco × seleção separados, restauração de foco e redraw
  barato.
- A gramática do PotePlay não muda: **seta navega, OK age, Voltar
  recua um nível**; navegar nunca altera valor.

## Método e limites da evidência

Fontes públicas consultadas:

- NuvioTV oficial, notas da versão 1.1.0:
  https://github.com/NuvioMedia/NuvioTV/releases/tag/1.1.0
- Documentação gerada a partir de um retrato público do código do
  NuvioTV (DeepWiki, repositório `tapframe/NuvioTV`), útil para a
  arquitetura de Configurações, mas **não necessariamente idêntica à
  versão oficial atual**:
  https://deepwiki.com/tapframe/NuvioTV/7-settings-and-configuration
- Wiki pública do Nuvio sobre interface/personalização:
  https://nuvio.wiki/settings/ui-and-customization
- Stremio oficial, lançamento do app Android TV e lista inicial de
  configurações:
  https://blog.stremio.com/stremio-for-android-tv-now-in-google-play-store/
- Stremio oficial, atualização Android TV 1.10.2 com revisão de
  Configurações, Biblioteca e menu de navegação:
  https://blog.stremio.com/stremio-tech-update-79-stremio-android-tv-android-mobile-updated/

Não foi feita auditoria do APK nem teste instrumentado dos dois apps
nesta leva. Portanto:

- **Confirmado por fonte oficial:** Nuvio reorganiza Configurações em
  categorias agrupadas/seções focadas, corrige foco em Detalhe,
  Configurações, extensões e player, adiciona rótulos de leitor de
  tela e reduz recomposição/memória em TVs fracas. Stremio Android TV
  nasceu para D-pad, com Descobrir filtrável, prévia generosa de
  metadados e um conjunto enxuto de configurações de reprodução,
  áudio, legendas, idioma e exibição.
- **Confirmado no retrato público do NuvioTV:** Configurações em dois
  painéis (categorias à esquerda, conteúdo à direita), componentes
  reutilizáveis por tipo de opção, foco inicial automático, anel de
  foco, escala leve ao focar, diálogos com foco automático/check/
  cancelar e slider ajustável por ←/→ quando focado.
- **Não confirmado:** comportamento exato e atual de cada slider,
  stepper, Voltar e restauração de foco no Nuvio oficial e no
  Stremio. Não afirmar que qualquer um deles usa a transação
  OK/confirmar/cancelar do PotePlay sem teste direto.

## Nuvio — profundidade sem virar labirinto

### 1. Mestre-detalhe: categoria sempre visível

No retrato público, Configurações usa dois painéis: categorias numa
coluna fixa à esquerda e o conteúdo da categoria à direita. A pessoa
nunca perde o contexto de onde está, e trocar de assunto não exige
voltar para uma tela anterior.

Lição para o PotePlay: na TV, pastas de Configurações devem funcionar
como **mestre-detalhe**, não como uma pilha de telas soltas:

- coluna de categorias sempre visível;
- categoria selecionada marcada mesmo quando o foco está no conteúdo;
- foco da categoria e foco do conteúdo são estados diferentes;
- ← na borda do conteúdo volta às categorias; → entra no conteúdo;
- Voltar do conteúdo volta às categorias antes de sair de
  Configurações, salvo quando há edição/diálogo aberto.

Isso ataca diretamente o relato do Leandro de não saber onde estava
nas pastas e em Aparência/Temas.

### 2. Categorias agrupadas e seções focadas

A versão oficial 1.1.0 registra Configurações reorganizadas com
categorias agrupadas, seções focadas e rastreamento mostrado inline.
A wiki pública mostra a amplitude atual: conta, aparência, layout,
conteúdo, integrações, reprodução, avançado e sobre, com opções como
estilo das Configurações, fonte, cores, Home e cartões.

Lição: profundidade é aceitável quando cada opção mora num assunto
previsível e a seção aberta mostra só o que pertence àquele assunto.
O PotePlay já tem muitos assuntos próprios — Simkl, TMDB, perfis,
canais, extensões, localização, player — e não deve escondê-los para
parecer simples; deve agrupá-los melhor.

Regra prática:

- categoria = assunto que a pessoa procura;
- seção = grupo curto dentro do assunto;
- opção avançada continua no assunto certo, marcada como avançada,
  não jogada numa pasta genérica que mistura tudo;
- estado importante aparece inline na linha, sem abrir outra tela.

### 3. Um componente para cada tipo de opção

O retrato público descreve componentes compartilhados: cartão de
interruptor, item de navegação com chevron/valor, slider com valor e
unidade, seletor de cor com prévia e escolha única com check.

Lição: padronizar a anatomia, como já registrado no estudo do Arvio,
e fechar a taxonomia do PotePlay:

| Tipo | Linha TV mostra | OK faz |
|---|---|---|
| Interruptor | nome + estado ligado/desligado | alterna explicitamente |
| Escolha | nome + valor atual + chevron | abre opções/check |
| Número/slider | nome + valor/unidade + “OK para ajustar” | entra em edição |
| Cor/tema | nome + amostra + check do salvo | abre escolha |
| Ação | nome + consequência curta | executa/confirma |
| Conta/conexão | nome + estado em texto | abre conectar/gerenciar |

Nenhum tipo inventa um gesto próprio. A pessoa aprende uma vez.

### 4. Diálogo de escolha bem-comportado

Nos diálogos descritos, o conteúdo recebe foco ao abrir, a opção
salva tem check, há cancelar explícito e Voltar dispensa o diálogo.

Lição: toda escolha do PotePlay — tema, idioma, qualidade, legenda,
ordenação — deve abrir já focada, mostrar o valor salvo com check,
distinguir foco de seleção e devolver o foco a quem chamou ao fechar,
confirmar ou cancelar.

### 5. Foco, leitor de tela e TV fraca são requisito

As notas oficiais citam correções de foco em várias superfícies,
rótulos de leitor de tela em Configurações/extensões/catálogos e
menos recomposição/memória em TVs de pouca RAM.

Lição: foco não é enfeite visual. Cada linha precisa de nome, valor,
estado e dica de ação para tecnologia assistiva; mover o foco não
pode reconstruir a tela inteira nem disparar rede/imagem nova. Isso
reforça o orçamento de redraw já adotado a partir do Arvio.

### 6. O que não trazer do Nuvio

- **Slider alterando direto com ←/→ ao focar.** No retrato público,
  esquerda/direita ajustam o valor do slider focado. Foi exatamente o
  tipo de captura que prendeu o Leandro em Texto e layout. No
  PotePlay, seta atravessa; só depois do OK ela ajusta valor
  provisório, com confirmar/cancelar.
- **Botões −/+ como paradas extras de foco** quando isso multiplica
  paradas e prende a travessia. A linha inteira é uma parada; a
  edição acontece dentro dela.
- **Escala/crossfade/hero/trailer como padrão** se custarem fluidez na
  TCL de ~1 GB. Efeito só com interruptor e desligado por padrão no
  modo econômico/TV fraca.
- **Amplitude pela amplitude.** Ter opção para tudo não autoriza
  opção decorativa: no PotePlay, o que aparece tem de funcionar e
  ter consequência real.

## Stremio — contenção e caminho curto

### 1. Poucos destinos, nomes estáveis

O Stremio organiza o uso em poucos lugares reconhecíveis — quadro/
Home, Descobrir, Biblioteca, Calendário, Busca, Extensões e
Configurações — com os mesmos nomes entre plataformas. A pessoa não
precisa reaprender o mapa ao trocar de aparelho.

Lição: o PotePlay deve proteger a estabilidade dos destinos
principais. Função nova entra num destino existente sempre que
possível; destino novo só quando é uma jornada própria, como Canais.
Nome de destino não muda por moda.

### 2. Configurações enxutas e ligadas ao uso

Na estreia Android TV, as configurações eram quase só o que afeta
assistir: próximo episódio automático, decodificação por hardware,
player externo, tempo de busca, idiomas de áudio/legenda, estilo de
legenda, idioma da interface, exibição da lista de fontes e taxa de
atualização. Atualizações posteriores revisaram a interface de
Configurações e adicionaram itens pontuais, sem transformar a tela
num painel de controle de avião.

Lição: cada configuração precisa responder “o que muda quando eu
mexo nisso?”. Se a resposta é vaga, ela não entra. Padrão de fábrica
deve ser o comportamento certo para a maioria, para a tela de
Configurações ser exceção, não etapa obrigatória.

Isso não significa copiar a escassez do Stremio: o Leandro já sofreu
com filtros limitados e quer controle de layout, perfis, fontes e
localização. Contenção aqui é **clareza**, não falta de função.

### 3. Descobrir com filtro acessível e prévia generosa

O lançamento Android TV destacou Descobrir refeito, filtros fáceis de
alcançar e área generosa de prévia de metadados. A jornada é: filtrar
pouco, ver bastante do título focado, decidir sem abrir e voltar.

Lição: manter filtro alcançável em poucos toques e prévia legível do
item focado. No PotePlay, os filtros combináveis continuam superiores
em capacidade; a lição do Stremio é não enterrar o caminho até eles
nem esconder o resultado da escolha.

### 4. Extensões são destino, não subpasta escondida

Instalar/gerenciar extensões tem lugar próprio e visível, separado
das preferências gerais. Configuração pesada de extensão pode ser
feita fora da TV e sincronizada, em vez de exigir digitação longa com
controle.

Lição: Extensões continua destino de primeira classe no PotePlay.
Texto longo — URL, chave, token, lista — pede QR/celular ou colar
assistido, com digitação manual como reserva. Nunca mostrar segredo
em QR, log ou print.

### 5. O que não trazer do Stremio

- **Minimalismo que remove controle necessário:** temas quase
  inexistentes, layout pouco configurável e filtros limitados não
  servem ao desenho do PotePlay.
- **Configurar em outro aparelho como único caminho.** QR/celular é
  atalho; a TV precisa continuar autossuficiente com D-pad.
- **Conta/sincronização como pré-requisito** para o básico funcionar.
  O PotePlay é local primeiro; conta é backup/sincronização, não
  pedágio.
- **Assumir comportamento de foco não documentado.** O Stremio nasceu
  para D-pad, mas as fontes oficiais consultadas não detalham slider,
  cancelar edição nem restauração de foco; nossa gramática continua
  valendo por decisão própria.

## Comparação dos três com o PotePlay

| Dimensão | Arvio | Nuvio | Stremio | PotePlay |
|---|---|---|---|---|
| Papel como referência | Acabamento TV | Profundidade organizada | Contenção/caminho curto | Simkl no centro, perfis, canais |
| Configurações | Categorias por assunto, linha valor/chevron/switch | Mestre-detalhe, categorias agrupadas, seções focadas | Poucas opções, ligadas a assistir | Categorias próprias; adotar mestre-detalhe |
| Foco | Borda uniforme temática | Anel + escala leve; correções frequentes | D-pad desde a origem; detalhe pouco documentado | Destaque padrão do banner em tudo |
| Foco × seleção | Check = seleção, foco é outro sinal | Check em escolha/diálogo; categoria selecionada ≠ foco | Não detalhado nas fontes | Separar foco × selecionado × editando |
| Slider | Exato não confirmado | ←/→ ajusta ao focar no retrato público | Exato não confirmado | OK entra; setas ajustam provisório; OK confirma; Voltar cancela |
| Texto longo | QR login/campos/extensão | Conta/QR e gestão fora da TV ajudam | Configuração externa/sincronizada ajuda | QR Simkl; expandir QR sem expor segredo |
| Desempenho | Menos redraw/foco ocioso | Menos recomposição/memória em TV fraca | App enxuto de destinos/opções | Orçamento de redraw; modo econômico |
| Personalização | Cor de destaque, Home configurável | Ampla: aparência, layout, conteúdo, integrações | Restrita | Ampla, mas sem opção decorativa |
| Risco se copiar mal | Expansão/blur pesado | Labirinto de opções; slider capturando seta | Falta de controle/filtros | — |

## Decisões para o PotePlay

1. **Configurações TV em mestre-detalhe**: categorias à esquerda,
   conteúdo à direita, categoria selecionada sempre visível e foco
   restaurado ao atravessar entre os painéis.
2. **Taxonomia única de linhas** por tipo de opção, com valor/estado
   inline e affordance correta.
3. **Diálogo de escolha padrão**: foco inicial previsível, check no
   salvo, cancelar explícito, Voltar fecha um nível e devolve foco.
4. **Contenção estilo Stremio**: destino novo só para jornada própria;
   configuração nova só com consequência clara e padrão sensato.
5. **Profundidade estilo Nuvio**: agrupar por assunto e seção focada,
   sem esconder função importante nem espalhar o mesmo assunto.
6. **Acabamento estilo Arvio**: foco uniforme, seleção separada,
   restauração confiável e redraw barato.
7. **Gramática intacta**: seta navega, OK age, Voltar recua um nível;
   navegar nunca altera; edição confirma/cancela.
8. **QR como atalho, nunca pedágio**: texto longo ganha caminho pelo
   celular, mas tudo continua possível só com o controle.
9. **Acessibilidade nomeada**: linha focada anuncia nome, valor,
   estado e ação; foco nunca depende só de cor.

## Critérios de aceite adicionais

1. Em Configurações TV, a categoria atual continua identificável
   mesmo com o foco no conteúdo, inclusive Aparência/Temas.
2. ← na borda do conteúdo volta às categorias na categoria atual;
   → retorna ao conteúdo na última linha lembrada.
3. Atravessar categorias não altera nenhuma opção; só muda o painel
   mostrado.
4. Toda escolha abre focada, mostra check no valor salvo e fecha com
   OK/Voltar devolvendo o foco a quem chamou.
5. Slider continua uma parada só: passar não altera; OK entra;
   ←/→ ajusta provisório; OK confirma; Voltar restaura.
6. Nenhuma configuração nova entra sem consequência demonstrável e
   padrão de fábrica sensato.
7. Segurar seta em Configurações/Temas não perde foco, não altera
   valores e não reconstrói a tela inteira a cada tecla.
8. Teste automatizado de travessia/teclas + goldens TV + teste do
   Leandro na TCL antes de declarar resolvido.

## Decisão registrada

Nuvio e Stremio entram como referências complementares ao Arvio:
**Nuvio ensina a organizar profundidade, Stremio ensina a não
inchar o caminho, Arvio ensina o acabamento do foco.** O PotePlay
mantém identidade, Simkl no centro, perfis/canais próprios e a
gramática **seta navega, OK age, Voltar recua um nível**.
