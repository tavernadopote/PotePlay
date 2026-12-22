import 'package:material_ui/material_ui.dart';

import 'settings.dart';

/// Janelas flutuantes no lugar de bottom sheet (Leandro,
/// 18/12/2026): a aba que subia de baixo encostando na janela
/// abria longe de onde a pessoa clicou. Agora:
/// - Fontes e afins: janela flutuante CENTRALIZADA, quatro
///   cantos arredondados, sem encostar em nenhum lado.
/// - Menu de opções: flutuante ANCORADO perto de onde foi
///   clicado/tocado, ou do item focado no controle.
/// Esc/voltar e clique fora fecham; foco do D-pad entra na
/// janela e volta pra quem abriu.

/// Retângulo global de um widget (âncora do menu de opções
/// quando quem abre é o item focado no controle ou o toque).
Rect? anchorRectOf(BuildContext context) {
  // O contexto pode ser de item de lista (render object é
  // sliver, não caixa): desce até a primeira caixa com
  // tamanho — é o card/item focado ou clicado.
  RenderBox? findBox(Element element, int depth) {
    final ro = element.renderObject;
    if (ro is RenderBox && ro.hasSize) return ro;
    if (depth <= 0) return null;
    RenderBox? found;
    element.visitChildren((child) {
      found ??= findBox(child, depth - 1);
    });
    return found;
  }

  final box = findBox(context as Element, 12);
  if (box == null || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Janela flutuante centralizada. [maxWidth] limita em tela
/// larga; em tela estreita respeita margem de 16 dos dois
/// lados (nunca encosta na janela). Altura máxima de 86% da
/// tela, conteúdo rola por dentro.
Future<T?> showCenteredFloating<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 560,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Fechar',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (context, _, _) {
      final size = MediaQuery.sizeOf(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            elevation: 8,
            borderRadius: BorderRadius.circular(
              appSettings.geometry.radii.panel,
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: size.height * 0.86,
              ),
              child: builder(context),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Uma opção do menu ancorado.
class AnchoredOption<T> {
  const AnchoredOption({
    required this.value,
    required this.label,
    this.icon,
    this.enabled = true,
  });

  final T value;
  final String label;
  final IconData? icon;
  final bool enabled;
}

/// Menu de opções flutuante ancorado em [anchor] (retângulo
/// do item clicado/focado) ou em [anchorPoint] (posição do
/// mouse/toque). Abre colado na âncora, virando pra dentro da
/// tela nas bordas. Devolve o valor escolhido ou null se
/// fechou sem escolher.
///
/// Não usa o PopupMenuItem padrão: na TV o realce de foco dele
/// era praticamente invisível e segurar OK num episódio abria
/// um menu sem saber onde a navegação estava (Leandro,
/// 21/12/2026). Aqui cada opção é focável de verdade, nasce
/// com foco na primeira habilitada, anel grosso + fundo forte
/// no foco, setas andam, OK/Enter escolhe e voltar/Esc fecha
/// sem escolher.
Future<T?> showAnchoredOptions<T>(
  BuildContext context, {
  Rect? anchor,
  Offset? anchorPoint,
  required List<AnchoredOption<T>> options,
}) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final rect = anchorPoint != null
      ? anchorPoint & const Size(1, 1)
      : anchor ??
            (Offset(overlay.size.width / 2, overlay.size.height / 2) &
                const Size(1, 1));
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, _, _) {
      final size = MediaQuery.sizeOf(context);
      const menuWidth = 340.0;
      final width = menuWidth.clamp(0, size.width - 24).toDouble();
      final left = rect.left.clamp(12, size.width - width - 12).toDouble();
      // Abaixo da âncora; sem espaço, acima; sempre dentro da tela.
      final estimatedHeight = options.length * 52.0 + 16;
      var top = rect.bottom + 6;
      if (top + estimatedHeight > size.height - 12) {
        top = rect.top - estimatedHeight - 6;
      }
      top = top.clamp(12, size.height - estimatedHeight - 12).toDouble();
      final firstEnabled = options.indexWhere((o) => o.enabled);
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: width,
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              elevation: 8,
              borderRadius: BorderRadius.circular(
                appSettings.geometry.radii.card,
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: size.height - 24),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < options.length; i++)
                        _AnchoredOptionTile<T>(
                          option: options[i],
                          autofocus: i == firstEnabled,
                          onChosen: (value) => Navigator.of(context).pop(value),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}

class _AnchoredOptionTile<T> extends StatefulWidget {
  const _AnchoredOptionTile({
    required this.option,
    required this.autofocus,
    required this.onChosen,
  });

  final AnchoredOption<T> option;
  final bool autofocus;
  final ValueChanged<T> onChosen;

  @override
  State<_AnchoredOptionTile<T>> createState() => _AnchoredOptionTileState<T>();
}

class _AnchoredOptionTileState<T> extends State<_AnchoredOptionTile<T>> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = widget.option.enabled;
    final radius = BorderRadius.circular(appSettings.geoRadius(10));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: _focused && enabled
            ? scheme.primary.withValues(alpha: 0.28)
            : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          autofocus: widget.autofocus,
          canRequestFocus: enabled,
          borderRadius: radius,
          focusColor: Colors.transparent,
          onFocusChange: (focused) {
            if (mounted && focused != _focused) {
              setState(() => _focused = focused);
            }
          },
          onTap: enabled ? () => widget.onChosen(widget.option.value) : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: _focused && enabled
                    ? scheme.primary
                    : Colors.transparent,
                width: 3,
              ),
            ),
            child: Row(
              children: [
                if (widget.option.icon != null) ...[
                  Icon(
                    widget.option.icon,
                    size: 20,
                    color: enabled ? null : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                ],
                Flexible(
                  child: Text(
                    widget.option.label,
                    style: enabled
                        ? null
                        : TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
