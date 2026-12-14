# Mockups do app — base de referência

Mockups validados ou corrigidos, separados e datados, para puxar de novo
quando precisar sem refazer. Os arquivos crus do gerador ficam na raiz desta
pasta; as referências vigentes ficam em `aprovados/<data>/` com nome limpo.
Ao aprovar uma versão nova, copiar para a pasta da data e atualizar esta
lista com o que mudou.

Identidade vigente: tema escuro/preto, verde padrão de destaque, barra
lateral de TV estreita só com ícones, cartão vertical para mídias, quadrado
só para canais, horizontal só em carrossel configurado. Linguagem
minimalista, ícones SVG de uma cor só (família tipo Lucide), fonte aberta
completa com padrão compacto. Dois estilos de interface escolhíveis:
**vidro** (blur, escuro no tema escuro e claro no tema claro, pegada
macOS/iOS) e **Material** (Material 3 / Material You, do Google, com cor
dinâmica do sistema). **O player é fixo nos dois estilos**: a interface de
vídeo aprovada não muda.

Nomes, pôsteres, canais, times e serviços nas imagens são invenções do
gerador; vale a estrutura, a proporção e a identidade.

## 2026-12-14 — fila principal concluída (26 telas)

- `aprovados/2026-12-14/tv-inicio-tres-cartoes.webp` — Home TV aprovada
  ("ficou perfeito"): continuar horizontal, em alta vertical, canais
  quadrados com logo. Referência visual principal.
- `aprovados/2026-12-14/tv-perfis-limpo.webp` — "Quem está assistindo?"
  corrigido: só cartões de usuário, sem barra lateral; editar via opções ou
  apertar e segurar.
- `aprovados/2026-12-14/tv-detalhe.webp` — detalhe do título: pôster
  vertical, sinopse, botões, episódios horizontais com progresso.
- `aprovados/2026-12-14/tv-calendario.webp` — semana em colunas, hoje em
  verde.
- `aprovados/2026-12-14/tv-busca.webp` — busca/descoberta TV: abas, filtros
  em chips, grade vertical, contador de resultados.
- `aprovados/2026-12-14/pc-busca.webp` — busca no PC: painel de filtros
  completo, navegação com texto, grade densa, detalhes ao passar o mouse.
  PC não é TV grande.
- `aprovados/2026-12-14/celular-inicio.webp` — Home celular verde, navegação
  inferior.
- `aprovados/2026-12-14/celular-busca.webp` — busca celular: abas, chips de
  filtro, grade vertical.
- `aprovados/2026-12-14/celular-canais.webp` — canais celular: pastas em
  chips, logo quadrado, agora/a seguir.
- `aprovados/2026-12-14/celular-esportes.webp` — esportes celular (v7
  validada): evento como mídia de capa horizontal dividida na diagonal nas
  cores dos times, escudos nas pontas, placar dentro da capa (quem manda é a
  extensão), texto do evento abaixo, cartões normais em carrossel por
  categoria, todos do mesmo tamanho inclusive "Ao vivo agora". Na imagem, a
  fileira do meio saiu larga demais por erro do gerador; vale a proporção
  das outras fileiras.
- `aprovados/2026-12-14/pc-canais.webp` — canais no PC: pastas à esquerda,
  grade agora/a seguir no centro, prévia do canal selecionado à direita.
- `aprovados/2026-12-14/celular-canais-epg.webp` — canais/EPG celular
  aprovado: lista em tela cheia, duas colunas (canal fixo à esquerda, linha
  do tempo rolável à direita, linha verde do "agora"), nenhum canal abrindo
  sozinho ao entrar. Prévia do canal é opção ligável/desligável nas
  configurações.
- `aprovados/2026-12-14/tv-canais-epg.webp` — canais/EPG na TV, mesma lógica
  de duas colunas.
