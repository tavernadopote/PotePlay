# PotePlay 0.1.12

Esta versão junta a leva 0.1.11 (filtros, AniList/Trakt, rastreio com abas e contenção do player da TV) com os itens abaixo.

- **Relatório de erro da TV pelo celular:** o QR não leva mais só um resumo enxuto direto pro GitHub — ele abre uma página local no celular (mesma rede, só enquanto o diálogo estiver aberto na TV) com o relatório completo, botão pra copiar e botão pra abrir a issue já preenchida. Sem rede local, o QR de resumo continua como reserva.

- **Chromecast:** no celular, o botão Cast no player descobre Chromecast/TV com Cast na rede e transmite pra TV pelo receiver padrão do Google (sem registro nem taxa), já na posição atual. O celular vira controle: tocar/pausar, voltar/avançar 10s, volume/mudo, legenda externa WebVTT/TTML e encerrar retomando no celular de onde a TV parou. Fonte que exige cabeçalho, MKV ou legenda em outro formato avisa antes, porque o Chromecast busca o vídeo sozinho e pode recusar.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.10-instavel...v0.1.12-instavel
