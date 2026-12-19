import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cores do sistema (Leandro, 19/12/2026): opção "Sistema"
/// junto das paletas, sem ajuste manual — nada de pedir pra
/// IA criar arquivo como ele teve de fazer pro Irori.
///
/// Linux: detecta sozinho os lugares conhecidos, nessa ordem:
/// caminho manual (reserva) → Noctalia
/// (~/.config/noctalia/colors.json) → pywal/wallust
/// (~/.cache/wal/colors.json; wallust escreve no formato/
/// caminho do pywal). Matugen não tem arquivo de saída
/// padrão, então não é detectável sozinho. Arquivo observado:
/// mudou a cor do sistema, o app recarrega.
/// Android/Windows/Linux GTK: pacote dynamic_system_colors
/// (Material You / accent / @theme_selected_bg_color), lido
/// em main.dart e guardado aqui como reserva.
class SystemColors {
  SystemColors._();
  static final SystemColors instance = SystemColors._();

  /// Seed atual vinda de arquivo JSON (Linux) ou do pacote.
  final ValueNotifier<Color?> seed = ValueNotifier<Color?>(null);

  /// Fundo sugerido pelo arquivo (pywal special.background /
  /// Noctalia surface), quando houver.
  final ValueNotifier<Color?> background = ValueNotifier<Color?>(null);

  /// De onde veio (pra mostrar nas Configurações).
  final ValueNotifier<String?> source = ValueNotifier<String?>(null);

  StreamSubscription<FileSystemEvent>? _watch;
  String? _watchedPath;

  static Color? parseHex(Object? v) {
    if (v is! String) return null;
    var s = v.trim().replaceFirst('#', '');
    if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
    if (s.length == 6) s = 'FF$s';
    if (s.length != 8) return null;
    final n = int.tryParse(s, radix: 16);
    return n == null ? null : Color(n);
  }

  /// Extrai (seed, fundo) de um JSON de paleta conhecido:
  /// Noctalia (mPrimary/mSurface ou primary/surface, com ou
  /// sem dark/light), pywal/wallust (special + colors.colorN)
  /// ou JSON plano (accent/primary + background).
  static (Color?, Color?) parsePaletteJson(Map<String, dynamic> j) {
    Map<String, dynamic> mapOf(Object? v) =>
        v is Map ? v.cast<String, dynamic>() : const {};
    // Noctalia v5: {"dark": {...}, "light": {...}}
    for (final variant in ['dark', 'light']) {
      final inner = mapOf(j[variant]);
      if (inner.isNotEmpty) {
        final r = parsePaletteJson(inner);
        if (r.$1 != null) return r;
      }
    }
    final seed =
        parseHex(j['mPrimary']) ??
        parseHex(j['primary']) ??
        parseHex(j['accent']) ??
        parseHex(j['color4']) ??
        parseHex(mapOf(j['colors'])['color4']) ??
        parseHex(mapOf(j['colors'])['color2']);
    final bg =
        parseHex(j['mSurface']) ??
        parseHex(j['surface']) ??
        parseHex(j['background']) ??
        parseHex(mapOf(j['special'])['background']);
    return (seed, bg);
  }

  /// Variante clara/escura de uma cor do sistema (Leandro,
  /// 19/12/2026): captura uma vez, gera as duas mantendo a
  /// matiz; tema escuro usa a escura mesmo com sistema claro
  /// (antes fundo claro + texto claro = contraste quebrado).
  static Color variantFor(Color color, Brightness brightness) {
    final hsl = HSLColor.fromColor(color);
    final dark = brightness == Brightness.dark;
    final lightness = dark
        ? hsl.lightness.clamp(0.07, 0.16)
        : hsl.lightness.clamp(0.90, 0.97);
    // Fundo é superfície, não destaque: saturação contida.
    final saturation = hsl.saturation.clamp(0.0, dark ? 0.45 : 0.35);
    return hsl
        .withLightness(lightness.toDouble())
        .withSaturation(saturation.toDouble())
        .toColor();
  }

  List<String> _candidatePaths(String? manual) {
    final home = Platform.environment['HOME'] ?? '';
    final xdgConfig = Platform.environment['XDG_CONFIG_HOME'];
    final xdgCache = Platform.environment['XDG_CACHE_HOME'];
    return [
      if (manual != null && manual.trim().isNotEmpty)
        manual.trim().replaceFirst('~/', '$home/'),
      '${xdgConfig ?? '$home/.config'}/noctalia/colors.json',
      '${xdgCache ?? '$home/.cache'}/wal/colors.json',
    ];
  }

  /// Lê o primeiro arquivo conhecido que existir e observa
  /// mudanças nele. Sem arquivo: seed fica pro pacote
  /// dynamic_system_colors preencher (Android/Windows/GTK).
  Future<void> refresh() async {
    if (!Platform.isLinux) return;
    final prefs = await SharedPreferences.getInstance();
    final manual = prefs.getString('system_colors_path');
    for (final path in _candidatePaths(manual)) {
      try {
        final file = File(path);
        if (!await file.exists()) continue;
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is! Map) continue;
        final (seedColor, bg) = parsePaletteJson(
          decoded.cast<String, dynamic>(),
        );
        if (seedColor == null) continue;
        seed.value = seedColor;
        background.value = bg;
        source.value = path.contains('noctalia')
            ? 'Noctalia'
            : path.contains('/wal/')
            ? 'pywal/wallust'
            : 'arquivo manual';
        _watchFile(path);
        return;
      } catch (_) {
        // Arquivo ilegível não derruba o tema: tenta o próximo.
      }
    }
  }

  void _watchFile(String path) {
    if (_watchedPath == path) return;
    _watchedPath = path;
    _watch?.cancel();
    try {
      _watch = File(path).watch().listen((_) {
        // Escritores costumam trocar o arquivo: relê com folga.
        Future<void>.delayed(const Duration(milliseconds: 300), refresh);
      }, onError: (_) {});
    } catch (_) {}
  }

  /// Seed vinda do pacote (Android Material You, Windows
  /// accent, Linux GTK) — só vale se nenhum arquivo JSON
  /// conhecido mandou (Noctalia/pywal têm prioridade no Linux).
  void setPackageSeed(Color? color, String label) {
    if (color == null || source.value != null) return;
    seed.value = color;
    source.value = label;
  }
}
