import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'extensions.dart';

/// Estilo de interface: vidro (blur leve, pegada macOS/iOS) ou Material 3.
enum UiStyle { glass, material }

/// Layout forçado ou automático pela largura da janela.
enum LayoutMode { auto, pc, phone }

/// Qualidade de reprodução: automática (equilíbrio), alta (escala
/// caprichada) ou leve (pra hardware fraco não travar).
enum VideoQuality { auto, alta, leve }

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
  Palette('verde', 'Verde PotePlay', Color(0xFF2ECC71)),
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

/// Configurações do app, persistidas localmente e aplicadas na hora.
class AppSettings extends ChangeNotifier {
  /// Prefixo das chaves do perfil ativo ('' = perfil padrão, legado).
  String keyPrefix = '';

  UiStyle style = UiStyle.material;
  bool blur = false; // leveza TV: blur fora por padrão
  ThemeMode themeMode = ThemeMode.dark;
  String paletteId = 'verde';
  double fontScale = 1.0; // tamanho do texto
  double uiScale = 1.0; // escala da interface
  LayoutMode layout = LayoutMode.auto;

  /// Busca de fontes: uma por vez (padrão) ou simultânea.
  SourceSearchMode sourceMode = SourceSearchMode.sequential;

  /// Carrosséis de catálogo de extensão na Home, opt-in por perfil:
  /// chaves 'addonId|tipo|catalogo'. Padrão vazio = só Simkl.
  Set<String> homeCatalogs = {};

  /// Decodificação por hardware (hwdec). Ligada por padrão: numa
  /// APU como o Ryzen 4600G, tirar o decode da CPU é o que evita
  /// a queda de FPS.
  bool hwdec = true;

  /// Qualidade/escala do vídeo no player.
  VideoQuality videoQuality = VideoQuality.auto;

  /// Prévia de canal na grade. Desligada por padrão (leveza: no
  /// Arvio a prévia automática pesava na TV).
  bool channelPreview = false;

  Palette get palette =>
      palettes.firstWhere((p) => p.id == paletteId, orElse: () => palettes[0]);

  bool get glassActive => style == UiStyle.glass;

  Future<void> loadForProfile(String profileId) async {
    keyPrefix = profileId == 'padrao' ? '' : 'profile_${profileId}_';
    // Volta aos padrões antes de ler: perfil novo não herda o anterior.
    style = UiStyle.material;
    blur = false;
    themeMode = ThemeMode.dark;
    paletteId = 'verde';
    fontScale = 1.0;
    uiScale = 1.0;
    layout = LayoutMode.auto;
    sourceMode = SourceSearchMode.sequential;
    homeCatalogs = {};
    channelPreview = false;
    hwdec = true;
    videoQuality = VideoQuality.auto;
    await load();
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    style = p.getString('${keyPrefix}ui_style') == 'glass'
        ? UiStyle.glass
        : UiStyle.material;
    blur = p.getBool('${keyPrefix}ui_blur') ?? false;
    themeMode = switch (p.getString('${keyPrefix}theme_mode')) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    paletteId = p.getString('${keyPrefix}palette') ?? 'verde';
    fontScale = p.getDouble('${keyPrefix}font_scale') ?? 1.0;
    uiScale = p.getDouble('${keyPrefix}ui_scale') ?? 1.0;
    sourceMode = p.getString('${keyPrefix}source_mode') == 'simultaneous'
        ? SourceSearchMode.simultaneous
        : SourceSearchMode.sequential;
    homeCatalogs = (p.getStringList('${keyPrefix}home_catalogs') ?? const [])
        .toSet();
    channelPreview = p.getBool('${keyPrefix}channel_preview') ?? false;
    hwdec = p.getBool('${keyPrefix}hwdec') ?? true;
    videoQuality = switch (p.getString('${keyPrefix}video_quality')) {
      'alta' => VideoQuality.alta,
      'leve' => VideoQuality.leve,
      _ => VideoQuality.auto,
    };
    layout = switch (p.getString('${keyPrefix}layout_mode')) {
      'pc' => LayoutMode.pc,
      'phone' => LayoutMode.phone,
      _ => LayoutMode.auto,
    };
    notifyListeners();
  }

