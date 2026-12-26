/// Idiomas para áudio/legenda: nome em português + códigos que o
/// mpv entende (ISO 639-1 e 639-2, incluindo variantes pob/por).
class AppLanguage {
  const AppLanguage(this.code, this.name, this.aliases);
  final String code; // código guardado (ISO 639-1 quando existe)
  final String name; // nome em português
  final List<String> aliases; // códigos aceitos nas faixas/alang
}

const appLanguages = <AppLanguage>[
  AppLanguage('pt', 'Português', ['pt', 'por', 'pob', 'pt-br', 'pt-pt']),
  AppLanguage('en', 'Inglês', ['en', 'eng']),
  AppLanguage('ja', 'Japonês', ['ja', 'jpn']),
  AppLanguage('ko', 'Coreano', ['ko', 'kor']),
  AppLanguage('zh', 'Chinês', ['zh', 'chi', 'zho', 'zh-cn', 'zh-tw']),
  AppLanguage('es', 'Espanhol', ['es', 'spa']),
  AppLanguage('fr', 'Francês', ['fr', 'fra', 'fre']),
  AppLanguage('de', 'Alemão', ['de', 'deu', 'ger']),
  AppLanguage('it', 'Italiano', ['it', 'ita']),
  AppLanguage('ru', 'Russo', ['ru', 'rus']),
  AppLanguage('ar', 'Árabe', ['ar', 'ara']),
  AppLanguage('hi', 'Hindi', ['hi', 'hin']),
  AppLanguage('nl', 'Holandês', ['nl', 'nld', 'dut']),
  AppLanguage('pl', 'Polonês', ['pl', 'pol']),
  AppLanguage('tr', 'Turco', ['tr', 'tur']),
  AppLanguage('sv', 'Sueco', ['sv', 'swe']),
  AppLanguage('da', 'Dinamarquês', ['da', 'dan']),
  AppLanguage('no', 'Norueguês', ['no', 'nor', 'nb', 'nn']),
  AppLanguage('fi', 'Finlandês', ['fi', 'fin']),
  AppLanguage('cs', 'Tcheco', ['cs', 'ces', 'cze']),
  AppLanguage('hu', 'Húngaro', ['hu', 'hun']),
  AppLanguage('el', 'Grego', ['el', 'ell', 'gre']),
  AppLanguage('he', 'Hebraico', ['he', 'heb']),
  AppLanguage('th', 'Tailandês', ['th', 'tha']),
  AppLanguage('vi', 'Vietnamita', ['vi', 'vie']),
  AppLanguage('id', 'Indonésio', ['id', 'ind']),
  AppLanguage('ms', 'Malaio', ['ms', 'msa', 'may']),
  AppLanguage('uk', 'Ucraniano', ['uk', 'ukr']),
  AppLanguage('ro', 'Romeno', ['ro', 'ron', 'rum']),
  AppLanguage('bg', 'Búlgaro', ['bg', 'bul']),
  AppLanguage('hr', 'Croata', ['hr', 'hrv']),
  AppLanguage('sr', 'Sérvio', ['sr', 'srp']),
  AppLanguage('sk', 'Eslovaco', ['sk', 'slk', 'slo']),
  AppLanguage('sl', 'Esloveno', ['sl', 'slv']),
  AppLanguage('lt', 'Lituano', ['lt', 'lit']),
  AppLanguage('lv', 'Letão', ['lv', 'lav']),
  AppLanguage('et', 'Estoniano', ['et', 'est']),
  AppLanguage('fa', 'Persa', ['fa', 'fas', 'per']),
  AppLanguage('ur', 'Urdu', ['ur', 'urd']),
  AppLanguage('bn', 'Bengali', ['bn', 'ben']),
  AppLanguage('ta', 'Tâmil', ['ta', 'tam']),
  AppLanguage('te', 'Telugo', ['te', 'tel']),
  AppLanguage('ml', 'Malaiala', ['ml', 'mal']),
  AppLanguage('fil', 'Filipino', ['fil', 'tl', 'tgl']),
  AppLanguage('ca', 'Catalão', ['ca', 'cat']),
  AppLanguage('eu', 'Basco', ['eu', 'eus', 'baq']),
  AppLanguage('gl', 'Galego', ['gl', 'glg']),
  AppLanguage('is', 'Islandês', ['is', 'isl', 'ice']),
  AppLanguage('ga', 'Irlandês', ['ga', 'gle']),
  AppLanguage('cy', 'Galês', ['cy', 'cym', 'wel']),
  AppLanguage('sq', 'Albanês', ['sq', 'sqi', 'alb']),
  AppLanguage('mk', 'Macedônio', ['mk', 'mkd', 'mac']),
  AppLanguage('ka', 'Georgiano', ['ka', 'kat', 'geo']),
  AppLanguage('hy', 'Armênio', ['hy', 'hye', 'arm']),
  AppLanguage('az', 'Azerbaijano', ['az', 'aze']),
  AppLanguage('kk', 'Cazaque', ['kk', 'kaz']),
  AppLanguage('uz', 'Uzbeque', ['uz', 'uzb']),
  AppLanguage('mn', 'Mongol', ['mn', 'mon']),
  AppLanguage('ne', 'Nepalês', ['ne', 'nep']),
  AppLanguage('si', 'Cingalês', ['si', 'sin']),
  AppLanguage('km', 'Khmer', ['km', 'khm']),
  AppLanguage('lo', 'Laosiano', ['lo', 'lao']),
  AppLanguage('my', 'Birmanês', ['my', 'mya', 'bur']),
  AppLanguage('sw', 'Suaíli', ['sw', 'swa']),
  AppLanguage('am', 'Amárico', ['am', 'amh']),
  AppLanguage('ha', 'Hauçá', ['ha', 'hau']),
  AppLanguage('yo', 'Iorubá', ['yo', 'yor']),
  AppLanguage('zu', 'Zulu', ['zu', 'zul']),
  AppLanguage('af', 'Africâner', ['af', 'afr']),
];

