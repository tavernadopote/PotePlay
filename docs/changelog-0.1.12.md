# PotePlay 0.1.12

Esta versão junta a leva 0.1.11 (filtros, AniList/Trakt, rastreio com abas e contenção do player da TV) com os itens abaixo.

- **Relatório de erro da TV pelo celular:** o QR não leva mais só um resumo enxuto direto pro GitHub — ele abre uma página local no celular (mesma rede, só enquanto o diálogo estiver aberto na TV) com o relatório completo, botão pra copiar e botão pra abrir a issue já preenchida. Sem rede local, o QR de resumo continua como reserva.

- **AniList sem registrar app próprio:** o PotePlay agora já vem com o Client ID oficial da AniList embutido (identificador público do app; nenhum segredo vai no aplicativo). Em Contas → AniList é só entrar e aprovar — acabou o passo de registrar um app e colar Client ID.

- **Entrar com AniList pelo celular:** a AniList tem página web de aprovação, mas devolve um token pra copiar — e copiar token com controle na TV ninguém merece. Agora, em Contas → AniList, a TV mostra um QR: o celular abre a página de aprovação da AniList, você aprova lá e envia o token de volta pra TV, que conecta sozinha. No PC o botão abre a aprovação direto (QR também disponível) e colar o token na mão continua como reserva.

- **Chromecast:** no celular, o botão Cast no player descobre Chromecast/TV com Cast na rede e transmite pra TV pelo receiver padrão do Google (sem registro nem taxa), já na posição atual. O celular vira controle: tocar/pausar, voltar/avançar 10s, volume/mudo, legenda externa WebVTT/TTML e encerrar retomando no celular de onde a TV parou. Fonte que exige cabeçalho, MKV ou legenda em outro formato avisa antes, porque o Chromecast busca o vídeo sozinho e pode recusar.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.10-instavel...v0.1.12-instavel
