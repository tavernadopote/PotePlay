import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'extensions.dart';
import 'languages.dart';
import 'settings.dart';
import 'simkl.dart';

/// Progresso local de reprodução (continuar de onde parou).
/// Chave: título/episódio; valor: segundos assistidos + duração.
class PlaybackProgress {
  static String keyFor(MediaItem item, EpisodeItem? episode) {
    final id = item.simklId?.toString() ?? item.title;
    return 'progress_${item.endpointType}_${id}_${episode?.key ?? 'filme'}';
  }

  static Future<Duration?> load(MediaItem item, EpisodeItem? episode) async {
    final p = await SharedPreferences.getInstance();
    final secs = p.getInt(keyFor(item, episode));
    if (secs == null || secs < 30) return null;
    return Duration(seconds: secs);
  }

  static Future<void> save(
    MediaItem item,
    EpisodeItem? episode,
    Duration position,
    Duration duration,
  ) async {
    final p = await SharedPreferences.getInstance();
    // Perto do fim: limpa, pra próxima vez começar do zero.
    if (duration > Duration.zero &&
        position.inSeconds > duration.inSeconds * 0.95) {
      await p.remove(keyFor(item, episode));
    } else {
      await p.setInt(keyFor(item, episode), position.inSeconds);
    }
  }
}

/// Segmento de abertura/encerramento detectado dos capítulos do arquivo.
class SkipSegment {
  const SkipSegment(this.start, this.end, {required this.isEnding});
  final Duration start;
  final Duration end;
  final bool isEnding;
}

/// Headers de reprodução. Live (Pluto e afins) barra
/// User-Agent desconhecido — o stream fica carregando pra
/// sempre, enquanto o Arvio (UA de player conhecido) abre na
/// hora. Canal ao vivo sem UA próprio usa UA de navegador;
/// UA que a lista/canal exige sempre vence. VOD mantém o UA
/// do app (fontes de extensão já funcionam assim).
Map<String, String> playbackHeaders(
  Map<String, String> sourceHeaders, {
  required bool isLive,
}) {
  final hasUa = sourceHeaders.keys.any(
    (k) => k.toLowerCase() == 'user-agent',
  );
  return {
    if (!hasUa)
      'User-Agent': isLive
          ? 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                '(KHTML, like Gecko) Chrome/124.0 Safari/537.36'
          : appUserAgent,
    ...sourceHeaders,
  };
}

/// Identidade HTTP separada do jeito que o mpv espera:
/// User-Agent e Referer vão nas propriedades próprias
/// (`user-agent`/`referrer`), NÃO em `http-header-fields` —
/// lá dentro eles viram um segundo cabeçalho ao lado do UA
/// padrão do libmpv, e o servidor pode barrar pelo primeiro
/// que lê (foi o que manteve o Pluto sem abrir mesmo com UA
/// de navegador nos headers). O resto continua header comum.
({String userAgent, String? referrer, Map<String, String> headers})
playbackIdentity(Map<String, String> sourceHeaders, {required bool isLive}) {
  String? ua;
  String? referrer;
  final rest = <String, String>{};
  for (final e in sourceHeaders.entries) {
    switch (e.key.toLowerCase()) {
      case 'user-agent':
        ua = e.value;
      case 'referer' || 'referrer':
        referrer = e.value;
      default:
        rest[e.key] = e.value;
    }
  }
  return (
    userAgent:
        ua ??
        (isLive
            ? 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                  '(KHTML, like Gecko) Chrome/124.0 Safari/537.36'
            : appUserAgent),
    referrer: referrer,
    headers: rest,
  );
}

/// Linha de log do motor sem vazar token: corta a query
/// string de qualquer URL (jwt/sid moram nela).
String sanitizePlayerLog(String line) => line.replaceAllMapped(
  RegExp(r'(https?://[^\s?]+)\?[^\s]*'),
  (m) => '${m.group(1)}?…',
);

/// Faixa de verdade ou pseudo-faixa do mpv ('auto'/'no')?
/// As pseudo nunca aparecem na lista: eram o "faixa auto / faixa
/// no" sem informação nenhuma que o Leandro viu.
bool isRealTrackId(String id) => id != 'auto' && id != 'no';

String _prettyCodec(String? codec) {
  if (codec == null || codec.isEmpty) return '';
  return switch (codec.toLowerCase()) {
    'aac' => 'AAC',
    'ac3' => 'AC-3',
    'eac3' => 'E-AC-3',
    'dts' => 'DTS',
    'truehd' => 'TrueHD',
    'flac' => 'FLAC',
    'opus' => 'Opus',
    'vorbis' => 'Vorbis',
    'mp3' => 'MP3',
    'ass' || 'ssa' => 'ASS',
    'subrip' || 'srt' => 'SRT',
    'webvtt' || 'vtt' => 'WebVTT',
    'hdmv_pgs_subtitle' || 'pgs' => 'PGS',
    'dvd_subtitle' || 'vobsub' => 'VobSub',
    _ => codec.toUpperCase(),
  };
}

String _channelsLabel(String? channels, int? count) {
  final c = channels?.trim().toLowerCase();
  if (c != null && c.isNotEmpty && c != 'unknown') {
    return switch (c) {
      'mono' => 'Mono',
      'stereo' => 'Estéreo',
      _ => c.replaceAll(' ', ''),
    };
  }
  return switch (count) {
    1 => 'Mono',
    2 => 'Estéreo',
    6 => '5.1',
    8 => '7.1',
    null => '',
    _ => '$count canais',
  };
}

/// Rótulo de faixa com informação de verdade: título da faixa,
/// idioma por extenso, codec, canais, taxa e bitrate — o que
/// houver. [index] é a posição na lista (1-based), só pra
/// numerar quando não há título nem idioma.
({String title, String subtitle}) trackDisplayLabel({
  required bool audio,
  required int index,
  String? title,
  String? language,
  String? codec,
  String? channels,
  int? channelsCount,
  int? samplerate,
  int? bitrate,
  bool? isDefault,
}) {
  final lang = (language == null || language.isEmpty)
      ? null
      : languageName(language);
  final cleanTitle = title?.trim();
  final main = (cleanTitle != null && cleanTitle.isNotEmpty)
      ? cleanTitle
      : (lang ?? '${audio ? 'Áudio' : 'Legenda'} $index');
  final parts = <String>[
    if (lang != null && lang != main) lang,
    _prettyCodec(codec),
    if (audio) _channelsLabel(channels, channelsCount),
    if (audio && samplerate != null && samplerate > 0)
      '${(samplerate / 1000).toStringAsFixed(samplerate % 1000 == 0 ? 0 : 1)} kHz',
    if (bitrate != null && bitrate > 0) '${(bitrate / 1000).round()} kbps',
    if (isDefault == true) 'padrão do arquivo',
  ].where((e) => e.isNotEmpty).toList();
  return (title: main, subtitle: parts.join(' · '));
}

/// Player do PotePlay. Interface aprovada: minimalista, controles
/// pequenos nos cantos, cena ocupando quase tudo, botões acima da
/// linha do tempo, timeline própria embaixo (tempo atual/restante e
/// marcas de abertura/encerramento), botão flutuante translúcido de
/// pular abertura, sombra só no topo atrás do título, fundo escuro
/// fixo — só a cor de destaque segue o tema.
///
/// Motor: libmpv via media_kit (MIT; libmpv LGPL/GPL conforme build —
/// compatível com a GPL-3.0 do PotePlay). Android depois: Media3 ou
/// libmpv, mesma interface.
/// Painel compacto aberto sobre o canto da barra do player.
enum _PlayerPanel { none, sources, audio, subtitles, episodes }

/// Um player por vez, no app inteiro (bug 16/12/2026: abrir um
/// episódio empilhou ~5 players tocando ao mesmo tempo). Quem vai
/// abrir (interno ou externo, filme/episódio/canal) pega a trava
/// antes e devolve quando o player fecha; com a trava pega, as
/// outras aberturas são ignoradas em silêncio.
class PlayerGate {
  static bool _open = false;

  static bool get isOpen => _open;

  /// true se pegou a trava (pode abrir); false se já há player
  /// aberto ou abrindo.
  static bool tryEnter() {
    if (_open) return false;
    _open = true;
    return true;
  }

