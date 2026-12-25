// Clique esquerdo/toque/OK no episódio (25/12/2026, dúvida
// Leandro PC): a opção Assistir automático já existia, mas só
// valia pro OK da TV; no PC o clique caía sempre em Fontes.
// Agora a ação principal é uma só nos três lugares.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Assistir automático nasce ligado e persiste', () async {
    SharedPreferences.setMockInitialValues({});
    final s = AppSettings();
    await s.loadForProfile('padrao');
    expect(s.autoPlayEpisode, isTrue);
    s.setAutoPlayEpisode(false);
    expect(s.toTransferJson()['auto_play_episode'], isFalse);
  });

  test('ação principal única: coluna PC, card e TV', () {
    final src = File('lib/main.dart').readAsStringSync();
    // Um caminho só decide automático x fontes x menu.
    expect(src, contains('void _primaryEpisodeAction('));
    expect(src, contains('appSettings.autoPlayEpisode'));
    expect(src, contains('_play(ep)'));
    expect(src, contains('_showSources(ep)'));
    // Coluna de episódios do PC e linha da TV usam o caminho.
    expect(
      'onTapEpisode: _primaryEpisodeAction'.allMatches(src).length,
      2,
    );
    // Card de episódio (celular/tablet) também.
    expect(src, contains('onTap: ep.aired ? () => _primaryEpisodeAction(ep)'));
    // Nenhum clique principal cai direto em Fontes sem passar
    // pela opção (menu continua oferecendo Fontes na mão).
    expect(src, isNot(contains(': _showSources(ep),')));
  });

  test('botão Assistir/Continuar segue a mesma regra', () {
    final src = File('lib/main.dart').readAsStringSync();
    // Um caminho só decide automático x fontes pro botão
    // principal do Detalhe, em qualquer aparelho.
    expect(src, contains('void _primaryWatchAction()'));
    expect(src, contains('_showSources(_targetEpisode)'));
    // Coluna PC (Semantics + botão), TV e fileira
    // celular/PC chamam o caminho — nenhum botão Assistir
    // cai direto no automático ignorando a opção desligada.
    expect('_primaryWatchAction'.allMatches(src).length, 6);
    expect(src, isNot(contains('() => _play()')));
    // Menu explícito continua reproduzindo direto.
    expect(src, contains('await _play(ep);'));
  });
}
