# Layout — estudo Kototoro/Kotatsu (20/12/2026)

Inspiração de comportamento, sem copiar código. Kototoro
deriva do Kotatsu; a documentação pública confirma
descoberta em multi-carrossel, transições compartilhadas
configuráveis em Configurações → Aparência e paleta/fundo
dinâmicos a partir da capa. A família Kotatsu usa modos de
lista (grade, lista, lista detalhada) e tamanho da grade
em porcentagem, com modo próprio para histórico/sugestões.

## O que já entrou no PotePlay (0.1.2)

- Colunas de cartazes editáveis no celular (padrão 3) e na
  TV (padrão 4) + linhas visíveis na TV (padrão 2), em
  Aparência → Texto e layout. Vale carrossel da Home e
  grade das páginas de conteúdo.
- Na TV a largura também respeita a altura: linhas ×
  cartaz + título não estoura a tela nem o overscan.

## Ideias úteis pra aprovar depois (não implementar sem sim)

1. **Tamanho da grade em %** além das colunas: um ajuste
   fino (80–120%) pra quem acha o cartaz grande/pequeno
   sem mudar a contagem. Barato, mas pode confundir com
   colunas — só se o Leandro pedir.
2. **Modo lista detalhada** nas páginas de conteúdo
   (capa pequena + título/ano/nota/sinopse curta): bom
   pra Minha Lista grande no celular. Custo médio
   (segundo molde de card + foco TV).
3. **Modo por seção** (Home grade, Minha Lista lista):
   só depois do item 2 existir.
4. **Transição capa → Detalhe** (hero): bonito, mas pesa
   na TCL fraca; só com interruptor e desligado na TV.
5. **Fundo/paleta pela capa no Detalhe**: já há cor do
   sistema; paleta por capa é enfeite com custo de
   decodificação — estacionado.

## Não trazer

- Grade adaptativa por largura mínima sem contagem: o
  Leandro pediu número visível previsível (TV 4), que é
  melhor pra controle remoto e foco.
- Configuração por fonte/espaço: complexidade sem ganho
  pro catálogo Simkl/TMDB.
