import 'dart:convert';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'age_rating.dart';
import 'app_version.dart';
import 'device.dart';
import 'extensions.dart';
import 'languages.dart';
import 'memory_house.dart';
import 'privacy.dart';
import 'ram_brain.dart';
import 'settings/design_system.dart';

export 'settings/design_system.dart'
    show GeometryPreset, GeometryPresetX, PoteAlpha;
import 'system_colors.dart';

/// Layout forçado ou automático pela largura da janela.
enum LayoutMode { auto, pc, phone, tv }

/// Modalidade que manda no anel de foco (Leandro,
/// 27/12/2026): oculto por padrão em TODOS os aparelhos;
/// tecla de navegação/controle mostra, toque/mouse apagam
/// na hora e, sem tecla nova, ele some sozinho depois de
/// [focusRingTimeout]. Foco continua existindo por baixo —
/// só a pintura some.
final focusRingKeyboardNotifier = ValueNotifier<bool>(false);

/// Tempo do anel visível após a última tecla de navegação.
const focusRingTimeout = Duration(seconds: 5);

/// Teclas que contam como navegação por controle/teclado.
/// Digitar texto não entra: quem está editando já tem caret
/// e borda do campo, e letra não pode acender anel em botão.
final focusRingNavigationKeys = <LogicalKeyboardKey>{
  LogicalKeyboardKey.tab,
  LogicalKeyboardKey.arrowUp,
  LogicalKeyboardKey.arrowDown,
  LogicalKeyboardKey.arrowLeft,
  LogicalKeyboardKey.arrowRight,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.numpadEnter,
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.space,
  LogicalKeyboardKey.escape,
  LogicalKeyboardKey.goBack,
  LogicalKeyboardKey.home,
  LogicalKeyboardKey.end,
  LogicalKeyboardKey.pageUp,
  LogicalKeyboardKey.pageDown,
  LogicalKeyboardKey.gameButtonA,
  LogicalKeyboardKey.gameButtonB,
  LogicalKeyboardKey.contextMenu,
};

/// Onde mora a navegação principal nos layouts largos — PC e
/// TV (Leandro, 16 e 17/12/2026): coluna estreita à esquerda
/// ou cabeçalho horizontal no topo. Celular mantém a barra
/// inferior.
enum NavPlacement { left, right, top, bottom }

/// Sem escolha salva, a navegação nasce horizontal no topo
/// (Leandro, 21/12/2026); 'side' antigo = coluna à esquerda.
NavPlacement parseNavPlacement(String? saved) => switch (saved) {
  'side' || 'left' => NavPlacement.left,
  'right' => NavPlacement.right,
  'bottom' => NavPlacement.bottom,
  _ => NavPlacement.top,
};

/// Ilha flutuante solta do fundo ou barra fixada ocupando
/// a tela de ponta a ponta (Leandro, 24/12/2026).
enum NavStyle { island, fixed }

NavStyle parseNavStyle(String? saved) =>
    saved == 'fixed' ? NavStyle.fixed : NavStyle.island;

/// Sempre visível ou auto-oculta poucos segundos depois que
/// o foco sai dela; navegar de volta pra ela reaparece.
enum NavVisibility { always, autoHide }

NavVisibility parseNavVisibility(String? saved) =>
    saved == 'autoHide' ? NavVisibility.autoHide : NavVisibility.always;

/// Orientação do player no celular (Leandro, 20/12/2026):
/// horizontal fixo é o padrão; automático acompanha o aparelho.
enum PlayerOrientation { landscape, auto }

extension PlayerOrientationX on PlayerOrientation {
  String get label => switch (this) {
    PlayerOrientation.landscape => 'Horizontal fixo',
    PlayerOrientation.auto => 'Automático',
  };
}

extension NavPlacementX on NavPlacement {
  String get label => switch (this) {
    NavPlacement.left => 'Esquerda',
    NavPlacement.right => 'Direita',
    NavPlacement.top => 'Topo',
    NavPlacement.bottom => 'Inferior',
  };
  bool get horizontal =>
      this == NavPlacement.top || this == NavPlacement.bottom;
}

extension NavStyleX on NavStyle {
  String get label => switch (this) {
    NavStyle.island => 'Ilha flutuante',
    NavStyle.fixed => 'Fixada na tela',
  };
}

extension NavVisibilityX on NavVisibility {
  String get label => switch (this) {
    NavVisibility.always => 'Sempre visível',
    NavVisibility.autoHide => 'Auto-ocultar',
  };
}

/// Abas principais que cada perfil pode mostrar/esconder.
/// Configurações NÃO entra aqui de propósito: é sempre visível
/// (índice 6 no shell), senão esconder aba trancaria a pessoa
/// fora do lugar onde desfaz a escolha. Os índices 0–5 batem
/// com `shellDestinations` do main.dart.
enum AppTab { inicio, descobrir, lista, calendario, canais, historico }

/// Estilo de visualização da aba Canais (Leandro, 18/12/2026),
/// estilo gerenciador de arquivos: lista com EPG, grade de
/// quadradinhos (boa sem EPG) ou lista compacta em cascata.
enum ChannelsViewMode { list, grid, compact }

/// Modelo de card (0.1.4, renomeado 0.1.7): card confortável
/// (título embaixo, padrão desde o início), card compacto
/// (título dentro da capa, economiza espaço) ou lista
/// detalhada (linhas com capa maior e informações). Vale pra
/// TODAS as telas com card: Home, Descobrir, Minha Lista e
/// páginas de conteúdo — não é mais só da grade.
enum ContentViewMode { confortavel, compacta, lista }

extension ContentViewModeLabel on ContentViewMode {
  String get label => switch (this) {
    ContentViewMode.confortavel => 'Card confortável',
    ContentViewMode.compacta => 'Card compacto',
    ContentViewMode.lista => 'Lista detalhada',
  };
}

extension ChannelsViewModeX on ChannelsViewMode {
  String get label => switch (this) {
    ChannelsViewMode.list => 'Lista com grade (EPG)',
    ChannelsViewMode.grid => 'Grade de canais',
    ChannelsViewMode.compact => 'Lista compacta',
  };
}

extension AppTabX on AppTab {
  String get label => switch (this) {
    AppTab.inicio => 'Início',
    AppTab.descobrir => 'Descobrir',
    AppTab.lista => 'Minha Lista',
    AppTab.calendario => 'Meu calendário',
    AppTab.canais => 'Canais',
    AppTab.historico => 'Atividade',
  };

  /// Índice no shell (Configurações é sempre o 6).
  int get shellIndex => index;
}

/// Sanitiza uma lista qualquer de nomes de aba: só nomes
/// conhecidos, sem repetir — e nunca vazia (tudo inválido ou
/// vazio = todas visíveis; esconder todas não é permitido).
Set<AppTab> sanitizeVisibleTabs(Iterable<Object?> raw) {
  final tabs = <AppTab>{
    for (final e in raw)
      for (final t in AppTab.values)
        if (e == t.name) t,
  };
  return tabs.isEmpty ? {...AppTab.values} : tabs;
}

/// Áudio/legenda lembrados de uma série (por perfil): idioma e
/// título da faixa escolhida na mão. Título importa porque a
/// mesma série pode ter duas faixas do mesmo idioma (ex.:
/// "Português" e "Português (dublado)") e só o idioma não
/// desambigua. [subtitleOff] = legenda desligada de propósito.
class SeriesTrackPreference {
  const SeriesTrackPreference({
    this.audioLanguage,
    this.audioTitle,
    this.subtitleLanguage,
    this.subtitleTitle,
    this.subtitleOff = false,
  });

  final String? audioLanguage;
  final String? audioTitle;
  final String? subtitleLanguage;
  final String? subtitleTitle;
  final bool subtitleOff;

  bool get isEmpty =>
      audioLanguage == null &&
      audioTitle == null &&
      subtitleLanguage == null &&
      subtitleTitle == null &&
      !subtitleOff;

  Map<String, dynamic> toJson() => {
    if (audioLanguage != null) 'audioLanguage': audioLanguage,
    if (audioTitle != null) 'audioTitle': audioTitle,
    if (subtitleLanguage != null) 'subtitleLanguage': subtitleLanguage,
    if (subtitleTitle != null) 'subtitleTitle': subtitleTitle,
    if (subtitleOff) 'subtitleOff': true,
  };

  /// Leitura defensiva (arquivo importado/editado na mão):
  /// campo de tipo errado ou gigante é descartado, não quebra.
  static SeriesTrackPreference? fromJson(Object? raw) {
    if (raw is! Map) return null;
    String? lang(Object? v) {
      if (v is! String) return null;
      final code = v.trim().toLowerCase();
      if (code.isEmpty || code.length > 12) return null;
      return languageByCode(code)?.code ??
          (RegExp(r'^[a-z]{2,3}(-[a-z]{2})?$').hasMatch(code) ? code : null);
    }

    String? title(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t.substring(0, t.length.clamp(0, 120));
    }

    final pref = SeriesTrackPreference(
      audioLanguage: lang(raw['audioLanguage']),
      audioTitle: title(raw['audioTitle']),
      subtitleLanguage: lang(raw['subtitleLanguage']),
      subtitleTitle: title(raw['subtitleTitle']),
      subtitleOff: raw['subtitleOff'] == true,
    );
    return pref.isEmpty ? null : pref;
  }
}

/// Índice da faixa que casa com a preferência lembrada, ou -1.
/// Título exato (sem caixa/espaço) ganha do idioma sozinho;
/// idioma casa pelos aliases (pt = por = pob...). Função pura
/// pro player usar sem conhecer o store.
int pickRememberedTrackIndex(
  List<({String? language, String? title})> tracks, {
  String? language,
  String? title,
}) {
  String norm(String? s) => (s ?? '').trim().toLowerCase();
  bool langMatches(String? trackLang) {
    if (language == null) return true;
    final wanted = languageByCode(language);
    final t = norm(trackLang);
    if (t.isEmpty) return false;
    return wanted != null ? wanted.aliases.contains(t) : t == norm(language);
  }

  final wantedTitle = norm(title);
  if (wantedTitle.isNotEmpty) {
    for (var i = 0; i < tracks.length; i++) {
      if (norm(tracks[i].title) == wantedTitle &&
          langMatches(tracks[i].language)) {
        return i;
      }
    }
    // Título sumiu (outra fonte): cai pro idioma abaixo.
  }
  if (language != null) {
    for (var i = 0; i < tracks.length; i++) {
      if (langMatches(tracks[i].language)) return i;
    }
  }
  return -1;
}

/// Qualidade de reprodução: automática (equilíbrio), alta (escala
/// caprichada) ou leve (pra hardware fraco não travar).
enum VideoQuality { auto, alta, leve }

/// Decodificador: placa de vídeo (seguro/automático) ou processador.
enum DecoderMode { gpuSafe, gpuAuto, cpu }

/// Pular abertura/encerramento: automático, só botão ou desligado.
enum SkipMode { auto, button, off }

/// Ao reabrir algo já começado (Leandro, 17/12/2026): perguntar
/// dentro do player, continuar direto ou começar do início.
/// Só vale com "Continuar de onde parou" ligado e progresso real.
enum ResumeAskMode { ask, alwaysResume, alwaysRestart }

extension ResumeAskModeX on ResumeAskMode {
  String get label => switch (this) {
    ResumeAskMode.ask => 'Perguntar sempre',
    ResumeAskMode.alwaysResume => 'Continuar automaticamente',
    ResumeAskMode.alwaysRestart => 'Começar do início',
  };
}

/// Limiar de "assistido": porcentagem assistida OU minutos
/// restantes (o que vier primeiro), padrão 90% como era fixo.
/// Função pura pro player e pros testes.
bool reachedWatchedThreshold({
  required Duration position,
  required Duration duration,
  required int percent,
  required int remainingMinutes,
}) {
  if (duration <= Duration.zero || position <= Duration.zero) return false;
  final pct = percent.clamp(50, 100);
  if (position.inMilliseconds >= duration.inMilliseconds * pct / 100) {
    return true;
  }
  if (remainingMinutes > 0 &&
      duration - position <= Duration(minutes: remainingMinutes)) {
    return true;
  }
  return false;
}

/// Idioma de exibição dos títulos: 'device' (idioma do
/// aparelho, padrão), código de idioma ('pt', 'en'...),
/// 'romaji' (só anime: título romanizado do Simkl) ou
/// 'original' (nome original da obra).
bool isValidTitleLanguage(String? v) =>
    v == 'device' ||
    v == 'romaji' ||
    v == 'original' ||
    (v != null && languageByCode(v) != null);

/// Motor de reprodução: interno (libmpv embutido, padrão), MPV ou
/// VLC do sistema, ou player do aparelho (Android). Externo abre
/// em janela própria — embutir MPV/VLC na janela do Flutter no
/// Linux não é viável de forma simples; em troca, a fluidez é a
/// do programa maduro dele.
enum PlayerEngine { internal, mpvSystem, vlc, device }

/// Motor interno: Automático usa Media3/ExoPlayer no Android TV
/// (Surface nativa, sem cópia de frame pela textura do Flutter) e
/// libmpv nas outras plataformas; erro do Media3 cai pro libmpv na
/// mesma fonte/posição. Media3/libmpv forçam o caminho interno
/// quando a plataforma suporta (Media3 só existe no Android).
enum InternalPlayerEngineMode { auto, media3, libmpv }

extension InternalPlayerEngineModeX on InternalPlayerEngineMode {
  String get label => switch (this) {
    InternalPlayerEngineMode.auto => 'Automático',
    InternalPlayerEngineMode.media3 => 'Media3',
    InternalPlayerEngineMode.libmpv => 'libmpv',
  };
}

/// Torrent/P2P: suporte LIGADO de fábrica (Leandro,
/// 25/12/2026), mas só sob demanda. Nenhum motor nasce ou
/// fica residente: ele só é criado quando a pessoa escolhe
/// uma fonte P2P na mão e morre ao fechar/trocar a fonte.
/// Assistir automático, fallback e próximo episódio nunca
/// escolhem P2P sozinhos. Modo desligado existe pra quem
/// não quer P2P (Leandro, 25/12/2026: prefere painel com
/// configuração a mais que faltando), mas o padrão é
/// ligado neste aparelho. Perfil infantil nunca usa P2P.
enum TorrentMode { off, debrid, server, local }

extension TorrentModeX on TorrentMode {
  String get label => switch (this) {
    TorrentMode.off => 'Desligado',
    TorrentMode.debrid => 'Debrid (HTTP leve)',
    TorrentMode.server => 'Servidor na rede',
    TorrentMode.local => 'Neste aparelho',
  };
}

/// Debrid com a chave do PRÓPRIO usuário — nenhuma chave
/// embutida no app. O serviço baixa o torrent e devolve
/// HTTP comum: a TV fraca só toca o vídeo, sem motor P2P.
enum DebridProvider { realDebrid, allDebrid, torBox, premiumize }

extension DebridProviderX on DebridProvider {
  String get label => switch (this) {
    DebridProvider.realDebrid => 'Real-Debrid',
    DebridProvider.allDebrid => 'AllDebrid',
    DebridProvider.torBox => 'TorBox',
    DebridProvider.premiumize => 'Premiumize',
  };
}

class Palette {
  const Palette(this.id, this.name, this.seed, {this.darkBg, this.lightBg});
  final String id;
  final String name;
  final Color seed;
  final Color? darkBg;
  final Color? lightBg;
}

/// Verde padrão + paletas nomeadas (cores de destaque oficiais de cada tema).
const palettes = <Palette>[
  Palette(
    'verde',
    'Verde PotePlay',
    Color(0xFF7FB069),
    darkBg: Color(0xFF0B0E0C),
  ),
  // Seed real vem de SystemColors (arquivo Noctalia/pywal ou
  // pacote dynamic_system_colors); verde é só reserva.
  Palette('sistema', 'Sistema', Color(0xFF2ECC71)),
  Palette('dracula', 'Dracula', Color(0xFFBD93F9), darkBg: Color(0xFF282A36)),
  Palette(
    'catppuccin',
    'Catppuccin',
    Color(0xFFCBA6F7),
    darkBg: Color(0xFF1E1E2E),
    lightBg: Color(0xFFEFF1F5),
  ),
  Palette(
    'tokyonight',
    'Tokyo Night',
    Color(0xFF7AA2F7),
    darkBg: Color(0xFF1A1B26),
  ),
  Palette(
    'gruvbox',
    'Gruvbox',
    Color(0xFFB8BB26),
    darkBg: Color(0xFF282828),
    lightBg: Color(0xFFFBF1C7),
  ),
  Palette(
    'nord',
    'Nord',
    Color(0xFF88C0D0),
    darkBg: Color(0xFF2E3440),
    lightBg: Color(0xFFECEFF4),
  ),
  Palette(
    'rosepine',
    'Rosé Pine',
    Color(0xFFEBBCBA),
    darkBg: Color(0xFF191724),
    lightBg: Color(0xFFFAF4ED),
  ),
  Palette(
    'everforest',
    'Everforest',
    Color(0xFFA7C080),
    darkBg: Color(0xFF2D353B),
    lightBg: Color(0xFFFDF6E3),
  ),
  Palette(
    'solarized',
    'Solarized',
    Color(0xFF268BD2),
    darkBg: Color(0xFF002B36),
    lightBg: Color(0xFFFDF6E3),
  ),
];

/// Tokens semânticos do tema ativo (0.2): fade, fundos,
/// bordas, botões e pills leem daqui em vez de cor fixa.
/// AMOLED = preto puro; escuro suave = fundo da paleta;
/// claro = scrim leve com texto escuro (WCAG nos heróis).
class PoteThemeTokens extends ThemeExtension<PoteThemeTokens> {
  const PoteThemeTokens({
    required this.page,
    required this.raised,
    required this.border,
    required this.accent,
    required this.accentContainer,
    required this.onAccent,
    required this.onAccentContainer,
    required this.scrim,
    required this.onScrim,
    required this.onScrimMuted,
    required this.shadow,
    required this.fadeStartAlpha,
    required this.fadeMidAlpha,
    required this.glass,
    required this.glassStrong,
    required this.glassBorder,
    required this.glassFallback,
    required this.glassBlur,
  });
  final Color page;
  final Color raised;
  final Color border;
  final Color accent;
  final Color accentContainer;
  final Color onAccent;
  final Color onAccentContainer;
  final Color scrim;
  final Color onScrim;
  final Color onScrimMuted;
  final Color shadow;
  final double fadeStartAlpha;
  final double fadeMidAlpha;

