# PotePlay

Catálogo de filmes, séries e anime com o **Simkl no centro**, da
[Taverna do Pote](https://github.com/tavernadopote).

Um aplicativo estilo Stremio/Arvio, mas com o Simkl como espinha dorsal:
catálogo, busca e rastreamento pelo Simkl; fontes de vídeo por extensões que
o próprio usuário instala (protocolo de addon do Stremio); canais ao vivo
com EPG; perfis de família; rodando em celular, tablet, TV e computador,
leve o bastante para televisões fracas e aparelhos antigos.

## Estado

Em desenho e prototipação. O documento vivo do projeto está em
[`docs/roadmap.md`](docs/roadmap.md) e as telas validadas estão indexadas em
[`docs/mockups-indice.md`](docs/mockups-indice.md).

## Princípios

- **Leveza é requisito**: Android/TV usando o mínimo de RAM, para sobrar
  memória para o vídeo.
- **Catálogo completo**, incluindo mídias nichadas, com filtro adulto por
  perfil.
- **Fontes só por extensão do usuário**: nada de fonte embutida, nenhuma
  loja própria; repositórios são instaláveis.
- **Perfis de família**: uma conta do app, vários perfis, um Simkl por
  perfil.
- **Dois estilos de interface**: vidro (blur, pegada macOS/iOS) e Material
  (Material 3 / Material You). O player é fixo nos dois.

## Licença

Código aberto sob a [GNU GPL v3](LICENSE): pode usar, estudar, modificar e
distribuir, desde que o código continue aberto sob a mesma licença.
