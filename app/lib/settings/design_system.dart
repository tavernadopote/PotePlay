import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyRepeatEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../age_rating.dart';
import '../text_context_menu.dart';

/// Design system do PotePlay — onda 1 da remaquiagem
/// (23/12/2026, auditorias de layout/vidro/RAM).
///
/// Fonte única dos tokens que antes nasciam soltos em cada
/// tela: espaçamento (margens 12/16/24 misturadas), raio
/// (`geoRadius(n)` inventado × `geometry.radii` semântico),
/// tipo (fontSize literal abaixo de 12) e alfa (cada tela um
/// valor). Regra da onda: código novo lê daqui; código velho
/// migra quando a tela é tocada, sem reescrever o app inteiro
/// de uma vez (risco de quebrar foco/layout validado).
///
/// Vidro: superfície pequena (campo, chip, botão) usa vidro
/// FINGIDO — cor translúcida + borda fina, zero shader.
/// Blur de verdade (BackdropFilter) é orçamento de no máximo
/// [PoteBlur.maxPerScreen] por tela, reservado pra superfície
/// grande (navegação, painel de filtros, histórico, janela
/// flutuante). Campo de texto repetido 27× com blur era o
/// custo multiplicado que a auditoria apontou.

/// Geometria da interface: o quanto o app é quadrado ou
/// arredondado (Leandro, 15/12/2026). Mora na fundação
/// (onda 2): componente nenhum inventa raio default fora
/// do preset — pill/painel/vidro/nav leem daqui via tema.
enum GeometryPreset { quadrado, suave, arredondado, redondo }

extension GeometryPresetX on GeometryPreset {
  String get label => switch (this) {
    GeometryPreset.quadrado => 'Quadrado',
    GeometryPreset.suave => 'Suave',
    GeometryPreset.arredondado => 'Arredondado',
    GeometryPreset.redondo => 'Bem redondo',
  };

  /// Raios por componente: botão, chip, card, campo, painel.
  ({double button, double chip, double card, double field, double panel})
  get radii => switch (this) {
    GeometryPreset.quadrado => (
      button: 0,
      chip: 0,
      card: 0,
      field: 0,
      panel: 0,
    ),
    GeometryPreset.suave => (
      button: 10,
      chip: 8,
      card: 10,
      field: 8,
      panel: 16,
    ),
    GeometryPreset.arredondado => (
      button: 999,
      chip: 999,
      card: 16,
      field: 12,
      panel: 28,
    ),
    GeometryPreset.redondo => (
      button: 999,
      chip: 999,
      card: 24,
      field: 20,
      panel: 32,
    ),
  };

  /// Escala um raio fixo do código (pôster, miniatura...).
  /// Teto de 32; pílula (999) continua pílula, menos no
  /// Quadrado, onde vira canto reto como todo o resto.
  double scale(double current) {
    if (current >= 999) return this == GeometryPreset.quadrado ? 0 : 999;
    final scaled = switch (this) {
      GeometryPreset.quadrado => 0.0,
      GeometryPreset.suave => current * 0.6,
      GeometryPreset.arredondado => current,
      GeometryPreset.redondo => current * 1.8,
    };
    return scaled.clamp(0.0, 32.0);
  }
}

