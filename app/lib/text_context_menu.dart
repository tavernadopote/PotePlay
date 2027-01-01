import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

/// Menu de contexto único dos campos de texto do app.
///
/// O menu padrão do Flutter só oferece Colar depois que o
/// estado da área de transferência foi consultado; no clique
/// direito do mouse num campo ainda sem foco (relato Leandro
/// 25/12/2026, token da AniList no PC) ele nascia sem Colar,
/// embora o Ctrl+V funcionasse. Aqui Colar é sempre oferecido
/// em campo editável — colar de área vazia simplesmente não
/// muda nada.
///
/// Campo oculto (token/senha/PIN): só Colar, nunca
/// copiar/recortar o segredo. Campo comum: itens padrão do
/// Flutter com Colar garantido na posição usual.
/// Texto de leitura selecionável (título/sinopse do
/// Detalhe): arrastar seleciona, clique direito/segurar
/// abre o menu com **Copiar** (e Selecionar tudo) — nada
/// de editar, colar ou compartilhar escondido aqui.
/// [selectable] desligado (TV, onde não há ponteiro e o
/// D-pad não pode cair num texto) devolve [Text] comum,
/// mesmo desenho.
Widget poteSelectableText(
  String text, {
  TextStyle? style,
  TextAlign? textAlign,
  int? maxLines,
  bool selectable = true,
}) {
  if (!selectable) {
    return Text(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
  // SelectionArea + Text, nunca SelectableText (Leandro,
  // 31/12/2026): o SelectableText tinha rolagem própria e
  // roubava o arrasto da página no título/sinopse, mesmo com
  // o texto todo visível. Aqui segurar seleciona e o menu
  // oferece Copiar; arrastar rola a página normalmente.
  return SelectionArea(
    // Clique direito/segurar sem seleção ainda oferece
    // Copiar (copia o texto inteiro), como o menu antigo;
    // com seleção, Copiar copia o trecho selecionado.
    contextMenuBuilder: (context, state) {
      final items = [
        for (final item in state.contextMenuButtonItems)
          if (item.type == ContextMenuButtonType.copy ||
              item.type == ContextMenuButtonType.selectAll)
            item,
      ];
      if (!items.any((i) => i.type == ContextMenuButtonType.copy)) {
        items.insert(
          0,
          ContextMenuButtonItem(
            type: ContextMenuButtonType.copy,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              state.hideToolbar();
            },
          ),
        );
      }
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: state.contextMenuAnchors,
        buttonItems: items,
      );
    },
    child: Text(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    ),
  );
}

EditableTextContextMenuBuilder poteTextContextMenu({bool obscureText = false}) {
  return (context, state) {
    final readOnly = state.widget.readOnly;
    ContextMenuButtonItem pasteItem() => ContextMenuButtonItem(
      type: ContextMenuButtonType.paste,
      onPressed: () {
        state.pasteText(SelectionChangedCause.toolbar);
        state.hideToolbar();
      },
    );
    if (obscureText) {
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: state.contextMenuAnchors,
        buttonItems: readOnly ? const [] : [pasteItem()],
      );
    }
    final items = state.contextMenuButtonItems
        .where((item) => item.type != ContextMenuButtonType.paste)
        .toList();
    if (!readOnly) {
      final insertAt = items.indexWhere(
        (item) =>
            item.type == ContextMenuButtonType.selectAll ||
            item.type == ContextMenuButtonType.lookUp ||
            item.type == ContextMenuButtonType.searchWeb ||
            item.type == ContextMenuButtonType.share ||
            item.type == ContextMenuButtonType.liveTextInput,
      );
      items.insert(insertAt < 0 ? items.length : insertAt, pasteItem());
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: items,
    );
  };
}
