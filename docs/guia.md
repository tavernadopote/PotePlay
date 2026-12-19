# PotePlay — guia completo

Catálogo de filmes, séries e anime com o **Simkl no centro**
(busca, descoberta com filtros combináveis e rastreamento),
metadados enriquecidos pelo **TMDB** (opcional, com a sua
chave) e fontes de vídeo só por **extensões que você
instala** (protocolo de addon do Stremio). Um app só pra
PC, celular, tablet e TV, leve o bastante pra TV fraca.
Código aberto GPL-3.0. O PotePlay não hospeda vídeo nem
traz lista/fonte embutida.

## Começando do zero (sem nada configurado)

1. Na primeira abertura, crie seu usuário (ícone, nome;
   adulto ou infantil com teto de idade; PIN opcional).
2. Sem login e sem extensão o app já mostra Em alta e
   calendário, e sua lista funciona **local** neste aparelho.
3. Conecte o Simkl quando quiser sincronizar na nuvem.
4. Adicione sua chave TMDB quando quiser sinopse/elenco em
   português e onde assistir.
5. Instale extensões quando quiser fontes pra assistir.
   Sem extensão, os botões Assistir/Fontes somem e o app é
   um rastreador completo.

## Simkl — o que é e por que conectar

O Simkl é o serviço de rastreamento: guarda o que você
assiste, quer assistir, assistiu, pausou ou abandonou, com
episódios marcados e nota. No PotePlay ele é a base: busca
e descoberta de anime (catálogo AniDB, incluindo formatos
OVA/ONA/especial), calendário de episódios, biblioteca.

- Conectar: Configurações → Contas → Simkl (ou no banner da
  Home / criação de usuário). Login abre no navegador.
- Sem conectar: lista e progresso ficam locais; ao conectar,
  pareia sozinho — o mais novo atualiza, o que falta adiciona.
- Limite da conta grátis: 500 pedidos autenticados/dia,
  compartilhados entre apps. O PotePlay guarda cópia local
  da biblioteca e cache pra gastar o mínimo; se a cota
  acabar, ele avisa e continua utilizável com o local.

## TMDB — o que é e por que a chave é sua

O TMDB complementa o que o Simkl não tem: sinopse e título
em português, elenco e filmografia, onde assistir no
Brasil, páginas de streaming/emissora/ator/estúdio.

- A chave é **sua e gratuita**: Configurações → Contas →
  TMDB → "Pegar meu token no TMDB", crie a conta, peça uma
  chave de API e cole o token de leitura. O app nunca
  mostra nem copia o token salvo.
- Sem chave, tudo funciona pelo Simkl; com chave, os
  recursos TMDB ligam por padrão e cada um pode desligar.
- Compartilhar: a chave pode valer pros outros perfis da
  casa ou só pro seu. Quem apaga, apaga só pra si.

## Extensões (fontes de vídeo)

Extensão é um addon no protocolo do Stremio que você
instala pelo endereço do manifesto (Configurações →
Extensões). Não há loja embutida nem extensão promovida;
loja só se você instalar um catálogo de addons.

- Assistir (automático) escolhe a melhor fonte pela sua
  hierarquia (idioma/qualidade/sinal, ordem sua); Fontes
  mostra tudo que a extensão entrega pra escolher na mão.
- Se a fonte cair no meio, o app tenta a próxima sozinho
  mantendo a posição.
- Extensão com busca entra na busca mesclada e no
  Descobrir, com as categorias dela, filtrada pelo sistema
  completo do app.
- Configurar extensão na TV: ícone QR ao lado de
  Configurar, escaneie com o celular, configure lá e cole
  o link de volta — o app reconhece e pergunta se atualiza.
- Compartilhar por perfil igual à chave TMDB.

## Áreas do app

- **Início**: banner rolável de destaques, Continuar
  assistindo e Minha Lista sempre primeiro, carrosséis
  (Em alta, calendário, streamings, extensões, esporte ao
  vivo) com "Ver tudo". Ordem congela enquanto você está
  nela; relevância aprende localmente, sem mandar dado pra
  fora.
- **Descobrir**: busca + filtros combináveis de verdade —
  tipo, gênero, ano/década, país, emissora/plataforma,
  formato (TV/filme/OVA/ONA/especial), nota, localizado,
  ocultar biblioteca — e Organizar separado de filtrar.
  Fonte Mesclado (padrão)/Simkl/TMDB/extensão. Histórico
  de pesquisa na barra.
- **Minha Lista**: tudo que você salvou, com busca, filtro
  por status (inclui Todos) e contagem real.
- **Calendário**: só o que você segue — episódios da semana
  e do mês.
- **Canais**: listas suas (M3U/Xtream/Stalker) + canais de
  extensão, grade de programação quando a lista oferece,
  favoritos, numeração sua, estilos de visualização.
  Nenhuma lista vem embutida.
- **Detalhe**: sinopse, elenco clicável, episódios com
  marcação, caixa de rastreio (status, episódios, nota),
  onde assistir agrupado, relacionados/recomendados,
  trailer dentro do app.
- **Player**: interno leve; clique pausa, duplo tela cheia,
  gestos no celular (brilho/volume/seek), atalhos de
  teclado e controle, pular abertura/encerramento quando
  há tempo real, legendas/áudio com atraso ajustável,
  formato de tela e zoom. Player externo (MPV/VLC) opcional.

## Perfis e família

Cada perfil tem tema, lista, login Simkl, carrosséis e
teto de idade próprios. Conteúdo adulto é opt-in e some de
recomendações pra perfil infantil. PIN opcional com teclado
próprio na TV. Exportar/importar configuração e clonar
perfil em Configurações → Perfis (segredos nunca viajam).

## Aparência

Tema claro/escuro/do sistema, paletas nomeadas e **Sistema**
(cor do aparelho: Noctalia/pywal no Linux detectados
sozinhos, Material You no Android, destaque no Windows —
com variante clara e escura geradas da mesma cor, contraste
sempre certo), AMOLED, geometria das formas, tamanho de
texto/escala, layout PC/celular/TV, navegação coluna ou
cabeçalho, modo econômico pra aparelho fraco, selos na capa
ligáveis/desligáveis.

## Privacidade e limites honestos

- Sem conta do app: perfis e dados são locais; nuvem é a
  do Simkl, com a sua conta.
- Relevância da Home é local, nada sai do aparelho.
- O app não contorna DRM nem streaming oficial; onde
  assistir só informa.
- APK da beta assina com chave debug (instalar/testar).

## Roadmap

Beta 0.1.0: AppImage + APK celular/TV + Windows. Depois:
temporadas de anime pelos relacionados, múltiplos
rastreadores (AniList/MAL/Trakt/Kitsu), pareamento LAN/
servidor, Chromecast. Detalhe em `docs/roadmap.md` e
`docs/levas.md`.