- `aprovados/2026-12-14/pc-canais-epg.webp` — canais/EPG no PC, mesma lógica
  de duas colunas.
- `aprovados/2026-12-14/tv-minha-lista.webp` — Minha lista na TV.
- `aprovados/2026-12-14/pc-minha-lista.webp` — Minha lista no PC.
- `aprovados/2026-12-14/celular-detalhe.webp` — detalhe do título no celular.
- `aprovados/2026-12-14/pc-detalhe.webp` — detalhe do título no PC.
- `aprovados/2026-12-14/celular-calendario.webp` — calendário no celular,
  semana em colunas, hoje em verde.
- `aprovados/2026-12-14/pc-calendario.webp` — calendário no PC, semana em
  colunas. O gerador clareou o fundo da grade; no desenho ela continua
  escura.
- `aprovados/2026-12-14/celular-primeira-abertura.webp` — primeira abertura
  aprovada ("perfeito"): grade de pôsteres na diagonal ao fundo, escurecida,
  botões minimalistas por cima — acessar conta compacto, criar conta menor
  abaixo, continuar sem conta discreto.
- `aprovados/2026-12-14/tv-qr-pareamento.webp` — QR da TV para configurar
  pelo celular, mesmo fundo diagonal. Correção registrada: "Continuar sem
  conta" como botão um pouco mais destacado, fácil de achar no controle.
- `aprovados/2026-12-14/tv-editar-perfil.webp` — editar perfil, com avatar
  de emoji. Correção registrada: alternância Adulto/Infantil, e a faixa
  etária só aparece ao escolher Infantil (no celular economiza espaço; TV e
  PC podem mostrar direto, perfil novo já vem Adulto).
- `aprovados/2026-12-14/tv-fontes.webp` — janela de Fontes corrigida
  ("tá bom assim"): filtro por extensão em chips no topo, fontes HTTP sem
  sementes, P2P com sementes, qualidade/tamanho/áudio/legenda. A fonte do
  mockup está grande; o padrão real é compacto.
- `aprovados/2026-12-14/tv-player.webp` — player aprovado ("perfeito"):
  minimalista, cena respirando, linhas de baixo finas, fileira de botões
  acima da barra de tempo (que tem linha própria, para não brigar com
  avançar/voltar do controle), Pular abertura/encerramento flutuante à
  direita sobre o vídeo com fundo cinza escuro translúcido, sombra degradê
  só no topo para contraste do título. Interface fixa em qualquer tema.
- `aprovados/2026-12-14/tv-configuracoes.webp` — configurações, por último
  como pedido: Vídeo, Idiomas e legendas, Interface, Reprodução e fontes,
  Canais, Perfis e contas, Extensões, Acessibilidade, Armazenamento, Sobre.
  Correção registrada: organização aprovada, mas fonte padrão menor e mais
  respiro, nada espremido nem bruto.

## Substituídos (não usar como referência)

- TV início roxo com barra larga de texto e cartão de controle flutuante.
- TV descoberta azul e canais verde da primeira leva (identidade antiga).
- TV cartões verticais v1 (cartões quadrados demais; corrigido nos três
  cartões).
- TV perfis com barra lateral (corrigido no perfis limpo).
- Esportes v1–v6 (lista, capas sem diagonal, tela cheia, cartões grandes,
  quadrados e largos demais; vigente é a v7).
- Primeira abertura v1/v2 (botões preenchendo a tela; vigente é a
  minimalista com fundo diagonal).
- Fontes v1 (sem filtro por extensão; vigente é a v2).
- Player v1–v3 (controles grandes, botões na linha da barra, pular embaixo;
  vigente é a v4 com sombra só no topo).

## Ainda falta (opcional, telas de apoio)

Configurar os carrosséis da Início e escolher tema/cor/estilo (vidro ou
Material). A fila principal de mockups está concluída; o que falta decidir
não é desenho: nome, tecnologia, licença exata e registro no Simkl.
