import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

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

/// Barra busca + filtros numa linha só (molde Descobrir/
/// PaginaDeConteudo): o campo ocupa o espaço, o botão de
/// filtros fica ao lado com badge de ativos. O campo em si
/// vem de quem chama (TvTextField preserva o foco da TV);
/// aqui só o arranjo e o respiro são padronizados.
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

  double effectiveRadius(Size size) =>
      radius.clamp(0.0, size.shortestSide / 2);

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
    this.showFocus = true,
    this.showFocusListenable,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final FocusNode? focusNode;
  final IconData? icon;
  final double fontSize;
  final bool tv;
  final bool showFocus;
  final ValueListenable<bool>? showFocusListenable;

  @override
  Widget build(BuildContext context) {
    final radius = context.geometry.radii.chip;
    return SizedBox(
      height: tv ? PoteSpace.controlHeight : PoteSpace.visualControlHeight,
      child: Align(
        widthFactor: 1,
        alignment: Alignment.center,
        child: _PoteFocusObserver(
          showFocus: showFocus,
          showFocusListenable: showFocusListenable,
          builder: (context, lit) => PoteExactFocus(
            lit: lit,
            radius: radius,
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

/// Amostras vivas do mural pra teste/golden. Não entra na
/// navegação do app; existe pra provar, num lugar só, que
/// botão, chip, card e painel seguem os mesmos tokens em
/// qualquer escala/tema.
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
      const PotePanel(child: Text('Painel')),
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
