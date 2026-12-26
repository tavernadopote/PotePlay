# PotePlay 0.2.8

Leva acumulada depois da 0.2.7: investigação completa da
reprodução na TV Android comparando com a 0.2.0 e com outros
apps, codecs do aparelho na frente, canais com navegação
rápida dentro do player, ícones de status de rastreio e uma
rodada de proporção e alinhamento no celular e no PC.

## Reprodução na TV

- **Caminho da 0.2.0 restaurado:** contenções empilhadas
  depois da 0.2.0 eram a causa da regressão. O limite duro
  que deselecionava a única faixa de vídeo (áudio tocando
  com tela preta, sem erro) saiu; o buffer voltou à fórmula
  folgada; o teto automático de 720p só vale com RAM
  apertada, com folga o 1080p volta também na TV fraca.
- **Codecs do aparelho primeiro:** o app identifica os
  decodificadores do aparelho e prioriza o hardware do
  fabricante (na TCL, os OMX.MS de AVC, HEVC, VP9, AV1, AC3
  e EAC3). O FFmpeg interno só entra quando o aparelho não
  tem decodificador para aquele formato. Sem hardware de
  vídeo, a fonte falha com nome e a fila desce, nunca
  decodifica 720p/1080p por CPU numa TV fraca.
- **Vídeo preto vira falha detectada:** tocando sem primeiro
  frame, o app desce a fila de fontes em vez de tocar o
  filme inteiro sem imagem. O diagnóstico mostra o
  decodificador que engajou, a faixa selecionada e o
  primeiro frame.
- **Busca não disputa com o vídeo na TV fraca:** a busca de
  fontes termina antes de o player nascer, e fonte morta ou
  de host em resfriamento não entra na escolha automática.

## Canais

- **Navegação rápida dentro do player:** botão Canais (tecla
  G no PC) abre a lista lateral dos canais do contexto atual
  com o programa de agora do EPG; tocar troca de canal sem
  sair do vídeo.
- **Fontes do canal na barra:** as variantes mescladas do
  mesmo canal aparecem para trocar na mão sem sair do vídeo;
  o automático continua descendo sozinho se a fonte cair.

## Interface

- **Ícones de status de rastreio:** quero assistir,
  assistindo, assistido, em pausa e abandonado ganham
  desenho próprio no popup, no menu, no filtro, no botão do
  Detalhe e no selo do card, inclusive em Recomendados e
  Similares. A bandeirinha genérica saiu.
- **Nota em bolinhas:** a nota do popup vira uma linha só de
  bolinhas pequenas, e a selecionada expande em destaque.
- **Botões proporcionais:** fora da TV os botões encolhem
  para o tamanho de mouse e dedo; na TV o alvo do controle
  continua grande.
- **Escala do celular corrigida:** subir a proporção cresce
  os elementos sem encolher a tela, e a ilha inferior ganha
  tamanho de dedo.
- **Ilha continua ilha:** a página da mídia não troca mais a
  ilha pela barra fixa, e a barra fixa é a mesma na Home e
  no Detalhe, seguindo a escala.
- **Fileira do Detalhe alinhada:** Fontes, Trailer e
  Assistindo somados fecham a largura do Continuar.
- **Hero da Home sem faixa preta:** o outdoor dissolve em
  degradê a partir do selo Em alta, e desce abaixo da dock
  flutuante para não cobrir o rosto dos personagens.
- **Voltar discreto no PC:** só o ícone, ao lado do perfil,
  sem pílula sobre a capa.
- **Sinopse não rebaixa:** sinopse completa no idioma
  preferido não é trocada por uma encurtada de outra fonte;
  português curto continua vencendo inglês longo.
- **Foco da folha de Fontes alinhado:** o destaque acompanha
  o layout durante e depois da busca na TV.
- **Ícone no AppImage:** o pacote Linux gerado na publicação
  volta a trazer o ícone do PotePlay.

## Limites honestos desta versão

- O player não está declarado corrigido: a prova é na TCL,
  com fonte comum diferente das que reiniciaram a TV,
  primeiro 720p e depois 1080p, conferindo no diagnóstico
  o decodificador de hardware e o primeiro frame.
- Não repetir a fonte ou a build que reiniciou a TCL.
- Transmissão Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.8-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.8-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.8-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.8-instavel-windows-x64.zip`

Quem já tem a 0.2.7 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.7-instavel...v0.2.8-instavel
