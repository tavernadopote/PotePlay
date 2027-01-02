import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'cast.dart';
import 'cast_ui.dart' show CastRemoteControls;
import 'device.dart';
import 'error_report.dart';
import 'extensions.dart';
import 'languages.dart';
import 'media3_player.dart';
import 'privacy.dart';
import 'ram_brain.dart';
import 'settings.dart';
import 'settings/design_system.dart';
import 'simkl.dart';
import 'skip_segments.dart';
import 'text_context_menu.dart';
import 'torrent.dart';

export 'skip_segments.dart' show SkipSegment, SkipSegmentKind;

/// Progresso local de reprodução (continuar de onde parou).
/// Chave de cada entrada: perfil ativo + título/episódio
/// (a mesma chave legada de sempre); valor: segundos +
/// duração + carimbo, tudo num mapa JSON numa chave só
/// ([playbackProgressMapSuffix], com o prefixo do perfil).
///
/// Antes eram 3 escritas SharedPreferences por save
/// (posição, `_dur`, `_at`), e cada escrita reescreve o
/// XML inteiro com fsync — na TCL fraca, 3 fsyncs a cada
/// 15 s de reprodução (31/12/2026). Agora: 1 escrita por
/// flush, e o save periódico é coalescido (throttle de
/// 60 s: o primeiro grava, os seguintes só atualizam a
/// memória e um timer grava o mais recente no fim da
/// janela). Save de saída/pausa/troca de fonte grava na
/// hora. Leitura funde mapa novo + chaves legadas, vencendo
/// o carimbo mais recente, então progresso antigo continua
/// valendo sem migração forçada.
class PlaybackProgress {
  static String keyFor(MediaItem item, EpisodeItem? episode) {
    final id = item.simklId?.toString() ?? item.title;
    return '${appSettings.keyPrefix}progress_${item.endpointType}_'
        '${id}_${episode?.key ?? 'filme'}';
  }

  static String get _mapKey =>
      '${appSettings.keyPrefix}$playbackProgressMapSuffix';

  /// Janela mínima entre escritas do save periódico.
  static const _periodicMinInterval = Duration(seconds: 60);

  static Map<String, ({int secs, int? dur, int? at})> _entries = {};
  static String? _entriesKey;
  static String? _flushedRaw;
  static bool _dirty = false;
  static Timer? _flushTimer;
  static DateTime? _lastFlushAt;

  /// Chaves legadas a remover no próximo flush (limpeza
  /// perto do fim) e chaves limpas ainda não gravadas —
  /// sem isto a leitura ressuscitaria o legado entre o
  /// clear coalescido e o flush.
  static final Set<String> _pendingLegacyRemovals = {};
  static final Set<String> _clearedKeys = {};

  static Future<void> _ensureLoaded(SharedPreferences p) async {
    final key = _mapKey;
    if (_entriesKey == key) {
      // Mudança externa (importar configuração, outro
      // processo): recarrega. Com dirty, a memória é a
      // verdade — somos donos da chave.
      if (!_dirty && p.getString(key) != _flushedRaw) {
        _flushedRaw = p.getString(key);
        _entries = decodePlaybackProgressMap(_flushedRaw);
      }
      return;
    }
    // Troca de perfil com save pendente: grava o do perfil
    // anterior antes de trocar o cache.
    if (_dirty) await _flush(p);
    _entriesKey = key;
    _flushedRaw = p.getString(key);
    _entries = decodePlaybackProgressMap(_flushedRaw);
  }

  /// Entrada fundida mapa+legado pra [item]/[episode].
  static Future<({int secs, int? dur, int? at})?> _read(
    SharedPreferences p,
    MediaItem item,
    EpisodeItem? episode,
  ) async {
    await _ensureLoaded(p);
    final key = keyFor(item, episode);
    final fromMap = _entries[key];
    if (fromMap == null && _clearedKeys.contains(key)) return null;
    final legacySecs = p.getInt(key);
    if (legacySecs == null) return fromMap;
    final legacy = (
      secs: legacySecs,
      dur: p.getInt('${key}_dur'),
      at: p.getInt('${key}_at'),
    );
    if (fromMap == null) return legacy;
    return (fromMap.at ?? 0) >= (legacy.at ?? 0) ? fromMap : legacy;
  }

  static Future<Duration?> load(MediaItem item, EpisodeItem? episode) async {
    final p = await SharedPreferences.getInstance();
    final secs = (await _read(p, item, episode))?.secs;
    if (secs == null || secs < 30) return null;
    return Duration(seconds: secs);
  }

  /// Fração assistida (0..1) pra barrinha do card do episódio:
  /// posição local ÷ duração salva junto. Sem duração salva
  /// (progresso antigo), estima pelo runtime do episódio.
  /// Null = nada começado (sem barrinha).
  static Future<double?> loadFraction(
    MediaItem item,
    EpisodeItem? episode,
  ) async {
    final p = await SharedPreferences.getInstance();
    final entry = await _read(p, item, episode);
    final secs = entry?.secs;
    if (secs == null || secs < 30) return null;
    var total = entry?.dur ?? 0;
    if (total <= 0 && episode?.runtime != null) {
      total = episode!.runtime! * 60;
    }
    // Filme: runtime do próprio item estima a fração quando a
    // duração do arquivo não foi salva (botão Continuar).
    if (total <= 0 && episode == null && item.runtime != null) {
      total = item.runtime! * 60;
    }
    if (total <= 0) return null;
    return (secs / total).clamp(0.0, 1.0);
  }

  /// Frações de vários episódios de uma vez (lista do Detalhe):
  /// assistido = 1.0 (risquinho verde completo), começado =
  /// fração local, resto ausente do mapa.
  static Future<Map<String, double>> loadEpisodeFractions(
    MediaItem item,
    List<EpisodeItem> episodes,
    Set<String> watched,
  ) async {
    final out = <String, double>{};
    for (final ep in episodes) {
      if (watched.contains(ep.key)) {
        out[ep.key] = 1.0;
      } else {
        final f = await loadFraction(item, ep);
        if (f != null && f > 0) out[ep.key] = f;
      }
    }
    return out;
  }

  /// [periodic] = save do timer de reprodução: coalescido
  /// (no máximo 1 escrita por [_periodicMinInterval]).
  /// Sem ele (saída, pausa, troca de fonte) grava na hora.
  static Future<void> save(
    MediaItem item,
    EpisodeItem? episode,
    Duration position,
    Duration duration, {
    bool periodic = false,
  }) async {
    // Modo privado / nunca registrar adulto: progresso não
    // salva (nem limpa o que já existia de antes).
    if (!PrivacyGuard.canAutoRegister(looksAdult: item.looksAdult)) return;
    // Posição curta demais não salva NEM limpa: abertura lenta/
    // que falhou deixava a posição em ~0 e o save periódico (ou
    // o do dispose) apagava o progresso bom de antes.
    if (position < const Duration(seconds: 30)) return;
    final p = await SharedPreferences.getInstance();
    await _ensureLoaded(p);
    final key = keyFor(item, episode);
    // Perto do fim: limpa, pra próxima vez começar do zero.
    if (duration > Duration.zero &&
        position.inSeconds > duration.inSeconds * 0.95) {
      _entries.remove(key);
      _clearedKeys.add(key);
      for (final legacyKey in [key, '${key}_dur', '${key}_at']) {
        if (p.containsKey(legacyKey)) _pendingLegacyRemovals.add(legacyKey);
      }
    } else {
      _clearedKeys.remove(key);
      _entries[key] = (
        secs: position.inSeconds,
        // Duração desconhecida não apaga a conhecida (o
        // legado também mantinha o `_dur` anterior).
        dur: duration > Duration.zero
            ? duration.inSeconds
            : _entries[key]?.dur ?? p.getInt('${key}_dur'),
        // Último assistido de verdade (Continuar assistindo).
        at: DateTime.now().millisecondsSinceEpoch,
      );
    }
    _dirty = true;
    if (!periodic) {
      await _flush(p);
      return;
    }
    final last = _lastFlushAt;
    final elapsed = last == null
        ? _periodicMinInterval
        : DateTime.now().difference(last);
    if (elapsed >= _periodicMinInterval) {
      await _flush(p);
    } else {
      // Coalescing: um timer só, grava o estado mais
      // recente da memória no fim da janela.
      _flushTimer ??= Timer(_periodicMinInterval - elapsed, () async {
        _flushTimer = null;
        await _flush(await SharedPreferences.getInstance());
      });
    }
  }

  static Future<void> _flush(SharedPreferences p) async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (!_dirty && _pendingLegacyRemovals.isEmpty) return;
    final key = _entriesKey ?? _mapKey;
    final raw = jsonEncode({
      for (final e in _entries.entries)
        e.key: {
          'p': e.value.secs,
          if (e.value.dur != null) 'd': e.value.dur,
          if (e.value.at != null) 'at': e.value.at,
        },
    });
    final removals = {..._pendingLegacyRemovals};
    final cleared = {..._clearedKeys};
    _pendingLegacyRemovals.clear();
    _dirty = false;
    _flushedRaw = raw;
    _lastFlushAt = DateTime.now();
    // Uma escrita só pro mapa inteiro.
    await p.setString(key, raw);
    // Remoção legada é rara (só limpeza perto do fim com
    // chave antiga presente), fora do caminho periódico.
    for (final legacyKey in removals) {
      await p.remove(legacyKey);
    }
    _clearedKeys.removeAll(cleared);
  }

  /// Só pra teste: zera cache/timer entre casos.
  static void clearForTest() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _entries = {};
    _entriesKey = null;
    _flushedRaw = null;
    _dirty = false;
    _lastFlushAt = null;
    _pendingLegacyRemovals.clear();
    _clearedKeys.clear();
  }
}

/// "23:14" / "1:02:03" pro botão Continuar.
String formatResumeTime(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final sec = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$sec' : '${d.inMinutes}:$sec';
}

/// Vale perguntar/retomar? Progresso real: passou de 30s e
/// não está no finzinho (perto do fim começa do zero).
bool isResumablePosition(Duration? pos, Duration duration) {
  if (pos == null || pos < const Duration(seconds: 30)) return false;
  if (duration > Duration.zero &&
      pos.inMilliseconds > duration.inMilliseconds * 0.95) {
    return false;
  }
  return true;
}

/// Posição a partir da porcentagem do Simkl × duração deste
/// arquivo. Null sem porcentagem/duração úteis.
Duration? resumeFromPercent(double? percent, Duration duration) {
  if (percent == null || percent <= 0 || percent >= 95) return null;
  if (duration <= Duration.zero) return null;
  final pos = Duration(
    milliseconds: (duration.inMilliseconds * percent / 100).round(),
  );
  return isResumablePosition(pos, duration) ? pos : null;
}

/// O seek de retomada "pegou"? Posição atual perto do alvo
/// (tolerância pra keyframe/buffer). Função pura do loop de
/// verificação — seek antes do play era descartado em
/// silêncio por fonte de rede e o vídeo começava do zero
/// (bug confirmado pelo Leandro, 17/12/2026).
bool resumeSeekLanded(Duration position, Duration target) =>
    position >= target - const Duration(seconds: 5);

/// Posição que a troca de fonte (manual ou automática) deve
/// manter: a maior conhecida. Depois do erro o motor para e a
/// posição volta a zero — usar só ela recomeçava o episódio
/// do início (Leandro, 19/12/2026). Null = nada a retomar.
Duration? fallbackResumePosition({
  Duration? explicit,
  required Duration position,
  required Duration lastPosition,
  Duration? errorResumeAt,
}) {
  var best = Duration.zero;
  for (final d in [explicit, position, lastPosition, errorResumeAt]) {
    if (d != null && d > best) best = d;
  }
  return best > Duration.zero ? best : null;
}

/// VOD travado de verdade: aberto, intenção de tocar
/// (playWhenReady — bufferizando, playing é falso no
/// Media3 e a vigia nunca disparava), carregando e sem
/// avançar há [stallFor]. Pausa do usuário não é queda.
/// Pergunta continuar/começar do início só existe na
/// abertura de verdade. Troca de fonte/motor, retry e
/// reconexão são continuação da mesma sessão: continuar do
/// ponto onde estava é óbvio e nunca vira pergunta, mesmo
/// se a posição explícita se perder no caminho (Leandro,
/// 28/12/2026: fonte tocando bem, travou, trocou e a
/// pergunta apareceu no meio do episódio).
bool resumePromptAllowed({
  required bool continuation,
  required Duration? explicitResume,
}) => !continuation && explicitResume == null;

bool vodStalled({
  required bool opened,
  required bool playWhenReady,
  required bool buffering,
  required Duration sinceAdvance,
  Duration stallFor = const Duration(seconds: 20),
}) => opened && playWhenReady && buffering && sinceAdvance >= stallFor;

/// Spinner do player (Leandro, 24/12/2026): baixar mais vídeo
/// com a posição avançando é buffer normal, não travamento —
/// nada de roda girando sobre o filme tocando bem. Só aparece
/// na abertura (ainda não abriu) ou com a posição congelada
/// além do limiar; pausa da pessoa nunca mostra.
bool playerSpinnerVisible({
  required bool opened,
  required bool playing,
  required bool buffering,
  required Duration sinceAdvance,
  Duration stallFor = const Duration(milliseconds: 1500),
}) {
  if (!buffering) return false;
  if (!opened) return true;
  return playing && sinceAdvance >= stallFor;
}

/// Aviso de RAM apertada / fonte mais leve (Leandro,
/// 24/12/2026): a sugestão já nasce de pressão crítica
/// sustentada no cérebro de RAM, mas só vira aviso na tela se
/// o vídeo estiver travando de verdade (posição congelada
/// além do limiar). Tocando bem, silêncio. Dispensado ou já
/// mostrado nesta sessão, não repete.
bool ramNoticeVisible({
  required bool suggestion,
  required bool dismissed,
  required bool alreadyShown,
  required bool opened,
  required bool playing,
  required bool buffering,
  required Duration sinceAdvance,
  Duration stallFor = const Duration(seconds: 3),
}) =>
    suggestion &&
    !dismissed &&
    !alreadyShown &&
    opened &&
    playing &&
    buffering &&
    sinceAdvance >= stallFor;

/// Stream "terminou" muito antes do fim = sinal caiu, não
/// episódio acabado.
bool completedPrematurely({
  required Duration position,
  required Duration duration,
}) =>
    duration > const Duration(seconds: 60) &&
    position > Duration.zero &&
    position.inMilliseconds < duration.inMilliseconds * 0.95;

/// Faixas lembradas por série/filme: o que o usuário escolheu
/// manualmente da última vez (idioma + título da faixa — título
/// desempata quando há duas do mesmo idioma, ex.: "Forçada" ×
/// "Completa"). Quem persiste é o main (chave por título); o
/// player só aplica ao abrir e avisa via onTracksChosen quando
/// a escolha manual muda.
class PlayerTrackPreference {
  const PlayerTrackPreference({
    this.audioLanguage,
    this.audioTitle,
    this.subtitleLanguage,
    this.subtitleTitle,
    this.subtitlesOff = false,
  });

  final String? audioLanguage;
  final String? audioTitle;
  final String? subtitleLanguage;
  final String? subtitleTitle;

  /// Legenda desligada de propósito (diferente de "sem
  /// preferência": reaplica desligada no próximo episódio).
  final bool subtitlesOff;

  Map<String, Object?> toMap() => {
    'audioLanguage': audioLanguage,
    'audioTitle': audioTitle,
    'subtitleLanguage': subtitleLanguage,
    'subtitleTitle': subtitleTitle,
    'subtitlesOff': subtitlesOff,
  };

  factory PlayerTrackPreference.fromMap(Map<dynamic, dynamic> map) {
    String? s(Object? v) {
      final t = v?.toString().trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    return PlayerTrackPreference(
      audioLanguage: s(map['audioLanguage']),
      audioTitle: s(map['audioTitle']),
      subtitleLanguage: s(map['subtitleLanguage']),
      subtitleTitle: s(map['subtitleTitle']),
      subtitlesOff: map['subtitlesOff'] == true,
    );
  }

  PlayerTrackPreference copyWith({
    String? audioLanguage,
    String? audioTitle,
    String? subtitleLanguage,
    String? subtitleTitle,
    bool? subtitlesOff,
  }) => PlayerTrackPreference(
    audioLanguage: audioLanguage ?? this.audioLanguage,
    audioTitle: audioTitle ?? this.audioTitle,
    subtitleLanguage: subtitleLanguage ?? this.subtitleLanguage,
    subtitleTitle: subtitleTitle ?? this.subtitleTitle,
    subtitlesOff: subtitlesOff ?? this.subtitlesOff,
  );
}

/// Índice da faixa que casa com a preferência lembrada: título
/// exato (sem caixa/espaços) primeiro, depois idioma (com os
/// aliases pt/por/pob etc.). -1 = nenhuma casa (cai na
/// preferência global de idioma).
int pickPreferredTrackIndex(
  List<({String? language, String? title})> tracks, {
  String? language,
  String? title,
}) {
  final wantedTitle = title?.trim().toLowerCase();
  if (wantedTitle != null && wantedTitle.isNotEmpty) {
    for (var i = 0; i < tracks.length; i++) {
      if (tracks[i].title?.trim().toLowerCase() == wantedTitle) return i;
    }
  }
  final wanted = languageByCode(language);
  if (wanted != null) {
    for (var i = 0; i < tracks.length; i++) {
      final t = tracks[i].language?.toLowerCase();
      if (t != null && wanted.aliases.contains(t)) return i;
    }
  } else if (language != null && language.trim().isNotEmpty) {
    // Idioma fora da lista conhecida: casa pelo código cru.
    final code = language.trim().toLowerCase();
    for (var i = 0; i < tracks.length; i++) {
      if (tracks[i].language?.toLowerCase() == code) return i;
    }
  }
  return -1;
}

/// Velocidades oferecidas no painel (0,5–2x).
const playerSpeeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

double clampPlayerSpeed(double speed) =>
    speed.isFinite ? speed.clamp(0.5, 2.0) : 1.0;

/// "1x", "1,25x", "0,5x".
String playerSpeedLabel(double speed) {
  final v = clampPlayerSpeed(speed);
  var text = v.toStringAsFixed(2).replaceAll('.', ',');
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith(',')) text = text.substring(0, text.length - 1);
  return '${text}x';
}

/// Hora em que o vídeo termina, respeitando a velocidade:
/// falta (duração − posição) / velocidade de relógio. Null sem
/// duração conhecida, já no fim, ou live (quem chama decide).
DateTime? playbackEndsAt({
  required DateTime now,
  required Duration position,
  required Duration duration,
  required double speed,
}) {
  if (duration <= Duration.zero || position >= duration) return null;
  final rate = clampPlayerSpeed(speed);
  final remainingMs = (duration - position).inMilliseconds / rate;
  return now.add(Duration(milliseconds: remainingMs.round()));
}

/// Tempo digitado "mm:ss" ou "hh:mm:ss" (0.1.4: ir pra tempo
/// específico). No formato curto os minutos podem passar de
/// 59 ("90:00"); segundos (e minutos do formato longo) ficam
/// 0-59. Vazio, negativo, texto ou formato errado = null.
Duration? parsePlayerTimeInput(String input) {
  final parts = input.trim().split(':');
  if (parts.length != 2 && parts.length != 3) return null;
  final values = <int>[];
  for (final part in parts) {
    if (part.isEmpty || part.length > 3) return null;
    if (part.codeUnits.any((c) => c < 0x30 || c > 0x39)) return null;
    values.add(int.parse(part));
  }
  if (parts.length == 2) {
    if (values[1] > 59) return null;
    return Duration(minutes: values[0], seconds: values[1]);
  }
  if (values[1] > 59 || values[2] > 59) return null;
  return Duration(hours: values[0], minutes: values[1], seconds: values[2]);
}

/// Alvo de busca dentro do vídeo: nunca antes do início nem
/// depois do fim conhecido (sem duração, só o piso vale).
Duration clampPlayerSeekTarget(Duration target, Duration duration) {
  if (target < Duration.zero) return Duration.zero;
  if (duration > Duration.zero && target > duration) return duration;
  return target;
}

/// Rascunho do "ir pra tempo" andando pelos steppers: soma o
/// passo (com carry entre campos: 59s + 1s vira o minuto
/// seguinte) e trava no começo/fim. Sem duração conhecida o
/// teto é 99:59:59. Transacional: só vira busca no confirmar.
Duration stepPlayerTimeDraft(
  Duration draft,
  Duration delta,
  Duration duration,
) {
  final cap = duration > Duration.zero
      ? duration
      : const Duration(hours: 99, minutes: 59, seconds: 59);
  return clampPlayerSeekTarget(draft + delta, cap);
}

/// Capítulo real do arquivo (chapter-list do mpv), 0.1.4.
class PlayerChapter {
  const PlayerChapter({required this.start, required this.title});

  final Duration start;
  final String title;

  @override
  bool operator ==(Object other) =>
      other is PlayerChapter && other.start == start && other.title == title;

  @override
  int get hashCode => Object.hash(start, title);

  @override
  String toString() => 'PlayerChapter($start, $title)';
}

/// Capítulos aproveitáveis pra lista/anterior/próximo: ordena,
/// tira duplicado no mesmo tempo, negativo e o que cai no fim
/// ou depois dele, e numera quem veio sem título. Menos de 2
/// capítulos não é lista (um capítulo só no início não ajuda
/// a navegar): volta vazio e a UI nem mostra os botões.
List<PlayerChapter> sanitizePlayerChapters(
  List<PlayerChapter> chapters, {
  Duration duration = Duration.zero,
}) {
  final sorted = [...chapters]..sort((a, b) => a.start.compareTo(b.start));
  final kept = <PlayerChapter>[];
  for (final chapter in sorted) {
    if (chapter.start < Duration.zero) continue;
    if (duration > Duration.zero && chapter.start >= duration) continue;
    if (kept.isNotEmpty && kept.last.start == chapter.start) {
      // Mesmo tempo: fica o que tem título de verdade.
      if (kept.last.title.trim().isEmpty && chapter.title.trim().isNotEmpty) {
        kept[kept.length - 1] = chapter;
      }
      continue;
    }
    kept.add(chapter);
  }
  if (kept.length < 2) return const [];
  return [
    for (var i = 0; i < kept.length; i++)
      PlayerChapter(
        start: kept[i].start,
        title: kept[i].title.trim().isEmpty || kept[i].title.trim() == 'null'
            ? 'Capítulo ${i + 1}'
            : kept[i].title.trim(),
      ),
  ];
}

/// Índice do capítulo tocando agora (-1 antes do primeiro).
/// Folga de 250ms: busca que pousa um fio antes do início do
/// capítulo ainda conta como ele.
int currentPlayerChapterIndex(List<PlayerChapter> chapters, Duration position) {
  var index = -1;
  for (var i = 0; i < chapters.length; i++) {
    if (chapters[i].start <= position + const Duration(milliseconds: 250)) {
      index = i;
    } else {
      break;
    }
  }
  return index;
}

/// Próximo capítulo depois da posição, ou null no último.
PlayerChapter? nextPlayerChapter(
  List<PlayerChapter> chapters,
  Duration position,
) {
  for (final chapter in chapters) {
    if (chapter.start > position + const Duration(milliseconds: 250)) {
      return chapter;
    }
  }
  return null;
}

/// Capítulo anterior: passado de 3s do início do atual, volta
/// pro começo dele (como faixa de música); perto do início,
/// vai pro capítulo de trás. Null sem pra onde voltar.
PlayerChapter? previousPlayerChapter(
  List<PlayerChapter> chapters,
  Duration position,
) {
  final index = currentPlayerChapterIndex(chapters, position);
  if (index < 0) return null;
  if (position > chapters[index].start + const Duration(seconds: 3)) {
    return chapters[index];
  }
  return index > 0 ? chapters[index - 1] : null;
}

/// Filtro de normalização de volume pra propriedade `af` do
/// mpv (0.1.4). Desligado = cadeia vazia (padrão). Ligado:
/// loudnorm (EBU R128, segura diálogo x explosão, mas é
/// pesado e atrasa um pouco); no modo econômico cai pro
/// dynaudnorm, leve e em tempo real, pra TV fraca não sofrer.
String playerNormalizeAf({
  required bool enabled,
  required bool economicMode,
  bool weakTv = false,
}) {
  if (!enabled) return '';
  // loudnorm é pesado e atrasa o áudio; numa TV fraca ele pode
  // virar o gargalo mesmo com decode por hardware. O filtro
  // leve mantém o equilíbrio sem disputar CPU com o vídeo.
  return economicMode || weakTv
      ? 'lavfi=[dynaudnorm=f=150:g=15:p=0.95]'
      : 'lavfi=[loudnorm=I=-16:TP=-1.5:LRA=11]';
}

/// Media3 morreu iniciando decoder (foto 22/12/2026: áudio
/// AAC mp4a.40.2 48 kHz na TCL). Classificador pro diagnóstico:
/// desde 23/12/2026 isso NÃO manda mais pra reserva libmpv na
/// TV (ela congelava/reiniciava a fraca) — degrada trocando de
/// fonte/qualidade, e cada fonte nova tenta o Media3 de novo.
bool media3DecoderInitFailed(Object error) =>
    '$error'.contains('DECODER_INIT_FAILED');

/// libmpv/ffmpeg mediacodec sem surface (native_window NULL):
/// hwdec de hardware não presta neste aparelho/sessão; retry
/// uma vez em CPU e não insistir nas próximas fontes.
bool libmpvSurfaceFailed(String log) =>
    log.contains('native_window') || log.contains('h264_mediacodec');

/// Hwdec por plataforma. O `auto-copy` nasceu pro Linux/APU,
/// onde o zero-copy picotava na textura do Flutter. No Android
/// o `auto-safe` NÃO é zero-copy: ele resolve pra
/// `mediacodec-copy` — o MediaCodec decodifica e cada frame é
/// lido de volta pra RAM da CPU e reenviado como textura. Em
/// TV fraca (TCL ~1 GB, armeabi-v7a) essa cópia satura um
/// núcleo e congestiona o aparelho inteiro mesmo em
/// 1080p/~300 MB (relato do Leandro na 0.1.6; mesmo padrão
/// medido em Chromecast Google TV: CodecLooper a 91% de um
/// núcleo, reprodução a 0,78x). O caminho sem cópia é pedir
/// `mediacodec` explicitamente (frame fica na GPU/
/// SurfaceTexture; media_kit já usa gpu-context=android),
/// com `mediacodec-copy` de reserva se o interop falhar no
/// aparelho — nunca o contrário. Fora do Android, preserva o
/// comportamento provado.
///
/// TV fraca (TCL do Leandro, 22/12/2026): o zero-copy
/// `mediacodec` DERRUBOU o app ao abrir episódio, repetido em
/// outro episódio — crash nativo não tem recuperação nem tela
/// de erro, é inaceitável em qualquer configuração. Na TV
/// fraca o caminho é só `mediacodec-copy` (seguro, com textura
/// 540p/cache curto/framedrop compensando a cópia), mesmo se
/// o perfil pedir o modo automático. Zero-copy fica só pra
/// Android forte. O passo estrutural segue sendo Media3/
/// ExoPlayer como motor padrão da TV fraca.
String playerHwdecValue(
  DecoderMode decoder, {
  required bool android,
  bool weakTv = false,
}) => switch (decoder) {
  DecoderMode.gpuSafe =>
    !android
        ? 'auto-copy'
        : weakTv
        ? 'mediacodec-copy'
        : 'mediacodec,mediacodec-copy',
  DecoderMode.gpuAuto => android && weakTv ? 'mediacodec-copy' : 'auto',
  DecoderMode.cpu => 'no',
};

/// O HUD precisa redesenhar com o evento de posição? Com a
/// interface escondida e sem painel/cartão/botão de pular na
/// tela, redesenhar a árvore inteira 4x/s só rouba frame do
/// vídeo numa TV fraca — o campo de posição continua atual
/// por baixo e o próximo redesenho mostra o tempo certo.
bool playerHudNeedsRebuild({
  required bool controlsVisible,
  required bool panelOpen,
  required bool nextCardVisible,
  required bool skipButtonVisible,
  required bool feedbackVisible,
}) =>
    controlsVisible ||
    panelOpen ||
    nextCardVisible ||
    skipButtonVisible ||
    feedbackVisible;

/// Teto da textura do vídeo. TV fraca renderiza no máximo
/// 960×540 no Automático/Leve e 1280×720 no Alta, mesmo se a
/// fonte/painel forem maiores: compor 1080p/4K a cada frame
/// custa mais que o ganho visual numa TCL fraca, e a 0.1.6
/// (teto 720p) ainda congelava em 1080p leve. O Flutter
/// amplia pro painel; a diferença some na distância do sofá.
({int width, int height}) playerTextureCap({
  required int videoWidth,
  required int videoHeight,
  required double physicalWidth,
  required double physicalHeight,
  required bool weakTv,
  required bool leve,
  bool alta = false,
}) {
  var factor = physicalWidth / videoWidth;
  final byHeight = physicalHeight / videoHeight;
  if (byHeight < factor) factor = byHeight;
  if (weakTv) {
    final capW = alta ? 1280 : 960;
    final capH = alta ? 720 : 540;
    final tvFactor = capW / videoWidth;
    final tvByHeight = capH / videoHeight;
    final tvCap = tvFactor < tvByHeight ? tvFactor : tvByHeight;
    if (tvCap < factor) factor = tvCap;
  }
  if (factor > 1) factor = 1;
  if (leve && !weakTv) factor *= 0.75;
  var w = (videoWidth * factor).round().clamp(2, videoWidth);
  var h = (videoHeight * factor).round().clamp(2, videoHeight);
  w -= w % 2;
  h -= h % 2;
  return (width: w, height: h);
}

/// Propriedades de rede/cache do mpv. O padrão antigo
/// (120 s, demuxer de 150 MiB + 50 MiB pra trás) podia segurar
/// ~200 MiB só de buffer numa TV de ~1 GB: o app disputava
/// memória com o próprio vídeo e travava no começo. TV fraca
/// usa janela curta e teto duro; rede lenta pausa pra encher
/// um colchão pequeno em vez de picotar frame a frame.
Map<String, String> playerNetworkTuning({
  required bool weakTv,
  required bool live,
  required bool leve,
  required bool alta,
  required int cacheSecs,
}) {
  if (weakTv) {
    return {
      'cache': 'yes',
      'cache-secs': live ? '12' : '20',
      'demuxer-max-bytes': '16MiB',
      'demuxer-max-back-bytes': '2MiB',
      'demuxer-readahead-secs': live ? '6' : '8',
      'demuxer-seekable-cache': 'no',
      'stream-buffer-size': '256KiB',
      'network-timeout': '15',
      'cache-pause': 'yes',
      'cache-pause-initial': 'no',
      'cache-pause-wait': '3',
      if (!alta) 'hls-bitrate': leve ? '1500000' : '4000000',
    };
  }
  return {
    'cache': 'yes',
    'cache-secs': live ? '${cacheSecs.clamp(10, 30)}' : '$cacheSecs',
    'demuxer-max-bytes': live
        ? '32MiB'
        : leve
        ? '75MiB'
        : '${(cacheSecs * 1.25).round()}MiB',
    'demuxer-max-back-bytes': live ? '8MiB' : '50MiB',
    if (live) ...{
      'demuxer-readahead-secs': '10',
      'network-timeout': '15',
      'cache-pause': 'no',
      'cache-pause-initial': 'no',
      if (!alta) 'hls-bitrate': leve ? '1500000' : '4000000',
    },
  };
}

/// Legendas das extensões ordenadas pelo idioma preferido
/// (primário, secundário, português, resto), estável dentro do
/// mesmo idioma — a lista pode ser grande e a boa tem que estar
/// no topo, principalmente na TV.
List<ExternalSubtitle> sortExternalSubtitles(
  List<ExternalSubtitle> subtitles, {
  String? primary,
  String? secondary,
}) {
  int rank(ExternalSubtitle sub) {
    final lang = languageByCode(sub.lang);
    if (lang == null) return 3;
    if (lang.code == languageByCode(primary)?.code) return 0;
    if (lang.code == languageByCode(secondary)?.code) return 1;
    if (lang.code == 'pt') return 2;
    return 3;
  }

  final indexed = subtitles.indexed.toList()
    ..sort((a, b) {
      final byRank = rank(a.$2).compareTo(rank(b.$2));
      return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}

/// "21:47" (24h, pt-BR).
String formatClock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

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
  final hasUa = sourceHeaders.keys.any((k) => k.toLowerCase() == 'user-agent');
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

/// Linha de log/erro/diagnóstico sem vazar token: corta a
/// query de qualquer URL (jwt/sid moram nela), a senha de
/// userinfo (https://user:senha@host) e pares chave=valor
/// sensíveis soltos no texto. Vale pra contexto e detalhe —
/// diagnóstico copiável não pode carregar credencial.
String sanitizePlayerLog(String line) {
  var out = line.replaceAllMapped(
    RegExp(r'(https?://)[^\s/@:]+:[^\s/@]+@'),
    (m) => '${m.group(1)}…@',
  );
  out = out.replaceAllMapped(
    RegExp(r'(https?://[^\s?#]+)[?#][^\s]*'),
    (m) => '${m.group(1)}?…',
  );
  out = out.replaceAllMapped(
    RegExp(
      r'\b(token|jwt|sid|api[_-]?key|auth|authorization|password|secret)'
      r'(\s*[:=]\s*)(?:Bearer\s+)?[^\s&,;]+',
      caseSensitive: false,
    ),
    (m) => '${m.group(1)}${m.group(2)}…',
  );
  return out;
}

/// Duas fontes são a MESMA pra efeito de troca? Identidade
/// completa: endereço, torrent/arquivo, áudio separado,
/// headers exigidos e legendas externas. Antes só URL+extensão
/// contavam — trocar pra mesma URL com outro Referer/áudio
/// (que era justamente o conserto) não reiniciava nada.
bool sameSourceIdentity(StreamSource a, StreamSource b) {
  if (a.addonId != b.addonId ||
      a.url != b.url ||
      a.infoHash != b.infoHash ||
      a.fileIdx != b.fileIdx ||
      a.audioUrl != b.audioUrl) {
    return false;
  }
  Map<String, String> norm(Map<String, String> h) => {
    for (final e in h.entries) e.key.toLowerCase(): e.value,
  };
  final ha = norm(a.httpHeaders);
  final hb = norm(b.httpHeaders);
  if (ha.length != hb.length) return false;
  for (final e in ha.entries) {
    if (hb[e.key] != e.value) return false;
  }
  if (a.externalSubtitles.length != b.externalSubtitles.length) {
    return false;
  }
  for (var i = 0; i < a.externalSubtitles.length; i++) {
    if (a.externalSubtitles[i] != b.externalSubtitles[i]) return false;
  }
  return true;
}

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
/// Formato de tela do player (Leandro, 18/12/2026): como o
/// vídeo ocupa a janela. Caber é o padrão de sempre (proporção
/// original, faixas pretas); preencher corta as bordas;
/// esticar deforma até encher; as proporções fixas forçam a
/// exibição naquela razão (útil pra arquivo com proporção
/// errada ou TV diferente). Zoom é ajuste fino por cima.
enum PlayerAspectMode {
  fit('Caber'),
  fill('Preencher'),
  stretch('Esticar'),
  ratio169('16:9'),
  ratio43('4:3'),
  ratio219('21:9');

  const PlayerAspectMode(this.label);
  final String label;

  BoxFit get boxFit => switch (this) {
    PlayerAspectMode.fit => BoxFit.contain,
    PlayerAspectMode.fill => BoxFit.cover,
    PlayerAspectMode.stretch => BoxFit.fill,
    // Proporção fixa: a caixa já nasce na razão pedida e o
    // vídeo estica pra ela (é o ponto do ajuste).
    _ => BoxFit.fill,
  };

  double? get aspectRatio => switch (this) {
    PlayerAspectMode.ratio169 => 16 / 9,
    PlayerAspectMode.ratio43 => 4 / 3,
    PlayerAspectMode.ratio219 => 21 / 9,
    _ => null,
  };

  static PlayerAspectMode fromName(String? name) => PlayerAspectMode.values
      .firstWhere((m) => m.name == name, orElse: () => PlayerAspectMode.fit);
}

/// Retângulo do vídeo dentro do ícone de cada formato, numa
/// caixa quadrada de [size]. As proporções fixas desenham a
/// razão exata (16:9, 4:3 e 21:9 não viram o mesmo retângulo
/// genérico); Caber deixa faixas em volta e Preencher/Esticar
/// ocupam a moldura inteira.
Rect playerAspectIconRect(PlayerAspectMode mode, double size) {
  final scale = size / 20;
  Rect scaled(double left, double top, double width, double height) =>
      Rect.fromLTWH(left * scale, top * scale, width * scale, height * scale);
  return switch (mode) {
    PlayerAspectMode.fit => scaled(5, 6.5, 10, 7),
    PlayerAspectMode.fill || PlayerAspectMode.stretch => scaled(1.5, 4, 17, 12),
    _ => () {
      final ratio = mode.aspectRatio!;
      final width = ratio >= 17 / 12 ? 17.0 : 12 * ratio;
      final height = width / ratio;
      return scaled((20 - width) / 2, (20 - height) / 2, width, height);
    }(),
  };
}

/// Ícone próprio de cada formato de tela (Leandro, 28/12/2026):
/// o botão do player mostra o modo atual e cada opção do painel
/// tem o seu desenho. Material não tem glifo pra 4:3 nem 21:9,
/// então o desenho é nosso, na proporção de verdade: Caber é o
/// vídeo menor dentro da moldura (faixas), Preencher enche a
/// moldura com marcas de corte nos cantos, Esticar enche com
/// seta de puxar pros lados e as razões são o retângulo exato
/// com play dentro.
class PlayerAspectModeIcon extends StatelessWidget {
  const PlayerAspectModeIcon({
    super.key,
    required this.mode,
    this.size = 20,
    this.color,
  });

  final PlayerAspectMode mode;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? IconTheme.of(context).color ?? Colors.white;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _PlayerAspectModeIconPainter(mode, effectiveColor),
      ),
    );
  }
}

