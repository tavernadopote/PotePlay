// Alerta local de episódio novo, sem plugin de notificação.
//
// A partir dos itens do calendário (séries/animes que a pessoa
// acompanha), detecta o que lançou hoje ou desde a última checagem
// e ainda não foi avisado. O main mostra a lista retornada como
// banner/badge dentro do app — nada de notificação do sistema.
//
// A seleção é uma função pura ([selectEpisodeAlerts]), fácil de
// testar; [EpisodeAlerts] cuida de persistir última checagem e já
// avisados no shared_preferences.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Item do calendário, desacoplado do formato do Simkl: o main
/// converte o que já tem para este modelo simples.
class CalendarEpisode {
  const CalendarEpisode({
    this.id,
    required this.showTitle,
    this.season,
    this.episode,
    this.episodeTitle,
    required this.airDate,
  });

  /// Identificador estável do episódio, se houver (ex.: id do
  /// Simkl). Sem ele, a chave é montada de título/temporada/
  /// episódio/data.
  final String? id;
  final String showTitle;
  final int? season;
  final int? episode;
  final String? episodeTitle;

  /// Data de lançamento (só o dia importa; a hora é ignorada).
  final DateTime airDate;

  /// Chave estável para não avisar duas vezes o mesmo episódio.
  String get key {
    final stableId = id;
    if (stableId != null && stableId.isNotEmpty) return 'id:$stableId';
    final day = DateTime(airDate.year, airDate.month, airDate.day);
    return 'ep:${showTitle.trim().toLowerCase()}'
        '|s${season ?? ''}e${episode ?? ''}'
        '|${day.toIso8601String()}';
  }

  /// Rótulo curto do episódio: 'T1E2', 'E2' ou '' sem numeração.
  String get episodeLabel {
    if (season != null && episode != null) return 'T${season}E$episode';
    if (episode != null) return 'E$episode';
    if (season != null) return 'T$season';
    return '';
  }
}

/// Um episódio novo para avisar.
class EpisodeAlert {
  const EpisodeAlert({required this.episode, required this.isToday});

  final CalendarEpisode episode;

  /// Lançou hoje (senão, lançou desde a última checagem).
  final bool isToday;

  /// Texto pronto para o banner, em pt-BR.
  String get message {
    final label = episode.episodeLabel;
    final base = label.isEmpty
        ? 'Novo episódio de ${episode.showTitle}'
        : 'Novo episódio de ${episode.showTitle} ($label)';
    final title = episode.episodeTitle;
    return (title != null && title.trim().isNotEmpty)
        ? '$base: ${title.trim()}'
        : base;
  }
}

DateTime _dayOf(DateTime date) => DateTime(date.year, date.month, date.day);

/// Seleção pura dos alertas.
///
/// Regras (granularidade de dia, no fuso local):
/// - episódio futuro nunca avisa;
/// - sem [lastCheckedAt] (primeira vez), só avisa o de hoje — para
///   não despejar o calendário inteiro na estreia do recurso;
/// - com [lastCheckedAt], avisa do dia da última checagem até hoje
///   (o dia da checagem entra porque o calendário pode ter ganhado
///   item depois dela; quem já foi avisado sai por [alreadyAlerted]);
/// - janela máxima de [lookbackDays] dias para trás, mesmo que a
///   última checagem seja antiga;
/// - duplicados pela chave contam uma vez; resultado do mais
///   recente para o mais antigo.
List<EpisodeAlert> selectEpisodeAlerts({
  required List<CalendarEpisode> items,
  required DateTime now,
  DateTime? lastCheckedAt,
  Set<String> alreadyAlerted = const {},
  int lookbackDays = 7,
}) {
  final today = _dayOf(now);
  var windowStart = lastCheckedAt == null ? today : _dayOf(lastCheckedAt);
  final earliest = today.subtract(Duration(days: lookbackDays));
  if (windowStart.isBefore(earliest)) windowStart = earliest;

  final seen = <String>{};
  final alerts = <EpisodeAlert>[];
  for (final item in items) {
    final day = _dayOf(item.airDate);
    if (day.isAfter(today) || day.isBefore(windowStart)) continue;
    if (alreadyAlerted.contains(item.key)) continue;
    if (!seen.add(item.key)) continue;
    alerts.add(EpisodeAlert(episode: item, isToday: day == today));
  }
  alerts.sort((a, b) {
    final byDate = _dayOf(b.episode.airDate)
        .compareTo(_dayOf(a.episode.airDate));
    if (byDate != 0) return byDate;
    return a.episode.showTitle.toLowerCase().compareTo(
      b.episode.showTitle.toLowerCase(),
    );
  });
  return alerts;
}

