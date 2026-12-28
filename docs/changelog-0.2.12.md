# PotePlay 0.2.12

Leva fechada pelo Leandro depois dos testes da 0.2.11 no
celular, no PC e na TCL: a interface inteira passa a seguir
a proporção da dock, com um mural de componentes únicos,
e vários desenhos que tinham vazado na TV foram corrigidos.

## Interface padronizada

- **Botões na proporção da dock:** a dock aprovada vira a
  régua de tamanho de todo botão do app — 36 de altura,
  ícone 18, texto 14. Calendário, Detalhe, voltar,
  compartilhar e chips de temporada deixam de ser gigantes
  perto da dock, inclusive na TV. No celular o alvo de dedo
  continua confortável.
- **Mural de componentes únicos:** botão, chip, card
  selecionável e foco agora nascem de peças únicas, como
  os componentes do Figma. Mudar a peça muda toda tela que
  usa ela, e o foco é desenhado pelo próprio elemento, no
  retângulo e no raio exatos dele — sem objeto por cima
  tentando imitar o padrão. Em Aparência, com Preto AMOLED
  selecionado e escala menor ou maior, a borda fica colada
  no card e a curva não passa mais sobre o texto.

## Atividade

- **Título e chips fora da dock:** na aba Atividade, o
  título não fica mais escondido atrás do ícone de usuário
  e os chips Histórico, Lançamentos recentes e Agrupar por
  mídia não ficam mais embaixo da dock flutuante.
- **Uma parada por card na TV:** a navegação pelo controle
  passa de card em card, sem parar na lixeira nem no botão
  de ver episódios. OK no grupo expande os episódios e OK
  de novo recolhe; segurar abre o menu com Abrir mídia e
  Excluir do histórico. A borda de foco fica colada no
  card, sem sobrar embaixo.

## Home e hero

- **Hero da TV com cards laterais:** o outdoor com laterais
  borradas, que tinha sido descartado, não aparece mais na
  TV. Mesmo em economia de rede ou Total, o destaque mantém
  o card central no formato da arte com o anterior e o
  próximo menores e escurecidos dos lados.
- **Hero gira na otimização:** na TV em economia, o
  destaque não fica mais fixo num outdoor só. Ele gira
  devagar, a cada 10 segundos, sem gastar rede nova, e as
  setas continuam girando na mão.
- **Continuar assistindo por atividade recente:** o
  primeiro da fileira é sempre o mais recente — vale o
  último assistido, o progresso salvo e o episódio novo que
  acabou de sair. Série assistida há dias volta ao destaque
  quando sai episódio, na frente de títulos assistidos
  depois dela mas antes do lançamento. Assistindo antigos
  sem atividade ficam atrás dos recentes.

## Rastreio e títulos

- **Radial longe da mão:** segurar um card abre as opções
  só em arco na metade de cima, nenhuma bolinha atrás do
  dedo. O nome da opção apontada mora numa pílula separada
  acima do arco, do lado oposto da mão — pressão na metade
  esquerda é polegar esquerdo e o nome vai para a direita,
  e o contrário do outro lado. Descer rumo à mão desmarca e
  soltar cancela.
- **Título localizado já no carrossel:** Relacionados,
  Recomendados e Similares do Detalhe mostram o nome no
  idioma configurado antes de abrir, igual à página da
  mídia. A localização vale em carrossel e grade, seguindo
  a configuração, não só dentro do Detalhe. Sem ponte entre
  as fontes, o nome original fica, para não parear a obra
  errada; em economia de rede o carrossel não gasta chamada
  nova e mantém o nome já conhecido.

## Limites honestos desta versão

- O player continua em prova na TCL: foco do HUD andando,
  voltar em camadas, economia selecionável e 1080p com
  fonte comum segura ainda pedem a prova em aparelho. Não
  repetir fonte ou build que reiniciou a TV.
- A padronização pelo mural migrou Aparência e as telas
  tocadas nesta leva; o restante migra conforme for tocado,
  sem reescrever o app inteiro de uma vez.
- Cast, captura automática de token do AniList e
  pareamento entre aparelhos reais continuam precisando de
  prova em aparelho.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.2.12-instavel-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.2.12-instavel-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.2.12-instavel-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.2.12-instavel-windows-x64.zip`

Quem já tem a 0.2.11 instalada pode atualizar por cima, sem
desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.2.11-instavel...v0.2.12-instavel
