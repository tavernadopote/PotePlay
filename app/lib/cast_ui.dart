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

/// Sessão global, fila e tipos do Cast moram em cast.dart;
/// reexportados aqui pra quem já importa só a UI (main)
/// montar barra/botão e registrar a fila sem outro import.
export 'cast.dart';
import 'settings.dart' show ResumeAskMode;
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
  bool live = false,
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
    live: live,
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

/// Painel de Fontes embutido (o mesmo SourcesPanel do player,
/// com a hierarquia configurada): quem chama monta, esta tela
/// só abre e recebe a fonte escolhida. [current] é a fonte
/// transmitindo agora, marcada na lista.
/// Busca as fontes alternativas já ordenadas pela hierarquia
/// configurada, pra troca automática quando a TV recusa a
/// atual e a lista pronta ([CastDirectPage.fallbackSources])
/// acabou ou nem veio (escolha manual).
typedef CastFallbackLoader = Future<List<StreamSource>> Function();

typedef CastSourcesPanelBuilder = Widget Function(
  BuildContext context,
  StreamSource? current,
  void Function(StreamSource source) onChosen,
  VoidCallback onClose,
);

/// Pergunta continuar/começar na transmissão: SÓ na primeira
/// abertura, com marcador real (>= 30 s, mesmo limiar do
/// player interno — o marcador já é limpo perto do fim ao
/// salvar) e no modo Perguntar. Troca de fonte nunca pergunta:
/// é continuação da mesma sessão.
bool castResumePromptNeeded({
  required int markerMs,
  required ResumeAskMode mode,
}) => mode == ResumeAskMode.ask && markerMs >= 30000;

/// Posição inicial da primeira abertura conforme o modo
/// configurado (mesma lógica do player interno): começar do
/// início zera; continuar/perguntar parte do marcador (a
/// pergunta pode zerar depois, antes de conectar).
/// Reabrir o controle pula qualquer carga: só vale com
/// sessão viva; sem conexão, o fluxo normal de conectar
/// continua (nunca finge controle de transmissão morta).
bool castReopenSkipsLoad({
  required bool reopenExisting,
  required bool connected,
}) => reopenExisting && connected;

int castInitialPositionMs({
  required int markerMs,
  required ResumeAskMode mode,
}) => mode == ResumeAskMode.alwaysRestart ? 0 : markerMs;

