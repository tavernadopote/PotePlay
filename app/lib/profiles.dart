import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';
import 'simkl.dart';

/// Um perfil de família local (sem conta na nuvem por enquanto).
/// Cada perfil tem tema/cor/fonte/layout próprios (prefixo nas
/// configurações), login Simkl próprio (tokens por perfil) e filtro
/// adulto nas recomendações.
class Profile {
  const Profile({
    required this.id,
    required this.name,
    this.emoji = '🍺',
    this.kid = false,
    this.ageCeiling, // Livre=0, 10, 12, 14, 16; adulto: null (vê tudo)
    this.pinHash,
    this.hideAdult = true,
  });

  final String id;
  final String name;
  final String emoji;
  final bool kid;
  final int? ageCeiling;
  final String? pinHash; // SHA-256 com o id como sal; PIN nunca em claro
  final bool hideAdult;

  bool get hasPin => pinHash != null && pinHash!.isNotEmpty;

  String get ageLabel => !kid
      ? 'Adulto'
      : ageCeiling == 0
      ? 'Infantil · Livre'
      : 'Infantil · até $ageCeiling anos';

  static String hashPin(String id, String pin) =>
      sha256.convert(utf8.encode('$id:$pin')).toString();

  bool checkPin(String pin) => hasPin && hashPin(id, pin) == pinHash;

  Profile copyWith({
    String? name,
    String? emoji,
    bool? kid,
    int? ageCeiling,
    bool clearAgeCeiling = false,
    String? pinHash,
    bool clearPin = false,
    bool? hideAdult,
  }) => Profile(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    kid: kid ?? this.kid,
    ageCeiling: clearAgeCeiling ? null : (ageCeiling ?? this.ageCeiling),
    pinHash: clearPin ? null : (pinHash ?? this.pinHash),
    hideAdult: hideAdult ?? this.hideAdult,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'emoji': emoji,
    'kid': kid,
    'ageCeiling': ageCeiling,
    'pinHash': pinHash,
    'hideAdult': hideAdult,
  };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    id: j['id'].toString(),
    name: (j['name'] ?? 'Perfil').toString(),
    emoji: (j['emoji'] ?? '🍺').toString(),
    kid: j['kid'] == true,
    ageCeiling: (j['ageCeiling'] as num?)?.toInt(),
    pinHash: j['pinHash']?.toString(),
    hideAdult: j['hideAdult'] != false,
  );

  /// Filtro adulto/idade do perfil em TODAS as telas (Home,
  /// Descobrir, busca, biblioteca, calendário, relacionados).
  /// Sem classificação conhecida some no infantil; com
  /// classificação, respeita o teto do perfil.
  bool allowsItem(MediaItem item) {
    final cert = item.certificationAge;
    if (kid && (cert == null || (ageCeiling != null && cert > ageCeiling!))) {
      return false;
    }
    if ((kid || hideAdult) && item.looksAdult) return false;
    return true;
  }
}

const profileEmojis = [
  '🍺',
  '🦊',
  '🐼',
  '🦉',
  '🐙',
  '🌙',
  '⭐',
  '🎲',
  '🍄',
  '🐲',
  '🦄',
  '🐢',
  '🍓',
  '🎮',
  '📚',
  '🚀',
  '🌻',
  '🐱',
  '🐶',
  '👾',
];

/// Rostinhos de pessoa pros avatares (Leandro, 19/12/2026):
/// dois rostos base (masculino/feminino) que abrem variações
/// de idade × cor de pele. Minimizado: só rosto, sem variação
/// inútil de roupa/cabelo. Guardado no mesmo campo emoji.
const profileFaceTones = ['🏻', '🏼', '🏽', '🏾', '🏿'];
final profileFacesMale = [
  for (final base in ['👦', '👨', '👴'])
    for (final tone in profileFaceTones) '$base$tone',
];
final profileFacesFemale = [
  for (final base in ['👧', '👩', '👵'])
    for (final tone in profileFaceTones) '$base$tone',
];

/// Lista de perfis + perfil ativo, persistidos localmente.
/// App zerado NÃO nasce com usuário fantasma (Leandro,
/// 19/12/2026): [needsFirstProfile] fica ligado até a pessoa
/// criar o primeiro usuário — que vira o perfil padrão e herda
/// as chaves legadas sem prefixo. Instalação existente (com
/// perfis salvos) nunca vê isso.
class ProfileStore extends ChangeNotifier {
  static const defaultId = 'padrao';
  List<Profile> profiles = const [Profile(id: defaultId, name: 'Principal')];
  String activeId = defaultId;

  /// Verdadeiro só no app zerado, antes do primeiro usuário
  /// ser criado de verdade. Não persiste o fantasma: fechar e
  /// abrir de novo continua pedindo a criação.
  bool needsFirstProfile = false;

