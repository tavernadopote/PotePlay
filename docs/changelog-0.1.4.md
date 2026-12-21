# PotePlay 0.1.4

Leva de correções e polimento autorizada em 21/12/2026, juntando a otimização pra TV fraca com as adições que faltavam da fila. Correções seguem na linha 0.1.x; recursos grandes como LAN ficam pra 0.2.

## Detalhe e episódios

- **Botão Continuar** também em série já começada, mostrando o episódio alvo (Continuar T1:E4).
- **Check de episódio não marcado** com contraste forte em qualquer tema.
- **Cards de episódio** sempre com fundo sutil e borda leve; elenco, similares e capas no mesmo padrão de cartão, nada solto na página.
- **Celular:** opção de tocar no episódio abrir menu central (assistir/fontes/marcar) em vez de ir direto, em Configurações → Player e fontes.

## Visual e exibição

- **Borda leve nos pôsteres** e **sombras nos cartões/botões** com interruptor em Aparência — separa os itens do fundo em qualquer tema, inclusive tema do papel de parede.
- **Três modos de exibição** nas páginas de conteúdo: Grade confortável, **Grade compacta** (título dentro da capa, cabe mais fileiras) e **Lista detalhada** (linhas com capa maior e informações).
- **Temas em retângulos** em rolagem lateral, com círculo dividido nas cores do tema e nome embaixo. O tema **Sistema** mostra a cor real detectada.
- **Configurações agrupadas** num cartão leve por pasta, sem controles flutuando no fundo.
- **Botão Adicionar catálogo** ao lado da busca de carrosséis ativos, na mesma linha.

## Player

- **Ir pra tempo específico:** digitar mm:ss ou hh:mm:ss, ou ajustar pelos steppers no controle (seta navega, OK confirma, voltar cancela).
- **Capítulos:** lista de capítulos com anterior/próximo, só quando o arquivo tem capítulos de verdade.
- **Normalização de volume:** equilibra diálogo baixo e explosão alta; desligada por padrão, modo econômico usa o filtro leve. Interruptor nas Configurações e no painel de áudio.

## Descobrir e Home

- **Traço separador** entre os tipos sem busca (Todos/Filmes/Séries/Anime) e os só-busca (Pessoas, Estúdios, Coleções, Palavras-chave), com espaçamento igual dos dois lados.
- **Buscar Streaming** no Descobrir: serviços pelo nome, abrindo a página do serviço. **Listas** avisa a limitação da API do Simkl (conteúdo só pra contas PRO/VIP, sem busca global).
- **Cartaz de atualização na Home** quando há versão nova; tocar atualiza.
- **Novidades por versão** em Configurações → Sobre: changelogs da mais nova pra mais antiga, com marcador "versão atual".

## Performance na TV fraca

- Sombras e animações pesadas fora do layout TV; cache de imagens em RAM menor; altura exata dos cards sem overflow em 7 colunas.

## Qual arquivo baixar?

- **Celular Android:** `PotePlay-0.1.4-android-arm64-v8a.apk`
- **TV Android (ex.: TCL):** `PotePlay-0.1.4-android-armeabi-v7a.apk`
- **Linux:** `PotePlay-0.1.4-linux-x86_64.AppImage`
- **Windows:** `PotePlay-0.1.4-windows-x64.zip`

Quem já tem a 0.1.3 instalada pode atualizar por cima, sem desinstalar e sem perder a configuração.

**Full Changelog**: https://github.com/tavernadopote/PotePlay/compare/v0.1.3...v0.1.4
