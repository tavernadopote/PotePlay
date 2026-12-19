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
            borderRadius: BorderRadius.circular(appSettings.geoRadius(16)),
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
/// tela nas bordas (o showMenu já cuida disso). Devolve o
/// valor escolhido ou null se fechou sem escolher.
Future<T?> showAnchoredOptions<T>(
  BuildContext context, {
  Rect? anchor,
  Offset? anchorPoint,
  required List<AnchoredOption<T>> options,
}) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  // Ponto do mouse/toque manda sobre o retângulo do item:
  // clique direito abre onde o mouse está, igual ao esquerdo
  // (Leandro, 19/12/2026). Sem âncora nenhuma, centro da
  // tela — nunca o canto superior esquerdo.
  final rect = anchorPoint != null
      ? anchorPoint & const Size(1, 1)
      : anchor ??
            (Offset(overlay.size.width / 2, overlay.size.height / 2) &
                const Size(1, 1));
  final position = RelativeRect.fromRect(rect, Offset.zero & overlay.size);
  return showMenu<T>(
    context: context,
    position: position,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
    ),
    items: [
      for (final option in options)
        PopupMenuItem<T>(
          value: option.value,
          enabled: option.enabled,
          child: Row(
            children: [
              if (option.icon != null) ...[
                Icon(option.icon, size: 20),
                const SizedBox(width: 12),
              ],
              Flexible(child: Text(option.label)),
            ],
          ),
        ),
    ],
  );
}
