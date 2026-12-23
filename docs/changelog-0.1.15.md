# PotePlay 0.1.15-instavel

Última build do dia, focada em otimização máxima do consumo
de memória ao abrir um vídeo na TV fraca e em deixar o app
mais leve no geral.

## Player na TV e memória

- **Áudio AAC/MP3 sempre por software na TV:** o
  decodificador de áudio de hardware da TCL falhava ao iniciar
  e o vídeo não tocava; agora ele nem entra na lista para
  esses formatos. Forçar hardware continua sendo ajuste
  avançado, desligado por padrão.
- **Buffer limitado pela memória livre real:** o teto agora
  nasce da RAM livre no momento de abrir (um quarto dela,
  entre 8 e 24 MiB na TV fraca), em vez de um valor fixo pelo
  total que disputava com o resto do aparelho.
- **Caches liberados antes do vídeo:** ao abrir o player na
  TV, imagens decodificadas e caches leves da sessão são
  soltados antes, e o cache de imagens do app ficou menor.
- **Player interno nunca cai para o player da TV:** com o
  interno ligado, erro fica dentro do app, com mensagem
  honesta e opção de trocar de fonte. O player do aparelho
  só abre se for escolhido nas Configurações.

## Diagnóstico pelo celular

- **QR grande e primeiro na tela**, com a página do celular
  levando o diagnóstico inteiro e botão de copiar.
- **Código curto de reserva** para digitar o endereço quando
  a câmera não lê o QR.
- **Caixa de texto rolável pelo controle**, com barra de
  rolagem visível, mostrando o texto exato que o celular
  recebe.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.1.15-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.1.15-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.1.15-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.1.15-instavel-windows-x64.zip`

Quem já tem a 0.1.14-instavel instalada pode atualizar por
cima, sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.14-instavel...v0.1.15-instavel