  /// Vidro fosco (23/12/2026): superfície translúcida +
  /// borda fina sobre BackdropFilter; fallback é a mesma
  /// superfície quase opaca, sem blur (TV fraca/desempenho).
  final Color glass;
  final Color glassStrong;
  final Color glassBorder;
  final Color glassFallback;
  final double glassBlur;

  factory PoteThemeTokens.fromScheme(
    ColorScheme scheme, {
    required Color page,
    required bool dark,
  }) => PoteThemeTokens(
    page: page,
    raised: scheme.surfaceContainerHigh,
    border: scheme.outlineVariant,
    accent: scheme.primary,
    accentContainer: scheme.primaryContainer,
    onAccent: scheme.onPrimary,
    onAccentContainer: scheme.onPrimaryContainer,
    // Sobre imagem: escuro usa scrim preto/texto branco;
    // claro usa scrim leve/texto do tema, sem faixa preta.
    scrim: dark ? Colors.black : Colors.white,
    onScrim: dark ? Colors.white : scheme.onSurface,
    onScrimMuted: dark
        ? Colors.white.withValues(alpha: 0.78)
        : scheme.onSurfaceVariant,
    shadow: dark ? Colors.black : scheme.shadow,
    fadeStartAlpha: dark ? 0.40 : 0.18,
    fadeMidAlpha: dark ? 0.70 : 0.58,
    glass: (dark ? scheme.surfaceContainerHigh : Colors.white).withValues(
      alpha: PoteAlpha.glass,
    ),
    glassStrong: (dark ? scheme.surfaceContainerHigh : Colors.white).withValues(
      alpha: PoteAlpha.glassStrong,
    ),
    glassBorder: (dark ? Colors.white : scheme.onSurface).withValues(
      alpha: PoteAlpha.border,
    ),
    glassFallback: scheme.surfaceContainerHigh.withValues(
      alpha: PoteAlpha.opaque,
    ),
    glassBlur: PoteBlur.sigma,
  );

  @override
  PoteThemeTokens copyWith({
    Color? page,
    Color? raised,
    Color? border,
    Color? accent,
    Color? accentContainer,
    Color? onAccent,
    Color? onAccentContainer,
    Color? scrim,
    Color? onScrim,
    Color? onScrimMuted,
    Color? shadow,
    double? fadeStartAlpha,
    double? fadeMidAlpha,
    Color? glass,
    Color? glassStrong,
    Color? glassBorder,
    Color? glassFallback,
    double? glassBlur,
  }) => PoteThemeTokens(
    page: page ?? this.page,
    raised: raised ?? this.raised,
    border: border ?? this.border,
    accent: accent ?? this.accent,
    accentContainer: accentContainer ?? this.accentContainer,
    onAccent: onAccent ?? this.onAccent,
    onAccentContainer: onAccentContainer ?? this.onAccentContainer,
    scrim: scrim ?? this.scrim,
    onScrim: onScrim ?? this.onScrim,
    onScrimMuted: onScrimMuted ?? this.onScrimMuted,
    shadow: shadow ?? this.shadow,
    fadeStartAlpha: fadeStartAlpha ?? this.fadeStartAlpha,
    fadeMidAlpha: fadeMidAlpha ?? this.fadeMidAlpha,
    glass: glass ?? this.glass,
    glassStrong: glassStrong ?? this.glassStrong,
    glassBorder: glassBorder ?? this.glassBorder,
    glassFallback: glassFallback ?? this.glassFallback,
    glassBlur: glassBlur ?? this.glassBlur,
  );

  @override
  PoteThemeTokens lerp(PoteThemeTokens? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    double d(double a, double b) => a + (b - a) * t;
    return PoteThemeTokens(
      page: c(page, other.page),
      raised: c(raised, other.raised),
      border: c(border, other.border),
      accent: c(accent, other.accent),
      accentContainer: c(accentContainer, other.accentContainer),
      onAccent: c(onAccent, other.onAccent),
      onAccentContainer: c(onAccentContainer, other.onAccentContainer),
      scrim: c(scrim, other.scrim),
      onScrim: c(onScrim, other.onScrim),
      onScrimMuted: c(onScrimMuted, other.onScrimMuted),
      shadow: c(shadow, other.shadow),
      fadeStartAlpha: d(fadeStartAlpha, other.fadeStartAlpha),
      fadeMidAlpha: d(fadeMidAlpha, other.fadeMidAlpha),
      glass: c(glass, other.glass),
      glassStrong: c(glassStrong, other.glassStrong),
      glassBorder: c(glassBorder, other.glassBorder),
      glassFallback: c(glassFallback, other.glassFallback),
      glassBlur: d(glassBlur, other.glassBlur),
    );
  }
}

extension PoteThemeTokensX on BuildContext {
  PoteThemeTokens get tokens {
    final theme = Theme.of(this);
    return theme.extension<PoteThemeTokens>() ??
        PoteThemeTokens.fromScheme(
          theme.colorScheme,
          page: theme.scaffoldBackgroundColor,
          dark: theme.brightness == Brightness.dark,
        );
  }
}

/// Configurações do app, persistidas localmente e aplicadas na hora.
class AppSettings extends ChangeNotifier {
  /// Prefixo das chaves do perfil ativo ('' = perfil padrão, legado).
  String keyPrefix = '';

  ThemeMode themeMode = ThemeMode.dark;
  String paletteId = 'verde';

  /// Preto AMOLED no modo escuro: fundo preto puro (pixel apagado),
  /// a paleta continua mandando só nos destaques/ícones. Desligado,
  /// valem os tons de fundo da paleta escolhida.
  bool amoledBlack = false;
  GeometryPreset geometry = GeometryPreset.redondo;
  double fontScale = 1.0; // tamanho do texto
  double uiScale = 1.0; // escala da interface
  LayoutMode layout = LayoutMode.auto;

  /// Aparelho é Android TV (detectado na abertura pelo canal
  /// nativo): layout Automático numa TV é layout de TV, não
  /// de PC — sem isso a TCL caía no modo PC (setas de
  /// carrossel, foco fraco, login no navegador).
  static bool deviceIsTv = false;
  static int deviceTotalMemoryMb = 0;
  static int deviceAvailableMemoryMb = 0;
  static bool deviceLowMemory = false;
  static bool deviceLowRam = false;

  /// Capacidade real de mídia (decoder/HDR) lida na abertura:
  /// teto de qualidade e tecnologia da fila automática e das
  /// opções. Desconhecida não corta nada.
  static DeviceCapabilities deviceCapabilities = const DeviceCapabilities();

  /// Capacidade real: TV fraca é RAM total pequena/lowRam
  /// (TCL 917 MB), não qualquer TV. Desconhecido não condena.
  static bool get weakTv =>
      deviceIsTv &&
      (deviceLowRam ||
          (deviceTotalMemoryMb > 0 && deviceTotalMemoryMb <= 1280));

  /// Aparelho fraco em qualquer formato (celular lowRam/2 GB
  /// incluso): buffer, vidro e ticker seguem a capacidade,
  /// não só o fato de ser TV.
  static bool get weakDevice =>
      deviceLowRam || (deviceTotalMemoryMb > 0 && deviceTotalMemoryMb <= 2048);

  /// Recomendação do seletor Normal/Econômico na tela
  /// principal das Configurações (Leandro, 26/12/2026):
  /// aparelho com menos de 1 GB de RAM medida (ou lowRam
  /// declarado) recebe a recomendação do Econômico.
  /// Desconhecido não recomenda nada.
  static bool get economyRecommended =>
      deviceLowRam || (deviceTotalMemoryMb > 0 && deviceTotalMemoryMb < 1024);

  /// Livre apertado agora (liberar cache/preferir leve);
  /// com folga, gerencia sem cortar nada.
  static bool get memoryTight =>
      deviceLowMemory ||
      (deviceAvailableMemoryMb > 0 && deviceAvailableMemoryMb < 180);

  /// Layout que vale de verdade: Automático + TV = TV.
  LayoutMode get effectiveLayout =>
      layout == LayoutMode.auto && deviceIsTv ? LayoutMode.tv : layout;

  bool get isTvLayout => effectiveLayout == LayoutMode.tv;

  /// Anel/preenchimento de foco pode pintar agora?
  /// Oculto por padrão em todo aparelho; só a janela após
  /// tecla de navegação/controle pinta (modalidade e
  /// timeout em [focusRingKeyboardNotifier], rastreados
  /// na raiz). Layout automático no celular/PC NÃO é TV —
  /// era ele que deixava o anel vazar fora da TV.
  bool get showFocusRing => focusRingKeyboardNotifier.value;

  /// Escala de ELEMENTOS do celular: janela lógica
  /// intacta, texto/controles/ilha multiplicados. PC e TV
  /// seguem na densidade de viewport (janela lógica muda
  /// e tudo acompanha); no celular a densidade só
  /// rearranjava a tela e a proporção dos elementos não
  /// mudava como o Leandro pediu (25/12/2026).
  double elementScaleForWidth(double width) {
    if (isTvLayout || effectiveLayout == LayoutMode.pc) return 1;
    if (effectiveLayout == LayoutMode.phone || width < 720) {
      return PoteType.clampUiScale(uiScale);
    }
    return 1;
  }

  /// Posição da barra de navegação no PC e na TV (coluna ou cabeçalho).
  NavPlacement navPlacement = NavPlacement.top;
  NavStyle navStyle = NavStyle.island;
  NavVisibility navVisibility = NavVisibility.always;

  /// Segundos até auto-ocultar depois que o foco sai (3–5).
  int navAutoHideSeconds = 4;

  /// Abas visíveis deste perfil (Configurações sempre visível,
  /// fora do conjunto). Nunca vazio — ver [sanitizeVisibleTabs].
  Set<AppTab> visibleTabs = {...AppTab.values};

  /// Áudio/legenda lembrados por série, chave = id estável da
  /// série (quem chama decide, ex.: 'simkl:123' ou título).
  /// Ordem de inserção = uso mais recente por último (LRU com
  /// teto [maxSeriesTrackPrefs], pra TV fraca não acumular).
  final Map<String, SeriesTrackPreference> _seriesTracks = {};
  static const maxSeriesTrackPrefs = 200;

  /// Busca de fontes: simultânea com concorrência limitada
  /// (padrão) ou uma por vez. Simultânea nunca é "todas de
  /// uma vez": [sourceSearchConcurrency] é o teto escolhido
  /// e o aparelho/RAM podem baixar esse teto (ver
  /// [effectiveSourceSearchConcurrency]).
  SourceSearchMode sourceMode = SourceSearchMode.simultaneous;

  /// Quantas extensões perguntar ao mesmo tempo na busca
  /// simultânea (2–8, padrão 4). Aparelho fraco/econômico
  /// segura em lotes pequenos (2) e RAM apertada cai pra 1,
  /// sem apagar a escolha salva.
  int sourceSearchConcurrency = 4;

  /// Botões Assistir/Fontes sem extensão de fontes instalada:
  /// automático (padrão) oculta; sempre visível mantém.
  bool alwaysShowSourceButtons = false;

  /// Selos na capa, cada um ligável (Leandro, 19/12/2026):
  /// biblioteca, fonte (Simkl/TMDB/extensão) e lançamento/
  /// episódio novo embaixo dentro da capa.
  bool showLibraryBadge = true;
  bool showSourceBadge = true;
  bool showReleaseBadge = true;
  bool showAgeRatingBadge = true;

  /// Gestos/atalhos do player, cada um ligável (Leandro,
  /// 19/12/2026, modelo VLC mobile): brilho esquerda, volume
  /// direita, arrastar horizontal seek, duplo toque, teclado
  /// PC e atalhos de controle TV.
  bool gestureBrightness = true;
  bool gestureVolume = true;
  bool gestureSeek = true;
  bool gestureDoubleTap = true;
  bool keyboardShortcutsEnabled = true;
  bool remoteShortcutsEnabled = true;

  /// Volume do player pareado com o do aparelho (Android
  /// celular/TV, Leandro 20/12/2026): slider/gesto/botões
  /// físicos mexem no mesmo volume. Nasce ligado; no PC o
  /// volume segue separado e a opção nem aparece.
  bool pairVolumeWithDevice = true;

  /// Próximo episódio: card com contagem nos últimos 15s e
  /// pulo automático no fim; pré-busca das fontes em segundo
  /// plano (modo econômico desliga a pré-busca).
  bool nextEpisodeAutoplay = true;

  /// Cartazes visíveis editáveis: colunas celular/TV e
  /// linhas TV (padrão TV 7 colunas × 2 linhas: cards
  /// menores, Leandro gostou testando em 21/12/2026).
  int posterColumnsPhone = 3;
  int posterColumnsTv = 7;
  int posterRowsTv = 2;
  bool prefetchNextEpisode = true;
  bool get effectivePrefetchNextEpisode =>
      prefetchNextEpisode &&
      !networkEconomyMode &&
      !performanceMode &&
      !memoryTight &&
      (ramBrain.plan?.prefetch ?? true);

  /// Orientação do player no celular: horizontal fixo padrão.
  PlayerOrientation playerOrientation = PlayerOrientation.landscape;

  /// Voltar na Home fecha o app (depois de subir a
  /// hierarquia até ela). Desligado, voltar na Home só foca
  /// a navegação e nunca fecha.
  bool closeOnBackAtHome = true;

  /// Assistir automático, em qualquer aparelho: clique
  /// esquerdo/toque/OK num episódio e o botão
  /// Assistir/Continuar do Detalhe buscam a fonte pelas
  /// configurações (modo/qualidade/prioridade) e reproduzem
  /// direto. Desligado, os dois abrem a folha de Fontes.
  bool autoPlayEpisode = true;

  /// Sombras suaves nos cartões/botões (0.1.4): separam os
  /// itens do fundo em qualquer tema. Desligável.
  bool cardShadows = true;

  /// Modelo de card de todas as telas (0.1.4/0.1.7).
  ContentViewMode contentViewMode = ContentViewMode.confortavel;

  /// Card compacto: título dentro da capa, sem bloco de
  /// título embaixo (só a linha de ano/tipo/nota).
  bool get compactCard => contentViewMode == ContentViewMode.compacta;

  /// Celular: tocar episódio abre menu (assistir/fontes/
  /// marcar) em vez de reproduzir direto (0.1.4).
  bool episodeTapOpensMenu = false;

  /// Normalização de volume no player (0.1.4): equilibra
  /// diálogo baixo e explosão alta. Desligada padrão.
  bool volumeNormalization = false;
  bool get effectiveVolumeNormalization =>
      volumeNormalization && !performanceMode;

  /// Qualidades salvas pela pessoa (cada uma liga/desliga
  /// sozinha). A preferência NÃO é apagada pelo teto do
  /// aparelho: com opções avançadas desligadas vale
  /// [effectiveAllowedQualities]; ligando o avançado, a
  /// pessoa pode liberar qualidade maior na mão.
  Set<SourceQuality> allowedQualities = {...SourceQuality.values};

  /// Teto padrão da fonte: tela/decoder do aparelho, com a
  /// exceção da TV cuja UI nasce em 720p mas cujo decoder de
  /// hardware aguenta 1080p (ver DeviceCapabilities). Zero =
  /// sem leitura, sem teto presumido.
  int get deviceResolutionCeilingHeight =>
      deviceCapabilities.sourceCeilingHeight(tv: deviceIsTv);

  /// Qualidade acima do aparelho e ainda travada: avançado
  /// desligado (ou perfil infantil) não libera.
  bool qualityLockedByDevice(SourceQuality quality) =>
      !advancedSettingsVisible &&
      deviceResolutionCeilingHeight > 0 &&
      quality.height > deviceResolutionCeilingHeight;

  /// Qualidades que valem agora: avançado desligado limita
  /// pela resolução do aparelho; avançado ligado devolve a
  /// escolha manual salva, inclusive acima da tela.
  Set<SourceQuality> get effectiveAllowedQualities => {
    for (final q in allowedQualities)
      if (!qualityLockedByDevice(q)) q,
  };

  /// Ordem das fontes ligadas: melhor qualidade ou melhor sinal.
  /// Legado: a hierarquia abaixo manda; este fica pra migrar e
  /// pro diagnóstico resumido.
  SourcePriority sourcePriority = SourcePriority.quality;

  /// Hierarquia ordenável idioma × qualidade × sinal
  /// (Leandro, 17/12/2026; padrão idioma > qualidade >
  /// sinal, 25/12/2026). Agrupamento estrito: o primeiro
  /// critério separa os grupos, os seguintes ordenam dentro.
  List<SourceCriterion> sourceHierarchy = defaultSourceHierarchy;

  void setSourceHierarchy(List<SourceCriterion> v) {
    sourceHierarchy = sanitizeSourceHierarchy(v.map((c) => c.name));
    // Mantém o legado coerente: primeiro critério manda no resumo.
    sourcePriority = sourceHierarchy.first == SourceCriterion.signal
        ? SourcePriority.signal
        : SourcePriority.quality;
    final prefix = keyPrefix;
    final saved = sourceHierarchy.map((c) => c.name).toList();
    SharedPreferences.getInstance().then(
      (p) => p.setStringList('${prefix}source_hierarchy', saved),
    );
    _save('source_priority', sourcePriority.name);
    notifyListeners();
  }

  void moveSourceCriterion(int index, int delta) {
    final target = index + delta;
    if (index < 0 ||
        index >= sourceHierarchy.length ||
        target < 0 ||
        target >= sourceHierarchy.length) {
      return;
    }
    final next = [...sourceHierarchy];
    final c = next.removeAt(index);
    next.insert(target, c);
    setSourceHierarchy(next);
  }