/// Geometria ativa no tema: quem monta superfície sem
/// receber raio (vidro fingido/real, painel, pill) lê o
/// preset daqui em vez de default fixo que ignorava o
/// Quadrado/Suave da pessoa.
class PoteGeometry extends ThemeExtension<PoteGeometry> {
  const PoteGeometry(this.preset);
  final GeometryPreset preset;
  ({double button, double chip, double card, double field, double panel})
  get radii => preset.radii;
  @override
  PoteGeometry copyWith({GeometryPreset? preset}) =>
      PoteGeometry(preset ?? this.preset);
  @override
  PoteGeometry lerp(PoteGeometry? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

extension PoteGeometryX on BuildContext {
  /// Sem extensão no tema (teste/cena solta): padrão de
  /// fábrica Bem redondo, igual ao perfil novo.
  GeometryPreset get geometry =>
      Theme.of(this).extension<PoteGeometry>()?.preset ??
      GeometryPreset.redondo;
}

/// Espaçamento em grade de 4. Margem de página é uma só:
/// 16 no estreito, 24 no largo e na TV (overscan/respiro).
abstract final class PoteSpace {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  /// Margem lateral da página. TV sempre 24, mesmo se a
  /// janela lógica for estreita (escala da TCL).
  static double pageMargin({required double width, required bool tv}) =>
      tv || width >= 720 ? lg : md;

  static EdgeInsets pagePadding({required double width, required bool tv}) {
    final m = pageMargin(width: width, tv: tv);
    return EdgeInsets.symmetric(horizontal: m);
  }

  /// Respiro interno padrão de painel/card.
  static const EdgeInsets panel = EdgeInsets.all(md);
  static const EdgeInsets panelLarge = EdgeInsets.all(lg);

  /// Proporção única de botão/chip (Leandro, 27/12/2026):
  /// a dock é a régua — 36 de altura, ícone 18, texto 14 e
  /// respiro horizontal de 12. Calendário/Detalhe herdavam
  /// 48 + padding maior e ficavam desproporcionais na TV.
  static const EdgeInsets button = EdgeInsets.symmetric(
    horizontal: sm,
    vertical: 6,
  );
  static const EdgeInsets chip = EdgeInsets.symmetric(
    horizontal: sm,
    vertical: 10,
  );
  static const EdgeInsets tvButton = button;
  static const EdgeInsets tvChip = chip;

  /// Altura visual/foco na TV: a mesma da dock.
  static const double controlHeight = 36;

  /// Altura visual e de alvo fora da TV (40 ainda é alvo
  /// confortável de dedo/mouse, sem proporção de TV).
  static const double visualControlHeight = 40;
  static const double visualChipHeight = 36;

  /// Largura máxima única de diálogo/painel centralizado.
  /// Antes cast usava 520, loading 480 e retomar 440.
  static const double dialogMaxWidth = 520;
}

/// Dock de navegação minimalista (Leandro, 25/12/2026):
/// flutuante ou fixada, ela consumia faixa demais do topo.
/// Base menor em qualquer estilo/posição — quem quer maior
/// sobe a escala da interface, que agora é densidade real.
/// Ilha horizontal 44 de altura (era 52 + respiros = 64 de
/// inset), lateral 48 de largura (era 60 + margem = 76),
/// celular fixada 56 (era 64). Foco do controle continua
/// pintado na forma exata; alvo de 36/40 basta pra D-pad e
/// mouse, e o dedo do celular fica nos 40 da ilha/56 fixada.
abstract final class PoteDock {
  static const double button = 36;
  static const double sideButton = 40;
  static const double icon = 18;
  static const double padding = 4;
  static const double gap = 4;
  static const double islandHeight = button + padding * 2;
  static const double fixedHeight = islandHeight;
  static const double sideWidth = sideButton + padding * 2;
  static const double phoneFixedHeight = 56;

  /// Ilha do celular não herda o dock minimalista de
  /// PC/TV: dedo precisa de alvo e ícone maiores (Leandro,
  /// 25/12/2026, ilha pequena demais no Moto G84). Base
  /// 48/22 com respiro 6; a escala da interface multiplica
  /// estes elementos sem encolher a janela lógica.
  static const double phoneButton = 48;
  static const double phoneIcon = 22;
  static const double phonePadding = 6;
  static const double phoneGap = 4;
  static const double phoneIslandHeight = phoneButton + phonePadding * 2;

  /// Respiro que a ilha publica no MediaQuery pra elemento
  /// fixo nascer fora dela (sem espaço dedicado atrás).
  static const double horizontalInset = 52;
  static const double sideInset = 56;

  /// Margem lateral onde as ilhas de canto nascem (perfil à
  /// esquerda, Configurações à direita). É a linha de
  /// alinhamento da página: busca, título de grupo e grade
  /// das Configurações começam e terminam nela, em vez de
  /// cada um com sua margem (Leandro, 28/12/2026).
  static double edgeMargin(double width) =>
      width >= 1200 ? 24 : (width < 640 ? 8 : PoteSpace.md);
}

/// Raios semânticos. Quem manda continua sendo a Geometria
/// escolhida pela pessoa (`GeometryPreset.radii` em
/// settings.dart: button/chip/card/field/panel) — este token
/// só nomeia o uso e oferece o caminho único a partir do
/// registro de raios, pra tela nova não chamar
/// `geoRadius(12)` com número inventado. `geoRadius` fica
/// só pra forma que não é componente (pôster, miniatura).
abstract final class PoteRadius {
  static BorderRadius button(
    ({double button, double chip, double card, double field, double panel})
    radii,
  ) => BorderRadius.circular(radii.button);
  static BorderRadius chip(
    ({double button, double chip, double card, double field, double panel})
    radii,
  ) => BorderRadius.circular(radii.chip);
  static BorderRadius card(
    ({double button, double chip, double card, double field, double panel})
    radii,
  ) => BorderRadius.circular(radii.card);
  static BorderRadius field(
    ({double button, double chip, double card, double field, double panel})
    radii,
  ) => BorderRadius.circular(radii.field);
  static BorderRadius panel(
    ({double button, double chip, double card, double field, double panel})
    radii,
  ) => BorderRadius.circular(radii.panel);

  /// Pílula (selo, botão redondo, indicador da nav): segue
  /// a geometria — Quadrado é canto reto, Suave é o raio de
  /// botão do preset, redondos viram pílula de verdade.
  /// Antes era 999 fixo e furava o preset escolhido.
  static BorderRadius pill(
    ({double button, double chip, double card, double field, double panel})
    radii,
  ) => BorderRadius.circular(radii.button);

  /// Hero/banner da Home: raio-base único decidido (14,
  /// escalado pela Geometria). Recorte da capa, convite
  /// Simkl/TMDB e moldura de foco leem DAQUI — número
  /// repetido em cada lugar foi o que deixou duas bordas
  /// de arredondamentos diferentes no mesmo hero
  /// (Leandro, 24/12/2026).
  static const double heroBase = 14;
  static BorderRadius hero(GeometryPreset preset) =>
      BorderRadius.circular(preset.scale(heroBase));
}

/// Escala de alfa única. Antes: 0.62, 0.54, 0.45, 0.38…
/// cada tela um. Agora o uso escolhe o degrau pelo nome:
/// véu leve, preenchimento, foco, scrim.
abstract final class PoteAlpha {
  /// Véu quase invisível (hover leve, fundo de selo).
  static const double veil = 0.12;

  /// Preenchimento translúcido (selecionado, chip).
  static const double fill = 0.16;

  /// Fundo de item selecionado em lista/grade. Um degrau
  /// só: antes variava 0,16/0,20/0,35/0,40 por tela.
  static const double selected = 0.20;

  /// Borda fina sobre vidro/imagem.
  static const double border = 0.20;

  /// Realce de foco/hover fora da TV.
  static const double focus = 0.28;

  /// Realce de foco na TV: preenchimento bem transparente
  /// (0,14) + borda interna sólida de 2px — metade da
  /// grossura anterior, perceptível sem lavar o conteúdo
  /// (Leandro, 24/12/2026; antes 0,42 + 4px pesava demais).
  static const double focusTv = 0.14;

  /// Pressionado / trilha de switch focado.
  static const double pressed = 0.36;

  /// Texto secundário sobre imagem, sombra suave.
  static const double muted = 0.62;

  /// Vidro real sobre blur (o blur faz a leitura).
  /// Fonte única do vidro (tema, fingido e real): 0.72.
  /// Antes o tema usava 0.52 sem blur em chip/campo e o
  /// fingido 0.72 — duas superfícies, dois vidros.
  static const double glass = 0.72;

  /// Vidro fingido: translúcido mas legível sem blur.
  static const double fakeGlass = glass;

  /// Vidro fingido forte (sobre imagem movimentada).
  static const double fakeGlassStrong = 0.85;
  static const double glassStrong = fakeGlassStrong;

  /// Scrim/fade quase fechado.
  static const double scrim = 0.92;

  /// Fallback opaco (TV fraca): sem blur, sem vazamento.
  static const double opaque = 0.96;
}

/// Cores semânticas que não nascem da paleta: AO VIVO é
/// vermelho em qualquer tema, com texto branco legível.
abstract final class PoteSemantic {
  static const Color liveBackground = Color(0xFFB71C1C);
  static const Color liveForeground = Colors.white;
}

/// Orçamento de blur por tela. Blur real só em superfície
/// grande e única; o resto é vidro fingido.
abstract final class PoteBlur {
  static const int maxPerScreen = 2;
  static const double sigma = 16;

  /// Decodificação minúscula pra fundo borrado/capa adulta:
  /// esticar 48px borra de graça, sem shader e sem RAM.
  static const int tinyDecodeWidth = 48;
  static const int adultDecodeWidth = 24;

  /// Amostragem ao esticar o decode minúsculo: bicúbica
  /// (Leandro, 28/12/2026, grade de capas adultas no PC —
  /// com a amostragem simples cada pixel dos 24px virava
  /// um quadradinho visível, um filtro quadriculado por
  /// cima do borrão). Bicúbica dissolve a transição entre
  /// pixels vizinhos e o borrão fica liso, sem shader por
  /// capa: é só o filtro de amostragem da própria imagem,
  /// custo de GPU desprezível até na grade cheia da TV.
  static const FilterQuality tinyFilterQuality = FilterQuality.high;
}

/// Escala tipográfica completa, toda multiplicada pelo
/// `fontScale` da pessoa. Piso de 12: nada de fontSize
/// 9/10/11 literal (ilegível na TV e fora da escala).
/// Tamanhos base preservam o visual atual (título 20,
/// corpo 13/12) e completam os degraus que faltavam, pra
/// tela nova usar `Theme.textTheme` em vez de literal.
abstract final class PoteType {
  static const double minSize = 12;
  static const double caption = 12;
  static const double bodySmall = 12;
  static const double body = 13;
  static const double bodyLarge = 15;
  static const double titleSmall = 15;
  static const double title = 20;
  static const double titleLarge = 24;
  static const double headline = 28;
  static const double display = 40;

  static const double fontScaleMin = 0.8;
  static const double fontScaleMax = 1.4;
  static const double uiScaleMin = 0.8;
  static const double uiScaleMax = 1.5;

  static double clampFontScale(double v) =>
      v.isFinite ? v.clamp(fontScaleMin, fontScaleMax) : 1.0;
  static double clampUiScale(double v) =>
      v.isFinite ? v.clamp(uiScaleMin, uiScaleMax) : 1.0;

  /// Tamanho já escalado com piso de 12: fonte 80% não
  /// derruba legenda/corpo pra 9,6/10,4 ilegível na TV.
  static double scaledSize(double size, double fontScale) =>
      math.max(minSize, size * clampFontScale(fontScale));

  static TextTheme textTheme(double fontScale) {
    TextStyle s(double size, [FontWeight? w]) => TextStyle(
      fontFamily: 'Roboto',
      fontSize: scaledSize(size, fontScale),
      fontWeight: w,
    );
    return TextTheme(
      displayLarge: s(display, FontWeight.w700),
      displayMedium: s(36, FontWeight.w700),
      displaySmall: s(32, FontWeight.w700),
      headlineLarge: s(headline, FontWeight.w700),
      headlineMedium: s(titleLarge, FontWeight.w700),
      headlineSmall: s(22, FontWeight.w600),
      titleLarge: s(title, FontWeight.w600),
      titleMedium: s(titleSmall, FontWeight.w600),
      titleSmall: s(14, FontWeight.w600),
      bodyLarge: s(bodyLarge),
      bodyMedium: s(body),
      bodySmall: s(bodySmall),
      labelLarge: s(14, FontWeight.w600),
      labelMedium: s(caption, FontWeight.w600),
      labelSmall: s(caption, FontWeight.w500),
    );
  }
}

/// Escala de texto única da raiz: fontScale × sistema,
/// com piso de 12. No PC/TV a escala da INTERFACE não
/// entra aqui: ela é densidade ([PoteUiScaleViewport]
/// muda o tamanho lógico da janela e escala todos os
/// elementos juntos); multiplicar também no texto
/// contaria duas vezes. No celular ela entra como
/// [uiScale]: a janela lógica fica a mesma e quem muda
/// de proporção são os elementos (texto, controles,
/// ilha) — encolher a tela no celular só rearranjava o
/// layout e cancelava o ganho (Leandro, 25/12/2026).
/// Tema nasce na base e TODA fonte — tema ou literal —
/// passa por aqui.
class PoteTextScaler extends TextScaler {
  PoteTextScaler({
    required double fontScale,
    double systemScale = 1,
    double uiScale = 1,
  }) : factor =
           PoteType.clampFontScale(fontScale) *
           (systemScale.isFinite ? systemScale.clamp(0.8, 2.0) : 1.0) *
           PoteType.clampUiScale(uiScale);
  final double factor;
  @override
  double scale(double fontSize) =>
      math.max(PoteType.minSize, fontSize * factor);
  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => factor;
  @override
  bool operator ==(Object other) =>
      other is PoteTextScaler && other.factor == factor;
  @override
  int get hashCode => factor.hashCode;
}

/// Densidade verdadeira da interface (Leandro, 25/12/2026):
/// escala não é só texto — é como mudar a resolução lógica
/// do aparelho. Em 80% a janela lógica cresce (1920 vira
/// 2400) e cabe mais conteúdo com tudo menor; em 150% ela
/// encolhe (1920 vira 1280) e botões, dock, cards, campos,
/// espaçamentos e texto crescem juntos. Breakpoints leem o
/// tamanho lógico novo, então grade/colunas acompanham.
///
/// Implementação: filho nasce no tamanho lógico inverso e
/// o [FittedBox] encaixa na janela real (toque/foco seguem
/// a transformação). Padding/insets do sistema são
/// divididos pela escala pra SafeArea/teclado continuarem
/// no lugar físico certo, e o devicePixelRatio multiplica
/// pra imagem decodificar no pixel físico, sem borrão nem
/// desperdício de RAM.
class PoteUiScaleViewport extends StatelessWidget {
  const PoteUiScaleViewport({
    super.key,
    required this.scale,
    required this.child,
  });

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = PoteType.clampUiScale(scale);
    if (s == 1) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
          return child;
        }
        final logical = Size(
          constraints.maxWidth / s,
          constraints.maxHeight / s,
        );
        final mq = MediaQuery.of(context);
        EdgeInsets divide(EdgeInsets v) => EdgeInsets.fromLTRB(
          v.left / s,
          v.top / s,
          v.right / s,
          v.bottom / s,
        );
        return FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: logical.width,
            height: logical.height,
            child: MediaQuery(
              data: mq.copyWith(
                size: logical,
                padding: divide(mq.padding),
                viewPadding: divide(mq.viewPadding),
                viewInsets: divide(mq.viewInsets),
                systemGestureInsets: divide(mq.systemGestureInsets),
                devicePixelRatio: mq.devicePixelRatio * s,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Decoração de vidro fingido a partir do esquema do tema:
/// translúcida + borda fina, sem BackdropFilter. Campo,
/// chip e botão pequeno usam isto (ou o tema, que já pinta
/// assim); blur de verdade fica pras superfícies grandes.
BoxDecoration fakeGlassDecoration(
  BuildContext context, {
  required BorderRadius radius,
  bool strong = false,
  bool shadow = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  final base = dark ? scheme.surfaceContainerHigh : Colors.white;
  return BoxDecoration(
    color: base.withValues(
      alpha: strong ? PoteAlpha.fakeGlassStrong : PoteAlpha.fakeGlass,
    ),
    borderRadius: radius,
    border: Border.all(
      color: (dark ? Colors.white : scheme.onSurface).withValues(
        alpha: PoteAlpha.border,
      ),
    ),
    boxShadow: shadow
        ? [
            BoxShadow(
              color: scheme.shadow.withValues(alpha: PoteAlpha.pressed),
              blurRadius: PoteSpace.lg,
              offset: const Offset(0, PoteSpace.xs),
            ),
          ]
        : null,
  );
}

/// Superfície de vidro fingido reutilizável (campo, chip
/// grande, botão sobre imagem): mesmo desenho do vidro
/// real, custo zero de shader, repetível sem multiplicar
/// blur. Foco continua sendo do filho focável.
class FakeGlassSurface extends StatelessWidget {
  const FakeGlassSurface({
    super.key,
    required this.child,
    this.radius,
    this.strong = false,
    this.shadow = false,
  });

  final Widget child;

  /// Sem raio: card da geometria ativa (nunca 16 fixo).
  final BorderRadius? radius;
  final bool strong;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final r = radius ?? PoteRadius.card(context.geometry.radii);
    return DecoratedBox(
      key: const ValueKey('fake-glass'),
      decoration: fakeGlassDecoration(
        context,
        radius: r,
        strong: strong,
        shadow: shadow,
      ),
      child: ClipRRect(borderRadius: r, child: child),
    );
  }
}

/// Cabeçalho de página: título (+ subtítulo) e ações na
/// mesma linha, margem de página única. Substitui os
/// cabeçalhos montados à mão com margem 12/16/24 variando.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.tv = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final bool tv;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        PoteSpace.pageMargin(width: width, tv: tv),
        PoteSpace.md,
        PoteSpace.pageMargin(width: width, tv: tv),
        PoteSpace.sm,
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: PoteSpace.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Barra simples de busca + filtros numa linha só, pra tela
/// que não é página de catálogo. Grade de mídia usa
/// [PoteCatalogTopBar], a peça única do topo do Descobrir.
class SearchFilterBar extends StatelessWidget {
  const SearchFilterBar({
    super.key,
    required this.searchField,
    this.onFilters,
    this.activeFilters = 0,
    this.filtersLabel = 'Filtros',
    this.filtersKey,
    this.trailing,
    this.tv = false,
    this.padding,
  });

  final Widget searchField;
  final VoidCallback? onFilters;
  final int activeFilters;
  final String filtersLabel;
  final Key? filtersKey;
  final Widget? trailing;
  final bool tv;

  /// Dentro de cabeçalho que já tem margem de página, quem
  /// chama passa zero; solta na página, nasce com a margem.
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Padding(
      padding:
          padding ??
          EdgeInsets.symmetric(
            horizontal: PoteSpace.pageMargin(width: width, tv: tv),
            vertical: PoteSpace.xs,
          ),
      child: Row(
        children: [
          Expanded(child: searchField),
          if (onFilters != null) ...[
            const SizedBox(width: PoteSpace.xs),
            Badge(
              isLabelVisible: activeFilters > 0,
              // Badge nasce pra dentro: na borda da margem
              // ele era cortado em 400/1280/1920.
              offset: const Offset(-6, 6),
              label: Text('$activeFilters'),
              child: OutlinedButton.icon(
                key: filtersKey,
                onPressed: onFilters,
                icon: const Icon(Icons.tune, size: 18),
                label: Text(filtersLabel),
              ),
            ),
          ],
          if (trailing != null) ...[
            const SizedBox(width: PoteSpace.xs),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Medidas do topo de catálogo no layout atual. Quem monta
/// campo/controles lê daqui em vez de recalcular corte de
/// largura, altura e ícone por tela.
class PoteCatalogTopMetrics {
  const PoteCatalogTopMetrics({
    required this.width,
    required this.controlsWidth,
    required this.identitySide,
    required this.tv,
    required this.compactHeader,
    required this.narrow,
    required this.inlineTypes,
    required this.quickVisible,
  });

  /// Largura inteira da peça (identidade + controles).
  final double width;

  /// Largura que sobra pra busca/filtros quando a
  /// identidade mora à esquerda; igual a [width] sem ela.
  final double controlsWidth;

  /// Identidade à esquerda ocupando as duas linhas
  /// (busca + rápidos), desenho do Leandro (29/12/2026).
  final bool identitySide;
  final bool tv;

  /// Largo fora da TV: régua da dock (36/18/13). Celular
  /// mantém alvo de dedo e TV mantém controle de foco.
  final bool compactHeader;
  final bool narrow;
  final bool inlineTypes;
  final bool quickVisible;

  double get headerHeight => PoteSpace.visualChipHeight;
  double get iconSize => compactHeader ? PoteDock.icon : 24;
}

/// Altura máxima do painel de filtros (Leandro,
/// 31/12/2026): nasce colado embaixo da barra de
/// pesquisa+botão e desce no máximo até um pouco acima
/// da dock — nunca encaixado embaixo como bottom sheet
/// nem atrás da ilha. [available] é o espaço do topo do
/// painel até o fim da área; [bottomInset] é o respiro
/// que a dock publica no MediaQuery. Vale pra toda
/// página de catálogo (peça única do kit).
double poteFilterPanelMaxHeight({
  required double available,
  required double bottomInset,
}) {
  final usable = available - bottomInset - PoteSpace.sm;
  if (usable < 200) return available > 200 ? 200 : available;
  return usable;
}

/// Respiro que o painel de filtros reserva embaixo pra
/// terminar acima da dock (Leandro, 01/01/2027): no
/// celular a ilha flutua embaixo independente da posição
/// configurada pra PC/TV (o padrão é topo) — exigir
/// posição inferior aqui fazia o painel passar atrás da
/// dock do celular. Barra fixada reserva espaço no fluxo,
/// então só o respiro do sistema conta. No largo, só a
/// ilha inferior flutua sobre o catálogo.
double poteFilterBottomReserve({
  required bool phone,
  required bool island,
  required bool bottomPlacement,
  required double systemBottom,
  required double phoneIslandHeight,
}) {
  if (phone) {
    return island ? systemBottom + 8 + phoneIslandHeight : systemBottom;
  }
  if (!island || !bottomPlacement) return systemBottom;
  final needed = systemBottom + PoteDock.horizontalInset;
  return needed > systemBottom ? needed : systemBottom;
}

/// Opção de tipo do topo de catálogo (Todos/Filmes/Séries/
/// Anime). Dado, não widget: o chip nasce da peça única.
class PoteCatalogTypeOption {
  const PoteCatalogTypeOption({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;

  /// Nulo desabilita sem sumir (painel de filtros aberto
  /// editando rascunho no Descobrir).
  final VoidCallback? onSelected;
}

/// Contexto da página de catálogo (UI kit 3 camadas,
/// Leandro 29/12/2026): [global] é Descobrir/busca geral e
/// o painel dele tem a coluna Fonte/Escopo; [provider]
/// (serviço) e [person] (ator/elenco) têm identidade +
/// ação própria e o painel omite Fonte/Escopo.
enum PoteCatalogMode { global, provider, person }

/// Filtro ativo como pílula removível da camada 3: fechado
/// sem filtro, a linha some; com filtro, só pílulas +
/// Limpar tudo (sem linha fixa de dropdowns duplicando o
/// painel). Dado, não widget: a pílula nasce da peça única.
class PoteCatalogActiveFilter {
  const PoteCatalogActiveFilter({
    required this.label,
    required this.onRemove,
    this.icon,
  });
  final String label;
  final VoidCallback onRemove;
  final IconData? icon;
}

typedef PoteCatalogSlotBuilder = Widget Function(
  BuildContext context,
  PoteCatalogTopMetrics metrics,
);
typedef PoteCatalogSlotsBuilder = List<Widget> Function(
  BuildContext context,
  PoteCatalogTopMetrics metrics,
);

/// PEÇA ÚNICA do topo de toda página de catálogo (UI kit do
/// mural, Leandro 29/12/2026): Descobrir, Minha Lista,
/// serviço, ator, emissora/estúdio/coleção/palavra-chave,
/// grade de carrossel e listas externas montam ESTE topo —
/// busca larga + Todos/Filmes/Séries/Anime + Mais filtros
/// numa linha e, no largo, controles rápidos embaixo com
/// resumo/contagem à direita. Alterar busca, chip, botão,
/// respiro ou corte aqui muda todas as páginas juntas;
/// página nenhuma redesenha o próprio topo.
///
/// O campo em si vem de quem chama porque o TvTextField do
/// app guarda o foco de navegação da TV, mas a decoração
/// dele nasce de [searchDecoration] — visual da busca também
/// é um só. [actions] é o espaço livre da página (favorito
/// do serviço, atualizar a lista): no largo mora no vazio
/// da linha rápida, antes da contagem; no estreito,
/// à direita do resumo, sem espremer a busca.
///
/// [identity] é quem a página é (logo/foto + nome +
/// subtítulo do serviço, ator, lista): no largo mora à
/// esquerda, centrada nas duas linhas do topo — não vira
/// terceira linha nem espreme a busca num canto (mockup do
/// Leandro, 29/12/2026); no estreito, vai acima da busca.
/// [onBack] põe o voltar ao lado da identidade, no lugar
/// da AppBar duplicada que repetia o nome da página.
class PoteCatalogTopBar extends StatelessWidget {
  const PoteCatalogTopBar({
    super.key,
    required this.searchFieldBuilder,
    this.mode = PoteCatalogMode.global,
    this.identity,
    this.onBack,
    this.leading,
    this.typeOptions = const [],
    this.onFilters,
    this.hiddenFilterCount = 0,
    this.hiddenFilterCountBuilder,
    this.filtersOpen = false,
    this.filtersKey,
    this.filtersFocusNode,
    this.afterFiltersBuilder,
    this.quickControlsBuilder,
    this.summaryText,
    this.summaryTextBuilder,
    this.counterText,
    this.counterKey,
    this.summaryKey,
    this.activeFilters = const [],
    this.onClearActiveFilters,
    this.actions = const [],
    this.tv = false,
    this.showFocusListenable,
    this.padding = EdgeInsets.zero,
  });

  final PoteCatalogSlotBuilder searchFieldBuilder;
  final PoteCatalogMode mode;

  /// Identidade da página (serviço/ator/lista/Minha Lista).
  final Widget? identity;

  /// Voltar ao lado da identidade; nulo em aba/raiz.
  final VoidCallback? onBack;
  final Widget? leading;
  final List<PoteCatalogTypeOption> typeOptions;
  final VoidCallback? onFilters;

  /// Badge do Mais filtros: só o escondido nele. Controle
  /// visível (tipo/rápido) não infla o número.
  final int hiddenFilterCount;

  /// Badge depende de rápido visível ou não: quem chama
  /// calcula com as medidas reais da peça.
  final int Function(PoteCatalogTopMetrics metrics)? hiddenFilterCountBuilder;
  final bool filtersOpen;
  final Key? filtersKey;
  final FocusNode? filtersFocusNode;

  /// Logo depois do Mais filtros (estado da fonte, limpar).
  final PoteCatalogSlotsBuilder? afterFiltersBuilder;

  /// Organizar/Gênero/Ano/Nota no largo. Vazio some a linha
  /// rápida inteira (painel aberto, modo sem rápidos).
  final PoteCatalogSlotsBuilder? quickControlsBuilder;

  /// Resumo só dos filtros escondidos, já nomeado por quem
  /// chama ("Também: Japão"). Contagem vai separada pra ação
  /// da página morar entre o resumo e ela.
  final String? summaryText;

  /// Resumo também depende do rápido visível (controle
  /// visível não repete no resumo).
  final String? Function(PoteCatalogTopMetrics metrics)? summaryTextBuilder;

  /// Contagem encostada à direita ("90 de 45002 títulos").
  final String? counterText;
  final Key? counterKey;
  final Key? summaryKey;

  /// Camada 3: pílulas removíveis dos filtros ativos.
  /// Vazia = linha oculta, grade ganha a altura.
  final List<PoteCatalogActiveFilter> activeFilters;
  final VoidCallback? onClearActiveFilters;

  /// Ações da página no espaço livre (estrela de favorito).
  final List<Widget> actions;
  final bool tv;
  final ValueListenable<bool>? showFocusListenable;
  final EdgeInsets padding;

  /// Decoração única do campo de busca de catálogo: lupa,
  /// limpar e buscar na régua do cabeçalho. Mudar aqui muda
  /// a busca de todas as páginas de uma vez.
  static InputDecoration searchDecoration({
    required String hintText,
    required PoteCatalogTopMetrics metrics,
    VoidCallback? onClear,
    VoidCallback? onSubmit,
  }) {
    final compact = metrics.compactHeader;
    final h = metrics.headerHeight;
    Widget iconButton(IconData icon, String tooltip, VoidCallback onPressed) =>
        IconButton(
          icon: Icon(icon, size: metrics.iconSize),
          tooltip: tooltip,
          style: compact
              ? IconButton.styleFrom(
                  minimumSize: Size(h, h),
                  fixedSize: Size(h, h),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                )
              : null,
          onPressed: onPressed,
        );
    return InputDecoration(
      isDense: true,
      // Altura travada na régua: sem isto o campo nascia 40
      // ao lado de chips/botão de 36 (desalinhado).
      constraints: compact ? BoxConstraints(maxHeight: h) : null,
      hintText: hintText,
      contentPadding: compact
          ? const EdgeInsets.symmetric(horizontal: PoteSpace.sm)
          : null,
      prefixIcon: Icon(Icons.search, size: metrics.iconSize),
      prefixIconConstraints: compact
          ? BoxConstraints(minWidth: h, minHeight: h)
          : null,
      suffixIconConstraints: compact
          ? BoxConstraints(minWidth: h, minHeight: h)
          : null,
      suffixIcon: onClear == null && onSubmit == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onClear != null)
                  iconButton(Icons.close, 'Limpar busca', onClear),
                if (onSubmit != null)
                  iconButton(Icons.arrow_forward, 'Buscar', onSubmit),
              ],
            ),
    );
  }

  /// Estilo único de botão de ícone do cabeçalho compacto
  /// (voltar, limpar filtros, ação da página).
  static ButtonStyle? compactIconButtonStyle(PoteCatalogTopMetrics metrics) =>
      metrics.compactHeader
      ? IconButton.styleFrom(
          minimumSize: Size(metrics.headerHeight, metrics.headerHeight),
          fixedSize: Size(metrics.headerHeight, metrics.headerHeight),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        )
      : null;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : MediaQuery.sizeOf(context).width;
          final identitySide = identity != null && width >= 1200;
          final identityWidth = identitySide
              ? (width * 0.24).clamp(280.0, 350.0)
              : 0.0;
          final metrics = PoteCatalogTopMetrics(
            width: width,
            controlsWidth: identitySide
                ? width - identityWidth - PoteSpace.md
                : width,
            identitySide: identitySide,
            tv: tv,
            compactHeader: width >= 900 && !tv,
            narrow: width < 600,
            inlineTypes: width >= 1100,
            quickVisible: width >= 1100,
          );
          final quickControls =
              quickControlsBuilder?.call(context, metrics) ?? const <Widget>[];
          final showQuick = metrics.quickVisible && quickControls.isNotEmpty;
          final summary = (summaryTextBuilder?.call(metrics) ?? summaryText)
              ?.trim();
          final hasSummary = summary != null && summary.isNotEmpty;
          final counter = counterText?.trim();
          final hasCounter = counter != null && counter.isNotEmpty;

          final chips = <Widget>[
            for (final option in typeOptions)
              PoteChoiceChip(
                tv: tv,
                compact: metrics.compactHeader,
                showFocusListenable: showFocusListenable,
                label: option.label,
                selected: option.selected,
                onSelected: option.onSelected == null
                    ? null
                    : (_) => option.onSelected!(),
              ),
          ];

          Widget summaryWidget({required bool alignEnd}) => Tooltip(
            message: hasCounter ? '$summary · $counter' : summary!,
            child: Text(
              summary!,
              key: summaryKey,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: alignEnd ? TextAlign.end : TextAlign.start,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          );

          Widget counterWidget() => Tooltip(
            message: hasSummary ? '$summary · $counter' : counter!,
            child: Text(
              counter!,
              key: counterKey,
              maxLines: 1,
              softWrap: false,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          );

          final filtersButton = onFilters == null
              ? null
              : Badge(
                  offset: const Offset(-6, 6),
                  isLabelVisible:
                      (hiddenFilterCountBuilder?.call(metrics) ??
                          hiddenFilterCount) >
                      0,
                  label: Text(
                    '${hiddenFilterCountBuilder?.call(metrics) ?? hiddenFilterCount}',
                  ),
                  child: Tooltip(
                    message: 'Mais filtros',
                    // Estreito: só o ícone, centrado de
                    // verdade. FilledButton.icon com rótulo
                    // vazio mantinha o vão ícone-rótulo e o
                    // ícone nascia fora do centro (print do
                    // Leandro, 31/12/2026).
                    child: metrics.narrow
                        ? (filtersOpen
                              ? FilledButton.tonal(
                                  key: filtersKey,
                                  focusNode: filtersFocusNode,
                                  onPressed: onFilters,
                                  style: _narrowFiltersStyle(metrics),
                                  child: const Icon(
                                    Icons.expand_less,
                                    size: PoteDock.icon,
                                  ),
                                )
                              : FilledButton(
                                  key: filtersKey,
                                  focusNode: filtersFocusNode,
                                  onPressed: onFilters,
                                  style: _narrowFiltersStyle(metrics),
                                  child: const Icon(
                                    Icons.tune,
                                    size: PoteDock.icon,
                                  ),
                                ))
                        : filtersOpen
                        ? FilledButton.tonalIcon(
                            key: filtersKey,
                            focusNode: filtersFocusNode,
                            onPressed: onFilters,
                            style: _filtersStyle(metrics),
                            icon: const Icon(
                              Icons.expand_less,
                              size: PoteDock.icon,
                            ),
                            label: const Text('Mais filtros'),
                          )
                        : FilledButton.icon(
                            key: filtersKey,
                            focusNode: filtersFocusNode,
                            onPressed: onFilters,
                            style: _filtersStyle(metrics),
                            icon: const Icon(Icons.tune, size: PoteDock.icon),
                            label: const Text('Mais filtros'),
                          ),
                  ),
                );

          final controls = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                // Tops na mesma linha: busca/chips/botão e a
                // identidade à esquerda nascem juntos
                // (Leandro, 30/12/2026).
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ?leading,
                  Expanded(child: searchFieldBuilder(context, metrics)),
                  if (metrics.inlineTypes && typeOptions.isNotEmpty) ...[
                    const SizedBox(width: PoteSpace.xs),
                    for (var i = 0; i < chips.length; i++) ...[
                      if (i > 0) const SizedBox(width: PoteSpace.xs),
                      chips[i],
                    ],
                  ],
                  if (filtersButton != null) ...[
                    const SizedBox(width: PoteSpace.xs),
                    filtersButton,
                  ],
                  for (final item
                      in afterFiltersBuilder?.call(context, metrics) ??
                          const <Widget>[])
                    item,
                ],
              ),
              if (!metrics.inlineTypes && typeOptions.isNotEmpty) ...[
                const SizedBox(height: PoteSpace.xs),
                ChipRow(tv: tv, padding: EdgeInsets.zero, children: chips),
              ],
              if (showQuick) ...[
                const SizedBox(height: PoteSpace.xs),
                Row(
                  children: [
                    for (final item in quickControls) ...[
                      item,
                      const SizedBox(width: PoteSpace.xs),
                    ],
                    // Espaço livre da linha rápida: ações da
                    // página (estrela) antes da contagem,
                    // que continua encostada à
                    // direita (print do Leandro, 29/12/2026).
                    if (hasSummary)
                      Expanded(child: summaryWidget(alignEnd: true))
                    else
                      const Spacer(),
                    for (final action in actions) ...[
                      const SizedBox(width: PoteSpace.xs),
                      action,
                    ],
                    if (hasCounter) ...[
                      const SizedBox(width: PoteSpace.xs),
                      counterWidget(),
                    ],
                  ],
                ),
              ] else if (activeFilters.isNotEmpty) ...[
                // Camada 3 (UI kit 3 camadas): pílulas
                // removíveis roláveis + Limpar tudo; ação da
                // página e contagem encostadas à direita.
                const SizedBox(height: PoteSpace.xs),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Text(
                              'Filtros ativos:',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            for (final f in activeFilters) ...[
                              const SizedBox(width: PoteSpace.xs),
                              InputChip(
                                key: ValueKey('active-filter-${f.label}'),
                                avatar: f.icon == null
                                    ? null
                                    : Icon(f.icon, size: PoteDock.icon),
                                label: Text(f.label),
                                onDeleted: f.onRemove,
                                deleteIcon: const Icon(
                                  Icons.close,
                                  size: PoteDock.icon,
                                ),
                                deleteButtonTooltipMessage:
                                    'Remover ${f.label}',
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                            if (onClearActiveFilters != null) ...[
                              const SizedBox(width: PoteSpace.xs),
                              TextButton(
                                onPressed: onClearActiveFilters,
                                child: const Text('Limpar tudo'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    for (final action in actions) ...[
                      const SizedBox(width: PoteSpace.xs),
                      action,
                    ],
                    if (hasCounter) ...[
                      const SizedBox(width: PoteSpace.xs),
                      counterWidget(),
                    ],
                  ],
                ),
              ] else if (hasSummary || hasCounter || actions.isNotEmpty) ...[
                const SizedBox(height: PoteSpace.xs),
                Row(
                  children: [
                    if (hasSummary)
                      Expanded(child: summaryWidget(alignEnd: false))
                    else
                      const Spacer(),
                    for (final action in actions) ...[
                      const SizedBox(width: PoteSpace.xs),
                      action,
                    ],
                    if (hasCounter) ...[
                      const SizedBox(width: PoteSpace.xs),
                      counterWidget(),
                    ],
                  ],
                ),
              ],
            ],
          );

          if (identity == null && onBack == null) return controls;
          final identityRow = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (onBack != null) ...[
                IconButton(
                  key: const ValueKey('content-page-back'),
                  tooltip: 'Voltar',
                  style: compactIconButtonStyle(metrics),
                  icon: Icon(Icons.arrow_back, size: metrics.iconSize),
                  onPressed: onBack,
                ),
                const SizedBox(width: PoteSpace.xs),
              ],
              if (identity != null) Expanded(child: identity!),
            ],
          );
          if (!metrics.identitySide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                identityRow,
                const SizedBox(height: PoteSpace.sm),
                controls,
              ],
            );
          }
          // Largo: identidade à esquerda com o TOPO na
          // mesma linha do topo da busca (correção Leandro,
          // 30/12/2026 — centrada, o topo dela nascia acima
          // do topo da busca), controles à direita inteiros
          // — duas linhas no total, sem AppBar duplicando o
          // nome (mockup Prime, 29/12/2026).
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: identityWidth, child: identityRow),
              const SizedBox(width: PoteSpace.md),
              Expanded(child: controls),
            ],
          );
        },
      ),
    );
  }

  /// Botão de filtros só-ícone do estreito: padding
  /// simétrico e largura de alvo de dedo, ícone no centro
  /// exato do botão.
  ButtonStyle _narrowFiltersStyle(PoteCatalogTopMetrics metrics) =>
      FilledButton.styleFrom(
        minimumSize: const Size(56, 48),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );

  ButtonStyle? _filtersStyle(PoteCatalogTopMetrics metrics) =>
      metrics.compactHeader
      ? FilledButton.styleFrom(
          minimumSize: Size(0, metrics.headerHeight),
          padding: const EdgeInsets.symmetric(horizontal: PoteSpace.sm),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        )
      : null;
}

