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
  double? _seekDrag;
  double? _volumeDrag;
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
          nativeError: _state.error,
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
    return Scaffold(
      appBar: AppBar(title: const Text('Transmitir pra TV')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: PoteSpace.dialogMaxWidth,
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: PoteSpace.pageMargin(
                  width: MediaQuery.sizeOf(context).width,
                  tv: false,
                ),
                vertical: PoteSpace.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context),
                  const SizedBox(height: PoteSpace.md),
                  switch (_phase) {
                    _CastPhase.checking => const _CastBusy(
                      'Conferindo o Chromecast neste aparelho…',
                    ),
                    _CastPhase.unavailable => _unavailable(context),
                    _CastPhase.discovering => _discovering(context),
                    _CastPhase.connecting => _CastBusy(
                      'Conectando em ${_connectingName ?? 'aparelho'}…',
                    ),
                    _CastPhase.controls => _controls(context),
                  },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.item.posterUrl != null &&
            widget.item.posterUrl!.isNotEmpty) ...[
          ClipRRect(
            borderRadius: PoteRadius.card(context.geometry.radii),
            child: Image.network(
              widget.item.posterUrl!,
              width: 56,
              height: 84,
              fit: BoxFit.cover,
              cacheWidth: 112,
              errorBuilder: (_, _, _) => const SizedBox(width: 56, height: 84),
            ),
          ),
          const SizedBox(width: PoteSpace.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.item.title,
                style: theme.textTheme.titleMedium,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              if (widget.item.subtitle != null) ...[
                const SizedBox(height: PoteSpace.xxs),
                Text(
                  widget.item.subtitle!,
                  style: theme.textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (widget.startPositionMs >= 30000) ...[
                const SizedBox(height: PoteSpace.xxs),
                Text(
                  'Continua de ${castClockLabel(widget.startPositionMs)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        const Icon(Icons.cast, size: 28),
      ],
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
    final subs = widget.item.acceptedSubtitles;
    final durationMs = state.durationMs;
    final positionMs = state.positionMs.clamp(
      0,
      durationMs > 0 ? durationMs : state.positionMs,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CastNotice(
          icon: state.connected ? Icons.cast_connected : Icons.cast_outlined,
          text: state.connected
              ? 'Transmitindo pra ${state.deviceName ?? 'TV'}'
                    '${state.playerState == 'buffering' ? ' — carregando na TV…' : ''}'
                    '${state.playerState == 'paused' ? ' — pausado' : ''}'
              : 'A transmissão encerrou ou o aparelho saiu da '
                    'rede. O progresso ficou salvo onde parou.',
        ),
        if (state.error != null && state.error!.trim().isNotEmpty) ...[
          const SizedBox(height: PoteSpace.xs),
          _CastNotice(icon: Icons.error_outline, text: state.error!.trim()),
        ],
        const SizedBox(height: PoteSpace.md),
        if (durationMs > 0) ...[
          Slider(
            value: (_seekDrag ?? positionMs / durationMs).clamp(0.0, 1.0),
            onChanged: state.connected
                ? (v) => setState(() => _seekDrag = v)
                : null,
            onChangeEnd: state.connected
                ? (v) {
                    setState(() => _seekDrag = null);
                    unawaited(
                      CastService.instance.seek((v * durationMs).round()),
                    );
                  }
                : null,
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(castClockLabel(positionMs)),
              Text(castClockLabel(durationMs)),
            ],
          ),
        ] else
          Text(
            state.connected
                ? 'Posição ${castClockLabel(positionMs)}'
                : castClockLabel(positionMs),
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: PoteSpace.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.replay_10),
              tooltip: 'Voltar 10s',
              onPressed: state.connected
                  ? () => unawaited(
                      CastService.instance.seek(
                        (state.positionMs - 10000).clamp(
                          0,
                          durationMs > 0 ? durationMs : state.positionMs,
                        ),
                      ),
                    )
                  : null,
            ),
            IconButton(
              icon: Icon(
                state.playing ? Icons.pause_circle_filled : Icons.play_circle,
                size: 52,
              ),
              tooltip: state.playing ? 'Pausar' : 'Tocar',
              onPressed: state.connected
                  ? () => unawaited(
                      state.playing
                          ? CastService.instance.pause()
                          : CastService.instance.play(),
                    )
                  : null,
            ),
            IconButton(
              icon: const Icon(Icons.forward_10),
              tooltip: 'Avançar 10s',
              onPressed: state.connected
                  ? () => unawaited(
                      CastService.instance.seek(
                        (state.positionMs + 10000).clamp(
                          0,
                          durationMs > 0
                              ? durationMs
                              : state.positionMs + 10000,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              icon: Icon(
                state.muted || state.volume == 0
                    ? Icons.volume_off
                    : Icons.volume_up,
              ),
              tooltip: 'Mudo',
              onPressed: state.connected
                  ? () => unawaited(CastService.instance.setMuted(!state.muted))
                  : null,
            ),
            Expanded(
              child: Slider(
                value: (_volumeDrag ?? state.volume).clamp(0.0, 1.0),
                onChanged: state.connected
                    ? (v) {
                        setState(() => _volumeDrag = v);
                        unawaited(CastService.instance.setVolume(v));
                      }
                    : null,
                onChangeEnd: (_) => setState(() => _volumeDrag = null),
              ),
            ),
          ],
        ),
        if (subs.isNotEmpty) ...[
          const SizedBox(height: PoteSpace.xs),
          Wrap(
            spacing: PoteSpace.xs,
            runSpacing: PoteSpace.xs,
            children: [
              ChoiceChip(
                label: const Text('Sem legenda'),
                selected: state.activeSubtitleIndex < 0,
                onSelected: state.connected
                    ? (_) => unawaited(CastService.instance.setSubtitle(-1))
                    : null,
              ),
              for (var i = 0; i < subs.length; i++)
                ChoiceChip(
                  label: Text(subs[i].label ?? subs[i].lang),
                  selected: state.activeSubtitleIndex == i,
                  onSelected: state.connected
                      ? (_) => unawaited(CastService.instance.setSubtitle(i))
                      : null,
                ),
            ],
          ),
        ],
        const SizedBox(height: PoteSpace.lg),
        if (state.connected) ...[
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 18),
            label: const Text('Fechar (continua transmitindo)'),
          ),
          const SizedBox(height: PoteSpace.xs),
          OutlinedButton.icon(
            onPressed: () => unawaited(_disconnectAndLeave()),
            icon: const Icon(Icons.cast_outlined, size: 18),
            label: const Text('Encerrar transmissão'),
          ),
        ] else
          FilledButton.tonalIcon(
            onPressed: _startDiscovery,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Procurar aparelho de novo'),
          ),
      ],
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