  Profile get active => profiles.firstWhere(
    (p) => p.id == activeId,
    orElse: () => profiles.first,
  );

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('profiles_v1');
    if (raw == null || raw.isEmpty) {
      // Zerado: placeholder só em memória (o resto do app
      // precisa de um ativo), nada salvo — sem usuário
      // fantasma pra voltar entrar sem criar.
      profiles = const [Profile(id: defaultId, name: 'Principal')];
      activeId = defaultId;
      needsFirstProfile = true;
    } else {
      needsFirstProfile = false;
      // JSON corrompido (gravação interrompida, edição manual)
      // não derruba a abertura: item ilegível é pulado e, se
      // nada sobrar, cai no perfil padrão em memória — o bruto
      // salvo não é sobrescrito aqui, só numa próxima alteração.
      final list = <Profile>[];
      try {
        for (final e in jsonDecode(raw) as List) {
          try {
            list.add(Profile.fromJson((e as Map).cast<String, dynamic>()));
          } catch (_) {}
        }
      } catch (_) {}
      profiles = list.isEmpty
          ? const [Profile(id: defaultId, name: 'Principal')]
          : list;
      activeId = prefs.getString('active_profile') ?? profiles.first.id;
      if (!profiles.any((p) => p.id == activeId)) {
        activeId = profiles.first.id;
      }
    }
    notifyListeners();
  }

  Future<void> _save() async {
    // Salvar perfis = eles existem de verdade (importar config
    // no app zerado atualiza o placeholder e ele vira real;
    // sem isto o próximo create substituiria todo mundo).
    needsFirstProfile = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'profiles_v1',
      jsonEncode([for (final p in profiles) p.toJson()]),
    );
    await prefs.setString('active_profile', activeId);
  }

  /// Id novo que não colide com os existentes (criar/clonar/
  /// importar vários no mesmo milissegundo não pode repetir).
  String _newId() {
    final base = 'p${DateTime.now().millisecondsSinceEpoch}';
    var id = base;
    var n = 1;
    while (profiles.any((p) => p.id == id)) {
      id = '${base}_${n++}';
    }
    return id;
  }

  Future<Profile> create({
    required String name,
    String emoji = '🍺',
    bool kid = false,
    int? ageCeiling,
    String? pin,
    bool hideAdult = true,
  }) async {
    // Primeiro usuário do app zerado substitui o placeholder
    // e vira o padrão (herda chaves legadas sem prefixo).
    final id = needsFirstProfile ? defaultId : _newId();
    final profile = Profile(
      id: id,
      name: name.trim().isEmpty ? 'Perfil' : name.trim(),
      emoji: emoji,
      kid: kid,
      ageCeiling: kid ? (ageCeiling ?? 0) : null,
      pinHash: (pin == null || pin.isEmpty) ? null : Profile.hashPin(id, pin),
      hideAdult: hideAdult,
    );
    profiles = needsFirstProfile ? [profile] : [...profiles, profile];
    needsFirstProfile = false;
    if (id == defaultId) activeId = defaultId;
    await _save();
    notifyListeners();
    return profile;
  }

  /// Clona um perfil: nome + " (cópia)", emoji, infantil/teto,
  /// filtro adulto e as configurações do perfil (allowlist
  /// [AppSettings.profileSettingKeys] copiada chave a chave do
  /// prefixo de origem pro novo).
  ///
  /// O que NÃO clona, de propósito:
  /// - PIN: o hash é salgado com o id do perfil, então copiar
  ///   o hash nem validaria no clone — e duplicar credencial
  ///   sem a pessoa digitar é má ideia. O clone nasce sem PIN;
  ///   quem quiser define um novo nele.
  /// - Login Simkl (tokens) e progresso de reprodução: o
  ///   clone começa deslogado e sem histórico, só com a cara
  ///   e os ajustes do original.
  ///
  /// Retorna null se o perfil não existe. Não troca o ativo.
  Future<Profile?> clone(String id) async {
    Profile? source;
    for (final p in profiles) {
      if (p.id == id) source = p;
    }
    if (source == null) return null;
    final newId = _newId();
    final name = '${source.name} (cópia)';
    final profile = Profile(
      id: newId,
      name: name.length > 60 ? name.substring(0, 60).trim() : name,
      emoji: source.emoji,
      kid: source.kid,
      ageCeiling: source.ageCeiling,
      pinHash: null,
      hideAdult: source.hideAdult,
    );
    final prefs = await SharedPreferences.getInstance();
    final fromPrefix = id == defaultId ? '' : 'profile_${id}_';
    final toPrefix = 'profile_${newId}_';
    for (final key in AppSettings.profileSettingKeys) {
      final value = prefs.get('$fromPrefix$key');
      switch (value) {
        case String v:
          await prefs.setString('$toPrefix$key', v);
        case bool v:
          await prefs.setBool('$toPrefix$key', v);
        case int v:
          await prefs.setInt('$toPrefix$key', v);
        case double v:
          await prefs.setDouble('$toPrefix$key', v);
        case List v:
          await prefs.setStringList('$toPrefix$key', v.cast<String>());
      }
    }
    profiles = [...profiles, profile];
    await _save();
    notifyListeners();
    return profile;
  }

  Future<void> update(Profile profile) async {
    profiles = [for (final p in profiles) p.id == profile.id ? profile : p];
    await _save();
    notifyListeners();
  }

  /// Exclui o perfil e seus dados locais (configurações e tokens Simkl
  /// com o prefixo dele). Não exclui o último perfil.
  Future<bool> delete(String id) async {
    if (profiles.length <= 1) return false;
    profiles = profiles.where((p) => p.id != id).toList();
    if (activeId == id) activeId = profiles.first.id;
    final prefs = await SharedPreferences.getInstance();
    final prefix = id == defaultId ? '' : 'profile_${id}_';
    if (prefix.isNotEmpty) {
      for (final key in prefs.getKeys().where((k) => k.startsWith(prefix))) {
        await prefs.remove(key);
      }
    }
    await _save();
    notifyListeners();
    return true;
  }

  Future<void> setActive(String id) async {
    activeId = id;
    await _save();
    notifyListeners();
  }
}