/// Fileira de chips rolável (tipo, gênero, temporada):
/// respiro único, foco nativo do ChoiceChip preservado.
class ChipRow extends StatelessWidget {
  const ChipRow({
    super.key,
    required this.children,
    this.padding,
    this.tv = false,
  });

  final List<Widget> children;
  final EdgeInsets? padding;
  final bool tv;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    // Convenção única: componente de página nasce com margem
    // de página; quem já está dentro de painel passa padding.
    padding:
        padding ??
        EdgeInsets.symmetric(
          horizontal: PoteSpace.pageMargin(
            width: MediaQuery.sizeOf(context).width,
            tv: tv,
          ),
        ),
    child: Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: PoteSpace.xs),
          children[i],
        ],
      ],
    ),
  );
}

/// Título de seção (carrossel, grupo de ajustes) com ação
/// opcional à direita ("Ver tudo").
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.padding,
    this.tv = false,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsets? padding;
  final bool tv;

  @override
  Widget build(BuildContext context) => Padding(
    padding:
        padding ??
        EdgeInsets.fromLTRB(
          PoteSpace.pageMargin(width: MediaQuery.sizeOf(context).width, tv: tv),
          PoteSpace.md,
          PoteSpace.pageMargin(width: MediaQuery.sizeOf(context).width, tv: tv),
          PoteSpace.xs,
        ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    ),
  );
}

