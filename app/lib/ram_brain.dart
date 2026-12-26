import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'device.dart';
import 'memory_house.dart';

/// Cérebro central de RAM (Leandro, 23/12/2026): "o que
/// falta para dar o melhor suporte ao player pode por, e
/// ponha alguma coisa nem que seja um cérebro para
/// administrar essa RAM de forma correta".
///
/// Uma decisão só, num lugar só: buffer, qualidade, cache,
/// imagens, animações, pré-carga e extensões leem o plano
/// daqui em vez de cada um inventar seu teto (tetos
/// empilhados que não conversam foi o erro das levas
/// anteriores). Gerenciar/redirecionar conforme a RAM real,
/// sem capar função: apertou, degrada suave; folgou,
/// recupera sozinho. Matar tudo gera travamento e
/// carregamento a todo instante — então piorar é imediato,
/// melhorar exige folga com margem (histerese), pra não
/// oscilar ligando/desligando a cada leitura.
enum RamPressure {
  /// Folga de verdade: nada é cortado.
  folga,

  /// Normal: padrão do aparelho.
  normal,

  /// Livre apertado: preferir leve, liberar cache.
  apertado,

  /// Livre no osso ou lowMemory: degradar suave já.
  critico,
}

extension RamPressureX on RamPressure {
  String get label => switch (this) {
    RamPressure.folga => 'folga',
    RamPressure.normal => 'normal',
    RamPressure.apertado => 'apertado',
    RamPressure.critico => 'crítico',
  };
}

/// Pressão crua de uma leitura, sem histerese. Limiares em
/// MB livres absolutos (o que importa pro player nascer) —
/// TCL: 98 MB livres ao abrir vídeo = crítico.
RamPressure rawRamPressure(DeviceMemory m) {
  if (m.availableMb <= 0) {
    return m.lowMemory ? RamPressure.apertado : RamPressure.normal;
  }
  if (m.availableMb < 120 || (m.lowMemory && m.availableMb < 180)) {
    return RamPressure.critico;
  }
  if (m.availableMb < 180 || m.lowMemory) return RamPressure.apertado;
  if (m.availableMb >= 320) return RamPressure.folga;
  return RamPressure.normal;
}

/// Plano completo que o app inteiro lê. Cada campo é uma
/// decisão já tomada pelo cérebro; quem consome só aplica.
class RamPlan {
  const RamPlan({
    required this.pressure,
    required this.houseLevel,
    required this.bufferMinMs,
    required this.bufferMaxMs,
    required this.bufferTargetBytes,
    required this.preferredMaxHeight,
    required this.imageCacheCount,
    required this.imageCacheBytes,
    required this.posterDecodeWidth,
    required this.animations,
    required this.blur,
    required this.prefetch,
    required this.extensionConcurrency,
    required this.reason,
  });

  final RamPressure pressure;
  final PlayerHouseLevel houseLevel;

  /// Janela de buffer Media3 (arranque/retomada ficam nos
  /// valores medidos SmartTube 2,5 s/5 s, fora do plano).
  final int bufferMinMs;
  final int bufferMaxMs;

  /// Teto em bytes: pelo livre real quando apertado (nada
  /// de 51 MiB disputando com 98 MB livres), pelo total
  /// quando há folga.
  final int bufferTargetBytes;

  /// Altura preferida da fonte automática: 720 apertado,
  /// 1080 com folga (TV). Manual continua mostrando tudo.
  final int preferredMaxHeight;

  final int imageCacheCount;
  final int imageCacheBytes;

  /// Largura de decodificação do pôster exibido.
  final int posterDecodeWidth;

  final bool animations;

  /// Blur real (vidro fosco) cabe agora? Pressão crítica ou
  /// desempenho desligam o shader; o desenho cai pro fallback.
  final bool blur;
  final bool prefetch;

  /// Extensões consultadas ao mesmo tempo (1 = uma por vez).
  final int extensionConcurrency;

  /// Por que este plano, em português, pro diagnóstico.
  final String reason;

