import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/languages.dart';

void main() {
  test('prioridade primário, secundário, primeira', () {
    // Anime sem português: primário pt, secundário ja -> japonês.
    expect(pickTrackIndex(['en', 'ja', 'ko'], 'pt', 'ja'), 1);
    // Com português (pob): primário vence.
    expect(pickTrackIndex(['en', 'pob', 'ja'], 'pt', 'ja'), 1);
    // Nenhum marcado: primeira faixa.
    expect(pickTrackIndex(['en', 'ja'], null, null), 0);
    // Nenhum dos dois existe: primeira faixa.
    expect(pickTrackIndex(['en', 'ko'], 'pt', 'ja'), 0);
  });

  test('alang/slang em ordem e migração do valor antigo', () {
    expect(mpvLangPreference('pt', 'ja'), 'pt,por,pob,pt-br,pt-pt,ja,jpn');
    expect(mpvLangPreference(null, null), '');
    expect(migrateOldLang('pt,por,pob,eng'), 'pt');
    expect(migrateOldLang('jpn,eng,pt,por'), 'ja');
    expect(languageName(null), 'Nenhum');
  });
}