/// Mural do design system (Leandro, 27/12/2026): equivalente
/// à página de componentes do Figma. Tela nova NÃO monta
/// botão/chip/card/foco do zero nem copia um objeto por cima
/// tentando imitar o padrão; ela usa uma peça daqui. Mudou
/// token, raio, altura ou pintura de foco aqui, muda em
/// todas as telas que usam a peça.
///
/// Peças canônicas: [PoteButton], [PoteChoiceChip],
/// [PoteSelectableCard], [PotePanel], [PoteStateView],
/// [PageHeader], [SearchFilterBar], [ChipRow] e
/// [SectionHeader]. [PoteDesignMural] reúne amostras vivas
/// pra teste/golden; não é tela do produto.
abstract final class PoteControlMetrics {
  static const double icon = 18;
  static const double label = 14;

  /// Respiro que protege texto da curva do card. Raio grande
  /// (Bem redondo/AMOLED selecionado) não pode passar por
  /// cima do rótulo: quanto maior a curva, maior o respiro
  /// vertical, com teto pra não inflar o card.
  static double cardVerticalPadding(double radius) =>
      math.max(PoteSpace.sm, math.min(20, radius * 0.62));
}

/// Pintura única de foco: véu + borda POR DENTRO, exatamente
/// no retângulo e no raio declarados pelo componente. Sem
/// anel externo, sem escala e sem retângulo medido de outro
/// elemento — era esse objeto por cima, com raio/tamanho
/// próprios, que desalinhava e cruzava o texto.
class PoteFocusPainter extends CustomPainter {
  const PoteFocusPainter({
    required this.color,
    required this.radius,
    this.fillAlpha = PoteAlpha.focusTv,
  });