  Future<void> _save(String key, Object value) async {
    final p = await SharedPreferences.getInstance();
    switch (value) {
      case String v:
        await p.setString('$keyPrefix$key', v);
      case bool v:
        await p.setBool('$keyPrefix$key', v);
      case double v:
        await p.setDouble('$keyPrefix$key', v);
    }
  }

  void setStyle(UiStyle v) {
    style = v;
    _save('ui_style', v.name);
    notifyListeners();
  }

  void setBlur(bool v) {
    blur = v;
    _save('ui_blur', v);
    notifyListeners();
  }

  void setThemeMode(ThemeMode v) {
    themeMode = v;
    _save('theme_mode', v.name);
    notifyListeners();
  }

  void setPalette(String id) {
    paletteId = id;
    _save('palette', id);
    notifyListeners();
  }

  void setFontScale(double v) {
    fontScale = v;
    _save('font_scale', v);
    notifyListeners();
  }

  void setUiScale(double v) {
    uiScale = v;
    _save('ui_scale', v);
    notifyListeners();
  }

  void setSourceMode(SourceSearchMode v) {
    sourceMode = v;
    _save('source_mode', v.name);
    notifyListeners();
  }

  static String catalogKey(String addonId, String type, String catalogId) =>
      '$addonId|$type|$catalogId';

  bool catalogOnHome(String addonId, String type, String catalogId) =>
      homeCatalogs.contains(catalogKey(addonId, type, catalogId));

  Future<void> setCatalogOnHome(
    String addonId,
    String type,
    String catalogId,
    bool on,
  ) async {
    final key = catalogKey(addonId, type, catalogId);
    on ? homeCatalogs.add(key) : homeCatalogs.remove(key);
    final p = await SharedPreferences.getInstance();
    await p.setStringList('${keyPrefix}home_catalogs', homeCatalogs.toList());
    notifyListeners();
  }

  void setChannelPreview(bool v) {
    channelPreview = v;
    _save('channel_preview', v);
    notifyListeners();
  }

  void setHwdec(bool v) {
    hwdec = v;
    _save('hwdec', v);
    notifyListeners();
  }

  void setVideoQuality(VideoQuality v) {
    videoQuality = v;
    _save('video_quality', v.name);
    notifyListeners();
  }

  void setLayout(LayoutMode v) {
    layout = v;
    _save('layout_mode', v.name);
    notifyListeners();
  }

  /// Tema para um brilho, já com paleta, fundo e escala de texto.
  ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.seed,
      brightness: brightness,
    );
    final bg = dark
        ? (palette.darkBg ?? Colors.black)
        : (palette.lightBg ?? scheme.surface);
    TextStyle s(double size, [FontWeight? w]) =>
        TextStyle(fontSize: size * fontScale, fontWeight: w);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      visualDensity: VisualDensity.compact,
      appBarTheme: AppBarTheme(
        backgroundColor: glassActive ? bg.withValues(alpha: 0.6) : bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: glassActive
            ? scheme.surfaceContainer.withValues(alpha: 0.65)
            : null,
      ),
      cardTheme: CardThemeData(
        color: glassActive
            ? scheme.surfaceContainer.withValues(alpha: 0.55)
            : null,
        elevation: glassActive ? 0 : null,
      ),
      textTheme: TextTheme(
        titleLarge: s(20, FontWeight.w600),
        titleMedium: s(15, FontWeight.w600),
        bodyMedium: s(13),
        bodySmall: s(12),
        labelSmall: s(11),
      ),
    );
  }
}

/// Superfície de vidro: translúcida sempre; blur só se ligado nas
/// configurações (custa processamento — TV fraca agradece desligado).
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.settings, required this.child});
  final AppSettings settings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer.withValues(alpha: 0.65),
        border: Border(
          right: BorderSide(color: scheme.outlineVariant.withValues(alpha: .5)),
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: .5)),
        ),
      ),
      child: child,
    );
    if (!settings.blur) return content;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: content,
      ),
    );
  }
}

/// Instância global das configurações (tema, layout, player),
/// aplicadas na hora.
final appSettings = AppSettings();