  static void leave() => _open = false;
}

/// Tela cheia da janela (Linux via canal próprio no runner GTK;
/// Android/TV via modo imersivo do sistema). Falha em silêncio
/// onde não há suporte — o botão nunca quebra o player.
class WindowFullscreen {
  static const _channel = MethodChannel('poteplay/window');

  static Future<bool> set(bool fullscreen) async {
    try {
      await _channel.invokeMethod<void>('setFullscreen', fullscreen);
      return true;
    } on MissingPluginException {
      // Sem canal nativo (Android): imersivo do sistema.
      try {
        await SystemChrome.setEnabledSystemUIMode(
          fullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
        );
        return true;
      } catch (_) {
        return false;
      }
    } catch (_) {
      return false;
    }
  }
}

/// O que o toque/clique duplo faz (Leandro, 16/12/2026):
/// mouse = tela cheia; toque nos lados = voltar/avançar 10s
/// (gesto de celular); toque no centro = pausar/tocar.
enum DoubleTapAction { fullscreen, seekBack, seekForward, playPause }

DoubleTapAction doubleTapAction({
  required PointerDeviceKind kind,
  required double x,
  required double width,
}) {
  if (kind == PointerDeviceKind.mouse) return DoubleTapAction.fullscreen;
  if (width <= 0) return DoubleTapAction.playPause;
  final frac = x / width;
  if (frac < 0.35) return DoubleTapAction.seekBack;
  if (frac > 0.65) return DoubleTapAction.seekForward;
  return DoubleTapAction.playPause;
}

/// Atalhos de teclado do player. No modo TV as setas NÃO entram
/// aqui: elas navegam nos controles com o controle remoto.
enum PlayerShortcut {
  playPause,
  seekBack5,
  seekForward5,
  seekBack10,
  seekForward10,
  volumeUp,
  volumeDown,
  mute,
  fullscreen,
  exitFullscreenOrPanel,
  nextEpisode,
  episodesPanel,
  sourcesPanel,
  audioPanel,
  subtitlesPanel,
  seekStart,
  seekEnd,
}

PlayerShortcut? playerShortcutFor(
  LogicalKeyboardKey key, {
  required bool tvLayout,
}) {
  if (key == LogicalKeyboardKey.space ||
      key == LogicalKeyboardKey.keyK ||
      key == LogicalKeyboardKey.mediaPlayPause ||
      key == LogicalKeyboardKey.mediaPlay ||
      key == LogicalKeyboardKey.mediaPause) {
    return PlayerShortcut.playPause;
  }
  if (key == LogicalKeyboardKey.mediaRewind) {
    return PlayerShortcut.seekBack10;
  }
  if (key == LogicalKeyboardKey.mediaFastForward) {
    return PlayerShortcut.seekForward10;
  }
  if (key == LogicalKeyboardKey.mediaTrackNext) {
    return PlayerShortcut.nextEpisode;
  }
  if (key == LogicalKeyboardKey.keyF) return PlayerShortcut.fullscreen;
  if (key == LogicalKeyboardKey.escape) {
    return PlayerShortcut.exitFullscreenOrPanel;
  }
  if (key == LogicalKeyboardKey.keyM) return PlayerShortcut.mute;
  if (key == LogicalKeyboardKey.keyN) return PlayerShortcut.nextEpisode;
  if (key == LogicalKeyboardKey.keyE) return PlayerShortcut.episodesPanel;
  if (key == LogicalKeyboardKey.keyS) return PlayerShortcut.sourcesPanel;
  if (key == LogicalKeyboardKey.keyA) return PlayerShortcut.audioPanel;
  if (key == LogicalKeyboardKey.keyC) return PlayerShortcut.subtitlesPanel;
  if (key == LogicalKeyboardKey.keyJ) return PlayerShortcut.seekBack10;
  if (key == LogicalKeyboardKey.keyL) return PlayerShortcut.seekForward10;
  if (tvLayout) return null;
  if (key == LogicalKeyboardKey.arrowLeft) return PlayerShortcut.seekBack5;
  if (key == LogicalKeyboardKey.arrowRight) {
    return PlayerShortcut.seekForward5;
  }
  if (key == LogicalKeyboardKey.arrowUp) return PlayerShortcut.volumeUp;
  if (key == LogicalKeyboardKey.arrowDown) return PlayerShortcut.volumeDown;
  if (key == LogicalKeyboardKey.home) return PlayerShortcut.seekStart;
  if (key == LogicalKeyboardKey.end) return PlayerShortcut.seekEnd;
  return null;
}

