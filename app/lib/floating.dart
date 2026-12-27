import 'package:material_ui/material_ui.dart';

import 'glass.dart';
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
    barrierColor: context.tokens.scrim.withValues(alpha: 0.54),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (context, _, _) {
      final size = MediaQuery.sizeOf(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Material(
            color: Colors.transparent,
            elevation: 0,
            child: FrostedSurface(
              blurPriority: 10,
              strong: true,
              shadow: true,
              radius: BorderRadius.circular(appSettings.geometry.radii.panel),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: maxWidth,
                  maxHeight: size.height * 0.86,
                ),
                child: _FloatingInitialFocus(child: builder(context)),
              ),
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
/// com foco na primeira habilitada, sobreposição clareada do
/// tamanho exato da opção no foco, setas andam, OK/Enter
/// escolhe e voltar/Esc fecha sem escolher. Sem âncora, abre
/// no centro da tela — nunca no canto.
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
    barrierColor: context.tokens.scrim.withValues(alpha: 0.54),
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, _, _) {
      final size = MediaQuery.sizeOf(context);
      const menuWidth = 340.0;
      final width = menuWidth.clamp(0, size.width - 24).toDouble();
      final left = rect.left.clamp(12, size.width - width - 12).toDouble();
      // Abaixo da âncora; sem espaço, acima; sempre dentro da tela.
      final estimatedHeight =
          options.length * (appSettings.isTvLayout ? 52.0 : 46.0) + 16;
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
              color: Colors.transparent,
              elevation: 0,
              child: FrostedSurface(
                blurPriority: 10,
                strong: true,
                shadow: true,
                radius: BorderRadius.circular(appSettings.geometry.radii.card),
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
                            onChosen: (value) =>
                                Navigator.of(context).pop(value),
                          ),
                      ],
                    ),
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

  void _onModality() {
    if (mounted && _focused) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    focusRingKeyboardNotifier.addListener(_onModality);
  }

  @override
  void dispose() {
    focusRingKeyboardNotifier.removeListener(_onModality);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = widget.option.enabled;
    final radius = BorderRadius.circular(appSettings.geoRadius(10));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: _focused && enabled && appSettings.showFocusRing
            ? scheme.primary.withValues(alpha: PoteAlpha.focusTv)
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
            constraints: BoxConstraints(
              minHeight: appSettings.isTvLayout ? 48 : 42,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: appSettings.isTvLayout ? 10 : 8,
            ),
            decoration: BoxDecoration(
              borderRadius: radius,
              // Borda interna na forma exata (sem anel externo):
              // só o preenchimento sumia pulando no menu.
              border: Border.all(
                color: _focused && enabled && appSettings.showFocusRing
                    ? scheme.primary
                    : Colors.transparent,
                width: 2,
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

/// Foco inicial das janelas flutuantes na TV: abrir qualquer
/// janela nasce com o foco visível num controle óbvio, sem
/// precisar apertar seta pra "achar" onde a navegação está
/// (Leandro, 22/12/2026 — na escolha de fontes o foco sumia
/// e as setas não mostravam nada mudar). Quem já pousa o
/// próprio foco (autofocus do conteúdo, primeira fonte)
/// vence: esta rede só age se, dois frames depois de abrir,
/// nenhum foco estiver dentro da janela.
class _FloatingInitialFocus extends StatefulWidget {
  const _FloatingInitialFocus({required this.child});
  final Widget child;
  @override
  State<_FloatingInitialFocus> createState() => _FloatingInitialFocusState();
}

class _FloatingInitialFocusState extends State<_FloatingInitialFocus> {
  @override
  void initState() {
    super.initState();
    // Dois frames de espera (quem pousa o próprio foco
    // vence) e novas tentativas por alguns frames: a rota
    // modal pode retomar o foco pro escopo depois da
    // transição, deixando a janela sem foco visível.
    var attempts = 0;
    void tryPlace() {
      if (!mounted || _place()) return;
      if (++attempts < 12) {
        WidgetsBinding.instance.addPostFrameCallback((_) => tryPlace());
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => tryPlace());
    });
  }

  /// True quando o foco já está dentro (ou nada a fazer).
  bool _place() {
    if (!mounted || !appSettings.isTvLayout) return true;
    final primary = FocusManager.instance.primaryFocus;
    var inside = false;
    primary?.context?.visitAncestorElements((e) {
      if (e.widget is _FloatingInitialFocus) {
        inside = true;
        return false;
      }
      return true;
    });
    if (inside) return true;
    final screen = MediaQuery.sizeOf(context);
    final candidates = <(FocusNode, Rect)>[];
    // Nós focáveis da janela: botões criam o nó por dentro
    // (Focus sem focusNode explícito), então a lista vem dos
    // descendentes do escopo, filtrados pra dentro da janela.
    for (final node in FocusScope.of(context).descendants) {
      if (!node.canRequestFocus) continue;
      final ctx = node.context;
      if (ctx == null) continue;
      var inside = false;
      ctx.visitAncestorElements((e) {
        if (e.widget is _FloatingInitialFocus) {
          inside = true;
          return false;
        }
        return true;
      });
      if (!inside) continue;
      final box = ctx.findRenderObject();
      if (box is RenderBox &&
          box.hasSize &&
          box.size.width > 8 &&
          box.size.height > 8) {
        candidates.add((node, box.localToGlobal(Offset.zero) & box.size));
      }
    }
    if (candidates.isEmpty) return false;
    // Ordem de leitura (linha, depois coluna), preferindo
    // quem já está na tela; fora dela, o primeiro mesmo
    // assim, rolando até ele.
    candidates.sort((a, b) {
      final rowA = (a.$2.top / 24).floor();
      final rowB = (b.$2.top / 24).floor();
      if (rowA != rowB) return rowA.compareTo(rowB);
      return a.$2.left.compareTo(b.$2.left);
    });
    final onScreen = candidates.where(
      (c) => c.$2.overlaps(Offset.zero & screen),
    );
    final chosen = (onScreen.isNotEmpty ? onScreen.first : candidates.first).$1;
    chosen.requestFocus();
    final ctx = chosen.context;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, alignment: 0.5);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