  String get line =>
      'pressão ${pressure.label} · buffer '
      '${bufferMinMs ~/ 1000}–${bufferMaxMs ~/ 1000}s/'
      '${bufferTargetBytes >> 20}MiB · fonte até '
      '${preferredMaxHeight}p · imagens $imageCacheCount/'
      '${imageCacheBytes >> 20}MiB · animações '
      '${animations ? 'ligadas' : 'desligadas'} · blur '
      '${blur ? 'ligado' : 'desligado'} · pré-carga '
      '${prefetch ? 'ligada' : 'pausada'} · extensões '
      '$extensionConcurrency por vez ($reason)';
}

/// Decide o plano de uma leitura. [weakTv] e
/// [performanceMode] são capacidade/escolha; a pressão é o
/// momento. TV fraca nunca ganha plano de aparelho forte,
/// mas com folga ela também não perde o que cabe.
RamPlan decideRamPlan({
  required DeviceMemory memory,
  required bool weakTv,
  required bool performanceMode,
  RamPressure? pressureOverride,
}) {
  final pressure = pressureOverride ?? rawRamPressure(memory);
  final tight =
      pressure == RamPressure.apertado || pressure == RamPressure.critico;
  final house = weakTv
      ? PlayerHouseLevel.full
      : (tight || performanceMode)
      ? PlayerHouseLevel.light
      : PlayerHouseLevel.none;

  // Buffer: janela folgada SmartTube quando cabe; apertado
  // encurta a janela e o teto segue o livre real (livre/4,
  // preso 8–24 MiB na TV fraca).
  final int bufferTarget;
  if (memory.availableMb > 0 && (weakTv || tight)) {
    // Fórmula da 0.2.0, a que tocava 1080p liso na TCL:
    // livre/4 preso entre 8 e 24 MiB. Os cortes seguintes
    // (16, depois 6–10 MiB) estrangulavam a fonte 1080p:
    // com prioritizeTimeOverSize=false o teto em bytes para
    // a carga antes da janela de 15 s — a 8 Mbps, 6–10 MiB
    // são 6–10 s, ciclo de rebuffer/decoder faminto que os
    // outros apps (e a 0.2.0) não têm. Buffer folgado é o
    // modelo SmartTube; contenção mora na casa limpa e na
    // fila de fontes, não em matar o buffer.
    bufferTarget = ((memory.availableMb << 20) ~/ 4).clamp(8 << 20, 24 << 20);
  } else if (memory.totalMb > 0) {
    bufferTarget = ((memory.totalMb << 20) ~/ 18).clamp(24 << 20, 64 << 20);
  } else {
    bufferTarget = 32 << 20;
  }

  return RamPlan(
    pressure: pressure,
    houseLevel: house,
    bufferMinMs: pressure == RamPressure.critico ? 10000 : 15000,
    bufferMaxMs: switch (pressure) {
      RamPressure.critico => 20000,
      RamPressure.apertado => 25000,
      _ => 30000,
    },
    bufferTargetBytes: bufferTarget,
    // Como na 0.2.0: apertado/crítico segura 720p; com
    // folga, 1080p também na TV fraca — a TCL decodifica
    // 1080p (SmartTube/Stremio e a própria 0.2.0 provaram);
    // o teto permanente de 720p escondia a regressão em vez
    // de corrigi-la. Fonte pesada (HEVC/10-bit/HDR/bitrate
    // alto) continua barrada/fim de fila na avaliação.
    preferredMaxHeight: tight ? 720 : 1080,
    imageCacheCount: switch (pressure) {
      RamPressure.critico => 8,
      RamPressure.apertado => 16,
      RamPressure.normal => weakTv || performanceMode ? 24 : 40,
      RamPressure.folga => weakTv ? 24 : 40,
    },
    imageCacheBytes: switch (pressure) {
      RamPressure.critico => 2 << 20,
      RamPressure.apertado => 3 << 20,
      RamPressure.normal => (weakTv || performanceMode ? 4 : 8) << 20,
      RamPressure.folga => (weakTv ? 4 : 8) << 20,
    },
    posterDecodeWidth: tight || performanceMode ? 185 : 342,
    animations: !performanceMode && pressure != RamPressure.critico,
    blur: !performanceMode && !tight,
    prefetch: !performanceMode && !tight,
    // Busca de fontes simultânea com teto: RAM apertada uma
    // por vez; TV fraca/desempenho em lote pequeno (2);
    // aparelho forte com folga até 8 (a escolha da pessoa,
    // padrão 4, fica abaixo disso nas configurações).
    extensionConcurrency: tight ? 1 : (weakTv || performanceMode ? 2 : 8),
    reason:
        '${memory.availableMb}/${memory.totalMb}MB livres'
        '${memory.lowMemory ? ', lowMemory' : ''}'
        '${weakTv ? ', TV fraca' : ''}'
        '${performanceMode ? ', desempenho' : ''}',
  );
}

