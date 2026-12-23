// Animes da temporada AniList (Leandro, 23/12/2026).
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/anilist.dart';
import 'package:poteplay/settings.dart';

void main() {
  test('temporada atual por mês, dezembro vira inverno do ano seguinte', () {
    expect(AniListApi.currentSeason(DateTime(2026, 12, 23)), ('WINTER', 2027));
    expect(AniListApi.currentSeason(DateTime(2026, 7, 1)), ('SUMMER', 2026));
    expect(AniListApi.seasonLabel('SUMMER', 2026), 'Verão 2026');
  });

  test('carrossel da temporada nasce nas fileiras padrão', () {
    expect(AppSettings.defaultHomeRows, contains('anilist:season'));
  });
}
