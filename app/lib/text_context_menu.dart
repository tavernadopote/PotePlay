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