  final Color color;
  final double radius;
  final double fillAlpha;

  double effectiveRadius(Size size) => radius.clamp(0.0, size.shortestSide / 2);

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(effectiveRadius(size)),
    );
    canvas.drawRRect(
      rrect,
      Paint()..color = color.withValues(alpha: fillAlpha),
    );
    canvas.drawRRect(
      rrect.deflate(1),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(PoteFocusPainter old) =>
      old.color != color || old.radius != radius || old.fillAlpha != fillAlpha;
}

/// Moldura exata do mural: pinta sobre o próprio filho, no
/// mesmo tamanho/raio dele. Não escala o filho (escalar fazia
/// a borda nascer maior que o layout e invadir vizinho/texto).
class PoteExactFocus extends StatelessWidget {
  const PoteExactFocus({
    super.key,
    required this.lit,
    required this.radius,
    required this.child,
  });

  final bool lit;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: lit
        ? PoteFocusPainter(
            color: Theme.of(context).colorScheme.onSurface,
            radius: radius,
          )
        : null,
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// Observa o foco do descendente sem virar parada própria.
/// É a ligação única entre controle real e pintura exata:
/// quem chama informa só se a modalidade atual mostra foco.
class _PoteFocusObserver extends StatefulWidget {
  const _PoteFocusObserver({
    required this.showFocus,
    this.showFocusListenable,
    required this.builder,
  });
  final bool showFocus;
  final ValueListenable<bool>? showFocusListenable;
  final Widget Function(BuildContext context, bool lit) builder;

  @override
  State<_PoteFocusObserver> createState() => _PoteFocusObserverState();
}

class _PoteFocusObserverState extends State<_PoteFocusObserver> {
  bool _focused = false;