  /// Carrosséis de catálogo de extensão na Home, opt-in por perfil:
  /// chaves 'addonId|tipo|catalogo'. Padrão vazio = só Simkl.
  Set<String> homeCatalogs = {};

  /// Ordem dos carrosséis da tela inicial (deste perfil).
  /// Chaves: simkl:history/anime/movies/tv/calendar ou
  /// ext:ID. Continuar assistindo (simkl:history) e Minha
  /// Lista (simkl:library) são FIXOS no topo nessa ordem
  /// (effectiveHomeRows no main.dart): reordenar/remover aqui
  /// não tira os dois dos dois primeiros lugares.
  List<String> homeRows = [...defaultHomeRows];

  /// Descobrir/busca: ocultar o que já está na biblioteca do
  /// perfil (toggle no painel de filtros). Persistido por
  /// perfil: quem já assistiu muito não quer rever a própria
  /// lista a cada descoberta.
  bool discoverHideInLibrary = false;

  /// Descobrir: filtro "Localizado" (título localizado pro
  /// país/idioma da pessoa — pista, não garantia de dublagem).
  bool discoverLocalizedOnly = false;

  /// Pins dos carrosséis da Home: fileira -> posição (0-based)
  /// na lista efetiva. Continuar/Minha Lista nascem pinados
  /// em 1º/2º; qualquer fileira pode pinar em qualquer posição
  /// e as livres seguem a organização dinâmica ao redor.
  Map<String, int> homeRowPins = {'simkl:history': 0, 'simkl:library': 1};

  /// Cabeçalho lateral do carrossel (estilo Tanix) na Home
  /// larga: título vira coluna à esquerda, OK abre a grade,
  /// opções abre ocultar/mover/pin. Desligado = título em cima.
  bool homeSideHeader = true;

  /// Carrosséis ocultados na própria Home (menu do cabeçalho
  /// lateral): some da Home mesmo se for automático de
  /// extensão; volta em Adicionar catálogo.
  Set<String> hiddenHomeRows = {};

  /// Rolagem suave (carrosséis/listas/páginas, mouse incluso).
  /// Ligada por padrão; desligar ajuda aparelho fraco.
  bool smoothScroll = true;

  /// Economias combináveis (Leandro, 26/12/2026):
  /// Rede corta download/dado extra que não leva a resultado
  /// (pré-carga, enriquecimento, capas menores, rolagem
  /// infinita e pré-busca); Hardware corta custo de desenhar
  /// (animação, blur, sombra, rolagem suave e caches de
  /// imagem). Total é os dois juntos. Nenhum apaga a escolha
  /// individual de cada ajuste.
  bool economicNetworkMode = false;
  bool economicHardwareMode = false;

  /// A pessoa já escolheu um modo neste perfil. Sem escolha
  /// salva, TV fraca medida nasce no Total uma vez (ver
  /// [applyWeakTvEconomyDefault]); depois disso a escolha —
  /// inclusive Normal na TV fraca — é dela e não é desfeita
  /// pela contenção. Antes o efetivo somava `weakTv` e os
  /// chips nasciam desabilitados: modo visível sem poder
  /// selecionar (relato Leandro, TCL 26/12/2026).
  bool economyChoiceSaved = false;

  /// Compatibilidade: o antigo interruptor único era o Total.
  bool get economicMode => economicNetworkMode && economicHardwareMode;
  set economicMode(bool v) {
    economicNetworkMode = v;
    economicHardwareMode = v;
  }

  /// Efetivos são a escolha salva, sem soma escondida: o que
  /// o seletor mostra selecionado é o que vale.
  bool get networkEconomyMode => economicNetworkMode;
  bool get hardwareEconomyMode => economicHardwareMode;
  bool get generalEconomyMode => networkEconomyMode && hardwareEconomyMode;

  /// Padrão da TV fraca: sem escolha salva, Total. Chamar
  /// quando a RAM real chega (a leitura é depois de carregar
  /// o perfil); escolha explícita nunca é sobrescrita.
  void applyWeakTvEconomyDefault() {
    if (weakTv && !economyChoiceSaved) setEconomicMode(true);
  }

  /// Nome curto do estado efetivo pra interface/resumo.
  String get economyModeLabel => generalEconomyMode
      ? 'Total'
      : networkEconomyMode
      ? 'Rede'
      : hardwareEconomyMode
      ? 'Hardware'
      : 'Normal';

  /// Modo desempenho = economia de Hardware efetiva (nome
  /// antigo dos consumidores de animação/blur/cache/player).
  bool get performanceMode => hardwareEconomyMode;
  bool get effectiveSmoothScroll => smoothScroll && !performanceMode;

  /// Animações pelo plano de RAM (onda 1): pressão crítica
  /// ou desempenho desligam transição/realce animado; com
  /// folga volta sozinho. Consumidor do RamPlan.animations.
  bool get effectiveAnimations =>
      !performanceMode && (ramBrain.plan?.animations ?? true);

  /// Teto de concorrência que vale agora: escolha da pessoa
  /// limitada pelo aparelho e pelo momento da RAM. Fraco/
  /// econômico = lote pequeno (2); RAM apertada = 1 (uma por
  /// vez de verdade); forte com folga = o que a pessoa pôs.
  int get effectiveSourceSearchConcurrency {
    if (sourceMode == SourceSearchMode.sequential) return 1;
    var cap = sourceSearchConcurrency.clamp(2, 8);
    final planCap = ramBrain.plan?.extensionConcurrency;
    if (planCap != null && planCap < cap) cap = planCap;
    if ((weakDevice || networkEconomyMode || performanceMode) && cap > 2) {
      cap = 2;
    }
    if (memoryTight) cap = 1;
    return cap < 1 ? 1 : cap;
  }

  /// Modo que vale agora: simultânea só vira sequencial
  /// quando o teto efetivo cai pra 1 (RAM apertada).
  SourceSearchMode get effectiveSourceMode =>
      effectiveSourceSearchConcurrency <= 1
      ? SourceSearchMode.sequential
      : SourceSearchMode.simultaneous;

  /// Serviços de streaming favoritos (provider_id do TMDB):
  /// lideram o carrossel da Home e ganham estrela.
  Set<int> favoriteProviders = {};
  bool isFavoriteProvider(int? id) =>
      id != null && favoriteProviders.contains(id);

  /// Aba Canais/IPTV ligada (padrão) ou desligada: quem não
  /// usa canais não precisa passar por esse destino. Desligar
  /// só esconde o ícone — listas e ajustes ficam guardados.
  bool channelsEnabled = true;

  /// Incluir atualizações instáveis (pre-release -instavel) no
  /// verificador de atualização. Vale pro APARELHO, não pro
  /// perfil: chave sem prefixo. Padrão desligado (estável).
  bool receiveUnstableUpdates = false;

  /// Estilo de visualização de Canais, lembrado por perfil.
  ChannelsViewMode channelsViewMode = ChannelsViewMode.list;

  /// Última fonte filtrada em Canais (chave estável da fonte:
  /// 'playlist-id' ou 'addon-id'), lembrada por perfil.
  /// Null = todas as fontes.
  String? channelsSourceFilter;

  // --- Torrent/P2P (pasta própria, suporte ligado) ---

  /// Padrão por aparelho: fora da TV, motor local sob
  /// demanda; em TV (fraca ou não), debrid como caminho
  /// leve — o motor local nunca roda nela. Sem chave, a
  /// fonte aparece e o clique pede completar a chave, em
  /// vez de esconder o suporte como se não existisse.
  static TorrentMode get defaultTorrentMode =>
      deviceIsTv ? TorrentMode.debrid : TorrentMode.local;

  TorrentMode torrentMode = defaultTorrentMode;

  /// Aviso de privacidade do motor local já confirmado
  /// neste perfil/aparelho (IP exposto, upload, UPnP/LSD).
  /// Não exporta: consentimento não viaja pra outro aparelho.
  bool torrentLocalAcknowledged = false;
  DebridProvider debridProvider = DebridProvider.realDebrid;

  /// Chave debrid do usuário, guardada só neste perfil/
  /// aparelho. Nunca exportada, nunca registrada em log.
  String debridApiKey = '';

  /// Endereço do servidor de streaming na rede (ex.:
  /// http://192.168.0.10:11470), rodando num aparelho forte.
  String torrentServerUrl = '';

  /// Teto de tamanho do arquivo escolhido (GB). Vale pros
  /// três modos quando o tamanho é conhecido. Zero =
  /// Ilimitado (escolha manual; ver teto efetivo abaixo).
  int torrentMaxSizeGb = 20;

  bool get torrentMaxSizeUnlimited => torrentMaxSizeGb == 0;

  /// Teto que vale agora (GB); null = ilimitado de verdade.
  /// Aparelho fraco sem opções avançadas: mesmo Ilimitado
  /// (ou valor alto importado) segura em 20 GB — arquivo
  /// gigante em debrid/servidor vira espera e em local
  /// disputa disco/RAM; avançado ligado libera na mão,
  /// mesmo desenho do teto de resolução. A preferência
  /// salva não é apagada.
  int? get effectiveTorrentMaxSizeGb {
    if (weakDevice && !advancedSettingsVisible) {
      return torrentMaxSizeGb == 0 || torrentMaxSizeGb > 20
          ? 20
          : torrentMaxSizeGb;
    }
    return torrentMaxSizeGb == 0 ? null : torrentMaxSizeGb;
  }

  /// Tempo máximo esperando debrid/servidor/motor local
  /// preparar o vídeo antes de desistir com erro amigável.
  int torrentWaitMinutes = 5;

  /// Remover o torrent da conta debrid depois de gerar o
  /// link HTTP (o link continua válido por um tempo).
  bool torrentRemoveFromDebrid = true;

  /// Buffer inicial do motor local (MB): zona crítica que
  /// ele prioriza pra começar a tocar sem travar. Sem
  /// Ilimitado de propósito: zona crítica gigante só
  /// aumenta a espera do começo e a pressão de RAM/disco.
  int torrentLocalBufferMb = 64;

  /// Buffer que vale agora: aparelho fraco sem avançado
  /// segura em 32 MB mesmo com 128/256 salvo/importado.
  int get effectiveTorrentLocalBufferMb =>
      weakDevice && !advancedSettingsVisible && torrentLocalBufferMb > 32
      ? 32
      : torrentLocalBufferMb;

  /// Suporte P2P ligado: fonte aparece pra escolha manual.
  /// Não significa motor rodando — nada nasce antes do
  /// clique. Perfil infantil e motor local em TV são
  /// contenção dura, mesmo com modo salvo/importado.
  bool get torrentSupportEnabled =>
      torrentMode != TorrentMode.off &&
      !activeProfileIsKid &&
      !(torrentMode == TorrentMode.local && deviceIsTv);

  /// Modo completo pra tocar agora (chave/endereço/local
  /// fora da TV). Suporte ligado sem completar continua
  /// visível; o clique explica o que falta.
  bool get torrentReady =>
      torrentSupportEnabled &&
      switch (torrentMode) {
        TorrentMode.off => false,
        TorrentMode.debrid => debridApiKey.trim().isNotEmpty,
        TorrentMode.server => torrentServerUrl.trim().isNotEmpty,
        TorrentMode.local => !deviceIsTv,
      };

  /// Compatibilidade dos portões existentes: visibilidade
  /// e resolvedor seguem o suporte, não a completude.
  bool get torrentEnabled => torrentSupportEnabled;

  // --- Localização (categoria própria, 17/12/2026) ---

  /// Idioma dos títulos de filmes/séries e de animes,
  /// separados (anime costuma ser romaji/inglês). 'device' =
  /// idioma do aparelho. Ver [isValidTitleLanguage].
  String titleLangMoviesSeries = 'device';
  String titleLangAnime = 'device';

  /// País/idioma de localização da pessoa (alvo do filtro
  /// Localizado), independente do idioma de exibição dos
  /// títulos: 'device' ou locale 'pt-BR', 'en-US'...
  String localizationLocale = 'device';

  /// País do selo de classificação etária (Leandro,
  /// 29/12/2026): 'device' = automático pelo país do
  /// aparelho, que nem o idioma; ou código de país com
  /// sistema mapeado (BR, PT, US...) pra quem quer o selo
  /// de outro país. Só muda a faixa etária — idioma e
  /// título localizado seguem [localizationLocale].
  String ageRatingCountryPref = 'device';

  /// Quando marca assistido: porcentagem e/ou minutos
  /// restantes (0 = só porcentagem). Padrão 90% como era.
  int watchedPercent = 90;
  int watchedRemainingMinutes = 0;

  /// Perguntar continuar/começar do início dentro do player.
  ResumeAskMode resumeAskMode = ResumeAskMode.ask;

  /// Home inteligente: catálogos de extensão entram sozinhos
  /// (deduplicados por sinônimo contra as fileiras padrão).
  bool homeAutoExtensionRows = true;

  /// Fileira de esporte/ao vivo no topo da Home.
  bool homeSportsFirst = true;

  /// Uso por fileira/categoria neste perfil (ordenação
  /// adaptativa: categoria muito aberta sobe aos poucos).
  Map<String, int> homeRowUsage = {};

  /// O que a pessoa realmente assiste, por tipo (anime,
  /// movies, tv, sports, live): treina a relevância dinâmica
  /// mesmo sem abrir a mídia pelo carrossel (Leandro,
  /// 18/12/2026). Acumula pelo fundo; a Home só reorganiza
  /// ao sair e voltar (Home estática).
  Map<String, int> watchedTypeUsage = {};

  /// Semeadura da relevância (Minha Lista/histórico) já feita
  /// neste perfil: só na primeira abertura.
  bool relevanceSeeded = false;

  /// Pesos dos sinais invisíveis de relevância (Leandro,
  /// 18/12/2026): assistir vale mais que abrir a grade, que
  /// vale mais que clicar num item. Clique conta porque
  /// histórico não guarda canal de TV/jogo assistido — sem
  /// ele, esporte/ao vivo perderia relevância.
  static const relevanceClickPoints = 2;
  static const relevanceGridPoints = 3;
  static const relevanceWatchedPoints = 5;
  static const defaultHomeRows = [
    'simkl:history',
    'simkl:recent-releases',
    'simkl:anime',
    'anilist:season',
    'anilist:trending',
    'simkl:movies',
    'tmdb:now-playing',
    'tmdb:top-movies',
    'simkl:tv',
    'tmdb:tv-airing',
    'tmdb:dorama-airing',
    'tmdb:dorama-trending',
    'tmdb:top-tv',
    'simkl:calendar',
  ];

  /// Decodificação por hardware (hwdec). Ligada por padrão: numa
  /// APU como o Ryzen 4600G, tirar o decode da CPU é o que evita
  /// a queda de FPS.
  bool hwdec = true;
  DecoderMode decoder = DecoderMode.gpuSafe;
  int cacheSecs = 120;
  double subSize = 55; // sub-font-size do mpv
  String subFont = 'sans-serif';
  String subColor = '#FFFFFF';
  bool subBackground = false;

  /// Idiomas preferidos: primário e secundário (null = nenhum).
  /// Player tenta o primário, depois o secundário, senão a
  /// primeira faixa.
  String? audioPrimary = 'pt';
  String? audioSecondary;
  String? subPrimary = 'pt';
  String? subSecondary;

  /// Sentinela persistida do primário "Nenhum" (null em memória):
  /// sem ela, chave ausente = padrão 'pt' e a escolha se perdia.
  static const _noLang = 'none';

  static String? _primaryLang(String? saved, String? legacy) {
    if (saved == _noLang) return null;
    return saved ?? migrateOldLang(legacy) ?? 'pt';
  }

  String get audioLang => mpvLangPreference(audioPrimary, audioSecondary);
  String get subLang => mpvLangPreference(subPrimary, subSecondary);
  SkipMode skipMode = SkipMode.button;
  bool resumePlayback = true;

  /// Valor do hwdec do mpv.
  ///
  /// 'Placa de vídeo' usa **auto-copy** (copy-back), não
  /// auto-safe/auto: no Linux o media_kit embute o vídeo via
  /// render API (vo=libmpv) numa textura do Flutter, e o
  /// zero-copy do VAAPI (auto-safe/auto) picota muito nesse
  /// caminho — visto no Ryzen 4600G do Leandro nas duas opções.
  /// O copy-back decodifica na GPU e copia o frame pronto pra
  /// textura: custo pequeno e estável numa APU com memória
  /// compartilhada. 'Placa (auto)' fica como alternativa
  /// zero-copy pra quem quiser testar.
  String get hwdecValue => switch (decoder) {
    DecoderMode.gpuSafe => 'auto-copy',
    DecoderMode.gpuAuto => 'auto',
    DecoderMode.cpu => 'no',
  };

  /// Qualidade/escala do vídeo no player.
  VideoQuality videoQuality = VideoQuality.auto;

  /// Motor de reprodução escolhido (interno é o padrão).
  PlayerEngine playerEngine = PlayerEngine.internal;
  InternalPlayerEngineMode internalPlayerEngineMode =
      InternalPlayerEngineMode.auto;

  /// Diagnóstico de reprodução sobre o vídeo (codec, hwdec real,
  /// fps, frames descartados). Desligado por padrão.
  bool playbackDiagnostic = false;

  /// Relatórios de erro pra melhorar o app (issue pré-preenchida
  /// no GitHub). DESLIGADO por padrão: ligar só faz aparecer o
  /// botão de relatar; nada é enviado automaticamente e não há
  /// token embutido — a pessoa vê a prévia e envia com a própria
  /// conta. Consentimento não viaja na exportação de configuração.
  bool errorReportsEnabled = false;

