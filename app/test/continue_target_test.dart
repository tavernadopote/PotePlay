import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/simkl.dart';

void main() {
  EpisodeItem ep(int n, {bool aired = true, bool special = false}) =>
      EpisodeItem(number: n, aired: aired, isSpecial: special);

  test('11/12 assistidos aponta T1:E12 mesmo não lançado', () {
    final eps = [for (var i = 1; i <= 12; i++) ep(i, aired: i < 12)];
    final watched = {for (var i = 1; i <= 11; i++) '1:$i'};
    expect(continueTargetEpisode(eps, watched, const {})?.number, 12);
  });

  test('progresso real vence próximo não assistido', () {
    final eps = [ep(1), ep(2), ep(3)];
    expect(
      continueTargetEpisode(eps, {'1:1'}, {'1:3': 0.4})?.number,
      3,
    );
  });

  test('especial não vira alvo e tudo assistido reassiste', () {
    final eps = [ep(1), ep(2, special: true)];
    expect(continueTargetEpisode(eps, {'1:1'}, const {})?.number, 1);
    expect(continueTargetEpisode(const [], const {}, const {}), isNull);
  });
}
