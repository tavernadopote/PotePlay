import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'ram_brain.dart';
import 'settings.dart';
import 'settings/design_system.dart';

/// Vidro fosco de verdade (Leandro, 23/12/2026, conceitos
/// Início/Explorar): BackdropFilter com blur real sobre o
/// conteúdo, superfície translúcida e borda fina vindas dos
/// tokens do tema ativo. Celular/PC com folga; aparelho
/// fraco, modo desempenho, RAM apertada ou TV caem pra
/// opacidade alta sem blur — mesmo desenho, custo zero de
/// shader (a TCL de 917 MB não paga vidro).
bool frostedGlassEnabled({
  required bool tvLayout,
  required bool performanceMode,
  required bool weakDevice,
  required bool memoryTight,
}) => !tvLayout && !performanceMode && !weakDevice && !memoryTight;

bool get appFrostedGlassEnabled => frostedGlassEnabled(
  tvLayout: appSettings.isTvLayout,
  performanceMode: appSettings.performanceMode,
  // Celular fraco também não paga shader: lowRam/2 GB ou
  // plano de RAM sem blur (pressão crítica) caem no fallback.
  weakDevice: AppSettings.weakDevice || ramBrain.plan?.blur == false,
  memoryTight: AppSettings.memoryTight,
);

/// Orçamento de blur executado, não só prometido (onda 2):
/// no máximo [PoteBlur.maxPerScreen] BackdropFilter vivos
/// ao mesmo tempo. Nav + painel de filtros + histórico +
/// janela flutuante podiam somar 3–4 shaders na mesma tela.
/// Quem excede cai pro fallback opaco (mesmo desenho) e
/// volta sozinho quando um slot libera. Prioridade maior
/// ganha o slot: navegação/flutuante (10) > painel (0).
class _BlurBudget {
  final Map<Object, (int priority, int order)> _active = {};
  int _seq = 0;
  final ValueNotifier<int> version = ValueNotifier(0);

  void register(Object id, int priority) {
    _active[id] = (priority, _seq++);
    _notify();
  }

  void update(Object id, int priority) {
    final old = _active[id];
    if (old != null && old.$1 == priority) return; // sem roubar recência
    // Recência desempata: superfície nova (flutuante/Detalhe)
    // ganha da navegação antiga escondida embaixo da rota.
    _active[id] = (priority, _seq++);
    _notify();
  }

  void unregister(Object id) {
    if (_active.remove(id) != null) _notify();
  }

  bool granted(Object id) {
    final entries = _active.entries.toList()
      ..sort((a, b) {
        final byPriority = b.value.$1.compareTo(a.value.$1);
        return byPriority != 0 ? byPriority : b.value.$2.compareTo(a.value.$2);
      });
    return entries.take(PoteBlur.maxPerScreen).any((e) => e.key == id);
  }

  void _notify() {
    // Registro acontece em initState/dispose, no meio do
    // frame: avisar depois pra ninguém reconstruir na build.
    WidgetsBinding.instance.addPostFrameCallback((_) => version.value++);
  }
}

final _blurBudget = _BlurBudget();

/// Quantos blurs reais estão vivos agora (teste/diagnóstico).
int get activeBlurCount => _blurBudget._active.length;

/// Superfície de vidro reutilizável: busca, chips sobre
/// imagem, sheets/janelas flutuantes, navegação e hero.
/// Um BackdropFilter por superfície (nunca um por chip de
/// grade — dezenas de shaders simultâneos derrubam o FPS;
/// chip comum usa a cor translúcida do tema e, dentro de
/// uma superfície de vidro, herda o blur dela).
class FrostedSurface extends StatefulWidget {
  const FrostedSurface({
    super.key,
    required this.child,
    this.radius,
    this.strong = false,
    this.shadow = false,
    this.borderless = false,
    this.subtle = false,
    this.enabled,
    this.blurPriority = 0,
  });

  final Widget child;

  /// Sem raio: painel da geometria ativa (antes 16 fixo
  /// furava Quadrado/Suave/Bem redondo).
  final BorderRadius? radius;

  /// Sheets/nav: vidro mais fechado pra leitura (WCAG).
  final bool strong;
  final bool shadow;

  /// Sem borda em volta: barra esticada de ponta a ponta
  /// (cabeçalho TV) — borda lateral na beirada da tela
  /// cortava de um lado e clareava a barra inteira
  /// (Leandro, 24/12/2026). Quem separa é o divisor de baixo.
  final bool borderless;

  /// Cor mais fraca que o vidro forte: barra de navegação
  /// não pode tomar o destaque da tela. Vidro usa o tom
  /// comum; fallback (TV) usa a cor da página, quase
  /// fundindo com o fundo em vez do cinza claro elevado.
  final bool subtle;

  /// Só pra teste/forçar; null = decisão do aparelho.
  final bool? enabled;

  /// Disputa do orçamento de blur: nav/flutuante 10,
  /// painel/histórico 0.
  final int blurPriority;

  @override
  State<FrostedSurface> createState() => _FrostedSurfaceState();
}

class _FrostedSurfaceState extends State<FrostedSurface> {
  bool _registered = false;

  void _syncRegistration() {
    // Só disputa slot quem está visível e com vidro ligado:
    // aba escondida (TickerMode desligado), rota embaixo de
    // outra e fallback opaco não seguram blur de ninguém.
    final route = ModalRoute.of(context);
    final visible =
        TickerMode.valuesOf(context).enabled && (route?.isCurrent ?? true);
    final eligible = visible && (widget.enabled ?? appFrostedGlassEnabled);
    if (eligible && !_registered) {
      _registered = true;
      _blurBudget.register(this, widget.blurPriority);
    } else if (eligible && _registered) {
      _blurBudget.update(this, widget.blurPriority);
    } else if (!eligible && _registered) {
      _registered = false;
      _blurBudget.unregister(this);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncRegistration();
  }

  @override
  void didUpdateWidget(FrostedSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRegistration();
  }

  @override
  void dispose() {
    _blurBudget.unregister(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = widget.radius ?? PoteRadius.panel(context.geometry.radii);
    return ValueListenableBuilder<int>(
      valueListenable: _blurBudget.version,
      builder: (context, _, _) {
        final glass =
            (widget.enabled ?? appFrostedGlassEnabled) &&
            _blurBudget.granted(this);
        final decoration = BoxDecoration(
          color: glass
              ? (widget.strong && !widget.subtle
                    ? tokens.glassStrong
                    : tokens.glass)
              : widget.subtle
              ? tokens.page.withValues(alpha: PoteAlpha.opaque)
              : tokens.glassFallback,
          borderRadius: radius,
          border: widget.borderless
              ? null
              : Border.all(color: tokens.glassBorder),
          boxShadow: widget.shadow
              ? [
                  BoxShadow(
                    color: tokens.shadow.withValues(alpha: PoteAlpha.pressed),
                    blurRadius: PoteSpace.lg,
                    offset: const Offset(0, PoteSpace.xs),
                  ),
                ]
              : null,
        );
        final surface = DecoratedBox(
          decoration: decoration,
          child: widget.child,
        );
        return RepaintBoundary(
          child: ClipRRect(
            borderRadius: radius,
            child: glass
                ? BackdropFilter(
                    key: const ValueKey('frosted-glass'),
                    filter: ImageFilter.blur(
                      sigmaX: tokens.glassBlur,
                      sigmaY: tokens.glassBlur,
                    ),
                    child: surface,
                  )
                : KeyedSubtree(
                    key: const ValueKey('frosted-glass-fallback'),
                    child: surface,
                  ),
          ),
        );
      },
    );
  }
}
