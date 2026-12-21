# PotePlay 0.1.6

Correção urgente do vídeo travando nos primeiros segundos na TV fraca, a partir do teste do Leandro na TCL em 21/12/2026.

## Player leve na TV

- **Decodificação Android sem cópia de frame:** o player usava no Android o mesmo `auto-copy` criado para o Linux/APU. Isso copiava cada frame decodificado para a memória e enviava de volta para a textura. Na TV, o PotePlay agora usa o caminho seguro do MediaCodec (`auto-safe`); o Linux mantém o comportamento já provado.
- **Cache com teto duro:** na TV, o buffer de rede cai de até cerca de 200 MiB para 32 MiB para frente e 4 MiB para trás, com janela de 30 segundos. Rede lenta pausa para encher um colchão pequeno em vez de picotar.
- **Fonte automática até 1080p:** se houver alternativa até 1080p, 1440p/4K saem da escolha automática e da fila de reserva na TV. A lista manual de Fontes continua mostrando tudo, e fonte 4K continua sendo usada se for a única opção.
- **Textura no máximo em 720p na TV**, escala barata, descarte de frame atrasado e codecs de hardware seguros.
- **Menos trabalho disputando com o vídeo:** pré-busca do próximo episódio desligada na TV, diagnóstico espaçado quando o overlay está desligado e normalização de volume com filtro leve na TV.

- **Menu do episódio com foco visível:** segurar OK abre o menu já com anel grosso na primeira opção; setas andam entre assistir/fontes/marcar, OK escolhe e voltar fecha sem escolher.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

## Junto nesta versão: tudo da 0.1.5 (que não chegou a sair)

A 0.1.5 não foi publicada porque o CI parou no `flutter analyze` (3 avisos de informação tratados como erro). As correções dela entram aqui:

- Foco visível em switches e na pílula Escuro/Claro/Sistema (OK entra, lados escolhem, OK confirma, voltar cancela); círculo perfeito na barra horizontal da TV; anel de foco colado nas bordas de qualquer botão/chip/capa e em qualquer tipo de controle de configuração.
- Detalhe linha por linha; banner da Home sem botões internos no controle, OK abre a página do conteúdo.
- Adicionar extensão pelo celular (QR) na TV, com página local temporária e confirmação no controle.
- Calendário: subir de um dia cai em Semana/Mês; Minha Lista com título, contagem, busca e filtros numa linha só; filtros do Descobrir compactos e tipos de busca de volta depois do traço.
- Criação de perfil leve na TV (emojis recolhidos, teclado não abre sozinho, voltar fecha só o teclado); "Quem vai assistir?" navega só entre usuários, com botão único "Editar perfis".
- Perfil infantil valendo em todas as telas; sem classificação conhecida o título some.
- Configurações em grade de cartões em toda interface, inclusive TV.

<!-- republicação após limite temporário do Maven no CI -->
