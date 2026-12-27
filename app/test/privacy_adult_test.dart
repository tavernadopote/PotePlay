// Modo privado + conteúdo adulto + trava infantil
// (Leandro, 22/12/2026): privado não registra nada
// automaticamente; nunca registrar adulto vale só pro
// adulto; pasta de privacidade existe e é trancada pro
// perfil infantil junto das pastas globais.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/privacy.dart';
import 'package:poteplay/profiles.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    PrivacyGuard.privateMode = false;
    PrivacyGuard.neverRegisterAdult = true;
  });
  tearDown(() {
    PrivacyGuard.privateMode = false;
    PrivacyGuard.neverRegisterAdult = true;
  });

  test('modo privado bloqueia todo registro automático', () {
    PrivacyGuard.privateMode = true;
    expect(PrivacyGuard.canAutoRegister(), isFalse);
    expect(PrivacyGuard.canAutoRegister(looksAdult: true), isFalse);
    expect(PrivacyGuard.canRecordSearch, isFalse);
  });

  test('nunca registrar adulto só bloqueia o adulto', () {
    expect(PrivacyGuard.canAutoRegister(looksAdult: true), isFalse);
    expect(PrivacyGuard.canAutoRegister(), isTrue);
    expect(PrivacyGuard.canRecordSearch, isTrue);
    PrivacyGuard.neverRegisterAdult = false;
    expect(PrivacyGuard.canAutoRegister(looksAdult: true), isTrue);
  });

  test('padrões adultos: mostrar desligado, proteções ligadas', () {
    final settings = AppSettings();
    expect(settings.privateMode, isFalse);
    expect(settings.blurAdultCovers, isTrue);
    expect(settings.neverRegisterAdult, isTrue);
    // Mostrar conteúdo adulto é o inverso de hideAdult.
    expect(const Profile(id: 'novo', name: 'Novo').hideAdult, isTrue);
    expect(
      Profile.fromJson({'id': 'antigo', 'name': 'Antigo'}).hideAdult,
      isTrue,
    );
    // Privado é de sessão: não viaja na exportação.
    expect(settings.toTransferJson().containsKey('private_mode'), isFalse);
    expect(
      AppSettings.profileSettingKeys,
      containsAll(['blur_adult_covers', 'never_register_adult']),
    );
  });

  test('migração adulta só preenche chave ausente', () async {
    // Perfil antigo que nunca mexeu nas proteções: a ausência
    // das chaves migra para o padrão seguro.
    SharedPreferences.setMockInitialValues({});
    final migrated = AppSettings();
    await migrated.loadForProfile('padrao');
    expect(migrated.blurAdultCovers, isTrue);
    expect(migrated.neverRegisterAdult, isTrue);

    // False persistido é escolha explícita, não ausência:
    // a migração não religa por cima da pessoa.
    SharedPreferences.setMockInitialValues({
      'blur_adult_covers': false,
      'never_register_adult': false,
    });
    final explicit = AppSettings();
    await explicit.loadForProfile('padrao');
    expect(explicit.blurAdultCovers, isFalse);
    expect(explicit.neverRegisterAdult, isFalse);
  });

  test('guarda ligada nos registros automáticos', () {
    final main = File('lib/main.dart').readAsStringSync();
    final player = File('lib/player.dart').readAsStringSync();
    final localBase = File('lib/local_base.dart').readAsStringSync();
    // Histórico de pesquisa, marcação automática e posição.
    expect(main, contains('PrivacyGuard.canRecordSearch'));
    expect(main, contains('onWatched: () async {'));
    expect(
      main,
      contains('if (!PrivacyGuard.canAutoRegister(looksAdult: item.looksAdult))'),
    );
    // Progresso e base local.
    expect(player, contains('PrivacyGuard.canAutoRegister'));
    expect(localBase, contains('PrivacyGuard.canAutoRegister'));
  });

  test('pasta de privacidade e travas do perfil infantil', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains("title: 'Privacidade e conteúdo adulto'"));
    expect(main, contains('Mostrar conteúdo adulto'));
    expect(main, contains('Borrar capas de conteúdo adulto'));
    expect(
      main,
      contains('Nunca registrar conteúdo adulto automaticamente'),
    );
    expect(main, contains('Bloqueado no perfil infantil'));
    // Classificação obrigatória e sem padrão: pasta nova
    // não nasce aberta pro infantil por esquecimento.
    expect(main, contains('required this.kidAllowed'));
    expect(main, isNot(contains('this.kidAllowed =')));
    // Trancadas: perfis, contas, torrent, extensões, canais,
    // privacidade, parear celular com TV (leva logins),
    // armazenamento, otimização e sobre (atualização do
    // aparelho). Abertas só as do próprio perfil: aparência,
    // tela inicial, player e localização.
    expect('kidAllowed: false'.allMatches(main).length, 11);
    expect('kidAllowed: true'.allMatches(main).length, 4);
    expect(main, contains('c.kidLocked && profileStore.active.kid'));
    // Resumo de pasta trancada não vaza estado de conta.
    expect(
      "'Bloqueado no perfil infantil'".allMatches(main).length,
      greaterThanOrEqualTo(3),
    );
  });
}
