import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'extensions.dart';
import 'languages.dart';

/// Layout forçado ou automático pela largura da janela.
enum LayoutMode { auto, pc, phone, tv }

/// Onde mora a navegação principal no modo TV (Leandro, 16/12/2026):
/// coluna estreita à esquerda ou cabeçalho no topo com os ícones
/// no meio. PC mantém a coluna; celular, a barra inferior.
enum NavPlacement { side, top }

extension NavPlacementX on NavPlacement {
  String get label => switch (this) {
    NavPlacement.side => 'Coluna à esquerda',
    NavPlacement.top => 'Cabeçalho no topo',
  };
}

/// Qualidade de reprodução: automática (equilíbrio), alta (escala
/// caprichada) ou leve (pra hardware fraco não travar).
enum VideoQuality { auto, alta, leve }

/// Decodificador: placa de vídeo (seguro/automático) ou processador.
enum DecoderMode { gpuSafe, gpuAuto, cpu }

/// Pular abertura/encerramento: automático, só botão ou desligado.
enum SkipMode { auto, button, off }

/// Motor de reprodução: interno (libmpv embutido, padrão), MPV ou
/// VLC do sistema, ou player do aparelho (Android). Externo abre
/// em janela própria — embutir MPV/VLC na janela do Flutter no
/// Linux não é viável de forma simples; em troca, a fluidez é a
/// do programa maduro dele.
enum PlayerEngine { internal, mpvSystem, vlc, device }

