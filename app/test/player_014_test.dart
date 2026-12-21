import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/player.dart';

void main() {
  group('ir pra tempo específico (0.1.4)', () {
    test('mm:ss e hh:mm:ss válidos', () {
      expect(
        parsePlayerTimeInput('23:14'),
        const Duration(minutes: 23, seconds: 14),
      );
      expect(parsePlayerTimeInput('0:00'), Duration.zero);
      expect(
        parsePlayerTimeInput('1:02:03'),
        const Duration(hours: 1, minutes: 2, seconds: 3),
      );
      expect(
        parsePlayerTimeInput(' 12:05 '),
        const Duration(minutes: 12, seconds: 5),
      );
      // Formato curto aceita minutos além de 59.
      expect(parsePlayerTimeInput('90:00'), const Duration(minutes: 90));
    });

    test('formatos inválidos voltam null', () {
      for (final bad in [
        '',
        'abc',
        '12',
        '12:60',
        '1:60:00',
        '1:02:60',
        '-1:00',
        '+1:00',
        '1:2:3:4',
        ':30',
        '12:',
        '1.5:00',
      ]) {
        expect(parsePlayerTimeInput(bad), isNull, reason: bad);
      }
    });

    test('alvo trava no começo e no fim conhecido', () {
      const duration = Duration(minutes: 40);
      expect(
        clampPlayerSeekTarget(const Duration(minutes: 50), duration),
        duration,
      );
      expect(
        clampPlayerSeekTarget(const Duration(seconds: -5), duration),
        Duration.zero,
      );
      expect(
        clampPlayerSeekTarget(const Duration(minutes: 10), Duration.zero),
        const Duration(minutes: 10),
      );
    });

    test('stepper anda com carry e trava nas pontas', () {
      const duration = Duration(hours: 1);
      // 59s + 1s vira o minuto seguinte.
      expect(
        stepPlayerTimeDraft(
          const Duration(seconds: 59),
          const Duration(seconds: 1),
          duration,
        ),
        const Duration(minutes: 1),
      );
      // Não passa do fim nem volta antes do zero.
      expect(
        stepPlayerTimeDraft(
          const Duration(minutes: 59),
          const Duration(minutes: 5),
          duration,
        ),
        duration,
      );
      expect(
        stepPlayerTimeDraft(
          const Duration(minutes: 1),
          const Duration(minutes: -5),
          duration,
        ),
        Duration.zero,
      );
      // Sem duração conhecida, teto alto mas finito.
      expect(
        stepPlayerTimeDraft(
          const Duration(hours: 99, minutes: 59, seconds: 59),
          const Duration(seconds: 1),
          Duration.zero,
        ),
        const Duration(hours: 99, minutes: 59, seconds: 59),
      );
    });
  });

  group('capítulos reais (0.1.4)', () {
    PlayerChapter ch(int minutes, String title) => PlayerChapter(
      start: Duration(minutes: minutes),
      title: title,
    );

    test('ordena, deduplica, numera sem título e corta fora do vídeo', () {
      final chapters = sanitizePlayerChapters([
        ch(20, 'Final'),
        ch(0, 'Opening'),
        ch(10, ''),
        ch(10, 'Meio'),
        ch(-1, 'Inválido'),
        ch(45, 'Depois do fim'),
      ], duration: const Duration(minutes: 40));
      expect(chapters.map((c) => c.title), ['Opening', 'Meio', 'Final']);
      expect(chapters.map((c) => c.start), [
        Duration.zero,
        const Duration(minutes: 10),
        const Duration(minutes: 20),
      ]);

      final unnamed = sanitizePlayerChapters([ch(0, ''), ch(5, 'null')]);
      expect(unnamed.map((c) => c.title), ['Capítulo 1', 'Capítulo 2']);
    });

    test('menos de 2 capítulos não vira lista', () {
      expect(sanitizePlayerChapters(const []), isEmpty);
      expect(sanitizePlayerChapters([ch(0, 'Único')]), isEmpty);
      // Dois no mesmo tempo contam como um só.
      expect(sanitizePlayerChapters([ch(0, 'A'), ch(0, 'B')]), isEmpty);
    });

    test('atual, anterior e próximo', () {
      final chapters = sanitizePlayerChapters([
        ch(0, 'Opening'),
        ch(10, 'Meio'),
        ch(20, 'Final'),
      ]);
      expect(
        currentPlayerChapterIndex(chapters, const Duration(minutes: 12)),
        1,
      );
      expect(
        nextPlayerChapter(chapters, const Duration(minutes: 12))?.title,
        'Final',
      );
      expect(nextPlayerChapter(chapters, const Duration(minutes: 25)), isNull);
      // Passado de 3s do início: anterior volta pro começo do atual.
      expect(
        previousPlayerChapter(chapters, const Duration(minutes: 12))?.title,
        'Meio',
      );
      // Perto do início: vai pro capítulo de trás.
      expect(
        previousPlayerChapter(
          chapters,
          const Duration(minutes: 10, seconds: 2),
        )?.title,
        'Opening',
      );
      expect(
        previousPlayerChapter(chapters, const Duration(seconds: 2)),
        isNull,
      );
    });
  });

  group('normalização de volume (0.1.4)', () {
    test('desligada limpa a cadeia af', () {
      expect(playerNormalizeAf(enabled: false, economicMode: false), '');
      expect(playerNormalizeAf(enabled: false, economicMode: true), '');
    });

    test('ligada usa loudnorm; econômico cai pro dynaudnorm leve', () {
      expect(
        playerNormalizeAf(enabled: true, economicMode: false),
        'lavfi=[loudnorm=I=-16:TP=-1.5:LRA=11]',
      );
      expect(
        playerNormalizeAf(enabled: true, economicMode: true),
        'lavfi=[dynaudnorm=f=150:g=15:p=0.95]',
      );
    });
  });
}
