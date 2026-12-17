import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/player.dart';

void main() {
  group('relógio e hora que termina', () {
    test('termina respeitando a velocidade', () {
      final now = DateTime(2026, 12, 17, 21, 0);
      // Faltam 60 min de vídeo.
      DateTime? ends(double speed) => playbackEndsAt(
        now: now,
        position: const Duration(minutes: 30),
        duration: const Duration(minutes: 90),
        speed: speed,
      );
      expect(ends(1), DateTime(2026, 12, 17, 22, 0));
      expect(ends(2), DateTime(2026, 12, 17, 21, 30));
      expect(ends(0.5), DateTime(2026, 12, 17, 23, 0));
      expect(ends(1.5), DateTime(2026, 12, 17, 21, 40));
    });

    test('sem duração ou já no fim = null', () {
      final now = DateTime(2026, 12, 17, 21, 0);
      expect(
        playbackEndsAt(
          now: now,
          position: Duration.zero,
          duration: Duration.zero,
          speed: 1,
        ),
        isNull,
      );
      expect(
        playbackEndsAt(
          now: now,
          position: const Duration(minutes: 90),
          duration: const Duration(minutes: 90),
          speed: 1,
        ),
        isNull,
      );
    });

    test('formato 24h com zero à esquerda', () {
      expect(formatClock(DateTime(2026, 1, 1, 9, 5)), '09:05');
      expect(formatClock(DateTime(2026, 1, 1, 23, 59)), '23:59');
    });
  });

  group('velocidade', () {
    test('clamp 0,5–2x e rótulo pt-BR', () {
      expect(clampPlayerSpeed(0.1), 0.5);
      expect(clampPlayerSpeed(3), 2.0);
      expect(clampPlayerSpeed(double.nan), 1.0);
      expect(playerSpeedLabel(1), '1x');
      expect(playerSpeedLabel(0.5), '0,5x');
      expect(playerSpeedLabel(1.25), '1,25x');
      expect(playerSpeedLabel(1.75), '1,75x');
      expect(playerSpeeds.first, 0.5);
      expect(playerSpeeds.last, 2.0);
    });
  });

  group('faixa lembrada por série', () {
    final tracks = <({String? language, String? title})>[
      (language: 'jpn', title: 'Japonês'),
      (language: 'por', title: 'Português (dublado)'),
      (language: 'por', title: 'Português (original)'),
      (language: null, title: 'Forçada'),
    ];

    test('título exato desempata mesmo idioma', () {
      expect(
        pickPreferredTrackIndex(
          tracks,
          language: 'pt',
          title: 'Português (original)',
        ),
        2,
      );
    });

    test('idioma casa pelos aliases (pt = por/pob)', () {
      expect(pickPreferredTrackIndex(tracks, language: 'pt'), 1);
      expect(pickPreferredTrackIndex(tracks, language: 'ja'), 0);
    });

    test('sem casamento = -1 (cai na preferência global)', () {
      expect(pickPreferredTrackIndex(tracks, language: 'es'), -1);
      expect(pickPreferredTrackIndex(tracks), -1);
      expect(pickPreferredTrackIndex(const [], language: 'pt'), -1);
    });

    test('legendas das extensões: idioma preferido primeiro, estável', () {
      ExternalSubtitle sub(String lang, String url) =>
          ExternalSubtitle(lang: lang, url: url);
      final sorted = sortExternalSubtitles(
        [
          sub('spa', 'es1'),
          sub('eng', 'en1'),
          sub('pob', 'pt1'),
          sub('eng', 'en2'),
          sub('jpn', 'ja1'),
        ],
        primary: 'pt',
        secondary: 'en',
      );
      expect(sorted.map((s) => s.url), ['pt1', 'en1', 'en2', 'es1', 'ja1']);
      // Sem preferência: português ainda sobe.
      final noPref = sortExternalSubtitles([
        sub('eng', 'en'),
        sub('por', 'pt'),
      ]);
      expect(noPref.map((s) => s.url), ['pt', 'en']);
    });

    test('preferência vai e volta do mapa (persistência do main)', () {
      const pref = PlayerTrackPreference(
        audioLanguage: 'jpn',
        audioTitle: 'Japonês',
        subtitleLanguage: 'por',
        subtitlesOff: true,
      );
      final back = PlayerTrackPreference.fromMap(pref.toMap());
      expect(back.audioLanguage, 'jpn');
      expect(back.audioTitle, 'Japonês');
      expect(back.subtitleLanguage, 'por');
      expect(back.subtitleTitle, isNull);
      expect(back.subtitlesOff, isTrue);
      // Mapa vazio/lixo não quebra.
      final empty = PlayerTrackPreference.fromMap({'audioLanguage': '  '});
      expect(empty.audioLanguage, isNull);
      expect(empty.subtitlesOff, isFalse);
    });
  });
}
