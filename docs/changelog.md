# PotePlay — processo de changelog de release

Decisão do Leandro em 20/12/2026: toda release do PotePlay precisa
ter changelog próprio, preparado antes de publicar. O texto gerado
automaticamente pelo GitHub não basta — na 0.1.2 ele só jogou o link
de comparação, sem explicar o que mudou para quem vai baixar.

## Regra

1. Antes de criar a tag/publicar, escrever
   `docs/changelog-<versao>.md` (ex.: `docs/changelog-0.1.2.md`) e
   commitar esse arquivo junto da leva, para ele existir no
   repositório na tag da release.
2. O arquivo é a fonte das Release notes. Desde 21/12/2026 a
   publicação é automatizada: um commit na `main` com
   `[publicar v<versao>]` (ou `[publicar v<versao>-instavel]`) na
   mensagem faz o workflow criar a tag e a release usando este
   arquivo como notas — o Leandro não precisa criar tag/release na
   mão no GitHub.
3. Escrever em pt-BR, direto para quem usa o app, **sem emojis nem
   figurinhas** nos títulos ou no corpo.
4. Basear o texto no que realmente entrou: `docs/levas.md`, fila de
   prioridades e commits da leva. Pesquisa interna/estudo que não
   virou funcionalidade fica fora.
5. Agrupar por assunto quando ajudar (TV/controle, player,
   extensões, Detalhe/layout etc.), com bugs corrigidos ditos de
   forma clara, sem jargão de implementação.
6. Fechar com a seção "Qual arquivo baixar?", nomeando os assets da
   versão (celular `arm64-v8a`, TV `armeabi-v7a`, Linux AppImage,
   Windows ZIP), a nota de atualização por cima da versão anterior
   quando valer, e o link **Full Changelog** comparando a tag
   anterior com a nova.
7. Conferir antes de publicar: tag e título com `v` na frente
   (`v0.1.2`, não `0.1.2` — o workflow só anexa os arquivos em tag
   `v*`), prévia das notas renderizando a formatação e, depois do
   workflow verde, assets anexados na release.
8. Se algo do changelog precisar de correção depois de publicado,
   corrigir o arquivo no repositório e as notas da release juntos,
   para os dois nunca divergirem.

## Modelo

```markdown
# PotePlay <versao>

Resumo curto do foco da leva.

## <Assunto>

- **Novidade ou correção:** o que mudou para quem usa.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-<versao>-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-<versao>-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-<versao>-linux-x86_64.AppImage`
- **Windows:** `PotePlay-<versao>-windows-x64.zip`

Quem já tem a <versao-anterior> instalada pode atualizar por cima,
sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v<versao-anterior>...v<versao>
```

## Changelogs publicados

- [0.1.2](changelog-0.1.2.md)
