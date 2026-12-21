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
