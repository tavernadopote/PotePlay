# PotePlay 0.1.5

Correção de navegação por controle nas Configurações da TV, a partir do teste do Leandro na TCL em 21/12/2026.

## Foco visível nos controles

- **Switches (Preto AMOLED e todos os outros):** a linha focada pelo controle agora ganha fundo forte na cor de destaque e o switch ganha contorno grosso — antes não dava pra saber onde a navegação estava.
- **Pílula Escuro / Claro / Sistema:** anel de foco forte ao redor, OK entra na escolha, setas pros lados mudam a opção focada (com fundo forte na opção), OK confirma e voltar cancela restaurando o tema anterior. Antes ficava preso no Escuro.
- A mesma gramática vale pros outros seletores em pílula das Configurações: seta navega, OK age, voltar recua um nível.
- **Barra horizontal da TV:** o destaque dos ícones sem nome agora é um círculo perfeito de 48×48 (antes era um oval esticado de 44×48), com espaçamento um pouco maior entre os destinos.
- **Lateral das Configurações na TV:** busca e filtro "Só modificadas" agora ficam na linha do título "Configurações" (filtro só com ícone, nome no foco/tooltip e estado pelo preenchimento), sem linha de título desperdiçada nem busca fixa comendo a lateral — a lista de pastas ganha o espaço.

- **Anel de foco colado nas bordas:** o destaque do controle agora encaixa exatamente em qualquer botão/chip/capa, independente de tamanho e arredondamento — gêneros do Detalhe não descolam mais em cima/embaixo e as capas de recomendados/similares não vazam nos cantos (cartão com fundo e borda no mesmo raio do anel).
- **Detalhe linha por linha:** descer de Similares cai na linha dos títulos alternativos antes de onde assistir/TV emissora; subir e descer passam por relacionados, recomendados e similares uma linha de cada vez, e pros lados anda coluna por coluna na mesma linha.
- **Adicionar extensão pelo celular (QR):** em Extensões, o botão abre um QR na TV; o celular na mesma rede abre uma página local temporária, cola o link/configuração da extensão e envia — a TV mostra nome e origem e só instala com confirmação no controle. O endereço local tem token, funciona uma única vez, expira em 5 minutos e fecha ao cancelar.

## Qual arquivo baixar?

- Celular Android: APK arm64-v8a.
- TV Android (TCL e afins): APK armeabi-v7a.
- PC Linux: AppImage. PC Windows: zip.

Atualizar por cima da versão anterior mantém login, biblioteca e configurações.

## Teste na TCL (21/12, segunda rodada)

- **Calendário:** apertar para cima num dia cai na escolha Semana/Mês (chips focáveis próprios), não pula direto pra barra de navegação.
- **Minha Lista:** título, contagem, busca e filtros numa linha só também em largura média de TV; grade sem pré-renderizar linhas fora da tela na TV (biblioteca grande abre mais leve).
- **Foco em qualquer controle:** anel global colado no controle focado cobre switch, seletor, dropdown, ListTile e ícone de perfil — nenhum tipo de configuração fica sem borda de navegação.
- **Filtros do Descobrir:** chips compactos com anel colado no botão (não mais largo que ele); gênero/ano/país/nota compactos pra caberem os quatro numa linha.
- **Tipos de busca de volta:** Pessoas, Estúdios, Coleções, Palavras-chave, Streaming e Listas aparecem sempre depois do traço separador, mesmo sem TMDB ativo (sem chave, mostram o convite em vez de sumir).
- **Criação de perfil na TV leve:** grade de emojis nasce recolhida atrás de "Escolher ícone", capas decodificadas são liberadas antes do diálogo e o teclado não abre sozinho — proteção contra o reinício por memória na TCL. Voltar com o teclado aberto fecha só o teclado, nunca a tela.
- **"Quem vai assistir?" na TV:** pros lados a navegação anda só entre usuários (antes passava pelo lápis de editar de cada um); o editar virou botão embaixo do nome, alcançável apertando pra baixo a partir do card.
- **Editar perfis separado:** na tela "Quem vai assistir?" saiu o lápis/botão de editar de cada perfil; um único botão "Editar perfis" liga o modo editar e aí tocar num perfil edita aquele perfil ("Pronto" desliga). Pros lados a navegação anda só entre usuários, inclusive no início/login.
- **Perfil infantil em todas as telas:** o teto de idade agora vale na Home (inclusive Continuar/Minha Lista), Descobrir, busca, biblioteca, calendário e relacionados — antes só nas recomendações, por isso o login Simkl mostrava todas as faixas. Sem classificação conhecida o título some no perfil infantil; a classificação já vista no aparelho (detalhe/em alta) é reaproveitada do cache local pra biblioteca e busca, que não trazem esse dado do Simkl.
- **Banner da Home na TV:** a borda de seleção agora cola exatamente no banner (antes desalinhava por margem/raio diferentes), os botões Assistir/Detalhes somem de dentro do banner na navegação por controle e OK abre a página do conteúdo.
- **Configurações em grade de cartões:** a grade virou o padrão em toda interface, inclusive a tela principal na TV (sem lista lateral); OK abre a pasta em tela espaçosa, voltar retorna pra grade, e título + busca + filtro continuam na mesma linha com navegação por controle.