  /// Configurações avançadas (Leandro, 23/12/2026, modelo
  /// SmartTube): ter o ajuste não obriga usar. Desligado de
  /// fábrica — a subcategoria Avançado de cada grupo nem
  /// aparece (nem na busca) e ajuste avançado ligado não
  /// vale enquanto o interruptor estiver desligado: é a
  /// chave geral que volta tudo ao padrão simples de uma
  /// vez. Perfil infantil nunca vê nem vale, mesmo com o
  /// interruptor ligado num perfil adulto (valores são por
  /// perfil e [activeProfileIsKid] trava o efetivo).
  bool advancedSettingsEnabled = false;

  /// Perfil ativo é infantil (quem carrega informa em
  /// [loadForProfile]): trava configurações avançadas.
  bool activeProfileIsKid = false;

  /// Ajustes finos do player da TV (subcategoria Avançado
  /// de Player e fontes), desligados de fábrica.
  bool tvAllowLibmpvFallback = false;
  bool tvForceHardwareAudio = false;

  /// Avançado visível/editável agora: interruptor ligado e
  /// perfil não infantil.
  bool get advancedSettingsVisible =>
      advancedSettingsEnabled && !activeProfileIsKid;

  /// Efetivos: só valem com o avançado visível.
  bool get effectiveTvAllowLibmpvFallback =>
      advancedSettingsVisible && tvAllowLibmpvFallback;
  bool get effectiveTvForceHardwareAudio =>
      advancedSettingsVisible && tvForceHardwareAudio;

  /// Modo privado (sessão, nunca persiste): ligado, nada é
  /// registrado automaticamente — histórico de pesquisa,
  /// progresso/continuar, marcação de assistido, relevância
  /// e base local. Trocar de perfil desliga.
  bool privateMode = false;

  /// Borrar a capa de conteúdo adulto nos cards (o título
  /// continua legível; abrir a página mostra normal).
  /// Ligado de fábrica: mostrar adulto continua desligado,
  /// e quem ligar já encontra esta camada de segurança.
  bool blurAdultCovers = true;

  /// Nunca registrar conteúdo adulto automaticamente
  /// (progresso, marcação, base local). Ligado de fábrica;
  /// marcação manual continua valendo.
  bool neverRegisterAdult = true;

  /// Último diagnóstico coletado no player interno (Sobre mostra).
  String? lastPlaybackDiagnostic;

  /// Sincronia vídeo/áudio do mpv (video-sync). 'audio' é o
  /// padrão do mpv puro; display-resample pode suavizar em
  /// algumas telas, display-adrop descarta áudio pra acompanhar.
  String videoSync = 'audio';

  Palette get palette {
    final base = palettes.firstWhere(
      (p) => p.id == paletteId,
      orElse: () => palettes[0],
    );
    if (base.id != 'sistema') return base;
    final seed = SystemColors.instance.seed.value;
    final bg = SystemColors.instance.background.value;
    return Palette(
      'sistema',
      'Sistema',
      seed ?? base.seed,
      // Fundo do sistema vira variante do tema do app:
      // escuro usa variante escura mesmo se o sistema
      // estiver claro (contraste garantido).
      darkBg: bg == null ? null : SystemColors.variantFor(bg, Brightness.dark),
      lightBg: bg == null
          ? null
          : SystemColors.variantFor(bg, Brightness.light),
    );
  }

  Future<void> loadForProfile(String profileId, {bool isKid = false}) async {
    activeProfileIsKid = isKid;
    keyPrefix = profileId == 'padrao' ? '' : 'profile_${profileId}_';
    // Volta aos padrões antes de ler: perfil novo não herda o anterior.
    themeMode = ThemeMode.dark;
    paletteId = 'verde';
    amoledBlack = false;
    geometry = GeometryPreset.redondo;
    fontScale = 1.0;
    uiScale = 1.0;
    layout = LayoutMode.auto;
    navPlacement = NavPlacement.top;
    navStyle = NavStyle.island;
    navVisibility = NavVisibility.always;
    navAutoHideSeconds = 4;
    visibleTabs = {...AppTab.values};
    _seriesTracks.clear();
    sourceMode = SourceSearchMode.simultaneous;
    sourceSearchConcurrency = 4;
    autoPlayEpisode = true;
    cardShadows = true;
    contentViewMode = ContentViewMode.confortavel;
    episodeTapOpensMenu = false;
    volumeNormalization = false;
    alwaysShowSourceButtons = false;
    showLibraryBadge = true;
    showSourceBadge = true;
    showReleaseBadge = true;
    showAgeRatingBadge = true;
    gestureBrightness = true;
    gestureVolume = true;
    gestureSeek = true;
    gestureDoubleTap = true;
    keyboardShortcutsEnabled = true;
    remoteShortcutsEnabled = true;
    pairVolumeWithDevice = true;
    nextEpisodeAutoplay = true;
    posterColumnsPhone = 3;
    posterColumnsTv = 7;
    posterRowsTv = 2;
    prefetchNextEpisode = true;
    playerOrientation = PlayerOrientation.landscape;
    closeOnBackAtHome = true;
    allowedQualities = {...SourceQuality.values};
    sourcePriority = SourcePriority.quality;
    sourceHierarchy = defaultSourceHierarchy;
    homeCatalogs = {};
    homeRows = [...defaultHomeRows];
    homeAutoExtensionRows = true;
    homeSportsFirst = true;
    discoverHideInLibrary = false;
    discoverLocalizedOnly = false;
    homeRowPins = {'simkl:history': 0, 'simkl:library': 1};
    homeSideHeader = true;
    hiddenHomeRows = {};
    smoothScroll = true;
    economicNetworkMode = false;
    economicHardwareMode = false;
    favoriteProviders = {};
    channelsEnabled = true;
    channelsViewMode = ChannelsViewMode.list;
    channelsSourceFilter = null;
    torrentMode = defaultTorrentMode;
    torrentLocalAcknowledged = false;
    debridProvider = DebridProvider.realDebrid;
    debridApiKey = '';
    torrentServerUrl = '';
    torrentMaxSizeGb = 20;
    torrentWaitMinutes = 5;
    torrentRemoveFromDebrid = true;
    torrentLocalBufferMb = 64;
    titleLangMoviesSeries = 'device';
    titleLangAnime = 'device';
    localizationLocale = 'device';
    ageRatingCountryPref = 'device';
    watchedPercent = 90;
    watchedRemainingMinutes = 0;
    resumeAskMode = ResumeAskMode.ask;
    hwdec = true;
    decoder = DecoderMode.gpuSafe;
    cacheSecs = 120;
    subSize = 55;
    subFont = 'sans-serif';
    subColor = '#FFFFFF';
    subBackground = false;
    audioPrimary = 'pt';
    audioSecondary = null;
    subPrimary = 'pt';
    subSecondary = null;
    skipMode = SkipMode.button;
    resumePlayback = true;
    videoQuality = VideoQuality.auto;
    playerEngine = PlayerEngine.internal;
    internalPlayerEngineMode = InternalPlayerEngineMode.auto;
    playbackDiagnostic = false;
    errorReportsEnabled = false;
    advancedSettingsEnabled = false;
    tvAllowLibmpvFallback = false;
    tvForceHardwareAudio = false;
    privateMode = false;
    blurAdultCovers = true;
    neverRegisterAdult = true;
    PrivacyGuard.privateMode = false;
    PrivacyGuard.neverRegisterAdult = true;
    lastPlaybackDiagnostic = null;
    videoSync = 'audio';
    await load();
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    // Migração: o tema Vidro foi descartado (15/12/2026, decisão do
    // Leandro — Material é mais leve, sem blur). Quem estava em
    // vidro cai no Material e as chaves antigas somem.
    await p.remove('${keyPrefix}ui_style');
    await p.remove('${keyPrefix}ui_blur');
    themeMode = switch (p.getString('${keyPrefix}theme_mode')) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    paletteId = p.getString('${keyPrefix}palette') ?? 'verde';
    amoledBlack = p.getBool('${keyPrefix}amoled_black') ?? false;
    geometry = switch (p.getString('${keyPrefix}geometry')) {
      'quadrado' => GeometryPreset.quadrado,
      'suave' => GeometryPreset.suave,
      'arredondado' => GeometryPreset.arredondado,
      // Sem escolha salva = padrão de fábrica Bem redondo.
      _ => GeometryPreset.redondo,
    };
    fontScale = PoteType.clampFontScale(
      p.getDouble('${keyPrefix}font_scale') ?? 1.0,
    );
    uiScale = PoteType.clampUiScale(p.getDouble('${keyPrefix}ui_scale') ?? 1.0);
    // Sem escolha salva, nasce simultânea limitada; escolha
    // antiga (uma por vez) continua respeitada.
    sourceMode = p.getString('${keyPrefix}source_mode') == 'sequential'
        ? SourceSearchMode.sequential
        : SourceSearchMode.simultaneous;
    // Payload importado pode gravar número como double.
    sourceSearchConcurrency =
        ((p.get('${keyPrefix}source_search_concurrency') as num?)?.toInt() ?? 4)
            .clamp(2, 8);
    autoPlayEpisode = p.getBool('${keyPrefix}auto_play_episode') ?? true;
    cardShadows = p.getBool('${keyPrefix}card_shadows') ?? true;
    contentViewMode = switch (p.getString('${keyPrefix}content_view_mode')) {
      'compacta' => ContentViewMode.compacta,
      'lista' => ContentViewMode.lista,
      _ => ContentViewMode.confortavel,
    };
    episodeTapOpensMenu = p.getBool('${keyPrefix}episode_tap_menu') ?? false;
    volumeNormalization =
        p.getBool('${keyPrefix}volume_normalization') ?? false;
    alwaysShowSourceButtons =
        p.getBool('${keyPrefix}always_show_source_buttons') ?? false;
    showLibraryBadge = p.getBool('${keyPrefix}show_library_badge') ?? true;
    showSourceBadge = p.getBool('${keyPrefix}show_source_badge') ?? true;
    showReleaseBadge = p.getBool('${keyPrefix}show_release_badge') ?? true;
    showAgeRatingBadge =
        p.getBool('${keyPrefix}show_age_rating_badge') ?? true;
    gestureBrightness = p.getBool('${keyPrefix}gesture_brightness') ?? true;
    gestureVolume = p.getBool('${keyPrefix}gesture_volume') ?? true;
    gestureSeek = p.getBool('${keyPrefix}gesture_seek') ?? true;
    gestureDoubleTap = p.getBool('${keyPrefix}gesture_double_tap') ?? true;
    keyboardShortcutsEnabled =
        p.getBool('${keyPrefix}keyboard_shortcuts') ?? true;
    remoteShortcutsEnabled = p.getBool('${keyPrefix}remote_shortcuts') ?? true;
    pairVolumeWithDevice = p.getBool('${keyPrefix}pair_volume_device') ?? true;
    nextEpisodeAutoplay =
        p.getBool('${keyPrefix}next_episode_autoplay') ?? true;
    posterColumnsPhone = (p.getInt('${keyPrefix}poster_columns_phone') ?? 3)
        .clamp(2, 6);
    posterColumnsTv = (p.getInt('${keyPrefix}poster_columns_tv') ?? 7).clamp(
      2,
      8,
    );
    posterRowsTv = (p.getInt('${keyPrefix}poster_rows_tv') ?? 2).clamp(1, 4);
    prefetchNextEpisode =
        p.getBool('${keyPrefix}prefetch_next_episode') ?? true;
    playerOrientation = p.getString('${keyPrefix}player_orientation') == 'auto'
        ? PlayerOrientation.auto
        : PlayerOrientation.landscape;
    closeOnBackAtHome = p.getBool('${keyPrefix}close_back_home') ?? true;
    // Sem chave salva = tudo ligado. Lista salva vazia é escolha da
    // pessoa (desligou tudo) e é respeitada — a folha de Fontes e
    // o Assistir automático têm saída pra esse caso.
    final savedQualities = p.getStringList('${keyPrefix}source_qualities');
    allowedQualities = savedQualities == null
        ? {...SourceQuality.values}
        : {
            for (final q in SourceQuality.values)
              if (savedQualities.contains(q.name)) q,
          };
    sourcePriority = p.getString('${keyPrefix}source_priority') == 'signal'
        ? SourcePriority.signal
        : SourcePriority.quality;
    final savedHierarchy = p.getStringList('${keyPrefix}source_hierarchy');
    // Sem hierarquia salva: quem tinha a prioridade antiga
    // salva migra dela; perfil novo nasce idioma > qualidade
    // > sinal (padrão do Leandro, 25/12/2026).
    sourceHierarchy = savedHierarchy != null
        ? sanitizeSourceHierarchy(savedHierarchy)
        : p.containsKey('${keyPrefix}source_priority')
        ? hierarchyFromLegacyPriority(sourcePriority)
        : defaultSourceHierarchy;
    homeCatalogs = (p.getStringList('${keyPrefix}home_catalogs') ?? const [])
        .toSet();
    homeRows =
        p.getStringList('${keyPrefix}home_rows') ??
        [...defaultHomeRows, for (final k in homeCatalogs) 'ext:$k'];
    homeAutoExtensionRows = p.getBool('${keyPrefix}home_auto_ext') ?? true;
    homeSportsFirst = p.getBool('${keyPrefix}home_sports_first') ?? true;
    discoverHideInLibrary =
        p.getBool('${keyPrefix}discover_hide_in_library') ?? false;
    discoverLocalizedOnly =
        p.getBool('${keyPrefix}discover_localized_only') ?? false;
    try {
      final rawPins = p.getString('${keyPrefix}home_row_pins');
      homeRowPins = rawPins == null
          ? {'simkl:history': 0, 'simkl:library': 1}
          : {
              for (final e in (jsonDecode(rawPins) as Map).entries)
                if (e.value is num) '${e.key}': (e.value as num).toInt(),
            };
    } catch (_) {
      homeRowPins = {'simkl:history': 0, 'simkl:library': 1};
    }
    // Continuar/Minha Lista sempre pinados no topo, mesmo se
    // um arquivo importado tentar tirar.
    homeRowPins['simkl:history'] = 0;
    homeRowPins['simkl:library'] = 1;
    homeSideHeader = p.getBool('${keyPrefix}home_side_header') ?? true;
    hiddenHomeRows =
        (p.getStringList('${keyPrefix}home_hidden_rows') ?? const []).toSet();
    smoothScroll = p.getBool('${keyPrefix}smooth_scroll') ?? true;
    final legacyEconomic = p.getBool('${keyPrefix}economic_mode');
    final savedNetwork = p.getBool('${keyPrefix}economic_network_mode');
    final savedHardware = p.getBool('${keyPrefix}economic_hardware_mode');
    // Qualquer chave presente é escolha da pessoa (inclusive
    // Normal salvo); nenhuma presente deixa o padrão da TV
    // fraca decidir uma vez.
    economyChoiceSaved =
        legacyEconomic != null || savedNetwork != null || savedHardware != null;
    economicNetworkMode = savedNetwork ?? legacyEconomic ?? false;
    economicHardwareMode = savedHardware ?? legacyEconomic ?? false;
    favoriteProviders = {
      for (final e
          in p.getStringList('${keyPrefix}favorite_providers') ??
              const <String>[])
        if (int.tryParse(e) != null) int.parse(e),
    };
    channelsEnabled = p.getBool('${keyPrefix}channels_enabled') ?? true;
    receiveUnstableUpdates = p.getBool('receive_unstable_updates') ?? false;
    channelsViewMode = switch (p.getString('${keyPrefix}channels_view')) {
      'grid' => ChannelsViewMode.grid,
      'compact' => ChannelsViewMode.compact,
      _ => ChannelsViewMode.list,
    };
    channelsSourceFilter = p.getString('${keyPrefix}channels_source');
    // Sem valor salvo: padrão do aparelho (neste aparelho
    // fora da TV, debrid em TV). 'off' salvo é escolha da
    // pessoa e é respeitado.
    torrentMode = switch (p.getString('${keyPrefix}torrent_mode')) {
      'off' => TorrentMode.off,
      'debrid' => TorrentMode.debrid,
      'server' => TorrentMode.server,
      'local' => TorrentMode.local,
      _ => defaultTorrentMode,
    };
    torrentLocalAcknowledged =
        p.getBool('${keyPrefix}torrent_local_ack') ?? false;
    debridProvider = switch (p.getString('${keyPrefix}debrid_provider')) {
      'allDebrid' => DebridProvider.allDebrid,
      'torBox' => DebridProvider.torBox,
      'premiumize' => DebridProvider.premiumize,
      _ => DebridProvider.realDebrid,
    };
    debridApiKey = p.getString('${keyPrefix}debrid_api_key') ?? '';
    torrentServerUrl = p.getString('${keyPrefix}torrent_server_url') ?? '';
    torrentMaxSizeGb =
        ((p.get('${keyPrefix}torrent_max_size_gb') as num?) ?? 20)
            .toInt()
            .clamp(0, 200);
    torrentWaitMinutes =
        ((p.get('${keyPrefix}torrent_wait_minutes') as num?) ?? 5)
            .toInt()
            .clamp(1, 30);
    torrentRemoveFromDebrid =
        p.getBool('${keyPrefix}torrent_remove_debrid') ?? true;
    torrentLocalBufferMb =
        ((p.get('${keyPrefix}torrent_local_buffer_mb') as num?) ?? 64)
            .toInt()
            .clamp(8, 256);
    titleLangMoviesSeries =
        isValidTitleLanguage(p.getString('${keyPrefix}title_lang_ms'))
        ? p.getString('${keyPrefix}title_lang_ms')!
        : 'device';
    titleLangAnime =
        isValidTitleLanguage(p.getString('${keyPrefix}title_lang_anime'))
        ? p.getString('${keyPrefix}title_lang_anime')!
        : 'device';
    localizationLocale =
        p.getString('${keyPrefix}localization_locale') ?? 'device';
    ageRatingCountryPref =
        isValidAgeRatingCountryPref(
          p.getString('${keyPrefix}age_rating_country'),
        )
        ? p.getString('${keyPrefix}age_rating_country')!
        : 'device';
    watchedPercent = (p.getInt('${keyPrefix}watched_percent') ?? 90).clamp(
      50,
      100,
    );
    watchedRemainingMinutes =
        (p.getInt('${keyPrefix}watched_remaining_min') ?? 0).clamp(0, 60);
    resumeAskMode = switch (p.getString('${keyPrefix}resume_ask_mode')) {
      'alwaysResume' => ResumeAskMode.alwaysResume,
      'alwaysRestart' => ResumeAskMode.alwaysRestart,
      _ => ResumeAskMode.ask,
    };
    Map<String, int> readPoints(String key) {
      try {
        final raw = p.getString('$keyPrefix$key');
        if (raw == null) return {};
        return {
          for (final e in (jsonDecode(raw) as Map).entries)
            '${e.key}': (e.value as num?)?.toInt() ?? 0,
        };
      } catch (_) {
        return {};
      }
    }

    homeRowUsage = readPoints('home_row_usage');
    watchedTypeUsage = readPoints('watched_type_usage');
    relevanceSeeded = p.getBool('${keyPrefix}relevance_seeded') ?? false;
    // Decaimento: pontos caem pela metade a cada 30 dias sem
    // uso registrado, pra gosto antigo não mandar pra sempre.
    final lastDecay = p.getInt('${keyPrefix}relevance_decay_at');
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (lastDecay == null) {
      p.setInt('${keyPrefix}relevance_decay_at', nowMs);
    } else {
      final periods = (nowMs - lastDecay) ~/ (30 * 24 * 3600 * 1000);
      if (periods > 0) {
        Map<String, int> decay(Map<String, int> m) => {
          for (final e in m.entries)
            if ((e.value >> periods.clamp(0, 10)) > 0)
              e.key: e.value >> periods.clamp(0, 10),
        };
        homeRowUsage = decay(homeRowUsage);
        watchedTypeUsage = decay(watchedTypeUsage);
        p.setInt('${keyPrefix}relevance_decay_at', nowMs);
        p.setString('${keyPrefix}home_row_usage', jsonEncode(homeRowUsage));
        p.setString(
          '${keyPrefix}watched_type_usage',
          jsonEncode(watchedTypeUsage),
        );
      }
    }
    hwdec = p.getBool('${keyPrefix}hwdec') ?? true;
    decoder = switch (p.getString('${keyPrefix}decoder')) {
      'gpuAuto' => DecoderMode.gpuAuto,
      'cpu' => DecoderMode.cpu,
      _ => hwdec ? DecoderMode.gpuSafe : DecoderMode.cpu,
    };
    cacheSecs = p.getInt('${keyPrefix}cache_secs') ?? 120;
    subSize = p.getDouble('${keyPrefix}sub_size') ?? 55;
    subFont = p.getString('${keyPrefix}sub_font') ?? 'sans-serif';
    subColor = p.getString('${keyPrefix}sub_color') ?? '#FFFFFF';
    subBackground = p.getBool('${keyPrefix}sub_background') ?? false;
    // Migração: valor antigo era uma lista ('pt,por,pob,eng');
    // o primeiro código vira o primário. Primário "Nenhum" é
    // escolha explícita e persiste como sentinela — apagar a
    // chave faria o padrão 'pt' voltar na próxima abertura.
    audioPrimary = _primaryLang(
      p.getString('${keyPrefix}audio_primary'),
      p.getString('${keyPrefix}audio_lang'),
    );
    audioSecondary = p.getString('${keyPrefix}audio_secondary');
    subPrimary = _primaryLang(
      p.getString('${keyPrefix}sub_primary'),
      p.getString('${keyPrefix}sub_lang'),
    );
    subSecondary = p.getString('${keyPrefix}sub_secondary');
    skipMode = switch (p.getString('${keyPrefix}skip_mode')) {
      'auto' => SkipMode.auto,
      'off' => SkipMode.off,
      _ => SkipMode.button,
    };
    resumePlayback = p.getBool('${keyPrefix}resume') ?? true;
    videoQuality = switch (p.getString('${keyPrefix}video_quality')) {
      'alta' => VideoQuality.alta,
      'leve' => VideoQuality.leve,
      _ => VideoQuality.auto,
    };
    playerEngine = switch (p.getString('${keyPrefix}player_engine')) {
      'mpvSystem' => PlayerEngine.mpvSystem,
      'vlc' => PlayerEngine.vlc,
      'device' => PlayerEngine.device,
      _ => PlayerEngine.internal,
    };
    internalPlayerEngineMode = switch (p.getString(
      '${keyPrefix}internal_player_engine',
    )) {
      'media3' => InternalPlayerEngineMode.media3,
      'libmpv' => InternalPlayerEngineMode.libmpv,
      _ => InternalPlayerEngineMode.auto,
    };
    playbackDiagnostic = p.getBool('${keyPrefix}playback_diagnostic') ?? false;
    advancedSettingsEnabled =
        p.getBool('${keyPrefix}advanced_settings_enabled') ?? false;
    tvAllowLibmpvFallback =
        p.getBool('${keyPrefix}tv_allow_libmpv_fallback') ?? false;
    tvForceHardwareAudio =
        p.getBool('${keyPrefix}tv_force_hardware_audio') ?? false;
    errorReportsEnabled =
        p.getBool('${keyPrefix}error_reports_enabled') ?? false;
    // Migração do padrão adulto (27/12/2026): chave ausente
    // significa que a pessoa nunca escolheu, então borrar e
    // nunca registrar nascem ligados. Um false salvo é escolha
    // explícita e continua respeitado.
    blurAdultCovers = p.getBool('${keyPrefix}blur_adult_covers') ?? true;
    neverRegisterAdult = p.getBool('${keyPrefix}never_register_adult') ?? true;
    PrivacyGuard.privateMode = privateMode;
    PrivacyGuard.neverRegisterAdult = neverRegisterAdult;
    lastPlaybackDiagnostic = p.getString('${keyPrefix}last_diagnostic');
    videoSync = p.getString('${keyPrefix}video_sync') ?? 'audio';
    layout = switch (p.getString('${keyPrefix}layout_mode')) {
      'pc' => LayoutMode.pc,
      'phone' => LayoutMode.phone,
      'tv' => LayoutMode.tv,
      _ => LayoutMode.auto,
    };
    // Padrão horizontal (Leandro, 21/12/2026): só fica na
    // coluna quem escolheu a coluna explicitamente.
    navPlacement = parseNavPlacement(p.getString('${keyPrefix}nav_placement'));
    navStyle = parseNavStyle(p.getString('${keyPrefix}nav_style'));
    navVisibility = parseNavVisibility(
      p.getString('${keyPrefix}nav_visibility'),
    );
    // Transferência pode gravar double via JSON: ler como num.
    navAutoHideSeconds =
        ((p.get('${keyPrefix}nav_auto_hide_seconds') as num?)?.round() ?? 4)
            .clamp(3, 5);
    final savedTabs = p.getStringList('${keyPrefix}visible_tabs');
    visibleTabs = sanitizeVisibleTabs(savedTabs ?? const []);
    // Histórico virou aba (27/12/2026): quem tinha TODAS as
    // abas antigas visíveis ganha a nova; quem escondeu alguma
    // de propósito mantém a escolha e liga em Abas visíveis.
    const oldTabs = {
      AppTab.inicio,
      AppTab.descobrir,
      AppTab.lista,
      AppTab.calendario,
      AppTab.canais,
    };
    if (savedTabs != null &&
        visibleTabs.length == oldTabs.length &&
        visibleTabs.containsAll(oldTabs)) {
      visibleTabs = {...AppTab.values};
    }
    _seriesTracks
      ..clear()
      ..addAll(
        _decodeSeriesTracks(p.getString('${keyPrefix}series_track_prefs_v1')),
      );
    notifyListeners();
  }