/// Ação suave durante o vídeo: nunca matar player/catálogo.
/// Degrada em degraus e recupera com folga.
enum RamAction {
  none,

  /// Soltar caches leves de sessão (imagens decodificadas).
  releaseLightCaches,

  /// Pausar pré-carga/extensões em segundo plano.
  pauseBackground,

  /// Pressão crítica sustentada: sugerir fonte mais leve
  /// na próxima troca (não troca no meio sem a pessoa).
  suggestLighterSource,

  /// Folga voltou: restaurar tetos/pausas.
  recover,
}

/// Cérebro com memória: histerese (melhorar exige margem),
/// degrau de degradação durante o vídeo e registro das
/// decisões pro diagnóstico provar com número.
class RamBrain {
  RamPressure _pressure = RamPressure.normal;
  int _criticalStreak = 0;
  bool _degraded = false;
  final List<String> _decisions = [];

  RamPressure get pressure => _pressure;
  List<String> get decisions => List.unmodifiable(_decisions);

  /// Último plano decidido (quem consome lê daqui).
  RamPlan? plan;

  void _log(String decision) {
    _decisions.add(decision);
    if (_decisions.length > 12) _decisions.removeAt(0);
    lastRamBrainReport = report;
  }

  String get report {
    final p = plan;
    if (p == null) return 'cérebro RAM: sem leitura ainda';
    final tail = _decisions.isEmpty
        ? ''
        : ' · decisões: ${_decisions.join(' | ')}';
    return 'cérebro RAM: ${p.line}$tail';
  }

  /// Observa uma leitura e devolve o plano vigente.
  /// Piorar aplica na hora; melhorar só com margem de
  /// 60 MB acima do limiar, pra não oscilar.
  RamPlan observe(
    DeviceMemory memory, {
    required bool weakTv,
    required bool performanceMode,
  }) {
    final raw = rawRamPressure(memory);
    if (raw.index > _pressure.index) {
      _pressure = raw;
      _log('piorou pra ${raw.label} (${memory.availableMb}MB livres)');
    } else if (raw.index < _pressure.index) {
      // Margem de recuperação: crítico→apertado exige 180+,
      // apertado→normal 240+, normal→folga 380+.
      final needed = switch (_pressure) {
        RamPressure.critico => 180,
        RamPressure.apertado => 240,
        RamPressure.normal => 380,
        RamPressure.folga => 0,
      };
      if (memory.availableMb >= needed && !memory.lowMemory) {
        _pressure = raw;
        _log('recuperou pra ${raw.label} (${memory.availableMb}MB livres)');
      }
    }
    plan = decideRamPlan(
      memory: memory,
      weakTv: weakTv,
      performanceMode: performanceMode,
      pressureOverride: _pressure,
    );
    return plan!;
  }