class _PlayerAspectModeIconPainter extends CustomPainter {
  const _PlayerAspectModeIconPainter(this.mode, this.color);

  final PlayerAspectMode mode;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 20;
    final frame = Rect.fromLTWH(1.5 * scale, 4 * scale, 17 * scale, 12 * scale);
    final video = playerAspectIconRect(mode, size.width);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * scale;
    final fill = Paint()..color = color;
    final radius = Radius.circular(1.8 * scale);

    void playTriangle(Rect rect, Paint paint) {
      final center = rect.center;
      final halfHeight = 2.2 * scale;
      final path = Path()
        ..moveTo(center.dx - 1.4 * scale, center.dy - halfHeight)
        ..lineTo(center.dx + 2 * scale, center.dy)
        ..lineTo(center.dx - 1.4 * scale, center.dy + halfHeight)
        ..close();
      canvas.drawPath(path, paint);
    }

    switch (mode) {
      case PlayerAspectMode.fit:
        canvas.drawRRect(RRect.fromRectAndRadius(frame, radius), stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(video, Radius.circular(1.2 * scale)),
          fill,
        );
      case PlayerAspectMode.fill:
        canvas.saveLayer(Offset.zero & size, Paint());
        canvas.drawRRect(RRect.fromRectAndRadius(frame, radius), fill);
        final clear = Paint()
          ..blendMode = BlendMode.clear
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * scale
          ..strokeCap = StrokeCap.round;
        // Marcas de corte: o vídeo passa da moldura e as bordas
        // são cortadas.
        for (final corner in [
          frame.topLeft,
          frame.topRight,
          frame.bottomLeft,
          frame.bottomRight,
        ]) {
          final dx = corner.dx < size.width / 2 ? 1 : -1;
          final dy = corner.dy < size.height / 2 ? 1 : -1;
          canvas.drawLine(
            corner + Offset(2.2 * scale * dx, 2.2 * scale * dy),
            corner + Offset(4.4 * scale * dx, 4.4 * scale * dy),
            clear,
          );
        }
        playTriangle(frame, Paint()..blendMode = BlendMode.clear);
        canvas.restore();
      case PlayerAspectMode.stretch:
        canvas.saveLayer(Offset.zero & size, Paint());
        canvas.drawRRect(RRect.fromRectAndRadius(frame, radius), fill);
        final clear = Paint()
          ..blendMode = BlendMode.clear
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * scale
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        final centerY = frame.center.dy;
        final left = frame.left + 3.4 * scale;
        final right = frame.right - 3.4 * scale;
        canvas.drawLine(Offset(left, centerY), Offset(right, centerY), clear);
        canvas.drawPath(
          Path()
            ..moveTo(left + 2.2 * scale, centerY - 2.2 * scale)
            ..lineTo(left, centerY)
            ..lineTo(left + 2.2 * scale, centerY + 2.2 * scale),
          clear,
        );
        canvas.drawPath(
          Path()
            ..moveTo(right - 2.2 * scale, centerY - 2.2 * scale)
            ..lineTo(right, centerY)
            ..lineTo(right - 2.2 * scale, centerY + 2.2 * scale),
          clear,
        );
        canvas.restore();
      case PlayerAspectMode.ratio169:
      case PlayerAspectMode.ratio43:
      case PlayerAspectMode.ratio219:
        canvas.drawRRect(RRect.fromRectAndRadius(video, radius), stroke);
        playTriangle(video, fill);
    }
  }

  @override
  bool shouldRepaint(_PlayerAspectModeIconPainter oldDelegate) =>
      mode != oldDelegate.mode || color != oldDelegate.color;
}

/// Zoom do formato de tela: 1 = sem zoom, teto 2x.
double clampPlayerZoom(double v) => v.clamp(1.0, 2.0);

/// Chave da escolha de formato DESTA mídia (perfil + título):
/// a escolha da mídia vence o padrão do perfil.
String playerAspectKeyFor(MediaItem item) {
  final id = item.simklId?.toString() ?? item.title;
  return '${appSettings.keyPrefix}player_aspect_'
      '${item.endpointType}_$id';
}

/// Painel compacto aberto sobre o canto da barra do player.
enum _PlayerPanel {
  none,
  sources,
  audio,
  subtitles,
  episodes,
  channels,
  speed,
  aspect,
  quality,
  gotoTime,
  chapters,
}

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

/// Tela de carregamento ao clicar em episódio/Assistir/canal
/// (Leandro, 16/12/2026): o clique pula pra cá na hora, com o
/// logo pulsando, enquanto a fonte/canal resolve; ao achar, o
/// player substitui esta tela. Voltar/Cancelar desiste da
/// abertura (quem abriu descarta o resultado). Mora aqui (não
/// no main) pra aba Canais usar a MESMA tela sem importar o
/// main — clique repetido em canal empilhava player igual ao
/// bug antigo dos episódios.
class PlayLoadingPage extends StatefulWidget {
  const PlayLoadingPage({
    super.key,
    required this.item,
    this.episode,
    this.message = 'Procurando a melhor fonte…',
    this.displayTitle,
  });
  final MediaItem item;
  final EpisodeItem? episode;

  /// Título no idioma de exibição (card = carregamento =
  /// Detalhe). Null = título do item.
  final String? displayTitle;

  /// Estado mostrado sob a barra (canal: 'Abrindo o canal…').
  final String message;
  @override
  State<PlayLoadingPage> createState() => _PlayLoadingPageState();
}

class _PlayLoadingPageState extends State<PlayLoadingPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respeita "reduzir animações" do sistema: logo parado,
    // a barra de progresso continua contando a história.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  String? get _episodeLabel {
    final ep = widget.episode;
    if (ep == null) return null;
    final season = ep.season;
    final head = ep.isSpecial || season == 0
        ? 'Especial · Episódio ${ep.number}'
        : season != null
        ? 'Temporada $season · Episódio ${ep.number}'
        : 'Episódio ${ep.number}';
    final title = ep.title?.trim();
    return (title == null || title.isEmpty) ? head : '$head · $title';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final episodeLabel = _episodeLabel;
    // Voltar = Cancelar (Leandro, 17/12/2026): Esc, voltar do
    // controle (goBack/browserBack) e botão lateral do mouse
    // (global, via maybePop) encerram a busca igual ao botão.
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final k = event.logicalKey;
        if (k == LogicalKeyboardKey.escape ||
            k == LogicalKeyboardKey.goBack ||
            k == LogicalKeyboardKey.browserBack ||
            k == LogicalKeyboardKey.gameButtonB) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      liveRegion: true,
                      label:
                          'Carregando ${widget.displayTitle ?? widget.item.title}'
                          '${episodeLabel != null ? ', $episodeLabel' : ''}. '
                          '${widget.message}',
                      child: AnimatedBuilder(
                        animation: _pulse,
                        builder: (context, child) {
                          final t = Curves.easeInOut.transform(_pulse.value);
                          return Opacity(
                            opacity: 0.55 + 0.45 * t,
                            child: Transform.scale(
                              scale: 0.94 + 0.06 * t,
                              child: child,
                            ),
                          );
                        },
                        child: Image.asset(
                          'assets/logo-mark.png',
                          width: 104,
                          height: 104,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      widget.displayTitle ?? widget.item.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall,
                    ),
                    if (episodeLabel != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        episodeLabel,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 32),
                    SizedBox(
                      width: 240,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          appSettings.geoRadius(4),
                        ),
                        child: const LinearProgressIndicator(minHeight: 4),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 32),
                    // Sem foco inicial de propósito: OK repetido
                    // no controle (o gesto que empilhava players)
                    // não pode cancelar a abertura sem querer.
                    // Cancelar é alcançável pelas setas; voltar
                    // também desiste.
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Cancelar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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
enum DoubleTapAction { fullscreen, seekBack, seekForward, playPause, ignore }

DoubleTapAction doubleTapAction({
  required PointerDeviceKind kind,
  required double x,
  required double width,
  bool doubleTapEnabled = true,
  bool overlayOpen = false,
}) {
  // Painel/pergunta/erro aberto: duplo clique fora dele não
  // vira tela cheia/busca atrás do que está na frente — o
  // clique simples já fecha o painel (singleTapAction) e a
  // pergunta/erro mandam na tela (Leandro, 25/12/2026).
  if (overlayOpen) return DoubleTapAction.ignore;
  if (kind == PointerDeviceKind.mouse) return DoubleTapAction.fullscreen;
  // Duplo toque desligado nas configurações (0.0.56): toque
  // duplo não faz nada; o simples segue alternando o HUD.
  // Mouse não entra aqui: duplo clique = tela cheia é do PC.
  if (!doubleTapEnabled) return DoubleTapAction.ignore;
  if (width <= 0) return DoubleTapAction.playPause;
  final frac = x / width;
  if (frac < 0.35) return DoubleTapAction.seekBack;
  if (frac > 0.65) return DoubleTapAction.seekForward;
  return DoubleTapAction.playPause;
}

/// O que o clique/toque simples na área do vídeo faz
/// (0.0.53): mouse com botão esquerdo pausa/toca (gesto de
/// PC); toque continua alternando os controles (gesto de
/// celular/TV, onde pausar é pelo botão/duplo no centro).
/// Painel aberto: o clique só fecha o painel, sem pausar
/// nem alternar controles por baixo. [blocked] = pergunta
/// continuar/do início ou erro na tela: clique no fundo não
/// toca o vídeo atrás da pergunta nem por cima do erro.
/// Sem piscar no clique duplo: com onTap + onDoubleTap no
/// mesmo GestureDetector, a arena de gestos segura o clique
/// simples até descartar o duplo — duplo do mouse vira tela
/// cheia sem o play/pausa disparar antes.
enum SingleTapAction { playPause, toggleControls, closePanel, ignore }

SingleTapAction singleTapAction({
  required PointerDeviceKind kind,
  required int buttons,
  required bool panelOpen,
  required bool blocked,
}) {
  if (panelOpen) return SingleTapAction.closePanel;
  if (blocked) return SingleTapAction.ignore;
  if (kind == PointerDeviceKind.mouse) {
    // Só o esquerdo, sozinho: direito/meio (e acorde com
    // outro botão) não pausam.
    return buttons == kPrimaryButton
        ? SingleTapAction.playPause
        : SingleTapAction.ignore;
  }
  return SingleTapAction.toggleControls;
}

/// Gestos de arrastar no celular (0.0.56, modelo VLC Android):
/// vertical na metade esquerda = brilho, vertical na direita =
/// volume, horizontal = buscar no tempo. Cada um liga/desliga
/// nas configurações; desligado, o arrasto não vira outro gesto
/// (horizontal sem seek não cai pra brilho/volume e vice-versa).
enum PlayerDragGesture { brightness, volume, seek }

PlayerDragGesture? playerDragGesture({
  required double dx,
  required double dy,
  required double startX,
  required double width,
  required bool brightnessEnabled,
  required bool volumeEnabled,
  required bool seekEnabled,
  bool isLive = false,
}) {
  if (width <= 0) return null;
  if (dx.abs() > dy.abs()) {
    // Live não busca: só reconecta (mesma regra do _seekBy).
    return seekEnabled && !isLive ? PlayerDragGesture.seek : null;
  }
  if (startX < width / 2) {
    return brightnessEnabled ? PlayerDragGesture.brightness : null;
  }
  return volumeEnabled ? PlayerDragGesture.volume : null;
}

/// Valor 0–100 depois de arrastar [dy] pixels na vertical
/// (pra cima aumenta, pra baixo diminui; altura cheia da tela
/// = 100 pontos, como no VLC).
double playerGestureValue({
  required double startValue,
  required double dy,
  required double height,
}) {
  if (height <= 0) return startValue.clamp(0, 100);
  return (startValue - dy / height * 100).clamp(0, 100);
}

/// Tempo alvo do arrasto horizontal: largura cheia vale um
/// quarto da duração, entre 30s e 3min — filme longo não pula
/// meia hora num arrasto e clipe curto não fica grosseiro.
/// Aplica só ao soltar (ver _onDragPointerUp).
Duration playerSeekTarget({
  required Duration start,
  required Duration duration,
  required double dx,
  required double width,
}) {
  if (width <= 0 || duration <= Duration.zero) return start;
  final spanSeconds = (duration.inSeconds * 0.25).clamp(30.0, 180.0);
  final delta = Duration(
    milliseconds: (dx / width * spanSeconds * 1000).round(),
  );
  final target = start + delta;
  if (target < Duration.zero) return Duration.zero;
  if (target > duration) return duration;
  return target;
}

/// Brilho do gesto em %: 50 é o neutro. Não há mecanismo de
/// brilho da janela/aparelho no app (sem pacote nem canal
/// nativo pra isso), então o ajuste é no vídeo: propriedade
/// `brightness` do mpv (-40..40) + um véu visual leve por cima
/// do vídeo, pra funcionar mesmo onde o mpv ignora a
/// propriedade. Não muda o brilho do aparelho.
double playerBrightnessMpvValue(double percent) =>
    (percent.clamp(0, 100) - 50) / 50 * 40;

/// Véu do brilho: negativo = véu preto (escurece), positivo =
/// véu branco (clareia), 0 no neutro. Modesto de propósito:
/// ele cobre também a legenda embutida no vídeo.
double playerBrightnessVeilAlpha(double percent) {
  final p = percent.clamp(0, 100);
  if (p < 50) return -(50 - p) / 50 * 0.45;
  if (p > 50) return (p - 50) / 50 * 0.14;
  return 0;
}

/// Layout compacto do player (celular em pé ou deitado, janela
/// estreita no PC): lado menor abaixo de 600 ganha os botões
/// grandes no centro quando o HUD aparece.
bool playerCompactLayout(Size size) => size.shortestSide < 600;

/// Quem pode arrastar gesto: dedo/caneta sempre; mouse só no
/// layout compacto (janela estreita simulando celular — é
/// assim que o Leandro testa sem APK). PC em tela larga não
/// muda: clique pausa, duplo tela cheia, scroll volume/seek.
bool playerDragPointerAllowed({
  required PointerDeviceKind kind,
  required bool compact,
}) {
  if (kind == PointerDeviceKind.touch ||
      kind == PointerDeviceKind.stylus ||
      kind == PointerDeviceKind.invertedStylus) {
    return true;
  }
  return kind == PointerDeviceKind.mouse && compact;
}

/// Atalhos valem? PC/celular = interruptor do teclado; modo
/// TV = interruptor do controle. Desligado não quebra a
/// navegação básica (D-pad, OK no botão focado, voltar e Esc
/// fechando painel/tela cheia seguem valendo).
bool playerShortcutsAllowed({
  required bool tvLayout,
  required bool keyboardEnabled,
  required bool remoteEnabled,
}) => tvLayout ? remoteEnabled : keyboardEnabled;

/// Tecla de opções do controle (menu contextual).
bool isPlayerRemoteOptionsKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.contextMenu ||
    key == LogicalKeyboardKey.gameButtonStart;

/// OK do controle (segurar abre opções; toque curto toca/pausa
/// quando nenhum botão está focado).
bool isPlayerRemoteOkKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select ||
    key == LogicalKeyboardKey.enter ||
    key == LogicalKeyboardKey.gameButtonA;

/// Passo da busca no controle (SmartTube/Just Player): toque
/// curto anda 10 s; rajada/segurar acelera o passo, mas a
/// busca de verdade só executa uma vez, ao parar (ver
/// _queueTvSeek) — dez apertos não viram dez seeks no motor,
/// que é o que engasgava a TV fraca.
int playerTvSeekStepSeconds(int burstPress) {
  if (burstPress <= 2) return 10;
  if (burstPress == 3) return 20;
  if (burstPress == 4) return 30;
  return 60;
}

/// O que uma seta faz com o HUD escondido na TV: ←/→ busca
/// direto (sem precisar abrir a barra e caçar a timeline),
/// ↑/↓ só acorda os controles no último botão usado.
enum TvHiddenHudAction { seekBack, seekForward, showControls, none }

TvHiddenHudAction tvHiddenHudAction(LogicalKeyboardKey key) {
  switch (key) {
    case LogicalKeyboardKey.arrowLeft:
      return TvHiddenHudAction.seekBack;
    case LogicalKeyboardKey.arrowRight:
      return TvHiddenHudAction.seekForward;
    case LogicalKeyboardKey.arrowUp:
    case LogicalKeyboardKey.arrowDown:
      return TvHiddenHudAction.showControls;
    default:
      return TvHiddenHudAction.none;
  }
}

/// Regra do Leandro (24/12/2026): atalho direcional SÓ com o
/// HUD escondido. HUD visível = setas são navegação normal de
/// foco, previsível, sem seek/volume escondido atrás do
/// botão focado. Sem botão focado (foco no player), a seta
/// só entra nos controles — nunca busca.
enum TvArrowAction {
  seekBack,
  seekForward,
  showControls,
  focusControls,
  traverse,
  none,
}

TvArrowAction playerTvArrowAction({
  required bool controlsVisible,
  required bool playerNodeFocused,
  required LogicalKeyboardKey key,
  bool pendingSeek = false,
}) {
  final hidden = tvHiddenHudAction(key);
  if (hidden == TvHiddenHudAction.none) return TvArrowAction.none;
  // Busca acumulada em andamento (padrão YouTube TV: ←/→
  // acumula com prévia e executa uma vez): a rajada continua
  // buscando mesmo com o HUD já acordado e o foco ainda a
  // caminho da timeline — sem isto o segundo aperto caía na
  // navegação de botões e a pessoa se perdia (26/12/2026).
  if (pendingSeek &&
      (hidden == TvHiddenHudAction.seekBack ||
          hidden == TvHiddenHudAction.seekForward)) {
    return hidden == TvHiddenHudAction.seekBack
        ? TvArrowAction.seekBack
        : TvArrowAction.seekForward;
  }
  if (!controlsVisible) {
    return switch (hidden) {
      TvHiddenHudAction.seekBack => TvArrowAction.seekBack,
      TvHiddenHudAction.seekForward => TvArrowAction.seekForward,
      TvHiddenHudAction.showControls => TvArrowAction.showControls,
      TvHiddenHudAction.none => TvArrowAction.none,
    };
  }
  return playerNodeFocused
      ? TvArrowAction.focusControls
      : TvArrowAction.traverse;
}

/// Seta-atalho (seek/volume) por aparelho (Leandro,
/// 25/12/2026): na TV só com HUD escondido — visível, seta
/// navega entre controles (regra de 24/12, intacta). No PC/
/// teclado fora da TV, seta busca/volume independente do HUD
/// aberto: quem está no teclado não precisa esconder a
/// interface pra avançar. Painel/pergunta/erro/campo de
/// texto continuam bloqueando nos dois (contexto).
bool directionalShortcutAllowed({
  required bool controlsVisible,
  required bool tvLayout,
}) => !tvLayout || !controlsVisible;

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
  channelsPanel,
  sourcesPanel,
  audioPanel,
  subtitlesPanel,
  aspectPanel,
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
  if (key == LogicalKeyboardKey.keyG) return PlayerShortcut.channelsPanel;
  if (key == LogicalKeyboardKey.keyS) return PlayerShortcut.sourcesPanel;
  if (key == LogicalKeyboardKey.keyA) return PlayerShortcut.audioPanel;
  if (key == LogicalKeyboardKey.keyC) return PlayerShortcut.subtitlesPanel;
  if (key == LogicalKeyboardKey.keyR) return PlayerShortcut.aspectPanel;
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

/// Atalho vale neste contexto? (Leandro, 25/12/2026: atalho
/// que não faz sentido na condição não fica ativo nela.)
/// - Pergunta continuar/erro na frente ([blocked]): só Esc
///   em camadas; nada toca/busca atrás do diálogo.
/// - Digitando num campo ([editingText], ex. ir pra tempo):
///   letra é texto, não atalho; só Esc fecha o painel.
/// - Painel aberto: espaço/Enter ativam o item focado do
///   painel, não pausam atrás; vale Esc e a tecla que
///   alterna painel (fechar/trocar), o resto espera.
/// - HUD visível: Home/End são do controle focado (timeline
///   inclusive); seta no PC busca/volume mesmo com HUD aberto
///   (na TV seta nem chega aqui: navega, ver playerTvArrowAction).
/// - Espaço com botão/slider focado ativa o controle; só
///   pausa/toca quando o foco é do próprio player. K e as
///   teclas de mídia seguem pausando em qualquer foco.
bool playerShortcutAllowedInContext({
  required PlayerShortcut shortcut,
  required LogicalKeyboardKey key,
  required bool controlsVisible,
  required bool panelOpen,
  required bool blocked,
  required bool editingText,
  required bool playerNodeFocused,
}) {
  if (blocked || editingText) {
    return shortcut == PlayerShortcut.exitFullscreenOrPanel;
  }
  if (panelOpen) {
    return shortcut == PlayerShortcut.exitFullscreenOrPanel ||
        shortcut == PlayerShortcut.episodesPanel ||
        shortcut == PlayerShortcut.channelsPanel ||
        shortcut == PlayerShortcut.sourcesPanel ||
        shortcut == PlayerShortcut.audioPanel ||
        shortcut == PlayerShortcut.subtitlesPanel ||
        shortcut == PlayerShortcut.aspectPanel;
  }
  if (controlsVisible &&
      (shortcut == PlayerShortcut.seekStart ||
          shortcut == PlayerShortcut.seekEnd)) {
    return false;
  }
  if (shortcut == PlayerShortcut.playPause &&
      key == LogicalKeyboardKey.space &&
      !playerNodeFocused) {
    return false;
  }
  return true;
}

/// Voltar em camadas (Leandro, 24 e 26/12/2026): painel
/// aberto fecha o painel; busca pendente cancela; na TV com
/// o HUD visível o primeiro voltar só esconde a interface e
/// o vídeo continua; HUD oculto, o voltar sai. Pergunta de
/// continuar aberta sai direto, nunca esconde atrás dela.
/// Exceção do reflexo: HUD que sumiu sozinho (timer) tolera
/// o voltar por 2s como se ele fosse o de esconder — apertar
/// voltar no exato momento em que o HUD some fechava o
/// episódio em vez de só ocultar a interface (26/12/2026).
/// HUD escondido pelo próprio voltar não arma a tolerância:
/// o segundo voltar fecha sempre, mesmo logo em seguida —
/// dois voltares manuais são desejo de sair, não reflexo.
enum PlayerBackAction {
  cancelSeek,
  closePanel,
  hideControls,
  absorbAutoHideReflex,
  exit,
}

PlayerBackAction playerBackAction({
  required bool tvLayout,
  required bool controlsVisible,
  required bool panelOpen,
  required bool pendingSeek,
  required bool resumePrompt,
  required bool hudAutoHideReflex,
}) {
  if (resumePrompt) return PlayerBackAction.exit;
  if (pendingSeek) return PlayerBackAction.cancelSeek;
  if (panelOpen) return PlayerBackAction.closePanel;
  if (tvLayout && controlsVisible) return PlayerBackAction.hideControls;
  if (tvLayout && hudAutoHideReflex) {
    return PlayerBackAction.absorbAutoHideReflex;
  }
  return PlayerBackAction.exit;
}

/// Janela de tolerância do voltar logo depois que o HUD
/// some sozinho pelo timer (Leandro, 26/12/2026; janela reduzida pra 2s em 27/12/2026): 2s de
/// reflexo em que o voltar é absorvido sem fechar o player.
/// Só o sumir automático arma; esconder pelo voltar, não.
class HudAutoHideBackReflex {
  static const window = Duration(seconds: 2);

  DateTime? _hiddenAt;

  void armed(DateTime now) => _hiddenAt = now;

  void clear() => _hiddenAt = null;

  bool tolerates(DateTime now) {
    final at = _hiddenAt;
    return at != null && now.difference(at) < window;
  }
}

/// O mesmo voltar físico pode chegar duas vezes na TV: como
/// tecla (goBack/browserBack/Esc) e como voltar do sistema
/// (PopScope). Sem esta guarda, o primeiro sinal escondia o
/// HUD e o segundo, milissegundos depois, já encontrava o
/// HUD oculto e fechava o player num aperto só (Leandro,
/// 26/12/2026). Sinal repetido dentro da janela é o mesmo
/// aperto; fora dela é o segundo voltar de verdade.
class PlayerBackGuard {
  static const window = Duration(milliseconds: 700);

  DateTime? _consumedAt;

  void consumed(DateTime now) => _consumedAt = now;

  bool isDuplicate(DateTime now) {
    final at = _consumedAt;
    return at != null && now.difference(at) < window;
  }
}

/// Próximo episódio depois do atual (na ordem da lista, que já
/// vem por temporada/número), pulando os ainda não lançados —
/// o botão Próximo apontava pra episódio futuro sem fonte.
/// Null sem lançado depois, no último ou sem lista.
EpisodeItem? nextEpisodeAfter(
  List<EpisodeItem> episodes,
  EpisodeItem? current,
) {
  if (current == null || episodes.isEmpty) return null;
  final i = episodes.indexWhere((e) => e.key == current.key);
  if (i < 0) return null;
  for (var j = i + 1; j < episodes.length; j++) {
    if (episodes[j].aired) return episodes[j];
  }
  return null;
}