  Future<void> _save(String key, Object value) async {
    // Prefixo capturado já: trocar de perfil durante o await
    // gravaria o valor deste perfil nas chaves do outro.
    final prefix = keyPrefix;
    final p = await SharedPreferences.getInstance();
    switch (value) {
      case String v:
        await p.setString('$prefix$key', v);
      case bool v:
        await p.setBool('$prefix$key', v);
      case double v:
        await p.setDouble('$prefix$key', v);
      case int v:
        await p.setInt('$prefix$key', v);
    }
  }

  void setThemeMode(ThemeMode v) {
    themeMode = v;
    _save('theme_mode', v.name);
    notifyListeners();
  }

  void setAmoledBlack(bool v) {
    amoledBlack = v;
    _save('amoled_black', v);
    notifyListeners();
  }

  void setGeometry(GeometryPreset v) {
    geometry = v;
    _save('geometry', v.name);
    notifyListeners();
  }

  /// Raio fixo do código já escalado pela geometria escolhida.
  double geoRadius(double current) => geometry.scale(current);

  void setPalette(String id) {
    paletteId = id;
    _save('palette', id);
    notifyListeners();
  }

  void setFontScale(double v) {
    fontScale = PoteType.clampFontScale(v);
    _save('font_scale', fontScale);
    notifyListeners();
  }

  void setUiScale(double v) {
    uiScale = PoteType.clampUiScale(v);
    _save('ui_scale', uiScale);
    notifyListeners();
  }

  void setSourceMode(SourceSearchMode v) {
    sourceMode = v;
    _save('source_mode', v.name);
    notifyListeners();
  }

  void setSourceSearchConcurrency(int v) {
    sourceSearchConcurrency = v.clamp(2, 8);
    _save('source_search_concurrency', sourceSearchConcurrency);
    notifyListeners();
  }

  void setAutoPlayEpisode(bool v) {
    autoPlayEpisode = v;
    _save('auto_play_episode', v);
    notifyListeners();
  }

  void setCardShadows(bool v) {
    cardShadows = v;
    _save('card_shadows', v);
    notifyListeners();
  }

  void setContentViewMode(ContentViewMode v) {
    contentViewMode = v;
    _save('content_view_mode', v.name);
    notifyListeners();
  }

  void setEpisodeTapOpensMenu(bool v) {
    episodeTapOpensMenu = v;
    _save('episode_tap_menu', v);
    notifyListeners();
  }

  void setVolumeNormalization(bool v) {
    volumeNormalization = v;
    _save('volume_normalization', v);
    notifyListeners();
  }

  void setAlwaysShowSourceButtons(bool v) {
    alwaysShowSourceButtons = v;
    _save('always_show_source_buttons', v);
    notifyListeners();
  }

  void setShowLibraryBadge(bool v) {
    showLibraryBadge = v;
    _save('show_library_badge', v);
    notifyListeners();
  }

  void setShowSourceBadge(bool v) {
    showSourceBadge = v;
    _save('show_source_badge', v);
    notifyListeners();
  }

  void setShowReleaseBadge(bool v) {
    showReleaseBadge = v;
    _save('show_release_badge', v);
    notifyListeners();
  }

  void setShowAgeRatingBadge(bool v) {
    showAgeRatingBadge = v;
    _save('show_age_rating_badge', v);
    notifyListeners();
  }

  void setGestureBrightness(bool v) {
    gestureBrightness = v;
    _save('gesture_brightness', v);
    notifyListeners();
  }

  void setGestureVolume(bool v) {
    gestureVolume = v;
    _save('gesture_volume', v);
    notifyListeners();
  }

  void setGestureSeek(bool v) {
    gestureSeek = v;
    _save('gesture_seek', v);
    notifyListeners();
  }

  void setGestureDoubleTap(bool v) {
    gestureDoubleTap = v;
    _save('gesture_double_tap', v);
    notifyListeners();
  }

  void setKeyboardShortcutsEnabled(bool v) {
    keyboardShortcutsEnabled = v;
    _save('keyboard_shortcuts', v);
    notifyListeners();
  }

  void setRemoteShortcutsEnabled(bool v) {
    remoteShortcutsEnabled = v;
    _save('remote_shortcuts', v);
    notifyListeners();
  }

  void setPairVolumeWithDevice(bool v) {
    pairVolumeWithDevice = v;
    _save('pair_volume_device', v);
    notifyListeners();
  }

  void setPosterColumnsPhone(int v) {
    posterColumnsPhone = v.clamp(2, 6);
    _save('poster_columns_phone', posterColumnsPhone);
    notifyListeners();
  }

  void setPosterColumnsTv(int v) {
    posterColumnsTv = v.clamp(2, 8);
    _save('poster_columns_tv', posterColumnsTv);
    notifyListeners();
  }

  void setPosterRowsTv(int v) {
    posterRowsTv = v.clamp(1, 4);
    _save('poster_rows_tv', posterRowsTv);
    notifyListeners();
  }

  void setNextEpisodeAutoplay(bool v) {
    nextEpisodeAutoplay = v;
    _save('next_episode_autoplay', v);
    notifyListeners();
  }

  void setPrefetchNextEpisode(bool v) {
    prefetchNextEpisode = v;
    _save('prefetch_next_episode', v);
    notifyListeners();
  }

  void setPlayerOrientation(PlayerOrientation v) {
    playerOrientation = v;
    _save('player_orientation', v.name);
    notifyListeners();
  }

  void setCloseOnBackAtHome(bool v) {
    closeOnBackAtHome = v;
    _save('close_back_home', v);
    notifyListeners();
  }

  void setQualityAllowed(SourceQuality quality, bool allowed) {
    allowed ? allowedQualities.add(quality) : allowedQualities.remove(quality);
    // Prefixo e lista capturados já (troca de perfil no meio).
    final prefix = keyPrefix;
    final saved = allowedQualities.map((q) => q.name).toList();
    SharedPreferences.getInstance().then(
      (p) => p.setStringList('${prefix}source_qualities', saved),
    );
    notifyListeners();
  }

  void setSourcePriority(SourcePriority v) {
    sourcePriority = v;
    _save('source_priority', v.name);
    notifyListeners();
  }

  static String catalogKey(String addonId, String type, String catalogId) =>
      '$addonId|$type|$catalogId';

  bool catalogOnHome(String addonId, String type, String catalogId) =>
      homeRows.contains('ext:${catalogKey(addonId, type, catalogId)}');

  Future<void> _saveHomeRows() async {
    homeCatalogs = {
      for (final r in homeRows)
        if (r.startsWith('ext:')) r.substring(4),
    };
    // Prefixo e listas capturados já (troca de perfil no meio
    // gravaria as fileiras deste perfil no outro).
    final prefix = keyPrefix;
    final rows = [...homeRows];
    final catalogs = homeCatalogs.toList();
    final p = await SharedPreferences.getInstance();
    await p.setStringList('${prefix}home_rows', rows);
    await p.setStringList('${prefix}home_catalogs', catalogs);
    notifyListeners();
  }

  void setHomeAutoExtensionRows(bool v) {
    homeAutoExtensionRows = v;
    _save('home_auto_ext', v);
    notifyListeners();
  }

  /// Registra abertura de item/categoria da fileira (perfil).
  void recordHomeRowUse(String row, {int points = relevanceClickPoints}) {
    if (PrivacyGuard.privateMode) return;
    homeRowUsage[row] = (homeRowUsage[row] ?? 0) + points;
    final prefix = keyPrefix;
    final saved = jsonEncode(homeRowUsage);
    SharedPreferences.getInstance().then(
      (p) => p.setString('${prefix}home_row_usage', saved),
    );
  }

  static int _tier(int n) => n >= 40
      ? 4
      : n >= 20
      ? 3
      : n >= 10
      ? 2
      : n >= 4
      ? 1
      : 0;

  /// Relevância em degraus (sobe aos poucos, sem embaralhar a
  /// Home a cada toque): 0, 1, 2, 3, 4.
  int homeRowRelevance(String row) => _tier(homeRowUsage[row] ?? 0);

  /// Registra mídia assistida por tipo (anime/movies/tv/
  /// sports/live) neste perfil.
  void recordWatchedType(
    String type, {
    int points = relevanceWatchedPoints,
    bool looksAdult = false,
  }) {
    if (type.isEmpty || !PrivacyGuard.canAutoRegister(looksAdult: looksAdult)) {
      return;
    }
    watchedTypeUsage[type] = (watchedTypeUsage[type] ?? 0) + points;
    final prefix = keyPrefix;
    final saved = jsonEncode(watchedTypeUsage);
    SharedPreferences.getInstance().then(
      (p) => p.setString('${prefix}watched_type_usage', saved),
    );
  }

  int watchedTypeRelevance(String type) => _tier(watchedTypeUsage[type] ?? 0);

  /// Semeia a relevância da Minha Lista/histórico na primeira
  /// abertura, pra Home já começar relevante: cada título
  /// conta 1 ponto pro tipo (teto por tipo, sem dominar os
  /// sinais reais que vêm depois). Só uma vez por perfil e
  /// só se ainda não há sinal nenhum.
  void seedRelevanceFromLibrary(Iterable<String> types) {
    if (relevanceSeeded) return;
    relevanceSeeded = true;
    final prefix = keyPrefix;
    SharedPreferences.getInstance().then(
      (p) => p.setBool('${prefix}relevance_seeded', true),
    );
    if (homeRowUsage.isNotEmpty || watchedTypeUsage.isNotEmpty) return;
    final counts = <String, int>{};
    for (final t in types) {
      if (t.isEmpty) continue;
      counts[t] = ((counts[t] ?? 0) + 1).clamp(0, 20);
    }
    if (counts.isEmpty) return;
    watchedTypeUsage = counts;
    final saved = jsonEncode(watchedTypeUsage);
    SharedPreferences.getInstance().then(
      (p) => p.setString('${prefix}watched_type_usage', saved),
    );
  }

  /// Troca a fileira padrão do Simkl pela da extensão (mesmo
  /// conceito): a duplicada vira a oficial deste perfil.
  void swapHomeRow(String removeKey, String addKey) {
    homeRows.remove(removeKey);
    if (!homeRows.contains(addKey)) homeRows.add(addKey);
    _saveHomeRows();
  }

  void setHomeSportsFirst(bool v) {
    homeSportsFirst = v;
    _save('home_sports_first', v);
    notifyListeners();
  }

  void setDiscoverHideInLibrary(bool v) {
    if (discoverHideInLibrary == v) return;
    discoverHideInLibrary = v;
    _save('discover_hide_in_library', v);
    notifyListeners();
  }