  void _onModality() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.showFocusListenable?.addListener(_onModality);
  }

  @override
  void didUpdateWidget(_PoteFocusObserver oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showFocusListenable != widget.showFocusListenable) {
      oldWidget.showFocusListenable?.removeListener(_onModality);
      widget.showFocusListenable?.addListener(_onModality);
    }
  }

  @override
  void dispose() {
    widget.showFocusListenable?.removeListener(_onModality);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (focused) {
      if (mounted && focused != _focused) {
        setState(() => _focused = focused);
      }
    },
    child: widget.builder(
      context,
      _focused && (widget.showFocusListenable?.value ?? widget.showFocus),
    ),
  );
}

/// Chip único do mural. A caixa de alvo pode ser maior pra
/// dedo/controle, mas a pintura de foco mora só no retângulo
/// desenhado do chip — nunca num oval em volta dele.
class PoteChoiceChip extends StatelessWidget {
  const PoteChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.focusNode,
    this.icon,
    this.fontSize = 13,
    this.tv = false,
    this.compact = false,
    this.showFocus = true,
    this.showFocusListenable,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final FocusNode? focusNode;
  final IconData? icon;
  final double fontSize;
  final bool tv;

  /// Cabeçalho largo fora da TV: 36 da régua da dock, pra
  /// alinhar com busca/Mais filtros da mesma linha.
  final bool compact;
  final bool showFocus;
  final ValueListenable<bool>? showFocusListenable;