AppLanguage? languageByCode(String? code) {
  if (code == null || code.trim().isEmpty) return null;
  final raw = code.trim().toLowerCase().replaceAll('_', '-');
  // Extensão de legenda escreve nome, não só código:
  // "Portuguese (Brazil)", "Brazilian Portuguese", "English
  // (US)" precisam casar igual a pt/en, senão a fonte com
  // legenda no idioma da pessoa cai no grupo errado.
  final base = raw.split(RegExp(r'[\s(/]')).first;
  const names = {
    'portuguese': 'pt',
    'português': 'pt',
    'brazilian': 'pt',
    'brasileiro': 'pt',
    'english': 'en',
    'inglês': 'en',
    'spanish': 'es',
    'español': 'es',
    'japanese': 'ja',
    'japonês': 'ja',
    'korean': 'ko',
    'coreano': 'ko',
    'french': 'fr',
    'français': 'fr',
    'german': 'de',
    'deutsch': 'de',
    'italian': 'it',
    'italiano': 'it',
  };
  final normalized = names[base] ?? base;
  for (final l in appLanguages) {
    if (l.code == normalized || l.aliases.contains(normalized)) return l;
    if (l.aliases.contains(raw)) return l;
  }
  return null;
}

String languageName(String? code) => code == null || code.isEmpty
    ? 'Nenhum'
    : (languageByCode(code)?.name ?? code);

/// Valor de alang/slang do mpv: primário, depois secundário, com
/// todos os aliases. Vazio = sem preferência (primeira faixa).
String mpvLangPreference(String? primary, String? secondary) {
  final parts = <String>[];
  for (final code in [primary, secondary]) {
    final lang = languageByCode(code);
    if (lang != null) parts.addAll(lang.aliases);
  }
  return parts.join(',');
}

/// Escolhe o índice da faixa pela prioridade: primário, secundário,
/// senão a primeira. [trackLanguages] são os códigos das faixas.
int pickTrackIndex(
  List<String?> trackLanguages,
  String? primary,
  String? secondary,
) {
  final matched = pickTrackIndexOrNull(trackLanguages, primary, secondary);
  if (matched != null) return matched;
  return trackLanguages.isEmpty ? -1 : 0;
}

/// Igual a [pickTrackIndex], mas sem inventar a primeira
/// faixa quando nenhum idioma casa. Trocar faixa cedo sem
/// casamento pode derrubar seleção/decoder em fonte frágil;
/// quem chama só força a primeira se a seleção atual ainda
/// é automática/nenhuma.
int? pickTrackIndexOrNull(
  List<String?> trackLanguages,
  String? primary,
  String? secondary,
) {
  for (final wanted in [primary, secondary]) {
    final lang = languageByCode(wanted);
    if (lang == null) continue;
    for (var i = 0; i < trackLanguages.length; i++) {
      final t = languageByCode(trackLanguages[i])?.code;
      if (t == lang.code) return i;
    }
  }
  return null;
}

/// Migra o valor antigo ('pt,por,pob,eng') para o código primário.
String? migrateOldLang(String? old) {
  if (old == null || old.isEmpty) return null;
  return languageByCode(old.split(',').first.trim())?.code;
}