  void setDiscoverLocalizedOnly(bool v) {
    if (discoverLocalizedOnly == v) return;
    discoverLocalizedOnly = v;
    _save('discover_localized_only', v);
    notifyListeners();
  }

  void _persistHomeRowPins() {
    final prefix = keyPrefix;
    final saved = jsonEncode(homeRowPins);
    SharedPreferences.getInstance().then(
      (p) => p.setString('${prefix}home_row_pins', saved),
    );
  }

  /// Pina/desfixa uma fileira na posição atual dela na lista
  /// [effective] (a ordem que a Home mostra). Continuar/Minha
  /// Lista não desfixam.
  void setHomeRowPinned(String row, bool pinned, List<String> effective) {
    if (row == 'simkl:history' || row == 'simkl:library') return;
    if (pinned) {
      final pos = effective.indexOf(row);
      homeRowPins = {...homeRowPins, row: pos < 0 ? effective.length : pos};
    } else {
      homeRowPins = {...homeRowPins}..remove(row);
    }
    _persistHomeRowPins();
    notifyListeners();
  }

  bool isHomeRowPinned(String row) => homeRowPins.containsKey(row);

  void hideHomeRow(String row) {
    if (row == 'simkl:history' || row == 'simkl:library') return;
    hiddenHomeRows = {...hiddenHomeRows, row};
    homeRows.remove(row);
    if (homeRowPins.remove(row) != null) _persistHomeRowPins();
    final prefix = keyPrefix;
    final saved = hiddenHomeRows.toList();
    SharedPreferences.getInstance().then(
      (p) => p.setStringList('${prefix}home_hidden_rows', saved),
    );
    _saveHomeRows();
  }

  void unhideHomeRow(String row) {
    if (hiddenHomeRows.remove(row)) {
      final prefix = keyPrefix;
      final saved = hiddenHomeRows.toList();
      SharedPreferences.getInstance().then(
        (p) => p.setStringList('${prefix}home_hidden_rows', saved),
      );
    }
  }

  /// Persiste uma ordem manual completa (mover na própria
  /// Home): Continuar/Minha Lista ficam fora (fixos).
  void setHomeRowsOrder(List<String> rows) {
    homeRows = [
      for (final r in rows)
        if (r != 'simkl:history' && r != 'simkl:library') r,
    ];
    _saveHomeRows();
  }

  void setHomeSideHeader(bool v) {
    homeSideHeader = v;
    _save('home_side_header', v);
    notifyListeners();
  }

  void setSmoothScroll(bool v) {
    smoothScroll = v;
    _save('smooth_scroll', v);
    notifyListeners();
  }

  void setEconomyModes({required bool network, required bool hardware}) {
    economicNetworkMode = network;
    economicHardwareMode = hardware;
    economyChoiceSaved = true;
    _save('economic_network_mode', network);
    _save('economic_hardware_mode', hardware);
    _save('economic_mode', network && hardware);
    notifyListeners();
  }

  void setEconomicNetworkMode(bool v) =>
      setEconomyModes(network: v, hardware: economicHardwareMode);

  void setEconomicHardwareMode(bool v) =>
      setEconomyModes(network: economicNetworkMode, hardware: v);

  /// Total liga os dois; Normal desliga os dois.
  void setEconomicMode(bool v) => setEconomyModes(network: v, hardware: v);

  /// Favorito existe pra aparecer no carrossel (um só, 20
  /// itens): além de 20 nunca apareceria (Leandro, 19/12/2026).
  static const maxFavoriteProviders = 20;

  /// false = não entrou (limite cheio); quem chama avisa.
  bool setFavoriteProvider(int id, bool favorite) {
    if (favorite &&
        !favoriteProviders.contains(id) &&
        favoriteProviders.length >= maxFavoriteProviders) {
      return false;
    }
    favoriteProviders = {...favoriteProviders};
    favorite ? favoriteProviders.add(id) : favoriteProviders.remove(id);
    final prefix = keyPrefix;
    final saved = favoriteProviders.map((e) => '$e').toList()..sort();
    SharedPreferences.getInstance().then(
      (p) => p.setStringList('${prefix}favorite_providers', saved),
    );
    notifyListeners();
    return true;
  }

  void setReceiveUnstableUpdates(bool v) {
    receiveUnstableUpdates = v;
    SharedPreferences.getInstance().then(
      (p) => p.setBool('receive_unstable_updates', v),
    );
    notifyListeners();
  }

  void setChannelsEnabled(bool v) {
    channelsEnabled = v;
    _save('channels_enabled', v);
    notifyListeners();
  }

  void setChannelsViewMode(ChannelsViewMode v) {
    channelsViewMode = v;
    _save('channels_view', v.name);
    notifyListeners();
  }

  void setChannelsSourceFilter(String? v) {
    channelsSourceFilter = v;
    final prefix = keyPrefix;
    SharedPreferences.getInstance().then((p) async {
      if (v == null) {
        await p.remove('${prefix}channels_source');
      } else {
        await p.setString('${prefix}channels_source', v);
      }
    });
    notifyListeners();
  }

  void setTorrentMode(TorrentMode v) {
    // Motor local em TV fraca: nem guarda a escolha — a
    // TCL não tem RAM/armazenamento pra isso (Leandro,
    // 21/12/2026). Debrid/servidor continuam liberados.
    if (v == TorrentMode.local && deviceIsTv) return;
    torrentMode = v;
    _save('torrent_mode', v.name);
    notifyListeners();
  }

  void acknowledgeTorrentLocal() {
    if (torrentLocalAcknowledged) return;
    torrentLocalAcknowledged = true;
    _save('torrent_local_ack', true);
    notifyListeners();
  }

  void setDebridProvider(DebridProvider v) {
    debridProvider = v;
    _save('debrid_provider', v.name);
    notifyListeners();
  }

  void setDebridApiKey(String v) {
    debridApiKey = v.trim();
    _save('debrid_api_key', debridApiKey);
    notifyListeners();
  }

  void setTorrentServerUrl(String v) {
    torrentServerUrl = v.trim();
    _save('torrent_server_url', torrentServerUrl);
    notifyListeners();
  }

  void setTorrentMaxSizeGb(int v) {
    torrentMaxSizeGb = v.clamp(0, 200);
    _save('torrent_max_size_gb', torrentMaxSizeGb);
    notifyListeners();
  }

  void setTorrentWaitMinutes(int v) {
    torrentWaitMinutes = v.clamp(1, 30);
    _save('torrent_wait_minutes', torrentWaitMinutes);
    notifyListeners();
  }

  void setTorrentRemoveFromDebrid(bool v) {
    torrentRemoveFromDebrid = v;
    _save('torrent_remove_debrid', v);
    notifyListeners();
  }

  void setTorrentLocalBufferMb(int v) {
    torrentLocalBufferMb = v.clamp(8, 256);
    _save('torrent_local_buffer_mb', torrentLocalBufferMb);
    notifyListeners();
  }

  void setTitleLangMoviesSeries(String v) {
    if (!isValidTitleLanguage(v)) return;
    titleLangMoviesSeries = v;
    _save('title_lang_ms', v);
    notifyListeners();
  }

  void setTitleLangAnime(String v) {
    if (!isValidTitleLanguage(v)) return;
    titleLangAnime = v;
    _save('title_lang_anime', v);
    notifyListeners();
  }

  void setLocalizationLocale(String v) {
    localizationLocale = v;
    _save('localization_locale', v);
    notifyListeners();
  }

  void setAgeRatingCountryPref(String v) {
    if (!isValidAgeRatingCountryPref(v)) return;
    ageRatingCountryPref = v;
    _save('age_rating_country', v);
    notifyListeners();
  }

  void setWatchedPercent(int v) {
    watchedPercent = v.clamp(50, 100);
    _save('watched_percent', watchedPercent);
    notifyListeners();
  }

  void setWatchedRemainingMinutes(int v) {
    watchedRemainingMinutes = v.clamp(0, 60);
    _save('watched_remaining_min', watchedRemainingMinutes);
    notifyListeners();
  }

  void setResumeAskMode(ResumeAskMode v) {
    resumeAskMode = v;
    _save('resume_ask_mode', v.name);
    notifyListeners();
  }

  void addHomeRow(String key) {
    unhideHomeRow(key);
    if (!homeRows.contains(key)) homeRows.add(key);
    _saveHomeRows();
  }

  void removeHomeRow(String key) {
    homeRows.remove(key);
    if (homeRowPins.remove(key) != null) _persistHomeRowPins();
    _saveHomeRows();
  }