  /// Durante o vídeo: observa e devolve a ação suave.
  /// Crítico sustentado (2 leituras) sugere fonte leve;
  /// nunca mata nada. Folga depois de degradar recupera.
  RamAction observeDuringPlayback(
    DeviceMemory memory, {
    required bool weakTv,
    required bool performanceMode,
  }) {
    final before = _pressure;
    observe(memory, weakTv: weakTv, performanceMode: performanceMode);
    if (_pressure == RamPressure.critico) {
      _criticalStreak++;
      if (!_degraded) {
        _degraded = true;
        _log('durante o vídeo: soltar caches leves e pausar fundo');
        return RamAction.releaseLightCaches;
      }
      if (_criticalStreak >= 2) {
        if (_criticalStreak == 2) {
          _log('crítico sustentado: sugerir fonte mais leve');
        }
        return RamAction.suggestLighterSource;
      }
      return RamAction.pauseBackground;
    }
    _criticalStreak = 0;
    if (_degraded &&
        (_pressure == RamPressure.folga || _pressure == RamPressure.normal)) {
      _degraded = false;
      _log('folga durante o vídeo: restaurar');
      return RamAction.recover;
    }
    if (before != _pressure && _pressure == RamPressure.apertado) {
      _log('apertou durante o vídeo: pausar fundo');
      return RamAction.pauseBackground;
    }
    return RamAction.none;
  }
}

/// Cérebro único do app e último relatório (sessão só, sem
/// dado pessoal), lido pelo diagnóstico copiável.
final ramBrain = RamBrain();
String? lastRamBrainReport;

/// Sugestão de fonte mais leve durante o vídeo (pressão
/// crítica sustentada). O player escuta e mostra o aviso;
/// nunca troca a fonte sozinho no meio sem a pessoa.
final ramLighterSourceSuggestion = ValueNotifier<bool>(false);

/// Coordenador único da casa de 1 GB: TODOS os caminhos de
/// player passam por aqui (filme/série, trailer, canal ao
/// vivo cheio e embutido). Antes só o openPlayer arrumava a
/// casa; live/trailer furavam sem monitor nem foto de RAM.
/// Contagem de profundidade: player dentro de player (troca
/// de canal embutido) não rearruma nem restaura no meio.
class PlayerHouseCoordinator {
  PlayerHouseCoordinator(this.housekeeper);

  final PlayerHousekeeper housekeeper;

  /// Efeitos reais injetados pelo main (cache, catálogo,
  /// base local, EPG). Sem main (teste), tudo é no-op.
  void Function() releaseLightCaches = () {};
  Future<void> Function() releaseHeavyCaches = () async {};
  void Function() suspendCatalog = () {};
  void Function() restoreCatalog = () {};

  /// Recuperação durante o vídeo (nível leve): só dessuspende
  /// o catálogo. Não marca playback como encerrado, não
  /// recarrega base nem levanta teto de imagem no meio do
  /// filme — isso só na saída.
  void Function() recoverDuringPlayback = () {};
  Future<void> Function() refreshMemory = () async {};

  int _depth = 0;
  Timer? _duringTimer;
  Timer? _monitorTimer;
  bool _suspendedByMonitor = false;
  int _session = 0;

  bool get active => _depth > 0;

