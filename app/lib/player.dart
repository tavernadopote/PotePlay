import 'dart:async';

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
class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.item,
    required this.source,
    this.episode,
    this.onWatched,
  });

  final MediaItem item;
  final StreamSource source;
  final EpisodeItem? episode;

  /// Chamado uma vez ao passar de ~90% (marcar assistido no Simkl).
  final Future<void> Function()? onWatched;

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
  bool _opened = false;
  bool _seeking = false;
  double _seekValue = 0;
  DateTime _lastHudUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _diagTimer;
  String? _diagnostic;
  int? _textureWidth;
  int? _textureHeight;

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
    final w = (dw * factor).round().clamp(2, dw);
    final h = (dh * factor).round().clamp(2, dh);
    if (w == _textureWidth && h == _textureHeight) return;
    _textureWidth = w;
    _textureHeight = h;
    unawaited(
      _controller.setSize(width: w, height: h).catchError((_) {}),
    );
  }

  String get _title {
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
      const Duration(seconds: 2),
      (_) => _collectDiagnostic(),
    );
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
      _player.stream.error.listen((e) {
        // Erro de stream nunca derruba o app: vira tela amigável
        // com tentar de novo.
        if (mounted && !_opened) {
          setState(() => _error = _friendlyError(e));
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
        (appSettings.subPrimary != null ||
            appSettings.subSecondary != null)) {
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

  Future<void> _open() async {
    final url = widget.source.url;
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
      await _player
          .open(
            Media(
              url,
              httpHeaders: {
                'User-Agent': appUserAgent,
                ...widget.source.httpHeaders,
              },
            ),
            play: false,
          )
          .timeout(const Duration(seconds: 20));
      final resume = widget.item.isLive || !appSettings.resumePlayback
          ? null
          : await PlaybackProgress.load(widget.item, widget.episode);
      if (resume != null) await _player.seek(resume);
      await _player.play().timeout(const Duration(seconds: 10));
      _opened = true;
      _watchdog?.cancel();
      _detectSegments();
    } catch (e) {
      _watchdog?.cancel();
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
      if (appSettings.decoder != DecoderMode.cpu) 'hwdec-codecs': 'all',
      // Decode por CPU usando todos os núcleos (0 = automático,
      // igual ao padrão; explícito pra garantir).
      'vd-lavc-threads': '0',
      // framedrop padrão do mpv é só no vo; descartar também no
      // decoder picota. Só o Leve (compatibilidade) usa os dois.
      'framedrop': leve ? 'decoder+vo' : 'vo',
      'video-sync': appSettings.videoSync,
      'cache': 'yes',
      'cache-secs': '${appSettings.cacheSecs}',
      'demuxer-max-bytes': leve
          ? '75MiB'
          : '${(appSettings.cacheSecs * 1.25).round()}MiB',
      'demuxer-max-back-bytes': '50MiB',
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
    };
    for (final e in props.entries) {
      try {
        await platform.setProperty(e.key, e.value);
      } catch (_) {
        // Propriedade não suportada nesta build: segue o jogo.
      }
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
        final end = i + 1 < starts.length
            ? starts[i + 1].$1
            : start + const Duration(seconds: 90);
        found.add(SkipSegment(start, end, isEnding: isEnding));
      }
      if (mounted && found.isNotEmpty) setState(() => _segments = found);
    } catch (_) {
      // Sem capítulos: fica o botão de pular +90s no começo.
    }
  }

  void _maybeWatched() {
    if (_watchedFired || _duration == Duration.zero) return;
    if (_position.inSeconds >= _duration.inSeconds * 0.9) {
      _watchedFired = true;
      widget.onWatched?.call();
    }
  }

  Future<void> _save() =>
      PlaybackProgress.save(widget.item, widget.episode, _position, _duration);

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _playing) setState(() => _controlsVisible = false);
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
    _diagTimer?.cancel();
    _save();
    _hideTimer?.cancel();
    _saveTimer?.cancel();
    _watchdog?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  SkipSegment? get _activeSegment {
    for (final s in _segments) {
      if (_position >= s.start && _position < s.end) return s;
    }
    return null;
  }

  /// Sem capítulo de abertura: botão aparece nos primeiros 5 min e
  /// pula 90 segundos (duração típica de abertura).
  bool get _showGenericSkip =>
      appSettings.skipMode != SkipMode.off &&
      !widget.item.isLive &&
      _segments.isEmpty &&
      _duration > const Duration(minutes: 10) &&
      _position < const Duration(minutes: 5);

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      // Fundo escuro fixo: não segue o tema claro/escuro.
      backgroundColor: Colors.black,
      body: MouseRegion(
        onHover: (_) => _poke(),
        child: GestureDetector(
          onTap: () {
            setState(() => _controlsVisible = !_controlsVisible);
            if (_controlsVisible) _scheduleHide();
          },
          onDoubleTap: () => _guard(_player.playOrPause),
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: Video(controller: _controller, controls: NoVideoControls),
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
                      borderRadius: BorderRadius.circular(6),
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
                  (_activeSegment != null || _showGenericSkip))
                _skipButton(),
            ],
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
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Row(
        children: [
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
                borderRadius: BorderRadius.circular(4),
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
            widget.source.addonName,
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
        onPressed: () {
          if (segment != null) {
            _guard(() => _player.seek(segment.end));
          } else {
            _guard(() => _player.seek(_position + const Duration(seconds: 90)));
          }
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
              _smallButton(Icons.replay_10, 'Voltar 10s', () {
                final target = _position - const Duration(seconds: 10);
                _guard(
                  () => _player.seek(
                    target < Duration.zero ? Duration.zero : target,
                  ),
                );
              }),
              _smallButton(Icons.forward_10, 'Avançar 10s', () {
                _guard(
                  () => _player.seek(_position + const Duration(seconds: 10)),
                );
              }),
              const Spacer(),
              if (_tracks.audio.length > 1)
                _smallButton(
                  Icons.audiotrack_outlined,
                  'Áudio',
                  () => _trackMenu(audio: true),
                ),
              if (_tracks.subtitle.isNotEmpty)
                _smallButton(
                  Icons.subtitles_outlined,
                  'Legendas',
                  () => _trackMenu(audio: false),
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

  Widget _smallButton(IconData icon, String tooltip, VoidCallback onPressed) {
    return IconButton(
      icon: Icon(icon, color: Colors.white, size: 20),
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

  Future<void> _trackMenu({required bool audio}) async {
    final tracks = audio ? _tracks.audio : _tracks.subtitle;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141414),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                audio ? 'Faixa de áudio' : 'Legendas',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (!audio)
              ListTile(
                leading: const Icon(
                  Icons.subtitles_off_outlined,
                  color: Colors.white70,
                ),
                title: const Text(
                  'Desligadas',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  _guard(() => _player.setSubtitleTrack(SubtitleTrack.no()));
                  Navigator.of(context).pop();
                },
              ),
            for (final t in tracks)
              ListTile(
                leading: Icon(
                  audio ? Icons.audiotrack_outlined : Icons.subtitles_outlined,
                  color: Colors.white70,
                ),
                title: Text(
                  _trackLabel(t.title, t.language, t.id),
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () {
                  if (audio) {
                    _guard(() => _player.setAudioTrack(t as AudioTrack));
                  } else {
                    _guard(() => _player.setSubtitleTrack(t as SubtitleTrack));
                  }
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  String _trackLabel(String? title, String? language, String id) {
    final parts = [
      if (title != null && title.isNotEmpty) title,
      if (language != null && language.isNotEmpty) language.toUpperCase(),
    ];
    return parts.isEmpty ? 'Faixa $id' : parts.join(' · ');
  }
}