/// Persiste última checagem e já avisados e produz os alertas.
///
/// Chaves no shared_preferences: `episode_alerts.last_checked_at`
/// (ISO 8601) e `episode_alerts.alerted` (JSON chave -> dia do
/// alerta, para podar registros velhos).
class EpisodeAlerts {
  EpisodeAlerts({
    Future<SharedPreferences> Function()? preferences,
    this.lookbackDays = 7,
    this.alertedRetentionDays = 60,
  }) : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  /// Janela máxima de dias para trás ao procurar lançamentos.
  final int lookbackDays;

  /// Por quantos dias lembrar que um episódio já foi avisado.
  final int alertedRetentionDays;

  static const String _lastCheckedKey = 'episode_alerts.last_checked_at';
  static const String _alertedKey = 'episode_alerts.alerted';

  /// Checa [items] e retorna os alertas novos. Por padrão marca os
  /// retornados como avisados e atualiza a última checagem para
  /// [now] (ou o instante atual); com [markAsAlerted] falso, só
  /// espiar (ex.: mostrar badge sem consumir o alerta).
  Future<List<EpisodeAlert>> check(
    List<CalendarEpisode> items, {
    DateTime? now,
    bool markAsAlerted = true,
  }) async {
    final prefs = await _preferences();
    final effectiveNow = now ?? DateTime.now();
    final lastChecked = DateTime.tryParse(
      prefs.getString(_lastCheckedKey) ?? '',
    );
    final alerted = _readAlerted(prefs);
    final alerts = selectEpisodeAlerts(
      items: items,
      now: effectiveNow,
      lastCheckedAt: lastChecked,
      alreadyAlerted: alerted.keys.toSet(),
      lookbackDays: lookbackDays,
    );
    if (markAsAlerted) {
      for (final alert in alerts) {
        alerted[alert.episode.key] = _dayOf(effectiveNow);
      }
      _prune(alerted, effectiveNow);
      await prefs.setString(
        _alertedKey,
        jsonEncode({
          for (final entry in alerted.entries)
            entry.key: entry.value.toIso8601String(),
        }),
      );
      await prefs.setString(_lastCheckedKey, effectiveNow.toIso8601String());
    }
    return alerts;
  }

  /// Esquece última checagem e avisados (próxima checagem se
  /// comporta como a primeira: só o de hoje).
  Future<void> reset() async {
    final prefs = await _preferences();
    await prefs.remove(_lastCheckedKey);
    await prefs.remove(_alertedKey);
  }

  Map<String, DateTime> _readAlerted(SharedPreferences prefs) {
    final raw = prefs.getString(_alertedKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.value is String &&
              DateTime.tryParse(entry.value as String) != null)
            entry.key: DateTime.parse(entry.value as String),
      };
    } on FormatException {
      return {};
    }
  }

  void _prune(Map<String, DateTime> alerted, DateTime now) {
    final limit = _dayOf(now).subtract(Duration(days: alertedRetentionDays));
    alerted.removeWhere((_, alertedAt) => _dayOf(alertedAt).isBefore(limit));
  }
}