/// Episódio anterior lançado (botão ao lado do Próximo —
/// Leandro, 17/12/2026). Null no primeiro ou sem lista.
EpisodeItem? previousEpisodeBefore(
  List<EpisodeItem> episodes,
  EpisodeItem? current,
) {
  if (current == null || episodes.isEmpty) return null;
  final i = episodes.indexWhere((e) => e.key == current.key);
  if (i <= 0) return null;
  for (var j = i - 1; j >= 0; j--) {
    if (episodes[j].aired) return episodes[j];
  }
  return null;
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
    this.channelListPanelBuilder,
    this.embedded = false,
    this.ephemeral = false,
    this.titleOverride,
    this.skipSegments = const [],
    this.skipSegmentsFuture,
    this.trackPreference,
    this.onTracksChosen,
    this.initialSpeed,
    this.onSpeedChanged,
    this.initialDownmixStereo,
    this.onDownmixChanged,
    this.subtitlesSearch,
    this.torrentResolver,
    this.liveUrlRefresher,
    this.fallbackSources = const [],
    this.fallbackLoader,
    this.onSourceChanged,
    this.onPlaybackPosition,
    this.simklResumePercent,
    this.displayTitle,
    this.onOpenShortcutSettings,
    this.onPrefetchNextEpisode,
  });

  final MediaItem item;
  final StreamSource source;
  final EpisodeItem? episode;

  /// Lista de episódios pro painel Episódios e pro botão
  /// Próximo. Escolher um fecha o player devolvendo o episódio
  /// (quem abriu toca o escolhido); vazio = sem esses botões.
  final List<EpisodeItem> episodes;
  final Set<String> watchedEpisodes;

  /// Chamado uma vez ao passar do limiar configurado
  /// (padrão 90% — marcar assistido no Simkl).
  final Future<void> Function()? onWatched;

  /// Posição ao pausar/fechar (backup no Simkl via scrobble —
  /// uma chamada por ação, nunca por timer).
  final Future<void> Function(Duration position, Duration duration)?
  onPlaybackPosition;

  /// Porcentagem salva no Simkl (outro aparelho): reserva quando
  /// não há posição local exata neste aparelho.
  final Future<double?>? simklResumePercent;

  /// Título no idioma de exibição (mesmo do card/Detalhe).
  final String? displayTitle;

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

  /// Navegação rápida de canais (Leandro, 25/12/2026): painel
  /// lateral com os canais do contexto atual, trocando sem
  /// sair do player. Null = sem botão Canais (filme/episódio).
  final Widget Function(BuildContext context, VoidCallback onClose)?
  channelListPanelBuilder;

  /// Player embutido no topo de outra página (canais no celular:
  /// vídeo em cima, EPG embaixo). Sem botão voltar próprio — quem
  /// hospeda põe o voltar fixo no topo esquerdo.
  final bool embedded;

  /// Trailer: não salva progresso, não retoma, não marca
  /// assistido, sem segmentos de abertura/encerramento.
  final bool ephemeral;

  /// Título mostrado no player (nome do trailer).
  final String? titleOverride;

  /// Segmentos puláveis de base externa (AniSkip/IntroDB, ver
  /// skip_segments.dart). Somam-se aos capítulos do arquivo —
  /// capítulo do mesmo tipo vence o da base. Respeitam o modo
  /// de pular das configurações (botão/automático/desligado).
  final List<SkipSegment> skipSegments;

  /// Mesma coisa, mas chegando depois da abertura: o main
  /// dispara a busca e abre o player sem esperar a rede; quando
  /// o futuro resolve, os segmentos entram (erro = nenhum).
  final Future<List<SkipSegment>>? skipSegmentsFuture;

  /// Áudio/legenda lembrados desta série/filme (ver
  /// [PlayerTrackPreference]). Aplicados ao abrir, antes da
  /// preferência global de idioma. Null = só a global.
  final PlayerTrackPreference? trackPreference;

  /// Chamado quando o usuário escolhe faixa manualmente no
  /// painel — o main persiste por título pra lembrar depois.
  final void Function(PlayerTrackPreference preference)? onTracksChosen;

  /// Velocidade inicial (0,5–2x). Null = a última usada neste
  /// perfil (persistida pelo próprio player) ou 1x.
  final double? initialSpeed;
  final void Function(double speed)? onSpeedChanged;

  /// Reduzir 5.1/7.1 pra estéreo (mpv audio-channels=stereo;
  /// desligado = auto). Null = último estado deste perfil.
  final bool? initialDownmixStereo;
  final void Function(bool downmixStereo)? onDownmixChanged;

  /// Busca de legendas nas extensões (recurso `subtitles` do
  /// protocolo Stremio) pra este título/episódio. O painel de
  /// legendas ganha "Buscar nas extensões"; tocar numa adiciona
  /// via sub-add e já seleciona. Null = sem o botão (live,
  /// trailer). Quem sabe os IDs/extensões é o main:
  /// Recebe a fonte ATUAL: videoHash/videoSize/filename dela
  /// vão como extras pra legenda casar o arquivo exato,
  /// inclusive depois de trocar de fonte.
  final Future<SubtitlesResult> Function(StreamSource current)? subtitlesSearch;

  /// Resolve fonte P2P escolhida na mão (debrid/servidor/
  /// motor local conforme a pasta Torrent/P2P). Null = P2P
  /// não toca aqui. Nunca é chamado pelo automático.
  final Future<TorrentResolution> Function(
    StreamSource source,
    TorrentProgress? onProgress,
  )?
  torrentResolver;

  /// Live: URL fresca pra reconectar (ex.: sessão Pluto nova
  /// quando a anterior foi invalidada — reconectar na mesma
  /// URL é 401 pra sempre). Null/sem retorno = reabre a mesma.
  final Future<String?> Function()? liveUrlRefresher;

  /// Fila de tentativas automáticas (Leandro, 18/12/2026):
  /// próximas fontes já ordenadas pelos pontos da hierarquia.
  /// Se a atual cair/não abrir, o player desce pra próxima
  /// sozinho, mantendo a posição, avisando na tela. Fonte que
  /// falhou fica marcada morta na sessão. Vazia = sem fallback
  /// (escolha manual, trailer).
  final List<StreamSource> fallbackSources;

  /// Busca preguiçosa de alternativas quando a fila nasce
  /// vazia (link reusado, escolha manual em Fontes): só é
  /// chamada se a fonte cair, aí o player tenta a próxima da
  /// hierarquia sozinho em vez de só mostrar o erro
  /// (Leandro, 19/12/2026).
  final Future<List<StreamSource>> Function()? fallbackLoader;

  /// Fonte trocou (manual ou automática): quem abriu guarda
  /// como última usada do episódio.
  final void Function(StreamSource source)? onSourceChanged;

  /// Abre as configurações de atalhos/gestos por cima do vídeo
  /// (botão de engrenagem no HUD; opções/segurar OK no
  /// controle). Quem chama empilha a tela e voltar retorna ao
  /// vídeo, que segue tocando. Null = sem engrenagem.
  final VoidCallback? onOpenShortcutSettings;

  /// Pré-busca das fontes do próximo episódio (segundo plano).
  final void Function(EpisodeItem next)? onPrefetchNextEpisode;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  // libmpv preguiçoso: no Media3 (TV) ele nem nasce — criar
  // Player+VideoController sempre disputava RAM/EGL com o
  // ExoPlayer na TCL de ~1 GB (TV reiniciou reproduzindo,
  // 22/12/2026). Só nasce se o motor for libmpv ou no fallback.
  Player? _playerOrNull;
  VideoController? _controllerOrNull;
  Player get _player => _playerOrNull!;
  VideoController get _controller => _controllerOrNull!;
  final Media3PlayerController _media3 = Media3PlayerController();

  /// Motor interno desta abertura: Media3 na TV (padrão
  /// automático, caminho único nela), libmpv fora dela e como
  /// reserva quando o Media3 falha fora da TV.
  InternalPlayerEngine _engine = InternalPlayerEngine.libmpv;
  bool _media3FallbackTried = false;

  /// Último motivo de reserva libmpv recusada na TV (modelo
  /// SmartTube): vai pro diagnóstico e pra tela de erro, pra
  /// nunca parecer que o app "não tentou nada".
  String? _fallbackRefusedReason;
  bool _libmpvHwdecDead = false;
  bool _cpuRetryTried = false;
  Media3PlayerState? _media3Diag;
  PlayerTrackPreference? _fallbackTrackPreference;
  bool get _usingMedia3 => _engine == InternalPlayerEngine.media3;

  /// Leandro rejeitou a Activity separada (23/12/2026): parecia
  /// outro player. Interno toca sempre na tela do próprio app,
  /// Media3 em PlatformView com o HUD reconhecível do PotePlay.
  bool get _useNativeTvPlayer => chooseUseNativeTvPlayer(
    usingMedia3: _usingMedia3,
    tv: AppSettings.deviceIsTv,
    embedded: widget.embedded,
  );
  String? _nativeSkipKey;
  String? _nativeNoticeSent;
  final List<StreamSubscription<dynamic>> _subs = [];

  bool _playing = false;
  bool _playWhenReady = false;
  bool _buffering = true;

  /// Chromecast (celular → TV, Default Media Receiver sem
  /// registro): estado vindo do nativo e se o botão aparece.
  /// Transmitindo, o player local pausa e a posição do
  /// receiver alimenta progresso/continuar.
  CastPlaybackState _castState = const CastPlaybackState();
  bool _castAvailable = false;

  /// Troca automática de fonte no cast deste player: só
  /// armada quando foi ELE que transmitiu (sessão de outra
  /// tela não troca a fonte daqui), com trava de laço e
  /// vigia de buffering/recusa que chega pelo estado.
  bool _castRecoverArmed = false;
  bool _castAutoSwitching = false;
  String? _castHandledErrorKey;
  Timer? _castBufferingWatchdog;
  StreamSubscription<CastPlaybackState>? _castSub;
  bool get _castButtonVisible =>
      Platform.isAndroid &&
      !AppSettings.deviceIsTv &&
      !widget.ephemeral &&
      _castAvailable;
  bool _controlsVisible = true;

  /// Guarda contra o voltar entregue duas vezes (tecla +
  /// sistema) no mesmo aperto; ver [PlayerBackGuard].
  final _backGuard = PlayerBackGuard();
  Timer? _backGuardTimer;

  /// Tolerância de 2s do voltar depois que o HUD some
  /// sozinho; ver [HudAutoHideBackReflex]. O timer só
  /// reabre o canPop quando a janela vence.
  final _hudAutoHideReflex = HudAutoHideBackReflex();
  Timer? _hudAutoHideReflexTimer;
  bool _watchedFired = false;
  String? _error;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  double _volume = 100;
  Tracks _tracks = const Tracks();
  int? _videoWidth;
  int? _videoHeight;
  bool _prefetchedNext = false;
  bool _autoNextFired = false;
  EpisodeItem? _nextEpisodeCache;
  EpisodeItem? _previousEpisodeCache;
  List<SkipSegment>? _allSegmentsCache;

  /// Segmentos dos capítulos do arquivo (detectados ao abrir).
  List<SkipSegment> _segments = const [];

  /// Capítulos reais do arquivo (chapter-list, 0.1.4): lista
  /// e anterior/próximo só aparecem com 2+ (ver
  /// [sanitizePlayerChapters]). Live nunca tem.
  List<PlayerChapter> _chapters = const [];

  /// Segmentos da base externa que chegaram pelo futuro.
  List<SkipSegment> _futureSegments = const [];
  final Set<String> _autoSkipped = {};

  /// Velocidade atual (0,5–2x) e downmix pra estéreo. Começam
  /// do parâmetro ou do último estado do perfil (carregado em
  /// _loadPlayerPrefs) e persistem a cada mudança manual.
  double _speed = 1.0;
  bool _downmixStereo = false;

  /// Normalização de volume (0.1.4): desligada por padrão,
  /// escolha lembrada por perfil como velocidade/downmix.
  bool _normalizeVolume = false;

  /// Formato de tela + zoom (padrão do perfil, escolha da
  /// mídia vence — carregados em _loadPlayerPrefs).
  PlayerAspectMode _aspectMode = PlayerAspectMode.fit;
  double _aspectZoom = 1.0;
  bool _aspectTouched = false;
  bool _speedTouched = false;
  bool _downmixTouched = false;
  bool _normalizeTouched = false;
  Timer? _clockTimer;
  Timer? _systemVolumeTimer;
  bool _pairedVolume = false;

  /// Último recado do sincronizar legenda (painel de legendas).
  String? _subSyncMessage;

  /// Busca de legendas nas extensões (painel de legendas):
  /// resultado guardado pra reabrir o painel sem buscar de novo.
  SubtitlesResult? _extSubsResult;
  bool _extSubsLoading = false;
  String? _extSubsError;

  /// URLs já adicionadas via sub-add nesta abertura (loadfile
  /// novo derruba as faixas externas) e a selecionada agora.
  final Set<String> _addedExtSubUrls = {};
  String? _selectedExtSubUrl;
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

  /// Geração da abertura atual: cada _open incrementa e só a
  /// geração vigente pode mexer no estado depois dos awaits —
  /// abertura antiga terminando tarde não sobrescreve a nova
  /// (troca de fonte/retry/reconexão em sequência rápida).
  int _openGeneration = 0;

  /// Posição preservada quando dá erro (pós-abertura ou na
  /// abertura): o "Tentar de novo" retoma daqui, não do zero.
  Duration? _errorResumeAt;

  /// Âncora de continuação da sessão: última posição real
  /// conhecida deste episódio. Sobrevive a troca de fonte,
  /// erro e motor parado zerando a posição — sem ela, uma
  /// fonte nova que engasga antes de provar reprodução
  /// perdia o ponto e a abertura seguinte tratava a sessão
  /// como nova. Seek pra trás atualiza a âncora (quem manda
  /// é onde a pessoa está, não o maior ponto já visto).
  Duration _continuationAt = Duration.zero;

  /// Legendas externas da fonte já adicionadas nesta abertura
  /// (a seleção preferida de legenda espera por elas).
  bool _externalSubsAdded = false;

  /// Painel Episódios já rolou até o atual nesta abertura dele
  /// (ensureVisible uma vez, não a cada build).
  bool _episodesScrolled = false;
  bool _seeking = false;

  /// Pergunta continuar/começar do início dentro do player:
  /// posição candidata + completer da escolha. Enquanto
  /// aberta, o vídeo fica pausado no início (não toca atrás).
  Duration? _resumePromptAt;
  Completer<bool>? _resumeChoice;
  double _seekValue = 0;
  DateTime _lastHudUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _diagTimer;
  String? _diagnostic;
  DateTime _lastDiagnosticSave = DateTime.fromMillisecondsSinceEpoch(0);

  /// Últimas linhas de log do motor (sem query/token): é o
  /// que separa "401 do servidor" de "variante recusada" de
  /// "segmento fora do ar" quando um canal não abre — vai
  /// pro diagnóstico copiável do Sobre.
  final List<String> _engineLog = [];

  void _saveEngineLogDiagnostic(String context) {
    if (_engineLog.isEmpty) return;
    // Contexto também passa pelo saneamento: ele carrega o erro
    // cru ('Erro ao abrir: ...url?token=...').
    appSettings.saveLastDiagnostic(
      sanitizePlayerLog('$context\n${_engineLog.join('\n')}'),
    );
  }

  late StreamSource _source;

  /// Sessão torrent local ativa (motor + loopback + pasta
  /// temporária): encerrada ao trocar de fonte/fechar.
  TorrentResolution? _torrentResolution;

  /// Restante da fila de tentativas automáticas.
  final List<StreamSource> _attemptQueue = [];

  /// Aviso "tentando outra fonte…" enquanto a próxima abre.
  String? _attemptNotice;

  bool _fallbackLoadTried = false;
  bool _handlingFailure = false;
  int _initialAttemptCount = 0;
  int? _failureGeneration;
  bool _switchingSource = false;

  /// Abertura provada: primeiro frame ou posição avançando.
  /// _opened nasce no comando play e não prova nada; o
  /// watchdog só desarma quando isto vira true.
  bool _playbackProven = false;
  Duration _proofBasePosition = Duration.zero;

  /// Tempo acumulado tocando sem primeiro frame (vídeo
  /// preto com áudio, TCL 0.2.7). Buffering/pausa não zera:
  /// oscilação de playing não pode adiar a falha pra sempre.
  Duration _blackVideoAccumulated = Duration.zero;
  DateTime? _blackVideoLastTick;

  /// Formatos que o Media3 já recusou nesta abertura
  /// (contêiner não suportado): fontes irmãs da mesma
  /// extensão/formato são puladas sem repetir o erro 3x
  /// gastando RAM da TV fraca (diagnóstico TCL 23/12/2026).
  final Set<String> _deadFormatSignatures = {};
  final Set<String> _deadDecoderSignatures = {};

  /// Cleartext barrado nesta abertura: fontes HTTP são
  /// puladas na fila em vez de repetir o mesmo erro.
  bool _cleartextDead = false;

  Duration? get _resumePosition => fallbackResumePosition(
    position: _position,
    lastPosition: _lastPosition,
    errorResumeAt: _errorResumeAt ?? _continuationAt,
  );

  /// Fonte caiu (erro, travamento ou fim prematuro): desce a
  /// fila da hierarquia; fila vazia busca alternativas uma vez
  /// pelo [PlayerPage.fallbackLoader]. True se tentou outra.
  Future<bool> _handleSourceFailure({
    Duration? resumeAt,
    Object? error,
    int? generation,
  }) async {
    if (widget.ephemeral || _handlingFailure || _switchingSource) {
      return false;
    }
    final gen = generation ?? _openGeneration;
    if (gen != _openGeneration) return false;
    // Trava desde a entrada até a próxima abertura assentar:
    // erro repetido + stall + completed juntos consumiam
    // várias fontes e marcavam a nova como morta.
    _handlingFailure = true;
    _failureGeneration = gen;
    final failedSource = _source;
    try {
      if (error != null && media3ContainerUnsupported(error)) {
        _deadFormatSignatures.add(sourceFormatSignature(failedSource));
      }
      if (error != null && media3DecoderOrBlackFailure(error)) {
        _deadDecoderSignatures.add(sourceDecoderFailureSignature(failedSource));
      }
      if (error != null && media3CleartextBlocked(error)) {
        _cleartextDead = true;
      }
      if (error != null) markSourceHostFailure(failedSource, error);
      final at = fallbackResumePosition(
        explicit: resumeAt,
        position: _position,
        lastPosition: _lastPosition,
        errorResumeAt: _errorResumeAt ?? _continuationAt,
      );
      if (await _tryNextSource(resumeAt: at, generation: gen)) {
        return true;
      }
      final loader = widget.fallbackLoader;
      // Loader é busca nova durante a falha: só quando a fila
      // nasceu vazia/curta. Fila boa que esgotou não dispara
      // outra varredura inteira disputando RAM com o erro.
      if (loader == null || _fallbackLoadTried || _initialAttemptCount >= 4) {
        return false;
      }
      _fallbackLoadTried = true;
      if (mounted) {
        setState(() {
          _error = null;
          _buffering = true;
          _attemptNotice = 'O sinal caiu — procurando outra fonte…';
          _controlsVisible = true;
        });
      }
      try {
        final loaded = await loader().timeout(const Duration(seconds: 30));
        if (!mounted || gen != _openGeneration) return true;
        _attemptQueue.addAll(
          loaded.where(
            (src) =>
                src.automaticPlayable &&
                !sameSourceIdentity(src, failedSource) &&
                !isSourceDead(src) &&
                !sourceHostCoolingDown(src) &&
                !_deadFormatSignatures.contains(sourceFormatSignature(src)) &&
                !_deadDecoderSignatures.contains(
                  sourceDecoderFailureSignature(src),
                ) &&
                !(_cleartextDead && sourceIsCleartextHttp(src)) &&
                !(AppSettings.deviceIsTv && media3LikelyUnsupported(src)),
          ),
        );
      } catch (_) {
        // Sem alternativa buscável: cai no erro amigável.
      }
      if (!mounted || gen != _openGeneration) return true;
      return await _tryNextSource(resumeAt: at, generation: gen);
    } finally {
      if (_failureGeneration == gen) {
        _handlingFailure = false;
        _failureGeneration = null;
      }
    }
  }

  /// Desce pra próxima fonte da fila. True se havia próxima.
  /// Espera a troca assentar: quem chamou segura a trava de
  /// falha até a nova fonte nascer.
  Future<bool> _tryNextSource({Duration? resumeAt, int? generation}) async {
    if (widget.ephemeral) return false;
    final gen = generation ?? _openGeneration;
    if (gen != _openGeneration) return false;
    markSourceDead(_source);
    while (_attemptQueue.isNotEmpty) {
      final next = _attemptQueue.removeAt(0);
      if (sameSourceIdentity(next, _source)) continue;
      if (!next.automaticPlayable) continue;
      if (isSourceDead(next)) continue;
      if (sourceHostCoolingDown(next)) continue;
      if (_deadFormatSignatures.contains(sourceFormatSignature(next))) {
        continue;
      }
      if (_deadDecoderSignatures.contains(
        sourceDecoderFailureSignature(next),
      )) {
        continue;
      }
      if (_cleartextDead && sourceIsCleartextHttp(next)) continue;
      if (AppSettings.deviceIsTv && media3LikelyUnsupported(next)) continue;
      _liveRetries = 0;
      if (mounted) {
        setState(() {
          _error = null;
          _buffering = true;
          _attemptNotice =
              'Tentando outra fonte… ${next.addonName} · ${next.quality.label}';
          // Troca automática é continuação, não evento pra
          // acordar o HUD inteiro: fica só a pílula de aviso.
          // (Antes da primeira prova, HUD visível ajuda a
          // pessoa a saber que está carregando.)
          if (!_playbackProven && _continuationAt == Duration.zero) {
            _controlsVisible = true;
          }
        });
      }
      await _switchSource(next, resumeAt: resumeAt, manual: false);
      return true;
    }
    return false;
  }

  Track _selected = const Track();
  _PlayerPanel _panel = _PlayerPanel.none;
  double _audioDelay = 0; // segundos; + atrasa o áudio
  double _subDelay = 0;
  int? _textureWidth;
  int? _textureHeight;
  bool _fullscreen = false;
  double _volumeBeforeMute = 100;
  (Widget, String)? _feedback;
  Timer? _feedbackTimer;

  /// Tipo/botão do último pointer down na área do player:
  /// o onTap não traz esses dados (TapDownDetails não tem
  /// botão) e é eles que separam clique esquerdo do mouse
  /// (pausa/toca) de toque (alterna controles). Registrado
  /// pelo Listener translúcido no topo da pilha; quem decide
  /// é [singleTapAction].
  PointerDeviceKind _lastDownKind = PointerDeviceKind.touch;
  int _lastDownButtons = kPrimaryButton;
  final FocusNode _playerFocusNode = FocusNode(debugLabel: 'player-keys');

  /// Rascunho transacional do "ir pra tempo" (0.1.4): steppers
  /// e campo digitado mexem só aqui; a busca só acontece no
  /// confirmar, e voltar/cancelar descarta sem tocar no vídeo.
  Duration _gotoDraft = Duration.zero;
  String? _gotoError;
  final TextEditingController _gotoController = TextEditingController();

  /// Brilho do gesto em % (50 = neutro; ver
  /// [playerBrightnessMpvValue]). Só desta abertura do player:
  /// fechar e abrir volta ao neutro, como no VLC.
  double _brightness = 50;
  int? _brightnessApplied;

  /// Arrasto de gesto em andamento (0.0.56). Manual via
  /// Listener, fora da arena de gestos: assim slider da
  /// timeline, rolagem dos painéis, scroll do mouse e
  /// toque/duplo toque seguem exatamente como eram. Um dedo
  /// só; segundo dedo cancela. [_dragGesture] trava no eixo
  /// dominante ao passar do limiar e não troca no meio.
  int? _dragPointer;
  Offset? _dragStart;
  PlayerDragGesture? _dragGesture;
  double _dragStartValue = 0;
  double _dragValue = 0;
  Duration _dragStartPosition = Duration.zero;
  Duration? _dragSeekTarget;

  /// Segurar OK no controle (modo TV): timer do toque longo;
  /// [_okHoldFired] separa "abriu opções" de toque curto
  /// (tocar/pausar ao soltar).
  Timer? _okHoldTimer;
  bool _okHoldFired = false;

  /// Primeiro botão da barra de baixo (play/pause): é pra ele
  /// que o foco vai quando uma seta acorda a interface na TV.
  final _bottomFirstFocusNode = FocusNode(debugLabel: 'player-bottom-first');

  /// Travessia explícita da barra de baixo na TV (Leandro,
  /// 22/12/2026): a travessia geométrica padrão congelava em
  /// episódio anterior/próximo e nunca alcançava Fontes/
  /// Áudio/Legendas do outro lado do Spacer; pra baixo ela
  /// caía nos números do tempo. Agora ←/→ anda na ordem real
  /// dos botões, ↓ vai só pra barra de tempo (slider) e os
  /// números não são navegáveis.
  final Map<int, FocusNode> _bottomNodes = {};
  List<FocusNode> _bottomOrder = [];
  int _bottomSlot = 0;
  FocusNode? _lastBottomNode;
  final _timelineFocusNode = FocusNode(debugLabel: 'player-timeline');

  /// Travessia completa do HUD na TV (Leandro, 24/12/2026):
  /// todo botão alcançável só no controle. ↑ da barra de
  /// baixo sobe pro flutuante visível (Pular abertura /
  /// próximo episódio / aviso de RAM) ou pra barra de cima
  /// (voltar, Cast, engrenagem); ↓ volta pra onde estava.
  /// Antes ↑ caía no atalho de volume e topo/skip eram
  /// inalcançáveis.
  final Map<int, FocusNode> _topNodes = {};
  List<FocusNode> _topOrder = [];
  int _topSlot = 0;
  final _skipFocusNode = FocusNode(debugLabel: 'player-skip');
  final _nextCardFocusNode = FocusNode(debugLabel: 'player-next-card');
  final _ramNoticeFocusNode = FocusNode(debugLabel: 'player-ram-notice');

  /// Diálogo continuar/começar: nós próprios com pedido
  /// explícito de foco. Só `autofocus` não rouba o foco já
  /// preso num botão do HUD atrás do diálogo — na TCL o
  /// Continuar nascia sem destaque e o controle não chegava
  /// nele (Leandro, 25/12/2026).
  final _resumeContinueFocusNode = FocusNode(
    debugLabel: 'player-resume-continue',
  );
  final _resumeRestartFocusNode = FocusNode(
    debugLabel: 'player-resume-restart',
  );
  final Map<int, FocusNode> _errorNodes = {};
  List<FocusNode> _errorOrder = [];
  int _errorSlot = 0;
  FocusNode? _lastErrorNode;
  final _panelScopeNode = FocusScopeNode(debugLabel: 'player-panel');
  FocusNode? _panelOpenerNode;
  bool _ramNoticeDismissed = false;
  bool _ramNoticeAlreadyShown = false;
  bool _spinnerShown = false;
  bool _ramNoticeShown = false;
  Timer? _hudStallTimer;

  /// Busca pendente do controle: alvo acumulado na tela,
  /// executado uma vez só após 700 ms de silêncio (ou OK na
  /// timeline); voltar cancela sem tocar no vídeo.
  Duration? _pendingSeekTarget;
  Timer? _pendingSeekTimer;
  int _seekBurstPress = 0;
  DateTime? _lastSeekPressAt;

  /// Nome do botão focado no HUD da TV, mostrado acima da
  /// barra: muitos ícones sem rótulo deixam a pessoa perdida
  /// (tooltip não existe no controle).
  final Map<FocusNode, String> _hudLabels = {};
  String? _focusedHudLabel;
  bool _tvFocusRecoveryScheduled = false;

  void _watchHudLabel(FocusNode node) {
    node.addListener(() {
      if (!mounted) return;
      if (node.hasPrimaryFocus) {
        final label = _hudLabels[node];
        if (label != null && label != _focusedHudLabel) {
          setState(() => _focusedHudLabel = label);
        }
      }
    });
  }

  FocusNode _nextTopNode([String? label]) {
    final slot = _topSlot++;
    final node = _topNodes.putIfAbsent(slot, () {
      final created = FocusNode(debugLabel: 'player-top-$slot');
      _watchHudLabel(created);
      return created;
    });
    if (label != null) _hudLabels[node] = label;
    _topOrder.add(node);
    return node;
  }

  bool get _skipVisible =>
      appSettings.skipMode == SkipMode.button &&
      _activeSegment != null &&
      _panel == _PlayerPanel.none;

  /// Pouso inicial/recuperação do HUD na TV: sempre o
  /// play/pause, já pintado e nomeado. Voltar pro "último
  /// botão" aqui fazia a navegação nascer oculta — na TCL o
  /// Leandro pausou, não achou foco nenhum e só na terceira
  /// ← a pintura apareceu, como se a travessia passasse por
  /// paradas invisíveis (26/12/2026). Memória de botão vale
  /// só voltando de outra fileira (topo/timeline/painel).
  void _focusPlayPause() {
    _lastBottomNode = _bottomFirstFocusNode;
    final label = _hudLabels[_bottomFirstFocusNode];
    if (label != null && label != _focusedHudLabel && mounted) {
      setState(() => _focusedHudLabel = label);
    }
    _bottomFirstFocusNode.requestFocus();
  }

  void _focusBottomReturn() {
    final last = _lastBottomNode;
    final target =
        (last != null && _bottomOrder.contains(last) && last.context != null)
        ? last
        : _bottomFirstFocusNode;
    // Nome do botão focado na hora, junto da pintura forte:
    // a pessoa se localiza sem caçar o ícone (26/12/2026).
    final label = _hudLabels[target];
    if (label != null && label != _focusedHudLabel && mounted) {
      setState(() => _focusedHudLabel = label);
    }
    target.requestFocus();
  }

  bool _isLiveHudFocus(FocusNode? node) {
    if (node == null || node.context == null) return false;
    if (_bottomOrder.contains(node) || _topOrder.contains(node)) return true;
    if (node == _timelineFocusNode && !widget.item.isLive) return true;
    if (node == _skipFocusNode && _skipVisible) return true;
    if (node == _nextCardFocusNode && _showNextCard) return true;
    if (node == _ramNoticeFocusNode && _ramNoticeShown) return true;
    return false;
  }

  /// Recupera o foco do controle quando ele se perde numa
  /// transição (pergunta continuar fechando, erro que some,
  /// troca/descida de fonte, PlatformView nascendo): o HUD
  /// ficava visível com rótulo velho, sem pintura de foco, e
  /// seta nenhuma chegava em botão (TCL, 26/12/2026).
  void _scheduleTvFocusRecovery() {
    if (_tvFocusRecoveryScheduled ||
        widget.embedded ||
        appSettings.effectiveLayout != LayoutMode.tv) {
      return;
    }
    _tvFocusRecoveryScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tvFocusRecoveryScheduled = false;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final primary = FocusManager.instance.primaryFocus;
      if (_resumePromptAt != null) {
        if (primary != _resumeContinueFocusNode &&
            primary != _resumeRestartFocusNode) {
          _resumeContinueFocusNode.requestFocus();
        }
        return;
      }
      // Painel tem entrada de foco própria (_togglePanel);
      // recuperar aqui com nextFocus pularia o primeiro item.
      if (_panel != _PlayerPanel.none) return;
      if (_error != null) {
        if (!_errorOrder.contains(primary) && !_isLiveHudFocus(primary)) {
          (_lastErrorNode != null && _errorOrder.contains(_lastErrorNode)
                  ? _lastErrorNode!
                  : _errorOrder.firstOrNull)
              ?.requestFocus();
        }
        return;
      }
      if (_controlsVisible) {
        if (_isLiveHudFocus(primary)) {
          final label = _hudLabels[primary];
          if (label != null && label != _focusedHudLabel) {
            setState(() => _focusedHudLabel = label);
          }
        } else {
          // Foco perdido com HUD visível: pousa no play/pause
          // visível, nunca num botão lembrado sem pintura.
          _focusPlayPause();
        }
      } else if (primary != _playerFocusNode) {
        _playerFocusNode.requestFocus();
      }
    });
  }

  /// Rede de segurança do controle: se o foco primário caiu
  /// fora do player (transição/PlatformView), a tecla ainda
  /// chega ao Flutter mas não a nenhum Focus do HUD. Este
  /// handler global só age nesse caso; com foco válido ele
  /// devolve false e a travessia normal manda.
  bool _tvRemoteFallbackKeyHandler(KeyEvent event) {
    if (!mounted ||
        widget.embedded ||
        appSettings.effectiveLayout != LayoutMode.tv ||
        ModalRoute.of(context)?.isCurrent != true ||
        _panel != _PlayerPanel.none ||
        _resumePromptAt != null ||
        _error != null) {
      return false;
    }
    final primary = FocusManager.instance.primaryFocus;
    if (_isLiveHudFocus(primary) || primary == _playerFocusNode) {
      return false;
    }
    final key = event.logicalKey;
    final isBack =
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.browserBack ||
        key == LogicalKeyboardKey.escape;
    if (isBack) {
      if (event is! KeyDownEvent) return true;
      if (_backGuardActive) return true;
      if (!_consumeBackLayer()) Navigator.of(context).maybePop();
      return true;
    }
    final isArrow =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (isArrow && (event is KeyDownEvent || event is KeyRepeatEvent)) {
      if (_controlsVisible) {
        if (event is KeyDownEvent) {
          _poke();
          _focusPlayPause();
        }
      } else if (key == LogicalKeyboardKey.arrowLeft) {
        _queueTvSeek(-1);
        _showControlsAndFocusTimeline();
      } else if (key == LogicalKeyboardKey.arrowRight) {
        _queueTvSeek(1);
        _showControlsAndFocusTimeline();
      } else if (event is KeyDownEvent) {
        _showControlsAndFocusBottom();
      }
      return true;
    }
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.gameButtonA)) {
      if (_controlsVisible) {
        _poke();
        _focusPlayPause();
      } else {
        _playerFocusNode.requestFocus();
        _togglePlayPauseWithFeedback();
      }
      return true;
    }
    return false;
  }

  /// Pintura de foco garantida do HUD na TV: preenchimento
  /// claro forte + borda branca de 2px no formato exato do
  /// botão, desenhada por cima do vídeo. O overlay focado do
  /// IconButton (alfa 0,14) sumia na TCL de longe e o
  /// Leandro não achava onde estava (26/12/2026).
  Widget _hudFocusFrame(FocusNode node, Widget child) {
    if (appSettings.effectiveLayout != LayoutMode.tv) return child;
    return ListenableBuilder(
      listenable: Listenable.merge([node, focusRingKeyboardNotifier]),
      builder: (context, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: node.hasPrimaryFocus && appSettings.showFocusRing
              ? Colors.white.withValues(alpha: 0.38)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
          border: Border.all(
            color: node.hasPrimaryFocus && appSettings.showFocusRing
                ? Colors.white
                : Colors.transparent,
            width: 3,
          ),
        ),
        child: child,
      ),
    );
  }

  /// ↑ da barra de baixo: flutuante visível primeiro, senão o
  /// botão do topo mais próximo na horizontal (fração da
  /// posição na barra).
  void _focusUpFromBottom(int idx) {
    _lastBottomNode = _bottomOrder[idx];
    if (_error != null && _errorOrder.isNotEmpty) {
      (_lastErrorNode != null && _errorOrder.contains(_lastErrorNode)
              ? _lastErrorNode!
              : _errorOrder.first)
          .requestFocus();
    } else if (_ramNoticeShown) {
      _ramNoticeFocusNode.requestFocus();
    } else if (_skipVisible) {
      _skipFocusNode.requestFocus();
    } else if (_showNextCard) {
      _nextCardFocusNode.requestFocus();
    } else if (_topOrder.isNotEmpty) {
      final frac = _bottomOrder.length <= 1
          ? 0.0
          : idx / (_bottomOrder.length - 1);
      final topIdx = (frac * (_topOrder.length - 1)).round();
      _topOrder[topIdx].requestFocus();
    }
  }

  KeyEventResult _onTopBarKey(FocusNode node, KeyEvent event) {
    if (appSettings.effectiveLayout != LayoutMode.tv ||
        _panel != _PlayerPanel.none ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final primary = FocusManager.instance.primaryFocus;
    final idx = primary == null ? -1 : _topOrder.indexOf(primary);
    if (idx < 0) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        if (idx > 0) _topOrder[idx - 1].requestFocus();
      case LogicalKeyboardKey.arrowRight:
        if (idx < _topOrder.length - 1) _topOrder[idx + 1].requestFocus();
      case LogicalKeyboardKey.arrowDown:
        if (_skipVisible) {
          _skipFocusNode.requestFocus();
        } else if (_showNextCard) {
          _nextCardFocusNode.requestFocus();
        } else if (_error != null && _errorOrder.isNotEmpty) {
          _errorOrder.first.requestFocus();
        } else {
          _focusBottomReturn();
        }
      case LogicalKeyboardKey.arrowUp:
        break; // já é a primeira linha
      default:
        return KeyEventResult.ignored;
    }
    _poke();
    return KeyEventResult.handled;
  }

  /// Setas nos flutuantes (skip, próximo episódio, aviso de
  /// RAM): ↓ barra de baixo, ↑ barra de cima, ←/→ ficam.
  KeyEventResult _onFloatingKey(FocusNode node, KeyEvent event) {
    if (appSettings.effectiveLayout != LayoutMode.tv ||
        _panel != _PlayerPanel.none ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        if (_error != null && _errorOrder.isNotEmpty) {
          _errorOrder.first.requestFocus();
        } else {
          _focusBottomReturn();
        }
      case LogicalKeyboardKey.arrowUp:
        if (_topOrder.isNotEmpty) _topOrder.last.requestFocus();
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowRight:
        break;
      default:
        return KeyEventResult.ignored;
    }
    _poke();
    return KeyEventResult.handled;
  }

  FocusNode _nextErrorNode() {
    final slot = _errorSlot++;
    final node = _errorNodes.putIfAbsent(
      slot,
      () => FocusNode(debugLabel: 'player-error-$slot'),
    );
    _errorOrder.add(node);
    return node;
  }

  /// Fileira do erro é linha própria da travessia TV:
  /// topo → flutuante → Tentar/Trocar/Voltar → barra de
  /// baixo. Sem isto a travessia geométrica pulava o meio
  /// (erro → Pular abertura → engrenagem).
  KeyEventResult _onErrorKey(FocusNode node, KeyEvent event) {
    if (appSettings.effectiveLayout != LayoutMode.tv ||
        _panel != _PlayerPanel.none ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final primary = FocusManager.instance.primaryFocus;
    final idx = primary == null ? -1 : _errorOrder.indexOf(primary);
    if (idx < 0) return KeyEventResult.ignored;
    _lastErrorNode = primary;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        if (idx > 0) _errorOrder[idx - 1].requestFocus();
      case LogicalKeyboardKey.arrowRight:
        if (idx < _errorOrder.length - 1) {
          _errorOrder[idx + 1].requestFocus();
        }
      case LogicalKeyboardKey.arrowUp:
        if (_skipVisible) {
          _skipFocusNode.requestFocus();
        } else if (_showNextCard) {
          _nextCardFocusNode.requestFocus();
        } else if (_topOrder.isNotEmpty) {
          _topOrder.last.requestFocus();
        }
      case LogicalKeyboardKey.arrowDown:
        _focusBottomReturn();
      default:
        return KeyEventResult.ignored;
    }
    _poke();
    return KeyEventResult.handled;
  }

  /// Timeline focada na TV: intercepta ANTES do Slider
  /// (HardwareKeyboard), porque o Slider consome ↑/↓ no
  /// modo tradicional e o ↑ nunca voltava pra fileira de
  /// botões. ←/→ busca acumulada, ↑ sai pros botões,
  /// ↓ fica no ponto atual.
  bool _timelineKeyHandler(KeyEvent event) {
    if (appSettings.effectiveLayout != LayoutMode.tv ||
        _panel != _PlayerPanel.none ||
        !_timelineFocusNode.hasPrimaryFocus ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return false;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _queueTvSeek(-1);
      case LogicalKeyboardKey.arrowRight:
        _queueTvSeek(1);
      case LogicalKeyboardKey.arrowUp:
        _focusBottomReturn();
      case LogicalKeyboardKey.arrowDown:
        break;
      case LogicalKeyboardKey.select:
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.gameButtonA:
        if (event is KeyDownEvent) _commitPendingSeek();
      default:
        return false;
    }
    _poke();
    return true;
  }

  FocusNode _nextBottomNode([String? label]) {
    final slot = _bottomSlot++;
    final node = slot == 0
        ? _bottomFirstFocusNode
        : _bottomNodes.putIfAbsent(slot, () {
            final created = FocusNode(debugLabel: 'player-bottom-$slot');
            _watchHudLabel(created);
            return created;
          });
    if (label != null) _hudLabels[node] = label;
    _bottomOrder.add(node);
    return node;
  }

  KeyEventResult _onBottomBarKey(FocusNode node, KeyEvent event) {
    if (appSettings.effectiveLayout != LayoutMode.tv ||
        _panel != _PlayerPanel.none ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final primary = FocusManager.instance.primaryFocus;
    if (primary == _timelineFocusNode) {
      switch (key) {
        case LogicalKeyboardKey.arrowLeft:
          _queueTvSeek(-1);
        case LogicalKeyboardKey.arrowRight:
          _queueTvSeek(1);
        case LogicalKeyboardKey.select:
        case LogicalKeyboardKey.enter:
        case LogicalKeyboardKey.gameButtonA:
          _commitPendingSeek();
        case LogicalKeyboardKey.arrowUp:
          (_lastBottomNode ?? _bottomFirstFocusNode).requestFocus();
        case LogicalKeyboardKey.arrowDown:
          break; // já é a última linha: fica na barra de tempo
        default:
          return KeyEventResult.ignored;
      }
      _poke();
      return KeyEventResult.handled;
    }
    if (primary == null) return KeyEventResult.ignored;
    final idx = _bottomOrder.indexOf(primary);
    if (idx < 0) return KeyEventResult.ignored;
    switch (key) {
      case LogicalKeyboardKey.arrowLeft:
        if (idx > 0) {
          // Registra onde está: sem isto a memória apontava
          // pra botão velho e o retorno de outra fileira
          // pousava em parada que a pessoa não via.
          _lastBottomNode = _bottomOrder[idx - 1];
          _bottomOrder[idx - 1].requestFocus();
        }
      case LogicalKeyboardKey.arrowRight:
        if (idx < _bottomOrder.length - 1) {
          _lastBottomNode = _bottomOrder[idx + 1];
          _bottomOrder[idx + 1].requestFocus();
        }
      case LogicalKeyboardKey.arrowDown:
        if (!widget.item.isLive) {
          _lastBottomNode = primary;
          _timelineFocusNode.requestFocus();
        }
      case LogicalKeyboardKey.arrowUp:
        _focusUpFromBottom(idx);
      default:
        return KeyEventResult.ignored;
    }
    _poke();
    return KeyEventResult.handled;
  }

  final GlobalKey _currentEpisodeKey = GlobalKey();
  final ScrollController _episodesScroll = ScrollController();

  /// Textura do vídeo no máximo no tamanho físico da janela:
  /// renderizar 4K numa janela 1080p (e o Flutter reduzir
  /// depois) é GPU jogada fora a cada frame. Alta mantém a
  /// resolução cheia; Leve reduz mais 25%.
  void _capTextureSize(VideoParams params) {
    if (!mounted) return;
    final dw = params.dw ?? 0;
    final dh = params.dh ?? 0;
    if (dw <= 0 || dh <= 0) return;
    final weakTv = AppSettings.weakDevice;
    if (appSettings.videoQuality == VideoQuality.alta && !weakTv) return;
    final physical = View.of(context).physicalSize;
    if (physical.width <= 0 || physical.height <= 0) return;
    final cap = playerTextureCap(
      videoWidth: dw,
      videoHeight: dh,
      physicalWidth: physical.width,
      physicalHeight: physical.height,
      weakTv: weakTv,
      leve: appSettings.videoQuality == VideoQuality.leve,
      alta: appSettings.videoQuality == VideoQuality.alta,
    );
    final w = cap.width;
    final h = cap.height;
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
    final base = widget.displayTitle ?? widget.item.title;
    final ep = widget.episode;
    if (ep == null) return base;
    final season = ep.season;
    final label = season != null && season > 0
        ? 'T$season E${ep.number}'
        : 'Episódio ${ep.number}';
    return '$base · $label';
  }

  /// Cria o libmpv só quando ele é o motor (ou a reserva).
  void _ensureLibmpv() {
    if (_playerOrNull != null) return;
    _playerOrNull = Player();
    _controllerOrNull = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        // APU (Ryzen 4600G) decodifica na GPU: sem isso o decode
        // cai na CPU e o FPS despenca.
        hwdec: playerHwdecValue(
          appSettings.decoder,
          android: Platform.isAndroid,
          weakTv: AppSettings.weakDevice,
        ),
        enableHardwareAcceleration: true,
        // Escala da textura é só pelo teto de tamanho
        // (_capTextureSize); escalar aqui também reduzia duas
        // vezes no Leve e o Flutter ampliava de volta.
        scale: 1.0,
      ),
    );
    _listen();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nextEpisodeCache = nextEpisodeAfter(widget.episodes, widget.episode);
    _previousEpisodeCache = previousEpisodeBefore(
      widget.episodes,
      widget.episode,
    );
    // Setas do teclado do PC valem mesmo com botão/slider
    // focado: sem isso, o foco da barra consumia ←/→/↑/↓
    // (navegação/slider) e o atalho nunca chegava — espaço
    // funcionava porque ativava o botão focado (Leandro,
    // 18/12/2026). Handler global só pras setas, fora do
    // modo TV (controle navega) e sem painel/pergunta abertos.
    HardwareKeyboard.instance.addHandler(_tvRemoteFallbackKeyHandler);
    HardwareKeyboard.instance.addHandler(_arrowKeyHandler);
    HardwareKeyboard.instance.addHandler(_timelineKeyHandler);
    // HUD já nasce visível: foco visível no Tocar desde a
    // abertura na TV, sem precisar apertar seta pra descobrir
    // onde está (Leandro, 24/12/2026).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          appSettings.effectiveLayout == LayoutMode.tv &&
          _controlsVisible &&
          _error == null &&
          _panel == _PlayerPanel.none &&
          _resumePromptAt == null) {
        _focusPlayPause();
      }
    });
    _watchHudLabel(_bottomFirstFocusNode);
    _watchHudLabel(_timelineFocusNode);
    _hudLabels[_timelineFocusNode] = 'Barra de tempo';
    ramLighterSourceSuggestion.addListener(_onRamSuggestion);
    // TV fraca: capas decodificadas da Home/Detalhe disputam
    // RAM com o vídeo (~1 GB no total). Solta antes de abrir;
    // elas recarregam do cache em disco ao voltar.
    if (AppSettings.weakDevice) {
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
    }
    _source = widget.source;
    _attemptQueue.addAll(
      widget.fallbackSources.where(
        (s) =>
            !s.isP2p &&
            !sameSourceIdentity(s, widget.source) &&
            s.automaticPlayable &&
            !isSourceDead(s) &&
            !sourceHostCoolingDown(s) &&
            !(AppSettings.deviceIsTv && media3LikelyUnsupported(s)),
      ),
    );
    _initialAttemptCount = _attemptQueue.length;
    if (widget.initialSpeed != null) {
      _speed = clampPlayerSpeed(widget.initialSpeed!);
      _speedTouched = true;
    }
    if (widget.initialDownmixStereo != null) {
      _downmixStereo = widget.initialDownmixStereo!;
      _downmixTouched = true;
    }
    unawaited(_loadPlayerPrefs());
    _watchSkipSegmentsFuture(widget.skipSegmentsFuture);
    // Relógio do HUD: sem evento de posição (pausado), a hora
    // ainda anda. 20s é leve e suficiente pra minuto virar.
    _clockTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && _controlsVisible) setState(() {});
    });
    // Chromecast: só celular/tablet Android (na TV quem recebe
    // é ela; no PC não há sender oficial). Sem Play Services,
    // available() volta false e o botão nem aparece.
    if (Platform.isAndroid && !AppSettings.deviceIsTv && !widget.ephemeral) {
      unawaited(
        CastService.instance.available().then((ok) {
          if (mounted && ok) setState(() => _castAvailable = true);
        }),
      );
      _castSub = CastService.instance.states.listen((state) {
        if (!mounted) return;
        final wasConnected = _castState.connected;
        setState(() {
          _castState = state;
          if (state.connected && state.positionMs > 0) {
            _position = Duration(milliseconds: state.positionMs);
          }
          if (state.connected && state.durationMs > 0) {
            _duration = Duration(milliseconds: state.durationMs);
          }
        });
        // Sessão caiu/encerrou: retoma aqui de onde a TV parou.
        if (wasConnected && !state.connected && !state.connecting) {
          _castRecoverArmed = false;
          _castBufferingWatchdog?.cancel();
          _castBufferingWatchdog = null;
          unawaited(_resumeAfterCast());
        }
        _watchCastHealth(state);
      });
    }
    _engine = chooseInternalPlayerEngine(
      mode: appSettings.internalPlayerEngineMode,
      android: Platform.isAndroid,
      tv: AppSettings.deviceIsTv,
      hasSeparateAudio: _source.audioUrl != null,
    );
    if (!_usingMedia3) _ensureLibmpv();
    if (_useNativeTvPlayer) {
      _media3.useNativeActivity();
      _listenNativePlayer();
    }
    _listenMedia3();
    _applyPlayerOrientation();
    unawaited(_initPairedVolume());
    _open();
    // Diagnóstico a cada 2s: overlay opcional + último resumo
    // salvo pro Sobre (hwdec de verdade? fps? frames caindo?).
    // Diagnóstico a cada 2 s fazia 7 chamadas nativas + escrita
    // de preferência disputando com o vídeo; sem overlay ligado,
    // basta uma coleta espaçada pro Sobre.
    _diagTimer = Timer.periodic(
      Duration(
        seconds: appSettings.playbackDiagnostic
            ? (widget.item.isLive ? 5 : 2)
            : 30,
      ),
      (_) => _collectDiagnostic(),
    );
    _stallTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => widget.item.isLive ? _checkLiveStall() : _checkVodStall(),
    );
    _hudStallTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _hudStallTick(),
    );
    if (!widget.item.isLive) {
      _saveTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _save(periodic: true),
      );
    }
    _scheduleHide();
  }

  @override
  void didUpdateWidget(PlayerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.skipSegmentsFuture != oldWidget.skipSegmentsFuture) {
      _futureSegments = const [];
      _allSegmentsCache = null;
      _watchSkipSegmentsFuture(widget.skipSegmentsFuture);
    }
    if (widget.episodes != oldWidget.episodes ||
        widget.episode?.key != oldWidget.episode?.key) {
      _nextEpisodeCache = nextEpisodeAfter(widget.episodes, widget.episode);
      _previousEpisodeCache = previousEpisodeBefore(
        widget.episodes,
        widget.episode,
      );
      _prefetchedNext = false;
      _autoNextFired = false;
    }
    // Zapping de canal reusa ESTE player/PlatformView:
    // trocar a chave da página recriava ExoPlayer+decoder
    // a cada canal (dois vivos por um instante na TCL).
    if (widget.item.isLive && !sameSourceIdentity(widget.source, _source)) {
      _attemptQueue
        ..clear()
        ..addAll(
          widget.fallbackSources.where(
            (s) =>
                s.automaticPlayable &&
                !sameSourceIdentity(s, widget.source) &&
                !isSourceDead(s) &&
                !sourceHostCoolingDown(s) &&
                !(AppSettings.deviceIsTv && media3LikelyUnsupported(s)),
          ),
        );
      _initialAttemptCount = _attemptQueue.length;
      _fallbackLoadTried = false;
      _deadFormatSignatures.clear();
      _deadDecoderSignatures.clear();
      _cleartextDead = false;
      _liveRetries = 0;
      unawaited(
        _switchSource(widget.source, manual: true, saveProgress: false),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Home durante o vídeo: pausa e salva. Sem isto a
      // Surface morre, o áudio segue sem serviço e a volta
      // pode ser áudio com vídeo preto.
      if (_playing || _playWhenReady) {
        _playWhenReady = false;
        unawaited(_enginePause().catchError((_) {}));
      }
      unawaited(_save(report: true));
    } else if (state == AppLifecycleState.resumed) {
      _lastAdvance = DateTime.now();
      _blackVideoLastTick = null;
      if (_media3Diag?.firstFrameRendered != true) {
        _blackVideoAccumulated = Duration.zero;
      }
    }
  }

  void _watchSkipSegmentsFuture(Future<List<SkipSegment>>? future) {
    if (future == null) return;
    unawaited(
      future
          .then((segments) {
            if (mounted) {
              setState(() {
                _futureSegments = segments;
                _allSegmentsCache = null;
              });
            }
          })
          .catchError((_) {
            // Base fora do ar: segue só com capítulos.
          }),
    );
  }

  /// Todos os segmentos valendo agora: capítulos do arquivo +
  /// base externa (parâmetro e futuro). Trailer/live: nenhum.
  List<SkipSegment> get _allSegments {
    if (widget.ephemeral || widget.item.isLive) return const [];
    return _allSegmentsCache ??= mergeSkipSegments(_segments, [
      ...widget.skipSegments,
      ..._futureSegments,
    ]);
  }

  /// Velocidade/downmix do último uso neste perfil. Parâmetro
  /// explícito do main vence; mudança manual antes da leitura
  /// terminar também (flags _*Touched).
  Future<void> _loadPlayerPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      var changed = false;
      if (!_speedTouched) {
        final saved = p.getDouble('${appSettings.keyPrefix}player_speed');
        if (saved != null) {
          _speed = clampPlayerSpeed(saved);
          changed = true;
        }
      }
      if (!_downmixTouched) {
        final saved = p.getBool(
          '${appSettings.keyPrefix}player_downmix_stereo',
        );
        if (saved != null) {
          _downmixStereo = saved;
          changed = true;
        }
      }
      if (!_normalizeTouched) {
        // Mesma chave das Configurações (0.1.4): um interruptor só.
        _normalizeVolume = appSettings.volumeNormalization;
        changed = true;
      }
      if (!_aspectTouched) {
        // Escolha desta mídia vence; sem ela, padrão do perfil.
        final media = p.getString(playerAspectKeyFor(widget.item));
        final profile = p.getString(
          '${appSettings.keyPrefix}player_aspect_mode',
        );
        final zoomMedia = p.getDouble(
          '${playerAspectKeyFor(widget.item)}_zoom',
        );
        final zoomProfile = p.getDouble(
          '${appSettings.keyPrefix}player_aspect_zoom',
        );
        _aspectMode = PlayerAspectMode.fromName(media ?? profile);
        _aspectZoom = clampPlayerZoom(zoomMedia ?? zoomProfile ?? 1.0);
        changed = true;
      }
      if (changed && mounted) {
        setState(() {});
        _applySpeed();
        _applyDownmix();
        _applyNormalize();
      }
    } catch (_) {
      // Sem prefs: 1x e canais automáticos, como sempre foi.
    }
  }

  void _applySpeed() {
    _guard(() => _engineSetRate(_speed));
    _setMpvProperty('speed', _speed.toStringAsFixed(2));
  }

  void _setSpeed(double speed, {bool persist = true}) {
    final next = clampPlayerSpeed(speed);
    _speedTouched = true;
    if (next != _speed) setState(() => _speed = next);
    _applySpeed();
    // Arrastar o slider chama sem persistir (só no fim do
    // arrasto): gravar preferência a cada tick é desperdício.
    if (persist) {
      widget.onSpeedChanged?.call(next);
      unawaited(
        SharedPreferences.getInstance().then(
          (p) => p.setDouble('${appSettings.keyPrefix}player_speed', next),
        ),
      );
    }
    _poke();
  }

  void _applyDownmix() {
    _setMpvProperty('audio-channels', _downmixStereo ? 'stereo' : 'auto');
  }

  void _setDownmix(bool downmix) {
    _downmixTouched = true;
    if (downmix != _downmixStereo) setState(() => _downmixStereo = downmix);
    _applyDownmix();
    widget.onDownmixChanged?.call(downmix);
    unawaited(
      SharedPreferences.getInstance().then(
        (p) =>
            p.setBool('${appSettings.keyPrefix}player_downmix_stereo', downmix),
      ),
    );
    _poke();
  }

  void _applyNormalize() {
    _setMpvProperty(
      'af',
      playerNormalizeAf(
        enabled: _normalizeVolume,
        economicMode: appSettings.performanceMode,
        weakTv: AppSettings.weakDevice,
      ),
    );
  }

  void _setNormalize(bool normalize) {
    _normalizeTouched = true;
    if (normalize != _normalizeVolume) {
      setState(() => _normalizeVolume = normalize);
    }
    _applyNormalize();
    appSettings.setVolumeNormalization(normalize);
    _poke();
  }

  /// Troca o formato de tela: vale na hora, vira padrão do
  /// perfil E escolha desta mídia (reabrir o título mantém).
  void _setAspectMode(PlayerAspectMode mode) {
    _aspectTouched = true;
    if (mode != _aspectMode) setState(() => _aspectMode = mode);
    final prefix = appSettings.keyPrefix;
    final mediaKey = playerAspectKeyFor(widget.item);
    unawaited(
      SharedPreferences.getInstance().then((p) async {
        await p.setString('${prefix}player_aspect_mode', mode.name);
        await p.setString(mediaKey, mode.name);
      }),
    );
    _applyAspectToMedia3();
    _showFeedbackWidget(
      PlayerAspectModeIcon(mode: mode, size: 40, color: Colors.white),
      'Formato: ${mode.label}',
    );
    _poke();
  }

  void _setAspectZoom(double zoom, {bool persist = true}) {
    _aspectTouched = true;
    final next = clampPlayerZoom(zoom);
    if (next != _aspectZoom) setState(() => _aspectZoom = next);
    _applyAspectToMedia3();
    if (persist) {
      final prefix = appSettings.keyPrefix;
      final mediaKey = playerAspectKeyFor(widget.item);
      unawaited(
        SharedPreferences.getInstance().then((p) async {
          await p.setDouble('${prefix}player_aspect_zoom', next);
          await p.setDouble('${mediaKey}_zoom', next);
        }),
      );
    }
    _poke();
  }

  Duration get _engineDuration =>
      _usingMedia3 ? _duration : _player.state.duration;
  Duration get _enginePosition =>
      _usingMedia3 ? _position : _player.state.position;

  Future<void> _engineSeek(Duration target) =>
      _usingMedia3 ? _media3.seek(target) : _player.seek(target);
  Future<void> _enginePlay() {
    _playWhenReady = true;
    return _usingMedia3 ? _media3.play() : _player.play();
  }

  Future<void> _enginePause() {
    _playWhenReady = false;
    return _usingMedia3 ? _media3.pause() : _player.pause();
  }

  Future<void> _enginePlayOrPause() {
    _playWhenReady = !_playWhenReady;
    return _usingMedia3 ? _media3.playOrPause() : _player.playOrPause();
  }

  Future<void> _engineStop() => _usingMedia3 ? _media3.stop() : _player.stop();
  Future<void> _engineSetVolume(double v) =>
      _usingMedia3 ? _media3.setVolume(v) : _player.setVolume(v);
  Future<void> _engineSetRate(double v) =>
      _usingMedia3 ? _media3.setRate(v) : _player.setRate(v);
  Future<void> _engineSetAudioTrack(AudioTrack track) => _usingMedia3
      ? _media3.setAudioTrack(track.id)
      : _player.setAudioTrack(track);
  Future<void> _engineSetSubtitleTrack(SubtitleTrack track) => _usingMedia3
      ? _media3.setSubtitleTrack(track.id)
      : _player.setSubtitleTrack(track);
  Future<void> _engineSetVideoTrack(VideoTrack track) => _usingMedia3
      ? _media3.setVideoTrack(track.id)
      : _player.setVideoTrack(track);

  void _applyAspectToMedia3() {
    if (!_usingMedia3) return;
    unawaited(
      _media3.setResizeMode(_aspectMode.name, _aspectZoom).catchError((_) {}),
    );
  }

  /// Media3 falhou nesta fonte: libmpv de reserva na mesma
  /// fonte, posição e faixas escolhidas. Uma vez por fonte —
  /// se o libmpv também falhar, o fallback de fontes assume.
  ///
  /// Na TV a reserva é RECUSADA (modelo SmartTube, um motor
  /// só): lá o libmpv é `mediacodec-copy`, o caminho que
  /// congelou a 0.1.12 e reiniciou a TCL ao sair. Quem chama
  /// segue pro fallback de fontes (outra fonte/qualidade na
  /// mesma posição) ou pra tela de erro honesta com Trocar de
  /// fonte. O motivo fica registrado pro diagnóstico.
  /// Log do motor sem duplicar em sequência: erro repetido
  /// (decoder/contêiner) enchia o diagnóstico com a mesma
  /// linha e escondia a causa (análise 25/12/2026).
  void _logEngine(String raw) {
    final line = sanitizePlayerLog(raw);
    if (_engineLog.isNotEmpty && _engineLog.last == line) return;
    _engineLog.add(line);
    if (_engineLog.length > 30) _engineLog.removeAt(0);
  }

  Future<bool> _fallbackToLibmpv(Object error, {Duration? resumeAt}) async {
    if (!_usingMedia3 || _media3FallbackTried || !mounted) return false;
    if (!media3FallbackToLibmpvAllowed(
      tv: AppSettings.deviceIsTv,
      tweaks: currentTvPlayerAdvancedTweaks(),
    )) {
      _fallbackRefusedReason = media3TvFallbackRefusedReason(error);
      _logEngine('[media3] $_fallbackRefusedReason');
      if (_engineLog.length > 30) _engineLog.removeAt(0);
      _saveEngineLogDiagnostic('Reserva libmpv recusada na TV');
      unawaited(_collectDiagnostic(force: true));
      return false;
    }
    _media3FallbackTried = true;
    final at = fallbackResumePosition(
      explicit: resumeAt,
      position: _position,
      lastPosition: _lastPosition,
      errorResumeAt: _errorResumeAt ?? _continuationAt,
    );
    _fallbackTrackPreference = PlayerTrackPreference(
      audioLanguage: _selected.audio.language,
      audioTitle: _selected.audio.title,
      subtitleLanguage: _selected.subtitle.language,
      subtitleTitle: _selected.subtitle.title,
      subtitlesOff: _selected.subtitle.id == 'no',
    );
    _logEngine('[media3] $error — reserva libmpv');
    if (_engineLog.length > 30) _engineLog.removeAt(0);
    try {
      await _media3.stop();
    } catch (_) {}
    if (!mounted) return true;
    _ensureLibmpv();
    setState(() {
      _engine = InternalPlayerEngine.libmpv;
      _error = null;
      _buffering = true;
      _opened = false;
      _attemptNotice = 'Media3 não abriu esta fonte — tentando libmpv…';
      _controlsVisible = true;
    });
    await _open(resumeAt: widget.item.isLive ? null : at, continuation: true);
    return true;
  }

  /// Saídas e escolhas da tela nativa da TV. Voltar lá sai do
  /// player salvando a posição; Fontes abre o painel daqui;
  /// erro só sai da frente — quem degrada (outra fonte ou tela
  /// honesta) é o fluxo de estado que já existia.
  void _listenNativePlayer() {
    _subs.addAll([
      _media3.nativeExits.listen((exit) {
        if (!mounted) return;
        if (exit.position > Duration.zero) _position = exit.position;
        if (exit.duration > Duration.zero) _duration = exit.duration;
        switch (exit.action) {
          case 'exit':
            unawaited(_save(report: true));
            Navigator.of(context).pop();
          case 'sources':
            unawaited(_save(report: true));
            if (widget.sourcesPanelBuilder != null) {
              _togglePanel(_PlayerPanel.sources);
            }
          default:
            // error: o estado com erro já disparou o fallback.
            break;
        }
      }),
      _media3.nativeTrackChoices.listen((choice) {
        if (!mounted) return;
        if (choice.isAudio) {
          _notifyTracksChosen(
            audioLanguage: choice.language,
            audioTitle: choice.label,
          );
        } else {
          _notifyTracksChosen(
            subtitleLanguage: choice.language,
            subtitleTitle: choice.label,
            subtitlesOff: choice.off,
          );
        }
      }),
    ]);
  }

  void _listenMedia3() {
    _subs.add(
      _media3.states.listen((state) {
        if (!mounted || !_usingMedia3) return;
        final gen = _openGeneration;
        final wasCompleted = state.completed;
        final wasPlaying = _playing;
        _media3Diag = state;
        // Sem rebuild com HUD escondido: o ticker nativo chega
        // 2-4x/s e reconstruir a árvore inteira do player com
        // composição híbrida (raster+platform na mesma thread)
        // congestionava a TCL. Campos sempre atuais; setState
        // só quando algo visível muda ou há painel/card aberto.
        final visibleChange =
            state.playing != _playing ||
            state.buffering != _buffering ||
            state.completed ||
            state.error != null ||
            (state.duration > Duration.zero && state.duration != _duration) ||
            state.tracks.audio.length != _tracks.audio.length ||
            state.tracks.subtitle.length != _tracks.subtitle.length ||
            state.tracks.video.length != _tracks.video.length ||
            state.selected.audio.id != _selected.audio.id ||
            state.selected.subtitle.id != _selected.subtitle.id ||
            state.selected.video.id != _selected.video.id;
        void apply() {
          _playing = state.playing;
          _playWhenReady = state.playWhenReady;
          _buffering = state.buffering;
          _position = state.position;
          if (state.duration > Duration.zero) _duration = state.duration;
          _buffer = state.buffered;
          if (!_pairedVolume) _volume = state.volume;
          _videoWidth = state.videoWidth ?? _videoWidth;
          _videoHeight = state.videoHeight ?? _videoHeight;
          if (state.tracks.audio.isNotEmpty ||
              state.tracks.subtitle.isNotEmpty ||
              state.tracks.video.length > 1) {
            _tracks = state.tracks;
            _selected = state.selected;
          }
        }

        if (visibleChange ||
            _controlsVisible ||
            _panel != _PlayerPanel.none ||
            _showNextCard ||
            (appSettings.skipMode == SkipMode.button &&
                _activeSegment != null)) {
          setState(apply);
        } else {
          apply();
        }
        // Abertura lenta: o timer inicial de esconder vencia
        // ainda em buffering/pausa e nunca reagendava — HUD
        // ficava pra sempre sobre o vídeo tocando.
        if (!wasPlaying &&
            _playing &&
            _controlsVisible &&
            _panel == _PlayerPanel.none) {
          _scheduleHide();
        }
        _scheduleTvFocusRecovery();
        if (_opened &&
            _error == null &&
            state.position < _lastPosition - const Duration(seconds: 2)) {
          // Voltou no vídeo: âncora e vigia partem daqui.
          _lastPosition = state.position;
          _continuationAt = state.position;
          _errorResumeAt = null;
          _lastAdvance = DateTime.now();
        }
        if (state.position > _lastPosition) {
          _lastPosition = state.position;
          _continuationAt = state.position;
          _lastAdvance = DateTime.now();
          if (_opened) _liveRetries = 0;
        }
        if (!_playbackProven &&
            (state.firstFrameRendered ||
                state.position >
                    _proofBasePosition + const Duration(seconds: 1))) {
          _playbackProven = true;
          _errorResumeAt = null;
          _watchdog?.cancel();
          _blackVideoAccumulated = Duration.zero;
          _blackVideoLastTick = null;
        }
        _maybeWatched();
        _maybePrefetchNext();
        _maybeAutoNext();
        if (_useNativeTvPlayer) {
          // HUD do Flutter está atrás da tela nativa: botão
          // Pular (modo botão) e aviso de tentativa vão pra lá.
          final seg = appSettings.skipMode == SkipMode.button
              ? _activeSegment
              : null;
          final key = seg == null ? null : '${seg.kind.name}:${seg.start}';
          if (key != _nativeSkipKey) {
            _nativeSkipKey = key;
            unawaited(
              _media3
                  .setNativeSkip(seg?.end, seg?.kind.skipLabel)
                  .catchError((_) {}),
            );
          }
          if (_attemptNotice != _nativeNoticeSent) {
            _nativeNoticeSent = _attemptNotice;
            unawaited(_media3.nativeNotice(_attemptNotice).catchError((_) {}));
          }
        }
        if (appSettings.skipMode == SkipMode.auto) {
          final seg = _activeSegment;
          final key = seg == null ? null : '${seg.kind.name}:${seg.start}';
          if (seg != null && key != null && !_autoSkipped.contains(key)) {
            _autoSkipped.add(key);
            _guard(() => _engineSeek(seg.end));
          }
        }
        // Vídeo preto com áudio não é sucesso: _opened nasce
        // no comando play, então sem esta vigia a fonte
        // tocava o filme inteiro sem imagem e sem erro.
        // Tempo ACUMULADO tocando: buffering/pausa não zera,
        // senão oscilação de playing adiava a falha pra
        // sempre. VOD espera vídeo mesmo se a faixa foi
        // deselecionada; rádio/live sem vídeo é exceção.
        if (state.firstFrameRendered) {
          _blackVideoAccumulated = Duration.zero;
          _blackVideoLastTick = null;
        } else if (_opened && _error == null && !_switchingSource) {
          final now = DateTime.now();
          if (state.playing) {
            final last = _blackVideoLastTick;
            if (last != null) {
              _blackVideoAccumulated += now.difference(last);
            }
            _blackVideoLastTick = now;
          } else {
            _blackVideoLastTick = null;
          }
          if (!_handlingFailure &&
              blackVideoFailure(
                playing: state.playing,
                firstFrameRendered: state.firstFrameRendered,
                hasVideoTrack: state.hasVideoTrack,
                expectedVideo: !widget.item.isLive,
                playingFor: _blackVideoAccumulated,
              )) {
            _blackVideoAccumulated = Duration.zero;
            _blackVideoLastTick = null;
            final at = _resumePosition;
            final failure = Media3PlaybackException(
              'video-preto',
              'áudio tocando sem frame de vídeo '
                  '(${state.selectedVideoReport ?? 'faixa?'} · '
                  '${state.surfaceReport ?? 'superfície?'})',
            );
            unawaited(() async {
              if (await _handleSourceFailure(
                resumeAt: at,
                error: failure,
                generation: gen,
              )) {
                return;
              }
              if (!mounted || _error != null || gen != _openGeneration) {
                return;
              }
              _errorResumeAt = at;
              _saveEngineLogDiagnostic('Vídeo preto: $failure');
              setState(() {
                _error =
                    'Esta fonte tocou o áudio sem mostrar o vídeo.\n'
                    'vídeo preto (sem primeiro frame)';
                _opened = false;
                _buffering = false;
                _attemptNotice = null;
              });
              unawaited(_engineStop().catchError((_) {}));
            }());
            return;
          }
        }
        final error = state.error;
        if (error != null &&
            _error == null &&
            !_handlingFailure &&
            !_switchingSource) {
          if (widget.item.isLive && _opened) {
            _reconnectLive(
              immediateNext: media3NetworkOrHttpFailure(error),
              error: error,
            );
            return;
          }
          final at = _resumePosition;
          unawaited(() async {
            if (await _fallbackToLibmpv(error, resumeAt: at)) return;
            if (await _handleSourceFailure(
              resumeAt: at,
              error: error,
              generation: gen,
            )) {
              return;
            }
            if (!mounted || _error != null) return;
            _errorResumeAt = at;
            _saveEngineLogDiagnostic('Erro Media3: $error');
            setState(() {
              _error = _friendlyError(error);
              _opened = false;
              _buffering = false;
              _attemptNotice = null;
            });
          }());
          return;
        }
        if (wasCompleted && _opened && !_switchingSource && !_handlingFailure) {
          if (widget.item.isLive) {
            _reconnectLive();
            return;
          }
          if (appSettings.nextEpisodeAutoplay &&
              _nextEpisode != null &&
              !completedPrematurely(position: _position, duration: _duration)) {
            if (!_autoNextFired) {
              _autoNextFired = true;
              _chooseEpisode(_nextEpisode!);
            }
            return;
          }
          if (!widget.ephemeral &&
              _error == null &&
              completedPrematurely(position: _position, duration: _duration)) {
            final at = _resumePosition;
            unawaited(() async {
              if (await _handleSourceFailure(resumeAt: at)) return;
              if (!mounted || _error != null) return;
              setState(() {
                _errorResumeAt = at;
                _error =
                    'O sinal desta fonte caiu no meio.\n'
                    'stream terminou antes do fim';
                _opened = false;
                _buffering = false;
                _attemptNotice = null;
              });
            }());
          }
        }
      }),
    );
  }

  void _listen() {
    _subs.addAll([
      _player.stream.playing.listen((v) {
        if (!mounted) return;
        final wasPlaying = _playing;
        setState(() => _playing = v);
        if (!wasPlaying &&
            v &&
            _controlsVisible &&
            _panel == _PlayerPanel.none) {
          _scheduleHide();
        }
        _scheduleTvFocusRecovery();
      }),
      _player.stream.buffering.listen((v) {
        if (mounted) setState(() => _buffering = v);
      }),
      _player.stream.position.listen((v) {
        if (!mounted) return;
        _position = v;
        if (_opened &&
            _error == null &&
            v < _lastPosition - const Duration(seconds: 2)) {
          // Voltou no vídeo: âncora e vigia partem daqui.
          _lastPosition = v;
          _continuationAt = v;
          _errorResumeAt = null;
          _lastAdvance = DateTime.now();
        }
        if (v > _lastPosition) {
          _lastPosition = v;
          _continuationAt = v;
          _lastAdvance = DateTime.now();
          if (_opened) _liveRetries = 0;
        }
        if (!_playbackProven &&
            v > _proofBasePosition + const Duration(seconds: 1)) {
          _playbackProven = true;
          _errorResumeAt = null;
          _watchdog?.cancel();
        }
        // setState no máximo 4x/s: posição chega em rajada e
        // reconstruir o HUD inteiro a cada evento rouba frame
        // do vídeo embutido. O campo fica sempre atual.
        final now = DateTime.now();
        if (now.difference(_lastHudUpdate).inMilliseconds >= 250 &&
            playerHudNeedsRebuild(
              controlsVisible: _controlsVisible,
              panelOpen: _panel != _PlayerPanel.none,
              nextCardVisible: _showNextCard,
              skipButtonVisible:
                  appSettings.skipMode == SkipMode.button &&
                  _activeSegment != null,
              feedbackVisible: _feedback != null,
            )) {
          _lastHudUpdate = now;
          setState(() {});
        }
        _maybeWatched();
        _maybePrefetchNext();
        _maybeAutoNext();
        // Pular automático: capítulo de abertura/encerramento é
        // pulado sozinho, uma vez por segmento.
        if (appSettings.skipMode == SkipMode.auto) {
          final seg = _activeSegment;
          final key = seg == null ? null : '${seg.kind.name}:${seg.start}';
          if (seg != null && key != null && !_autoSkipped.contains(key)) {
            _autoSkipped.add(key);
            _guard(() => _engineSeek(seg.end));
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
      _player.stream.videoParams.listen((params) {
        _videoWidth = params.w;
        _videoHeight = params.h;
        if ((params.w ?? 0) > 0 && (params.h ?? 0) > 0) {
          _playbackProven = true;
          _errorResumeAt = null;
          _watchdog?.cancel();
        }
        _capTextureSize(params);
      }),
      _player.stream.volume.listen((v) {
        if (mounted && !_pairedVolume) setState(() => _volume = v);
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
        if (libmpvSurfaceFailed(text)) _libmpvHwdecDead = true;
        _logEngine('[${log.prefix}] $text');
      }, onError: (_) {}),
      _player.stream.error.listen((e) {
        // Erro de stream nunca derruba o app: live reconecta;
        // VOD desce pra próxima fonte da hierarquia sozinho
        // (também em queda no meio, Leandro 19/12/2026); sem
        // alternativa, tela amigável com a posição preservada.
        if (!mounted || _error != null || _handlingFailure) return;
        if (widget.item.isLive && _opened) {
          _reconnectLive();
          return;
        }
        final at = _resumePosition;
        // hwdec sem surface: mesma fonte uma vez em CPU antes
        // de desistir dela (trocar de fonte repetia o erro).
        if (_libmpvHwdecDead && !_cpuRetryTried && !widget.item.isLive) {
          _cpuRetryTried = true;
          setState(() {
            _attemptNotice = 'Decoder de hardware falhou — tentando CPU…';
            _buffering = true;
            _controlsVisible = true;
          });
          unawaited(_open(resumeAt: at, continuation: true));
          return;
        }
        unawaited(() async {
          if (await _handleSourceFailure(resumeAt: at)) return;
          if (!mounted || _error != null) return;
          _errorResumeAt = at;
          if (_opened) {
            unawaited(_engineStop().catchError((_) {}));
          }
          _saveEngineLogDiagnostic('Erro de reprodução: $e');
          setState(() {
            _error = _friendlyError(e);
            _opened = false;
            _buffering = false;
            _attemptNotice = null;
          });
        }());
      }, onError: (_) {}),
      _player.stream.completed.listen((done) {
        if (!done || !mounted || !_opened) return;
        // Live "terminar" = stream caiu (Pluto troca de anúncio/
        // sessão): reconecta em vez de fechar/congelar.
        if (widget.item.isLive) {
          _reconnectLive();
          return;
        }
        // VOD terminando muito antes do fim = sinal caiu:
        // tenta a próxima fonte mantendo a posição.
        if (appSettings.nextEpisodeAutoplay &&
            _nextEpisode != null &&
            !completedPrematurely(position: _position, duration: _duration)) {
          if (!_autoNextFired) {
            _autoNextFired = true;
            _chooseEpisode(_nextEpisode!);
          }
          return;
        }
        if (!widget.ephemeral &&
            _error == null &&
            completedPrematurely(position: _position, duration: _duration)) {
          final at = _resumePosition;
          unawaited(() async {
            if (await _handleSourceFailure(resumeAt: at)) return;
            if (!mounted || _error != null) return;
            setState(() {
              _errorResumeAt = at;
              _error =
                  'O sinal desta fonte caiu no meio.\n'
                  'stream terminou antes do fim';
              _opened = false;
              _buffering = false;
              _attemptNotice = null;
            });
          }());
        }
      }, onError: (_) {}),
    ]);
  }

  // Flags separadas: áudio e legenda chegam em listas (e
  // momentos) diferentes — flag única fazia a primeira lista
  // consumir a vez da outra, que nunca era selecionada.
  bool _audioPreferredApplied = false;
  bool _subtitlePreferredApplied = false;

  /// Seleção de faixas pela prioridade: primeiro o lembrado
  /// desta série (trackPreference, por título/idioma), depois
  /// primário, secundário, senão a primeira. Uma vez por tipo
  /// de faixa — depois quem manda é a escolha manual do usuário.
  void _applyPreferredTracks(Tracks tracks) {
    // Live: NÃO trocar faixa automaticamente. Áudio demuxado
    // (Pluto: cada variante tem seu áudio) + setAudioTrack
    // cedo recarrega o demuxer e a sessão compartilhada cai
    // (401/fatal medido na VM); alang no tuning já escolhe o
    // idioma certo sem recarregar. Painel manual continua.
    if (widget.item.isLive) return;
    final remembered = _fallbackTrackPreference ?? widget.trackPreference;
    if (!_audioPreferredApplied && tracks.audio.isNotEmpty) {
      _audioPreferredApplied = true;
      var ai = remembered == null
          ? -1
          : pickPreferredTrackIndex(
              [
                for (final t in tracks.audio)
                  (language: t.language, title: t.title),
              ],
              language: remembered.audioLanguage,
              title: remembered.audioTitle,
            );
      if (ai < 0) {
        ai =
            pickTrackIndexOrNull(
              [for (final t in tracks.audio) t.language],
              appSettings.audioPrimary,
              appSettings.audioSecondary,
            ) ??
            -1;
        // Sem casamento de idioma, não força a primeira se
        // já há seleção válida: trocar faixa cedo pode
        // derrubar decoder em fonte frágil.
        if (ai < 0 &&
            (_selected.audio.id == 'auto' ||
                _selected.audio.id == 'no' ||
                _selected.audio.id.isEmpty)) {
          ai = 0;
        }
      }
      if (ai >= 0) {
        _guard(() => _engineSetAudioTrack(tracks.audio[ai]));
      }
    }
    // Legenda externa da fonte ainda entrando: espera ela ser
    // adicionada pra preferência poder escolhê-la também.
    final waitingExternal =
        _source.externalSubtitles.isNotEmpty && !_externalSubsAdded;
    if (!_subtitlePreferredApplied &&
        tracks.subtitle.isNotEmpty &&
        !waitingExternal) {
      _subtitlePreferredApplied = true;
      if (remembered?.subtitlesOff == true) {
        // Desligou de propósito da última vez: respeita.
        _guard(() => _engineSetSubtitleTrack(SubtitleTrack.no()));
        return;
      }
      var si = remembered == null
          ? -1
          : pickPreferredTrackIndex(
              [
                for (final t in tracks.subtitle)
                  (language: t.language, title: t.title),
              ],
              language: remembered.subtitleLanguage,
              title: remembered.subtitleTitle,
            );
      if (si < 0 &&
          (appSettings.subPrimary != null ||
              appSettings.subSecondary != null)) {
        si =
            pickTrackIndexOrNull(
              [for (final t in tracks.subtitle) t.language],
              appSettings.subPrimary,
              appSettings.subSecondary,
            ) ??
            -1;
      }
      if (si >= 0) {
        _guard(() => _engineSetSubtitleTrack(tracks.subtitle[si]));
      }
    }
  }

  /// Escolha manual de faixa: avisa o main pra lembrar por
  /// série. O outro lado (áudio × legenda) vai como está —
  /// do lembrado ou da faixa selecionada agora.
  void _notifyTracksChosen({
    String? audioLanguage,
    String? audioTitle,
    String? subtitleLanguage,
    String? subtitleTitle,
    bool? subtitlesOff,
  }) {
    final callback = widget.onTracksChosen;
    if (callback == null) return;
    final base = widget.trackPreference ?? const PlayerTrackPreference();
    callback(
      PlayerTrackPreference(
        audioLanguage:
            audioLanguage ?? base.audioLanguage ?? _selected.audio.language,
        audioTitle: audioTitle ?? base.audioTitle ?? _selected.audio.title,
        subtitleLanguage:
            subtitleLanguage ??
            base.subtitleLanguage ??
            _selected.subtitle.language,
        subtitleTitle:
            subtitleTitle ?? base.subtitleTitle ?? _selected.subtitle.title,
        subtitlesOff: subtitlesOff ?? base.subtitlesOff,
      ),
    );
  }

  /// Erro do motor traduzido pra gente: o detalhe técnico fica
  /// pequeno embaixo, a mensagem principal é amigável.
  String _friendlyError(Object e) {
    final raw = '$e';
    final lower = raw.toLowerCase();
    String msg;
    if (media3CleartextBlocked(e)) {
      msg =
          'Esta fonte é HTTP sem criptografia e o Android '
          'barrou a conexão. Fontes HTTP já foram puladas — '
          'troque de fonte, de preferência uma HTTPS.';
    } else if (media3ContainerUnsupported(e)) {
      msg =
          'Formato não suportado pelo player da TV nesta fonte. '
          'Troque de fonte ou de qualidade — fontes do mesmo '
          'formato já foram puladas sem repetir a tentativa.';
    } else if (lower.contains('403') || lower.contains('401')) {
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
    // Na TV não há reserva libmpv (congela/reinicia a fraca):
    // a saída honesta é outra fonte ou qualidade menor, na
    // mesma posição — a tela de erro já traz Trocar de fonte.
    if (_usingMedia3 && AppSettings.deviceIsTv) {
      msg =
          '$msg Na TV o player não troca pro motor de reserva '
          '(ele congela aparelho fraco); tente outra fonte ou '
          'uma qualidade menor — a posição fica guardada.';
    }
    return '$msg\n${sanitizePlayerLog(raw)}';
  }

  Future<void> _open({Duration? resumeAt, bool continuation = false}) async {
    // Nova geração: qualquer _open anterior ainda esperando um
    // await vira obsoleto e não mexe mais no estado.
    final gen = ++_openGeneration;
    bool stale() => gen != _openGeneration || !mounted;
    var url = _source.url;
    if ((url == null || url.isEmpty) && _source.isP2p) {
      final resolver = widget.torrentResolver;
      if (resolver == null) {
        if (await _handleSourceFailure(resumeAt: resumeAt)) return;
        if (mounted) {
          setState(() {
            _error =
                'Fonte P2P indisponível neste perfil/aparelho. '
                'Confira Configurações → Torrent/P2P.';
            _opened = false;
            _buffering = false;
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _error = null;
          _buffering = true;
          _opened = false;
          _attemptNotice = 'Preparando fonte P2P…';
          _controlsVisible = true;
        });
      }
      try {
        final resolution = await resolver(_source, (message) {
          if (!stale() && mounted) {
            setState(() => _attemptNotice = message);
          }
        });
        if (stale()) {
          await resolution.dispose?.call();
          return;
        }
        final previous = _torrentResolution;
        _torrentResolution = resolution;
        _source = resolution.source;
        url = _source.url;
        unawaited(previous?.dispose?.call() ?? Future.value());
      } catch (e) {
        if (stale()) return;
        if (await _handleSourceFailure(resumeAt: resumeAt)) return;
        if (mounted) {
          setState(() {
            _error = e is TorrentException
                ? e.message
                : 'Não consegui preparar esta fonte P2P.';
            _opened = false;
            _buffering = false;
            _attemptNotice = null;
          });
        }
        return;
      }
    }
    if (url == null || url.isEmpty) {
      if (await _handleSourceFailure(resumeAt: resumeAt)) return;
      if (mounted) {
        setState(() {
          _error = 'Esta fonte não tem endereço de vídeo.';
          _opened = false;
          _buffering = false;
        });
      }
      return;
    }
    if (resumeAt != null) {
      _errorResumeAt = resumeAt;
      _continuationAt = resumeAt;
    }
    // Vigia de travamento parte do relógio zerado, mas a
    // posição conhecida NÃO zera: ela é a âncora que a
    // próxima troca usa se esta fonte engasgar antes de
    // provar reprodução.
    _lastPosition = resumeAt ?? _continuationAt;
    _lastAdvance = DateTime.now();
    _playbackProven = false;
    _proofBasePosition = resumeAt ?? Duration.zero;
    _blackVideoAccumulated = Duration.zero;
    _blackVideoLastTick = null;
    _externalSubsAdded = false;
    // Arquivo novo derruba legendas externas adicionadas antes.
    _addedExtSubUrls.clear();
    _selectedExtSubUrl = null;
    // Arquivo novo = seleção de faixas nova: preferência reaplica
    // (retry/reconexão também, não só troca de fonte).
    _audioPreferredApplied = false;
    _subtitlePreferredApplied = false;
    if (mounted) {
      setState(() {
        _error = null;
        _buffering = true;
        _opened = false;
      });
    }
    // Watchdog: se nada tocou, erro amigável em vez de spinner
    // eterno. Live ganha mais tempo: HLS com áudio demuxado
    // (Pluto) leva 10-20s até o primeiro frame mesmo saudável
    // (medido na VM com a lista real) — matar aos 25s e
    // reconectar na mesma sessão só piorava. Só a geração
    // dele pode disparar.
    final watchdogSecs = widget.item.isLive ? 60 : 25;
    void armWatchdog() {
      _watchdog?.cancel();
      _watchdog = Timer(Duration(seconds: watchdogSecs), () async {
        if (gen != _openGeneration || !mounted) return;
        if (_playbackProven || _error != null) return;
        // Pergunta de retomada aberta: a pessoa está decidindo,
        // não é fonte travada. Reagenda em vez de trocar de
        // fonte atrás da pergunta.
        if (_resumePromptAt != null) {
          armWatchdog();
          return;
        }
        _saveEngineLogDiagnostic(
          'Timeout de abertura sem prova de reprodução '
          '(${watchdogSecs}s)',
        );
        if (await _fallbackToLibmpv(
          'timeout de abertura (${watchdogSecs}s)',
          resumeAt: resumeAt,
        )) {
          return;
        }
        if (await _handleSourceFailure(resumeAt: resumeAt, generation: gen)) {
          return;
        }
        if (gen != _openGeneration || !mounted || _error != null) return;
        setState(
          () => _error =
              'A fonte demorou demais pra começar.\n'
              'timeout de abertura (${watchdogSecs}s)',
        );
        unawaited(_engineStop().catchError((_) {}));
      });
    }

    armWatchdog();
    try {
      final identity = playbackIdentity(
        _source.httpHeaders,
        isLive: widget.item.isLive,
      );
      if (_usingMedia3) {
        // Media3: headers/UA/Referer vão na requisição HTTP do
        // ExoPlayer; legendas externas entram já no MediaItem.
        await _media3
            .open(
              url: url,
              headers: {
                ...identity.headers,
                'User-Agent': identity.userAgent,
                if (identity.referrer != null) 'Referer': identity.referrer!,
              },
              live: widget.item.isLive,
              weakTv: AppSettings.weakDevice,
              quality: appSettings.videoQuality.name,
              declaredSourceHeight: _source.quality.height,
              speed: _speed,
              volume: _pairedVolume ? 100 : _volume,
              subtitles: [
                for (final sub in _source.externalSubtitles)
                  {
                    'url': sub.url,
                    'title': sub.lang.isEmpty ? 'Legenda da fonte' : sub.lang,
                    'language': sub.lang,
                  },
              ],
              audioLanguage: appSettings.audioPrimary,
              subtitleLanguage: appSettings.subPrimary,
              title: widget.displayTitle ?? widget.item.title,
            )
            .timeout(const Duration(seconds: 20));
        if (stale()) return;
        _applyAspectToMedia3();
        _applySubtitleStyle();
      } else {
        await _applyMpvTuning();
        if (stale()) return;
        // Áudio separado (trailer): o libmpv junta via audio-file.
        // Sem áudio separado, limpa pra não herdar da fonte anterior.
        final platform = _player.platform;
        if (platform is NativePlayer) {
          try {
            await platform.setProperty('audio-file', _source.audioUrl ?? '');
          } catch (_) {}
          if (stale()) return;
          try {
            await platform.setProperty('user-agent', identity.userAgent);
          } catch (_) {}
          if (stale()) return;
          try {
            await platform.setProperty('referrer', identity.referrer ?? '');
          } catch (_) {}
          if (stale()) return;
        }
        await _player
            .open(Media(url, httpHeaders: identity.headers), play: false)
            .timeout(const Duration(seconds: 20));
      }
      if (stale()) return;
      await _addExternalSubtitles(gen);
      if (stale()) return;
      // Continuação usa a âncora da sessão, nunca o progresso
      // salvo: ele pode ser de uma sessão anterior (a pessoa
      // escolheu começar do início, a fonte caiu em zero e o
      // salvo antigo ressuscitava o ponto velho em silêncio).
      var resume =
          resumeAt ??
          (continuation
              ? (_continuationAt > Duration.zero ? _continuationAt : null)
              : (widget.item.isLive ||
                        widget.ephemeral ||
                        !appSettings.resumePlayback
                    ? null
                    : await PlaybackProgress.load(
                        widget.item,
                        widget.episode,
                      )));
      if (stale()) return;
      // Sem posição local: porcentagem do Simkl (outro aparelho)
      // × duração deste arquivo. Local exata sempre vence. A
      // duração pode ainda não ter chegado logo após o open
      // (era parte do bug: total zero = sem retomada) — espera
      // ela aparecer por alguns segundos.
      if (resume == null &&
          !continuation &&
          widget.simklResumePercent != null &&
          !widget.item.isLive &&
          !widget.ephemeral &&
          appSettings.resumePlayback) {
        final percent = await widget.simklResumePercent!
            .timeout(const Duration(seconds: 5), onTimeout: () => null)
            .catchError((_) => null);
        var total = _engineDuration;
        for (var i = 0; i < 25 && total <= Duration.zero; i++) {
          if (stale()) return;
          await Future<void>.delayed(const Duration(milliseconds: 200));
          total = _engineDuration;
        }
        resume = resumeFromPercent(percent, total);
      }
      if (stale()) return;
      // Perguntar dentro do player (configuração): só na
      // abertura de verdade (resumeAt = retry/troca de fonte,
      // já decidido), com progresso real. Vídeo pausado atrás
      // da pergunta; foco inicial no Continuar.
      if (resumePromptAllowed(
            continuation: continuation,
            explicitResume: resumeAt,
          ) &&
          resume != null &&
          isResumablePosition(resume, _engineDuration) &&
          appSettings.resumePlayback &&
          !widget.item.isLive &&
          !widget.ephemeral) {
        switch (appSettings.resumeAskMode) {
          case ResumeAskMode.alwaysRestart:
            resume = null;
          case ResumeAskMode.alwaysResume:
            break;
          case ResumeAskMode.ask:
            // Na tela nativa da TV a pergunta é lá (o Flutter
            // está atrás dela); senão, card dentro do player.
            final bool keep;
            if (_useNativeTvPlayer) {
              keep = await _media3.askResumeNative(resume);
            } else {
              final choice = Completer<bool>();
              _resumeChoice = choice;
              if (mounted) {
                setState(() {
                  _resumePromptAt = resume;
                  _buffering = false;
                  _controlsVisible = true;
                });
                // Foco inicial no Continuar, pedido explícito
                // depois do frame que monta o diálogo: o HUD
                // atrás já tinha foco e o autofocus sozinho
                // não tomava a navegação pra si.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _resumePromptAt != null) {
                    _resumeContinueFocusNode.requestFocus();
                  }
                });
              }
              keep = await choice.future;
              _resumeChoice = null;
              if (mounted) setState(() => _resumePromptAt = null);
            }
            if (stale()) return;
            if (!keep) resume = null;
        }
      }
      // Decisão tomada (ou continuação): a âncora passa a
      // ser este ponto — inclusive zero se a pessoa escolheu
      // começar do início na abertura.
      _continuationAt = resume ?? Duration.zero;
      _lastPosition = _continuationAt;
      if (resume != null) {
        // Seek antes do play E verificação depois: fonte de
        // rede descartava o seek silenciosamente e o episódio
        // reabria do zero (bug 17/12/2026).
        try {
          await _engineSeek(resume);
        } catch (_) {}
        if (stale()) return;
      }
      _proofBasePosition = resume ?? Duration.zero;
      _lastAdvance = DateTime.now();
      await _enginePlay().timeout(const Duration(seconds: 10));
      if (stale()) return;
      if (resume != null) {
        unawaited(_verifyResumeSeek(resume, gen));
      }
      if (stale()) return;
      // loadfile pode resetar a velocidade: reaplica a escolhida.
      _applySpeed();
      // Watchdog continua armado até frame/avanço provar a
      // abertura; comando play aceito não prova nada.
      _lastAdvance = DateTime.now();
      if (mounted) {
        setState(() {
          _opened = true;
          _error = null;
          // _errorResumeAt NÃO limpa aqui: comando play aceito
          // não prova reprodução. Se esta fonte engasgar em
          // zero, a âncora ainda guarda o ponto da sessão;
          // quem limpa é a prova (frame/avanço).
          _attemptNotice = null;
        });
      }
      if (!widget.item.isLive && !widget.ephemeral) {
        unawaited(_detectSegments(gen));
      }
    } catch (e) {
      if (stale()) return;
      _watchdog?.cancel();
      _saveEngineLogDiagnostic('Erro ao abrir: $e');
      if (await _fallbackToLibmpv(e, resumeAt: resumeAt)) return;
      if (await _handleSourceFailure(resumeAt: resumeAt)) return;
      if (stale()) return;
      if (mounted) {
        setState(() {
          _error = _friendlyError(e);
          _opened = false;
          _buffering = false;
        });
      }
    }
  }

  /// Confere se o seek de retomada pegou de verdade e
  /// repete se o motor tiver descartado (rede lenta, arquivo
  /// ainda sem seek). Para assim que a posição chega perto
  /// do alvo ou a pessoa mexe (posição passa do alvo).
  Future<void> _verifyResumeSeek(Duration target, int gen) async {
    for (var attempt = 0; attempt < 12; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (gen != _openGeneration || !mounted || _error != null) return;
      if (resumeSeekLanded(_enginePosition, target)) return;
      try {
        await _engineSeek(target);
      } catch (_) {}
    }
  }

  /// Legendas externas da fonte (campo subtitles): adiciona
  /// cada uma ao motor com sub-add em modo 'auto' (entra na
  /// lista sem roubar a seleção — quem escolhe é a preferência
  /// de idioma ou o usuário no painel). Sem motor nativo, cai
  /// pra SubtitleTrack.uri na preferida. Falha numa legenda
  /// não derruba o vídeo.
  Future<void> _addExternalSubtitles(int gen) async {
    if (_usingMedia3) {
      // Já entraram no MediaItem do open; só libera a preferência.
      _externalSubsAdded = true;
      _applyPreferredTracks(_tracks);
      return;
    }
    final subs = _source.externalSubtitles;
    if (subs.isEmpty) {
      _externalSubsAdded = true;
      return;
    }
    final platform = _player.platform;
    if (platform is NativePlayer) {
      for (final sub in subs) {
        if (gen != _openGeneration || !mounted) return;
        try {
          await platform.command([
            'sub-add',
            sub.url,
            'auto',
            sub.lang.isEmpty ? 'Legenda da fonte' : sub.lang,
            sub.lang.isEmpty ? 'auto' : sub.lang,
          ]);
        } catch (_) {
          // Legenda que o motor recusou: segue sem ela.
        }
      }
    } else {
      final i = pickTrackIndex(
        [for (final s in subs) s.lang],
        appSettings.subPrimary,
        appSettings.subSecondary,
      );
      final chosen = subs[i >= 0 ? i : 0];
      try {
        await _engineSetSubtitleTrack(
          SubtitleTrack.uri(
            chosen.url,
            title: chosen.lang.isEmpty ? null : chosen.lang,
            language: chosen.lang.isEmpty ? null : chosen.lang,
          ),
        );
      } catch (_) {}
    }
    if (gen != _openGeneration || !mounted) return;
    _externalSubsAdded = true;
    // A lista de faixas pode já ter chegado antes das externas:
    // reaplica a preferência de legenda agora que elas existem.
    _applyPreferredTracks(_tracks);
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
      'hwdec': _libmpvHwdecDead
          ? 'no'
          : playerHwdecValue(
              appSettings.decoder,
              android: Platform.isAndroid,
              weakTv: AppSettings.weakDevice,
            ),
      // Sem direct rendering na TV: mediacodec-copy com DR
      // pedia surface (native_window NULL no ffmpeg).
      if (AppSettings.deviceIsTv) 'vd-lavc-dr': 'no',
      // HUD é nosso; o osc do mpv só carrega script à toa.
      'osc': 'no',
      // Todos os codecs no hwdec (o padrão 'safe' deixa HEVC
      // 10-bit e afins caírem na CPU sem avisar).
      // Live: só codecs seguros no hwdec — troca de anúncio/
      // descontinuidade do Pluto com hwdec agressivo é suspeito
      // de crash nativo. VOD mantém todos.
      if (appSettings.decoder != DecoderMode.cpu && !live)
        'hwdec-codecs': AppSettings.weakDevice
            ? 'h264,hevc,mpeg4,mpeg2video,vp8,vp9'
            : 'all',
      // Decode por CPU usando todos os núcleos (0 = automático,
      // igual ao padrão; explícito pra garantir).
      'vd-lavc-threads': AppSettings.weakDevice ? '2' : '0',
      // framedrop padrão do mpv é só no vo; descartar também no
      // decoder picota. Só o Leve (compatibilidade) usa os dois.
      if (!AppSettings.weakDevice || alta)
        'framedrop': leve ? 'decoder+vo' : 'vo',
      'video-sync': appSettings.videoSync,
      ...playerNetworkTuning(
        weakTv: AppSettings.weakDevice,
        live: live,
        leve: leve,
        alta: alta,
        cacheSecs: appSettings.cacheSecs,
      ),
      // Aparelho fraco: escala barata mesmo no Automático e descarte
      // no decoder+vo — manter sincronia importa mais que
      // segurar frame atrasado até virar congelamento.
      if (AppSettings.weakDevice && !alta) ...{
        'framedrop': 'decoder+vo',
        'scale': 'bilinear',
        'cscale': 'bilinear',
        'dscale': 'bilinear',
        'correct-downscaling': 'no',
        'sigmoid-upscaling': 'no',
        'deband': 'no',
        'gpu-dumb-mode': 'yes',
        'vd-lavc-skiploopfilter': 'nonkey',
        'blend-subtitles': 'no',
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
      // Live sem slang: legenda VTT demuxada (Pluto) o lavf
      // não suporta e tentar carregá-la só atrasa/atrapalha
      // a abertura; legenda manual no painel continua.
      'slang': live ? '' : appSettings.subLang,
      'audio-delay': _audioDelay.toStringAsFixed(2),
      'sub-delay': _subDelay.toStringAsFixed(2),
      // Velocidade e downmix sobrevivem à troca de fonte/retry
      // (o tuning roda a cada abertura).
      'speed': _speed.toStringAsFixed(2),
      'audio-channels': _downmixStereo ? 'stereo' : 'auto',
      // Normalização sobrevive à troca de fonte/retry igual
      // velocidade/downmix; desligada limpa a cadeia.
      'af': playerNormalizeAf(
        enabled: _normalizeVolume,
        economicMode: appSettings.performanceMode,
        weakTv: AppSettings.weakDevice,
      ),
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
  void _reconnectLive({bool immediateNext = false, Object? error}) {
    if (!mounted || _reopening || _error != null) return;
    // Erro de rede/HTTP nomeado: desce pra próxima variante
    // na primeira falha. Reconectar 3x na mesma URL morta
    // só gastava tempo/RAM; reconexão repetida fica pro
    // travamento sem erro nomeado.
    if ((immediateNext && _attemptQueue.isNotEmpty) || _liveRetries >= 3) {
      unawaited(() async {
        if (await _handleSourceFailure(error: error)) return;
        if (!mounted) return;
        setState(
          () => _error =
              'O canal caiu e não voltou depois de tentar de novo.\n'
              'live desconectou',
        );
        unawaited(_engineStop().catchError((_) {}));
      }());
      return;
    }
    _liveRetries++;
    _reopening = true;
    final gen = _openGeneration;
    final wait = Duration(seconds: _liveRetries * 2);
    unawaited(
      Future<void>.delayed(wait).then((_) async {
        _reopening = false;
        // Troca de fonte/retry no meio da espera: a reconexão
        // antiga não reabre por cima da abertura nova.
        if (!mounted || _error != null || gen != _openGeneration) return;
        try {
          await _engineStop().timeout(const Duration(seconds: 5));
        } catch (_) {}
        // Sessão live invalidada não volta na mesma URL:
        // pede URL fresca (sessão nova) antes de reabrir.
        final refresher = widget.liveUrlRefresher;
        if (refresher != null) {
          try {
            final fresh = await refresher().timeout(
              const Duration(seconds: 15),
            );
            if (fresh != null && fresh.isNotEmpty) {
              _source = _source.withUrl(fresh);
            }
          } catch (_) {}
        }
        if (mounted && gen == _openGeneration) {
          await _open(continuation: true);
        }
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

  /// VOD travado carregando sem avançar: sinal caiu no meio.
  /// Tenta a próxima fonte sozinho mantendo a posição; sem
  /// alternativa, erro amigável com Continuar preservado.
  void _checkVodStall() {
    if (!mounted || _error != null || _handlingFailure) return;
    if (_resumePromptAt != null || _seeking || _panel != _PlayerPanel.none) {
      return;
    }
    if (!vodStalled(
      opened: _opened || _playWhenReady,
      playWhenReady: _playWhenReady,
      buffering: _buffering,
      sinceAdvance: DateTime.now().difference(_lastAdvance),
    )) {
      return;
    }
    _lastAdvance = DateTime.now();
    final at = _resumePosition;
    unawaited(() async {
      if (await _fallbackToLibmpv(
        'VOD travado sem avançar no Media3',
        resumeAt: at,
      )) {
        return;
      }
      if (await _handleSourceFailure(resumeAt: at)) return;
      if (!mounted || _error != null) return;
      _saveEngineLogDiagnostic('VOD travado sem avançar (sinal caiu)');
      unawaited(_engineStop().catchError((_) {}));
      setState(() {
        _errorResumeAt = at;
        _error =
            'O sinal desta fonte caiu no meio.\n'
            'carregando sem avançar';
        _opened = false;
        _buffering = false;
        _attemptNotice = null;
      });
    }());
  }

  /// Toda chamada ao motor passa por aqui: exceção do media_kit
  /// nunca escapa pra derrubar o app.
  void _guard(Future<void> Function() action) {
    final gen = _openGeneration;
    unawaited(
      Future.sync(action).catchError((Object e) {
        if (mounted && gen == _openGeneration && !_opened && _error == null) {
          setState(() => _error = _friendlyError(e));
        }
      }),
    );
  }

  /// Abertura/encerramento a partir dos capítulos do arquivo
  /// (títulos tipo OP/ED/Opening/Ending), quando existirem.
  Future<void> _detectSegments(int gen) async {
    // Capítulos do arquivo são leitura do libmpv; no Media3 os
    // segmentos da base externa (AniSkip/IntroDB) seguem valendo.
    if (_usingMedia3) return;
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
          starts.add((
            Duration(milliseconds: (secs * 1000).round()),
            title == null ? '' : '$title',
          ));
        }
      }
      for (var i = 0; i < starts.length; i++) {
        final (start, title) = starts[i];
        final t = title.toLowerCase().trim();
        final kind = switch (t) {
          _ when t.contains('recap') || t.contains('resumo') =>
            SkipSegmentKind.recap,
          _ when t.contains('opening') || t == 'op' || t.contains('abertura') =>
            SkipSegmentKind.intro,
          _
              when t.contains('ending') ||
                  t == 'ed' ||
                  t.contains('encerramento') =>
            SkipSegmentKind.outro,
          _ => null,
        };
        if (kind == null) continue;
        // Fim real: próximo capítulo, ou o fim do arquivo.
        // Sem fim conhecido, não inventa (nada de chute de 90s).
        final end = i + 1 < starts.length ? starts[i + 1].$1 : _duration;
        if (end <= start) continue;
        found.add(SkipSegment(kind: kind, start: start, end: end));
      }
      // Mesma leitura serve pros capítulos navegáveis (0.1.4):
      // só capítulos reais do arquivo, e live fica sem lista.
      final realChapters = widget.item.isLive
          ? const <PlayerChapter>[]
          : sanitizePlayerChapters([
              for (final (start, title) in starts)
                PlayerChapter(start: start, title: title),
            ], duration: _duration);
      if (mounted && gen == _openGeneration) {
        setState(() {
          _segments = found;
          _allSegmentsCache = null;
          _chapters = realChapters;
        });
      }
    } catch (_) {
      // Sem capítulos com tempos: nenhum botão de pular.
    }
  }

  void _maybeWatched() {
    if (_watchedFired || widget.ephemeral || widget.item.isLive) return;
    if (reachedWatchedThreshold(
      position: _position,
      duration: _duration,
      percent: appSettings.watchedPercent,
      remainingMinutes: appSettings.watchedRemainingMinutes,
    )) {
      _watchedFired = true;
      widget.onWatched?.call();
    }
  }

  Future<void> _save({bool report = false, bool periodic = false}) async {
    if (widget.ephemeral) return;
    // Não abriu (lento/falhou) ou posição curta: salvar aqui
    // apagava o progresso bom com ~0. PlaybackProgress.save
    // tem a mesma trava por baixo.
    if (!_opened || _position < const Duration(seconds: 30)) return;
    await PlaybackProgress.save(
      widget.item,
      widget.episode,
      _position,
      _duration,
      periodic: periodic,
    );
    if (report && !widget.item.isLive) {
      unawaited(
        widget.onPlaybackPosition?.call(_position, _duration) ?? Future.value(),
      );
    }
  }

  void _syncSystemUi() {
    if (!Platform.isAndroid) return;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        _controlsVisible || _panel != _PlayerPanel.none
            ? SystemUiMode.edgeToEdge
            : SystemUiMode.immersiveSticky,
      ),
    );
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      // Painel aberto segura os controles na tela.
      if (mounted && _playing && _panel == _PlayerPanel.none) {
        // Sumir sozinho arma a tolerância do voltar-reflexo
        // (só TV: fora dela voltar sai como sempre). O timer
        // reabre o canPop quando os 2s vencem.
        if (appSettings.effectiveLayout == LayoutMode.tv) {
          _hudAutoHideReflex.armed(DateTime.now());
          _hudAutoHideReflexTimer?.cancel();
          _hudAutoHideReflexTimer = Timer(
            HudAutoHideBackReflex.window + const Duration(milliseconds: 50),
            () {
              _hudAutoHideReflex.clear();
              if (mounted) setState(() {});
            },
          );
        }
        _hideControls();
      }
    });
  }

  /// Esconde a interface sem pausar/sair (voltar 1 na TV e o
  /// esconder automático): o foco volta pro nó do player, pra
  /// OK ser tocar/pausar e seta acordar a barra de baixo —
  /// nunca fica foco invisível num botão escondido.
  void _hideControls() {
    if (_controlsVisible) {
      setState(() {
        _controlsVisible = false;
        _focusedHudLabel = null;
      });
    }
    _hideTimer?.cancel();
    if (appSettings.effectiveLayout == LayoutMode.tv) {
      _playerFocusNode.requestFocus();
      // Depois da reconstrução que desmonta o HUD: garante o
      // foco no player (OK = tocar/pausar, ↑/↓ acorda com
      // foco visível, ←/→ busca), nunca perdido no vazio.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            !_controlsVisible &&
            _panel == _PlayerPanel.none &&
            _resumePromptAt == null) {
          _playerFocusNode.requestFocus();
        }
      });
    }
    _syncSystemUi();
  }

  bool get _backGuardActive => _backGuard.isDuplicate(DateTime.now());

  /// HUD sumiu sozinho há menos de 2s: voltar agora é
  /// reflexo de esconder, não pedido de sair.
  bool get _hudAutoHideReflexActive =>
      appSettings.effectiveLayout == LayoutMode.tv &&
      !_controlsVisible &&
      _hudAutoHideReflex.tolerates(DateTime.now());

  /// Consome uma camada do voltar (busca/painel/HUD) e arma
  /// a guarda contra a entrega dupla do mesmo aperto.
  /// Retorna false quando não há camada: aí o voltar sai.
  bool _consumeBackLayer() {
    final action = playerBackAction(
      tvLayout: appSettings.effectiveLayout == LayoutMode.tv,
      controlsVisible: _controlsVisible,
      panelOpen: _panel != _PlayerPanel.none,
      pendingSeek: _pendingSeekTarget != null,
      resumePrompt: _resumePromptAt != null,
      hudAutoHideReflex: _hudAutoHideReflexActive,
    );
    if (action == PlayerBackAction.exit) return false;
    // Arma antes da ação: o setState dela já reconstrói o
    // PopScope com canPop fechado durante a janela.
    _backGuard.consumed(DateTime.now());
    _backGuardTimer?.cancel();
    _backGuardTimer = Timer(
      PlayerBackGuard.window + const Duration(milliseconds: 50),
      () {
        // Reabre o canPop pro segundo voltar de verdade.
        if (mounted) setState(() {});
      },
    );
    switch (action) {
      case PlayerBackAction.cancelSeek:
        _cancelPendingSeek();
      case PlayerBackAction.closePanel:
        _closePanel();
      case PlayerBackAction.hideControls:
        // Esconder pelo voltar não arma tolerância: o
        // próximo voltar sai, como sempre.
        _hudAutoHideReflex.clear();
        _hudAutoHideReflexTimer?.cancel();
        _hideControls();
      case PlayerBackAction.absorbAutoHideReflex:
        // Reflexo absorvido: HUD já estava oculto, vídeo
        // continua; a guarda de 700ms cobre a entrega dupla
        // e o próximo voltar de verdade sai.
        _hudAutoHideReflex.clear();
        _hudAutoHideReflexTimer?.cancel();
      case PlayerBackAction.exit:
        break;
    }
    return true;
  }

  /// Seta com a interface escondida (ou sem botão focado) na
  /// TV: mostra os controles já focando o primeiro botão da
  /// barra de baixo. Sem isso as setas não chegavam em botão
  /// nenhum e a barra era decorativa no controle.
  void _showControlsAndFocusBottom() {
    _poke();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _panel == _PlayerPanel.none) {
        // Acordar o HUD pousa no play/pause pintado: voltar
        // pro último botão fazia a navegação nascer oculta
        // na TCL (terceira ← pra pintura aparecer).
        _focusPlayPause();
      }
    });
  }

  void _showControlsAndFocusTimeline() {
    _poke();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _panel == _PlayerPanel.none && !widget.item.isLive) {
        _focusedHudLabel = 'Barra de tempo';
        _timelineFocusNode.requestFocus();
      }
    });
  }

  void _poke() {
    // HUD de volta: tolerância do sumir anterior não vale
    // mais; o próximo sumir automático arma de novo.
    _hudAutoHideReflex.clear();
    _hudAutoHideReflexTimer?.cancel();
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _syncSystemUi();
    _scheduleHide();
  }

  /// Resumo seguro da fonte atual pro diagnóstico/relatório:
  /// extensão, qualidade, tamanho e só o servidor (ou P2P).
  String _sourceReport() => sourceDescriptor(
    addonName: _source.addonName,
    qualityLabel: _source.quality.label,
    url: _source.url,
    isTorrent: _source.infoHash != null && _source.infoHash!.isNotEmpty,
    sizeLabel: _source.sizeLabel,
  );

  /// Relatório de erro opt-in a partir da tela de erro: só com
  /// o consentimento ligado; prévia exata antes de abrir o
  /// GitHub (QR na TV), nada enviado automaticamente.
  Future<void> _reportError() async {
    final device = await DeviceBridge.deviceInfo();
    if (!mounted) return;
    await showErrorReportDialog(
      context,
      appVersion: appVersion,
      device: device,
      layout: appSettings.isTvLayout ? 'TV (controle)' : 'toque/mouse',
      diagnostic:
          '${appSettings.diagnosticReport(_usingMedia3 ? 'Motor de vídeo: Media3/ExoPlayer' : 'Motor de vídeo: libmpv')}\n'
          'Fonte: ${_sourceReport()}',
      errorSummary: _error,
      preferQr: appSettings.isTvLayout,
    );
  }

  /// [force] coleta mesmo sem ter aberto (erro na abertura):
  /// é justamente aí que o diagnóstico precisa dizer o motor,
  /// o decoder que engajou (ou não) e o motivo do erro/reserva
  /// recusada.
  void _saveDiagnosticThrottled(String text, {bool force = false}) {
    final now = DateTime.now();
    if (!force &&
        !appSettings.playbackDiagnostic &&
        _error == null &&
        now.difference(_lastDiagnosticSave) < const Duration(minutes: 2)) {
      return;
    }
    _lastDiagnosticSave = now;
    appSettings.saveLastDiagnostic(sanitizePlayerLog(text));
  }

  Future<void> _collectDiagnostic({bool force = false}) async {
    if (_usingMedia3) {
      if (!_opened && !force) return;
      final d = _media3Diag;
      final video = _selected.video;
      String mib(int? bytes) =>
          bytes == null ? '?' : '${(bytes / 1048576).toStringAsFixed(0)}MiB';
      final decoderMeta = [
        if (d?.videoDecoderRoute != null) d!.videoDecoderRoute!,
        if (d?.videoDecoderInitMs != null) 'init ${d!.videoDecoderInitMs}ms',
      ].join(', ');
      final firstFrameText = d?.firstFrameRendered == true
          ? (d?.timeToFirstFrameMs == null
                ? 'sim'
                : 'sim (${d!.timeToFirstFrameMs}ms)')
          : 'NÃO';
      final audioMeta = [
        if (d?.audioDecoderInitMs != null) 'init ${d!.audioDecoderInitMs}ms',
        if (d?.ffmpegRescued == true) 'resgate FFmpeg',
        if (d?.audioPolicy != null) d!.audioPolicy!,
      ].join(' · ');
      final text =
          'motor Media3/ExoPlayer · '
          '${d?.nativeActivity == true ? 'Activity separada (desligada)' : 'player do app · SurfaceView'} · '
          'vídeo ${_videoWidth ?? '?'}x${_videoHeight ?? '?'} '
          '${video.codec ?? ''} '
          '${video.bitrate == null ? '' : '${(video.bitrate! / 1000000).toStringAsFixed(1)}Mbps '}'
          'decoder ${d?.decoderName ?? 'não engajou'}'
          '${decoderMeta.isEmpty ? '' : ' ($decoderMeta)'} '
          'primeiro frame $firstFrameText '
          'faixa ${d?.selectedVideoReport ?? '?'} '
          '${d?.surfaceReport ?? 'superfície?'} '
          'áudio ${d?.audioDecoderName ?? 'não engajou'}'
          '${audioMeta.isEmpty ? '' : ' ($audioMeta)'}'
          '${d?.audioCodecs == null ? '' : ' · ${d!.audioCodecs}'} · '
          // _buffer é a posição absoluta até onde carregou,
          // não quanto há à frente: 214s no log BXStream era
          // posição carregada, não 214s de folga. Diagnóstico
          // mostra folga real + posição carregada separadas.
          'buffer à frente '
          '${(_buffer - _position).inSeconds.clamp(0, 1 << 30)}s '
          '(carregado até ${_buffer.inSeconds}s)/${mib(d?.bufferBytes)}'
          ' de teto ${mib(d?.bufferTargetBytes)}'
          ' janela ${(d?.bufferMinMs ?? 0) ~/ 1000}–${(d?.bufferMaxMs ?? 0) ~/ 1000}s · '
          'RAM ${d?.availableMemoryMb ?? '?'}MB livres de '
          '${d?.totalMemoryMb ?? '?'}MB'
          '${d?.lowMemory == true ? ' (lowMemory)' : ''} · '
          'heap ${d?.heapUsedMb ?? '?'}MB de máx ${d?.heapMaxMb ?? '?'}MB · '
          'PSS ${d?.pssMb ?? '?'}MB · '
          'PlatformView ${_media3.platformViewId ?? '?'} '
          '(criações ${_media3.platformViewCreations}) · '
          'descartados ${d?.droppedFrames ?? '?'} · '
          'hierarquia ${appSettings.sourceHierarchy.map((c) => c.name).join(' > ')} · '
          'plano RAM ${ramBrain.plan?.line ?? 'sem plano'} · '
          'fonte ${_sourceReport()}'
          '${_fallbackRefusedReason == null ? '' : ' · $_fallbackRefusedReason'}';
      _saveDiagnosticThrottled(text, force: force);
      if (mounted && appSettings.playbackDiagnostic) {
        setState(() => _diagnostic = text);
      }
      return;
    }
    final platform = _playerOrNull?.platform;
    if (platform is! NativePlayer || (!_opened && !force)) return;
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
        'motor libmpv · codec $codec · '
        'hwdec ${hwdec.isEmpty ? 'nenhum (CPU)' : hwdec} · '
        'fps $fps · descartados vo $dropVo/dec $dropDec · avsync $avsync · '
        'textura ${_textureWidth ?? '?'}x${_textureHeight ?? '?'} · '
        'fonte ${_sourceReport()}'
        '${_fallbackRefusedReason == null ? '' : ' · $_fallbackRefusedReason'}';
    _saveDiagnosticThrottled(text, force: force);
    if (mounted && appSettings.playbackDiagnostic) {
      setState(() => _diagnostic = text);
    }
  }

  void _onRamSuggestion() {
    if (mounted) setState(() {});
  }

  bool get _spinnerNow => playerSpinnerVisible(
    opened: _opened,
    playing: _playing,
    buffering: _buffering,
    sinceAdvance: DateTime.now().difference(_lastAdvance),
  );

  bool get _ramNoticeNow => ramNoticeVisible(
    suggestion: ramLighterSourceSuggestion.value,
    dismissed: _ramNoticeDismissed,
    alreadyShown: _ramNoticeAlreadyShown,
    opened: _opened,
    playing: _playing,
    buffering: _buffering,
    sinceAdvance: DateTime.now().difference(_lastAdvance),
  );

  /// Reavalia spinner/aviso 2x/s só enquanto carrega: posição
  /// congelada cruza o limiar sem evento novo do motor, e é
  /// aí que a roda/aviso têm que aparecer (e sumir quando a
  /// posição volta a andar). Sem mudança, sem rebuild.
  void _hudStallTick() {
    if (!mounted) return;
    final spinner = _error == null && _spinnerNow;
    final notice = _error == null && _ramNoticeNow;
    if (spinner == _spinnerShown && notice == _ramNoticeShown) return;
    setState(() {
      _spinnerShown = spinner;
      // Mostrou uma vez nesta sessão: quando o travamento
      // resolve e o aviso some, não volta a incomodar.
      if (_ramNoticeShown && !notice) _ramNoticeAlreadyShown = true;
      _ramNoticeShown = notice;
    });
  }

  void _dismissRamNotice() {
    setState(() {
      _ramNoticeDismissed = true;
      _ramNoticeShown = false;
    });
    if (appSettings.effectiveLayout == LayoutMode.tv) {
      _focusBottomReturn();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ramLighterSourceSuggestion.removeListener(_onRamSuggestion);
    _castSub?.cancel();
    _castBufferingWatchdog?.cancel();
    unawaited(CastService.instance.stopDiscovery());
    _systemVolumeTimer?.cancel();
    if (Platform.isAndroid && !widget.embedded) {
      unawaited(
        SystemChrome.setPreferredOrientations(DeviceOrientation.values),
      );
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    HardwareKeyboard.instance.removeHandler(_tvRemoteFallbackKeyHandler);
    HardwareKeyboard.instance.removeHandler(_arrowKeyHandler);
    HardwareKeyboard.instance.removeHandler(_timelineKeyHandler);
    _openGeneration++;
    unawaited(_torrentResolution?.dispose?.call() ?? Future.value());
    _torrentResolution = null;
    if (_resumeChoice != null && !_resumeChoice!.isCompleted) {
      _resumeChoice!.complete(false);
    }
    if (_fullscreen) unawaited(WindowFullscreen.set(false));
    _okHoldTimer?.cancel();
    _feedbackTimer?.cancel();
    _playerFocusNode.dispose();
    _bottomFirstFocusNode.dispose();
    for (final n in _bottomNodes.values) {
      n.dispose();
    }
    _timelineFocusNode.dispose();
    for (final n in _topNodes.values) {
      n.dispose();
    }
    _skipFocusNode.dispose();
    _nextCardFocusNode.dispose();
    _ramNoticeFocusNode.dispose();
    _resumeContinueFocusNode.dispose();
    _resumeRestartFocusNode.dispose();
    for (final node in _errorNodes.values) {
      node.dispose();
    }
    _panelScopeNode.dispose();
    _hudStallTimer?.cancel();
    _pendingSeekTimer?.cancel();
    _gotoController.dispose();
    _episodesScroll.dispose();
    _diagTimer?.cancel();
    if (!widget.item.isLive) _save(report: true);
    _hideTimer?.cancel();
    _backGuardTimer?.cancel();
    _hudAutoHideReflexTimer?.cancel();
    _clockTimer?.cancel();
    _saveTimer?.cancel();
    _watchdog?.cancel();
    _stallTimer?.cancel();
    _textureTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    unawaited(_media3.dispose());
    // Para antes de descartar, sem deixar exceção escapar.
    // No Media3 o libmpv nem nasceu: nada a descartar.
    final libmpv = _playerOrNull;
    if (libmpv != null) {
      unawaited(
        libmpv.stop().catchError((_) {}).whenComplete(() {
          try {
            libmpv.dispose();
          } catch (_) {}
        }),
      );
    }
    super.dispose();
  }

  SkipSegment? get _activeSegment => activeSkipSegment(_allSegments, _position);

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  EpisodeItem? get _nextEpisode => _nextEpisodeCache;

  EpisodeItem? get _previousEpisode => _previousEpisodeCache;

  void _showFeedback(IconData icon, String label) =>
      _showFeedbackWidget(Icon(icon, color: Colors.white, size: 40), label);

  void _showFeedbackWidget(Widget icon, String label) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = (icon, label));
    _feedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  /// Busca do controle acumulada: cada aperto move o alvo na
  /// tela (timeline + relógio), o motor só busca uma vez ao
  /// parar de apertar. Voltar cancela (PopScope).
  void _queueTvSeek(int direction) {
    if (widget.item.isLive) return;
    final now = DateTime.now();
    final last = _lastSeekPressAt;
    _seekBurstPress =
        (last != null && now.difference(last).inMilliseconds < 900)
        ? _seekBurstPress + 1
        : 1;
    _lastSeekPressAt = now;
    final step = playerTvSeekStepSeconds(_seekBurstPress) * direction;
    var target = (_pendingSeekTarget ?? _position) + Duration(seconds: step);
    if (target < Duration.zero) target = Duration.zero;
    if (_duration > Duration.zero && target > _duration) {
      target = _duration;
    }
    _pendingSeekTarget = target;
    setState(() {
      _seeking = true;
      _seekValue = target.inMilliseconds.toDouble();
      _focusedHudLabel = 'Barra de tempo';
    });
    _showFeedback(
      direction < 0 ? Icons.replay_10 : Icons.forward_10,
      '${step > 0 ? '+' : ''}${step}s · ${_fmt(target)}',
    );
    _pendingSeekTimer?.cancel();
    _pendingSeekTimer = Timer(
      const Duration(milliseconds: 700),
      _commitPendingSeek,
    );
    _poke();
  }

  void _commitPendingSeek() {
    final target = _pendingSeekTarget;
    _pendingSeekTimer?.cancel();
    _pendingSeekTimer = null;
    _pendingSeekTarget = null;
    _seekBurstPress = 0;
    if (target == null) return;
    if (mounted) setState(() => _seeking = false);
    _guard(() => _engineSeek(target));
    _poke();
  }

  void _cancelPendingSeek() {
    _pendingSeekTimer?.cancel();
    _pendingSeekTimer = null;
    _pendingSeekTarget = null;
    _seekBurstPress = 0;
    if (mounted && _seeking) setState(() => _seeking = false);
    _poke();
  }

  void _seekBy(int seconds) {
    if (widget.item.isLive) return; // live não busca: só reconecta
    var target = _position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (_duration > Duration.zero && target > _duration) {
      target = _duration;
    }
    _guard(() => _engineSeek(target));
    _showFeedback(
      seconds < 0 ? Icons.replay_10 : Icons.forward_10,
      '${seconds > 0 ? '+' : ''}${seconds}s',
    );
    _poke();
  }

  /// Abre o "ir pra tempo" com o rascunho na posição atual
  /// (ou no alvo do arrasto da timeline). Tocar de novo fecha
  /// sem buscar: transacional até o confirmar.
  void _openGotoPanel() {
    if (widget.item.isLive) return;
    if (_panel == _PlayerPanel.gotoTime) {
      _closePanel();
      return;
    }
    _gotoDraft = clampPlayerSeekTarget(
      _seeking ? Duration(milliseconds: _seekValue.round()) : _position,
      _duration,
    );
    _gotoError = null;
    _gotoController.text = _fmt(_gotoDraft);
    _togglePanel(_PlayerPanel.gotoTime);
  }

  void _stepGoto(Duration delta) {
    setState(() {
      _gotoDraft = stepPlayerTimeDraft(_gotoDraft, delta, _duration);
      _gotoError = null;
      _gotoController.text = _fmt(_gotoDraft);
    });
    _poke();
  }

  /// Confirma o rascunho: só aqui a busca acontece (OK no
  /// controle, Enter no campo ou botão Ir).
  void _confirmGoto([Duration? typed]) {
    if (widget.item.isLive) return;
    final target = clampPlayerSeekTarget(typed ?? _gotoDraft, _duration);
    _closePanel();
    _guard(() => _engineSeek(target));
    _showFeedback(Icons.schedule, 'Ir para ${_fmt(target)}');
    _poke();
  }

  void _seekToChapter(PlayerChapter chapter, {bool close = false}) {
    if (close) _closePanel();
    _guard(() => _engineSeek(chapter.start));
    _showFeedback(Icons.bookmarks_outlined, chapter.title);
    _poke();
  }

  /// Orientação do player no Android (Leandro, 20/12/2026):
  /// horizontal fixo por padrão; automático gira com o
  /// aparelho. Sai do player, volta tudo ao normal.
  void _applyPlayerOrientation() {
    // Embutido (canais no celular, vídeo em cima + EPG embaixo)
    // nunca força horizontal.
    if (!Platform.isAndroid || widget.embedded) return;
    final orientations =
        appSettings.playerOrientation == PlayerOrientation.landscape
        ? const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]
        : DeviceOrientation.values;
    unawaited(SystemChrome.setPreferredOrientations(orientations));
  }

  /// Volume pareado com o aparelho (Android, ligado por
  /// padrão): o motor fica em 100 e quem manda é o volume
  /// de mídia do celular/TV — slider, gesto, mudo, atalhos
  /// e botões físicos viram um volume só. Desligado ou fora
  /// do Android, volume separado do player como no PC.
  Future<void> _initPairedVolume() async {
    if (!Platform.isAndroid || !appSettings.pairVolumeWithDevice) return;
    final current = await DeviceBridge.systemVolume();
    if (!mounted || current == null) return;
    _pairedVolume = true;
    _guard(() => _engineSetVolume(100));
    setState(() => _volume = current.toDouble());
    _systemVolumeTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      // HUD escondido não precisa de volume fresco a cada
      // instante; botão físico continua mandando no sistema.
      if (!_controlsVisible &&
          _panel == _PlayerPanel.none &&
          _feedback == null) {
        return;
      }
      final v = await DeviceBridge.systemVolume();
      if (!mounted || v == null) return;
      if ((v - _volume).abs() >= 1) {
        setState(() => _volume = v.toDouble());
      }
    });
  }

  void _applyVolume(double v) {
    final double value = v < 0 ? 0 : (v > 100 ? 100 : v);
    if (_pairedVolume) {
      setState(() => _volume = value);
      unawaited(DeviceBridge.setSystemVolume(value));
    } else {
      _guard(() => _engineSetVolume(value));
    }
  }

  void _setVolume(double v) {
    _applyVolume(v);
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

  Duration get _remaining => _duration - _position;

  void _maybePrefetchNext() {
    if (_prefetchedNext || widget.item.isLive || widget.ephemeral) return;
    if (!appSettings.effectivePrefetchNextEpisode) return;
    final next = _nextEpisode;
    if (next == null || _duration <= Duration.zero) return;
    final bufferDone = _buffer >= _duration - const Duration(seconds: 2);
    if (!bufferDone && _remaining > const Duration(seconds: 45)) return;
    _prefetchedNext = true;
    widget.onPrefetchNextEpisode?.call(next);
  }

  void _maybeAutoNext() {
    if (_autoNextFired || !appSettings.nextEpisodeAutoplay) return;
    if (widget.item.isLive || widget.ephemeral) return;
    final next = _nextEpisode;
    if (next == null || _duration <= Duration.zero) return;
    if (_remaining <= const Duration(milliseconds: 300) && _playing) {
      _autoNextFired = true;
      _chooseEpisode(next);
    }
  }

  bool get _showNextCard =>
      appSettings.nextEpisodeAutoplay &&
      !widget.item.isLive &&
      !widget.ephemeral &&
      _nextEpisode != null &&
      _panel == _PlayerPanel.none &&
      _duration > Duration.zero &&
      _remaining <= const Duration(seconds: 15) &&
      _remaining > Duration.zero;

  Widget _nextEpisodeCard() {
    final next = _nextEpisode!;
    final seconds = _remaining.inSeconds.clamp(0, 15);
    return Positioned(
      right: 16,
      bottom: 96,
      child: Material(
        color: const Color(0xE62A2A2A),
        borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
        clipBehavior: Clip.antiAlias,
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: _onFloatingKey,
          child: InkWell(
            focusNode: _nextCardFocusNode,
            // Foco global pinta uma vez no raio do card;
            // focusColor branco somava e o raio padrão de
            // botão virava oval dentro do retângulo.
            borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
            focusColor: Colors.transparent,
            onTap: () => _chooseEpisode(next),
            child: Container(
              width: 190,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white24),
                borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          appSettings.geoRadius(8),
                        ),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: next.imgUrl == null
                              ? const ColoredBox(
                                  color: Colors.white12,
                                  child: Icon(
                                    Icons.skip_next,
                                    color: Colors.white,
                                    size: 36,
                                  ),
                                )
                              : Image.network(
                                  next.imgUrl!,
                                  cacheWidth: 380,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const ColoredBox(
                                    color: Colors.white12,
                                    child: Icon(
                                      Icons.skip_next,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${seconds}s',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'Próximo episódio',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    next.title?.isNotEmpty == true
                        ? 'Ep. ${next.number} · ${next.title}'
                        : 'Episódio ${next.number}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _chooseEpisode(EpisodeItem ep) {
    if (ep.key == widget.episode?.key) {
      _closePanel();
      return;
    }
    // Fecha a tela nativa antes de devolver: o próximo
    // episódio abre outro player e ela não pode cobrir.
    if (_useNativeTvPlayer) unawaited(_media3.closeNative());
    // Devolve o episódio pra quem abriu o player tocar.
    Navigator.of(context).pop(ep);
  }

  /// Pausa/toca com o aviso no centro (Pausado/Tocando) e
  /// controles na tela: pausando, eles aparecem e ficam (o
  /// timer de esconder só esconde tocando); tocando, somem
  /// no tempo normal. Pausar também guarda a posição, igual
  /// ao botão da barra.
  void _togglePlayPauseWithFeedback() {
    final pausing = _playing;
    if (pausing) unawaited(_save(report: true));
    _guard(_enginePlayOrPause);
    _showFeedback(
      pausing ? Icons.pause : Icons.play_arrow,
      pausing ? 'Pausado' : 'Tocando',
    );
    _poke();
    // Na TV o OK que pausa/toca mostra o HUD já com a
    // navegação pintada sobre o play/pause: sem isto o foco
    // ficava no nó invisível do player e a pessoa não sabia
    // onde estava (Leandro, TCL 26/12/2026). Pós-frame: a
    // barra remontou e o rótulo já é Tocar/Pausar novo.
    if (appSettings.effectiveLayout == LayoutMode.tv &&
        _panel == _PlayerPanel.none &&
        _resumePromptAt == null &&
        _error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _controlsVisible &&
            _panel == _PlayerPanel.none &&
            _resumePromptAt == null &&
            _error == null) {
          _focusPlayPause();
        }
      });
    }
  }

  /// Clique/toque simples na área do vídeo (ver
  /// [singleTapAction]): esquerdo do mouse pausa/toca,
  /// toque alterna os controles, painel aberto fecha.
  void _onVideoTap() {
    switch (singleTapAction(
      kind: _lastDownKind,
      buttons: _lastDownButtons,
      panelOpen: _panel != _PlayerPanel.none,
      blocked: _resumePromptAt != null || _error != null,
    )) {
      case SingleTapAction.playPause:
        _togglePlayPauseWithFeedback();
      case SingleTapAction.toggleControls:
        setState(() => _controlsVisible = !_controlsVisible);
        _syncSystemUi();
        if (_controlsVisible) _scheduleHide();
      case SingleTapAction.closePanel:
        setState(() => _panel = _PlayerPanel.none);
        _poke();
      case SingleTapAction.ignore:
        break;
    }
  }

  void _onDoubleTapDown(TapDownDetails details) {
    final width = MediaQuery.sizeOf(context).width;
    switch (doubleTapAction(
      kind: details.kind ?? PointerDeviceKind.touch,
      x: details.globalPosition.dx,
      width: width,
      doubleTapEnabled: appSettings.gestureDoubleTap,
      overlayOpen:
          _panel != _PlayerPanel.none ||
          _resumePromptAt != null ||
          _error != null,
    )) {
      case DoubleTapAction.fullscreen:
        _toggleFullscreen();
      case DoubleTapAction.seekBack:
        _seekBy(-10);
      case DoubleTapAction.seekForward:
        _seekBy(10);
      case DoubleTapAction.playPause:
        _togglePlayPauseWithFeedback();
      case DoubleTapAction.ignore:
        break;
    }
  }

  /// Aplica o brilho do gesto no mpv (só quando o valor
  /// arredondado muda, pra não inundar o motor a cada pixel
  /// do arrasto). O véu visual acompanha no build.
  void _applyBrightness() {
    final value = playerBrightnessMpvValue(_brightness).round();
    if (value == _brightnessApplied) return;
    _brightnessApplied = value;
    _setMpvProperty('brightness', '$value');
  }

  /// Arrasto pode começar aqui? Dedo/caneta sempre, mouse só
  /// no compacto (ver [playerDragPointerAllowed]), sem
  /// painel/pergunta/erro na frente e fora das barras do
  /// topo/rodapé — arrastar na timeline, no slider de volume
  /// ou rolando painel não vira gesto.
  bool _dragEligible(PointerDownEvent event, Size size) {
    if (!playerDragPointerAllowed(
      kind: event.kind,
      compact: playerCompactLayout(MediaQuery.sizeOf(context)),
    )) {
      return false;
    }
    if (_panel != _PlayerPanel.none ||
        _resumePromptAt != null ||
        _error != null) {
      return false;
    }
    final topZone = size.height * 0.18 < 64 ? size.height * 0.18 : 64.0;
    final bottomZone = size.height * 0.28 < 110 ? size.height * 0.28 : 110.0;
    final y = event.localPosition.dy;
    return y >= topZone && y <= size.height - bottomZone;
  }

  void _onDragPointerDown(PointerDownEvent event) {
    _lastDownKind = event.kind;
    _lastDownButtons = event.buttons;
    if (_dragPointer != null) {
      // Segundo dedo: cancela o gesto em andamento.
      _cancelDrag();
      return;
    }
    // Tamanho do player, não da tela: embutido nos canais ele
    // ocupa só o topo da página.
    final size = context.size ?? MediaQuery.sizeOf(context);
    if (!_dragEligible(event, size)) return;
    _dragPointer = event.pointer;
    _dragStart = event.localPosition;
    _dragGesture = null;
    _dragSeekTarget = null;
    _dragStartPosition = _position;
  }

  void _onDragPointerMove(PointerMoveEvent event) {
    if (event.pointer != _dragPointer || _dragStart == null) return;
    final size = context.size ?? MediaQuery.sizeOf(context);
    final delta = event.localPosition - _dragStart!;
    if (_dragGesture == null) {
      // Limiar antes de decidir: toque com tremidinha não
      // vira gesto, e o eixo dominante trava o tipo.
      if (delta.distance < 28) return;
      final gesture = playerDragGesture(
        dx: delta.dx,
        dy: delta.dy,
        startX: _dragStart!.dx,
        width: size.width,
        brightnessEnabled: appSettings.gestureBrightness,
        volumeEnabled: appSettings.gestureVolume,
        seekEnabled: appSettings.gestureSeek,
        isLive: widget.item.isLive,
      );
      if (gesture == null) {
        // Eixo/gesto desligado: desiste deste arrasto inteiro.
        _cancelDrag();
        return;
      }
      _dragGesture = gesture;
      _dragStartValue = gesture == PlayerDragGesture.brightness
          ? _brightness
          : _volume;
      _dragValue = _dragStartValue;
      // Gesto manda no centro da tela: aviso rápido sai.
      _feedbackTimer?.cancel();
      _feedback = null;
    }
    switch (_dragGesture!) {
      case PlayerDragGesture.brightness:
        final value = playerGestureValue(
          startValue: _dragStartValue,
          dy: delta.dy,
          height: size.height,
        );
        setState(() {
          _dragValue = value;
          _brightness = value;
        });
        _applyBrightness();
      case PlayerDragGesture.volume:
        final value = playerGestureValue(
          startValue: _dragStartValue,
          dy: delta.dy,
          height: size.height,
        );
        setState(() => _dragValue = value);
        // Direto no motor, sem _poke: arrastar não acende o
        // HUD inteiro, só o aviso do gesto.
        _applyVolume(value);
      case PlayerDragGesture.seek:
        setState(() {
          _dragSeekTarget = playerSeekTarget(
            start: _dragStartPosition,
            duration: _duration,
            dx: delta.dx,
            width: size.width,
          );
        });
    }
  }

  void _onDragPointerUp(PointerUpEvent event) {
    if (event.pointer != _dragPointer) return;
    final gesture = _dragGesture;
    final target = _dragSeekTarget;
    _cancelDrag();
    // Seek só aplica ao soltar, no tempo que o aviso mostrou.
    if (gesture == PlayerDragGesture.seek &&
        target != null &&
        target != _dragStartPosition &&
        !widget.item.isLive) {
      _guard(() => _engineSeek(target));
      _poke();
    } else if (_controlsVisible) {
      _scheduleHide();
    }
  }

  void _cancelDrag() {
    if (_dragPointer == null && _dragGesture == null) return;
    setState(() {
      _dragPointer = null;
      _dragStart = null;
      _dragGesture = null;
      _dragSeekTarget = null;
    });
  }

  /// Opções do controle / segurar OK: configurações de
  /// atalhos se quem abriu ofereceu; senão, painel de Fontes
  /// (o menu que faz sentido sem sair do vídeo).
  void _openRemoteOptions() {
    final open = widget.onOpenShortcutSettings;
    if (open != null) {
      open();
      _poke();
    } else if (widget.sourcesPanelBuilder != null) {
      _togglePanel(_PlayerPanel.sources);
    } else {
      _poke();
    }
  }

  void _onScrollVolume(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        _panel != _PlayerPanel.none ||
        _resumePromptAt != null) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final up = event.scrollDelta.dy < 0;
      _setVolume(_volume + (up ? 5 : -5));
      _showFeedback(
        up ? Icons.volume_up : Icons.volume_down,
        '${(_volume + (up ? 5 : -5)).clamp(0, 100).round()}%',
      );
      _poke();
    });
  }

  void _onScrollSeek(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        _panel != _PlayerPanel.none ||
        _resumePromptAt != null ||
        widget.item.isLive) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _seekBy(event.scrollDelta.dy < 0 ? 5 : -5);
      _poke();
    });
  }

  bool _arrowKeyHandler(KeyEvent event) {
    if (!mounted ||
        appSettings.effectiveLayout == LayoutMode.tv ||
        // Atalhos do teclado desligados: setas voltam a ser
        // só navegação entre os controles focados.
        !appSettings.keyboardShortcutsEnabled ||
        // PC/teclado: seta busca/volume com HUD aberto ou
        // fechado. TV nem entra aqui (seta navega no foco).
        !directionalShortcutAllowed(
          controlsVisible: _controlsVisible,
          tvLayout: false,
        ) ||
        _panel != _PlayerPanel.none ||
        _resumePromptAt != null ||
        _error != null) {
      return false;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _seekBy(-5);
      case LogicalKeyboardKey.arrowRight:
        _seekBy(5);
      case LogicalKeyboardKey.arrowUp:
        _setVolume(_volume + 5);
        _showFeedback(
          Icons.volume_up,
          '${(_volume + 5).clamp(0, 100).round()}%',
        );
      case LogicalKeyboardKey.arrowDown:
        _setVolume(_volume - 5);
        _showFeedback(
          Icons.volume_down,
          '${(_volume - 5).clamp(0, 100).round()}%',
        );
      default:
        return false;
    }
    return true;
  }

  KeyEventResult _onPlayerKey(FocusNode node, KeyEvent event) {
    final tvLayout = appSettings.effectiveLayout == LayoutMode.tv;
    // Voltar do controle em camadas (Leandro, 24/12/2026):
    // com a interface visível, o primeiro voltar só esconde
    // o HUD e o vídeo continua; o segundo sai da mídia.
    // Painel aberto fecha o painel; busca pendente cancela.
    // O voltar do sistema já fazia isso pelo PopScope, mas
    // controle que manda goBack/browserBack/Esc como tecla
    // passava direto e fechava o episódio de uma vez.
    if (tvLayout &&
        event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.goBack ||
            event.logicalKey == LogicalKeyboardKey.browserBack ||
            event.logicalKey == LogicalKeyboardKey.escape)) {
      // Entrega dupla do mesmo aperto (o voltar do sistema
      // já consumiu a camada): ignora, não fecha.
      if (_backGuardActive) return KeyEventResult.handled;
      if (!_consumeBackLayer()) {
        Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }
    // Controle da TV (0.0.56), só com o interruptor ligado e
    // sem painel/pergunta na frente: opções ou segurar OK
    // abrem as configurações de atalhos (ou Fontes); OK curto
    // sem botão focado toca/pausa ao soltar. Com botão focado
    // o OK ativa o botão antes de chegar aqui, e o D-pad nem
    // passa por este handler — navegação básica intacta.
    if (tvLayout && _panel == _PlayerPanel.none && _resumePromptAt == null) {
      // Setas: interface escondida ou nenhum botão focado →
      // acorda focando a barra de baixo. Com botão focado, a
      // travessia direcional padrão anda entre os controles.
      final isArrow =
          event.logicalKey == LogicalKeyboardKey.arrowLeft ||
          event.logicalKey == LogicalKeyboardKey.arrowRight ||
          event.logicalKey == LogicalKeyboardKey.arrowUp ||
          event.logicalKey == LogicalKeyboardKey.arrowDown;
      if (isArrow && (event is KeyDownEvent || event is KeyRepeatEvent)) {
        // Atalho direcional só HUD escondido (regra Leandro
        // 24/12/2026). Visível: botão focado = travessia
        // normal das barras (handlers próprios); sem botão,
        // seta só entra nos controles, sem seek.
        switch (playerTvArrowAction(
          controlsVisible: _controlsVisible,
          playerNodeFocused: _playerFocusNode.hasPrimaryFocus,
          key: event.logicalKey,
          pendingSeek: _pendingSeekTarget != null,
        )) {
          case TvArrowAction.seekBack:
            _queueTvSeek(-1);
            _showControlsAndFocusTimeline();
          case TvArrowAction.seekForward:
            _queueTvSeek(1);
            _showControlsAndFocusTimeline();
          case TvArrowAction.showControls:
          case TvArrowAction.focusControls:
            if (event is KeyDownEvent) _showControlsAndFocusBottom();
          case TvArrowAction.traverse:
          case TvArrowAction.none:
            return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      }
      // Teclas de mídia do controle são básicas: valem mesmo
      // com os atalhos desligados.
      if (event is KeyDownEvent &&
          (event.logicalKey == LogicalKeyboardKey.mediaPlayPause ||
              event.logicalKey == LogicalKeyboardKey.mediaPlay ||
              event.logicalKey == LogicalKeyboardKey.mediaPause)) {
        _togglePlayPauseWithFeedback();
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.mediaRewind) {
        _queueTvSeek(-1);
        _showControlsAndFocusTimeline();
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.mediaFastForward) {
        _queueTvSeek(1);
        _showControlsAndFocusTimeline();
        return KeyEventResult.handled;
      }
      {
        if (appSettings.remoteShortcutsEnabled &&
            isPlayerRemoteOptionsKey(event.logicalKey)) {
          if (event is KeyDownEvent) _openRemoteOptions();
          return KeyEventResult.handled;
        }
        // OK curto sem botão focado toca/pausa sempre (básico);
        // segurar pra opções só com atalhos ligados.
        if (isPlayerRemoteOkKey(event.logicalKey) &&
            _playerFocusNode.hasPrimaryFocus) {
          if (event is KeyDownEvent) {
            _okHoldFired = false;
            _okHoldTimer?.cancel();
            // Segurar OK só MARCA o toque longo; o comando sai
            // ao SOLTAR. Disparar com o botão ainda apertado
            // fazia o soltar cair como OK na tela/menu que
            // abriu (Leandro, 21/12/2026).
            _okHoldTimer = Timer(const Duration(milliseconds: 600), () {
              _okHoldFired = true;
            });
          } else if (event is KeyUpEvent) {
            _okHoldTimer?.cancel();
            if (_okHoldFired && appSettings.remoteShortcutsEnabled) {
              _openRemoteOptions();
            } else {
              _togglePlayPauseWithFeedback();
            }
            _okHoldFired = false;
          }
          return KeyEventResult.handled;
        }
      }
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!playerShortcutsAllowed(
      tvLayout: tvLayout,
      keyboardEnabled: appSettings.keyboardShortcutsEnabled,
      remoteEnabled: appSettings.remoteShortcutsEnabled,
    )) {
      // Atalhos desligados: só o básico de sair — Esc fecha
      // painel ou sai da tela cheia, como o voltar.
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        if (_panel != _PlayerPanel.none) {
          _closePanel();
          return KeyEventResult.handled;
        }
        if (_fullscreen) {
          _toggleFullscreen();
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    }
    final shortcut = playerShortcutFor(event.logicalKey, tvLayout: tvLayout);
    if (shortcut == null) return KeyEventResult.ignored;
    // Atalho por contexto (ver playerShortcutAllowedInContext):
    // painel/pergunta/erro/campo de texto na frente e HUD
    // visível desligam o atalho que não faz sentido ali.
    final focusContext = FocusManager.instance.primaryFocus?.context;
    final editingText =
        focusContext != null &&
        (focusContext.widget is EditableText ||
            focusContext.findAncestorWidgetOfExactType<EditableText>() != null);
    if (!playerShortcutAllowedInContext(
      shortcut: shortcut,
      key: event.logicalKey,
      controlsVisible: _controlsVisible,
      panelOpen: _panel != _PlayerPanel.none,
      blocked: _resumePromptAt != null || _error != null,
      editingText: editingText,
      playerNodeFocused: _playerFocusNode.hasPrimaryFocus,
    )) {
      return KeyEventResult.ignored;
    }
    switch (shortcut) {
      case PlayerShortcut.playPause:
        _guard(_enginePlayOrPause);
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
      case PlayerShortcut.channelsPanel:
        if (widget.channelListPanelBuilder != null) {
          _togglePanel(_PlayerPanel.channels);
        }
      case PlayerShortcut.sourcesPanel:
        if (widget.sourcesPanelBuilder == null) {
          return KeyEventResult.ignored;
        }
        _togglePanel(_PlayerPanel.sources);
      case PlayerShortcut.audioPanel:
        _togglePanel(_PlayerPanel.audio);
      case PlayerShortcut.subtitlesPanel:
        _togglePanel(_PlayerPanel.subtitles);
      case PlayerShortcut.aspectPanel:
        _togglePanel(_PlayerPanel.aspect);
      case PlayerShortcut.seekStart:
        if (!widget.item.isLive) {
          _guard(() => _engineSeek(Duration.zero));
        }
        _poke();
      case PlayerShortcut.seekEnd:
        if (!widget.item.isLive && _duration > Duration.zero) {
          _guard(() => _engineSeek(_duration));
        }
        _poke();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    _scheduleTvFocusRecovery();
    final accent = appSettings.playerAccent;
    final compact = playerCompactLayout(MediaQuery.sizeOf(context));
    // Duplo toque desligado no compacto: nem registra o
    // reconhecedor, e o toque simples alterna o HUD na hora
    // (sem esperar descartar o duplo). Fora do compacto o
    // duplo fica pelo mouse (tela cheia); toque duplo com o
    // interruptor desligado cai no ignore do doubleTapAction.
    final doubleTapRegistered = appSettings.gestureDoubleTap || !compact;
    return Scaffold(
      // Fundo escuro fixo: não segue o tema claro/escuro.
      backgroundColor: Colors.black,
      body: PopScope(
        // Voltar em camadas: painel aberto fecha o painel;
        // na TV com a interface visível, o primeiro voltar só
        // esconde a interface (vídeo continua) e o segundo
        // sai. Fora da TV, voltar sai como sempre.
        canPop:
            _resumePromptAt != null ||
            (!_backGuardActive &&
                !_hudAutoHideReflexActive &&
                _pendingSeekTarget == null &&
                _panel == _PlayerPanel.none &&
                !(appSettings.effectiveLayout == LayoutMode.tv &&
                    _controlsVisible)),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          // Entrega dupla do mesmo aperto (a tecla já
          // consumiu a camada): ignora, não fecha.
          if (_backGuardActive) return;
          _consumeBackLayer();
        },
        child: Focus(
          focusNode: _playerFocusNode,
          autofocus: true,
          onKeyEvent: _onPlayerKey,
          child: MouseRegion(
            // Cursor some junto com o HUD parado; mexer traz
            // os dois de volta (Leandro, 18/12/2026).
            cursor: _controlsVisible
                ? SystemMouseCursors.basic
                : SystemMouseCursors.none,
            onHover: (_) => _poke(),
            // Gesto do vídeo mora SÓ na camada do vídeo (primeiro
            // filho da pilha), nunca envolvendo o HUD: clique
            // duplo no botão/barra/painel é do controle, não
            // vira tela cheia (Leandro, 25/12/2026, clicando
            // várias vezes no tocar/pausar pra caçar o frame).
            // Barra/painel por cima acertam o toque antes e a
            // pilha não entrega pra camada de baixo; área livre
            // do meio atravessa e cai no vídeo.
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: Listener(
                    // Scroll livre sobre o vídeo = volume. Sobre
                    // a barra do tempo = tempo; sobre a de
                    // volume = volume (Listeners do HUD). Sobre
                    // barra/painel não é gesto do vídeo.
                    onPointerSignal: _onScrollVolume,
                    child: GestureDetector(
                      // Opaco: letterbox também é área do vídeo.
                      behavior: HitTestBehavior.opaque,
                      // Simples: esquerdo do mouse pausa/toca,
                      // toque alterna controles, painel aberto
                      // fecha (ver singleTapAction). Com o duplo
                      // junto, a arena segura o simples até
                      // descartar o duplo: tela cheia sem piscar.
                      onTap: _onVideoTap,
                      // Dois cliques do mouse = tela cheia; toque
                      // duplo nos lados avança/volta 10s, no
                      // centro pausa. Só na área livre do vídeo.
                      onDoubleTapDown: doubleTapRegistered
                          ? _onDoubleTapDown
                          : null,
                      onDoubleTap: doubleTapRegistered ? () {} : null,
                      child: _useNativeTvPlayer
                          // Tela nativa da TV por cima: aqui só
                          // fundo preto, nenhuma PlatformView/
                          // composição híbrida disputando.
                          ? const ColoredBox(color: Colors.black)
                          : _usingMedia3
                          // Estrutura FIXA sempre: trocar
                          // Caber<->16:9 mudava a árvore e
                          // recriava PlatformView+ExoPlayer,
                          // matando a reprodução. Só a razão
                          // muda; a Surface é a mesma.
                          ? Center(
                              child: AspectRatio(
                                aspectRatio:
                                    _aspectMode.aspectRatio ??
                                    (MediaQuery.sizeOf(context).width /
                                        MediaQuery.sizeOf(context).height),
                                // PlatformView fora da travessia:
                                // ela roubava o foco do HUD na
                                // TCL e as setas caíam no vazio.
                                child: ExcludeFocus(
                                  child: Media3PlayerView(
                                    controller: _media3,
                                    weakTv: AppSettings.weakDevice,
                                    live: widget.item.isLive,
                                  ),
                                ),
                              ),
                            )
                          : RepaintBoundary(
                              child: ClipRect(
                                child: Transform.scale(
                                  scale: _aspectZoom,
                                  child: Video(
                                    controller: _controller,
                                    controls: NoVideoControls,
                                    fit: _aspectMode.boxFit,
                                    aspectRatio: _aspectMode.aspectRatio,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
                // Véu do brilho do gesto (ver
                // playerBrightnessVeilAlpha): só sobre o
                // vídeo, HUD e painéis ficam por cima.
                if (playerBrightnessVeilAlpha(_brightness) != 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color:
                            (playerBrightnessVeilAlpha(_brightness) < 0
                                    ? Colors.black
                                    : Colors.white)
                                .withValues(
                                  alpha: playerBrightnessVeilAlpha(_brightness)
                                      .abs(),
                                ),
                      ),
                    ),
                  ),
                if ((_attemptNotice != null || _ramNoticeShown) &&
                    _error == null)
                  Positioned(
                    top: 64,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: PoteSpace.md,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: PoteSpace.md,
                          vertical: PoteSpace.xs,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_attemptNotice != null) ...[
                              if (AppSettings.weakDevice)
                                const Icon(
                                  Icons.hourglass_top,
                                  color: Colors.white,
                                  size: 14,
                                )
                              else
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                              const SizedBox(width: PoteSpace.xs),
                            ] else ...[
                              const Icon(
                                Icons.memory_outlined,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: PoteSpace.xs),
                            ],
                            Flexible(
                              child: Text(
                                _attemptNotice ??
                                    'RAM apertada: uma fonte mais leve '
                                        'pode tocar melhor',
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            if (_attemptNotice == null) ...[
                              const SizedBox(width: PoteSpace.xs),
                              // Dispensável no controle (↑ da
                              // barra de baixo chega aqui) e no
                              // toque; não repete na sessão.
                              Focus(
                                canRequestFocus: false,
                                onKeyEvent: _onFloatingKey,
                                child: IconButton(
                                  focusNode: _ramNoticeFocusNode,
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                  tooltip: 'Dispensar aviso',
                                  visualDensity: VisualDensity.compact,
                                  style:
                                      IconButton.styleFrom(
                                        backgroundColor: Colors.white12,
                                      ).copyWith(
                                        overlayColor:
                                            WidgetStateProperty.resolveWith(
                                              (states) =>
                                                  appSettings.showFocusRing &&
                                                      states.contains(
                                                        WidgetState.focused,
                                                      )
                                                  ? Colors.white.withValues(
                                                      alpha: PoteAlpha.focusTv,
                                                    )
                                                  : null,
                                            ),
                                      ),
                                  onPressed: _dismissRamNotice,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_error == null &&
                    (_spinnerShown || (!_opened && _buffering)))
                  Center(
                    child: AppSettings.weakDevice
                        // Spinner animado rasteriza a 60fps
                        // sobre a composição híbrida justamente
                        // no buffering, quando a TCL menos pode.
                        ? Icon(Icons.hourglass_top, color: accent, size: 36)
                        : CircularProgressIndicator(color: accent),
                  ),
                if (_error != null) _errorBox(),
                // Diálogo de continuar aberto: HUD fora da
                // travessia de foco (IgnorePointer só bloqueia
                // toque; o controle continuava preso atrás).
                if (_controlsVisible ||
                    _panel != _PlayerPanel.none ||
                    appSettings.effectiveLayout != LayoutMode.tv)
                  ExcludeFocus(
                    excluding: _resumePromptAt != null,
                    child: AnimatedOpacity(
                      opacity: _controlsVisible && _resumePromptAt == null
                          ? 1
                          : 0,
                      duration: appSettings.effectiveLayout == LayoutMode.tv
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      child: IgnorePointer(
                        ignoring: !_controlsVisible || _resumePromptAt != null,
                        child: Column(
                          children: [
                            _topBar(accent),
                            const Spacer(),
                            if (_torrentResolution != null) _torrentHudPill(),
                            if (_panel != _PlayerPanel.none &&
                                !_fullScreenPanels)
                              _panelBox(accent),
                            _bottomBar(accent),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_panel != _PlayerPanel.none && _fullScreenPanels)
                  Positioned.fill(child: _panelBox(accent)),
                // Botões grandes no centro (compacto, HUD
                // visível): anterior/play/próximo com
                // episódios, senão -10/play/+10; live só play.
                // Na TV não: play/pause central é desnecessário
                // no controle (OK e barra de baixo resolvem) e
                // só roubava foco/quadros (Leandro, 21/12/2026).
                if (compact &&
                    _controlsVisible &&
                    appSettings.effectiveLayout != LayoutMode.tv &&
                    _panel == _PlayerPanel.none &&
                    _error == null)
                  AnimatedOpacity(
                    opacity: _controlsVisible && _resumePromptAt == null
                        ? 1
                        : 0,
                    duration: const Duration(milliseconds: 250),
                    child: IgnorePointer(
                      ignoring: !_controlsVisible || _resumePromptAt != null,
                      child: Center(child: _centerControls()),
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
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                // Pular abertura nunca sobre painel aberto.
                if (appSettings.skipMode == SkipMode.button &&
                    _activeSegment != null &&
                    _panel == _PlayerPanel.none)
                  _skipButton(),
                // Aviso do arrasto em andamento (brilho/
                // volume com %, seek com o tempo alvo).
                if (_showNextCard) _nextEpisodeCard(),
                if (_dragGesture != null)
                  Positioned(
                    left: _dragGesture == PlayerDragGesture.brightness
                        ? 28
                        : null,
                    right: _dragGesture == PlayerDragGesture.volume ? 28 : null,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: IgnorePointer(child: _dragOverlay(accent)),
                    ),
                  ),
                // Aviso rápido do gesto/atalho (±10s, mudo...).
                if (_feedback != null && _dragGesture == null)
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
                              _feedback!.$1,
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
                if (_resumePromptAt != null) _resumePrompt(),
                // Anota tipo/botão do pointer down pro onTap
                // decidir (singleTapAction) e acompanha o
                // arrasto dos gestos: translúcido, fora da
                // arena, não rouba gesto de botão, painel,
                // slider nem scroll.
                Positioned.fill(
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: _onDragPointerDown,
                    onPointerMove: _onDragPointerMove,
                    onPointerUp: _onDragPointerUp,
                    onPointerCancel: (event) {
                      if (event.pointer == _dragPointer) _cancelDrag();
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Botões grandes do centro no compacto (0.0.56): com
  /// episódio anterior/próximo, eles ladeiam o play; sem
  /// episódios, -10/+10; live, só o play. Alvo de toque
  /// generoso, fundo translúcido como o resto do HUD.
  Widget _centerControls() {
    final previous = _previousEpisode;
    final next = _nextEpisode;
    final hasEpisodes = previous != null || next != null;
    Widget side(IconData icon, String tooltip, VoidCallback? onPressed) {
      return IconButton(
        icon: Icon(
          icon,
          color: onPressed == null
              ? Colors.white.withValues(alpha: PoteAlpha.focus)
              : Colors.white,
          size: 34,
        ),
        style: IconButton.styleFrom(
          backgroundColor: onPressed == null
              ? Colors.black.withValues(alpha: PoteAlpha.selected)
              : Colors.black.withValues(alpha: PoteAlpha.pressed),
          fixedSize: const Size(64, 64),
        ),
        tooltip: tooltip,
        onPressed: onPressed == null
            ? null
            : () {
                onPressed();
                _poke();
              },
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasEpisodes)
          side(
            Icons.skip_previous,
            'Episódio anterior',
            previous == null ? null : () => _chooseEpisode(previous),
          )
        else if (!widget.item.isLive)
          side(Icons.replay_10, 'Voltar 10s', () {
            final target = _position - const Duration(seconds: 10);
            _guard(
              () =>
                  _engineSeek(target < Duration.zero ? Duration.zero : target),
            );
          }),
        const SizedBox(width: 28),
        IconButton(
          icon: Icon(
            _playing ? Icons.pause : Icons.play_arrow,
            color: Colors.white,
            size: 44,
          ),
          style: IconButton.styleFrom(
            backgroundColor: Colors.black54,
            fixedSize: const Size(76, 76),
          ),
          tooltip: _playing ? 'Pausar' : 'Tocar',
          onPressed: () {
            if (_playing) unawaited(_save(report: true));
            _guard(_enginePlayOrPause);
            _poke();
          },
        ),
        const SizedBox(width: 28),
        if (hasEpisodes)
          side(
            Icons.skip_next,
            'Próximo episódio',
            next == null ? null : () => _chooseEpisode(next),
          )
        else if (!widget.item.isLive)
          side(Icons.forward_10, 'Avançar 10s', () {
            var target = _position + const Duration(seconds: 10);
            if (_duration > Duration.zero && target > _duration) {
              target = _duration;
            }
            _guard(() => _engineSeek(target));
          }),
      ],
    );
  }

  /// Aviso central do arrasto: ícone + valor; brilho/volume
  /// com barrinha, seek com tempo alvo e o salto (+/-).
  Widget _dragOverlay(Color accent) {
    final (icon, label, fraction) = switch (_dragGesture!) {
      PlayerDragGesture.brightness => (
        Icons.brightness_6_outlined,
        'Brilho ${_dragValue.round()}%',
        _dragValue / 100,
      ),
      PlayerDragGesture.volume => (
        _dragValue == 0 ? Icons.volume_off : Icons.volume_up,
        'Volume ${_dragValue.round()}%',
        _dragValue / 100,
      ),
      PlayerDragGesture.seek => (
        (_dragSeekTarget ?? _position) >= _dragStartPosition
            ? Icons.fast_forward
            : Icons.fast_rewind,
        '${_fmt(_dragSeekTarget ?? _position)}'
            '${_duration > Duration.zero ? ' / ${_fmt(_duration)}' : ''}'
            '  (${_seekDeltaLabel()})',
        _duration > Duration.zero
            ? (_dragSeekTarget ?? _position).inMilliseconds /
                  _duration.inMilliseconds
            : 0.0,
      ),
    };
    final vertical = _dragGesture != PlayerDragGesture.seek;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(appSettings.geoRadius(16)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: vertical
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${_dragValue.round()}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 150,
                    width: 6,
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: LinearProgressIndicator(
                        value: fraction.clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: Colors.white24,
                        valueColor: AlwaysStoppedAnimation(accent),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Icon(icon, color: Colors.white, size: 26),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: 36),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: 160,
                    child: LinearProgressIndicator(
                      value: fraction.clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: Colors.white24,
                      valueColor: AlwaysStoppedAnimation(accent),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  String _seekDeltaLabel() {
    final delta =
        (_dragSeekTarget ?? _position).inSeconds - _dragStartPosition.inSeconds;
    if (delta == 0) return '0s';
    final sign = delta > 0 ? '+' : '−';
    return '$sign${_fmt(Duration(seconds: delta.abs()))}';
  }

  /// Pergunta continuar/começar do início, dentro do player
  /// e antes de tocar (Leandro, 17/12/2026). Foco inicial no
  /// Continuar (controle/teclado), botões grandes pra toque e
  /// mouse; voltar fecha o player como sempre.
  Widget _resumePrompt() {
    final at = _resumePromptAt!;
    final accent = Theme.of(context).colorScheme.primary;
    void choose(bool keep) {
      final c = _resumeChoice;
      if (c != null && !c.isCompleted) c.complete(keep);
    }

    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: PoteSpace.dialogMaxWidth,
            ),
            // Setas alternam os dois botões e nunca escapam
            // pro HUD atrás; OK ativa o focado (botão nativo).
            child: Focus(
              canRequestFocus: false,
              onKeyEvent: (node, event) {
                if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                  return KeyEventResult.ignored;
                }
                final key = event.logicalKey;
                if (key == LogicalKeyboardKey.arrowDown ||
                    key == LogicalKeyboardKey.arrowRight) {
                  _resumeRestartFocusNode.requestFocus();
                  return KeyEventResult.handled;
                }
                if (key == LogicalKeyboardKey.arrowUp ||
                    key == LogicalKeyboardKey.arrowLeft) {
                  _resumeContinueFocusNode.requestFocus();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: Card(
                margin: const EdgeInsets.all(20),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.history, color: accent, size: 26),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Continuar de onde parou?',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Você parou em ${formatResumeTime(at)}'
                        '${_duration > Duration.zero ? ' de ${formatResumeTime(_duration)}' : ''}.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        focusNode: _resumeContinueFocusNode,
                        autofocus: true,
                        style:
                            FilledButton.styleFrom(
                              minimumSize: Size(
                                0,
                                appSettings.isTvLayout ? 52 : 44,
                              ),
                            ).copyWith(
                              side: WidgetStateProperty.resolveWith(
                                (states) =>
                                    appSettings.showFocusRing &&
                                        states.contains(WidgetState.focused)
                                    ? const BorderSide(
                                        color: Colors.white,
                                        width: 3,
                                      )
                                    : const BorderSide(
                                        color: Colors.transparent,
                                        width: 3,
                                      ),
                              ),
                            ),
                        onPressed: () => choose(true),
                        icon: const Icon(Icons.play_arrow),
                        label: Text('Continuar em ${formatResumeTime(at)}'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        focusNode: _resumeRestartFocusNode,
                        style:
                            OutlinedButton.styleFrom(
                              minimumSize: Size(
                                0,
                                appSettings.isTvLayout ? 52 : 44,
                              ),
                            ).copyWith(
                              side: WidgetStateProperty.resolveWith(
                                (states) =>
                                    appSettings.showFocusRing &&
                                        states.contains(WidgetState.focused)
                                    ? const BorderSide(
                                        color: Colors.white,
                                        width: 3,
                                      )
                                    : const BorderSide(
                                        color: Colors.transparent,
                                        width: 3,
                                      ),
                              ),
                            ),
                        onPressed: () => choose(false),
                        icon: const Icon(Icons.replay),
                        label: const Text('Começar do início'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorBox() {
    _errorSlot = 0;
    _errorOrder = [];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(PoteSpace.lg),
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
            const SizedBox(height: 8),
            Text(
              (_error ?? '').split('\n').skip(1).join('\n'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            Focus(
              canRequestFocus: false,
              onKeyEvent: _onErrorKey,
              child: Wrap(
                spacing: PoteSpace.sm,
                runSpacing: PoteSpace.sm,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    focusNode: _nextErrorNode(),
                    autofocus: true,
                    // Retoma de onde o erro interrompeu, não do zero.
                    onPressed: () =>
                        _open(resumeAt: _errorResumeAt, continuation: true),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Tentar de novo'),
                  ),
                  if (widget.sourcesPanelBuilder != null)
                    OutlinedButton.icon(
                      focusNode: _nextErrorNode(),
                      onPressed: () => _togglePanel(_PlayerPanel.sources),
                      icon: const Icon(Icons.list_alt, size: 16),
                      label: const Text('Trocar de fonte'),
                    ),
                  if (appSettings.errorReportsEnabled)
                    OutlinedButton.icon(
                      focusNode: _nextErrorNode(),
                      onPressed: _reportError,
                      icon: const Icon(Icons.bug_report_outlined, size: 16),
                      label: const Text('Relatar no GitHub'),
                    ),
                  OutlinedButton(
                    focusNode: _nextErrorNode(),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Voltar'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Topo: sombra/gradiente só atrás do título, pra contraste.
  /// Legendas externas conhecidas (da fonte + busca nas
  /// extensões já feita), no formato que o receiver aceita.
  List<CastSubtitle> get _castSubtitles {
    final seen = <String>{};
    final out = <CastSubtitle>[];
    void add(ExternalSubtitle s) {
      if (seen.add(s.url)) {
        out.add(CastSubtitle(lang: s.lang, url: s.url, label: s.lang));
      }
    }

    _source.externalSubtitles.forEach(add);
    _extSubsResult?.subtitles.forEach(add);
    return out;
  }

  CastMediaItem _castItem() {
    final subs = _castSubtitles;
    final active = subs.indexWhere((s) => s.url == _selectedExtSubUrl);
    return CastMediaItem(
      url: _source.url ?? '',
      title: _title,
      subtitle: _source.addonName,
      posterUrl: widget.item.posterUrl,
      contentType: castContentType(
        _source.url ?? '',
        filename: _source.filename,
      ),
      live: widget.item.isLive,
      durationMs: _duration.inMilliseconds,
      subtitles: subs,
      activeSubtitleIndex: active,
    );
  }

  Future<void> _resumeAfterCast() async {
    if (!mounted || widget.ephemeral) return;
    await _engineSeek(_position);
    await _enginePlay();
    _poke();
  }

  /// Próxima fonte HTTP da fila de tentativas (hierarquia já
  /// ordenada); fila vazia busca uma vez pelo loader, igual
  /// à falha do player local.
  Future<StreamSource?> _castNextFallback() async {
    StreamSource? pop() {
      while (_attemptQueue.isNotEmpty) {
        final next = _attemptQueue.removeAt(0);
        if (sameSourceIdentity(next, _source)) continue;
        if (!next.automaticPlayable || isSourceDead(next)) continue;
        if (sourceHostCoolingDown(next)) continue;
        return next;
      }
      return null;
    }

    final queued = pop();
    if (queued != null) return queued;
    final loader = widget.fallbackLoader;
    if (loader == null || _fallbackLoadTried) return null;
    _fallbackLoadTried = true;
    try {
      final loaded = await loader().timeout(const Duration(seconds: 30));
      _attemptQueue.addAll(
        loaded.where(
          (src) =>
              src.automaticPlayable &&
              !sameSourceIdentity(src, _source) &&
              !isSourceDead(src) &&
              !sourceHostCoolingDown(src),
        ),
      );
    } catch (_) {
      return null;
    }
    return mounted ? pop() : null;
  }

  /// Laço da troca automática no cast: formato/codec desce a
  /// hierarquia sem repetir a recusada, timeout/lentidão
  /// tenta a mesma até a 3ª vez, falha de sessão para.
  /// [attempt] carrega a fonte atual ([_source]) na TV.
  Future<bool> _castAttemptWithFallback(
    Future<({bool ok, bool timedOut, String? error})> Function() attempt,
  ) async {
    if (_castAutoSwitching) return false;
    _castAutoSwitching = true;
    try {
      var attemptCount = 0;
      while (true) {
        attemptCount++;
        final result = await attempt();
        if (!mounted) return result.ok;
        if (result.ok) return true;
        final kind = castFailureKind(
          result.error ??
              CastService.instance.lastConnectError ??
              _castState.error,
          timedOut: result.timedOut,
        );
        final hasNext =
            _attemptQueue.isNotEmpty ||
            (widget.fallbackLoader != null && !_fallbackLoadTried);
        final action = castFallbackAction(
          kind: kind,
          attempt: attemptCount,
          hasNext: hasNext,
        );
        if (action == CastFallbackAction.retrySame) {
          _showFeedback(
            Icons.cast,
            'A TV demorou pra responder nesta fonte — tentativa '
            '${attemptCount + 1} de $castTimeoutMaxAttempts na '
            'mesma fonte…',
          );
          continue;
        }
        if (action == CastFallbackAction.giveUp) return false;
        markSourceDead(_source);
        final next = await _castNextFallback();
        if (!mounted) return false;
        if (next == null) {
          _showFeedback(
            Icons.cast,
            'A TV recusou esta fonte e não há outra na '
            'hierarquia pra tentar — toque em Fontes pra '
            'escolher manualmente, sem desconectar.',
          );
          return false;
        }
        _showFeedback(
          Icons.cast,
          castAutoSwitchNotice(
            kind: kind,
            nextLabel: '${next.addonName} · ${next.quality.label}',
          ),
        );
        widget.onSourceChanged?.call(next);
        setState(() {
          _source = next;
          _error = null;
        });
        _castHandledErrorKey = null;
        attemptCount = 0;
      }
    } finally {
      _castAutoSwitching = false;
    }
  }

  /// Recusa/lentidão depois do load "ok" (estado idle com
  /// erro, ou buffering sem fim): mesma troca automática,
  /// continuando da posição conhecida.
  void _watchCastHealth(CastPlaybackState state) {
    if (state.playerState == 'playing') {
      _castHandledErrorKey = null;
      _castBufferingWatchdog?.cancel();
      _castBufferingWatchdog = null;
      return;
    }
    final canRecover =
        _castRecoverArmed &&
        state.connected &&
        !_castAutoSwitching &&
        (_source.url ?? '').isNotEmpty &&
        !_source.isP2p;
    if (!canRecover) {
      if (state.playerState != 'buffering') {
        _castBufferingWatchdog?.cancel();
        _castBufferingWatchdog = null;
      }
      return;
    }
    if (state.playerState == 'buffering') {
      _castBufferingWatchdog ??= Timer(const Duration(seconds: 30), () {
        _castBufferingWatchdog = null;
        if (!mounted ||
            _castState.playerState != 'buffering' ||
            !_castState.connected) {
          return;
        }
        unawaited(_recoverCastFailure(timedOut: true));
      });
      return;
    }
    _castBufferingWatchdog?.cancel();
    _castBufferingWatchdog = null;
    final error = state.error?.trim() ?? '';
    if (state.playerState == 'idle' && error.isNotEmpty) {
      final key = '${_source.addonId}|${_source.url}|$error';
      if (_castHandledErrorKey == key) return;
      _castHandledErrorKey = key;
      unawaited(_recoverCastFailure(error: error));
    }
  }

  Future<void> _recoverCastFailure({
    String? error,
    bool timedOut = false,
  }) async {
    if (_castAutoSwitching) return;
    final at = widget.item.isLive
        ? 0
        : castSwitchPositionMs(
            receiverPositionMs: _castState.positionMs,
            lastKnownPositionMs: _position.inMilliseconds,
          );
    var first = true;
    final ok = await _castAttemptWithFallback(() async {
      if (first) {
        first = false;
        return (ok: false, timedOut: timedOut, error: error);
      }
      try {
        final loaded = await CastService.instance
            .loadSource(item: _castItem(), positionMs: at)
            .timeout(const Duration(seconds: 30));
        return (ok: loaded, timedOut: false, error: null);
      } on TimeoutException {
        return (ok: false, timedOut: true, error: null);
      }
    });
    if (!mounted) return;
    if (ok) {
      _showFeedback(
        Icons.cast_connected,
        'Fonte trocada na TV, continuando de '
        '${formatResumeTime(Duration(milliseconds: at))}',
      );
    }
    _poke();
  }

  /// Botão Cast: lista aparelhos da rede (descoberta leva um
  /// instante), avisa os riscos da fonte e conecta já
  /// carregando na posição atual. Player local pausa.
  Future<void> _openCastDialog() async {
    _poke();
    if (_castState.connected) {
      await _showCastControls();
      return;
    }
    final warnings = castSourceWarnings(
      url: _source.url,
      notWebReady: _source.notWebReady,
      hasHeaders: _source.httpHeaders.isNotEmpty,
      filename: _source.filename,
      subtitleUrls: [for (final s in _castSubtitles) s.url],
    );
    var devices = await CastService.instance.startDiscovery();
    if (!mounted) return;
    final chosen = await showDialog<CastDevice>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          // Descoberta é assíncrona: relê a lista algumas vezes
          // enquanto o diálogo estiver aberto.
          Future<void>.delayed(const Duration(seconds: 2), () async {
            final found = await CastService.instance.startDiscovery();
            if (dialogContext.mounted && found.length != devices.length) {
              devices = found;
              setDialogState(() {});
            }
          });
          return AlertDialog(
            title: const Text('Transmitir para'),
            content: SizedBox(
              width: PoteSpace.dialogMaxWidth,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final warning in warnings)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                warning,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (devices.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Procurando aparelhos na rede… '
                                'Chromecast ou TV com Cast, no mesmo Wi-Fi.',
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final device in devices)
                        ListTile(
                          leading: const Icon(Icons.cast),
                          title: Text(device.name),
                          subtitle: device.description == null
                              ? null
                              : Text(device.description!),
                          onTap: () => Navigator.of(dialogContext).pop(device),
                        ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
            ],
          );
        },
      ),
    );
    await CastService.instance.stopDiscovery();
    if (chosen == null || !mounted) return;
    if ((_source.url ?? '').isEmpty) {
      _showFeedback(Icons.cast, 'Fonte sem endereço pra transmitir');
      return;
    }
    await _enginePause();
    _castRecoverArmed = true;
    final ok = await _castAttemptWithFallback(() async {
      try {
        final loaded = await CastService.instance
            .connectAndLoad(
              deviceId: chosen.id,
              queue: [_castItem()],
              positionMs: widget.item.isLive ? 0 : _position.inMilliseconds,
            )
            .timeout(const Duration(seconds: 30));
        return (ok: loaded, timedOut: false, error: null);
      } on TimeoutException {
        return (
          ok: _castState.connected,
          timedOut: !_castState.connected,
          error: null,
        );
      }
    });
    if (!mounted) return;
    if (!ok) {
      _castRecoverArmed = false;
      _showFeedback(
        Icons.cast,
        _castState.error ??
            CastService.instance.lastConnectError ??
            'Não consegui transmitir pra ${chosen.name}',
      );
      await _enginePlay();
    } else {
      _showFeedback(Icons.cast_connected, 'Transmitindo pra ${chosen.name}');
      _poke();
    }
  }

  /// Controles da transmissão: tocar/pausar, ±10s, volume,
  /// Fontes (troca sem desconectar, continuando de onde a TV
  /// parou), áudio/legenda só se o receptor declarar, fila
  /// (quando há mais de um item) e encerrar (retoma no
  /// celular de onde a TV parou).
  Future<void> _showCastControls() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StreamBuilder<CastPlaybackState>(
        // Estado ao vivo: antes o diálogo lia uma foto do estado
        // ao abrir e posição/play/volume só mudavam se o player
        // atrás reconstruísse.
        stream: CastService.instance.states,
        initialData: _castState,
        builder: (context, snapshot) {
          final state = snapshot.data ?? _castState;
          return AlertDialog(
            title: Text(
              'Transmitindo pra ${state.deviceName ?? 'TV'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            content: SizedBox(
              width: PoteSpace.dialogMaxWidth,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: PoteSpace.sm),
                    // Mesmo controle remoto da tela de transmitir
                    // direto: linha do tempo, transporte alinhado,
                    // volume, Fontes e faixas declaradas num
                    // molde só. Fontes fecha o diálogo e abre o
                    // painel do player; escolher lá troca na TV
                    // sem desconectar (ver _switchSource).
                    CastRemoteControls(
                      state: state,
                      onSources: widget.sourcesPanelBuilder == null
                          ? null
                          : () {
                              Navigator.of(dialogContext).pop();
                              _togglePanel(_PlayerPanel.sources);
                            },
                      onQueuePrevious: state.queueLength > 1
                          ? () =>
                                unawaited(CastService.instance.queuePrevious())
                          : null,
                      onQueueNext: state.queueLength > 1
                          ? () => unawaited(CastService.instance.queueNext())
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  unawaited(CastService.instance.disconnect());
                  Navigator.of(dialogContext).pop();
                },
                child: const Text('Encerrar transmissão'),
              ),
              FilledButton.tonal(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Fechar'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Seeds/peers/velocidade do torrent no HUD (Leandro,
  /// 28/12/2026): pílula compacta acima da barra de baixo,
  /// só com o HUD visível, fora da travessia do controle e
  /// sem roubar toque. Motor local mostra os números vivos
  /// de 1 em 1 segundo; debrid/servidor não têm esses
  /// números aqui (devolvem HTTP pronto), então a pílula
  /// mostra o modo e os seeders que a fonte declarou, sem
  /// inventar velocidade.
  Widget _torrentHudPill() {
    final resolution = _torrentResolution!;
    Widget pill(String text) => Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: IgnorePointer(
          child: ExcludeFocus(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.hub_outlined,
                      color: Colors.white70,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final liveStats = resolution.liveStats;
    if (liveStats == null) {
      final seeders = resolution.source.seeders;
      return pill(
        seeders == null
            ? 'Torrent via ${resolution.label}'
            : 'Torrent via ${resolution.label} · '
                  '$seeders ${seeders == 1 ? 'seeder' : 'seeders'} na fonte',
      );
    }
    return ValueListenableBuilder<TorrentLiveStats?>(
      valueListenable: liveStats,
      builder: (context, stats, _) => pill(
        stats == null
            ? resolution.label
            : '${resolution.label} · ${stats.label}',
      ),
    );
  }

  Widget _topBar(Color accent) {
    // Celular em pé: título/voltar/engrenagem abaixo da
    // status bar (área segura superior), gradiente segue
    // atrás dela (Leandro, 20/12/2026).
    final size = MediaQuery.sizeOf(context);
    final portraitMobile =
        size.height > size.width &&
        appSettings.effectiveLayout != LayoutMode.pc &&
        appSettings.effectiveLayout != LayoutMode.tv &&
        (Platform.isAndroid || appSettings.effectiveLayout == LayoutMode.phone);
    final safeTop = portraitMobile ? MediaQuery.paddingOf(context).top : 0.0;
    _topSlot = 0;
    _topOrder = [];
    return Container(
      padding: EdgeInsets.fromLTRB(8, 8 + safeTop, 16, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _onTopBarKey,
        child: Row(
          children: [
            if (!widget.embedded)
              _topIconButton(
                Icons.arrow_back,
                'Voltar',
                () => Navigator.of(context).pop(),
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
                  color: PoteSemantic.liveBackground,
                  borderRadius: BorderRadius.circular(appSettings.geoRadius(4)),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    'AO VIVO',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 8),
            Text(
              _source.addonName,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(width: 12),
            // Relógio atual + hora que termina (na velocidade
            // atual). Live não termina: só o relógio.
            Text(
              _clockLabel(),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                shadows: [Shadow(blurRadius: 6, color: Colors.black)],
              ),
            ),
            // Chromecast: celular envia pra TV e vira controle.
            if (_castButtonVisible) ...[
              const SizedBox(width: 4),
              _topIconButton(
                _castState.connected ? Icons.cast_connected : Icons.cast,
                _castState.connected
                    ? 'Transmitindo pra ${_castState.deviceName ?? 'TV'}'
                    : 'Transmitir pra TV (Chromecast)',
                () => unawaited(_openCastDialog()),
                label: 'Transmitir pra TV',
              ),
            ],
            // Engrenagem: atalhos/gestos por cima do vídeo
            // (quem abriu empilha a tela; voltar retorna aqui).
            // No topo pra não estourar a barra de baixo no
            // compacto. Sem callback, sem botão.
            if (widget.onOpenShortcutSettings != null) ...[
              const SizedBox(width: 4),
              _topIconButton(Icons.settings_outlined, 'Atalhos e gestos', () {
                widget.onOpenShortcutSettings!();
                _poke();
              }),
            ],
          ],
        ),
      ),
    );
  }

  /// Botão da barra de cima com a mesma pintura forte de
  /// foco da barra de baixo (_hudFocusFrame).
  Widget _topIconButton(
    IconData icon,
    String tooltip,
    VoidCallback onPressed, {
    String? label,
  }) {
    final node = _nextTopNode(label ?? tooltip);
    return _hudFocusFrame(
      node,
      IconButton(
        focusNode: node,
        icon: Icon(icon, color: Colors.white, size: 20),
        style: _topButtonStyle(),
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        onPressed: onPressed,
      ),
    );
  }

  ButtonStyle _topButtonStyle() =>
      IconButton.styleFrom(backgroundColor: Colors.black38).copyWith(
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered)
              ? Colors.white.withValues(alpha: 0.16)
              : null,
        ),
      );

  String _clockLabel() {
    final now = DateTime.now();
    final ends = widget.item.isLive
        ? null
        : playbackEndsAt(
            now: now,
            position: _position,
            duration: _duration,
            // Pausado, a estimativa vale pra quando retomar
            // nesta velocidade.
            speed: _speed,
          );
    final clock = formatClock(now);
    return ends == null ? clock : '$clock · termina ${formatClock(ends)}';
  }

  /// Botão flutuante translúcido de pular abertura/encerramento,
  /// à direita, acima da linha do tempo, sem faixa de fundo própria.
  Widget _skipButton() {
    final segment = _activeSegment;
    return Positioned(
      right: 16,
      bottom: 96,
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _onFloatingKey,
        child: FilledButton.icon(
          focusNode: _skipFocusNode,
          style:
              FilledButton.styleFrom(
                backgroundColor: const Color(0xB32A2A2A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                textStyle: const TextStyle(fontSize: 12),
              ).copyWith(
                side: WidgetStateProperty.resolveWith(
                  (states) =>
                      appSettings.showFocusRing &&
                          states.contains(WidgetState.focused)
                      ? const BorderSide(color: Colors.white, width: 2)
                      : const BorderSide(color: Colors.transparent, width: 2),
                ),
                overlayColor: WidgetStateProperty.resolveWith(
                  (states) =>
                      appSettings.showFocusRing &&
                          states.contains(WidgetState.focused)
                      ? Colors.white.withValues(alpha: PoteAlpha.focusTv)
                      : null,
                ),
              ),
          icon: const Icon(Icons.skip_next, size: 16),
          label: Text(segment?.kind.skipLabel ?? 'Pular abertura'),
          onPressed: segment == null
              ? null
              : () {
                  _guard(() => _engineSeek(segment.end));
                  _poke();
                },
        ),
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
    final remaining = _duration - (_pendingSeekTarget ?? _position);
    // Ordem real dos botões desta construção, pra travessia
    // explícita ←/→ da TV (ver _onBottomBarKey).
    _bottomSlot = 0;
    _bottomOrder = [];
    return Container(
      color: const Color(0xCC0A0A0A),
      padding: EdgeInsets.fromLTRB(
        8,
        2,
        8,
        6 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _onBottomBarKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (appSettings.effectiveLayout == LayoutMode.tv)
              SizedBox(
                height: 28,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _focusedHudLabel == null
                      ? const SizedBox.shrink()
                      : Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white12,
                            borderRadius: BorderRadius.circular(
                              appSettings.geoRadius(999),
                            ),
                          ),
                          child: Text(
                            _focusedHudLabel!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                ),
              ),
            Row(
              children: [
                _smallButton(
                  _playing ? Icons.pause : Icons.play_arrow,
                  _playing ? 'Pausar' : 'Tocar',
                  () {
                    if (_playing) _save(report: true);
                    _guard(_enginePlayOrPause);
                  },
                ),
                if (!widget.item.isLive)
                  _smallButton(Icons.replay_10, 'Voltar 10s', () {
                    final target = _position - const Duration(seconds: 10);
                    _guard(
                      () => _engineSeek(
                        target < Duration.zero ? Duration.zero : target,
                      ),
                    );
                  }),
                if (!widget.item.isLive)
                  _smallButton(Icons.forward_10, 'Avançar 10s', () {
                    _guard(
                      () =>
                          _engineSeek(_position + const Duration(seconds: 10)),
                    );
                  }),
                // Tela estreita: sem ícone extra pra barra não
                // estourar; o tempo atual (linha da timeline)
                // abre o mesmo painel ao tocar.
                if (!widget.item.isLive &&
                    MediaQuery.sizeOf(context).width >= 600)
                  _smallButton(
                    Icons.schedule,
                    'Ir para tempo',
                    _openGotoPanel,
                    active: _panel == _PlayerPanel.gotoTime,
                  ),
                if (!widget.item.isLive && _chapters.isNotEmpty)
                  _smallButton(
                    Icons.bookmarks_outlined,
                    'Capítulos',
                    () => _togglePanel(_PlayerPanel.chapters),
                    active: _panel == _PlayerPanel.chapters,
                  ),
                if (_previousEpisode != null)
                  _smallButton(
                    Icons.skip_previous,
                    'Episódio anterior',
                    () => _chooseEpisode(_previousEpisode!),
                  ),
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
                if (widget.channelListPanelBuilder != null)
                  _smallButton(
                    Icons.live_tv_outlined,
                    'Canais',
                    () => _togglePanel(_PlayerPanel.channels),
                    active: _panel == _PlayerPanel.channels,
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
                _smallButton(
                  Icons.high_quality_outlined,
                  'Qualidade',
                  () => _togglePanel(_PlayerPanel.quality),
                  active: _panel == _PlayerPanel.quality,
                ),
                // O ícone é o formato atual, não um genérico:
                // dá pra saber o modo sem abrir o painel, e a
                // legenda nomeia os dois (botão e modo).
                _smallButton(
                  null,
                  'Formato de tela: ${_aspectMode.label}',
                  () => _togglePanel(_PlayerPanel.aspect),
                  active: _panel == _PlayerPanel.aspect,
                  iconWidget: PlayerAspectModeIcon(
                    mode: _aspectMode,
                    size: 20,
                    color: _panel == _PlayerPanel.aspect
                        ? appSettings.playerAccent
                        : Colors.white,
                  ),
                ),
                if (!widget.item.isLive) _speedButton(accent),
                // Tela estreita: sem slider de volume (o ícone
                // vira mudo/som) pra barra não estourar.
                _smallButton(
                  _volume == 0 ? Icons.volume_off : Icons.volume_up,
                  _volume == 0 ? 'Som' : 'Mudo',
                  _toggleMute,
                ),
                // Na TV sem slider de volume: ele prendia ←/→ da
                // navegação e o volume já é o do aparelho/controle.
                if (MediaQuery.sizeOf(context).width >= 600 &&
                    appSettings.effectiveLayout != LayoutMode.tv)
                  Listener(
                    onPointerSignal: _onScrollVolume,
                    child: SizedBox(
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
                          onChanged: _applyVolume,
                        ),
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
                  // Números do tempo não são parada de foco na
                  // TV: ↓ da barra de botões cai só no slider
                  // (Leandro, 22/12/2026). Toque continua valendo.
                  ExcludeFocus(
                    excluding: appSettings.effectiveLayout == LayoutMode.tv,
                    child: Tooltip(
                      message: 'Ir para tempo',
                      child: TextButton(
                        onPressed: _openGotoPanel,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(
                            0,
                            PoteSpace.visualControlHeight,
                          ),
                          tapTargetSize: appSettings.isTvLayout
                              ? MaterialTapTargetSize.padded
                              : MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          _fmt(
                            _seeking
                                ? Duration(milliseconds: _seekValue.round())
                                : _position,
                          ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Listener(
                      onPointerSignal: _onScrollSeek,
                      child: _timeline(accent, total, pos),
                    ),
                  ),
                  Text(
                    '-${_fmt(remaining < Duration.zero ? Duration.zero : remaining)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _speedButton(Color accent) {
    final node = _nextBottomNode('Velocidade');
    return _hudFocusFrame(
      node,
      TextButton(
        focusNode: node,
        onPressed: () => _togglePanel(_PlayerPanel.speed),
        style: TextButton.styleFrom(
          foregroundColor: _panel == _PlayerPanel.speed ? accent : Colors.white,
          backgroundColor: _panel == _PlayerPanel.speed ? Colors.white12 : null,
          padding: EdgeInsets.zero,
          minimumSize: const Size(40, 40),
          fixedSize: const Size(40, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
        ),
        child: Text(
          playerSpeedLabel(_speed),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _smallButton(
    IconData? icon,
    String tooltip,
    VoidCallback onPressed, {
    bool active = false,
    FocusNode? focusNode,
    Widget? iconWidget,
  }) {
    final primary = appSettings.playerAccent;
    final node = focusNode ?? _nextBottomNode(tooltip);
    return _hudFocusFrame(
      node,
      IconButton(
        focusNode: node,
        icon:
            iconWidget ??
            Icon(icon, color: active ? primary : Colors.white, size: 20),
        // Foco = sobreposição clareada do tamanho/formato exato
        // do botão (sem anel): na TV de longe é o que se enxerga
        // na barra de baixo, e o ícone segue legível por cima.
        style:
            IconButton.styleFrom(
              backgroundColor: active ? Colors.white12 : null,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
              ),
            ).copyWith(
              // Foco pintado pelo _hudFocusFrame (forte, sobre
              // o vídeo); aqui só o hover do mouse.
              overlayColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.hovered)
                    ? Colors.white.withValues(alpha: 0.16)
                    : null,
              ),
            ),
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        onPressed: () {
          onPressed();
          _poke();
        },
      ),
    );
  }

  /// Timeline fina com buffer e marcas de abertura/encerramento.
  Widget _timeline(Color accent, double total, double pos) {
    // Engrossar é destaque de foco do controle/teclado;
    // tocar/arrastar no celular/PC não deixa a timeline
    // branca e grossa depois do toque.
    final timelineFocused =
        _timelineFocusNode.hasFocus && appSettings.showFocusRing;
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
            // Marcas de abertura/recap/encerramento
            for (final s in _allSegments)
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
                // Timeline focada se destaca de longe: trilha e
                // polegar maiores + véu branco forte, sem anel.
                trackHeight: timelineFocused ? 8 : 2,
                thumbShape: RoundSliderThumbShape(
                  enabledThumbRadius: timelineFocused ? 11 : 6,
                ),
                activeTrackColor: accent,
                inactiveTrackColor: timelineFocused
                    ? Colors.white.withValues(alpha: PoteAlpha.focusTv)
                    : Colors.transparent,
                thumbColor: timelineFocused ? Colors.white : accent,
                overlayColor: Colors.white.withValues(alpha: PoteAlpha.focusTv),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              ),
              child: Slider(
                focusNode: _timelineFocusNode,
                value: pos.clamp(0.0, total == 0 ? 1.0 : total),
                max: total == 0 ? 1 : total,
                onChangeStart: (v) => setState(() {
                  _seeking = true;
                  _seekValue = v;
                }),
                onChanged: (v) => setState(() => _seekValue = v),
                onChangeEnd: (v) {
                  setState(() => _seeking = false);
                  _guard(() => _engineSeek(Duration(milliseconds: v.round())));
                  _poke();
                },
              ),
            ),
          ],
        );
      },
    );
  }

  /// Android (celular/TV): painel tela inteira sobre o vídeo,
  /// que segue tocando atrás (sem pausar automático). Lista
  /// lateral só no PC (Leandro, 20/12/2026).
  bool get _fullScreenPanels => Platform.isAndroid;

  void _togglePanel(_PlayerPanel panel) {
    if (_panel == _PlayerPanel.none && panel != _PlayerPanel.none) {
      // Quem abriu recebe o foco de volta ao fechar.
      _panelOpenerNode = FocusManager.instance.primaryFocus;
    }
    setState(() {
      _panel = _panel == panel ? _PlayerPanel.none : panel;
      // Cada abertura do painel Episódios rola até o atual uma
      // vez só (ver _episodesPanel).
      if (_panel == _PlayerPanel.episodes) _episodesScrolled = false;
      _controlsVisible = true;
    });
    _poke();
    if (_panel != _PlayerPanel.none &&
        appSettings.effectiveLayout == LayoutMode.tv) {
      // TV: foco entra no primeiro item do painel (escopo
      // próprio) pra direcionais + OK; voltar fecha
      // (PopScope) sem sair do vídeo.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _panel != _PlayerPanel.none) {
          _panelScopeNode.nextFocus();
        }
      });
    } else if (_panel == _PlayerPanel.none) {
      _refocusPanelOpener();
    }
  }

  void _refocusPanelOpener() {
    if (appSettings.effectiveLayout != LayoutMode.tv) return;
    final opener = _panelOpenerNode;
    _panelOpenerNode = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _panel != _PlayerPanel.none) return;
      if (opener != null && opener.context != null) {
        opener.requestFocus();
      } else {
        _focusBottomReturn();
      }
    });
  }

  void _closePanel() {
    if (_panel != _PlayerPanel.none) {
      setState(() => _panel = _PlayerPanel.none);
      _refocusPanelOpener();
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
    final compact = size.width < 720 || size.height < 500;
    final isListPanel =
        isSources ||
        _panel == _PlayerPanel.episodes ||
        _panel == _PlayerPanel.channels ||
        _panel == _PlayerPanel.chapters;
    final width = (isListPanel ? PoteSpace.dialogMaxWidth : 440.0).clamp(
      0.0,
      size.width - 16,
    );
    // Celular: painel alto pra lista de fontes respirar
    // (antes 62% e o filtro comia quase tudo).
    final maxHeight = size.height * (compact ? 0.92 : 0.62);
    final Widget content = switch (_panel) {
      _PlayerPanel.sources => widget.sourcesPanelBuilder!(
        context,
        _source,
        _switchSource,
        _closePanel,
      ),
      _PlayerPanel.channels => widget.channelListPanelBuilder!(
        context,
        _closePanel,
      ),
      _PlayerPanel.audio => _trackPanel(audio: true, accent: accent),
      _PlayerPanel.subtitles => _trackPanel(audio: false, accent: accent),
      _PlayerPanel.episodes => _episodesPanel(accent),
      _PlayerPanel.speed => _speedPanel(accent),
      _PlayerPanel.aspect => _aspectPanel(accent),
      _PlayerPanel.quality => _qualityPanel(accent),
      _PlayerPanel.gotoTime => _gotoPanel(accent),
      _PlayerPanel.chapters => _chaptersPanel(accent),
      _PlayerPanel.none => const SizedBox.shrink(),
    };
    final theme = Theme(
      // Painel do player é sempre escuro e coerente com a
      // paleta/geometria, mesmo com o app no tema claro.
      data: appSettings.theme(
        Brightness.dark,
        elementScale: appSettings.elementScaleForWidth(
          MediaQuery.sizeOf(context).width,
        ),
      ),
      child: isListPanel ? content : SingleChildScrollView(child: content),
    );
    if (_fullScreenPanels) {
      // Tela inteira, vídeo atrás sem pausar, conteúdo
      // rolável no tamanho da tela (celular/TV).
      return GestureDetector(
        onTap: _poke,
        child: Container(
          width: size.width,
          height: size.height,
          color: Colors.black.withValues(alpha: PoteAlpha.opaque),
          child: SafeArea(
            child: FocusScope(
              node: _panelScopeNode,
              child: FocusTraversalGroup(child: theme),
            ),
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        // Toque dentro do painel não fecha nem esconde controles.
        onTap: _poke,
        child: Container(
          width: width,
          height: isListPanel ? maxHeight : null,
          constraints: BoxConstraints(maxHeight: maxHeight),
          margin: EdgeInsets.only(
            right: PoteSpace.pageMargin(
              width: size.width,
              tv: appSettings.isTvLayout,
            ),
          ),
          decoration: BoxDecoration(
            // Mesmo fundo da barra do player (um tiquinho mais
            // opaco pra ler por cima de cena clara).
            color: Colors.black.withValues(alpha: PoteAlpha.opaque),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(appSettings.geometry.radii.panel),
            ),
          ),
          child: FocusScope(node: _panelScopeNode, child: theme),
        ),
      ),
    );
  }

  /// Painel de episódios subindo do canto da barra, como o de
  /// Fontes: temporadas agrupadas, atual destacado, assistido
  /// marcado. Tocar noutro fecha o player devolvendo o
  /// episódio pra quem abriu tocar.
  Widget _episodesPanel(Color accent) {
    final seasons = <String, List<EpisodeItem>>{};
    for (final ep in widget.episodes) {
      final label = ep.isSpecial
          ? 'Especiais'
          : (ep.season != null && ep.season! > 0
                ? 'Temporada ${ep.season}'
                : 'Episódios');
      seasons.putIfAbsent(label, () => []).add(ep);
    }
    // Linhas achatadas + builder: anime de 1000 episódios
    // não constrói 1000 tiles a cada tick do player.
    final rows = <Object>[];
    var currentRow = 0;
    for (final entry in seasons.entries) {
      rows.add(entry.key);
      for (final ep in entry.value) {
        if (ep.key == widget.episode?.key) currentRow = rows.length;
        rows.add(ep);
      }
    }
    if (!_episodesScrolled) {
      _episodesScrolled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _panel != _PlayerPanel.episodes) return;
        if (_episodesScroll.hasClients) {
          final target = (currentRow - 3).clamp(0, rows.length) * 52.0;
          _episodesScroll.jumpTo(
            target.clamp(0, _episodesScroll.position.maxScrollExtent),
          );
        }
        final ctx = _currentEpisodeKey.currentContext;
        if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.3);
      });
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
          child: ListView.builder(
            controller: _episodesScroll,
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              if (row is String) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Text(
                    row,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              }
              return _episodeTile(row as EpisodeItem, accent);
            },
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
      selectedTileColor: accent.withValues(alpha: PoteAlpha.selected),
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
          color: ep.aired
              ? Colors.white
              : Colors.white.withValues(alpha: PoteAlpha.muted),
          fontSize: 13,
          fontWeight: current ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      subtitle: current
          ? Text('tocando agora', style: TextStyle(color: accent, fontSize: 12))
          : (ep.runtime != null
                ? Text(
                    '${ep.runtime} min',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: PoteAlpha.muted),
                      fontSize: 12,
                    ),
                  )
                : null),
      trailing: watched
          ? Icon(Icons.check_circle, color: accent, size: 18)
          : null,
      onTap: ep.aired ? () => _chooseEpisode(ep) : null,
    );
  }

  /// Qualidade: fonte adaptativa (HLS) oferece faixas de
  /// vídeo — Automático ou faixa escolhida; fonte única só
  /// informa a resolução atual.
  Widget _qualityPanel(Color accent) {
    final tracks =
        _tracks.video.where((t) => t.id != 'auto' && t.id != 'no').toList()
          ..sort((a, b) => (b.h ?? 0).compareTo(a.h ?? 0));
    final heights = <int>{
      for (final t in tracks)
        if (t.h != null) t.h!,
    };
    final adaptive = heights.length > 1;
    final current = _videoHeight != null
        ? '${_videoWidth ?? ''}×$_videoHeight'
        : (_selected.video.h != null ? '${_selected.video.h}p' : '—');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Qualidade',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                current,
                style: TextStyle(
                  color: accent,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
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
          const SizedBox(height: 8),
          if (!adaptive)
            const Text(
              'Esta fonte tem uma qualidade só — a resolução '
              'atual está aí em cima.',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Automático'),
                  selected: _selected.video.id == 'auto',
                  onSelected: (_) =>
                      _guard(() => _engineSetVideoTrack(VideoTrack.auto())),
                ),
                for (final t in tracks)
                  ChoiceChip(
                    label: Text(
                      t.h != null
                          ? '${t.h}p${t.bitrate != null ? ' · ${(t.bitrate! / 1000).round()} kbps' : ''}'
                          : (t.title ?? t.id),
                    ),
                    selected: _selected.video.id == t.id,
                    onSelected: (_) => _guard(() => _engineSetVideoTrack(t)),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Painel de velocidade: atalhos 0,5–2x + ajuste fino.
  /// Vale na hora, fica lembrada pro próximo vídeo do perfil.
  Widget _speedPanel(Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Velocidade',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                playerSpeedLabel(_speed),
                style: TextStyle(
                  color: accent,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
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
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final speed in playerSpeeds)
                ChoiceChip(
                  label: Text(playerSpeedLabel(speed)),
                  selected: (_speed - speed).abs() < 0.001,
                  onSelected: (_) => _setSpeed(speed),
                ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: accent,
              thumbColor: accent,
              inactiveTrackColor: Colors.white24,
            ),
            child: Slider(
              value: _speed,
              min: 0.5,
              max: 2.0,
              divisions: 30,
              label: playerSpeedLabel(_speed),
              onChanged: (v) => _setSpeed(v, persist: false),
              onChangeEnd: _setSpeed,
            ),
          ),
          Text(
            'A hora que termina, no topo, já conta a velocidade.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: PoteAlpha.muted),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Painel "ir pra tempo" (0.1.4): steppers de hora/minuto/
  /// segundo focáveis (seta navega, OK aperta, voltar cancela
  /// pelo PopScope) + campo mm:ss/hh:mm:ss fora da TV, onde
  /// digitar é natural. Tudo mexe só no rascunho; a busca só
  /// acontece no confirmar.
  Widget _gotoPanel(Color accent) {
    final tvLayout = appSettings.effectiveLayout == LayoutMode.tv;
    final showHours =
        _duration >= const Duration(hours: 1) ||
        _gotoDraft >= const Duration(hours: 1);
    Widget stepper(String label, String value, Duration step) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_up, color: Colors.white),
            tooltip: 'Aumentar $label',
            visualDensity: VisualDensity.compact,
            onPressed: () => _stepGoto(step),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white),
            tooltip: 'Diminuir $label',
            visualDensity: VisualDensity.compact,
            onPressed: () => _stepGoto(-step),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      );
    }

    String two(int v) => v.toString().padLeft(2, '0');
    Widget colon() => const Padding(
      padding: EdgeInsets.only(bottom: 28),
      child: Text(
        ':',
        style: TextStyle(
          color: Colors.white54,
          fontSize: 28,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Ir para tempo',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_duration > Duration.zero)
                Text(
                  'de ${_fmt(_duration)}',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                tooltip: 'Cancelar',
                visualDensity: VisualDensity.compact,
                onPressed: _closePanel,
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (showHours) ...[
                stepper(
                  'horas',
                  two(_gotoDraft.inHours),
                  const Duration(hours: 1),
                ),
                colon(),
              ],
              stepper(
                'minutos',
                two(_gotoDraft.inMinutes.remainder(60)),
                const Duration(minutes: 1),
              ),
              colon(),
              stepper(
                'segundos',
                two(_gotoDraft.inSeconds.remainder(60)),
                const Duration(seconds: 1),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final (label, delta) in const [
                ('-5 min', Duration(minutes: -5)),
                ('-1 min', Duration(minutes: -1)),
                ('+1 min', Duration(minutes: 1)),
                ('+5 min', Duration(minutes: 5)),
              ])
                ActionChip(
                  label: Text(label),
                  onPressed: () => _stepGoto(delta),
                ),
            ],
          ),
          if (!tvLayout) ...[
            const SizedBox(height: 12),
            FakeGlassSurface(
              radius: PoteRadius.field(appSettings.geometry.radii),
              child: TextField(
                contextMenuBuilder: poteTextContextMenu(),
                controller: _gotoController,
                keyboardType: TextInputType.text,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: showHours ? 'hh:mm:ss' : 'mm:ss',
                  hintText: showHours ? '1:02:03' : '23:14',
                  errorText: _gotoError,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: PoteSpace.md,
                    vertical: PoteSpace.sm,
                  ),
                ),
                onChanged: (value) {
                  final parsed = parsePlayerTimeInput(value);
                  if (parsed != null) {
                    setState(() {
                      _gotoDraft = clampPlayerSeekTarget(parsed, _duration);
                      _gotoError = null;
                    });
                  }
                },
                onSubmitted: (value) {
                  final parsed = parsePlayerTimeInput(value);
                  if (parsed == null) {
                    setState(
                      () => _gotoError =
                          'Use ${showHours ? 'hh:mm:ss' : 'mm:ss'}, ex. '
                          '${showHours ? '1:02:03' : '23:14'}',
                    );
                  } else {
                    _confirmGoto(parsed);
                  }
                },
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: _closePanel, child: const Text('Cancelar')),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _confirmGoto(),
                icon: const Icon(Icons.schedule, size: 18),
                label: Text('Ir para ${_fmt(_gotoDraft)}'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Nada muda até confirmar. Voltar cancela.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: PoteAlpha.muted),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Painel de capítulos (0.1.4): só existe com capítulos
  /// reais do arquivo. Lista com o atual destacado, tocar/
  /// OK busca e fecha; anterior/próximo no topo mantêm o
  /// painel aberto pra navegar de capítulo em capítulo.
  Widget _chaptersPanel(Color accent) {
    final current = currentPlayerChapterIndex(_chapters, _position);
    final previous = previousPlayerChapter(_chapters, _position);
    final next = nextPlayerChapter(_chapters, _position);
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
                  'Capítulos',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.skip_previous, size: 20),
                color: Colors.white,
                tooltip: 'Capítulo anterior',
                visualDensity: VisualDensity.compact,
                onPressed: previous == null
                    ? null
                    : () => _seekToChapter(previous),
              ),
              IconButton(
                icon: const Icon(Icons.skip_next, size: 20),
                color: Colors.white,
                tooltip: 'Próximo capítulo',
                visualDensity: VisualDensity.compact,
                onPressed: next == null ? null : () => _seekToChapter(next),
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
              for (var i = 0; i < _chapters.length; i++)
                ListTile(
                  dense: true,
                  selected: i == current,
                  selectedTileColor: accent.withValues(
                    alpha: PoteAlpha.selected,
                  ),
                  leading: SizedBox(
                    width: 56,
                    child: Text(
                      _fmt(_chapters[i].start),
                      style: TextStyle(
                        color: i == current ? accent : Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  title: Text(
                    _chapters[i].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: i == current
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                  subtitle: i == current
                      ? Text(
                          'tocando agora',
                          style: TextStyle(color: accent, fontSize: 12),
                        )
                      : null,
                  trailing: i == current
                      ? Icon(Icons.play_arrow, color: accent, size: 18)
                      : null,
                  onTap: () => _seekToChapter(_chapters[i], close: true),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Painel de formato de tela: modos + zoom fino. Vale na
  /// hora e fica lembrado (perfil e esta mídia).
  Widget _aspectPanel(Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Formato de tela',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _aspectMode.label,
                style: TextStyle(
                  color: accent,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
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
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mode in PlayerAspectMode.values)
                ChoiceChip(
                  avatar: PlayerAspectModeIcon(
                    mode: mode,
                    size: 18,
                    color: _aspectMode == mode
                        ? Colors.black87
                        : Colors.white70,
                  ),
                  label: Text(mode.label),
                  selected: _aspectMode == mode,
                  onSelected: (_) => _setAspectMode(mode),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text(
                'Zoom',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: accent,
                    thumbColor: accent,
                    inactiveTrackColor: Colors.white24,
                  ),
                  child: Slider(
                    value: _aspectZoom,
                    min: 1.0,
                    max: 2.0,
                    divisions: 20,
                    label: '${(_aspectZoom * 100).round()}%',
                    onChanged: (v) => _setAspectZoom(v, persist: false),
                    onChangeEnd: _setAspectZoom,
                  ),
                ),
              ),
              Text(
                '${(_aspectZoom * 100).round()}%',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              SizedBox(
                width: 80,
                child: _aspectZoom <= 1.0
                    ? null
                    : TextButton(
                        onPressed: () => _setAspectZoom(1.0),
                        child: const Text('Zerar'),
                      ),
              ),
            ],
          ),
          Text(
            'Caber mantém a proporção original; preencher corta '
            'as bordas; esticar deforma. Fica lembrado neste '
            'título e como padrão do perfil. Atalho: R.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: PoteAlpha.muted),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Troca de fonte sem sair do vídeo, na mesma posição.
  Future<void> _switchSource(
    StreamSource chosen, {
    Duration? resumeAt,
    bool manual = true,
    bool saveProgress = true,
  }) async {
    if (sameSourceIdentity(chosen, _source)) {
      return; // mesma fonte de verdade: não reinicia nada
    }
    // Transmitindo: trocar de fonte é na TV, sem desconectar
    // e sem pergunta continuar/começar — continua da posição
    // do receptor (ou da última conhecida se ele zerou no
    // erro). O player local segue pausado atrás; fonte P2P
    // não transmite direto e não derruba a transmissão.
    if (_castState.connected) {
      _closePanel();
      if (chosen.isP2p || (chosen.url ?? '').isEmpty) {
        _showFeedback(
          Icons.cast,
          'Fonte P2P não transmite direto — a TV continua na '
          'fonte atual. Encerre a transmissão pra assistir aqui.',
        );
        return;
      }
      final at = Duration(
        milliseconds: castSwitchPositionMs(
          receiverPositionMs: _castState.positionMs,
          lastKnownPositionMs: _position.inMilliseconds,
        ),
      );
      if (manual) _fallbackLoadTried = false;
      _attemptQueue.removeWhere((s) => sameSourceIdentity(s, chosen));
      _castRecoverArmed = true;
      widget.onSourceChanged?.call(chosen);
      setState(() {
        _source = chosen;
        _position = at;
        _lastPosition = at;
        _continuationAt = at;
        _error = null;
      });
      final ok = await _castAttemptWithFallback(() async {
        try {
          final loaded = await CastService.instance
              .loadSource(
                item: _castItem(),
                positionMs: widget.item.isLive ? 0 : at.inMilliseconds,
              )
              .timeout(const Duration(seconds: 30));
          return (ok: loaded, timedOut: false, error: null);
        } on TimeoutException {
          return (ok: false, timedOut: true, error: null);
        }
      });
      if (!mounted) return;
      _showFeedback(
        ok ? Icons.cast_connected : Icons.cast,
        ok
            ? 'Fonte trocada na TV, continuando de '
                  '${formatResumeTime(at)}'
            : CastService.instance.lastConnectError ??
                  'A TV recusou esta fonte — toque em Fontes '
                      'pra pular pra outra, sem desconectar.',
      );
      _poke();
      return;
    }
    // Geração nova ANTES de qualquer await: evento atrasado
    // da fonte velha não pode marcar a nova como morta.
    _openGeneration++;
    _switchingSource = true;
    _watchdog?.cancel();
    try {
      _closePanel();
      _attemptQueue.removeWhere((s) => sameSourceIdentity(s, chosen));
      widget.onSourceChanged?.call(chosen);
      if (manual) {
        // Escolha manual reabre o orçamento: loader e
        // assinaturas da tentativa anterior não condenam a
        // fonte que a pessoa acabou de escolher. Mortas
        // exatas da sessão continuam mortas.
        _fallbackLoadTried = false;
        _deadFormatSignatures.clear();
        _deadDecoderSignatures.clear();
        _cleartextDead = false;
      }
      // Maior posição conhecida: depois do erro _position zera
      // e a troca manual recomeçava do início.
      final at = fallbackResumePosition(
        explicit: resumeAt,
        position: _position,
        lastPosition: _lastPosition,
        errorResumeAt: _errorResumeAt ?? _continuationAt,
      );
      if (at != null) _continuationAt = at;
      if (saveProgress && !widget.item.isLive) await _save();
      if (!mounted) return;
      if (!chosen.isP2p) {
        unawaited(_torrentResolution?.dispose?.call() ?? Future.value());
        _torrentResolution = null;
      }
      setState(() {
        _source = chosen;
        // Na TV cada fonte nova tenta o Media3 de novo: decoder
        // que falhou numa fonte não condena as próximas pro
        // libmpv/`mediacodec-copy` (era o caminho da 0.1.12).
        _engine = chooseInternalPlayerEngine(
          mode: appSettings.internalPlayerEngineMode,
          android: Platform.isAndroid,
          tv: AppSettings.deviceIsTv,
          hasSeparateAudio: chosen.audioUrl != null,
        );
        if (_engine == InternalPlayerEngine.libmpv) _ensureLibmpv();
        _media3FallbackTried = false;
        _fallbackTrackPreference = null;
        _tracks = const Tracks();
        _selected = const Track();
        _segments = const [];
        _allSegmentsCache = null;
        _chapters = const [];
        _autoSkipped.clear();
        _audioPreferredApplied = false;
        _subtitlePreferredApplied = false;
        _externalSubsAdded = false;
        _playbackProven = false;
        _proofBasePosition = at ?? Duration.zero;
        _blackVideoAccumulated = Duration.zero;
        _blackVideoLastTick = null;
        // Continuação: a timeline NÃO volta a zero na troca —
        // posição/duração ficam onde estavam até a fonte nova
        // responder (troca de resolução do YouTube não zera a
        // barra; aqui a fonte é outra, mas o ponto é o mesmo).
        // Sem ponto a retomar (abertura/canal), zera como antes.
        if (at == null || widget.item.isLive) {
          _duration = Duration.zero;
          _position = Duration.zero;
          _lastPosition = Duration.zero;
        } else {
          _position = at;
          _lastPosition = at;
        }
        _buffer = Duration.zero;
        _lastAdvance = DateTime.now();
        _opened = false;
        _error = null;
        _errorResumeAt = at;
        _buffering = true;
        // Manual acorda o HUD (a pessoa acabou de escolher);
        // automática não força controles sobre o filme.
        if (manual) _controlsVisible = true;
      });
      await _open(resumeAt: widget.item.isLive ? null : at, continuation: true);
      if (manual) _poke();
    } finally {
      _switchingSource = false;
    }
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
    if (_usingMedia3) {
      unawaited(
        _media3
            .setSubtitleStyle(
              size: appSettings.subSize,
              color: appSettings.subColor,
              background: appSettings.subBackground,
            )
            .catchError((_) {}),
      );
      return;
    }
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
        padding: const EdgeInsets.symmetric(
          horizontal: PoteSpace.sm,
          vertical: PoteSpace.xs,
        ),
        minimumSize: const Size(0, PoteSpace.visualControlHeight),
        tapTargetSize: appSettings.isTvLayout
            ? MaterialTapTargetSize.padded
            : MaterialTapTargetSize.shrinkWrap,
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
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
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
              SizedBox(
                width: 80,
                child: value == 0
                    ? null
                    : TextButton(
                        onPressed: () => bump(-value),
                        child: const Text('Zerar'),
                      ),
              ),
            ],
          ),
          Text(
            'Positivo atrasa, negativo adianta — pra corrigir '
            'quando sai do tempo.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: PoteAlpha.muted),
              fontSize: 12,
            ),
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
                style: const TextStyle(color: Colors.white54, fontSize: 12),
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
              onTap: () {
                _guard(() => _engineSetSubtitleTrack(SubtitleTrack.no()));
                _notifyTracksChosen(subtitlesOff: true);
              },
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
                      _guard(() => _engineSetAudioTrack(t as AudioTrack));
                      _notifyTracksChosen(
                        audioLanguage: t.language,
                        audioTitle: t.title,
                      );
                    } else {
                      _guard(() => _engineSetSubtitleTrack(t as SubtitleTrack));
                      _notifyTracksChosen(
                        subtitleLanguage: t.language,
                        subtitleTitle: t.title,
                        subtitlesOff: false,
                      );
                    }
                  },
                );
              },
            ),
          if (audio && !_usingMedia3) ...[
            const Divider(color: Colors.white12),
            SwitchListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: const Text(
                'Reduzir 5.1/7.1 para estéreo',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
              subtitle: const Text(
                'Em TV ou caixa estéreo, mistura os canais pra '
                'voz do centro não sumir.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              value: _downmixStereo,
              onChanged: (v) => panelSetState(() => _setDownmix(v)),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: const Text(
                'Normalizar volume',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
              subtitle: Text(
                appSettings.performanceMode
                    ? 'Iguala diálogos baixos e explosões altas. '
                          'Modo econômico: filtro leve (dynaudnorm).'
                    : 'Iguala diálogos baixos e explosões altas '
                          '(loudnorm). Pode atrasar um pouco o áudio.',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              value: _normalizeVolume,
              onChanged: (v) => panelSetState(() => _setNormalize(v)),
            ),
          ],
          if (_usingMedia3)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                'Motor Media3: atraso fino, redução pra estéreo e '
                'normalização são ajustes do libmpv e ficam fora '
                'neste motor.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            )
          else ...[
            const Divider(color: Colors.white12),
            // Atraso sempre aqui, áudio ou legenda, com ou sem
            // escolha de faixa.
            _delayRow(audio: audio, sheetSetState: panelSetState),
          ],
          if (!audio && widget.subtitlesSearch != null)
            _extensionSubtitlesSection(panelSetState, accent),
          if (!audio && !_usingMedia3) _subtitleSyncRow(panelSetState),
          if (!audio) _subtitleQuickSettings(panelSetState, accent),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// Sincronizar legenda pelo toque: o mpv expõe o texto e o
  /// início da fala de legenda atual (sub-text/sub-start), mas
  /// NÃO detecta a fala no áudio — quem marca a fala é o
  /// usuário, tocando quando ouve a frase que está na tela.
  /// Atraso novo = posição agora − início daquela legenda
  /// (a legenda de tempo T aparece em T + atraso). Sem legenda
  /// na tela ou motor sem a propriedade, avisa e não mexe.
  /// O ajuste fino ±0,5/±0,1 e o zerar ficam na linha de atraso
  /// logo acima.
  Future<void> _alignSubtitleToSpeech(StateSetter sheetSetState) async {
    void say(String message) {
      if (mounted) sheetSetState(() => _subSyncMessage = message);
    }

    final platform = _player.platform;
    if (platform is! NativePlayer) {
      say('Este motor não expõe a legenda atual pra alinhar.');
      return;
    }
    try {
      final text = await platform.getProperty('sub-text');
      final startRaw = await platform.getProperty('sub-start');
      final start = double.tryParse(startRaw);
      if (text.trim().isEmpty || start == null || start < 0) {
        say(
          'Nenhuma legenda na tela agora. Toque de novo quando '
          'ouvir a fala que está escrita.',
        );
        return;
      }
      final positionSecs = _position.inMilliseconds / 1000;
      final next = ((positionSecs - start) * 100).round() / 100;
      if (next.abs() > 10) {
        say(
          'Diferença grande demais pra ser só atraso — confira '
          'se a legenda é desta cena.',
        );
        return;
      }
      sheetSetState(() => _subDelay = next.clamp(-10, 10));
      _applyDelay(audio: false);
      say('Legenda alinhada: atraso agora é ${_delayLabel(_subDelay)}.');
    } catch (_) {
      say('Não consegui ler a legenda atual do motor.');
    }
    _poke();
  }

  /// Busca legendas nas extensões (callback do main). Erro da
  /// busca inteira vira recado no painel; erro por extensão vem
  /// dentro do resultado e é mostrado sem esconder as outras.
  Future<void> _searchExtensionSubtitles(StateSetter sheetSetState) async {
    final search = widget.subtitlesSearch;
    if (search == null || _extSubsLoading) return;
    sheetSetState(() {
      _extSubsLoading = true;
      _extSubsError = null;
    });
    try {
      final result = await search(_source);
      if (!mounted) return;
      sheetSetState(() {
        _extSubsResult = result;
        _extSubsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      sheetSetState(() {
        _extSubsLoading = false;
        _extSubsError = sanitizePlayerLog('$e');
      });
    }
    _poke();
  }

  /// Tocar numa legenda da extensão: sub-add já selecionando
  /// (motor nativo) ou SubtitleTrack.uri (sem motor nativo).
  /// Vira também a escolha lembrada da série.
  Future<void> _chooseExtensionSubtitle(
    ExternalSubtitle sub,
    StateSetter sheetSetState,
  ) async {
    final title = [
      languageName(sub.lang),
      if (sub.addonName != null && sub.addonName!.isNotEmpty) sub.addonName!,
    ].join(' · ');
    final platform = _player.platform;
    try {
      if (_usingMedia3) {
        await _media3.addSubtitle(
          url: sub.url,
          title: title,
          language: sub.lang,
          select: true,
        );
      } else if (platform is NativePlayer) {
        await platform.command([
          'sub-add',
          sub.url,
          'select',
          title,
          sub.lang.isEmpty ? 'auto' : sub.lang,
        ]);
      } else {
        await _engineSetSubtitleTrack(
          SubtitleTrack.uri(
            sub.url,
            title: title,
            language: sub.lang.isEmpty ? null : sub.lang,
          ),
        );
      }
      if (!mounted) return;
      sheetSetState(() {
        _addedExtSubUrls.add(sub.url);
        _selectedExtSubUrl = sub.url;
      });
      // Escolha manual: a preferência automática não sobrescreve.
      _subtitlePreferredApplied = true;
      _notifyTracksChosen(
        subtitleLanguage: sub.lang,
        subtitleTitle: title,
        subtitlesOff: false,
      );
    } catch (_) {
      if (mounted) {
        sheetSetState(
          () => _extSubsError =
              'Não consegui adicionar esta legenda — tente outra.',
        );
      }
    }
    _poke();
  }

  /// Seção "Legendas das extensões" do painel: botão de busca,
  /// lista ordenada pelo idioma preferido (teto de 60 itens
  /// desenhados — TV leve), erros por extensão sem esconder o
  /// resto. Legenda que a própria fonte já traz não repete aqui
  /// (já está na lista de faixas acima).
  Widget _extensionSubtitlesSection(StateSetter sheetSetState, Color accent) {
    final result = _extSubsResult;
    final sourceUrls = {for (final s in _source.externalSubtitles) s.url};
    final found = result == null
        ? const <ExternalSubtitle>[]
        : sortExternalSubtitles(
            result.subtitles.where((s) => !sourceUrls.contains(s.url)).toList(),
            primary: appSettings.subPrimary,
            secondary: appSettings.subSecondary,
          );
    const cap = 60;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Legendas das extensões',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _extSubsLoading
                ? null
                : () => _searchExtensionSubtitles(sheetSetState),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white24),
              padding: const EdgeInsets.symmetric(
                horizontal: PoteSpace.sm,
                vertical: PoteSpace.xs,
              ),
              minimumSize: const Size(0, PoteSpace.visualControlHeight),
              tapTargetSize: appSettings.isTvLayout
                  ? MaterialTapTargetSize.padded
                  : MaterialTapTargetSize.shrinkWrap,
            ),
            icon: _extSubsLoading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.search, size: 14),
            label: Text(
              _extSubsLoading
                  ? 'Buscando…'
                  : result == null
                  ? 'Buscar nas extensões'
                  : 'Buscar de novo',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          if (_extSubsError != null) ...[
            const SizedBox(height: 8),
            Text(
              _extSubsError!,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
          if (result != null && found.isEmpty && !_extSubsLoading) ...[
            const SizedBox(height: 8),
            const Text(
              'Nenhuma legenda encontrada nas extensões.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
          for (final sub in found.take(cap))
            ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.subtitles_outlined,
                color: sub.url == _selectedExtSubUrl ? accent : Colors.white70,
                size: 18,
              ),
              title: Text(
                languageName(sub.lang),
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              subtitle: Text(
                [
                  if (sub.addonName != null && sub.addonName!.isNotEmpty)
                    sub.addonName!,
                  if (_addedExtSubUrls.contains(sub.url)) 'adicionada',
                ].join(' · '),
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              trailing: sub.url == _selectedExtSubUrl
                  ? Icon(Icons.check, color: accent, size: 18)
                  : null,
              onTap: () => _chooseExtensionSubtitle(sub, sheetSetState),
            ),
          if (found.length > cap)
            Text(
              'Mostrando $cap de ${found.length}, ordenadas pelo '
              'seu idioma preferido.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: PoteAlpha.muted),
                fontSize: 12,
              ),
            ),
          if (result != null && result.errors.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final e in result.errors.entries)
              Text(
                '${e.key}: ${sanitizePlayerLog(e.value)}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: PoteAlpha.muted),
                  fontSize: 12,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ],
      ),
    );
  }

  Widget _subtitleSyncRow(StateSetter sheetSetState) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sincronizar legenda',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _alignSubtitleToSpeech(sheetSetState),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white24),
              padding: const EdgeInsets.symmetric(
                horizontal: PoteSpace.sm,
                vertical: PoteSpace.xs,
              ),
              minimumSize: const Size(0, PoteSpace.visualControlHeight),
              tapTargetSize: appSettings.isTvLayout
                  ? MaterialTapTargetSize.padded
                  : MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.sync, size: 14),
            label: const Text(
              'Alinhar pela fala atual',
              style: TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _subSyncMessage ??
                'Toque no botão no momento em que ouvir a fala '
                    'que está escrita na legenda.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: PoteAlpha.muted),
              fontSize: 12,
            ),
          ),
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
            spacing: 8,
            runSpacing: 8,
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