  @override
  Widget build(BuildContext context) {
    final radius = context.geometry.radii.chip;
    final height = tv || compact
        ? PoteSpace.visualChipHeight
        : PoteSpace.visualControlHeight;
    return SizedBox(
      height: height,
      child: Align(
        widthFactor: 1,
        alignment: Alignment.center,
        child: _PoteFocusObserver(
          showFocus: showFocus,
          showFocusListenable: showFocusListenable,
          builder: (context, lit) => PoteExactFocus(
            lit: lit,
            radius: radius,
            child: SizedBox(
              height: height,
              child: ChoiceChip(
                focusNode: focusNode,
                avatar: icon == null
                    ? null
                    : Icon(icon, size: PoteControlMetrics.icon),
                label: Text(
                  label,
                  style: TextStyle(fontSize: fontSize),
                  maxLines: 1,
                  softWrap: false,
                ),
                selected: selected,
                visualDensity: VisualDensity.compact,
                labelPadding: const EdgeInsets.symmetric(
                  horizontal: PoteSpace.xxs,
                ),
                padding: PoteSpace.chip,
                showCheckmark: false,
                onSelected: onSelected,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card selecionável único (paleta, geometria, navegação e
/// opções equivalentes). Fundo, borda de repouso/seleção,
/// InkWell e foco leem UM raio só; altura é mínima, nunca
/// fixa, então escala de fonte/interface faz o card crescer
/// em vez de espremer texto sob a curva.
class PoteSelectableCard extends StatelessWidget {
  const PoteSelectableCard({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.width,
    this.minHeight,
    this.radius,
    this.backgroundColor,
    this.selectedBackgroundColor,
    this.showFocus = true,
    this.showFocusListenable,
    this.semanticLabel,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final double? width;
  final double? minHeight;

  /// Raio final do card. Sem passar, usa o card da geometria
  /// ativa; opção que desenha a própria geometria passa o
  /// raio dela pra não misturar variações.
  final double? radius;
  final Color? backgroundColor;
  final Color? selectedBackgroundColor;
  final bool showFocus;
  final ValueListenable<bool>? showFocusListenable;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = radius ?? context.geometry.radii.card;
    final borderRadius = BorderRadius.circular(r);
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: _PoteFocusObserver(
        showFocus: showFocus,
        showFocusListenable: showFocusListenable,
        builder: (context, lit) => PoteExactFocus(
          lit: lit,
          radius: r,
          child: Material(
            type: MaterialType.transparency,
            borderRadius: borderRadius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              focusColor: Colors.transparent,
              borderRadius: borderRadius,
              child: Container(
                width: width,
                constraints: BoxConstraints(minHeight: minHeight ?? 0),
                padding: EdgeInsets.symmetric(
                  horizontal: PoteSpace.sm,
                  vertical: PoteControlMetrics.cardVerticalPadding(r),
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? selectedBackgroundColor ??
                            scheme.primary.withValues(alpha: PoteAlpha.selected)
                      : backgroundColor ??
                            scheme.surfaceContainerHighest.withValues(
                              alpha: 0.5,
                            ),
                  border: Border.all(
                    color: selected ? scheme.primary : scheme.outlineVariant,
                    width: selected ? 2 : 1,
                  ),
                  borderRadius: borderRadius,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Campo de procura do dropdown desenrolável. Quem chama
/// pode injetar o campo da casa (TvTextField no Descobrir,
/// com o comportamento de foco/edição da TV); sem injetar,
/// nasce um TextField comum com a mesma decoração.
typedef PoteUnrollSearchFieldBuilder = Widget Function(
  BuildContext context,
  TextEditingController controller,
  FocusNode focusNode,
  ValueChanged<String> onChanged,
  String hint,
  bool autofocus,
);

/// Dropdown que desenrola do próprio botão (Leandro,
/// 28/12/2026): fechado é uma pílula; aberto, a lista nasce
/// na MESMA largura, no MESMO raio e na MESMA borda do
/// botão, como um histórico de pesquisa — o topo da lista
/// é o botão virado barra de procura, e as opções descem
/// embaixo dele. Nada de retângulo seco solto, sem relação
/// com a forma fechada (era o DropdownButton do Material).
///
/// Lista longa (> 8) ganha procura no topo, filtrando com
/// ou sem acento; lista curta abre direto nas opções, sem
/// campo decorativo. Seleção múltipla (gênero que soma)
/// mantém aberto via [keepOpen] e marca todas em
/// [selectedValues]. Sem espaço embaixo, desenrola pra
/// cima mantendo o topo de procura no topo da lista.
class PoteUnrollDropdown<T> extends StatefulWidget {
  const PoteUnrollDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
    this.selectedValues,
    this.keepOpen,
    this.height = 48,
    this.radius = 20,
    this.searchHint = 'Procurar nesta lista',
    this.tv = false,
    this.searchFieldBuilder,
    this.onQueryChanged,
    this.searchOnlyValues = const {},
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  /// Rótulo fechado; sem passar, o da opção [value]. Quem
  /// soma (Romance + Comédia) nomeia a soma aqui.
  final String? label;

  /// Valores marcados na lista; sem passar, só [value].
  final Set<T>? selectedValues;

  /// Devolver true mantém a lista aberta após escolher
  /// (marcar outro gênero sem reabrir).
  final bool Function(T value)? keepOpen;

  final double height;

  /// Raio final, igual fechado e aberto.
  final double radius;
  final String searchHint;
  final bool tv;
  final PoteUnrollSearchFieldBuilder? searchFieldBuilder;

  /// Procura digitada, pra quem completa as opções de fora
  /// enquanto a lista está aberta (palavras-chave do TMDB
  /// no Descobrir: universo grande demais pra pré-carregar,
  /// a busca na lista pergunta à fonte e as opções novas
  /// entram mescladas). Fechar/abrir avisa ''.
  final ValueChanged<String>? onQueryChanged;

  /// Valores que só aparecem pesquisando (Leandro,
  /// 30/12/2026): a lista apresentável, sem digitar, é a
  /// interseção — o que existe em todas as fontes do
  /// escopo. A pesquisa é a união: alcança também o que
  /// só existe numa fonte (tag do AniList, palavra-chave
  /// do TMDB, gênero específico de um tipo). Valor já
  /// escolhido continua visível/marcado sem pesquisar.
  final Set<T> searchOnlyValues;

  @override
  State<PoteUnrollDropdown<T>> createState() => _PoteUnrollDropdownState<T>();
}

class _PoteUnrollDropdownState<T> extends State<PoteUnrollDropdown<T>> {
  final LayerLink _link = LayerLink();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _anchorNode = FocusNode();
  final FocusNode _searchNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final Map<int, FocusNode> _optionNodes = {};
  OverlayEntry? _entry;
  Rect _anchorRect = Rect.zero;
  Size _screen = Size.zero;
  String _query = '';
  int _openCount = 0;

  bool get _open => _entry != null;
  bool get _searchable =>
      widget.options.length > 8 || widget.searchOnlyValues.isNotEmpty;

  /// Raio que realmente desenha, igual fechado e aberto.
  /// Raio maior que metade da altura do botão (Bem redondo:
  /// geoRadius(20) = 32 num botão de 48) é cortado pelo
  /// retângulo fechado pra 24, mas a lista aberta, alta,
  /// usava os 32 inteiros — os arcos dos cantos de cima não
  /// coincidiam e a borda do botão fechado aparecia atrás
  /// da lista, como uma segunda borda desalinhada (print
  /// Leandro, 30/12/2026). Teto na metade da altura: o topo
  /// da lista é o botão, no mesmo arco.
  double get _radius => math.min(widget.radius, widget.height / 2);
  Set<T> get _selected => widget.selectedValues ?? {widget.value};

  String get _label {
    if (widget.label != null) return widget.label!;
    for (final o in widget.options) {
      if (o.$1 == widget.value) return o.$2;
    }
    return widget.options.isEmpty ? '' : widget.options.first.$2;
  }

  static String _fold(String s) {
    const accents = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
      'ñ': 'n',
    };
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      b.write(accents[ch] ?? ch);
    }
    return b.toString();
  }

  List<int> get _visible {
    final q = _fold(_query.trim());
    return [
      for (var i = 0; i < widget.options.length; i++)
        if (q.isEmpty
            ? !widget.searchOnlyValues.contains(widget.options[i].$1) ||
                  _selected.contains(widget.options[i].$1)
            : _fold(widget.options[i].$2).contains(q))
          i,
    ];
  }

  FocusNode _nodeFor(int index) =>
      _optionNodes.putIfAbsent(index, FocusNode.new);

  @override
  void didUpdateWidget(PoteUnrollDropdown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Opções/rótulo novos com a lista aberta (gênero somado
    // muda o ✓ e o rótulo; tags do AniList chegam depois de
    // abrir): o overlay relê o widget atual. Pós-frame:
    // marcar durante o build estoura o framework.
    final entry = _entry;
    if (entry != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(_entry, entry)) entry.markNeedsBuild();
      });
    }
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    _searchController.dispose();
    _anchorNode.dispose();
    _searchNode.dispose();
    _scrollController.dispose();
    for (final n in _optionNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  void _toggle() => _open ? _close(refocus: true) : _show();

  void _show() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    _anchorRect = box.localToGlobal(Offset.zero) & box.size;
    _screen = MediaQuery.sizeOf(context);
    _query = '';
    _searchController.clear();
    widget.onQueryChanged?.call('');
    _openCount++;
    final entry = OverlayEntry(builder: _buildOverlay);
    _entry = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      if (_searchable && !widget.tv) {
        _searchNode.requestFocus();
        return;
      }
      // TV/controle: pousa na opção marcada (ou na primeira),
      // já rolada pra vista; a procura fica uma seta acima.
      final visible = _visible;
      if (visible.isEmpty) return;
      var at = visible.indexWhere(
        (i) => _selected.contains(widget.options[i].$1),
      );
      if (at < 0) at = 0;
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(
          (at * 44.0 - 88).clamp(
            0.0,
            _scrollController.position.maxScrollExtent,
          ),
        );
      }
      _nodeFor(visible[at]).requestFocus();
    });
  }

  void _close({bool refocus = false}) {
    _entry?.remove();
    _entry = null;
    _query = '';
    _searchController.clear();
    widget.onQueryChanged?.call('');
    if (mounted) setState(() {});
    if (refocus && mounted) _anchorNode.requestFocus();
  }

  void _pick(T value) {
    widget.onChanged(value);
    if (widget.keepOpen?.call(value) ?? false) {
      _entry?.markNeedsBuild();
    } else {
      _close(refocus: true);
    }
  }

  KeyEventResult _onOverlayKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      _close(refocus: true);
      return KeyEventResult.handled;
    }
    final visible = _visible;
    if (_searchNode.hasFocus) {
      if (key == LogicalKeyboardKey.arrowDown && visible.isNotEmpty) {
        _nodeFor(visible.first).requestFocus();
        return KeyEventResult.handled;
      }
      if ((key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter) &&
          visible.isNotEmpty) {
        _pick(widget.options[visible.first].$1);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowUp &&
        _searchable &&
        visible.isNotEmpty &&
        _nodeFor(visible.first).hasFocus) {
      _searchNode.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _searchField(BuildContext context) {
    final builder = widget.searchFieldBuilder;
    if (builder != null) {
      return builder(
        context,
        _searchController,
        _searchNode,
        (v) {
          _query = v;
          widget.onQueryChanged?.call(v);
          _entry?.markNeedsBuild();
        },
        widget.searchHint,
        !widget.tv,
      );
    }
    return TextField(
      key: const ValueKey('pote-unroll-search'),
      contextMenuBuilder: poteTextContextMenu(),
      controller: _searchController,
      focusNode: _searchNode,
      autofocus: !widget.tv,
      textInputAction: TextInputAction.search,
      onChanged: (v) {
        _query = v;
        widget.onQueryChanged?.call(v);
        _entry?.markNeedsBuild();
      },
      decoration: InputDecoration(
        hintText: widget.searchHint,
        prefixIcon: const Icon(Icons.search, size: PoteDock.icon),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: PoteSpace.sm),
      ),
      style: const TextStyle(fontSize: 13),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(_radius);
    final visible = _visible;
    // Altura desejada: topo (o botão virado procura) + até
    // 8 opções; o resto rola dentro da mesma forma.
    // +4: divisor (1) + bordas do container (2) + respiro.
    final desired = widget.height + math.min(visible.length, 8) * 44.0 + 4;
    final below = _screen.height - _anchorRect.top - 12;
    final above = _anchorRect.bottom - 12;
    final upward = below < desired && above > below;
    final openHeight = math.min(
      desired,
      math.max(widget.height + 45, upward ? above : below),
    );
    final offset = Offset(0, upward ? -(openHeight - widget.height) : 0);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => _close(refocus: true),
          ),
        ),
        CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          offset: offset,
          child: SizedBox(
            width: _anchorRect.width,
            child: FocusScope(
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onOverlayKey,
                child: Material(
                  color: Colors.transparent,
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('unroll-$_openCount'),
                    tween: Tween(begin: widget.height, end: openHeight),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    builder: (context, height, child) => Container(
                      key: const ValueKey('pote-unroll-dropdown-open'),
                      height: height,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        border: Border.all(
                          color: scheme.onSurface.withValues(alpha: 0.24),
                        ),
                        borderRadius: radius,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      // Coluna sempre na altura final, recortada
                      // pela animação: sem overflow nos
                      // primeiros quadros do desenrolar.
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          math.max(0, _radius - 1),
                        ),
                        child: OverflowBox(
                          alignment: Alignment.topCenter,
                          minHeight: openHeight - 2,
                          maxHeight: openHeight - 2,
                          child: child,
                        ),
                      ),
                    ),
                    child: Column(
                      children: [
                        // O topo é o botão fechado virado barra
                        // de procura (ou o rótulo, em lista curta).
                        SizedBox(
                          height: widget.height,
                          child: Row(
                            children: [
                              Expanded(
                                child: _searchable
                                    ? _searchField(context)
                                    : Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: PoteSpace.sm,
                                        ),
                                        child: Text(
                                          _label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                              ),
                              IconButton(
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(36, 36),
                                  padding: EdgeInsets.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(
                                  Icons.expand_less,
                                  size: PoteDock.icon,
                                ),
                                tooltip: 'Fechar lista',
                                onPressed: () => _close(refocus: true),
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          height: 1,
                          color: scheme.onSurface.withValues(alpha: 0.12),
                        ),
                        Expanded(
                          child: visible.isEmpty
                              ? Center(
                                  child: Text(
                                    'Nenhum item com esse nome.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                )
                              : ListView.builder(
                                  controller: _scrollController,
                                  padding: EdgeInsets.zero,
                                  itemExtent: 44,
                                  itemCount: visible.length,
                                  itemBuilder: (context, at) {
                                    final index = visible[at];
                                    final option = widget.options[index];
                                    final selected = _selected.contains(
                                      option.$1,
                                    );
                                    return InkWell(
                                      focusNode: _nodeFor(index),
                                      onTap: () => _pick(option.$1),
                                      focusColor: scheme.primary.withValues(
                                        alpha: 0.18,
                                      ),
                                      hoverColor: scheme.primary.withValues(
                                        alpha: 0.08,
                                      ),
                                      child: Container(
                                        color: selected
                                            ? scheme.primary.withValues(
                                                alpha: 0.14,
                                              )
                                            : null,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: PoteSpace.sm,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                option.$2,
                                                maxLines: 1,
                                                softWrap: false,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: selected
                                                      ? FontWeight.w600
                                                      : null,
                                                ),
                                              ),
                                            ),
                                            if (selected)
                                              Icon(
                                                Icons.check,
                                                size: PoteDock.icon,
                                                color: scheme.primary,
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(_radius);
    return CompositedTransformTarget(
      link: _link,
      child: Semantics(
        button: true,
        expanded: _open,
        label: _label,
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            focusNode: _anchorNode,
            onTap: _toggle,
            borderRadius: radius,
            focusColor: Colors.transparent,
            child: Container(
              height: widget.height,
              padding: const EdgeInsets.symmetric(horizontal: PoteSpace.sm),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh.withValues(alpha: 0.55),
                border: Border.all(
                  color: scheme.onSurface.withValues(alpha: 0.24),
                ),
                borderRadius: radius,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: scheme.onSurface),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: const Icon(Icons.expand_more, size: PoteDock.icon),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Amostras vivas do mural pra teste/golden. Não entra na
/// navegação do app; existe pra provar, num lugar só, que
/// botão, chip, card e painel seguem os mesmos tokens em
/// qualquer escala/tema.

/// Selo de classificação etária (ClassInd no BR, sistema
/// local nos demais países — conversão em age_rating.dart).
/// Quadrado de cantos levemente arredondados com a cor da
/// faixa, como o selo oficial: bate o olho e sabe a faixa,
/// sem ler a linha de metadados. Não é botão: sem foco, sem
/// toque; o significado vai no Semantics/tooltip de quem usa.
class PoteAgeRatingSeal extends StatelessWidget {
  const PoteAgeRatingSeal({super.key, required this.seal, this.size = 22});

  final AgeRatingSealData seal;

  /// Lado mínimo do selo; rótulo largo (PG-13, TV-MA, FSK 12)
  /// cresce na horizontal em vez de encolher a letra.
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('age-rating-seal'),
      constraints: BoxConstraints(minWidth: size, minHeight: size),
      padding: EdgeInsets.symmetric(horizontal: size * 0.18),
      decoration: BoxDecoration(
        color: Color(seal.background),
        borderRadius: BorderRadius.circular(size * 0.22),
        border: Border.all(color: Colors.black26, width: 1),
      ),
      alignment: Alignment.center,
      child: Text(
        seal.label,
        maxLines: 1,
        style: TextStyle(
          color: Color(seal.foreground),
          fontSize: size * 0.52,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}

class PoteDesignMural extends StatelessWidget {
  const PoteDesignMural({super.key, this.tv = false});
  final bool tv;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: PoteSpace.sm,
    runSpacing: PoteSpace.sm,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      PoteButton(label: 'Assistir', icon: Icons.play_arrow, onPressed: () {}),
      PoteButton(
        label: 'Fontes',
        icon: Icons.list,
        primary: false,
        onPressed: () {},
      ),
      PoteChoiceChip(
        label: 'Assistindo',
        icon: Icons.play_circle_outline,
        selected: true,
        tv: tv,
        onSelected: (_) {},
      ),
      PoteSelectableCard(
        selected: true,
        width: 132,
        minHeight: 96,
        semanticLabel: 'Preto AMOLED',
        onTap: () {},
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.dark_mode_outlined, size: 28),
            SizedBox(height: PoteSpace.xs),
            Text('Preto AMOLED', textAlign: TextAlign.center),
          ],
        ),
      ),
      SizedBox(
        width: 190,
        child: PoteUnrollDropdown<String>(
          value: 'all',
          options: const [('all', 'Todos'), ('action', 'Ação')],
          onChanged: (_) {},
        ),
      ),
      PoteAgeRatingSeal(seal: ageRatingSeal(age: 14, country: 'BR')!, size: 26),
      const PotePanel(child: Text('Painel')),
      // Topo de catálogo inteiro na amostra: mudar a peça
      // muda Descobrir e toda grade de mídia junto.
      SizedBox(
        width: 760,
        child: PoteCatalogTopBar(
          tv: tv,
          searchFieldBuilder: (context, metrics) => TextField(
            contextMenuBuilder: poteTextContextMenu(),
            decoration: PoteCatalogTopBar.searchDecoration(
              hintText: 'Filme, série ou anime...',
              metrics: metrics,
            ),
          ),
          typeOptions: [
            PoteCatalogTypeOption(
              label: 'Todos',
              selected: true,
              onSelected: () {},
            ),
            PoteCatalogTypeOption(
              label: 'Filmes',
              selected: false,
              onSelected: () {},
            ),
            PoteCatalogTypeOption(
              label: 'Séries',
              selected: false,
              onSelected: () {},
            ),
            PoteCatalogTypeOption(
              label: 'Anime',
              selected: false,
              onSelected: () {},
            ),
          ],
          onFilters: () {},
          activeFilters: [
            PoteCatalogActiveFilter(label: 'Nota 7+', onRemove: () {}),
          ],
          onClearActiveFilters: () {},
          counterText: '90 de 45002 títulos',
          actions: [
            IconButton(
              tooltip: 'Favoritar',
              icon: const Icon(Icons.star_border, size: PoteDock.icon),
              onPressed: () {},
            ),
          ],
        ),
      ),
    ],
  );
}

enum PoteButtonVariant { primary, tonal, secondary, text }

/// Botão padrão do app: uma ação principal por bloco,
/// secundário em vidro fingido de verdade (superfície +
/// borda, sem blur), tonal e texto pros demais degraus.
/// Raio, padding, altura visual (36 na TV, 40 fora dela)
/// e foco vêm do tema/geometria — a dock é a régua.
class PoteButton extends StatelessWidget {
  const PoteButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = true,
    this.variant,
    this.focusNode,
    this.autofocus = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;
  final PoteButtonVariant? variant;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final v =
        variant ??
        (primary ? PoteButtonVariant.primary : PoteButtonVariant.secondary);
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    // Sem estilo próprio: altura/padding/alvo vêm do tema
    // por aparelho (36 na TV, 40 fora dela).
    const style = ButtonStyle();
    switch (v) {
      case PoteButtonVariant.primary:
        return icon == null
            ? FilledButton(
                onPressed: onPressed,
                focusNode: focusNode,
                autofocus: autofocus,
                style: style,
                child: text,
              )
            : FilledButton.icon(
                onPressed: onPressed,
                focusNode: focusNode,
                autofocus: autofocus,
                style: style,
                icon: Icon(icon, size: PoteControlMetrics.icon),
                label: text,
              );
      case PoteButtonVariant.tonal:
        return icon == null
            ? FilledButton.tonal(
                onPressed: onPressed,
                focusNode: focusNode,
                autofocus: autofocus,
                style: style,
                child: text,
              )
            : FilledButton.tonalIcon(
                onPressed: onPressed,
                focusNode: focusNode,
                autofocus: autofocus,
                style: style,
                icon: Icon(icon, size: PoteControlMetrics.icon),
                label: text,
              );
      case PoteButtonVariant.text:
        return icon == null
            ? TextButton(
                onPressed: onPressed,
                focusNode: focusNode,
                autofocus: autofocus,
                style: style,
                child: text,
              )
            : TextButton.icon(
                onPressed: onPressed,
                focusNode: focusNode,
                autofocus: autofocus,
                style: style,
                icon: Icon(icon, size: PoteControlMetrics.icon),
                label: text,
              );
      case PoteButtonVariant.secondary:
        return FakeGlassSurface(
          radius: PoteRadius.button(context.geometry.radii),
          child: icon == null
              ? TextButton(
                  onPressed: onPressed,
                  focusNode: focusNode,
                  autofocus: autofocus,
                  style: style.copyWith(
                    foregroundColor: WidgetStatePropertyAll(
                      Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  child: text,
                )
              : TextButton.icon(
                  onPressed: onPressed,
                  focusNode: focusNode,
                  autofocus: autofocus,
                  style: style.copyWith(
                    foregroundColor: WidgetStatePropertyAll(
                      Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  icon: Icon(icon, size: PoteControlMetrics.icon),
                  label: text,
                ),
        );
    }
  }
}

/// Painel padrão (grupo de ajustes, caixa de rastreio):
/// vidro fingido forte + respiro interno único. Painel
/// flutuante grande continua no FrostedSurface (blur real
/// dentro do orçamento); painel dentro da página, não.
class PotePanel extends StatelessWidget {
  const PotePanel({
    super.key,
    required this.child,
    this.radius,
    this.padding = PoteSpace.panel,
  });

  final Widget child;

  /// Raio do painel; sem passar, `radii.panel` da
  /// geometria ativa (antes 24 fixo furava o preset).
  final BorderRadius? radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => FakeGlassSurface(
    strong: true,
    radius: radius ?? PoteRadius.panel(context.geometry.radii),
    child: Padding(padding: padding, child: child),
  );
}

/// Estado vazio/carregando/erro num molde só: ícone,
/// mensagem curta e ação opcional. Antes cada tela montava
/// o seu com tamanho de fonte e respiro próprios.
class PoteStateView extends StatelessWidget {
  const PoteStateView({
    super.key,
    required this.message,
    this.icon,
    this.loading = false,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final IconData? icon;
  final bool loading;
  final String? actionLabel;
  final VoidCallback? onAction;

  const PoteStateView.empty({super.key, required this.message, this.icon})
    : loading = false,
      actionLabel = null,
      onAction = null;

  const PoteStateView.loading({super.key, this.message = 'Carregando…'})
    : icon = null,
      loading = true,
      actionLabel = null,
      onAction = null;

  const PoteStateView.error({
    super.key,
    required this.message,
    this.actionLabel = 'Tentar de novo',
    this.onAction,
  }) : icon = Icons.error_outline,
       loading = false;

  // Carregando é spinner Material respirando leve (Leandro,
  // 25/12/2026, TV): os retângulos de esqueleto (pôster
  // vertical + banner horizontal) não diziam "carregando"
  // pra quem olha de longe. Um indicador só, barato pra TV
  // fraca, sem shader nem lista de placeholders.
  Widget _loadingIndicator(BuildContext context) =>
      const _PoteLoadingIndicator();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Center(
      child: Padding(
        padding: const EdgeInsets.all(PoteSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              Semantics(
                liveRegion: true,
                label: message,
                child: ExcludeSemantics(child: _loadingIndicator(context)),
              )
            else if (icon != null)
              Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: PoteSpace.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: PoteSpace.md),
              PoteButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
    // Fonte grande em caixa baixa: rola em vez de estourar
    // (validador acessibilidade, 400 com escala máxima).
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) return content;
        return SingleChildScrollView(
          // Estado dentro de página/painel que já rola não
          // pode disputar o PrimaryScrollController.
          primary: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: content,
          ),
        );
      },
    );
  }
}

/// Spinner de carregamento com respiro leve: escala
/// 0,92↔1,0 devagar sobre o CircularProgressIndicator do
/// Material. Com animações desligadas (sistema/modo
/// desempenho), fica só o spinner padrão, sem controlador
/// extra gastando quadro na TV fraca.
class _PoteLoadingIndicator extends StatefulWidget {
  const _PoteLoadingIndicator();

  @override
  State<_PoteLoadingIndicator> createState() => _PoteLoadingIndicatorState();
}

class _PoteLoadingIndicatorState extends State<_PoteLoadingIndicator>
    with SingleTickerProviderStateMixin {
  AnimationController? _pulse;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate && _pulse == null) {
      _pulse = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 900),
      )..repeat(reverse: true);
    } else if (!animate && _pulse != null) {
      _pulse!.dispose();
      _pulse = null;
    }
  }

  @override
  void dispose() {
    _pulse?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spinner = SizedBox(
      width: 40,
      height: 40,
      child: CircularProgressIndicator(
        strokeWidth: 3.5,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
    final pulse = _pulse;
    if (pulse == null) return spinner;
    return AnimatedBuilder(
      animation: pulse,
      builder: (context, child) => Transform.scale(
        scale: 0.92 + 0.08 * Curves.easeInOut.transform(pulse.value),
        child: child,
      ),
      child: spinner,
    );
  }
}