/// Próximo episódio depois do atual (na ordem da lista, que já
/// vem por temporada/número). Null no último ou sem lista.
EpisodeItem? nextEpisodeAfter(
  List<EpisodeItem> episodes,
  EpisodeItem? current,
) {
  if (current == null || episodes.isEmpty) return null;
  final i = episodes.indexWhere((e) => e.key == current.key);
  if (i < 0 || i + 1 >= episodes.length) return null;
  return episodes[i + 1];
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.item,
    required this.source,
    this.episode,
    this.episodes = const [],
    this.watchedEpisodes = const {},
    this.onWatched,
    this.sourcesPanelBuilder,
    this.embedded = false,
    this.ephemeral = false,
    this.titleOverride,
  });

  final MediaItem item;
  final StreamSource source;
  final EpisodeItem? episode;

  /// Lista de episódios pro painel Episódios e pro botão
  /// Próximo. Escolher um fecha o player devolvendo o episódio
  /// (quem abriu toca o escolhido); vazio = sem esses botões.
  final List<EpisodeItem> episodes;
  final Set<String> watchedEpisodes;

  /// Chamado uma vez ao passar de ~90% (marcar assistido no Simkl).
  final Future<void> Function()? onWatched;

  /// Monta o painel de Fontes que sobe compacto do canto da
  /// barra do player (extensão do fundo da barra, não folha no
  /// meio da tela). Recebe a fonte atual, o aviso de escolha
  /// (trocar não sai do vídeo: a nova fonte abre na mesma
  /// posição) e o fechar do painel. Null = sem botão Fontes
  /// (ex.: canal ao vivo).
  final Widget Function(
    BuildContext context,
    StreamSource current,
    void Function(StreamSource chosen) onChosen,
    VoidCallback onClose,
  )?
  sourcesPanelBuilder;

  /// Player embutido no topo de outra página (canais no celular:
  /// vídeo em cima, EPG embaixo). Sem botão voltar próprio — quem
  /// hospeda põe o voltar fixo no topo esquerdo.
  final bool embedded;

  /// Trailer: não salva progresso, não retoma, não marca
  /// assistido, sem segmentos de abertura/encerramento.
  final bool ephemeral;

  /// Título mostrado no player (nome do trailer).
  final String? titleOverride;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late final Player _player;
  late final VideoController _controller;
  final List<StreamSubscription<dynamic>> _subs = [];

  bool _playing = false;
  bool _buffering = true;
  bool _controlsVisible = true;
  bool _watchedFired = false;
  String? _error;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  double _volume = 100;
  Tracks _tracks = const Tracks();
  List<SkipSegment> _segments = const [];
  final Set<Duration> _autoSkipped = {};
  Timer? _hideTimer;
  Timer? _saveTimer;
  Timer? _watchdog;
  Timer? _stallTimer;
  Timer? _textureTimer;
  int _liveRetries = 0;
  Duration _lastPosition = Duration.zero;
  DateTime _lastAdvance = DateTime.now();
  bool _reopening = false;
  bool _opened = false;
  bool _seeking = false;
  double _seekValue = 0;
  DateTime _lastHudUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _diagTimer;
  String? _diagnostic;

  /// Últimas linhas de log do motor (sem query/token): é o
  /// que separa "401 do servidor" de "variante recusada" de
  /// "segmento fora do ar" quando um canal não abre — vai
  /// pro diagnóstico copiável do Sobre.
  final List<String> _engineLog = [];

  void _saveEngineLogDiagnostic(String context) {
    if (_engineLog.isEmpty) return;
    appSettings.saveLastDiagnostic(
      '$context\n${_engineLog.join('\n')}',
    );
  }
  late StreamSource _source;
  Track _selected = const Track();
  _PlayerPanel _panel = _PlayerPanel.none;
  double _audioDelay = 0; // segundos; + atrasa o áudio
  double _subDelay = 0;
  int? _textureWidth;
  int? _textureHeight;
  bool _fullscreen = false;
  double _volumeBeforeMute = 100;
  (IconData, String)? _feedback;
  Timer? _feedbackTimer;
  final FocusNode _playerFocusNode = FocusNode(debugLabel: 'player-keys');
  final GlobalKey _currentEpisodeKey = GlobalKey();

  /// Textura do vídeo no máximo no tamanho físico da janela:
  /// renderizar 4K numa janela 1080p (e o Flutter reduzir
  /// depois) é GPU jogada fora a cada frame. Alta mantém a
  /// resolução cheia; Leve reduz mais 25%.
  void _capTextureSize(VideoParams params) {
    if (!mounted) return;
    final dw = params.dw ?? 0;
    final dh = params.dh ?? 0;
    if (dw <= 0 || dh <= 0) return;
    if (appSettings.videoQuality == VideoQuality.alta) return;
    final physical = View.of(context).physicalSize;
    if (physical.width <= 0 || physical.height <= 0) return;
    var factor = physical.width / dw;
    final byHeight = physical.height / dh;
    if (byHeight < factor) factor = byHeight;
    if (factor > 1) factor = 1;
    if (appSettings.videoQuality == VideoQuality.leve) factor *= 0.75;
    var w = (dw * factor).round().clamp(2, dw);
    var h = (dh * factor).round().clamp(2, dh);
    // Dimensões pares: textura ímpar já derrubou driver.
    w -= w % 2;
    h -= h % 2;
    if (w < 2 || h < 2) return;
    if (w == _textureWidth && h == _textureHeight) return;
    _textureWidth = w;
    _textureHeight = h;
    // Coalesce: live (Pluto) troca resolução na entrada/saída do
    // anúncio; redimensionar a textura EGL em rajada pode
    // derrubar o processo inteiro. Espera a poeira baixar.
    _textureTimer?.cancel();
    _textureTimer = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      unawaited(_controller.setSize(width: w, height: h).catchError((_) {}));
    });
  }

  String get _title {
    if (widget.titleOverride != null) return widget.titleOverride!;
    final ep = widget.episode;
    if (ep == null) return widget.item.title;
    final season = ep.season;
    final label = season != null && season > 0
        ? 'T$season E${ep.number}'
        : 'Episódio ${ep.number}';
    return '${widget.item.title} · $label';
  }

  @override
  void initState() {
    super.initState();
    _source = widget.source;
    _player = Player();
    _controller = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        // APU (Ryzen 4600G) decodifica na GPU: sem isso o decode
        // cai na CPU e o FPS despenca.
        hwdec: appSettings.hwdecValue,
        enableHardwareAcceleration: true,
        // Escala da textura é só pelo teto de tamanho
        // (_capTextureSize); escalar aqui também reduzia duas
        // vezes no Leve e o Flutter ampliava de volta.
        scale: 1.0,
      ),
    );
    _listen();
    _open();
    // Diagnóstico a cada 2s: overlay opcional + último resumo
    // salvo pro Sobre (hwdec de verdade? fps? frames caindo?).
    _diagTimer = Timer.periodic(
      Duration(seconds: widget.item.isLive ? 5 : 2),
      (_) => _collectDiagnostic(),
    );
    if (widget.item.isLive) {
      _stallTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _checkLiveStall(),
      );
    }
    if (!widget.item.isLive) {
      _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) => _save());
    }
    _scheduleHide();
  }

  void _listen() {
    _subs.addAll([
      _player.stream.playing.listen((v) {
        if (mounted) setState(() => _playing = v);
      }),
      _player.stream.buffering.listen((v) {
        if (mounted) setState(() => _buffering = v);
      }),
      _player.stream.position.listen((v) {
        if (!mounted) return;
        _position = v;
        if (v > _lastPosition) {
          _lastPosition = v;
          _lastAdvance = DateTime.now();
          if (_opened) _liveRetries = 0;
        }
        // setState no máximo 4x/s: posição chega em rajada e
        // reconstruir o HUD inteiro a cada evento rouba frame
        // do vídeo embutido. O campo fica sempre atual.
        final now = DateTime.now();
        if (now.difference(_lastHudUpdate).inMilliseconds >= 250) {
          _lastHudUpdate = now;
          setState(() {});
        }
        _maybeWatched();
        // Pular automático: capítulo de abertura/encerramento é
        // pulado sozinho, uma vez por segmento.
        if (appSettings.skipMode == SkipMode.auto) {
          final seg = _activeSegment;
          if (seg != null && !_autoSkipped.contains(seg.start)) {
            _autoSkipped.add(seg.start);
            _guard(() => _player.seek(seg.end));
          }
        }
      }),
      _player.stream.duration.listen((v) {
        if (mounted) setState(() => _duration = v);
      }),
      _player.stream.buffer.listen((v) {
        // Sem setState próprio: o throttle da posição redesenha
        // a barra com o buffer atual.
        _buffer = v;
      }),
      _player.stream.videoParams.listen(_capTextureSize),
      _player.stream.volume.listen((v) {
        if (mounted) setState(() => _volume = v);
      }),
      _player.stream.tracks.listen((v) {
        if (mounted) setState(() => _tracks = v);
        _applyPreferredTracks(v);
      }),
      _player.stream.track.listen((v) {
        if (mounted) setState(() => _selected = v);
      }),
      _player.stream.log.listen((log) {
        final text = log.text.trim();
        if (text.isEmpty) return;
        _engineLog.add(
          sanitizePlayerLog('[${log.prefix}] $text'),
        );
        if (_engineLog.length > 30) _engineLog.removeAt(0);
      }, onError: (_) {}),
      _player.stream.error.listen((e) {
        // Erro de stream nunca derruba o app: live tenta
        // reconectar; senão vira tela amigável com tentar de novo.
        if (!mounted) return;
        if (widget.item.isLive && _opened && _error == null) {
          _reconnectLive();
        } else if (!_opened) {
          _saveEngineLogDiagnostic('Erro ao abrir: $e');
          setState(() => _error = _friendlyError(e));
        }
      }, onError: (_) {}),
      _player.stream.completed.listen((done) {
        // Live "terminar" = stream caiu (Pluto troca de anúncio/
        // sessão): reconecta em vez de fechar/congelar.
        if (done && mounted && widget.item.isLive && _opened) {
          _reconnectLive();
        }
      }, onError: (_) {}),
    ]);
  }

  bool _preferredApplied = false;

  /// Seleção de faixas pela prioridade: primário, secundário,
  /// senão a primeira. Só na primeira lista de faixas — depois
  /// quem manda é a escolha manual do usuário.
  void _applyPreferredTracks(Tracks tracks) {
    if (_preferredApplied) return;
    if (tracks.audio.isEmpty && tracks.subtitle.isEmpty) return;
    _preferredApplied = true;
    final ai = pickTrackIndex(
      [for (final t in tracks.audio) t.language],
      appSettings.audioPrimary,
      appSettings.audioSecondary,
    );
    if (ai >= 0) {
      _guard(() => _player.setAudioTrack(tracks.audio[ai]));
    }
    final si = pickTrackIndex(
      [for (final t in tracks.subtitle) t.language],
      appSettings.subPrimary,
      appSettings.subSecondary,
    );
    if (si >= 0 &&
        (appSettings.subPrimary != null || appSettings.subSecondary != null)) {
      _guard(() => _player.setSubtitleTrack(tracks.subtitle[si]));
    }
  }

  /// Erro do motor traduzido pra gente: o detalhe técnico fica
  /// pequeno embaixo, a mensagem principal é amigável.
  String _friendlyError(Object e) {
    final raw = '$e';
    final lower = raw.toLowerCase();
    final String msg;
    if (lower.contains('403') || lower.contains('401')) {
      msg =
          'A fonte recusou o acesso (pode exigir login ou ter '
          'bloqueado o aparelho).';
    } else if (lower.contains('404')) {
      msg = 'A fonte não foi encontrada — o link pode ter saído do ar.';
    } else if (lower.contains('timeout') || lower.contains('timed out')) {
      msg = 'A fonte demorou demais pra responder.';
    } else if (lower.contains('failed to open') ||
        lower.contains('could not open') ||
        lower.contains('unrecognized') ||
        lower.contains('invalid')) {
      msg =
          'Não consegui abrir este stream — ele pode estar fora '
          'do ar ou num formato que o player não lê.';
    } else {
      msg = 'Não consegui tocar esta fonte.';
    }
    return '$msg\n$raw';
  }

  Future<void> _open({Duration? resumeAt}) async {
    final url = _source.url;
    if (url == null || url.isEmpty) {
      if (mounted) {
        setState(() => _error = 'Esta fonte não tem endereço de vídeo.');
      }
      return;
    }
    if (mounted) {
      setState(() {
        _error = null;
        _buffering = true;
        _opened = false;
      });
    }
    // Watchdog: se em 25s nada tocou, erro amigável em vez de
    // spinner eterno (live da Pluto e cia. que travam na abertura).
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 25), () {
      if (mounted && !_opened && _error == null) {
        _saveEngineLogDiagnostic('Timeout de abertura (25s)');
        setState(
          () => _error =
              'A fonte demorou demais pra começar.\n'
              'timeout de abertura (25s)',
        );
        unawaited(_player.stop().catchError((_) {}));
      }
    });
    try {
      await _applyMpvTuning();
      // Áudio separado (trailer): o libmpv junta via audio-file.
      // Sem áudio separado, limpa pra não herdar da fonte anterior.
      final identity = playbackIdentity(
        _source.httpHeaders,
        isLive: widget.item.isLive,
      );
      final platform = _player.platform;
      if (platform is NativePlayer) {
        try {
          await platform.setProperty('audio-file', _source.audioUrl ?? '');
        } catch (_) {}
        // UA/Referer nas propriedades próprias do mpv (ver
        // playbackIdentity); referrer vazio limpa o da fonte
        // anterior no mesmo player.
        try {
          await platform.setProperty('user-agent', identity.userAgent);
        } catch (_) {}
        try {
          await platform.setProperty('referrer', identity.referrer ?? '');
        } catch (_) {}
      }
      await _player
          .open(
            Media(url, httpHeaders: identity.headers),
            play: false,
          )
          .timeout(const Duration(seconds: 20));
      final resume =
          resumeAt ??
          (widget.item.isLive || widget.ephemeral || !appSettings.resumePlayback
              ? null
              : await PlaybackProgress.load(widget.item, widget.episode));
      if (resume != null) await _player.seek(resume);
      await _player.play().timeout(const Duration(seconds: 10));
      _opened = true;
      _watchdog?.cancel();
      _lastAdvance = DateTime.now();
      if (!widget.item.isLive && !widget.ephemeral) _detectSegments();
    } catch (e) {
      _watchdog?.cancel();
      _saveEngineLogDiagnostic('Erro ao abrir: $e');
      if (mounted) setState(() => _error = _friendlyError(e));
    }
  }

  /// Ajustes do libmpv pra rede e hardware modesto (APU sem GPU
  /// dedicada): cache/demuxer maiores, framedrop, sincronia com a
  /// tela e filtros de escala conforme a qualidade escolhida.
  /// Propriedade que o motor recusar é ignorada — nunca quebra.
  Future<void> _applyMpvTuning() async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    final leve = appSettings.videoQuality == VideoQuality.leve;
    final alta = appSettings.videoQuality == VideoQuality.alta;
    final live = widget.item.isLive;
    // Auditoria 0.0.20 contra os padrões do mpv puro: o que não
    // ajuda, saiu. framedrop no decoder (era decoder+vo) e
    // skiploopfilter fora do Leve engasgavam; filtros de escala
    // forçados em bilinear no Automático também saíram — Auto é
    // o mpv como ele vem, Leve é o modo compatibilidade, Alta
    // capricha. Cache segue a configuração do usuário.
    final props = <String, String>{
      // NUNCA definir 'vo' aqui: o media_kit embute o vídeo na
      // textura do Flutter com vo=libmpv. Forçar vo=gpu faz o
      // libmpv abrir uma JANELA PRÓPRIA ('package:media_kit') ao
      // lado do app — bug visto na 0.0.16. O hwdec continua:
      // decodifica na GPU e entrega o frame pra textura.
      'hwdec': appSettings.hwdecValue,
      // Todos os codecs no hwdec (o padrão 'safe' deixa HEVC
      // 10-bit e afins caírem na CPU sem avisar).
      // Live: só codecs seguros no hwdec — troca de anúncio/
      // descontinuidade do Pluto com hwdec agressivo é suspeito
      // de crash nativo. VOD mantém todos.
      if (appSettings.decoder != DecoderMode.cpu && !live)
        'hwdec-codecs': 'all',
      // Decode por CPU usando todos os núcleos (0 = automático,
      // igual ao padrão; explícito pra garantir).
      'vd-lavc-threads': '0',
      // framedrop padrão do mpv é só no vo; descartar também no
      // decoder picota. Só o Leve (compatibilidade) usa os dois.
      'framedrop': leve ? 'decoder+vo' : 'vo',
      'video-sync': appSettings.videoSync,
      'cache': 'yes',
      // Live com cache de VOD (120s/150MiB) faz o mpv tentar
      // segurar a grade inteira atrás da borda ao vivo: memória
      // e descontinuidade. Live fica enxuto e perto da borda.
      'cache-secs': live
          ? '${appSettings.cacheSecs.clamp(10, 30)}'
          : '${appSettings.cacheSecs}',
      'demuxer-max-bytes': live
          ? '32MiB'
          : leve
          ? '75MiB'
          : '${(appSettings.cacheSecs * 1.25).round()}MiB',
      'demuxer-max-back-bytes': live ? '8MiB' : '50MiB',
      if (live) ...{
        'demuxer-readahead-secs': '10',
        'network-timeout': '15',
        'cache-pause': 'no',
        // Começa a tocar com o que tem: esperar encher cache
        // em live é spinner eterno (canal que nunca abre).
        'cache-pause-initial': 'no',
        // Teto de variante HLS: 1080p+ em live só pesa na APU/TV;
        // Alta libera.
        if (!alta) 'hls-bitrate': leve ? '1500000' : '4000000',
      },
      // Alta: filtros caprichados. Leve: baratos + dumb-mode.
      // Automática: nada — padrão do mpv puro.
      if (alta) ...{
        'scale': 'spline36',
        'cscale': 'spline36',
        'dscale': 'mitchell',
        'correct-downscaling': 'yes',
        'deband': 'yes',
      },
      if (leve) ...{
        'scale': 'bilinear',
        'cscale': 'bilinear',
        'dscale': 'bilinear',
        'tscale': 'bilinear',
        'correct-downscaling': 'no',
        'sigmoid-upscaling': 'no',
        'linear-downscaling': 'no',
        'deband': 'no',
        'gpu-dumb-mode': 'yes',
        'vd-lavc-skiploopfilter': 'all',
        'dither': 'no',
        'temporal-dither': 'no',
        'blend-subtitles': 'no',
      },
      // Legendas e idiomas preferidos (efeito real no motor).
      'sub-font-size': '${appSettings.subSize.round()}',
      'sub-font': appSettings.subFont,
      'sub-color': appSettings.subColor,
      'sub-back-color': appSettings.subBackground ? '#B0000000' : '#00000000',
      'sub-border-size': appSettings.subBackground ? '0' : '2',
      'alang': appSettings.audioLang,
      'slang': appSettings.subLang,
      'audio-delay': _audioDelay.toStringAsFixed(2),
      'sub-delay': _subDelay.toStringAsFixed(2),
    };
    for (final e in props.entries) {
      try {
        await platform.setProperty(e.key, e.value);
      } catch (_) {
        // Propriedade não suportada nesta build: segue o jogo.
      }
    }
  }

  /// Live caiu/travou: reconecta até 3 vezes com espera
  /// crescente; depois erro amigável. Nunca fecha o app.
  void _reconnectLive() {
    if (!mounted || _reopening || _error != null) return;
    if (_liveRetries >= 3) {
      setState(
        () => _error =
            'O canal caiu e não voltou depois de tentar de novo.\n'
            'live desconectou',
      );
      unawaited(_player.stop().catchError((_) {}));
      return;
    }
    _liveRetries++;
    _reopening = true;
    final wait = Duration(seconds: _liveRetries * 2);
    unawaited(
      Future<void>.delayed(wait).then((_) async {
        _reopening = false;
        if (!mounted || _error != null) return;
        try {
          await _player.stop().timeout(const Duration(seconds: 5));
        } catch (_) {}
        if (mounted) await _open();
      }),
    );
  }

  void _checkLiveStall() {
    // Buffering conta: canal que abre mas nunca sai do
    // carregando (playing=false) também é travamento —
    // antes o vigia ignorava e o spinner passava de 1 min.
    // Pausa do usuário não é buffering, então não reconecta.
    if (!mounted || !_opened || _error != null) return;
    if (!_playing && !_buffering) return;
    if (DateTime.now().difference(_lastAdvance) > const Duration(seconds: 20)) {
      _lastAdvance = DateTime.now();
      _reconnectLive();
    }
  }

  /// Toda chamada ao motor passa por aqui: exceção do media_kit
  /// nunca escapa pra derrubar o app.
  void _guard(Future<void> Function() action) {
    unawaited(
      Future.sync(action).catchError((Object e) {
        if (mounted && !_opened) {
          setState(() => _error = _friendlyError(e));
        }
      }),
    );
  }

  /// Abertura/encerramento a partir dos capítulos do arquivo
  /// (títulos tipo OP/ED/Opening/Ending), quando existirem.
  Future<void> _detectSegments() async {
    try {
      final native = _player.platform as dynamic;
      final chapters = await native.getProperty('chapter-list/count');
      final count = int.tryParse('$chapters') ?? 0;
      final found = <SkipSegment>[];
      final starts = <(Duration, String)>[];
      for (var i = 0; i < count; i++) {
        final time = await native.getProperty('chapter-list/$i/time');
        final title = await native.getProperty('chapter-list/$i/title');
        final secs = double.tryParse('$time');
        if (secs != null) {
          starts.add((Duration(milliseconds: (secs * 1000).round()), '$title'));
        }
      }
      for (var i = 0; i < starts.length; i++) {
        final (start, title) = starts[i];
        final t = title.toLowerCase();
        final isOpening =
            t.contains('opening') || t == 'op' || t.contains('abertura');
        final isEnding =
            t.contains('ending') || t == 'ed' || t.contains('encerramento');
        if (!isOpening && !isEnding) continue;
        // Fim real: próximo capítulo, ou o fim do arquivo.
        // Sem fim conhecido, não inventa (nada de chute de 90s).
        final end = i + 1 < starts.length ? starts[i + 1].$1 : _duration;
        if (end <= start) continue;
        found.add(SkipSegment(start, end, isEnding: isEnding));
      }
      if (mounted && found.isNotEmpty) setState(() => _segments = found);
    } catch (_) {
      // Sem capítulos com tempos: nenhum botão de pular.
    }
  }

  void _maybeWatched() {
    if (_watchedFired || _duration == Duration.zero) return;
    if (_position.inSeconds >= _duration.inSeconds * 0.9) {
      _watchedFired = true;
      widget.onWatched?.call();
    }
  }

  Future<void> _save() async {
    if (widget.ephemeral) return;
    await PlaybackProgress.save(
      widget.item,
      widget.episode,
      _position,
      _duration,
    );
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      // Painel aberto segura os controles na tela.
      if (mounted && _playing && _panel == _PlayerPanel.none) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _poke() {
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _scheduleHide();
  }

  Future<void> _collectDiagnostic() async {
    final platform = _player.platform;
    if (platform is! NativePlayer || !_opened) return;
    Future<String> prop(String name) async {
      try {
        return await platform.getProperty(name);
      } catch (_) {
        return '?';
      }
    }

    final hwdec = await prop('hwdec-current');
    final codec = await prop('video-codec');
    final fps = await prop('estimated-vf-fps');
    final dropVo = await prop('vo-drop-frame-count');
    final dropDec = await prop('decoder-frame-drop-count');
    final avsync = await prop('avsync');
    final text =
        'codec $codec · hwdec ${hwdec.isEmpty ? 'nenhum (CPU)' : hwdec} · '
        'fps $fps · descartados vo $dropVo/dec $dropDec · avsync $avsync · '
        'textura ${_textureWidth ?? '?'}x${_textureHeight ?? '?'}';
    appSettings.saveLastDiagnostic(text);
    if (mounted && appSettings.playbackDiagnostic) {
      setState(() => _diagnostic = text);
    }
  }

  @override
  void dispose() {
    if (_fullscreen) unawaited(WindowFullscreen.set(false));
    _feedbackTimer?.cancel();
    _playerFocusNode.dispose();
    _diagTimer?.cancel();
    if (!widget.item.isLive) _save();
    _hideTimer?.cancel();
    _saveTimer?.cancel();
    _watchdog?.cancel();
    _stallTimer?.cancel();
    _textureTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    // Para antes de descartar, sem deixar exceção escapar.
    unawaited(
      _player.stop().catchError((_) {}).whenComplete(() {
        try {
          _player.dispose();
        } catch (_) {}
      }),
    );
    super.dispose();
  }

  SkipSegment? get _activeSegment {
    for (final s in _segments) {
      if (_position >= s.start && _position < s.end) return s;
    }
    return null;
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  EpisodeItem? get _nextEpisode =>
      nextEpisodeAfter(widget.episodes, widget.episode);

  void _showFeedback(IconData icon, String label) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = (icon, label));
    _feedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  void _seekBy(int seconds) {
    if (widget.item.isLive) return; // live não busca: só reconecta
    var target = _position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (_duration > Duration.zero && target > _duration) {
      target = _duration;
    }
    _guard(() => _player.seek(target));
    _showFeedback(
      seconds < 0 ? Icons.replay_10 : Icons.forward_10,
      '${seconds > 0 ? '+' : ''}${seconds}s',
    );
    _poke();
  }

  void _setVolume(double v) {
    _guard(() => _player.setVolume(v.clamp(0, 100)));
    _poke();
  }

  void _toggleMute() {
    if (_volume > 0) {
      _volumeBeforeMute = _volume;
      _setVolume(0);
      _showFeedback(Icons.volume_off, 'Mudo');
    } else {
      _setVolume(_volumeBeforeMute <= 0 ? 100 : _volumeBeforeMute);
      _showFeedback(Icons.volume_up, 'Som');
    }
  }

  Future<void> _toggleFullscreen() async {
    final target = !_fullscreen;
    final ok = await WindowFullscreen.set(target);
    if (!mounted) return;
    if (ok) {
      setState(() => _fullscreen = target);
      _showFeedback(
        target ? Icons.fullscreen : Icons.fullscreen_exit,
        target ? 'Tela cheia' : 'Janela',
      );
    }
    _poke();
  }

  void _chooseEpisode(EpisodeItem ep) {
    if (ep.key == widget.episode?.key) {
      _closePanel();
      return;
    }
    // Devolve o episódio pra quem abriu o player tocar.
    Navigator.of(context).pop(ep);
  }

  void _onDoubleTapDown(TapDownDetails details) {
    final width = MediaQuery.sizeOf(context).width;
    switch (doubleTapAction(
      kind: details.kind ?? PointerDeviceKind.touch,
      x: details.globalPosition.dx,
      width: width,
    )) {
      case DoubleTapAction.fullscreen:
        _toggleFullscreen();
      case DoubleTapAction.seekBack:
        _seekBy(-10);
      case DoubleTapAction.seekForward:
        _seekBy(10);
      case DoubleTapAction.playPause:
        _guard(_player.playOrPause);
        _showFeedback(
          _playing ? Icons.pause : Icons.play_arrow,
          _playing ? 'Pausado' : 'Tocando',
        );
        _poke();
    }
  }

  KeyEventResult _onPlayerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final shortcut = playerShortcutFor(
      event.logicalKey,
      tvLayout: appSettings.layout == LayoutMode.tv,
    );
    if (shortcut == null) return KeyEventResult.ignored;
    switch (shortcut) {
      case PlayerShortcut.playPause:
        _guard(_player.playOrPause);
        _poke();
      case PlayerShortcut.seekBack5:
        _seekBy(-5);
      case PlayerShortcut.seekForward5:
        _seekBy(5);
      case PlayerShortcut.seekBack10:
        _seekBy(-10);
      case PlayerShortcut.seekForward10:
        _seekBy(10);
      case PlayerShortcut.volumeUp:
        _setVolume(_volume + 5);
        _showFeedback(
          Icons.volume_up,
          '${(_volume + 5).clamp(0, 100).round()}%',
        );
      case PlayerShortcut.volumeDown:
        _setVolume(_volume - 5);
        _showFeedback(
          Icons.volume_down,
          '${(_volume - 5).clamp(0, 100).round()}%',
        );
      case PlayerShortcut.mute:
        _toggleMute();
      case PlayerShortcut.fullscreen:
        _toggleFullscreen();
      case PlayerShortcut.exitFullscreenOrPanel:
        if (_panel != _PlayerPanel.none) {
          _closePanel();
        } else if (_fullscreen) {
          _toggleFullscreen();
        } else {
          return KeyEventResult.ignored;
        }
      case PlayerShortcut.nextEpisode:
        final next = _nextEpisode;
        if (next == null) return KeyEventResult.ignored;
        _chooseEpisode(next);
      case PlayerShortcut.episodesPanel:
        if (widget.episodes.isEmpty) return KeyEventResult.ignored;
        _togglePanel(_PlayerPanel.episodes);
      case PlayerShortcut.sourcesPanel:
        if (widget.sourcesPanelBuilder == null) {
          return KeyEventResult.ignored;
        }
        _togglePanel(_PlayerPanel.sources);
      case PlayerShortcut.audioPanel:
        _togglePanel(_PlayerPanel.audio);
      case PlayerShortcut.subtitlesPanel:
        _togglePanel(_PlayerPanel.subtitles);
      case PlayerShortcut.seekStart:
        if (!widget.item.isLive) {
          _guard(() => _player.seek(Duration.zero));
        }
        _poke();
      case PlayerShortcut.seekEnd:
        if (!widget.item.isLive && _duration > Duration.zero) {
          _guard(() => _player.seek(_duration));
        }
        _poke();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      // Fundo escuro fixo: não segue o tema claro/escuro.
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _playerFocusNode,
        autofocus: true,
        onKeyEvent: _onPlayerKey,
        child: MouseRegion(
          onHover: (_) => _poke(),
          child: GestureDetector(
            onTap: () {
              if (_panel != _PlayerPanel.none) {
                setState(() => _panel = _PlayerPanel.none);
                _poke();
                return;
              }
              setState(() => _controlsVisible = !_controlsVisible);
              if (_controlsVisible) _scheduleHide();
            },
            // Dois cliques do mouse = tela cheia; toque duplo
            // nos lados avança/volta 10s, no centro pausa.
            onDoubleTapDown: _onDoubleTapDown,
            onDoubleTap: () {},
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: Video(
                    controller: _controller,
                    controls: NoVideoControls,
                  ),
                ),
                if (_buffering && _error == null)
                  Center(child: CircularProgressIndicator(color: accent)),
                if (_error != null) _errorBox(),
                AnimatedOpacity(
                  opacity: _controlsVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: IgnorePointer(
                    ignoring: !_controlsVisible,
                    child: Column(
                      children: [
                        _topBar(accent),
                        const Spacer(),
                        if (_panel != _PlayerPanel.none) _panelBox(accent),
                        _bottomBar(accent),
                      ],
                    ),
                  ),
                ),
                if (appSettings.playbackDiagnostic && _diagnostic != null)
                  Positioned(
                    left: 12,
                    top: 64,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(
                          appSettings.geoRadius(6),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          _diagnostic!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (appSettings.skipMode == SkipMode.button &&
                    _activeSegment != null)
                  _skipButton(),
                // Aviso rápido do gesto/atalho (±10s, mudo...).
                if (_feedback != null)
                  Center(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(
                            appSettings.geoRadius(16),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _feedback!.$1,
                                color: Colors.white,
                                size: 40,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _feedback!.$2,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorBox() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white70, size: 40),
            const SizedBox(height: 12),
            Text(
              (_error ?? '').split('\n').first,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text(
              (_error ?? '').split('\n').skip(1).join('\n'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 11),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _open,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Tentar de novo'),
                ),
                if (widget.sourcesPanelBuilder != null)
                  OutlinedButton.icon(
                    onPressed: () => _togglePanel(_PlayerPanel.sources),
                    icon: const Icon(Icons.list_alt, size: 16),
                    label: const Text('Trocar de fonte'),
                  ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Voltar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Topo: sombra/gradiente só atrás do título, pra contraste.
  Widget _topBar(Color accent) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          if (!widget.embedded)
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
              // Fundo atrás: visível sobre qualquer cena.
              style: IconButton.styleFrom(backgroundColor: Colors.black38),
              tooltip: 'Voltar',
              onPressed: () => Navigator.of(context).pop(),
            ),
          Expanded(
            child: Text(
              _title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                shadows: [Shadow(blurRadius: 6, color: Colors.black)],
              ),
            ),
          ),
          if (widget.item.isLive)
            DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.red.shade700,
                borderRadius: BorderRadius.circular(appSettings.geoRadius(4)),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  'AO VIVO',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          Text(
            _source.addonName,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }

  /// Botão flutuante translúcido de pular abertura/encerramento,
  /// à direita, acima da linha do tempo, sem faixa de fundo própria.
  Widget _skipButton() {
    final segment = _activeSegment;
    return Positioned(
      right: 16,
      bottom: 96,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xB32A2A2A),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          textStyle: const TextStyle(fontSize: 12),
        ),
        icon: const Icon(Icons.skip_next, size: 16),
        label: Text(
          segment?.isEnding == true ? 'Pular encerramento' : 'Pular abertura',
        ),
        onPressed: segment == null
            ? null
            : () {
                _guard(() => _player.seek(segment.end));
                _poke();
              },
      ),
    );
  }

  /// Rodapé fino: botões numa linha ACIMA da timeline (esquerda/direita
  /// do controle não conflita com buscar), timeline na própria linha
  /// embaixo com tempo atual e restante.
  Widget _bottomBar(Color accent) {
    final total = _duration.inMilliseconds.toDouble();
    final pos = _seeking
        ? _seekValue
        : _position.inMilliseconds.toDouble().clamp(
            0.0,
            total == 0 ? 1.0 : total,
          );
    final remaining = _duration - _position;
    return Container(
      color: const Color(0xCC0A0A0A),
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _smallButton(
                _playing ? Icons.pause : Icons.play_arrow,
                _playing ? 'Pausar' : 'Tocar',
                () => _guard(_player.playOrPause),
              ),
              if (!widget.item.isLive)
                _smallButton(Icons.replay_10, 'Voltar 10s', () {
                  final target = _position - const Duration(seconds: 10);
                  _guard(
                    () => _player.seek(
                      target < Duration.zero ? Duration.zero : target,
                    ),
                  );
                }),
              if (!widget.item.isLive)
                _smallButton(Icons.forward_10, 'Avançar 10s', () {
                  _guard(
                    () => _player.seek(_position + const Duration(seconds: 10)),
                  );
                }),
              if (_nextEpisode != null)
                _smallButton(
                  Icons.skip_next,
                  'Próximo episódio',
                  () => _chooseEpisode(_nextEpisode!),
                ),
              const Spacer(),
              if (widget.episodes.isNotEmpty)
                _smallButton(
                  Icons.video_library_outlined,
                  'Episódios',
                  () => _togglePanel(_PlayerPanel.episodes),
                  active: _panel == _PlayerPanel.episodes,
                ),
              if (widget.sourcesPanelBuilder != null)
                _smallButton(
                  Icons.list_alt,
                  'Fontes',
                  () => _togglePanel(_PlayerPanel.sources),
                  active: _panel == _PlayerPanel.sources,
                ),
              // Áudio SEMPRE visível, mesmo com uma faixa só: o
              // atraso de áudio mora nesse painel.
              _smallButton(
                Icons.audiotrack_outlined,
                'Áudio',
                () => _togglePanel(_PlayerPanel.audio),
                active: _panel == _PlayerPanel.audio,
              ),
              _smallButton(
                Icons.subtitles_outlined,
                'Legendas',
                () => _togglePanel(_PlayerPanel.subtitles),
                active: _panel == _PlayerPanel.subtitles,
              ),
              Icon(
                _volume == 0 ? Icons.volume_off : Icons.volume_up,
                color: Colors.white70,
                size: 18,
              ),
              SizedBox(
                width: 90,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    activeTrackColor: accent,
                    inactiveTrackColor: Colors.white24,
                    thumbColor: accent,
                  ),
                  child: Slider(
                    value: _volume.clamp(0.0, 100.0),
                    max: 100,
                    onChanged: (v) => _guard(() => _player.setVolume(v)),
                  ),
                ),
              ),
              _smallButton(
                _fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                _fullscreen ? 'Sair da tela cheia' : 'Tela cheia',
                _toggleFullscreen,
                active: _fullscreen,
              ),
            ],
          ),
          if (!widget.item.isLive)
            Row(
              children: [
                Text(
                  _fmt(
                    _seeking
                        ? Duration(milliseconds: _seekValue.round())
                        : _position,
                  ),
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
                Expanded(child: _timeline(accent, total, pos)),
                Text(
                  '-${_fmt(remaining < Duration.zero ? Duration.zero : remaining)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _smallButton(
    IconData icon,
    String tooltip,
    VoidCallback onPressed, {
    bool active = false,
  }) {
    return IconButton(
      icon: Icon(
        icon,
        color: active ? Theme.of(context).colorScheme.primary : Colors.white,
        size: 20,
      ),
      style: active
          ? IconButton.styleFrom(backgroundColor: Colors.white12)
          : null,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: () {
        onPressed();
        _poke();
      },
    );
  }

  /// Timeline fina com buffer e marcas de abertura/encerramento.
  Widget _timeline(Color accent, double total, double pos) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        double x(Duration d) =>
            total == 0 ? 0 : width * (d.inMilliseconds / total);
        return Stack(
          alignment: Alignment.center,
          children: [
            // Buffer
            Positioned(
              left: 24,
              right: 24,
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : _buffer.inMilliseconds / total,
                minHeight: 2,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation(Colors.white24),
              ),
            ),
            // Marcas de abertura/encerramento
            for (final s in _segments)
              Positioned(
                left: 24 + x(s.start) * ((width - 48) / width),
                width: (x(s.end) - x(s.start)) * ((width - 48) / width),
                child: Container(
                  height: 4,
                  color: accent.withValues(alpha: .55),
                ),
              ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                activeTrackColor: accent,
                inactiveTrackColor: Colors.transparent,
                thumbColor: accent,
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: pos.clamp(0.0, total == 0 ? 1.0 : total),
                max: total == 0 ? 1 : total,
                onChangeStart: (v) => setState(() {
                  _seeking = true;
                  _seekValue = v;
                }),
                onChanged: (v) => setState(() => _seekValue = v),
                onChangeEnd: (v) {
                  setState(() => _seeking = false);
                  _guard(() => _player.seek(Duration(milliseconds: v.round())));
                  _poke();
                },
              ),
            ),
          ],
        );
      },
    );
  }

  void _togglePanel(_PlayerPanel panel) {
    setState(() {
      _panel = _panel == panel ? _PlayerPanel.none : panel;
      _controlsVisible = true;
    });
    _poke();
  }

  void _closePanel() {
    if (_panel != _PlayerPanel.none) {
      setState(() => _panel = _PlayerPanel.none);
    }
    _poke();
  }

  /// Painel compacto subindo do canto direito da barra, como
  /// extensão do fundo dela: mesmo fundo escuro da barra, colado
  /// nela, cantos de cima arredondados. Nada de folha no meio
  /// da tela. Fontes, áudio e legendas usam o mesmo padrão.
  Widget _panelBox(Color accent) {
    final size = MediaQuery.sizeOf(context);
    final isSources = _panel == _PlayerPanel.sources;
    final width = (isSources || _panel == _PlayerPanel.episodes ? 440.0 : 380.0)
        .clamp(0.0, size.width - 16);
    final maxHeight = size.height * 0.62;
    final Widget content = switch (_panel) {
      _PlayerPanel.sources => widget.sourcesPanelBuilder!(
        context,
        _source,
        _switchSource,
        _closePanel,
      ),
      _PlayerPanel.audio => _trackPanel(audio: true, accent: accent),
      _PlayerPanel.subtitles => _trackPanel(audio: false, accent: accent),
      _PlayerPanel.episodes => _episodesPanel(accent),
      _PlayerPanel.none => const SizedBox.shrink(),
    };
    return Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        // Toque dentro do painel não fecha nem esconde controles.
        onTap: _poke,
        child: Container(
          width: width,
          constraints: BoxConstraints(maxHeight: maxHeight),
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            // Mesmo fundo da barra do player (um tiquinho mais
            // opaco pra ler por cima de cena clara).
            color: const Color(0xE60A0A0A),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(appSettings.geoRadius(12)),
            ),
          ),
          child: Theme(
            // Player é sempre escuro, mesmo com o app no claro.
            data: appSettings
                .theme(Brightness.dark)
                .copyWith(
                  colorScheme: ColorScheme.fromSeed(
                    seedColor: accent,
                    brightness: Brightness.dark,
                  ),
                ),
            child: content,
          ),
        ),
      ),
    );
  }

  /// Painel de episódios subindo do canto da barra, como o de
  /// Fontes: temporadas agrupadas, atual destacado, assistido
  /// marcado. Tocar noutro fecha o player devolvendo o
  /// episódio pra quem abriu tocar.
  Widget _episodesPanel(Color accent) {
    // Abre rolado até o episódio atual.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _currentEpisodeKey.currentContext;
      if (ctx != null && _panel == _PlayerPanel.episodes) {
        Scrollable.ensureVisible(ctx, alignment: 0.3);
      }
    });
    final seasons = <String, List<EpisodeItem>>{};
    for (final ep in widget.episodes) {
      final label = ep.isSpecial
          ? 'Especiais'
          : (ep.season != null && ep.season! > 0
                ? 'Temporada ${ep.season}'
                : 'Episódios');
      seasons.putIfAbsent(label, () => []).add(ep);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Episódios',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                tooltip: 'Fechar',
                visualDensity: VisualDensity.compact,
                onPressed: _closePanel,
              ),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              for (final entry in seasons.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Text(
                    entry.key,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                for (final ep in entry.value) _episodeTile(ep, accent),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _episodeTile(EpisodeItem ep, Color accent) {
    final current = ep.key == widget.episode?.key;
    final watched = widget.watchedEpisodes.contains(ep.key);
    return ListTile(
      key: current ? _currentEpisodeKey : null,
      dense: true,
      selected: current,
      selectedTileColor: accent.withValues(alpha: 0.16),
      leading: SizedBox(
        width: 36,
        child: Text(
          '${ep.number}',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: current ? accent : Colors.white70,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(
        ep.title?.isNotEmpty == true ? ep.title! : 'Episódio ${ep.number}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: ep.aired ? Colors.white : Colors.white38,
          fontSize: 13,
          fontWeight: current ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      subtitle: current
          ? Text('tocando agora', style: TextStyle(color: accent, fontSize: 11))
          : (ep.runtime != null
                ? Text(
                    '${ep.runtime} min',
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  )
                : null),
      trailing: watched
          ? Icon(Icons.check_circle, color: accent, size: 18)
          : null,
      onTap: ep.aired ? () => _chooseEpisode(ep) : null,
    );
  }

  /// Troca de fonte sem sair do vídeo, na mesma posição.
  Future<void> _switchSource(StreamSource chosen) async {
    _closePanel();
    if (chosen.url == _source.url && chosen.addonId == _source.addonId) {
      return; // mesma fonte: não reinicia nada
    }
    final at = _position;
    await _save();
    setState(() {
      _source = chosen;
      _tracks = const Tracks();
      _selected = const Track();
      _segments = const [];
      _autoSkipped.clear();
      _preferredApplied = false;
      _error = null;
      _buffering = true;
      _controlsVisible = true;
    });
    await _open(resumeAt: widget.item.isLive ? null : at);
    _poke();
  }

  Future<void> _setMpvProperty(String name, String value) async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    try {
      await platform.setProperty(name, value);
    } catch (_) {}
  }

  /// Atraso/adianto de áudio e legenda, ao vivo no motor.
  void _applyDelay({required bool audio}) {
    _setMpvProperty(
      audio ? 'audio-delay' : 'sub-delay',
      (audio ? _audioDelay : _subDelay).toStringAsFixed(2),
    );
  }

  /// Estilo da legenda aplicado na hora (mesmos valores das
  /// Configurações, persistidos por perfil).
  void _applySubtitleStyle() {
    _setMpvProperty('sub-font-size', '${appSettings.subSize.round()}');
    _setMpvProperty('sub-font', appSettings.subFont);
    _setMpvProperty('sub-color', appSettings.subColor);
    _setMpvProperty(
      'sub-back-color',
      appSettings.subBackground ? '#B0000000' : '#00000000',
    );
    _setMpvProperty('sub-border-size', appSettings.subBackground ? '0' : '2');
  }

  String _delayLabel(double v) {
    if (v == 0) return 'sem atraso';
    final sign = v > 0 ? '+' : '−';
    return '$sign${v.abs().toStringAsFixed(2).replaceAll('.', ',')} s';
  }

  /// Linha de ajuste de atraso: −0,5 −0,1 valor +0,1 +0,5 zerar.
  Widget _delayRow({required bool audio, required StateSetter sheetSetState}) {
    final value = audio ? _audioDelay : _subDelay;
    void bump(double delta) {
      sheetSetState(() {
        final next = ((value + delta) * 100).round() / 100;
        if (audio) {
          _audioDelay = next.clamp(-10, 10);
        } else {
          _subDelay = next.clamp(-10, 10);
        }
      });
      _applyDelay(audio: audio);
    }

    Widget btn(String label, VoidCallback onTap) => OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white24),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            audio ? 'Atraso do áudio' : 'Atraso da legenda',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              btn('−0,5', () => bump(-0.5)),
              btn('−0,1', () => bump(-0.1)),
              Text(
                _delayLabel(value),
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              btn('+0,1', () => bump(0.1)),
              btn('+0,5', () => bump(0.5)),
              if (value != 0)
                TextButton(
                  onPressed: () => bump(-value),
                  child: const Text('Zerar'),
                ),
            ],
          ),
          const Text(
            'Positivo atrasa, negativo adianta — pra corrigir '
            'quando sai do tempo.',
            style: TextStyle(color: Colors.white38, fontSize: 11),
          ),
        ],
      ),
    );
  }

  /// Painel compacto de áudio/legendas (mesmo padrão visual do
  /// painel de Fontes): faixas de verdade com idioma/codec/
  /// canais, atraso sempre presente — no áudio mesmo com uma
  /// faixa só ou nenhuma — e estilo rápido da legenda.
  Widget _trackPanel({required bool audio, required Color accent}) {
    // Só faixas de verdade: 'auto'/'no' do mpv não são opção.
    final audioTracks = _tracks.audio
        .where((t) => isRealTrackId(t.id))
        .toList();
    final subTracks = _tracks.subtitle
        .where((t) => isRealTrackId(t.id))
        .toList();
    final selectedId = audio ? _selected.audio.id : _selected.subtitle.id;
    // Ajustes dentro do painel redesenham o player (HUD já
    // redesenha 4x/s; o vídeo fica no RepaintBoundary).
    void panelSetState(VoidCallback fn) => setState(fn);
    Widget tile({
      required String id,
      required IconData icon,
      required String title,
      String subtitle = '',
      required VoidCallback onTap,
    }) {
      final selected = id == selectedId;
      return ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        leading: Icon(icon, color: selected ? accent : Colors.white70),
        title: Text(
          title,
          style: TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        subtitle: subtitle.isEmpty
            ? null
            : Text(
                subtitle,
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
        trailing: selected ? Icon(Icons.check, color: accent, size: 20) : null,
        onTap: () {
          onTap();
          _poke();
        },
      );
    }

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    audio ? 'Áudio' : 'Legendas',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18, color: Colors.white),
                  tooltip: 'Fechar',
                  visualDensity: VisualDensity.compact,
                  onPressed: _closePanel,
                ),
              ],
            ),
          ),
          if (audio && audioTracks.isEmpty)
            const ListTile(
              dense: true,
              title: Text(
                'Nenhuma faixa de áudio nesta fonte.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          if (!audio) ...[
            tile(
              id: 'no',
              icon: Icons.subtitles_off_outlined,
              title: 'Desligadas',
              onTap: () =>
                  _guard(() => _player.setSubtitleTrack(SubtitleTrack.no())),
            ),
            if (subTracks.isEmpty)
              const ListTile(
                dense: true,
                title: Text(
                  'Esta fonte não traz faixas de legenda.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
          ],
          for (
            var i = 0;
            i < (audio ? audioTracks.length : subTracks.length);
            i++
          )
            Builder(
              builder: (_) {
                final t = audio ? audioTracks[i] : subTracks[i];
                final label = trackDisplayLabel(
                  audio: audio,
                  index: i + 1,
                  title: t.title,
                  language: t.language,
                  codec: t.codec,
                  channels: t.channels,
                  channelsCount: t.channelscount,
                  samplerate: t.samplerate,
                  bitrate: t.bitrate,
                  isDefault: t.isDefault,
                );
                return tile(
                  id: t.id,
                  icon: audio
                      ? Icons.audiotrack_outlined
                      : Icons.subtitles_outlined,
                  title: label.title,
                  subtitle: label.subtitle,
                  onTap: () {
                    if (audio) {
                      _guard(() => _player.setAudioTrack(t as AudioTrack));
                    } else {
                      _guard(
                        () => _player.setSubtitleTrack(t as SubtitleTrack),
                      );
                    }
                  },
                );
              },
            ),
          const Divider(color: Colors.white12),
          // Atraso sempre aqui, áudio ou legenda, com ou sem
          // escolha de faixa.
          _delayRow(audio: audio, sheetSetState: panelSetState),
          if (!audio) _subtitleQuickSettings(panelSetState, accent),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// Configurações rápidas de legenda dentro do player: tamanho,
  /// fonte, cor e fundo — ao vivo e salvas no perfil.
  Widget _subtitleQuickSettings(StateSetter sheetSetState, Color accent) {
    const labelStyle = TextStyle(color: Colors.white70, fontSize: 12);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Estilo da legenda', style: labelStyle),
          Row(
            children: [
              const Text('Tamanho', style: labelStyle),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: accent,
                    thumbColor: accent,
                    inactiveTrackColor: Colors.white24,
                  ),
                  child: Slider(
                    value: appSettings.subSize.clamp(30, 90),
                    min: 30,
                    max: 90,
                    divisions: 12,
                    label: '${appSettings.subSize.round()}',
                    onChanged: (v) {
                      sheetSetState(() => appSettings.setSubSize(v));
                      _applySubtitleStyle();
                    },
                  ),
                ),
              ),
              Text(
                '${appSettings.subSize.round()}',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (value, nome) in const [
                ('sans-serif', 'Sem serifa'),
                ('serif', 'Com serifa'),
                ('monospace', 'Mono'),
              ])
                ChoiceChip(
                  label: Text(nome),
                  selected: appSettings.subFont == value,
                  onSelected: (_) {
                    sheetSetState(() => appSettings.setSubFont(value));
                    _applySubtitleStyle();
                  },
                ),
              for (final (hex, nome) in const [
                ('#FFFFFF', 'Branco'),
                ('#FFFF00', 'Amarelo'),
                ('#00FFFF', 'Ciano'),
                ('#00FF88', 'Verde'),
              ])
                ChoiceChip(
                  label: Text(nome),
                  selected: appSettings.subColor == hex,
                  onSelected: (_) {
                    sheetSetState(() => appSettings.setSubColor(hex));
                    _applySubtitleStyle();
                  },
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Fundo escuro atrás da legenda',
              style: TextStyle(color: Colors.white, fontSize: 13),
            ),
            value: appSettings.subBackground,
            onChanged: (v) {
              sheetSetState(() => appSettings.setSubBackground(v));
              _applySubtitleStyle();
            },
          ),
        ],
      ),
    );
  }
}
