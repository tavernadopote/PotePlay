// Alerta local de episódio novo: seleção pura + persistência.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/episode_alerts.dart';
import 'package:shared_preferences/shared_preferences.dart';

CalendarEpisode ep(
  String show,
  DateTime date, {
  String? id,
  int? season,
  int? episode,
  String? episodeTitle,
}) => CalendarEpisode(
  id: id,
  showTitle: show,
  season: season,
  episode: episode,
  episodeTitle: episodeTitle,
  airDate: date,
);

void main() {
  final now = DateTime(2026, 12, 17, 15, 30); // quinta, tarde
  DateTime day(int offset) => DateTime(2026, 12, 17 + offset);

  group('seleção pura', () {
    test('primeira vez: só o de hoje, futuro nunca', () {
      final alerts = selectEpisodeAlerts(
        items: [ep('Hoje', day(0)), ep('Ontem', day(-1)), ep('Amanhã', day(1))],
        now: now,
      );
      expect(alerts.map((a) => a.episode.showTitle), ['Hoje']);
      expect(alerts.single.isToday, isTrue);
    });

    test('desde a última checagem, incluindo o dia dela', () {
      final alerts = selectEpisodeAlerts(
        items: [
          ep('Hoje', day(0)),
          ep('Ontem', day(-1)),
          ep('Anteontem', day(-2)),
          ep('Semana passada', day(-6)),
        ],
        now: now,
        lastCheckedAt: DateTime(2026, 12, 15, 9), // anteontem de manhã
      );
      expect(alerts.map((a) => a.episode.showTitle), [
        'Hoje',
        'Ontem',
        'Anteontem',
      ]);
      expect(alerts.map((a) => a.isToday), [true, false, false]);
    });

    test('janela máxima limita mesmo com checagem antiga', () {
      final alerts = selectEpisodeAlerts(
        items: [ep('Recente', day(-3)), ep('Velho', day(-30))],
        now: now,
        lastCheckedAt: DateTime(2026, 11, 1),
        lookbackDays: 7,
      );
      expect(alerts.map((a) => a.episode.showTitle), ['Recente']);
    });

    test('já avisados e duplicados ficam de fora', () {
      final item = ep('Série', day(0), season: 1, episode: 2);
      final alerts = selectEpisodeAlerts(
        items: [item, item, ep('Outra', day(0))],
        now: now,
        alreadyAlerted: {ep('Outra', day(0)).key},
      );
      expect(alerts.length, 1);
      expect(alerts.single.episode.showTitle, 'Série');
    });

    test('ordenado do mais recente para o mais antigo', () {
      final alerts = selectEpisodeAlerts(
        items: [ep('B', day(-2)), ep('A', day(0)), ep('C', day(-1))],
        now: now,
        lastCheckedAt: day(-3),
      );
      expect(alerts.map((a) => a.episode.showTitle), ['A', 'C', 'B']);
    });

    test('hora do lançamento não importa, só o dia', () {
      final alerts = selectEpisodeAlerts(
        items: [ep('Noite', DateTime(2026, 12, 17, 23, 59))],
        now: now,
      );
      expect(alerts.length, 1);
    });
  });

  group('mensagem e chave', () {
    test('mensagem pt-BR com temporada/episódio e título', () {
      final alert = EpisodeAlert(
        episode: ep(
          'Diários de uma Apotecária',
          day(0),
          season: 2,
          episode: 5,
          episodeTitle: 'O banquete',
        ),
        isToday: true,
      );
      expect(
        alert.message,
        'Novo episódio de Diários de uma Apotecária (T2E5): O banquete',
      );
      expect(
        EpisodeAlert(episode: ep('Filme', day(0)), isToday: true).message,
        'Novo episódio de Filme',
      );
    });

    test('chave usa id quando há; senão título/numeração/dia', () {
      expect(ep('X', day(0), id: '123').key, 'id:123');
      expect(
        ep('X', day(0), season: 1, episode: 2).key,
        ep(' x ', DateTime(2026, 12, 17, 23), season: 1, episode: 2).key,
      );
      expect(
        ep('X', day(0), season: 1, episode: 2).key,
        isNot(ep('X', day(0), season: 1, episode: 3).key),
      );
    });
  });

  group('persistência', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('não avisa duas vezes e lembra entre instâncias', () async {
      final items = [ep('Hoje', day(0)), ep('Ontem', day(-1))];
      final first = await EpisodeAlerts().check(items, now: now);
      expect(first.map((a) => a.episode.showTitle), ['Hoje']);

      // No dia seguinte: o que já foi avisado não repete, e o de
      // anteontem (anterior à última checagem) não entra — é o
      // anti-enxurrada da primeira vez.
      final tomorrow = DateTime(2026, 12, 18, 10);
      final second = await EpisodeAlerts().check(items, now: tomorrow);
      expect(second, isEmpty);

      // Episódio novo do dia seguinte avisa normalmente.
      final withNew = [...items, ep('Novo', DateTime(2026, 12, 18))];
      final third = await EpisodeAlerts().check(withNew, now: tomorrow);
      expect(third.map((a) => a.episode.showTitle), ['Novo']);
      final fourth = await EpisodeAlerts().check(withNew, now: tomorrow);
      expect(fourth, isEmpty);
    });

    test('espiar sem marcar não consome o alerta', () async {
      final items = [ep('Hoje', day(0))];
      final peek = await EpisodeAlerts().check(
        items,
        now: now,
        markAsAlerted: false,
      );
      expect(peek.length, 1);
      final real = await EpisodeAlerts().check(items, now: now);
      expect(real.length, 1);
    });

    test('reset volta ao comportamento de primeira vez', () async {
      final items = [ep('Hoje', day(0)), ep('Ontem', day(-1))];
      await EpisodeAlerts().check(items, now: now);
      await EpisodeAlerts().reset();
      final alerts = await EpisodeAlerts().check(items, now: now);
      expect(alerts.map((a) => a.episode.showTitle), ['Hoje']);
    });
  });
}