  Future<T> run<T>(
    Future<T> Function() body, {
    required bool weakTv,
    required bool performanceMode,
    bool embedded = false,
  }) async {
    final outermost = _depth == 0;
    _depth++;
    final session = outermost ? ++_session : _session;
    try {
      if (outermost) {
        await refreshMemory();
        final before = await DeviceBridge.memoryInfo();
        final plan = ramBrain.observe(
          before,
          weakTv: weakTv,
          performanceMode: performanceMode,
        );
        // Embutido (celular, lista visível embaixo): monitora e
        // registra, mas não solta o catálogo que a pessoa está
        // vendo; pressão crítica ainda solta cache leve.
        housekeeper.enter(
          level: embedded ? PlayerHouseLevel.none : plan.houseLevel,
          before: before,
        );
        if (!embedded && plan.houseLevel == PlayerHouseLevel.full) {
          await releaseHeavyCaches();
          // Espera o frame que desmonta catálogo/Detalhe de
          // verdade e solta as imagens que só eles seguravam;
          // sem isso o decoder nasce com a casa ainda cheia
          // (0.2.5b abria pausado travando a TV inteira).
          await WidgetsBinding.instance.endOfFrame;
          releaseLightCaches();
          // Meta mensurável antes do decoder (TV fraca):
          // RAM livre alvo 220 MB. Espera curta relendo e
          // soltando de novo; sem atingir, segue mesmo
          // assim (não trava a abertura) e o diagnóstico
          // mostra o número alcançado contra a meta.
          var freed = await DeviceBridge.memoryInfo();
          for (
            var i = 0;
            i < 6 && freed.totalMb > 0 && freed.availableMb < 220;
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 250));
            releaseLightCaches();
            freed = await DeviceBridge.memoryInfo();
          }
          housekeeper.released(freed);
          // O plano inicial nasceu da leitura ANTES de soltar
          // a casa. Recalcular com a leitura pós-limpeza: se
          // a RAM subiu, buffer/qualidade usam o número real;
          // se ficou em ~80 MB (log 0.2.6), o plano crítico
          // (720p, buffer mínimo) é o que nasce — nunca o
          // plano otimista da leitura anterior.
          ramBrain.observe(
            freed,
            weakTv: weakTv,
            performanceMode: performanceMode,
          );
          // Respiro pra memória solta voltar de verdade antes do
          // decoder+buffer alocarem (regressão 0.2.4/0.2.5 na
          // TCL: abrir mídia travava/fechava com a casa cheia).
          // 150 ms na tela de carregamento não se percebe; sem
          // ele, a alocação do player disputa com o GC da
          // limpeza e a TV fraca engasga na abertura.
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
        _duringTimer = Timer(const Duration(seconds: 5), () async {
          housekeeper.during(await DeviceBridge.memoryInfo());
        });
        // TV fraca: 5 s — 20 s era tarde demais pra reagir a
        // engasgo de RAM antes do aparelho reiniciar.
        _monitorTimer = Timer.periodic(Duration(seconds: weakTv ? 5 : 20), (
          _,
        ) async {
          final action = ramBrain.observeDuringPlayback(
            await DeviceBridge.memoryInfo(),
            weakTv: weakTv,
            performanceMode: performanceMode,
          );
          switch (action) {
            case RamAction.releaseLightCaches:
              releaseLightCaches();
              suspendCatalog();
              _suspendedByMonitor = true;
            case RamAction.pauseBackground:
              // Fundo pausado de verdade: tickers do catálogo
              // param e o plano já cortou pré-carga/extensões.
              suspendCatalog();
              _suspendedByMonitor = true;
            case RamAction.suggestLighterSource:
              ramLighterSourceSuggestion.value = true;
            case RamAction.recover:
              ramLighterSourceSuggestion.value = false;
              if (_suspendedByMonitor &&
                  housekeeper.level != PlayerHouseLevel.full) {
                recoverDuringPlayback();
                _suspendedByMonitor = false;
              }
              await refreshMemory();
            case RamAction.none:
              break;
          }
        });
      }
      return await body();
    } finally {
      _depth--;
      if (_depth == 0) {
        _duringTimer?.cancel();
        _monitorTimer?.cancel();
        _duringTimer = null;
        _monitorTimer = null;
        ramLighterSourceSuggestion.value = false;
        if (_suspendedByMonitor && housekeeper.level != PlayerHouseLevel.full) {
          restoreCatalog();
        }
        _suspendedByMonitor = false;
        // Também roda quando a arrumação da casa falha antes
        // do corpo: profundidade não vaza e catálogo não
        // fica preto pra sempre.
        housekeeper.exit(await DeviceBridge.memoryInfo());
        unawaited(() async {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          if (_depth == 0 && _session == session) {
            housekeeper.restored(await DeviceBridge.memoryInfo());
          }
        }());
      }
    }
  }
}

/// Casa única do app. Os efeitos são ligados pelo main na
/// declaração de `playerHousekeeper`.
final PlayerHouseCoordinator playerHouseCoordinator = PlayerHouseCoordinator(
  PlayerHousekeeper(
    releaseLightCaches: () => playerHouseCoordinator.releaseLightCaches(),
    suspendCatalog: () => playerHouseCoordinator.suspendCatalog(),
    restoreCatalog: () => playerHouseCoordinator.restoreCatalog(),
  ),
);
