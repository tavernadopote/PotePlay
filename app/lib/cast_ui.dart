// Transmitir direto (Chromecast) sem abrir o episódio no
// aparelho: o menu do episódio resolve a fonte e cai direto
// nesta tela — escolher o aparelho, conectar e controlar.
// O player local nunca carrega; quem busca o vídeo é o
// receiver (Chromecast/TV com Cast), então os avisos honestos
// da fonte (header, MKV, legenda) aparecem ANTES de conectar.
//
// Pré-requisito do receptor (registrado na fila, item 9): a TV
// precisa estar com o Chromecast built-in/Google Cast ativo e
// o Google Play Services dela funcionando — se o debloat
// desativou algum dos dois, nenhum aparelho aparece aqui, e a
// tela diz isso em vez de fingir que está procurando pra
// sempre. Nada aqui presume que o receptor está pronto.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import 'cast.dart';
import 'extensions.dart';
import 'settings/design_system.dart';

/// Sender Cast só existe no Android (celular/tablet). Quem
/// chama ainda esconde na TV (lá quem recebe é ela) e no PC
/// (sem SDK sender oficial) — mesmo critério do botão do
/// player.
bool get castDirectPlatform => Platform.isAndroid;

/// Item da fila a partir de uma fonte resolvida, sem player:
/// legendas externas da fonte atravessam (só WebVTT/TTML o
/// receiver aceita; o resto cai em [CastMediaItem.toMap]).
CastMediaItem castItemForSource({
  required StreamSource source,
  required String title,
  String? subtitle,
  String? posterUrl,
}) {
  final seen = <String>{};
  final subs = <CastSubtitle>[];
  for (final s in source.externalSubtitles) {
    if (seen.add(s.url)) {
      subs.add(CastSubtitle(lang: s.lang, url: s.url, label: s.lang));
    }
  }
  return CastMediaItem(
    url: source.url ?? '',
    title: title,
    subtitle: subtitle ?? source.addonName,
    posterUrl: posterUrl,
    contentType: castContentType(source.url ?? '', filename: source.filename),
    subtitles: subs,
  );
}

/// Avisos honestos da fonte resolvida (antes de conectar).
List<String> castWarningsForSource(StreamSource source) => castSourceWarnings(
  url: source.url,
  notWebReady: source.notWebReady,
  hasHeaders: source.httpHeaders.isNotEmpty,
  filename: source.filename,
  subtitleUrls: [for (final s in source.externalSubtitles) s.url],
);

/// "23:14" / "1:02:03" pros controles da transmissão.
String castClockLabel(int ms) {
  final total = Duration(milliseconds: ms < 0 ? 0 : ms);
  final h = total.inHours;
  final m = total.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = total.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${total.inMinutes}:$s';
}

/// Procurando há um tempo e nada apareceu: hora de mostrar a
/// lista de conferência do receptor em vez de só o spinner.
bool castShowDiscoveryChecklist({
  required int deviceCount,
  required Duration searchingFor,
}) => deviceCount == 0 && searchingFor >= const Duration(seconds: 12);

/// Mensagem de falha ao conectar: erro do nativo quando ele
/// sabe o motivo; senão, o caminho de conferência — nunca um
/// "algo deu errado" seco.
String castConnectFailureMessage({
  String? nativeError,
  required String deviceName,
}) {
  final known = nativeError?.trim();
  if (known != null && known.isNotEmpty) return known;
  return 'Não consegui transmitir pra $deviceName. Confira se '
      'o aparelho está ligado, no mesmo Wi-Fi do celular e com '
      'o Google Cast/Chromecast built-in e o Google Play '
      'Services dele ativos — se algum foi desativado (debloat), '
      'o Cast não responde.';
}

/// Abre a tela de transmissão direta já com a fonte resolvida.
/// [onProgress] recebe posição/duração do receiver (pra salvar
/// o continuar e marcar assistido sem player local).
Future<void> showCastDirectFlow(
  BuildContext context, {
  required CastMediaItem item,
  required List<String> warnings,
  int startPositionMs = 0,
  void Function(Duration position, Duration duration)? onProgress,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => CastDirectPage(
        item: item,
        warnings: warnings,
        startPositionMs: startPositionMs,
        onProgress: onProgress,
      ),
    ),
  );
}

