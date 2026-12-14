# PotePlay — app (protótipo)

Catálogo de filmes, séries e anime com o Simkl no centro, da Taverna do Pote.
Um código Flutter para PC (Linux/Windows), celular e, depois, TV.

## Estado do protótipo

- Abas Início, Busca, Descobrir e Configurações, em pt-BR.
- Layout adaptável: barra lateral estreita só de ícones em tela larga
  (PC/TV) e barra inferior no celular. Tema escuro preto, verde padrão,
  texto compacto.
- Busca real na API do Simkl (`/search/{all|movie|tv|anime}`, paginação de
  50 em 50, "carregar mais"), detalhe com sinopse (`/movies|tv|anime/{id}`)
  e Descobrir com filtros de tipo/ano/gênero (`POST /search/random`).
- Sem extensões e sem player ainda: os botões Assistir/Fontes estão
  desabilitados de propósito nesta fase.

## client_id do Simkl

A busca de verdade precisa de um `client_id` (grátis): crie um app em
simkl.com/settings/developer — tipo **Mobile, desktop & browser apps**
(não TV-only, porque o tipo não muda depois) — e cole o client_id em
Configurações dentro do app. Ele fica salvo só no aparelho. Sem ele, o app
mostra dados marcados como exemplo.

## Metas de leveza (missão do projeto)

A TV alvo (TCL do Leandro) tem **1 GB de RAM total** — o Android consome
quase tudo —, **pouco mais de 2 GB de armazenamento** e **só instala APK
armeabi-v7a** (arm64-v8a não instala). Leveza extrema é requisito, não
enfeite:

- Pôsteres pequenos (240 px de largura via wsrv.nl), cache de imagens
  limitado a 100 itens / 16 MB.
- Listas preguiçosas (`GridView.builder`), nada de blur pesado por padrão.
- Dependências mínimas: só `http` e `shared_preferences` além do Flutter.
- Builds Android **split-per-abi incluindo armeabi-v7a**
  (`flutter build apk --split-per-abi`); o `abiFilters` do projeto já lista
  armeabi-v7a, arm64-v8a e x86_64 — nunca remover o v7a.
- Ordem de entrega: primeiro PC em **AppImage**, depois APK de celular e
  TV (v7a).

## Como rodar

```bash
flutter pub get
flutter run -d linux        # PC
flutter run                 # celular conectado
flutter analyze && flutter test
```

Build Linux + AppImage:

```bash
flutter build linux --release
tool/make-appimage.sh       # gera PotePlay-x86_64.AppImage (usa appimagetool)
```

Pré-requisitos do build Linux: clang, cmake, ninja, pkg-config e GTK 3 dev
(`sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev`).

APK (celular e TV):

```bash
flutter build apk --release --split-per-abi
# TV: instalar o app-armeabi-v7a-release.apk
```

## Licença

GPL-3.0, como o restante do projeto (ver `../LICENSE`).