/// Abre a tela de transmissão direta já com a fonte resolvida.
/// [onProgress] recebe posição/duração do receiver (pra salvar
/// o continuar e marcar assistido sem player local) — vale
/// pro item desta tela; com fila ([upcoming]/[resolveNext]),
/// quem quer progresso de cada item usa [onSessionProgress],
/// que recebe o item junto e continua valendo com a tela
/// fechada (a sessão global é quem guarda os callbacks).
/// Ao conectar, a sessão registra atual + [upcoming] e a
/// botão da dock passa a refletir a transmissão.
Future<void> showCastDirectFlow(
  BuildContext context, {
  required CastMediaItem item,
  required List<String> warnings,
  int startPositionMs = 0,
  void Function(Duration position, Duration duration)? onProgress,
  StreamSource? source,
  CastSourcesPanelBuilder? sourcesPanelBuilder,
  void Function(StreamSource source)? onSourceChanged,

  /// Próximas fontes da hierarquia, em ordem, pra troca
  /// automática se a TV recusar a atual (formato/codec troca
  /// na hora; timeout tenta a mesma 3 vezes antes).
  List<StreamSource> fallbackSources = const [],
  CastFallbackLoader? fallbackLoader,
  ResumeAskMode resumeAskMode = ResumeAskMode.ask,
  List<CastMediaItem> upcoming = const [],
  CastNextResolver? resolveNext,
  CastManualAddCallback? onAddManualMedia,
  CastProgressCallback? onSessionProgress,
  CastItemChangedCallback? onItemChanged,

  /// Reabrir o controle do que JÁ está transmitindo: só
  /// olhar/controlar, sem carregar a mídia de novo — recarregar
  /// reiniciava do zero e perdia o progresso (bug do Leandro,
  /// 31/12/2026). Quem chama é botão da dock/topo com mídia
  /// na TV; reproduzir mídia nova continua sem esta trava.
  bool reopenExisting = false,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => CastDirectPage(
        item: item,
        warnings: warnings,
        startPositionMs: startPositionMs,
        onProgress: onProgress,
        source: source,
        sourcesPanelBuilder: sourcesPanelBuilder,
        onSourceChanged: onSourceChanged,
        fallbackSources: fallbackSources,
        fallbackLoader: fallbackLoader,
        resumeAskMode: resumeAskMode,
        upcoming: upcoming,
        resolveNext: resolveNext,
        onAddManualMedia: onAddManualMedia,
        onSessionProgress: onSessionProgress,
        onItemChanged: onItemChanged,
        reopenExisting: reopenExisting,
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
    this.source,
    this.sourcesPanelBuilder,
    this.onSourceChanged,
    this.fallbackSources = const [],
    this.fallbackLoader,
    this.resumeAskMode = ResumeAskMode.ask,
    this.upcoming = const [],
    this.resolveNext,
    this.onAddManualMedia,
    this.onSessionProgress,
    this.onItemChanged,
    this.reopenExisting = false,
  });

  final CastMediaItem item;
  final List<String> warnings;

  /// Marcador de posição salvo (primeira abertura). A pergunta
  /// continuar/começar segue [resumeAskMode], igual ao player
  /// interno; troca de fonte depois nunca pergunta.
  final int startPositionMs;
  final void Function(Duration position, Duration duration)? onProgress;

  /// Fonte atual (marcada no painel de Fontes e trocável sem
  /// desconectar). Sem ela, o botão Fontes não aparece.
  final StreamSource? source;
  final CastSourcesPanelBuilder? sourcesPanelBuilder;
  final void Function(StreamSource source)? onSourceChanged;

  /// Fila de reserva da hierarquia pra troca automática.
  final List<StreamSource> fallbackSources;
  final CastFallbackLoader? fallbackLoader;
  final ResumeAskMode resumeAskMode;

  /// Próximos já resolvidos (ex.: próximos episódios com
  /// fonte conhecida): vão pra fila do receiver junto com o
  /// atual ao conectar. Sem eles, [resolveNext] resolve o
  /// próximo quando o atual termina.
  final List<CastMediaItem> upcoming;
  final CastNextResolver? resolveNext;

  /// Adicionar mídia manualmente à fila (botão nos
  /// controles). Sem ele, o botão não aparece.
  final CastManualAddCallback? onAddManualMedia;

  /// Progresso por item da sessão (fila inteira, tela aberta
  /// ou fechada). Sem ele, [onProgress] recebe só o item
  /// desta tela — posição de próximo episódio nunca grava
  /// por cima do episódio que abriu a transmissão.
  final CastProgressCallback? onSessionProgress;
  final CastItemChangedCallback? onItemChanged;

  /// Só reabrir o controle da transmissão viva: nenhum
  /// load, nenhuma pergunta, nenhuma interrupção.
  final bool reopenExisting;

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

  /// O painel de Fontes foi montado pra fonte/episódio desta
  /// tela: se a fila avançou pra outro item, Fontes some até
  /// trocar de fonte aqui de novo (senão marcaria/trocaria a
  /// fonte do episódio errado).
  bool _sourcesForCurrentItem = true;
  int _lastQueueLength = 0;

  // Fonte/item/avisos atuais: trocar em Fontes substitui os
  // três sem sair da tela nem desconectar.
  late CastMediaItem _item;
  late List<String> _warnings;
  StreamSource? _source;

  /// Posição da primeira abertura (marcador × modo, com a
  /// pergunta podendo zerar). Depois de conectar, quem manda
  /// é a posição do receptor/última conhecida.
  late int _initialPositionMs;

  /// Sessão já aberta ao abrir esta tela: carrega direto.
  bool _alreadyConnected = false;
  int _lastKnownPositionMs = 0;
  bool _switchingSource = false;
  String? _switchFailure;

  /// Troca automática: próximas fontes da hierarquia (HTTP,
  /// sem repetir tentada), loader de reserva uma vez só e
  /// trava pra recusa assíncrona não disparar duas trocas.
  final List<StreamSource> _fallbackQueue = [];
  final Set<String> _triedSourceKeys = {};
  bool _fallbackLoadTried = false;
  bool _autoSwitching = false;
  String? _handledAsyncErrorKey;
  Timer? _bufferingWatchdog;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _warnings = widget.warnings;
    _source = widget.source;
    _enqueueFallbacks(widget.fallbackSources);
    _initialPositionMs = castInitialPositionMs(
      markerMs: widget.startPositionMs,
      mode: widget.resumeAskMode,
    );
    _lastKnownPositionMs = _initialPositionMs;
    _stateSub = CastService.instance.states.listen(_onState);
    CastSession.instance.addListener(_onSessionChanged);
    // Reabrir controle (dock/topo com mídia tocando): nasce
    // nos controles com o estado vivo da sessão e NÃO
    // carrega nada — abrir pra olhar não pode reiniciar a
    // reprodução nem zerar o progresso (Leandro, 31/12/2026).
    if (castReopenSkipsLoad(
      reopenExisting: widget.reopenExisting,
      connected: CastSession.instance.connected,
    )) {
      _alreadyConnected = true;
      _phase = _CastPhase.controls;
      _connectingName = CastSession.instance.deviceName;
      _state = CastSession.instance.state;
      _lastKnownPositionMs = CastSession.instance.positionMs;
      _lastQueueLength = CastSession.instance.queue.length;
      return;
    }
    // Já conectado na TV (pareou antes, sem mídia ou com
    // outra): reproduzir carrega direto na sessão aberta,
    // sem escolher aparelho de novo (Leandro, 31/12/2026).
    _alreadyConnected = CastSession.instance.connected;
    if (_alreadyConnected) {
      _phase = _CastPhase.connecting;
      _connectingName = CastSession.instance.deviceName;
    }
    unawaited(_checkAvailable());
    // Pergunta continuar/começar SÓ aqui, na primeira
    // abertura e com marcador — igual ao player interno.
    // Troca de fonte é continuação e nunca pergunta.
    if (castResumePromptNeeded(
      markerMs: widget.startPositionMs,
      mode: widget.resumeAskMode,
    )) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _askResume();
        // Pergunta respondida: só então carrega na TV já
        // conectada, na posição decidida.
        if (_alreadyConnected && mounted) unawaited(_loadIntoConnected());
      });
    } else if (_alreadyConnected) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_loadIntoConnected()),
      );
    }
  }

  /// Carrega o item na sessão já aberta (sem escolher
  /// aparelho): mesmo conectar+registrar do toque no
  /// aparelho — no nativo, sessão conectada ignora o
  /// deviceId e só carrega a fila.
  Future<void> _loadIntoConnected() async {
    if (_item.url.isEmpty) {
      setState(() {
        _phase = _CastPhase.discovering;
        _failure =
            'Esta fonte não tem endereço HTTP pra TV buscar '
            'sozinha — escolha outra fonte em Fontes.';
      });
      _startDiscoveryKeepingFailure();
      return;
    }
    // Recusa da TV desce a hierarquia sozinha (avisando);
    // timeout tenta a mesma fonte até a 3ª vez.
    final ok = await _attemptWithFallback(() async {
      try {
        final loaded = await CastSession.instance
            .connect(
              deviceId: '',
              item: _item,
              upcoming: widget.upcoming,
              positionMs: _initialPositionMs,
              resolveNext: widget.resolveNext,
              onAddManualMedia: widget.onAddManualMedia,
              onProgress: _sessionProgress,
              onItemChanged: widget.onItemChanged,
            )
            .timeout(const Duration(seconds: 30));
        return (ok: loaded, timedOut: false, error: null);
      } on TimeoutException {
        return (ok: _state.connected, timedOut: !_state.connected, error: null);
      }
    });
    if (!mounted) return;
    if (ok) {
      if (_source != null) widget.onSourceChanged?.call(_source!);
      setState(() => _phase = _CastPhase.controls);
    } else {
      // Sessão caiu/recusou tudo: volta pra escolha de
      // aparelho com o motivo, sem fingir que carregou.
      setState(() {
        _phase = _CastPhase.discovering;
        _failure = castConnectFailureMessage(
          nativeError: _state.error ?? CastService.instance.lastConnectError,
          deviceName: _connectingName ?? 'TV',
        );
      });
      _startDiscoveryKeepingFailure();
    }
  }

  Future<void> _askResume() async {
    if (!mounted) return;
    final at = widget.startPositionMs;
    final keep = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Continuar de onde parou?'),
        content: Text('Você parou em ${castClockLabel(at)}.'),
        actions: [
          OutlinedButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            icon: const Icon(Icons.replay, size: 18),
            label: const Text('Começar do início'),
          ),
          FilledButton.icon(
            autofocus: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.play_arrow, size: 18),
            label: Text('Continuar em ${castClockLabel(at)}'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() {
      _initialPositionMs = keep == true ? at : 0;
      _lastKnownPositionMs = _initialPositionMs;
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _bufferingWatchdog?.cancel();
    CastSession.instance.removeListener(_onSessionChanged);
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
      // Âncora da troca de fonte: se a fonte cair e o
      // receptor zerar a posição, a troca continua daqui.
      // Progresso quem salva é a sessão registrada (vale com
      // a tela fechada e sabe de qual item é a posição).
      _lastKnownPositionMs = state.positionMs;
    }
    // Sessão que abriu depois do timeout (ou já existia):
    // cai nos controles em vez de ficar na lista.
    if (state.connected && _phase == _CastPhase.connecting) {
      setState(() => _phase = _CastPhase.controls);
      _stopPolling();
    }
    _watchCastHealth(state);
  }

  /// Saúde da fonte na TV depois que o load voltou "ok": o
  /// receiver pode recusar depois (onMediaError -> idle com
  /// erro) ou ficar carregando pra sempre. Os dois entram na
  /// mesma troca automática — recusa troca na hora, lentidão
  /// tenta a mesma fonte até a 3ª vez. Reabrir controle e
  /// item de fila que não é desta tela não mexem em fonte.
  void _watchCastHealth(CastPlaybackState state) {
    if (state.playerState == 'playing') {
      _handledAsyncErrorKey = null;
      _bufferingWatchdog?.cancel();
      _bufferingWatchdog = null;
      return;
    }
    final canRecover =
        state.connected &&
        _phase == _CastPhase.controls &&
        _source != null &&
        _sourcesForCurrentItem &&
        !widget.reopenExisting &&
        !_autoSwitching &&
        !_switchingSource;
    if (!canRecover) {
      if (state.playerState != 'buffering') {
        _bufferingWatchdog?.cancel();
        _bufferingWatchdog = null;
      }
      return;
    }
    if (state.playerState == 'buffering') {
      _bufferingWatchdog ??= Timer(const Duration(seconds: 30), () {
        _bufferingWatchdog = null;
        if (!mounted ||
            _state.playerState != 'buffering' ||
            !_state.connected) {
          return;
        }
        unawaited(_recoverFromCastFailure(timedOut: true));
      });
      return;
    }
    _bufferingWatchdog?.cancel();
    _bufferingWatchdog = null;
    final error = state.error?.trim() ?? '';
    if (state.playerState == 'idle' && error.isNotEmpty) {
      final key = '${_sourceKey(_source!)}|$error';
      if (_handledAsyncErrorKey == key) return;
      _handledAsyncErrorKey = key;
      unawaited(_recoverFromCastFailure(error: error));
    }
  }

  /// Recusa/lentidão que chegou pelo estado (load já tinha
  /// voltado ok): a primeira "tentativa" do laço é a falha
  /// que já aconteceu — formato troca sem repetir a fonte,
  /// timeout recarrega a mesma na posição conhecida.
  Future<void> _recoverFromCastFailure({
    String? error,
    bool timedOut = false,
  }) async {
    if (_autoSwitching || _source == null) return;
    final positionMs = _item.live
        ? 0
        : castSwitchPositionMs(
            receiverPositionMs: _state.positionMs,
            lastKnownPositionMs: _lastKnownPositionMs,
          );
    var first = true;
    final ok = await _attemptWithFallback(() async {
      if (first) {
        first = false;
        return (ok: false, timedOut: timedOut, error: error);
      }
      try {
        final loaded = await CastService.instance
            .loadSource(item: _item, positionMs: positionMs)
            .timeout(const Duration(seconds: 30));
        return (ok: loaded, timedOut: false, error: null);
      } on TimeoutException {
        return (ok: false, timedOut: true, error: null);
      }
    });
    if (!mounted) return;
    if (ok) {
      CastSession.instance.replaceCurrent(_item);
      if (_source != null) widget.onSourceChanged?.call(_source!);
      setState(() => _phase = _CastPhase.controls);
    }
  }

  String _sourceKey(StreamSource source) =>
      '${source.addonId}|${source.url}|${source.infoHash}';

  void _enqueueFallbacks(Iterable<StreamSource> sources) {
    final queued = _fallbackQueue.map(_sourceKey).toSet();
    for (final source in sources) {
      final key = _sourceKey(source);
      if (source.isP2p || (source.url ?? '').isEmpty) continue;
      if (_triedSourceKeys.contains(key) || queued.contains(key)) continue;
      if (_source != null && key == _sourceKey(_source!)) continue;
      _fallbackQueue.add(source);
      queued.add(key);
    }
  }

  /// Próxima fonte da hierarquia ainda não tentada; fila
  /// vazia busca uma vez pelo loader (escolha manual ou
  /// lista pronta curta). Null = acabou a hierarquia.
  Future<StreamSource?> _nextFallback() async {
    while (_fallbackQueue.isNotEmpty) {
      final next = _fallbackQueue.removeAt(0);
      if (!_triedSourceKeys.contains(_sourceKey(next))) return next;
    }
    final loader = widget.fallbackLoader;
    if (loader == null || _fallbackLoadTried) return null;
    _fallbackLoadTried = true;
    try {
      _enqueueFallbacks(await loader().timeout(const Duration(seconds: 30)));
    } catch (_) {
      return null;
    }
    if (!mounted) return null;
    while (_fallbackQueue.isNotEmpty) {
      final next = _fallbackQueue.removeAt(0);
      if (!_triedSourceKeys.contains(_sourceKey(next))) return next;
    }
    return null;
  }

  /// Adota [source] como atual (mesmo título/poster, posição
  /// é de quem carrega) e avisa honestamente a troca.
  void _adoptSource(StreamSource source, {String? notice}) {
    _source = source;
    _item = castItemForSource(
      source: source,
      title: _item.title,
      subtitle: _item.live
          ? '${source.addonName} · Ao vivo'
          : '${source.addonName} · ${source.quality.label}',
      posterUrl: _item.posterUrl,
      live: _item.live,
    );
    _warnings = castWarningsForSource(source);
    _sourcesForCurrentItem = true;
    _handledAsyncErrorKey = null;
    if (notice != null) _switchFailure = notice;
    if (mounted) setState(() {});
  }

  /// Laço da troca automática em volta de uma tentativa de
  /// carregar a fonte atual ([attempt] lê [_item] a cada
  /// chamada): formato/codec desce a hierarquia sem repetir,
  /// timeout/lentidão tenta a mesma até a 3ª vez, falha de
  /// sessão para na hora. Cada troca é avisada na tela.
  Future<bool> _attemptWithFallback(
    Future<({bool ok, bool timedOut, String? error})> Function() attempt,
  ) async {
    if (_autoSwitching) return false;
    _autoSwitching = true;
    var switched = false;
    try {
      var attemptCount = 0;
      while (true) {
        attemptCount++;
        if (_source != null) _triedSourceKeys.add(_sourceKey(_source!));
        final result = await attempt();
        if (!mounted) return result.ok;
        if (result.ok) {
          if (switched) {
            setState(
              () => _switchFailure =
                  '${_switchFailure ?? ''} A nova fonte entrou na TV.'.trim(),
            );
          }
          return true;
        }
        final error =
            result.error ??
            CastService.instance.lastConnectError ??
            _state.error;
        final kind = castFailureKind(error, timedOut: result.timedOut);
        final hasNext =
            _fallbackQueue.isNotEmpty ||
            (widget.fallbackLoader != null && !_fallbackLoadTried);
        final action = castFallbackAction(
          kind: kind,
          attempt: attemptCount,
          hasNext: hasNext,
        );
        if (action == CastFallbackAction.retrySame) {
          setState(
            () => _switchFailure =
                'A TV demorou pra responder nesta fonte — '
                'tentativa ${attemptCount + 1} de '
                '$castTimeoutMaxAttempts na mesma fonte…',
          );
          continue;
        }
        if (action == CastFallbackAction.giveUp) {
          if (kind != CastFailureKind.session &&
              (switched || attemptCount > 1)) {
            setState(
              () => _switchFailure =
                  'A TV recusou esta fonte e não há outra na '
                  'hierarquia pra tentar — toque em Fontes pra '
                  'escolher manualmente, sem desconectar.',
            );
          }
          return false;
        }
        final next = await _nextFallback();
        if (!mounted) return false;
        if (next == null) {
          setState(
            () => _switchFailure =
                'A TV recusou esta fonte e não há outra na '
                'hierarquia pra tentar — toque em Fontes pra '
                'escolher manualmente, sem desconectar.',
          );
          return false;
        }
        switched = true;
        _adoptSource(
          next,
          notice: castAutoSwitchNotice(
            kind: kind,
            nextLabel: '${next.addonName} · ${next.quality.label}',
          ),
        );
        attemptCount = 0;
      }
    } finally {
      _autoSwitching = false;
    }
  }

  /// Fila avançou (próximo episódio) ou entrou item manual:
  /// cabeçalho acompanha o item da sessão. A sessão notifica
  /// a cada segundo de posição também — aqui só reconstrói
  /// quando item/fila mudam de verdade.
  void _onSessionChanged() {
    if (!mounted) return;
    final session = CastSession.instance;
    final item = session.currentItem;
    final itemChanged =
        item != null &&
        !session.isStale &&
        _phase == _CastPhase.controls &&
        (item.title != _item.title || item.url != _item.url);
    final queueChanged = session.queue.length != _lastQueueLength;
    if (!itemChanged && !queueChanged) return;
    setState(() {
      _lastQueueLength = session.queue.length;
      if (itemChanged) {
        _item = item;
        _warnings = const [];
        _sourcesForCurrentItem = false;
        _lastKnownPositionMs = 0;
        // Reserva/loader eram do item anterior: fonte do
        // episódio errado nunca entra por troca automática.
        _fallbackQueue.clear();
        _fallbackLoadTried = true;
        _bufferingWatchdog?.cancel();
        _bufferingWatchdog = null;
      }
    });
  }

  /// Progresso da sessão: com callback por item, ele manda;
  /// sem, o onProgress desta tela só recebe o item dela
  /// (mesmo título — troca de fonte mantém o título, próximo
  /// episódio muda).
  void _sessionProgress(
    CastMediaItem item,
    Duration position,
    Duration duration,
  ) {
    final sessionProgress = widget.onSessionProgress;
    if (sessionProgress != null) {
      sessionProgress(item, position, duration);
    } else if (item.title == _item.title) {
      widget.onProgress?.call(position, duration);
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
    // Já conectado: a carga automática cuida da tela;
    // descoberta só se ela falhar.
    if (_alreadyConnected && _phase == _CastPhase.connecting) return;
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
    if (_item.url.isEmpty) {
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
    // Sem timeout, receptor desativado pendura a tela pra
    // sempre: 30 s por tentativa. Timeout/lentidão ganha 2ª
    // e 3ª tentativa na mesma fonte; recusa de formato/codec
    // troca na hora pra próxima da hierarquia, avisando —
    // nunca repete a recusada (Leandro, 01/01/2027). Fila =
    // atual + próximos já resolvidos, no receiver.
    final ok = await _attemptWithFallback(() async {
      try {
        final loaded = await CastSession.instance
            .connect(
              deviceId: device.id,
              item: _item,
              upcoming: widget.upcoming,
              positionMs: _initialPositionMs,
              resolveNext: widget.resolveNext,
              onAddManualMedia: widget.onAddManualMedia,
              onProgress: _sessionProgress,
              onItemChanged: widget.onItemChanged,
            )
            .timeout(const Duration(seconds: 30));
        return (ok: loaded, timedOut: false, error: null);
      } on TimeoutException {
        return (ok: _state.connected, timedOut: !_state.connected, error: null);
      }
    });
    if (!mounted) return;
    if (ok) {
      if (_source != null) widget.onSourceChanged?.call(_source!);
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

  /// Botão Fontes (igual ao do player: list_alt + Fontes):
  /// abre o mesmo SourcesPanel, com a fonte atual marcada.
  /// Escolher troca sem desconectar e sem pergunta — continua
  /// de onde a TV parou, mesmo se a fonte atual errou.
  Future<void> _openSources() async {
    final builder = widget.sourcesPanelBuilder;
    if (builder == null || _switchingSource) return;
    StreamSource? chosen;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (panelContext) => Scaffold(
          appBar: AppBar(title: const Text('Fontes')),
          body: builder(panelContext, _source, (source) {
            chosen = source;
            Navigator.of(panelContext).pop();
          }, () => Navigator.of(panelContext).pop()),
        ),
      ),
    );
    final source = chosen;
    if (source == null || !mounted) return;
    await _switchSource(source);
  }

  Future<void> _switchSource(StreamSource source) async {
    final same =
        _source != null &&
        source.addonId == _source!.addonId &&
        source.url == _source!.url &&
        source.infoHash == _source!.infoHash;
    if (same) return;
    if (source.isP2p || (source.url ?? '').isEmpty) {
      // P2P não transmite direto: avisa sem derrubar a
      // transmissão atual nem trocar a fonte por baixo.
      setState(
        () => _switchFailure =
            'Essa fonte é P2P/sem endereço HTTP — a TV não '
            'busca torrent sozinha. A transmissão atual '
            'continua; escolha uma fonte HTTP em Fontes.',
      );
      return;
    }
    // A fonte que a pessoa deixou pra trás não volta pela
    // troca automática; a escolhida sai da fila de reserva.
    if (_source != null) _triedSourceKeys.add(_sourceKey(_source!));
    _fallbackQueue.removeWhere((s) => _sourceKey(s) == _sourceKey(source));
    if (!_state.connected) {
      // Ainda escolhendo aparelho (ou conexão falhou): troca
      // a fonte pendente; conectar usa a nova, na posição da
      // primeira abertura já decidida, sem nova pergunta.
      _adoptSource(source);
      setState(() {
        _switchFailure = null;
        _failure = null;
      });
      widget.onSourceChanged?.call(source);
      return;
    }
    // Conectado: continuação pura — posição do receptor (ou
    // última conhecida se ele zerou no erro), sem pergunta
    // continuar/começar e sem encerrar a sessão. Se a TV
    // recusar a escolhida, desce a hierarquia avisando.
    final positionMs = _item.live
        ? 0
        : castSwitchPositionMs(
            receiverPositionMs: _state.positionMs,
            lastKnownPositionMs: _lastKnownPositionMs,
          );
    _adoptSource(source);
    setState(() {
      _switchingSource = true;
      _switchFailure = null;
    });
    final ok = await _attemptWithFallback(() async {
      try {
        final loaded = await CastService.instance
            .loadSource(item: _item, positionMs: positionMs)
            .timeout(const Duration(seconds: 30));
        return (ok: loaded, timedOut: false, error: null);
      } on TimeoutException {
        return (ok: false, timedOut: true, error: null);
      }
    });
    if (!mounted) return;
    setState(() {
      _switchingSource = false;
      _lastKnownPositionMs = positionMs;
      _phase = _CastPhase.controls;
      if (!ok && _switchFailure == null) {
        _switchFailure =
            CastService.instance.lastConnectError ??
            'A TV recusou esta fonte também. Toque em Fontes '
                'pra pular pra outra — continua de '
                '${castClockLabel(positionMs)}, sem desconectar.';
      }
    });
    // Sessão acompanha a troca sem perder a fila: próximos
    // continuam enfileirados localmente.
    CastSession.instance.replaceCurrent(_item);
    if (_source != null) widget.onSourceChanged?.call(_source!);
  }

  /// Volta a procurar sem apagar o erro que a pessoa precisa
  /// ler (o _startDiscovery limpa a falha).
  void _startDiscoveryKeepingFailure() {
    final failure = _failure;
    _startDiscovery();
    setState(() => _failure = failure);
  }

  Future<void> _disconnectAndLeave() async {
    if (CastSession.instance.currentItem != null) {
      // Sessão registrada: progresso final pelo callback dela
      // e fila/barra limpas junto com o encerramento.
      await CastSession.instance.disconnect();
    } else {
      // Transmissão aberta por fora, sem registro: última
      // posição antes de encerrar, como antes.
      if (_state.positionMs > 0) {
        widget.onProgress?.call(
          Duration(milliseconds: _state.positionMs),
          Duration(milliseconds: _state.durationMs),
        );
      }
      await CastService.instance.disconnect();
    }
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
    final posterUrl = _item.posterUrl;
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
                  _item.title,
                  style: theme.textTheme.titleLarge,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if (_item.subtitle != null &&
                    _item.subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: PoteSpace.xxs),
                  Text(
                    _item.subtitle!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (_initialPositionMs >= 30000 &&
                    _phase != _CastPhase.controls) ...[
                  const SizedBox(height: PoteSpace.xs),
                  Text(
                    'Continua de ${castClockLabel(_initialPositionMs)}',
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

  /// Mesmo botão do player interno (list_alt + Fontes).
  Widget? _sourcesButton() {
    if (widget.sourcesPanelBuilder == null || !_sourcesForCurrentItem) {
      return null;
    }
    return FilledButton.tonalIcon(
      key: const ValueKey('cast-sources'),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      onPressed: _switchingSource ? null : () => unawaited(_openSources()),
      icon: const Icon(Icons.list_alt, size: 18),
      label: Text(_switchingSource ? 'Trocando de fonte…' : 'Fontes'),
    );
  }

  Widget _discovering(BuildContext context) {
    final searchingFor = DateTime.now().difference(_searchingSince);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final warning in _warnings) ...[
          _CastNotice(icon: Icons.info_outline, text: warning),
          const SizedBox(height: PoteSpace.xs),
        ],
        if (_failure != null) ...[
          _CastNotice(icon: Icons.error_outline, text: _failure!),
          const SizedBox(height: PoteSpace.xs),
        ],
        if (_switchFailure != null) ...[
          _CastNotice(icon: Icons.error_outline, text: _switchFailure!),
          const SizedBox(height: PoteSpace.xs),
        ],
        // Fonte ruim antes de conectar também se troca aqui,
        // sem sair da tela de transmitir.
        if (_sourcesButton() != null) ...[
          _sourcesButton()!,
          const SizedBox(height: PoteSpace.sm),
        ],
        if (_state.connected) ...[
          _CastNotice(
            icon: Icons.cast_connected,
            text: CastSession.instance.currentItem == null
                ? 'Conectado em ${_state.deviceName ?? 'TV'}, '
                      'sem mídia ainda. Tocar num aparelho abaixo '
                      'manda este título pra ele.'
                : 'Já transmitindo pra '
                      '${_state.deviceName ?? 'TV'}. Tocar num '
                      'aparelho abaixo troca o vídeo pra este '
                      'título; ou só abra os controles do que já '
                      'está tocando.',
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
        if (_switchFailure != null) ...[
          const SizedBox(height: PoteSpace.xs),
          _CastNotice(icon: Icons.error_outline, text: _switchFailure!),
        ] else if (state.error != null && state.error!.trim().isNotEmpty) ...[
          const SizedBox(height: PoteSpace.xs),
          _CastNotice(icon: Icons.error_outline, text: state.error!.trim()),
        ],
        if (_switchingSource) ...[
          const SizedBox(height: PoteSpace.xs),
          const _CastBusy(
            'Trocando de fonte na TV… continua de onde parou, '
            'sem desconectar.',
          ),
        ],
        const SizedBox(height: PoteSpace.md),
        CastRemoteControls(
          state: state,
          onSources:
              widget.sourcesPanelBuilder == null ||
                  _switchingSource ||
                  !_sourcesForCurrentItem
              ? null
              : () => unawaited(_openSources()),
          // Anterior/próximo da fila da sessão (nativo quando
          // o item já está no receiver, local/resolvido quando
          // não está). Sem fila, os botões nem aparecem.
          onQueuePrevious: CastSession.instance.canPlayPrevious
              ? () => unawaited(CastSession.instance.playPrevious())
              : null,
          onQueueNext: CastSession.instance.canPlayNext
              ? () => unawaited(CastSession.instance.playNext())
              : null,
        ),
        if (state.connected &&
            (widget.onAddManualMedia != null ||
                CastSession.instance.upcoming.isNotEmpty)) ...[
          const SizedBox(height: PoteSpace.sm),
          if (CastSession.instance.upcoming.isNotEmpty)
            Text(
              CastSession.instance.upcoming.length == 1
                  ? '1 na fila depois deste: '
                        '${CastSession.instance.upcoming.first.title}'
                  : '${CastSession.instance.upcoming.length} na fila '
                        'depois deste',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          if (widget.onAddManualMedia != null) ...[
            const SizedBox(height: PoteSpace.xs),
            FilledButton.tonalIcon(
              key: const ValueKey('cast-add-to-queue'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () => unawaited(CastSession.instance.addManualMedia()),
              icon: const Icon(Icons.playlist_add, size: 18),
              label: const Text('Adicionar à fila'),
            ),
          ],
        ],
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
/// alinhado pelo centro, volume, Fontes (igual ao player) e
/// áudio/legenda SÓ quando o receptor declarou suporte
/// (capacidades no estado — sem declaração, sem controle).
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
    this.onSeek,
    this.onPlayPause,
    this.onVolume,
    this.onMuteToggle,
    this.onSubtitle,
    this.onAudioTrack,
    this.onSources,
    this.onQueuePrevious,
    this.onQueueNext,
  });

  final CastPlaybackState state;

  /// Sem callback, fala com o sender nativo. Os callbacks
  /// existem pra teste e pra quem já tem o serviço na mão.
  /// Faixas vão pelo ID que o receptor declarou (-1 = sem
  /// legenda). [onSources] abre o painel de Fontes de quem
  /// chama; sem ele, o botão não aparece.
  final ValueChanged<int>? onSeek;
  final VoidCallback? onPlayPause;
  final ValueChanged<double>? onVolume;
  final VoidCallback? onMuteToggle;
  final ValueChanged<int>? onSubtitle;
  final ValueChanged<int>? onAudioTrack;
  final VoidCallback? onSources;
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

  void _subtitle(int trackId) {
    if (widget.onSubtitle != null) {
      widget.onSubtitle!(trackId);
    } else {
      unawaited(CastService.instance.setSubtitle(trackId));
    }
  }

  void _audioTrack(int trackId) {
    if (widget.onAudioTrack != null) {
      widget.onAudioTrack!(trackId);
    } else {
      unawaited(CastService.instance.setAudioTrack(trackId));
    }
  }

  /// Fileira de faixas declaradas (áudio ou legenda), no
  /// mesmo molde de chips que a legenda já tinha.
  Widget _trackRow(
    BuildContext context, {
    required String title,
    required List<CastTrack> tracks,
    required int? activeTrackId,
    required ValueChanged<int> onPick,
    bool allowOff = false,
  }) {
    final theme = Theme.of(context);
    final connected = widget.state.connected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: PoteSpace.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(title, style: theme.textTheme.titleSmall),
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
                if (allowOff)
                  PoteChoiceChip(
                    label: 'Sem legenda',
                    selected: activeTrackId == null,
                    onSelected: (_) => onPick(-1),
                  ),
                for (final track in tracks)
                  PoteChoiceChip(
                    label: track.displayLabel,
                    selected: activeTrackId == track.id,
                    onSelected: (_) => onPick(track.id),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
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
          // Fontes igual ao player interno: pular de fonte
          // sem desconectar, quando ela erra ou por escolha.
          if (widget.onSources != null) ...[
            const SizedBox(height: PoteSpace.sm),
            FilledButton.tonalIcon(
              key: const ValueKey('cast-sources'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: widget.onSources,
              icon: const Icon(Icons.list_alt, size: 18),
              label: const Text('Fontes'),
            ),
          ],
          // Áudio/legenda só com suporte DECLARADO pelo
          // receptor (EDIT_TRACKS + faixa reportada). Sem
          // declaração, nenhum dos dois aparece — a fonte
          // ter legenda externa não promete que a TV aceita
          // trocar.
          if (state.capabilities.canControlAudio)
            _trackRow(
              context,
              title: 'Áudio',
              tracks: state.capabilities.audioTracks,
              activeTrackId: state.capabilities.activeAudioTrackId,
              onPick: _audioTrack,
            ),
          if (state.capabilities.canControlSubtitles)
            _trackRow(
              context,
              title: 'Legenda',
              tracks: state.capabilities.subtitleTracks,
              activeTrackId: state.capabilities.activeSubtitleTrackId,
              onPick: _subtitle,
              allowOff: true,
            ),
        ],
      ),
    );
  }
}

/// Abre a tela de conectar na TV SEM mídia (Leandro,
/// 31/12/2026): pareia primeiro; depois, reproduzir filme,
/// episódio ou canal já joga pra TV porque a sessão está
/// aberta. É o toque no botão da dock/topo quando não há
/// mídia transmitindo — nunca um aviso mandando abrir mídia
/// antes (era o desenho invertido).
Future<void> showCastConnectFlow(BuildContext context) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const CastConnectPage()),
  );
}

/// Escolher aparelho e conectar vazio; conectado, mostra o
/// destino e deixa fechar (continua conectado), trocar de
/// aparelho ou desconectar.
class CastConnectPage extends StatefulWidget {
  const CastConnectPage({super.key});

  @override
  State<CastConnectPage> createState() => _CastConnectPageState();
}

class _CastConnectPageState extends State<CastConnectPage> {
  List<CastDevice> _devices = const [];
  bool _checking = true;
  bool _available = true;
  bool _connecting = false;
  String? _connectingName;
  String? _failure;
  DateTime _searchingSince = DateTime.now();
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    CastSession.instance.ensureListening();
    CastSession.instance.addListener(_onSessionChanged);
    unawaited(_checkAvailable());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    CastSession.instance.removeListener(_onSessionChanged);
    unawaited(CastService.instance.stopDiscovery());
    super.dispose();
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _checkAvailable() async {
    final ok = await CastService.instance.available();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _available = ok;
    });
    if (ok) _startDiscovery();
  }

  void _startDiscovery() {
    _searchingSince = DateTime.now();
    unawaited(_refreshDevices());
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_refreshDevices()),
    );
  }

  Future<void> _refreshDevices() async {
    final found = await CastService.instance.startDiscovery();
    if (!mounted) return;
    setState(() => _devices = found);
  }

  Future<void> _connect(CastDevice device) async {
    setState(() {
      _connecting = true;
      _connectingName = device.name;
      _failure = null;
    });
    var ok = false;
    try {
      ok = await CastSession.instance
          .connectToDevice(deviceId: device.id)
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      ok = CastSession.instance.connected;
    }
    if (!mounted) return;
    setState(() {
      _connecting = false;
      if (!ok) {
        _failure = castConnectFailureMessage(
          nativeError: CastService.instance.lastConnectError,
          deviceName: device.name,
        );
      }
    });
  }

  Future<void> _disconnect() async {
    await CastSession.instance.disconnect();
    if (mounted) setState(() => _failure = null);
  }

  @override
  Widget build(BuildContext context) {
    final margin = PoteSpace.pageMargin(
      width: MediaQuery.sizeOf(context).width,
      tv: false,
    );
    final session = CastSession.instance;
    final connected = session.connected;
    return Scaffold(
      appBar: AppBar(title: const Text('Conectar na TV')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            margin,
            PoteSpace.md,
            margin,
            PoteSpace.lg,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: PoteSpace.dialogMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CastNotice(
                    icon: connected
                        ? Icons.cast_connected
                        : Icons.cast_outlined,
                    text: connected
                        ? 'Conectado em ${session.deviceName ?? 'TV'}. '
                              'Agora é só reproduzir um filme, episódio '
                              'ou canal: vai direto pra TV, sem abrir o '
                              'player do celular.'
                        : 'Conecte na TV primeiro, sem mídia. Depois, '
                              'reproduzir um filme, episódio ou canal já '
                              'joga direto pra ela.',
                  ),
                  const SizedBox(height: PoteSpace.md),
                  if (_checking)
                    const _CastBusy('Conferindo o Chromecast neste aparelho…')
                  else if (!_available) ...[
                    const _CastNotice(
                      icon: Icons.cast_outlined,
                      text:
                          'O Google Cast não está disponível neste '
                          'aparelho. Transmitir precisa do Google Play '
                          'Services ativo no celular — sem ele, não há '
                          'como procurar a TV. Assistir aqui no '
                          'aparelho continua normal.',
                    ),
                    const SizedBox(height: PoteSpace.sm),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        setState(() => _checking = true);
                        unawaited(_checkAvailable());
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Tentar de novo'),
                    ),
                  ] else ...[
                    if (_failure != null) ...[
                      _CastNotice(icon: Icons.error_outline, text: _failure!),
                      const SizedBox(height: PoteSpace.sm),
                    ],
                    if (_connecting)
                      _CastBusy(
                        'Conectando em ${_connectingName ?? 'aparelho'}…',
                      )
                    else ...[
                      Text(
                        connected ? 'Trocar de aparelho' : 'Escolha o aparelho',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: PoteSpace.xs),
                      if (_devices.isEmpty) ...[
                        const _CastBusy(
                          'Procurando aparelhos na rede… Chromecast ou '
                          'TV com Cast, no mesmo Wi-Fi do celular.',
                        ),
                        if (castShowDiscoveryChecklist(
                          deviceCount: _devices.length,
                          searchingFor: DateTime.now().difference(
                            _searchingSince,
                          ),
                        )) ...[
                          const SizedBox(height: PoteSpace.sm),
                          const _CastNotice(
                            icon: Icons.checklist_outlined,
                            text:
                                'Nada apareceu ainda. Confira na TV: ela '
                                'está ligada e no mesmo Wi-Fi; o '
                                'Chromecast built-in/Google Cast está '
                                'ativado; e o Google Play Services da TV '
                                'está ativo (se o debloat desativou algum '
                                'dos dois, o Cast não aparece nem '
                                'responde). A procura continua enquanto '
                                'esta tela estiver aberta.',
                          ),
                        ],
                      ] else
                        for (final device in _devices)
                          Card(
                            child: ListTile(
                              selected: device.selected,
                              selectedTileColor: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: PoteAlpha.selected),
                              leading: Icon(
                                device.selected
                                    ? Icons.cast_connected
                                    : Icons.cast,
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
                    if (connected) ...[
                      const SizedBox(height: PoteSpace.lg),
                      FilledButton.tonalIcon(
                        key: const ValueKey('cast-connect-close'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Fechar (continua conectado)'),
                      ),
                      const SizedBox(height: PoteSpace.xs),
                      OutlinedButton.icon(
                        key: const ValueKey('cast-connect-disconnect'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: () => unawaited(_disconnect()),
                        icon: const Icon(Icons.cast_outlined, size: 18),
                        label: const Text('Desconectar'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão redondo da transmissão ao lado da dock do celular
/// (Leandro, 31/12/2026): separado da dock, depois de
/// Configurações — sem mídia é só o ícone de transmitir;
/// com mídia na TV (tocando ou pausada) vira a capa dela,
/// com anel de progresso. Toque abre a tela de controle.
/// Substitui a barra minimizada: uma barra só na tela.
class CastDockButton extends StatelessWidget {
  const CastDockButton({
    super.key,
    required this.onTap,
    this.size = 60,
    this.session,
  });

  final VoidCallback onTap;

  /// Diâmetro: quem monta passa a altura da dock (ilha =
  /// botão + padding), pra alinhar na mesma linha.
  final double size;

  /// Sessão a refletir; sem passar, a global (teste).
  final CastSession? session;

  @override
  Widget build(BuildContext context) {
    final session = this.session ?? CastSession.instance;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final theme = Theme.of(context);
        final item = session.visible ? session.currentItem : null;
        final posterUrl = item?.posterUrl;
        final hasPoster = posterUrl != null && posterUrl.isNotEmpty;
        final progress = session.durationMs > 0
            ? (session.positionMs / session.durationMs).clamp(0.0, 1.0)
            : null;
        final tooltip = item == null
            ? session.connectedWithoutMedia
                  ? 'Conectado em ${session.deviceName ?? 'TV'} — '
                        'reproduzir algo vai pra TV; toque pra '
                        'desconectar ou trocar de aparelho'
                  : session.connecting
                  ? 'Conectando à TV…'
                  : 'Transmitir pra TV — conectar sem mídia e '
                        'reproduzir depois já vai pra TV'
            : session.buffering
            ? '${item.title} — carregando na TV, abrir controles'
            : session.playing
            ? '${item.title} — tocando na TV, abrir controles'
            : '${item.title} — pausado na TV, abrir controles';
        return Tooltip(
          message: tooltip,
          child: Semantics(
            button: true,
            label: tooltip,
            child: Material(
              key: const ValueKey('cast-dock-button'),
              color: theme.colorScheme.surfaceContainer,
              shape: CircleBorder(
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              elevation: 6,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: SizedBox.square(
                  dimension: size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hasPoster)
                        Image.network(
                          posterUrl,
                          fit: BoxFit.cover,
                          cacheWidth: 144,
                          errorBuilder: (_, _, _) =>
                              _dockFallback(context, item != null),
                        )
                      else
                        _dockFallback(
                          context,
                          item != null,
                          connected: session.connectedWithoutMedia,
                        ),
                      if (item != null && progress != null)
                        CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 3,
                          color: theme.colorScheme.primary,
                          backgroundColor: Colors.transparent,
                        ),
                      if (item != null)
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Container(
                            margin: const EdgeInsets.all(3),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface.withValues(
                                alpha: 0.85,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: session.buffering
                                ? const SizedBox.square(
                                    dimension: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    session.playing
                                        ? Icons.pause
                                        : Icons.play_arrow,
                                    size: 12,
                                    color: theme.colorScheme.primary,
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _dockFallback(
    BuildContext context,
    bool hasItem, {
    bool connected = false,
  }) {
    final theme = Theme.of(context);
    return Container(
      color: connected
          ? theme.colorScheme.primaryContainer
          : theme.colorScheme.surfaceContainer,
      alignment: Alignment.center,
      child: Icon(
        hasItem
            ? Icons.movie_outlined
            : connected
            ? Icons.cast_connected
            : Icons.cast,
        size: size * 0.38,
        color: hasItem || connected ? theme.colorScheme.primary : null,
      ),
    );
  }
}

/// Botão de conectar na TV (ícone Cast) pra barra do app:
/// desconectado é ícone comum; conectado/conectando ganha
/// fundo tonal, ícone cast_connected em destaque e ponto
/// indicador. Toque chama [onTap] — quem monta decide: sem
/// transmissão abre o seletor de aparelho/fluxo de
/// transmitir, com transmissão abre os controles. Quem monta
/// também esconde fora do Android/na TV (castDirectPlatform),
/// igual ao botão do player.
class CastConnectButton extends StatelessWidget {
  const CastConnectButton({super.key, required this.onTap, this.session});

  final VoidCallback onTap;

  /// Sessão a refletir; sem passar, a global.
  final CastSession? session;

  @override
  Widget build(BuildContext context) {
    final session = this.session ?? CastSession.instance;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final theme = Theme.of(context);
        final active = session.connected || session.connecting;
        final icon = Icon(
          active ? Icons.cast_connected : Icons.cast,
          size: 22,
          color: active ? theme.colorScheme.primary : null,
        );
        final tooltip = session.connectedWithoutMedia
            ? 'Conectado em ${session.deviceName ?? 'TV'} — '
                  'reproduzir algo vai pra TV'
            : session.connected
            ? 'Transmitindo pra ${session.deviceName ?? 'TV'} — '
                  'abrir controles'
            : session.connecting
            ? 'Conectando à TV…'
            : 'Transmitir pra TV';
        final button = active
            ? IconButton.filledTonal(
                key: const ValueKey('cast-connect-button'),
                icon: icon,
                tooltip: tooltip,
                onPressed: onTap,
              )
            : IconButton(
                key: const ValueKey('cast-connect-button'),
                icon: icon,
                tooltip: tooltip,
                onPressed: onTap,
              );
        if (!active) return button;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            button,
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ],
        );
      },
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