  void moveHomeRow(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= homeRows.length) return;
    final row = homeRows.removeAt(index);
    homeRows.insert(target, row);
    _saveHomeRows();
  }

  Future<void> setCatalogOnHome(
    String addonId,
    String type,
    String catalogId,
    bool on,
  ) async {
    final key = 'ext:${catalogKey(addonId, type, catalogId)}';
    on ? addHomeRow(key) : removeHomeRow(key);
  }

  void setHwdec(bool v) {
    hwdec = v;
    decoder = v ? DecoderMode.gpuSafe : DecoderMode.cpu;
    _save('hwdec', v);
    _save('decoder', decoder.name);
    notifyListeners();
  }

  void setDecoder(DecoderMode v) {
    decoder = v;
    hwdec = v != DecoderMode.cpu;
    _save('decoder', v.name);
    _save('hwdec', hwdec);
    notifyListeners();
  }

  void setCacheSecs(int v) {
    cacheSecs = v;
    _save('cache_secs', v);
    notifyListeners();
  }

  void setSubSize(double v) {
    subSize = v;
    _save('sub_size', v);
    notifyListeners();
  }

  void setSubFont(String v) {
    subFont = v;
    _save('sub_font', v);
    notifyListeners();
  }

  void setSubColor(String v) {
    subColor = v;
    _save('sub_color', v);
    notifyListeners();
  }

  void setSubBackground(bool v) {
    subBackground = v;
    _save('sub_background', v);
    notifyListeners();
  }

  Future<void> _saveLang(String key, String? v, {bool primary = false}) async {
    final prefix = keyPrefix;
    final p = await SharedPreferences.getInstance();
    if (v == null && !primary) {
      await p.remove('$prefix$key');
    } else {
      // Primário "Nenhum" grava a sentinela, não apaga a chave.
      await p.setString('$prefix$key', v ?? _noLang);
    }
  }

  void setAudioPrimary(String? v) {
    audioPrimary = v;
    _saveLang('audio_primary', v, primary: true);
    notifyListeners();
  }

  void setAudioSecondary(String? v) {
    audioSecondary = v;
    _saveLang('audio_secondary', v);
    notifyListeners();
  }

  void setSubPrimary(String? v) {
    subPrimary = v;
    _saveLang('sub_primary', v, primary: true);
    notifyListeners();
  }

  void setSubSecondary(String? v) {
    subSecondary = v;
    _saveLang('sub_secondary', v);
    notifyListeners();
  }

  void setSkipMode(SkipMode v) {
    skipMode = v;
    _save('skip_mode', v.name);
    notifyListeners();
  }

  void setResumePlayback(bool v) {
    resumePlayback = v;
    _save('resume', v);
    notifyListeners();
  }

  void setVideoQuality(VideoQuality v) {
    videoQuality = v;
    _save('video_quality', v.name);
    notifyListeners();
  }

  void setPlayerEngine(PlayerEngine v) {
    playerEngine = v;
    _save('player_engine', v.name);
    notifyListeners();
  }

  void setInternalPlayerEngineMode(InternalPlayerEngineMode v) {
    internalPlayerEngineMode = v;
    _save('internal_player_engine', v.name);
    notifyListeners();
  }

  void setErrorReportsEnabled(bool v) {
    errorReportsEnabled = v;
    _save('error_reports_enabled', v);
    notifyListeners();
  }

  void setAdvancedSettingsEnabled(bool v) {
    advancedSettingsEnabled = v;
    _save('advanced_settings_enabled', v);
    notifyListeners();
  }

  void setTvAllowLibmpvFallback(bool v) {
    tvAllowLibmpvFallback = v;
    _save('tv_allow_libmpv_fallback', v);
    notifyListeners();
  }

  void setTvForceHardwareAudio(bool v) {
    tvForceHardwareAudio = v;
    _save('tv_force_hardware_audio', v);
    notifyListeners();
  }

  /// Modo privado é de sessão: não salva, só liga a guarda.
  void setPrivateMode(bool v) {
    privateMode = v;
    PrivacyGuard.privateMode = v;
    notifyListeners();
  }

  void setBlurAdultCovers(bool v) {
    blurAdultCovers = v;
    _save('blur_adult_covers', v);
    notifyListeners();
  }

  void setNeverRegisterAdult(bool v) {
    neverRegisterAdult = v;
    PrivacyGuard.neverRegisterAdult = v;
    _save('never_register_adult', v);
    notifyListeners();
  }

  void setPlaybackDiagnostic(bool v) {
    playbackDiagnostic = v;
    _save('playback_diagnostic', v);
    notifyListeners();
  }

  void saveLastDiagnostic(String v) {
    lastPlaybackDiagnostic = v;
    _save('last_diagnostic', v);
  }

  void setVideoSync(String v) {
    videoSync = v;
    _save('video_sync', v);
    notifyListeners();
  }

  void setLayout(LayoutMode v) {
    layout = v;
    _save('layout_mode', v.name);
    notifyListeners();
  }

  void setNavPlacement(NavPlacement v) {
    navPlacement = v;
    _save('nav_placement', v.name);
    notifyListeners();
  }

  void setNavStyle(NavStyle v) {
    navStyle = v;
    _save('nav_style', v.name);
    notifyListeners();
  }

  void setNavVisibility(NavVisibility v) {
    navVisibility = v;
    _save('nav_visibility', v.name);
    notifyListeners();
  }

  void setNavAutoHideSeconds(int v) {
    navAutoHideSeconds = v.clamp(3, 5);
    _save('nav_auto_hide_seconds', navAutoHideSeconds);
    notifyListeners();
  }

  // --- Abas visíveis por perfil ---

  bool isTabVisible(AppTab tab) =>
      visibleTabs.contains(tab) &&
      // Canais desligado nas Configurações some da navegação
      // mesmo se a aba estiver marcada visível (nada apagado:
      // religar traz de volta como estava).
      (tab != AppTab.canais || channelsEnabled);

  /// Abas visíveis na ordem do shell (Configurações, índice 6,
  /// o main acrescenta sempre).
  List<AppTab> get visibleTabsOrdered => [
    for (final t in AppTab.values)
      if (isTabVisible(t)) t,
  ];

  /// Mostra/esconde uma aba. Retorna false (e não muda nada)
  /// se fosse esconder a última visível.
  bool setTabVisible(AppTab tab, bool visible) {
    if (!visible && visibleTabs.length <= 1 && visibleTabs.contains(tab)) {
      return false;
    }
    visible ? visibleTabs.add(tab) : visibleTabs.remove(tab);
    final prefix = keyPrefix;
    final saved = [for (final t in visibleTabsOrdered) t.name];
    SharedPreferences.getInstance().then(
      (p) => p.setStringList('${prefix}visible_tabs', saved),
    );
    notifyListeners();
    return true;
  }

  void setVisibleTabs(Iterable<AppTab> tabs) {
    visibleTabs = sanitizeVisibleTabs(tabs.map((t) => t.name));
    final prefix = keyPrefix;
    final saved = [for (final t in visibleTabsOrdered) t.name];
    SharedPreferences.getInstance().then(
      (p) => p.setStringList('${prefix}visible_tabs', saved),
    );
    notifyListeners();
  }

  // --- Áudio/legenda lembrados por série ---

  Map<String, SeriesTrackPreference> get seriesTrackPrefs =>
      Map.unmodifiable(_seriesTracks);

  SeriesTrackPreference? seriesTrackPreference(String seriesKey) =>
      _seriesTracks[seriesKey.trim()];

  static Map<String, SeriesTrackPreference> _decodeSeriesTracks(String? raw) {
    final out = <String, SeriesTrackPreference>{};
    if (raw == null || raw.isEmpty) return out;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return out;
      for (final e in decoded.entries) {
        final key = '${e.key}'.trim();
        if (key.isEmpty || key.length > 200) continue;
        final pref = SeriesTrackPreference.fromJson(e.value);
        if (pref != null) out[key] = pref;
        if (out.length >= maxSeriesTrackPrefs) break;
      }
    } catch (_) {
      // JSON corrompido: preferência de faixa não derruba o app.
    }
    return out;
  }

  void _persistSeriesTracks() {
    // Prefixo e conteúdo capturados já (troca de perfil no meio
    // gravaria as faixas deste perfil no outro). Sem
    // notifyListeners: lembrar faixa no meio do vídeo não pode
    // reconstruir a interface inteira.
    final prefix = keyPrefix;
    final encoded = jsonEncode({
      for (final e in _seriesTracks.entries) e.key: e.value.toJson(),
    });
    SharedPreferences.getInstance().then(
      (p) => p.setString('${prefix}series_track_prefs_v1', encoded),
    );
  }

  void _touchSeriesTrack(String seriesKey, SeriesTrackPreference pref) {
    final key = seriesKey.trim();
    if (key.isEmpty || key.length > 200) return;
    _seriesTracks.remove(key); // reinserir = mais recente (LRU)
    if (!pref.isEmpty) _seriesTracks[key] = pref;
    while (_seriesTracks.length > maxSeriesTrackPrefs) {
      _seriesTracks.remove(_seriesTracks.keys.first);
    }
    _persistSeriesTracks();
  }

  /// Lembra a faixa de áudio escolhida pra esta série.
  void rememberSeriesAudio(
    String seriesKey, {
    String? language,
    String? title,
  }) {
    final old = seriesTrackPreference(seriesKey);
    _touchSeriesTrack(
      seriesKey,
      SeriesTrackPreference(
        audioLanguage: SeriesTrackPreference.fromJson({
          'audioLanguage': language,
        })?.audioLanguage,
        audioTitle: title?.trim().isEmpty ?? true
            ? null
            : title!.trim().substring(0, title.trim().length.clamp(0, 120)),
        subtitleLanguage: old?.subtitleLanguage,
        subtitleTitle: old?.subtitleTitle,
        subtitleOff: old?.subtitleOff ?? false,
      ),
    );
  }

  /// Lembra a legenda escolhida (ou desligada) pra esta série.
  void rememberSeriesSubtitle(
    String seriesKey, {
    String? language,
    String? title,
    bool off = false,
  }) {
    final old = seriesTrackPreference(seriesKey);
    _touchSeriesTrack(
      seriesKey,
      SeriesTrackPreference(
        audioLanguage: old?.audioLanguage,
        audioTitle: old?.audioTitle,
        subtitleLanguage: off
            ? null
            : SeriesTrackPreference.fromJson({'subtitleLanguage': language})
                  ?.subtitleLanguage,
        subtitleTitle: off || (title?.trim().isEmpty ?? true)
            ? null
            : title!.trim().substring(0, title.trim().length.clamp(0, 120)),
        subtitleOff: off,
      ),
    );
  }

  void forgetSeriesTracks(String seriesKey) {
    if (_seriesTracks.remove(seriesKey.trim()) != null) {
      _persistSeriesTracks();
    }
  }

  void clearSeriesTracks() {
    _seriesTracks.clear();
    _persistSeriesTracks();
  }

  // --- Exportar/importar (allowlist, sem segredos) ---

  /// Chaves de configuração por perfil que podem sair do
  /// aparelho (exportar/clonar). É uma ALLOWLIST: token Simkl,
  /// chave TMDB, PIN e diagnóstico ficam fora por construção —
  /// chave nova só entra aqui de propósito, nunca por descuido.
  static const profileSettingKeys = <String>[
    'theme_mode',
    'palette',
    'amoled_black',
    'geometry',
    'font_scale',
    'ui_scale',
    'layout_mode',
    'nav_placement',
    'nav_style',
    'nav_visibility',
    'nav_auto_hide_seconds',
    'visible_tabs',
    'source_mode',
    'source_search_concurrency',
    'auto_play_episode',
    'card_shadows',
    'blur_adult_covers',
    'never_register_adult',
    'content_view_mode',
    'episode_tap_menu',
    'volume_normalization',
    'always_show_source_buttons',
    'show_library_badge',
    'show_source_badge',
    'show_release_badge',
    'show_age_rating_badge',
    'gesture_brightness',
    'gesture_volume',
    'gesture_seek',
    'gesture_double_tap',
    'keyboard_shortcuts',
    'remote_shortcuts',
    'pair_volume_device',
    'player_orientation',
    'close_back_home',
    'source_qualities',
    'source_priority',
    'source_hierarchy',
    'home_catalogs',
    'home_rows',
    'discover_hide_in_library',
    'discover_localized_only',
    'home_row_pins',
    'home_side_header',
    'home_hidden_rows',
    'smooth_scroll',
    'economic_mode',
    'economic_network_mode',
    'economic_hardware_mode',
    'favorite_providers',
    'channels_enabled',
    'channels_view',
    'torrent_mode',
    'debrid_provider',
    'torrent_max_size_gb',
    'torrent_wait_minutes',
    'torrent_remove_debrid',
    'torrent_local_buffer_mb',
    'title_lang_ms',
    'title_lang_anime',
    'localization_locale',
    'age_rating_country',
    'watched_percent',
    'watched_remaining_min',
    'resume_ask_mode',
    'hwdec',
    'decoder',
    'cache_secs',
    'sub_size',
    'sub_font',
    'sub_color',
    'sub_background',
    'audio_primary',
    'audio_secondary',
    'sub_primary',
    'sub_secondary',
    'skip_mode',
    'resume',
    'video_quality',
    'player_engine',
    'internal_player_engine',
    'playback_diagnostic',
    'video_sync',
    'series_track_prefs_v1',
  ];

  /// Configurações atuais (em memória) no formato de
  /// transferência: chaves = nomes das chaves persistidas.
  Map<String, dynamic> toTransferJson() => {
    'theme_mode': themeMode.name,
    'palette': paletteId,
    'amoled_black': amoledBlack,
    'geometry': geometry.name,
    'font_scale': fontScale,
    'ui_scale': uiScale,
    'layout_mode': layout.name,
    'nav_placement': navPlacement.name,
    'nav_style': navStyle.name,
    'nav_visibility': navVisibility.name,
    'nav_auto_hide_seconds': navAutoHideSeconds,
    'visible_tabs': [for (final t in visibleTabsOrdered) t.name],
    'source_mode': sourceMode.name,
    'source_search_concurrency': sourceSearchConcurrency,
    'auto_play_episode': autoPlayEpisode,
    'card_shadows': cardShadows,
    'blur_adult_covers': blurAdultCovers,
    'never_register_adult': neverRegisterAdult,
    'content_view_mode': contentViewMode.name,
    'episode_tap_menu': episodeTapOpensMenu,
    'volume_normalization': volumeNormalization,
    'always_show_source_buttons': alwaysShowSourceButtons,
    'show_library_badge': showLibraryBadge,
    'show_source_badge': showSourceBadge,
    'show_release_badge': showReleaseBadge,
    'show_age_rating_badge': showAgeRatingBadge,
    'gesture_brightness': gestureBrightness,
    'gesture_volume': gestureVolume,
    'gesture_seek': gestureSeek,
    'gesture_double_tap': gestureDoubleTap,
    'keyboard_shortcuts': keyboardShortcutsEnabled,
    'remote_shortcuts': remoteShortcutsEnabled,
    'pair_volume_device': pairVolumeWithDevice,
    'next_episode_autoplay': nextEpisodeAutoplay,
    'poster_columns_phone': posterColumnsPhone,
    'poster_columns_tv': posterColumnsTv,
    'poster_rows_tv': posterRowsTv,
    'prefetch_next_episode': prefetchNextEpisode,
    'player_orientation': playerOrientation.name,
    'close_back_home': closeOnBackAtHome,
    'source_qualities': [
      for (final q in SourceQuality.values)
        if (allowedQualities.contains(q)) q.name,
    ],
    'source_priority': sourcePriority.name,
    'source_hierarchy': [for (final c in sourceHierarchy) c.name],
    'home_catalogs': homeCatalogs.toList(),
    'home_rows': [...homeRows],
    'discover_hide_in_library': discoverHideInLibrary,
    'discover_localized_only': discoverLocalizedOnly,
    'home_row_pins': {...homeRowPins},
    'home_side_header': homeSideHeader,
    'home_hidden_rows': hiddenHomeRows.toList(),
    'smooth_scroll': smoothScroll,
    'economic_mode': economicMode,
    'economic_network_mode': economicNetworkMode,
    'economic_hardware_mode': economicHardwareMode,
    'favorite_providers': favoriteProviders.map((e) => '$e').toList()..sort(),
    'channels_enabled': channelsEnabled,
    // Chave debrid e endereço do servidor NUNCA exportam:
    // são segredo/rede da pessoa, como token Simkl/TMDB.
    'torrent_mode': torrentMode.name,
    'debrid_provider': debridProvider.name,
    'torrent_max_size_gb': torrentMaxSizeGb,
    'torrent_wait_minutes': torrentWaitMinutes,
    'torrent_remove_debrid': torrentRemoveFromDebrid,
    'torrent_local_buffer_mb': torrentLocalBufferMb,
    'channels_view': channelsViewMode.name,
    'title_lang_ms': titleLangMoviesSeries,
    'title_lang_anime': titleLangAnime,
    'localization_locale': localizationLocale,
    'age_rating_country': ageRatingCountryPref,
    'watched_percent': watchedPercent,
    'watched_remaining_min': watchedRemainingMinutes,
    'resume_ask_mode': resumeAskMode.name,
    'hwdec': hwdec,
    'decoder': decoder.name,
    'cache_secs': cacheSecs,
    'sub_size': subSize,
    'sub_font': subFont,
    'sub_color': subColor,
    'sub_background': subBackground,
    'audio_primary': audioPrimary ?? _noLang,
    'audio_secondary': audioSecondary,
    'sub_primary': subPrimary ?? _noLang,
    'sub_secondary': subSecondary,
    'skip_mode': skipMode.name,
    'resume': resumePlayback,
    'video_quality': videoQuality.name,
    'player_engine': playerEngine.name,
    'internal_player_engine': internalPlayerEngineMode.name,
    'playback_diagnostic': playbackDiagnostic,
    'video_sync': videoSync,
    'series_track_prefs_v1': {
      for (final e in _seriesTracks.entries) e.key: e.value.toJson(),
    },
  };

  /// Valida um mapa de transferência vindo de fora (arquivo
  /// importado): só chaves da allowlist, enums conhecidos,
  /// números limitados às faixas da interface, listas com teto.
  /// Qualquer outra coisa — token, senha, chave TMDB — é
  /// ignorada em silêncio. Função pura e testável.
  static Map<String, dynamic> sanitizeTransferSettings(
    Map<String, dynamic> input,
  ) {
    final out = <String, dynamic>{};
    void enumKey(String key, Set<String> allowed) {
      final v = input[key];
      if (v is String && allowed.contains(v)) out[key] = v;
    }

    void boolKey(String key) {
      final v = input[key];
      if (v is bool) out[key] = v;
    }

    void numKey(String key, double min, double max) {
      final v = input[key];
      if (v is num && v.isFinite) {
        out[key] = v.toDouble().clamp(min, max);
      }
    }

    List<String>? strList(String key, {int maxItems = 50, int maxLen = 200}) {
      final v = input[key];
      if (v is! List) return null;
      final seen = <String>{};
      return [
        for (final e in v)
          if (e is String && e.isNotEmpty && e.length <= maxLen && seen.add(e))
            e,
      ].take(maxItems).toList();
    }

    enumKey('theme_mode', {'dark', 'light', 'system'});
    enumKey('palette', {for (final p in palettes) p.id});
    boolKey('amoled_black');
    enumKey('geometry', {for (final g in GeometryPreset.values) g.name});
    numKey('font_scale', PoteType.fontScaleMin, PoteType.fontScaleMax);
    numKey('ui_scale', PoteType.uiScaleMin, PoteType.uiScaleMax);
    enumKey('layout_mode', {for (final l in LayoutMode.values) l.name});
    enumKey('nav_placement', {
      for (final n in NavPlacement.values) n.name,
      'side',
    });
    enumKey('nav_style', {for (final n in NavStyle.values) n.name});
    enumKey('nav_visibility', {for (final n in NavVisibility.values) n.name});
    numKey('nav_auto_hide_seconds', 3, 5);
    if (input.containsKey('visible_tabs')) {
      final raw = input['visible_tabs'];
      out['visible_tabs'] = [
        for (final t in AppTab.values)
          if (sanitizeVisibleTabs(raw is List ? raw : const []).contains(t))
            t.name,
      ];
    }
    enumKey('source_mode', {'sequential', 'simultaneous'});
    numKey('source_search_concurrency', 2, 8);
    boolKey('auto_play_episode');
    boolKey('card_shadows');
    boolKey('blur_adult_covers');
    boolKey('never_register_adult');
    enumKey('content_view_mode', {
      for (final m in ContentViewMode.values) m.name,
    });
    boolKey('episode_tap_menu');
    boolKey('volume_normalization');
    boolKey('always_show_source_buttons');
    boolKey('show_library_badge');
    boolKey('show_source_badge');
    boolKey('show_release_badge');
    boolKey('show_age_rating_badge');
    boolKey('gesture_brightness');
    boolKey('gesture_volume');
    boolKey('gesture_seek');
    boolKey('gesture_double_tap');
    boolKey('keyboard_shortcuts');
    boolKey('remote_shortcuts');
    boolKey('pair_volume_device');
    enumKey('player_orientation', {
      for (final o in PlayerOrientation.values) o.name,
    });
    boolKey('close_back_home');
    final qualities = strList('source_qualities');
    if (qualities != null) {
      out['source_qualities'] = [
        for (final q in SourceQuality.values)
          if (qualities.contains(q.name)) q.name,
      ];
    }
    enumKey('source_priority', {'quality', 'signal'});
    final hierarchy = strList('source_hierarchy', maxItems: 3);
    if (hierarchy != null) {
      out['source_hierarchy'] = [
        for (final c in sanitizeSourceHierarchy(hierarchy)) c.name,
      ];
    }
    final catalogs = strList('home_catalogs');
    if (catalogs != null) out['home_catalogs'] = catalogs;
    final rows = strList('home_rows');
    if (rows != null) {
      final rowPattern = RegExp(
        r'^(simkl:(history|library|anime|movies|tv|calendar)|tmdb:(streaming|popular-movies|popular-tv)|ext:.+)$',
      );
      out['home_rows'] = [
        for (final r in rows)
          if (rowPattern.hasMatch(r)) r,
      ];
    }
    boolKey('discover_hide_in_library');
    boolKey('discover_localized_only');
    final pins = input['home_row_pins'];
    if (pins is Map) {
      out['home_row_pins'] = {
        for (final e in pins.entries)
          if (e.value is num && '${e.key}'.length <= 200)
            '${e.key}': (e.value as num).toInt().clamp(0, 60),
      };
    }
    boolKey('home_side_header');
    final hidden = strList('home_hidden_rows');
    if (hidden != null) out['home_hidden_rows'] = hidden;
    boolKey('smooth_scroll');
    boolKey('economic_mode');
    boolKey('economic_network_mode');
    boolKey('economic_hardware_mode');
    final favProviders = strList(
      'favorite_providers',
      maxItems: 100,
      maxLen: 12,
    );
    if (favProviders != null) {
      out['favorite_providers'] = [
        for (final e in favProviders)
          if (int.tryParse(e) != null) e,
      ];
    }
    boolKey('channels_enabled');
    enumKey('torrent_mode', {for (final m in TorrentMode.values) m.name});
    enumKey('debrid_provider', {for (final d in DebridProvider.values) d.name});
    numKey('torrent_max_size_gb', 0, 200);
    numKey('torrent_wait_minutes', 1, 30);
    boolKey('torrent_remove_debrid');
    numKey('torrent_local_buffer_mb', 8, 256);
    enumKey('channels_view', {for (final m in ChannelsViewMode.values) m.name});
    for (final key in const ['title_lang_ms', 'title_lang_anime']) {
      final v = input[key];
      if (v is String && isValidTitleLanguage(v)) out[key] = v;
    }
    final loc = input['localization_locale'];
    if (loc is String &&
        (loc == 'device' || RegExp(r'^[a-z]{2}(-[A-Z]{2})?$').hasMatch(loc))) {
      out['localization_locale'] = loc;
    }
    final ageCountry = input['age_rating_country'];
    if (ageCountry is String && isValidAgeRatingCountryPref(ageCountry)) {
      out['age_rating_country'] = ageCountry;
    }
    final wp = input['watched_percent'];
    if (wp is num) out['watched_percent'] = wp.toInt().clamp(50, 100);
    final wr = input['watched_remaining_min'];
    if (wr is num) {
      out['watched_remaining_min'] = wr.toInt().clamp(0, 60);
    }
    enumKey('resume_ask_mode', {for (final m in ResumeAskMode.values) m.name});
    boolKey('hwdec');
    enumKey('decoder', {for (final d in DecoderMode.values) d.name});
    final cache = input['cache_secs'];
    if (cache is num && const {30, 120, 300}.contains(cache.toInt())) {
      out['cache_secs'] = cache.toInt();
    }
    numKey('sub_size', 30, 90);
    enumKey('sub_font', {'sans-serif', 'serif', 'monospace'});
    final color = input['sub_color'];
    if (color is String && RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(color)) {
      out['sub_color'] = color.toUpperCase();
    }
    boolKey('sub_background');
    void langKey(String key, {bool primary = false}) {
      if (!input.containsKey(key)) return;
      final v = input[key];
      if (v == null) {
        // Secundário nulo = nenhum; primário nulo vira a
        // sentinela 'none' (escolha explícita, não padrão).
        out[key] = primary ? _noLang : null;
      } else if (v is String && v == _noLang && primary) {
        out[key] = _noLang;
      } else if (v is String) {
        final lang = languageByCode(v.trim().toLowerCase());
        if (lang != null) out[key] = lang.code;
      }
    }

    langKey('audio_primary', primary: true);
    langKey('audio_secondary');
    langKey('sub_primary', primary: true);
    langKey('sub_secondary');
    enumKey('skip_mode', {for (final s in SkipMode.values) s.name});
    boolKey('resume');
    enumKey('video_quality', {for (final q in VideoQuality.values) q.name});
    enumKey('player_engine', {for (final e in PlayerEngine.values) e.name});
    enumKey('internal_player_engine', {
      for (final e in InternalPlayerEngineMode.values) e.name,
    });
    boolKey('playback_diagnostic');
    enumKey('video_sync', {'audio', 'display-resample', 'display-adrop'});
    final tracks = input['series_track_prefs_v1'];
    if (tracks is Map) {
      final clean = <String, dynamic>{};
      for (final e in tracks.entries) {
        final key = '${e.key}'.trim();
        if (key.isEmpty || key.length > 200) continue;
        final pref = SeriesTrackPreference.fromJson(e.value);
        if (pref != null) clean[key] = pref.toJson();
        if (clean.length >= maxSeriesTrackPrefs) break;
      }
      out['series_track_prefs_v1'] = clean;
    }
    return out;
  }

  /// Grava um mapa já sanitizado nas chaves de um perfil.
  static Future<void> writeTransferSettings(
    SharedPreferences prefs,
    String prefix,
    Map<String, dynamic> sanitized,
  ) async {
    for (final e in sanitized.entries) {
      final key = '$prefix${e.key}';
      switch (e.value) {
        case null:
          await prefs.remove(key);
        case String v:
          await prefs.setString(key, v);
        case bool v:
          await prefs.setBool(key, v);
        case int v:
          await prefs.setInt(key, v);
        case double v:
          await prefs.setDouble(key, v);
        case List v:
          await prefs.setStringList(key, v.cast<String>());
        case Map v:
          await prefs.setString(key, jsonEncode(v));
      }
    }
  }

  /// Lê as configurações de um perfil direto das preferências
  /// (perfil que não está ativo), já sanitizadas pra exportar.
  static Map<String, dynamic> readTransferSettings(
    SharedPreferences prefs,
    String prefix,
  ) {
    final raw = <String, dynamic>{};
    for (final key in profileSettingKeys) {
      final value = prefs.get('$prefix$key');
      if (value == null) continue;
      if ((key == 'series_track_prefs_v1' || key == 'home_row_pins') &&
          value is String) {
        try {
          final decoded = jsonDecode(value);
          if (decoded is Map) raw[key] = decoded.cast<String, dynamic>();
        } catch (_) {}
      } else {
        raw[key] = value;
      }
    }
    return sanitizeTransferSettings(raw);
  }

  /// Aplica configurações importadas neste perfil (valida,
  /// persiste e recarrega os campos). Chaves ausentes ou
  /// inválidas mantêm o valor atual.
  Future<void> applyTransferSettings(Map<String, dynamic> input) async {
    final prefix = keyPrefix;
    final prefs = await SharedPreferences.getInstance();
    await writeTransferSettings(prefs, prefix, sanitizeTransferSettings(input));
    if (keyPrefix == prefix) await load();
  }

  /// Diagnóstico completo pra copiar e colar onde for pedir ajuda
  /// (Configurações → Sobre → Copiar diagnóstico): versão, motor
  /// libmpv/ffmpeg detectado, última reprodução e as configurações
  /// do player que afetam travamento. Sem tokens nem URLs.
  String diagnosticReport(String engineInfo) {
    final engine = switch (playerEngine) {
      PlayerEngine.internal => 'Interno (${internalPlayerEngineMode.label})',
      PlayerEngine.mpvSystem => 'MPV do sistema',
      PlayerEngine.vlc => 'VLC do sistema',
      PlayerEngine.device => 'Player do aparelho',
    };
    final decoderLabel = switch (decoder) {
      DecoderMode.gpuSafe => 'Placa de vídeo (hwdec auto-copy)',
      DecoderMode.gpuAuto => 'Placa de vídeo, auto (hwdec auto)',
      DecoderMode.cpu => 'Processador (hwdec desligado)',
    };
    final qualityLabel = switch (videoQuality) {
      VideoQuality.auto => 'Automática',
      VideoQuality.alta => 'Alta',
      VideoQuality.leve => 'Leve',
    };
    final effectiveQualities = effectiveAllowedQualities;
    final qualities = effectiveQualities.isEmpty
        ? 'nenhuma ligada'
        : [
            for (final q in SourceQuality.values)
              if (effectiveQualities.contains(q)) q.label,
          ].join(', ');
    final ceiling = deviceResolutionCeilingHeight;
    final ceilingLine = ceiling > 0
        ? 'Teto de resolução do aparelho: ${ceiling}p · '
              'opções avançadas ${advancedSettingsVisible ? 'ligadas (qualidade maior liberável na mão)' : 'desligadas (teto valendo)'}'
        : 'Teto de resolução do aparelho: sem leitura';
    return [
      'PotePlay $appVersion (beta) — diagnóstico',
      engineInfo,
      'Motor escolhido: $engine',
      'Decodificador: $decoderLabel',
      'Qualidade de reprodução: $qualityLabel',
      'Sincronia de vídeo: $videoSync',
      'Cache de rede: ${cacheSecs}s',
      'Diagnóstico sobre o vídeo: ${playbackDiagnostic ? 'ligado' : 'desligado'}',
      'Fontes: qualidades ligadas [$qualities] · hierarquia '
          '${sourceHierarchy.map((c) => c.label).join(' > ')} · busca '
          '${effectiveSourceMode == SourceSearchMode.sequential ? 'uma por vez' : 'simultânea $effectiveSourceSearchConcurrency por vez'}',
      ceilingLine,
      'Última reprodução: ${lastPlaybackDiagnostic ?? 'nenhuma ainda'}',
      'Memória: ${lastMemoryHouseReport ?? 'sem foto ainda'}',
      'RAM: ${lastRamBrainReport ?? 'cérebro sem leitura ainda'}',
      AppSettings.deviceCapabilities.line,
    ].join('\n');
  }

  /// Tema para um brilho, já com paleta, fundo e escala de texto.
  /// Destaque do player sempre derivado do esquema escuro:
  /// HUD e painéis moram sobre vídeo/barra quase preta mesmo
  /// quando o app está no tema claro.
  Color get playerAccent => ColorScheme.fromSeed(
    seedColor: palette.seed,
    brightness: Brightness.dark,
  ).primary;

  ThemeData theme(Brightness brightness, {double elementScale = 1}) {
    final dark = brightness == Brightness.dark;
    final seedScheme = ColorScheme.fromSeed(
      seedColor: palette.seed,
      brightness: brightness,
    );
    // AMOLED: preto puro no fundo e nas superfícies (cards, barras,
    // diálogos só um fio acima do preto pra não sumirem); a cor de
    // destaque da paleta fica intacta.
    final amoled = dark && amoledBlack;
    final scheme = amoled
        ? seedScheme.copyWith(
            surface: Colors.black,
            surfaceDim: Colors.black,
            surfaceBright: const Color(0xFF141414),
            surfaceContainerLowest: Colors.black,
            surfaceContainerLow: const Color(0xFF050505),
            surfaceContainer: const Color(0xFF0A0A0A),
            surfaceContainerHigh: const Color(0xFF111111),
            surfaceContainerHighest: const Color(0xFF181818),
            // Borda AMOLED: cinza neutro visível sobre o
            // preto puro (outline da paleta sumia/tingia).
            outline: const Color(0xFF737373),
            outlineVariant: const Color(0xFF595959),
          )
        : seedScheme;
    final bg = dark
        ? (amoled ? Colors.black : (palette.darkBg ?? scheme.surfaceDim))
        : (palette.lightBg ?? scheme.surface);
    // Anel só controle/teclado: toque/mouse não pintam foco
    // no tema também (botão contornado ganhava borda primary
    // ao clicar). A raiz reconstrói o tema na troca de
    // modalidade; hover/pressed seguem como retorno do mouse.
    final showFocus = showFocusRing;
    // Foco visível sem anel feio (onda 2): sobreposição no
    // formato exato do controle +, na TV, fio na mesma
    // forma (véu + borda interna). Botão PREENCHIDO usa
    // overlay/borda onSurface: onPrimary no tema escuro é
    // escuro sobre o verde claro — escurecia o Continuar e
    // a borda sumia no fundo escuro ao sair do Assistindo
    // (Leandro, 24/12/2026). Clarear + fio branco (escuro)
    // ou escurecer + fio preto (claro) se enxerga do sofá.
    WidgetStateProperty<Color?> strongOverlay({bool onFilled = false}) =>
        WidgetStateProperty.resolveWith((states) {
          // Foco neutro (onSurface/onPrimary): tingir de
          // primary derrubava o contraste do próprio texto
          // primary de botão contornado/texto/chip.
          final base = scheme.onSurface;
          if (states.contains(WidgetState.pressed)) {
            return base.withValues(
              alpha: onFilled ? PoteAlpha.focus : PoteAlpha.pressed,
            );
          }
          if (showFocus && states.contains(WidgetState.focused)) {
            return base.withValues(
              alpha: isTvLayout ? PoteAlpha.focusTv : PoteAlpha.fill,
            );
          }
          if (states.contains(WidgetState.hovered)) {
            return base.withValues(alpha: PoteAlpha.veil);
          }
          return null;
        });
    // Borda por estado: preenchido ganha fio onSurface só
    // focado na TV; contornado mantém a borda de vidro e
    // acende primary no foco (antes side:null apagava a
    // borda do OutlinedButton/SegmentedButton sempre).
    WidgetStateProperty<BorderSide?> filledSide() =>
        WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused) && showFocus
              ? BorderSide(color: scheme.onSurface, width: 2)
              : const BorderSide(color: Colors.transparent, width: 2),
        );
    // Texto/elevado não tinham borda nenhuma: só o véu, que
    // sumia do sofá. Borda interna onSurface 4px na TV,
    // largura reservada pra não deslocar o rótulo.
    WidgetStateProperty<BorderSide?> plainSide() =>
        WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused) && showFocus
              ? BorderSide(color: scheme.onSurface, width: 2)
              : const BorderSide(color: Colors.transparent, width: 2),
        );
    WidgetStateProperty<BorderSide?> outlinedSide(Color idle) =>
        WidgetStateProperty.resolveWith(
          (states) => showFocus && states.contains(WidgetState.focused)
              ? BorderSide(color: scheme.primary, width: isTvLayout ? 2 : 1)
              : BorderSide(color: idle),
        );
    final tokens = PoteThemeTokens.fromScheme(scheme, page: bg, dark: dark);
    // Proporção da dock em toda a interface (Leandro,
    // 27/12/2026): TV/PC desenham botão/chip em 36, ícone
    // 18 e texto 14; celular mantém 40 de alvo de dedo.
    // Tap target padded reservava 48 invisíveis no layout.
    final es = PoteType.clampUiScale(elementScale);
    final controlH =
        (isTvLayout ? PoteSpace.controlHeight : PoteSpace.visualControlHeight) *
        es;
    EdgeInsets scaledPadding(EdgeInsets p) => EdgeInsets.fromLTRB(
      p.left * es,
      p.top * es,
      p.right * es,
      p.bottom * es,
    );
    final buttonPadding = scaledPadding(
      isTvLayout ? PoteSpace.tvButton : PoteSpace.button,
    );
    final chipPadding = scaledPadding(
      isTvLayout ? PoteSpace.tvChip : PoteSpace.chip,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      extensions: [tokens, PoteGeometry(geometry)],
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      // Destaque forte (Leandro, 18/12/2026): o realce era
      // sutil demais — quem tem problema de visão ou navega
      // na TV de longe precisa ver onde o foco/mouse está.
      // Na TV, UMA pintura só: moldura/foco global/botão do
      // tema já pintam preenchimento + borda no raio exato.
      // focusColor forte aqui era o segundo véu somado em
      // InkWell/ListTile/chip (branco triplicado com moldura
      // aninhada). Fora da TV ele segue sendo o destaque do
      // teclado em card/linha sem moldura.
      focusColor: isTvLayout || !showFocus
          ? Colors.transparent
          : scheme.onSurface.withValues(alpha: PoteAlpha.fill),
      hoverColor: scheme.onSurface.withValues(alpha: PoteAlpha.veil),
      appBarTheme: AppBarTheme(
        toolbarHeight: 56 * es,
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              iconSize: 18 * es,
              textStyle: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 14 * es,
                fontWeight: FontWeight.w600,
              ),
              backgroundColor: tokens.accent,
              foregroundColor: tokens.onAccent,
              padding: buttonPadding,
              minimumSize: Size(0, controlH),
              visualDensity: VisualDensity.standard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(geometry.radii.button),
              ),
            ).copyWith(
              overlayColor: strongOverlay(onFilled: true),
              side: filledSide(),
            ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          iconSize: 18 * es,
          textStyle: TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14 * es,
            fontWeight: FontWeight.w600,
          ),
          padding: buttonPadding,
          minimumSize: Size(0, controlH),
          visualDensity: VisualDensity.standard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(geometry.radii.button),
          ),
        ).copyWith(overlayColor: strongOverlay(), side: plainSide()),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              iconSize: 18 * es,
              textStyle: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 14 * es,
                fontWeight: FontWeight.w600,
              ),
              foregroundColor: tokens.accent,
              backgroundColor: tokens.glass,
              side: BorderSide(color: tokens.glassBorder),
              padding: buttonPadding,
              minimumSize: Size(0, controlH),
              visualDensity: VisualDensity.standard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(geometry.radii.button),
              ),
            ).copyWith(
              overlayColor: strongOverlay(),
              side: outlinedSide(tokens.glassBorder),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          iconSize: 18 * es,
          textStyle: TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14 * es,
            fontWeight: FontWeight.w600,
          ),
          foregroundColor: tokens.accent,
          padding: buttonPadding,
          minimumSize: Size(0, controlH),
          visualDensity: VisualDensity.standard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(geometry.radii.button),
          ),
        ).copyWith(overlayColor: strongOverlay(), side: plainSide()),
      ),
      iconButtonTheme: IconButtonThemeData(
        style:
            IconButton.styleFrom(
              minimumSize: Size(controlH, controlH),
              fixedSize: Size(controlH, controlH),
              padding: EdgeInsets.all(9 * es),
              // IconButton padded infla o layout pra 48 mesmo
              // com fixedSize 40; fora da TV o alvo é os
              // próprios 40 desenhados.
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              iconSize: 18 * es,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(geometry.radii.button),
              ),
            ).copyWith(
              overlayColor: strongOverlay(),
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused) && showFocus
                    ? BorderSide(color: scheme.onSurface, width: 2)
                    : const BorderSide(color: Colors.transparent, width: 2),
              ),
            ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.card),
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: PoteSpace.md * es),
        minTileHeight: (isTvLayout ? PoteSpace.controlHeight : 44) * es,
        selectedColor: scheme.primary,
        selectedTileColor: scheme.primary.withValues(alpha: PoteAlpha.selected),
        // SwitchListTile focado na TV: só o overlay global
        // pinta a linha inteira (focusColor transparente na
        // TV pra não somar o segundo véu).
      ),
      chipTheme: ChipThemeData(
        padding: chipPadding,
        labelPadding: EdgeInsets.symmetric(horizontal: PoteSpace.xxs * es),
        // Sem checkmark: ele aparecia/sumia e deslocava o
        // rótulo; seleção é cor + semântica de selecionado.
        showCheckmark: false,
        // Família explícita: estilo solto sem família cai
        // na fonte de teste (barra) e pode divergir do resto
        // do tema em aparelho sem Roboto padrão.
        labelStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: tokens.onAccentContainer,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.chip),
        ),
        side: BorderSide(color: tokens.glassBorder),
        backgroundColor: tokens.glass,
        selectedColor: tokens.accentContainer.withValues(
          alpha: PoteAlpha.fakeGlassStrong,
        ),
        checkmarkColor: tokens.onAccentContainer,
      ),
      switchTheme: SwitchThemeData(
        // Na TV a linha/moldura já pinta; overlay + contorno
        // do interruptor eram pintura extra dentro dela.
        overlayColor: isTvLayout
            ? const WidgetStatePropertyAll(Colors.transparent)
            : strongOverlay(),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) =>
              showFocus && !isTvLayout && states.contains(WidgetState.focused)
              ? scheme.primary
              : scheme.outline,
        ),
        trackOutlineWidth: const WidgetStatePropertyAll(1.0),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => showFocus && states.contains(WidgetState.focused)
              ? scheme.primary
              : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => showFocus && states.contains(WidgetState.focused)
              ? scheme.primary.withValues(alpha: PoteAlpha.pressed)
              : null,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        overlayColor: isTvLayout
            ? const WidgetStatePropertyAll(Colors.transparent)
            : strongOverlay(),
        side: BorderSide(color: scheme.outline, width: 1),
      ),
      radioTheme: RadioThemeData(
        overlayColor: isTvLayout
            ? const WidgetStatePropertyAll(Colors.transparent)
            : strongOverlay(),
      ),
      sliderTheme: SliderThemeData(
        overlayColor: scheme.primary.withValues(
          alpha: isTvLayout ? PoteAlpha.focusTv : PoteAlpha.focus,
        ),
        thumbColor: scheme.primary,
        activeTrackColor: scheme.primary,
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.card),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.glass,
        // Mesmo alinhamento do TvTextField pros campos crus
        // (canais/player/transferência): padding simétrico e
        // caixa de ícone de 48, texto centrado com o ícone.
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 16 * es,
          vertical: (isTvLayout ? 14 : 10) * es,
        ),
        prefixIconConstraints: BoxConstraints(
          minWidth: controlH,
          minHeight: controlH,
        ),
        suffixIconConstraints: BoxConstraints(
          minWidth: controlH,
          minHeight: controlH,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(geometry.radii.field),
          borderSide: BorderSide(color: tokens.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(geometry.radii.field),
          borderSide: BorderSide(color: tokens.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(geometry.radii.field),
          borderSide: BorderSide(
            color: scheme.primary,
            width: isTvLayout ? 3 : 2,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.glassStrong,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.panel),
          side: BorderSide(color: tokens.glassBorder),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.glassStrong,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(geometry.radii.panel),
          ),
          side: BorderSide(color: tokens.glassBorder),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.glassStrong,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.card),
          side: BorderSide(color: tokens.glassBorder),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        actionTextColor: scheme.inversePrimary,
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.all(PoteSpace.md),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.panel),
          side: BorderSide(color: tokens.glassBorder),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: scheme.surfaceContainerHighest,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style:
            SegmentedButton.styleFrom(
              iconSize: 18 * es,
              textStyle: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 14 * es,
                fontWeight: FontWeight.w600,
              ),
              minimumSize: Size(0, controlH),
              padding: buttonPadding,
              visualDensity: VisualDensity.standard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(geometry.radii.button),
              ),
            ).copyWith(
              overlayColor: strongOverlay(),
              side: outlinedSide(scheme.outline),
              // Selecionado é accentContainer; foco é só o
              // véu neutro — focado não parece selecionado.
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? tokens.accentContainer
                    : null,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? tokens.onAccentContainer
                    : scheme.onSurface,
              ),
            ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.card),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        indicatorColor: tokens.accentContainer,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: PoteRadius.pill(geometry.radii),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: PoteType.caption,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22 * es,
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      // Base sem escala: quem escala é o PoteTextScaler da
      // raiz (fontScale × uiScale, piso 12), pra literal de
      // tela seguir a mesma fonte que o tema.
      textTheme: PoteType.textTheme(1),
    );
  }
}

/// Instância global das configurações (tema, layout, player),
/// aplicadas na hora.
final appSettings = AppSettings();
