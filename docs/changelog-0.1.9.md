# PotePlay 0.1.9

- **Media3/ExoPlayer é o motor padrão da TV Android:** o vídeo vai do decodificador do aparelho direto pra uma Surface nativa, sem copiar cada quadro pra memória e sem passar pela textura da interface — era esse caminho que congestionava a TCL mesmo em fonte 1080p leve. Buffer com teto em bytes pra TV de pouca memória (32 MiB no vídeo, 24 MiB no ao vivo).
- **libmpv continua como reserva:** se o Media3 não abrir uma fonte, travar ou demorar demais, o libmpv tenta a mesma fonte na mesma posição, com as faixas de áudio/legenda escolhidas. No PC e no celular o libmpv segue sendo o padrão.
- **Motor interno nas Configurações:** Automático (Media3 na TV, libmpv fora dela), Media3 forçado no Android ou libmpv forçado, em Configurações → Player.
- Controles, painéis de Fontes/Áudio/Legendas/Qualidade, velocidade, formato de tela, legendas externas e de extensões, progresso e próximo episódio seguem os mesmos nos dois motores. Atraso fino de áudio/legenda, redução pra estéreo, normalização e capítulos do arquivo são ajustes do libmpv e somem do painel quando o Media3 está tocando, com o aviso no lugar.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.8-instavel...v0.1.9-instavel