enum _CastPhase { checking, unavailable, discovering, connecting, controls }

/// Tela única do transmitir direto: conferir o sender,
/// procurar aparelhos, conectar e controlar — cada passo com
/// estado visível e erro honesto, sem abrir o episódio aqui.
class CastDirectPage extends StatefulWidget {
  const CastDirectPage({
    super.key,
    required this.item,
    required this.warnings,
    this.startPositionMs = 0,
    this.onProgress,
  });

  final CastMediaItem item;
  final List<String> warnings;
  final int startPositionMs;
  final void Function(Duration position, Duration duration)? onProgress;

  @override
  State<CastDirectPage> createState() => _CastDirectPageState();
}

class _CastDirectPageState extends State<CastDirectPage> {
  _CastPhase _phase = _CastPhase.checking;
  List<CastDevice> _devices = const [];
  CastPlaybackState _state = const CastPlaybackState();
  String? _failure;
  String? _connectingName;
  DateTime _searchingSince = DateTime.now();
  Timer? _pollTimer;
  StreamSubscription<CastPlaybackState>? _stateSub;
  int _lastProgressSecond = -1;

  @override
  void initState() {
    super.initState();
    _stateSub = CastService.instance.states.listen(_onState);
    unawaited(_checkAvailable());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    unawaited(_stateSub?.cancel());
    // Sair da tela não encerra a transmissão (fechar mantém
    // tocando na TV); só para de procurar aparelho.
    unawaited(CastService.instance.stopDiscovery());
    super.dispose();
  }

  void _onState(CastPlaybackState state) {
    if (!mounted) return;
    setState(() => _state = state);
    if (state.connected && state.positionMs > 0) {
      final second = state.positionMs ~/ 1000;
      if ((second - _lastProgressSecond).abs() >= 5) {
        _lastProgressSecond = second;
        widget.onProgress?.call(
          Duration(milliseconds: state.positionMs),
          Duration(milliseconds: state.durationMs),
        );
      }
    }
    // Sessão que abriu depois do timeout (ou já existia):
    // cai nos controles em vez de ficar na lista.
    if (state.connected && _phase == _CastPhase.connecting) {
      setState(() => _phase = _CastPhase.controls);
      _stopPolling();
    }
  }

  Future<void> _checkAvailable() async {
    setState(() {
      _phase = _CastPhase.checking;
      _failure = null;
    });
    final ok = await CastService.instance.available();
    if (!mounted) return;
    if (!ok) {
      setState(() => _phase = _CastPhase.unavailable);
      return;
    }
    _startDiscovery();
  }