/// Geometria da interface: o quanto o app é quadrado ou
/// arredondado (Leandro, 15/12/2026). Padrão = arredondado
/// atual do Material 3.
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
    GeometryPreset.suave => (button: 8, chip: 6, card: 8, field: 6, panel: 12),
    GeometryPreset.arredondado => (
      button: 999,
      chip: 8,
      card: 12,
      field: 4,
      panel: 28,
    ),
    GeometryPreset.redondo => (
      button: 999,
      chip: 999,
      card: 24,
      field: 16,
      panel: 32,
    ),
  };

  /// Escala um raio fixo do código (pôster, miniatura...).
  double scale(double current) => switch (this) {
    GeometryPreset.quadrado => 0,
    GeometryPreset.suave => current * 0.6,
    GeometryPreset.arredondado => current,
    GeometryPreset.redondo => current * 1.8,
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

  /// Posição da navegação no modo TV (coluna ou cabeçalho).
  NavPlacement navPlacement = NavPlacement.side;

  /// Busca de fontes: uma por vez (padrão) ou simultânea.
  SourceSearchMode sourceMode = SourceSearchMode.sequential;

  /// Assistir automático: OK rápido num episódio (TV) busca a
  /// fonte pelas configurações (modo/qualidade/prioridade) e
  /// reproduz direto. Desligado, OK abre a folha de Fontes.
  bool autoPlayEpisode = true;

  /// Qualidades de fonte que aparecem (cada uma liga/desliga
  /// sozinha; padrão tudo ligado — teto de resolução é só
  /// desmarcar as maiores, ex.: TV 1080p desmarca 4K).
  Set<SourceQuality> allowedQualities = {...SourceQuality.values};

  /// Ordem das fontes ligadas: melhor qualidade ou melhor sinal.
  SourcePriority sourcePriority = SourcePriority.quality;

  /// Carrosséis de catálogo de extensão na Home, opt-in por perfil:
  /// chaves 'addonId|tipo|catalogo'. Padrão vazio = só Simkl.
  Set<String> homeCatalogs = {};

  /// Ordem dos carrosséis da tela inicial (deste perfil).
  /// Chaves: simkl:history/anime/movies/tv/calendar ou
  /// ext:ID.
  List<String> homeRows = [...defaultHomeRows];
  static const defaultHomeRows = [
    'simkl:history',
    'simkl:anime',
    'simkl:movies',
    'simkl:tv',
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

  /// Diagnóstico de reprodução sobre o vídeo (codec, hwdec real,
  /// fps, frames descartados). Desligado por padrão.
  bool playbackDiagnostic = false;

  /// Último diagnóstico coletado no player interno (Sobre mostra).
  String? lastPlaybackDiagnostic;

  /// Sincronia vídeo/áudio do mpv (video-sync). 'audio' é o
  /// padrão do mpv puro; display-resample pode suavizar em
  /// algumas telas, display-adrop descarta áudio pra acompanhar.
  String videoSync = 'audio';

  /// Prévia de canal na grade. Desligada por padrão (leveza: no
  /// Arvio a prévia automática pesava na TV).
  bool channelPreview = false;

  Palette get palette =>
      palettes.firstWhere((p) => p.id == paletteId, orElse: () => palettes[0]);

  Future<void> loadForProfile(String profileId) async {
    keyPrefix = profileId == 'padrao' ? '' : 'profile_${profileId}_';
    // Volta aos padrões antes de ler: perfil novo não herda o anterior.
    themeMode = ThemeMode.dark;
    paletteId = 'verde';
    amoledBlack = false;
    geometry = GeometryPreset.redondo;
    fontScale = 1.0;
    uiScale = 1.0;
    layout = LayoutMode.auto;
    navPlacement = NavPlacement.side;
    sourceMode = SourceSearchMode.sequential;
    autoPlayEpisode = true;
    allowedQualities = {...SourceQuality.values};
    sourcePriority = SourcePriority.quality;
    homeCatalogs = {};
    homeRows = [...defaultHomeRows];
    channelPreview = false;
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
    playbackDiagnostic = false;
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
    fontScale = p.getDouble('${keyPrefix}font_scale') ?? 1.0;
    uiScale = p.getDouble('${keyPrefix}ui_scale') ?? 1.0;
    sourceMode = p.getString('${keyPrefix}source_mode') == 'simultaneous'
        ? SourceSearchMode.simultaneous
        : SourceSearchMode.sequential;
    autoPlayEpisode = p.getBool('${keyPrefix}auto_play_episode') ?? true;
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
    homeCatalogs = (p.getStringList('${keyPrefix}home_catalogs') ?? const [])
        .toSet();
    homeRows =
        p.getStringList('${keyPrefix}home_rows') ??
        [...defaultHomeRows, for (final k in homeCatalogs) 'ext:$k'];
    channelPreview = p.getBool('${keyPrefix}channel_preview') ?? false;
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
    // o primeiro código vira o primário.
    audioPrimary =
        p.getString('${keyPrefix}audio_primary') ??
        migrateOldLang(p.getString('${keyPrefix}audio_lang')) ??
        'pt';
    audioSecondary = p.getString('${keyPrefix}audio_secondary');
    subPrimary =
        p.getString('${keyPrefix}sub_primary') ??
        migrateOldLang(p.getString('${keyPrefix}sub_lang')) ??
        'pt';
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
    playbackDiagnostic = p.getBool('${keyPrefix}playback_diagnostic') ?? false;
    lastPlaybackDiagnostic = p.getString('${keyPrefix}last_diagnostic');
    videoSync = p.getString('${keyPrefix}video_sync') ?? 'audio';
    layout = switch (p.getString('${keyPrefix}layout_mode')) {
      'pc' => LayoutMode.pc,
      'phone' => LayoutMode.phone,
      'tv' => LayoutMode.tv,
      _ => LayoutMode.auto,
    };
    navPlacement = p.getString('${keyPrefix}nav_placement') == 'top'
        ? NavPlacement.top
        : NavPlacement.side;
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
      case int v:
        await p.setInt('$keyPrefix$key', v);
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

  void setAutoPlayEpisode(bool v) {
    autoPlayEpisode = v;
    _save('auto_play_episode', v);
    notifyListeners();
  }

  void setQualityAllowed(SourceQuality quality, bool allowed) {
    allowed ? allowedQualities.add(quality) : allowedQualities.remove(quality);
    SharedPreferences.getInstance().then(
      (p) => p.setStringList(
        '${keyPrefix}source_qualities',
        allowedQualities.map((q) => q.name).toList(),
      ),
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
    final p = await SharedPreferences.getInstance();
    await p.setStringList('${keyPrefix}home_rows', homeRows);
    await p.setStringList('${keyPrefix}home_catalogs', homeCatalogs.toList());
    notifyListeners();
  }

  void addHomeRow(String key) {
    if (!homeRows.contains(key)) homeRows.add(key);
    _saveHomeRows();
  }

  void removeHomeRow(String key) {
    homeRows.remove(key);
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

  void setChannelPreview(bool v) {
    channelPreview = v;
    _save('channel_preview', v);
    notifyListeners();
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

  Future<void> _saveLang(String key, String? v) async {
    final p = await SharedPreferences.getInstance();
    if (v == null) {
      await p.remove('$keyPrefix$key');
    } else {
      await p.setString('$keyPrefix$key', v);
    }
  }

  void setAudioPrimary(String? v) {
    audioPrimary = v;
    _saveLang('audio_primary', v);
    notifyListeners();
  }

  void setAudioSecondary(String? v) {
    audioSecondary = v;
    _saveLang('audio_secondary', v);
    notifyListeners();
  }

  void setSubPrimary(String? v) {
    subPrimary = v;
    _saveLang('sub_primary', v);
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

  /// Diagnóstico completo pra copiar e colar onde for pedir ajuda
  /// (Configurações → Sobre → Copiar diagnóstico): versão, motor
  /// libmpv/ffmpeg detectado, última reprodução e as configurações
  /// do player que afetam travamento. Sem tokens nem URLs.
  String diagnosticReport(String engineInfo) {
    final engine = switch (playerEngine) {
      PlayerEngine.internal => 'Interno (libmpv embutido)',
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
    final qualities = allowedQualities.isEmpty
        ? 'nenhuma ligada'
        : [
            for (final q in SourceQuality.values)
              if (allowedQualities.contains(q)) q.label,
          ].join(', ');
    return [
      'PotePlay $appVersion (beta) — diagnóstico',
      engineInfo,
      'Motor escolhido: $engine',
      'Decodificador: $decoderLabel',
      'Qualidade de reprodução: $qualityLabel',
      'Sincronia de vídeo: $videoSync',
      'Cache de rede: ${cacheSecs}s',
      'Diagnóstico sobre o vídeo: ${playbackDiagnostic ? 'ligado' : 'desligado'}',
      'Fontes: qualidades ligadas [$qualities] · prioridade '
          '${sourcePriority == SourcePriority.quality ? 'melhor qualidade' : 'melhor sinal'}',
      'Última reprodução: ${lastPlaybackDiagnostic ?? 'nenhuma ainda'}',
    ].join('\n');
  }

  /// Tema para um brilho, já com paleta, fundo e escala de texto.
  ThemeData theme(Brightness brightness) {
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
          )
        : seedScheme;
    final bg = dark
        ? (amoled ? Colors.black : (palette.darkBg ?? Colors.black))
        : (palette.lightBg ?? scheme.surface);
    TextStyle s(double size, [FontWeight? w]) =>
        TextStyle(fontSize: size * fontScale, fontWeight: w);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      visualDensity: VisualDensity.compact,
      // TV: foco bem visível pra navegar só com direcionais.
      focusColor: layout == LayoutMode.tv
          ? scheme.primary.withValues(alpha: 0.35)
          : null,
      hoverColor: layout == LayoutMode.tv
          ? scheme.primary.withValues(alpha: 0.18)
          : null,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(geometry.radii.button),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(geometry.radii.button),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(geometry.radii.button),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(geometry.radii.button),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.chip),
        ),
      ),
      cardTheme: CardThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.card),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(geometry.radii.field),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(geometry.radii.field),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(geometry.radii.field),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.panel),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(geometry.radii.panel),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.card),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(geometry.radii.button),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(geometry.radii.card),
        ),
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

/// Instância global das configurações (tema, layout, player),
/// aplicadas na hora.
final appSettings = AppSettings();
