# PotePlay — fila por prioridade

Criada em 19/12/2026 a pedido do Leandro: metas/lista com
prioridade definida, **bug sempre na frente de adição**.
Atualizar aqui quando um item entrar, sair ou mudar de nível;
o histórico do que já entrou continua em `docs/levas.md`.

Regras que valem pra fila inteira:

- Instável fecha a cada ~10 modificações; estável (beta)
  fecha a cada ~30–50 modificações estabilizadas
  (0.1 → 0.2 → 0.3).
- Versão só fecha quando o Leandro diz que a leva acabou.
- Toda entrega vai com a listinha do que entrou.
- Nada de opção de enfeite: o que aparece tem que funcionar.

## P0 — antes de fechar a 0.1.0 (primeira estável)

1. **Teste do Leandro na 0.0.61** — status/episódios
   persistindo em título TMDB/extensão (O Melhor de Tudo,
   JoJo), Assistido marcando todos, sem botão Salvar.
   Só esse teste confirma a correção do bug severo.
2. ~~Verificador de atualização~~ — **feito na 0.0.62**
   (decisão do Leandro 19/12/2026, antes da tag).
3. **Pré-requisitos da publicação** (do desenho de canais):
   - Workflow já subido pelo Leandro em 19/12/2026
     (`.github/workflows/build.yml` está no repo) —
     falta conferir o resultado na aba Actions e baixar
     os artifacts pra testar.
   - APK instalando no celular e na TV (armeabi-v7a),
     EXE do Windows abrindo.
   - Repositório público (update pelo app consulta as
     releases sem token embutido).
   - Keystore próprio como secret antes do primeiro APK
     público (trocar de chave depois quebra o update).
   - Workflow: tag `-instavel` vira pre-release sozinha;
     assets com nome padronizado
     (`PotePlay-<versão>-android-arm64-v8a.apk`,
     `-android-armeabi-v7a.apk`, `-linux-x86_64.AppImage`,
     `-windows-x64.zip`) + `SHA256SUMS.txt`.

## P1 — próxima instável (candidatos, ~10 itens)

- **Contas em cards** (Leandro, 19/12/2026): cada conta
  vira card amigável, card próprio de sincronização
  local × Simkl com validação e detalhes, visual mais
  dinâmico e menos bruto que o Material puro atual.

## Aguardando o sim do Leandro (não implementar antes)

- **Utilidades de player estilo VLC/MPV**, nesta ordem
  sugerida: ir pra tempo específico, capítulos, loop A-B,
  foto do quadro, atalhos de faixa, quadro a quadro,
  equalizador/normalização, marcadores. Conversão,
  gravação, efeitos e skins descartados por ora.
  Detalhe em `docs/levas.md`.

## P2 — depois da beta

- **Temporadas de anime pelos relacionados do Simkl**:
  ícones Temporada 1/2/3 ligando pras entradas
  continuação/prequela, sem remover nada; mesmo botão
  de temporada, por trás dois comportamentos (série
  troca episódios, anime abre a página da temporada).
  Inclui a leva cuidadosa de temporadas unificadas sem
  quebrar a marcação (numeração do Simkl é a verdade).
- **Múltiplos rastreadores** (AniList/MyAnimeList/Trakt/
  Kitsu além do Simkl, aba Local na caixa de rastreio):
  o mais avançado vence (episódio/status/nota maior
  atualiza o menor). Foco atual continua Simkl.
- **Pareamento LAN / servidor / teia de aparelhos**:
  completo + servidor + cliente, mapa dinâmico dos
  aparelhos, sincronização sem nuvem.
- **Chromecast**: celular vira controle de reprodução.
- **Player Android/TV**: Media3/ExoPlayer padrão no APK,
  libmpv de reserva, cache menor pra TV de ~1 GB.
- **Conta do app / nuvem de configuração**: login,
  pareamento da TV por QR, sincronizar
  configurações/perfis/extensões.

## Futuro distante (só com o app perfeitamente funcional)

- Assinatura opcional baratinha (~R$ 1–2) pela nuvem
  própria de sincronização; o app continua aberto e
  gratuito, o serviço é que se paga.
- PotePlay como launcher/home da TV, começando pelo
  básico (apps instalados).

## Estacionado / descartado (não empurrar)

- **IPTV/Pluto**: de lado a pedido do Leandro; o caminho
  do player ao vivo já provou funcionar com canal de
  extensão, o problema é a lista/sessão do Pluto.
- **Abrir episódio no streaming oficial** sem extensão:
  ideia descartada pelo Leandro, não re-propor.

## Feito recentemente (não repetir na fila)

- 0.0.59: categorias da extensão no Descobrir inteiro,
  Minha Lista no modelo novo com contagem real, colar
  token TMDB funcionando.
- 0.0.60: cor Sistema com variante clara/escura, base
  Windows, workflow completo, guia (`docs/guia.md`) e
  site de apresentação com prints seguros.
- 0.0.61: identidade local por qualquer ID (local
  primeiro, Simkl backup), Assistido marca todos,
  salvamento automático sem botão Salvar.
- Workflow subido no GitHub pelo Leandro (19/12/2026).
- 0.0.62: verificador de atualização + interruptor de
  instável, antes da tag v0.1.0.
- 0.0.63: bug rolagem Home (placeholder exato + fileira viva); Actions diagnosticado (assets PNG ausentes no repo).