  void _startDiscovery() {
    setState(() {
      _phase = _CastPhase.discovering;
      _failure = null;
      _searchingSince = DateTime.now();
    });
    unawaited(_refreshDevices());
    _pollTimer?.cancel();
    // Descoberta é assíncrona (mDNS): relê a lista enquanto a
    // tela de escolha estiver aberta. Aparelho que liga ou
    // volta do debloat aparece sem sair e voltar.
    _pollTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_refreshDevices()),
    );
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    unawaited(CastService.instance.stopDiscovery());
  }

  Future<void> _refreshDevices() async {
    final found = await CastService.instance.startDiscovery();
    if (!mounted) return;
    setState(() => _devices = found);
  }

  Future<void> _connect(CastDevice device) async {
    if (widget.item.url.isEmpty) {
      setState(
        () => _failure =
            'Esta fonte não tem endereço HTTP pra TV buscar '
            'sozinha — escolha outra fonte em Fontes.',
      );
      return;
    }
    setState(() {
      _phase = _CastPhase.connecting;
      _connectingName = device.name;
      _failure = null;
    });
    _stopPolling();
    var ok = false;
    try {
      // Sem timeout, receptor desativado pendura a tela pra
      // sempre: 30 s e o erro vira honesto. Se a sessão abrir
      // depois disso, o estado ao vivo leva pros controles.
      ok = await CastService.instance
          .connectAndLoad(
            deviceId: device.id,
            queue: [widget.item],
            positionMs: widget.startPositionMs,
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      ok = _state.connected;
      if (!ok && mounted) {
        setState(() {
          _phase = _CastPhase.discovering;
          _failure =
              'O aparelho não respondeu em 30 segundos. '
              'Confira se o Google Cast/Chromecast built-in e o '
              'Google Play Services da TV estão ativos e se ela '
              'está no mesmo Wi-Fi — receptor desativado no '
              'debloat não aparece nem responde.';
        });
        _startDiscoveryKeepingFailure();
        return;
      }
    }
    if (!mounted) return;
    if (ok) {
      setState(() => _phase = _CastPhase.controls);
    } else {
      setState(() {
        _phase = _CastPhase.discovering;
        _failure = castConnectFailureMessage(
          nativeError: _state.error ?? CastService.instance.lastConnectError,
          deviceName: device.name,
        );
      });
      _startDiscoveryKeepingFailure();
    }
  }

  /// Volta a procurar sem apagar o erro que a pessoa precisa
  /// ler (o _startDiscovery limpa a falha).
  void _startDiscoveryKeepingFailure() {
    final failure = _failure;
    _startDiscovery();
    setState(() => _failure = failure);
  }

  Future<void> _disconnectAndLeave() async {
    // Última posição antes de encerrar: o continuar fica onde
    // a TV parou.
    if (_state.positionMs > 0) {
      widget.onProgress?.call(
        Duration(milliseconds: _state.positionMs),
        Duration(milliseconds: _state.durationMs),
      );
    }
    await CastService.instance.disconnect();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final margin = PoteSpace.pageMargin(
      width: MediaQuery.sizeOf(context).width,
      tv: false,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Transmitir pra TV')),
      body: SafeArea(
        // Controle remoto mora na tela inteira: mídia no topo,
        // controles no meio e encerrar/fechar no fim. Antes o
        // conteúdo inteiro era centralizado como um diálogo, com
        // metade da tela vazia em cima e embaixo (print do
        // Leandro, 28/12/2026). Em janela baixa continua rolando.
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              margin,
              PoteSpace.md,
              margin,
              PoteSpace.lg,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - PoteSpace.md - PoteSpace.lg,
              ),
              child: IntrinsicHeight(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: PoteSpace.dialogMaxWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(context),
                        const SizedBox(height: PoteSpace.md),
                        Expanded(
                          child: switch (_phase) {
                            _CastPhase.checking => const Align(
                              alignment: Alignment.topCenter,
                              child: _CastBusy(
                                'Conferindo o Chromecast neste aparelho…',
                              ),
                            ),
                            _CastPhase.unavailable => Align(
                              alignment: Alignment.topCenter,
                              child: _unavailable(context),
                            ),
                            _CastPhase.discovering => Align(
                              alignment: Alignment.topCenter,
                              child: _discovering(context),
                            ),
                            _CastPhase.connecting => Align(
                              alignment: Alignment.topCenter,
                              child: _CastBusy(
                                'Conectando em '
                                '${_connectingName ?? 'aparelho'}…',
                              ),
                            ),
                            _CastPhase.controls => _controls(context),
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final posterUrl = widget.item.posterUrl;
    return PotePanel(
      padding: const EdgeInsets.all(PoteSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Raio de pôster com teto: o raio de card da geometria
          // "bem redondo" transformava a capa estreita num oval.
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: posterUrl != null && posterUrl.isNotEmpty
                ? Image.network(
                    posterUrl,
                    width: 72,
                    height: 108,
                    fit: BoxFit.cover,
                    cacheWidth: 144,
                    errorBuilder: (_, _, _) => _posterPlaceholder(context),
                  )
                : _posterPlaceholder(context),
          ),
          const SizedBox(width: PoteSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.item.title,
                  style: theme.textTheme.titleLarge,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if (widget.item.subtitle != null &&
                    widget.item.subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: PoteSpace.xxs),
                  Text(
                    widget.item.subtitle!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (widget.startPositionMs >= 30000) ...[
                  const SizedBox(height: PoteSpace.xs),
                  Text(
                    'Continua de ${castClockLabel(widget.startPositionMs)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: PoteSpace.sm),
          CircleAvatar(
            radius: 20,
            backgroundColor: theme.colorScheme.primaryContainer,
            foregroundColor: theme.colorScheme.onPrimaryContainer,
            child: const Icon(Icons.cast, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _posterPlaceholder(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 72,
      height: 108,
      color: theme.colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.movie_outlined,
        size: 28,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _unavailable(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _CastNotice(
          icon: Icons.cast_outlined,
          text:
              'O Google Cast não está disponível neste aparelho. '
              'Transmitir precisa do Google Play Services ativo '
              'no celular — sem ele, não há como procurar a TV. '
              'Assistir aqui no aparelho continua normal.',
        ),
        const SizedBox(height: PoteSpace.sm),
        FilledButton.tonalIcon(
          onPressed: () => unawaited(_checkAvailable()),
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Tentar de novo'),
        ),
      ],
    );
  }

  Widget _discovering(BuildContext context) {
    final searchingFor = DateTime.now().difference(_searchingSince);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final warning in widget.warnings) ...[
          _CastNotice(icon: Icons.info_outline, text: warning),
          const SizedBox(height: PoteSpace.xs),
        ],
        if (_failure != null) ...[
          _CastNotice(icon: Icons.error_outline, text: _failure!),
          const SizedBox(height: PoteSpace.xs),
        ],
        if (_state.connected) ...[
          _CastNotice(
            icon: Icons.cast_connected,
            text:
                'Já transmitindo pra '
                '${_state.deviceName ?? 'TV'}. Tocar num aparelho '
                'abaixo troca o vídeo pra este título; ou só abra '
                'os controles do que já está tocando.',
          ),
          const SizedBox(height: PoteSpace.xs),
          FilledButton.tonalIcon(
            onPressed: () {
              _stopPolling();
              setState(() => _phase = _CastPhase.controls);
            },
            icon: const Icon(Icons.settings_remote_outlined, size: 18),
            label: const Text('Só abrir os controles'),
          ),
          const SizedBox(height: PoteSpace.sm),
        ],
        Text(
          'Escolha o aparelho',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: PoteSpace.xs),
        if (_devices.isEmpty) ...[
          const _CastBusy(
            'Procurando aparelhos na rede… Chromecast ou TV com '
            'Cast, no mesmo Wi-Fi do celular.',
          ),
          if (castShowDiscoveryChecklist(
            deviceCount: _devices.length,
            searchingFor: searchingFor,
          )) ...[
            const SizedBox(height: PoteSpace.sm),
            const _CastNotice(
              icon: Icons.checklist_outlined,
              text:
                  'Nada apareceu ainda. Confira na TV: ela está '
                  'ligada e no mesmo Wi-Fi; o Chromecast '
                  'built-in/Google Cast está ativado; e o Google '
                  'Play Services da TV está ativo (se o debloat '
                  'desativou algum dos dois, o Cast não aparece '
                  'nem responde — reativar é o pré-requisito do '
                  'teste). A procura continua enquanto esta tela '
                  'estiver aberta.',
            ),
          ],
        ] else
          for (final device in _devices)
            Card(
              child: ListTile(
                selected: device.selected,
                selectedTileColor: Theme.of(context).colorScheme.primary
                    .withValues(alpha: PoteAlpha.selected),
                leading: Icon(
                  device.selected ? Icons.cast_connected : Icons.cast,
                ),
                title: Text(device.name),
                subtitle: device.description == null
                    ? null
                    : Text(device.description!),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => unawaited(_connect(device)),
              ),
            ),
      ],
    );
  }

  Widget _controls(BuildContext context) {
    final state = _state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CastStatus(state: state),
        if (state.error != null && state.error!.trim().isNotEmpty) ...[
          const SizedBox(height: PoteSpace.xs),
          _CastNotice(icon: Icons.error_outline, text: state.error!.trim()),
        ],
        const SizedBox(height: PoteSpace.md),
        CastRemoteControls(
          state: state,
          subtitles: widget.item.acceptedSubtitles,
        ),
        const Spacer(),
        const SizedBox(height: PoteSpace.lg),
        if (state.connected) ...[
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 18),
            label: const Text('Fechar (continua transmitindo)'),
          ),
          const SizedBox(height: PoteSpace.xs),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => unawaited(_disconnectAndLeave()),
            icon: const Icon(Icons.cast_outlined, size: 18),
            label: const Text('Encerrar transmissão'),
          ),
        ] else
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _startDiscovery,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Procurar aparelho de novo'),
          ),
      ],
    );
  }
}

/// Estado da TV numa linha legível: aparelho em destaque e o
/// que ele está fazendo embaixo — sem misturar tudo numa frase.
class _CastStatus extends StatelessWidget {
  const _CastStatus({required this.state});

  final CastPlaybackState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final buffering = state.connected && state.playerState == 'buffering';
    final detail = !state.connected
        ? 'A transmissão encerrou ou o aparelho saiu da rede. '
              'O progresso ficou salvo onde parou.'
        : buffering
        ? 'Carregando na TV…'
        : state.playerState == 'paused'
        ? 'Pausado na TV'
        : state.playing
        ? 'Tocando na TV'
        : 'Conectado à TV';
    return PotePanel(
      padding: const EdgeInsets.symmetric(
        horizontal: PoteSpace.md,
        vertical: PoteSpace.sm,
      ),
      child: Row(
        children: [
          if (buffering)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          else
            Icon(
              state.connected ? Icons.cast_connected : Icons.cast_outlined,
              size: 22,
              color: state.connected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          const SizedBox(width: PoteSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  state.connected
                      ? 'Transmitindo pra ${state.deviceName ?? 'TV'}'
                      : 'Sem transmissão',
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Controle remoto da transmissão, um molde só pra tela direta
/// e pro diálogo dentro do player: linha do tempo, transporte
/// alinhado pelo centro, volume e legenda externa.
///
/// Tamanhos explícitos de propósito: o tema aperta IconButton
/// pra régua da dock (36) e o play de 52 vazava pra cima do
/// slider de volume, com -10s/+10s desalinhados (print do
/// Leandro, 28/12/2026). Aqui cada botão declara o próprio
/// tamanho e a fileira tem altura fixa.
class CastRemoteControls extends StatefulWidget {
  const CastRemoteControls({
    super.key,
    required this.state,
    this.subtitles = const [],
    this.onSeek,
    this.onPlayPause,
    this.onVolume,
    this.onMuteToggle,
    this.onSubtitle,
    this.onQueuePrevious,
    this.onQueueNext,
  });

  final CastPlaybackState state;
  final List<CastSubtitle> subtitles;

  /// Sem callback, fala com o sender nativo. Os callbacks
  /// existem pra teste e pra quem já tem o serviço na mão.
  final ValueChanged<int>? onSeek;
  final VoidCallback? onPlayPause;
  final ValueChanged<double>? onVolume;
  final VoidCallback? onMuteToggle;
  final ValueChanged<int>? onSubtitle;
  final VoidCallback? onQueuePrevious;
  final VoidCallback? onQueueNext;

  @override
  State<CastRemoteControls> createState() => _CastRemoteControlsState();
}

class _CastRemoteControlsState extends State<CastRemoteControls> {
  double? _seekDrag;
  double? _volumeDrag;

  void _seek(int positionMs) {
    if (widget.onSeek != null) {
      widget.onSeek!(positionMs);
    } else {
      unawaited(CastService.instance.seek(positionMs));
    }
  }

  void _playPause() {
    if (widget.onPlayPause != null) {
      widget.onPlayPause!();
    } else {
      unawaited(
        widget.state.playing
            ? CastService.instance.pause()
            : CastService.instance.play(),
      );
    }
  }

  void _volume(double value) {
    if (widget.onVolume != null) {
      widget.onVolume!(value);
    } else {
      unawaited(CastService.instance.setVolume(value));
    }
  }

  void _muteToggle() {
    if (widget.onMuteToggle != null) {
      widget.onMuteToggle!();
    } else {
      unawaited(CastService.instance.setMuted(!widget.state.muted));
    }
  }

  void _subtitle(int index) {
    if (widget.onSubtitle != null) {
      widget.onSubtitle!(index);
    } else {
      unawaited(CastService.instance.setSubtitle(index));
    }
  }

  Widget _transportButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required double size,
    required double iconSize,
    required bool filled,
    required VoidCallback? onPressed,
  }) {
    final style = IconButton.styleFrom(
      fixedSize: Size.square(size),
      minimumSize: Size.square(size),
      maximumSize: Size.square(size),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final glyph = Icon(icon, size: iconSize);
    return filled
        ? IconButton.filled(
            key: key,
            style: style,
            icon: glyph,
            tooltip: tooltip,
            onPressed: onPressed,
          )
        : IconButton.filledTonal(
            key: key,
            style: style,
            icon: glyph,
            tooltip: tooltip,
            onPressed: onPressed,
          );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = widget.state;
    final connected = state.connected;
    final durationMs = state.durationMs;
    final positionMs = state.positionMs.clamp(
      0,
      durationMs > 0 ? durationMs : state.positionMs,
    );
    final shownPositionMs = durationMs > 0 && _seekDrag != null
        ? (_seekDrag! * durationMs).round()
        : positionMs;
    final volume = (_volumeDrag ?? state.volume).clamp(0.0, 1.0);
    final buffering = connected && state.playerState == 'buffering';

    return PotePanel(
      padding: const EdgeInsets.fromLTRB(
        PoteSpace.md,
        PoteSpace.sm,
        PoteSpace.md,
        PoteSpace.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Linha do tempo sempre presente: sem duração da TV
          // ela fica desligada e nomeia isso, em vez de sumir e
          // deixar só um "Posição 0:00" solto.
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
            ),
            child: Slider(
              key: const ValueKey('cast-seek-slider'),
              value: durationMs > 0
                  ? (_seekDrag ?? positionMs / durationMs).clamp(0.0, 1.0)
                  : 0,
              semanticFormatterCallback: (_) =>
                  'Posição ${castClockLabel(shownPositionMs)}'
                  '${durationMs > 0 ? ' de ${castClockLabel(durationMs)}' : ''}',
              onChanged: connected && durationMs > 0
                  ? (v) => setState(() => _seekDrag = v)
                  : null,
              onChangeEnd: connected && durationMs > 0
                  ? (v) {
                      setState(() => _seekDrag = null);
                      _seek((v * durationMs).round());
                    }
                  : null,
            ),
          ),
          Row(
            children: [
              Text(
                castClockLabel(shownPositionMs),
                style: theme.textTheme.bodySmall,
              ),
              const Spacer(),
              Text(
                durationMs > 0
                    ? '-${castClockLabel(durationMs - shownPositionMs)}'
                    : '--:--',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (connected && durationMs <= 0) ...[
            const SizedBox(height: PoteSpace.xxs),
            Text(
              'A TV ainda não informou a duração.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: PoteSpace.sm),
          SizedBox(
            height: 76,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.onQueuePrevious != null) ...[
                  _transportButton(
                    key: const ValueKey('cast-queue-previous'),
                    icon: Icons.skip_previous,
                    tooltip: 'Anterior na fila',
                    size: 48,
                    iconSize: 24,
                    filled: false,
                    onPressed: connected ? widget.onQueuePrevious : null,
                  ),
                  const SizedBox(width: PoteSpace.sm),
                ],
                _transportButton(
                  key: const ValueKey('cast-replay-10'),
                  icon: Icons.replay_10,
                  tooltip: 'Voltar 10s',
                  size: 56,
                  iconSize: 28,
                  filled: false,
                  onPressed: connected
                      ? () => _seek(
                          (state.positionMs - 10000).clamp(
                            0,
                            durationMs > 0 ? durationMs : state.positionMs,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: PoteSpace.md),
                // Play/pausa é o botão principal do controle:
                // maior que os vizinhos, mas dentro da fileira.
                // Carregando na TV mostra spinner em vez de um
                // play que finge que está pausado.
                IconButton.filled(
                  key: const ValueKey('cast-play-pause'),
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(72),
                    minimumSize: const Size.square(72),
                    maximumSize: const Size.square(72),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: buffering
                      ? const SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        )
                      : Icon(
                          state.playing ? Icons.pause : Icons.play_arrow,
                          size: 38,
                        ),
                  tooltip: buffering
                      ? 'Carregando na TV'
                      : state.playing
                      ? 'Pausar'
                      : 'Tocar',
                  onPressed: connected ? _playPause : null,
                ),
                const SizedBox(width: PoteSpace.md),
                _transportButton(
                  key: const ValueKey('cast-forward-10'),
                  icon: Icons.forward_10,
                  tooltip: 'Avançar 10s',
                  size: 56,
                  iconSize: 28,
                  filled: false,
                  onPressed: connected
                      ? () => _seek(
                          (state.positionMs + 10000).clamp(
                            0,
                            durationMs > 0
                                ? durationMs
                                : state.positionMs + 10000,
                          ),
                        )
                      : null,
                ),
                if (widget.onQueueNext != null) ...[
                  const SizedBox(width: PoteSpace.sm),
                  _transportButton(
                    key: const ValueKey('cast-queue-next'),
                    icon: Icons.skip_next,
                    tooltip: 'Próximo na fila',
                    size: 48,
                    iconSize: 24,
                    filled: false,
                    onPressed: connected ? widget.onQueueNext : null,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: PoteSpace.sm),
          const Divider(height: 1),
          const SizedBox(height: PoteSpace.xs),
          Row(
            children: [
              IconButton.filledTonal(
                key: const ValueKey('cast-mute'),
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(44),
                  minimumSize: const Size.square(44),
                  maximumSize: const Size.square(44),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: Icon(
                  state.muted || volume == 0
                      ? Icons.volume_off
                      : volume < 0.5
                      ? Icons.volume_down
                      : Icons.volume_up,
                  size: 22,
                ),
                tooltip: state.muted ? 'Reativar som' : 'Mudo',
                onPressed: connected ? _muteToggle : null,
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 9,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 18,
                    ),
                  ),
                  child: Slider(
                    key: const ValueKey('cast-volume-slider'),
                    value: volume,
                    semanticFormatterCallback: (_) =>
                        'Volume ${(volume * 100).round()}%',
                    onChanged: connected
                        ? (v) {
                            setState(() => _volumeDrag = v);
                            _volume(v);
                          }
                        : null,
                    onChangeEnd: (_) => setState(() => _volumeDrag = null),
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  '${(volume * 100).round()}%',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          if (widget.subtitles.isNotEmpty) ...[
            const SizedBox(height: PoteSpace.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Legenda', style: theme.textTheme.titleSmall),
            ),
            const SizedBox(height: PoteSpace.xs),
            IgnorePointer(
              ignoring: !connected,
              child: Opacity(
                opacity: connected ? 1 : 0.5,
                child: Wrap(
                  spacing: PoteSpace.xs,
                  runSpacing: PoteSpace.xs,
                  children: [
                    PoteChoiceChip(
                      label: 'Sem legenda',
                      selected: state.activeSubtitleIndex < 0,
                      onSelected: (_) => _subtitle(-1),
                    ),
                    for (var i = 0; i < widget.subtitles.length; i++)
                      PoteChoiceChip(
                        label:
                            widget.subtitles[i].label ??
                            widget.subtitles[i].lang,
                        selected: state.activeSubtitleIndex == i,
                        onSelected: (_) => _subtitle(i),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CastBusy extends StatelessWidget {
  const _CastBusy(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: PoteSpace.md),
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: PoteSpace.sm),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _CastNotice extends StatelessWidget {
  const _CastNotice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(PoteSpace.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: PoteRadius.panel(context.geometry.radii),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: PoteSpace.sm),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
