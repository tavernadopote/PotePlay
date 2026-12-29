/// Países do filtro do Descobrir (Leandro, 28/12/2026):
/// antes eram só ~55 num dropdown, sem pesquisa — país fora
/// da lista simplesmente não existia pra filtrar. Agora são
/// todos os códigos ISO 3166-1 alpha-2 (249), nome em
/// português pra tela e em inglês pra casar com o que as
/// fontes mandam no item. A lista básica (produção de
/// filme/série/anime mais comum) aparece sem procura; a
/// barra de pesquisa acha qualquer um dos 249 pelo nome
/// (com ou sem acento), pelo nome em inglês ou pelo código.
class AppCountry {
  const AppCountry(this.code, this.name, this.englishName);

  /// Código ISO alpha-2 minúsculo, como o filtro guarda.
  final String code;

  /// Nome em português, como aparece na tela.
  final String name;

  /// Nome em inglês, como Simkl/TMDB costumam mandar.
  final String englishName;
}

const appCountries = <AppCountry>[
  AppCountry('af', 'Afeganistão', 'Afghanistan'),
  AppCountry('za', 'África do Sul', 'South Africa'),
  AppCountry('al', 'Albânia', 'Albania'),
  AppCountry('de', 'Alemanha', 'Germany'),
  AppCountry('ad', 'Andorra', 'Andorra'),
  AppCountry('ao', 'Angola', 'Angola'),
  AppCountry('ai', 'Anguila', 'Anguilla'),
  AppCountry('aq', 'Antártida', 'Antarctica'),
  AppCountry('ag', 'Antígua e Barbuda', 'Antigua & Barbuda'),
  AppCountry('sa', 'Arábia Saudita', 'Saudi Arabia'),
  AppCountry('dz', 'Argélia', 'Algeria'),
  AppCountry('ar', 'Argentina', 'Argentina'),
  AppCountry('am', 'Armênia', 'Armenia'),
  AppCountry('aw', 'Aruba', 'Aruba'),
  AppCountry('au', 'Austrália', 'Australia'),
  AppCountry('at', 'Áustria', 'Austria'),
  AppCountry('az', 'Azerbaijão', 'Azerbaijan'),
  AppCountry('bs', 'Bahamas', 'Bahamas'),
  AppCountry('bd', 'Bangladesh', 'Bangladesh'),
  AppCountry('bb', 'Barbados', 'Barbados'),
  AppCountry('bh', 'Barein', 'Bahrain'),
  AppCountry('be', 'Bélgica', 'Belgium'),
  AppCountry('bz', 'Belize', 'Belize'),
  AppCountry('bj', 'Benin', 'Benin'),
  AppCountry('bm', 'Bermudas', 'Bermuda'),
  AppCountry('by', 'Bielorrússia', 'Belarus'),
  AppCountry('bo', 'Bolívia', 'Bolivia'),
  AppCountry('ba', 'Bósnia e Herzegovina', 'Bosnia & Herzegovina'),
  AppCountry('bw', 'Botsuana', 'Botswana'),
  AppCountry('br', 'Brasil', 'Brazil'),
  AppCountry('bn', 'Brunei', 'Brunei'),
  AppCountry('bg', 'Bulgária', 'Bulgaria'),
  AppCountry('bf', 'Burquina Faso', 'Burkina Faso'),
  AppCountry('bi', 'Burundi', 'Burundi'),
  AppCountry('bt', 'Butão', 'Bhutan'),
  AppCountry('cv', 'Cabo Verde', 'Cape Verde'),
  AppCountry('cm', 'Camarões', 'Cameroon'),
  AppCountry('kh', 'Camboja', 'Cambodia'),
  AppCountry('ca', 'Canadá', 'Canada'),
  AppCountry('qa', 'Catar', 'Qatar'),
  AppCountry('kz', 'Cazaquistão', 'Kazakhstan'),
  AppCountry('td', 'Chade', 'Chad'),
  AppCountry('cl', 'Chile', 'Chile'),
  AppCountry('cn', 'China', 'China'),
  AppCountry('cy', 'Chipre', 'Cyprus'),
  AppCountry('va', 'Cidade do Vaticano', 'Vatican City'),
  AppCountry('co', 'Colômbia', 'Colombia'),
  AppCountry('km', 'Comores', 'Comoros'),
  AppCountry('cg', 'Congo', 'Congo - Brazzaville'),
  AppCountry('cd', 'Congo (Rep. Democrática)', 'Congo - Kinshasa'),
  AppCountry('kp', 'Coreia do Norte', 'North Korea'),
  AppCountry('kr', 'Coreia do Sul', 'South Korea'),
  AppCountry('ci', 'Costa do Marfim', 'Côte d’Ivoire'),
  AppCountry('cr', 'Costa Rica', 'Costa Rica'),
  AppCountry('hr', 'Croácia', 'Croatia'),
  AppCountry('cu', 'Cuba', 'Cuba'),
  AppCountry('cw', 'Curaçao', 'Curaçao'),
  AppCountry('dk', 'Dinamarca', 'Denmark'),
  AppCountry('dj', 'Djibuti', 'Djibouti'),
  AppCountry('dm', 'Dominica', 'Dominica'),
  AppCountry('eg', 'Egito', 'Egypt'),
  AppCountry('sv', 'El Salvador', 'El Salvador'),
  AppCountry('ae', 'Emirados Árabes Unidos', 'United Arab Emirates'),
  AppCountry('ec', 'Equador', 'Ecuador'),
  AppCountry('er', 'Eritreia', 'Eritrea'),
  AppCountry('sk', 'Eslováquia', 'Slovakia'),
  AppCountry('si', 'Eslovênia', 'Slovenia'),
  AppCountry('es', 'Espanha', 'Spain'),
  AppCountry('sz', 'Essuatíni', 'Eswatini'),
  AppCountry('ee', 'Estônia', 'Estonia'),
  AppCountry('et', 'Etiópia', 'Ethiopia'),
  AppCountry('us', 'EUA', 'United States'),
  AppCountry('fj', 'Fiji', 'Fiji'),
  AppCountry('ph', 'Filipinas', 'Philippines'),
  AppCountry('fi', 'Finlândia', 'Finland'),
  AppCountry('fr', 'França', 'France'),
  AppCountry('ga', 'Gabão', 'Gabon'),
  AppCountry('gm', 'Gâmbia', 'Gambia'),
  AppCountry('gh', 'Gana', 'Ghana'),
  AppCountry('ge', 'Geórgia', 'Georgia'),
  AppCountry('gi', 'Gibraltar', 'Gibraltar'),
  AppCountry('gd', 'Granada', 'Grenada'),
  AppCountry('gr', 'Grécia', 'Greece'),
  AppCountry('gl', 'Groenlândia', 'Greenland'),
  AppCountry('gp', 'Guadalupe', 'Guadeloupe'),
  AppCountry('gu', 'Guam', 'Guam'),
  AppCountry('gt', 'Guatemala', 'Guatemala'),
  AppCountry('gg', 'Guernsey', 'Guernsey'),
  AppCountry('gy', 'Guiana', 'Guyana'),
  AppCountry('gf', 'Guiana Francesa', 'French Guiana'),
  AppCountry('gn', 'Guiné', 'Guinea'),
  AppCountry('gq', 'Guiné Equatorial', 'Equatorial Guinea'),
  AppCountry('gw', 'Guiné-Bissau', 'Guinea-Bissau'),
  AppCountry('ht', 'Haiti', 'Haiti'),
  AppCountry('nl', 'Holanda', 'Netherlands'),
  AppCountry('hn', 'Honduras', 'Honduras'),
  AppCountry('hk', 'Hong Kong', 'Hong Kong SAR China'),
  AppCountry('hu', 'Hungria', 'Hungary'),
  AppCountry('ye', 'Iêmen', 'Yemen'),
  AppCountry('bv', 'Ilha Bouvet', 'Bouvet Island'),
  AppCountry('cx', 'Ilha Christmas', 'Christmas Island'),
  AppCountry('im', 'Ilha de Man', 'Isle of Man'),
  AppCountry('nf', 'Ilha Norfolk', 'Norfolk Island'),
  AppCountry('ax', 'Ilhas Aland', 'Åland Islands'),
  AppCountry('ky', 'Ilhas Cayman', 'Cayman Islands'),
  AppCountry('cc', 'Ilhas Cocos (Keeling)', 'Cocos (Keeling) Islands'),
  AppCountry('ck', 'Ilhas Cook', 'Cook Islands'),
  AppCountry('fo', 'Ilhas Faroé', 'Faroe Islands'),
  AppCountry('gs', 'Ilhas Geórgia do Sul e Sandwich do Sul', 'South Georgia & South Sandwich Islands'),
  AppCountry('hm', 'Ilhas Heard e McDonald', 'Heard & McDonald Islands'),
  AppCountry('fk', 'Ilhas Malvinas', 'Falkland Islands'),
  AppCountry('mp', 'Ilhas Marianas do Norte', 'Northern Mariana Islands'),
  AppCountry('mh', 'Ilhas Marshall', 'Marshall Islands'),
  AppCountry('um', 'Ilhas Menores Distantes dos EUA', 'U.S. Outlying Islands'),
  AppCountry('pn', 'Ilhas Pitcairn', 'Pitcairn Islands'),
  AppCountry('sb', 'Ilhas Salomão', 'Solomon Islands'),
  AppCountry('tc', 'Ilhas Turcas e Caicos', 'Turks & Caicos Islands'),
  AppCountry('vi', 'Ilhas Virgens Americanas', 'U.S. Virgin Islands'),
  AppCountry('vg', 'Ilhas Virgens Britânicas', 'British Virgin Islands'),
  AppCountry('in', 'Índia', 'India'),
  AppCountry('id', 'Indonésia', 'Indonesia'),
  AppCountry('ir', 'Irã', 'Iran'),
  AppCountry('iq', 'Iraque', 'Iraq'),
  AppCountry('ie', 'Irlanda', 'Ireland'),
  AppCountry('is', 'Islândia', 'Iceland'),
  AppCountry('il', 'Israel', 'Israel'),
  AppCountry('it', 'Itália', 'Italy'),
  AppCountry('jm', 'Jamaica', 'Jamaica'),
  AppCountry('jp', 'Japão', 'Japan'),
  AppCountry('je', 'Jersey', 'Jersey'),
  AppCountry('jo', 'Jordânia', 'Jordan'),
  AppCountry('kw', 'Kuwait', 'Kuwait'),
  AppCountry('la', 'Laos', 'Laos'),
  AppCountry('ls', 'Lesoto', 'Lesotho'),
  AppCountry('lv', 'Letônia', 'Latvia'),
  AppCountry('lb', 'Líbano', 'Lebanon'),
  AppCountry('lr', 'Libéria', 'Liberia'),
  AppCountry('ly', 'Líbia', 'Libya'),
  AppCountry('li', 'Liechtenstein', 'Liechtenstein'),
  AppCountry('lt', 'Lituânia', 'Lithuania'),
  AppCountry('lu', 'Luxemburgo', 'Luxembourg'),
  AppCountry('mo', 'Macau', 'Macao SAR China'),
  AppCountry('mk', 'Macedônia do Norte', 'North Macedonia'),
  AppCountry('mg', 'Madagascar', 'Madagascar'),
  AppCountry('my', 'Malásia', 'Malaysia'),
  AppCountry('mw', 'Malaui', 'Malawi'),
  AppCountry('mv', 'Maldivas', 'Maldives'),
  AppCountry('ml', 'Mali', 'Mali'),
  AppCountry('mt', 'Malta', 'Malta'),
  AppCountry('ma', 'Marrocos', 'Morocco'),
  AppCountry('mq', 'Martinica', 'Martinique'),
  AppCountry('mu', 'Maurício', 'Mauritius'),
  AppCountry('mr', 'Mauritânia', 'Mauritania'),
  AppCountry('yt', 'Mayotte', 'Mayotte'),
  AppCountry('mx', 'México', 'Mexico'),
  AppCountry('mm', 'Mianmar', 'Myanmar (Burma)'),
  AppCountry('fm', 'Micronésia', 'Micronesia'),
  AppCountry('mz', 'Moçambique', 'Mozambique'),
  AppCountry('md', 'Moldávia', 'Moldova'),
  AppCountry('mc', 'Mônaco', 'Monaco'),
  AppCountry('mn', 'Mongólia', 'Mongolia'),
  AppCountry('me', 'Montenegro', 'Montenegro'),
  AppCountry('ms', 'Montserrat', 'Montserrat'),
  AppCountry('na', 'Namíbia', 'Namibia'),
  AppCountry('nr', 'Nauru', 'Nauru'),
  AppCountry('np', 'Nepal', 'Nepal'),
  AppCountry('ni', 'Nicarágua', 'Nicaragua'),
  AppCountry('ne', 'Níger', 'Niger'),
  AppCountry('ng', 'Nigéria', 'Nigeria'),
  AppCountry('nu', 'Niue', 'Niue'),
  AppCountry('no', 'Noruega', 'Norway'),
  AppCountry('nc', 'Nova Caledônia', 'New Caledonia'),
  AppCountry('nz', 'Nova Zelândia', 'New Zealand'),
  AppCountry('om', 'Omã', 'Oman'),
  AppCountry('bq', 'Países Baixos Caribenhos', 'Caribbean Netherlands'),
  AppCountry('pw', 'Palau', 'Palau'),
  AppCountry('ps', 'Palestina', 'Palestinian Territories'),
  AppCountry('pa', 'Panamá', 'Panama'),
  AppCountry('pg', 'Papua-Nova Guiné', 'Papua New Guinea'),
  AppCountry('pk', 'Paquistão', 'Pakistan'),
  AppCountry('py', 'Paraguai', 'Paraguay'),
  AppCountry('pe', 'Peru', 'Peru'),
  AppCountry('pf', 'Polinésia Francesa', 'French Polynesia'),
  AppCountry('pl', 'Polônia', 'Poland'),
  AppCountry('pr', 'Porto Rico', 'Puerto Rico'),
  AppCountry('pt', 'Portugal', 'Portugal'),
  AppCountry('ke', 'Quênia', 'Kenya'),
  AppCountry('kg', 'Quirguistão', 'Kyrgyzstan'),
  AppCountry('ki', 'Quiribati', 'Kiribati'),
  AppCountry('gb', 'Reino Unido', 'United Kingdom'),
  AppCountry('cf', 'República Centro-Africana', 'Central African Republic'),
  AppCountry('do', 'República Dominicana', 'Dominican Republic'),
  AppCountry('cz', 'República Tcheca', 'Czechia'),
  AppCountry('re', 'Reunião', 'Réunion'),
  AppCountry('ro', 'Romênia', 'Romania'),
  AppCountry('rw', 'Ruanda', 'Rwanda'),
  AppCountry('ru', 'Rússia', 'Russia'),
  AppCountry('eh', 'Saara Ocidental', 'Western Sahara'),
  AppCountry('ws', 'Samoa', 'Samoa'),
  AppCountry('as', 'Samoa Americana', 'American Samoa'),
  AppCountry('sm', 'San Marino', 'San Marino'),
  AppCountry('sh', 'Santa Helena', 'St. Helena'),
  AppCountry('lc', 'Santa Lúcia', 'St. Lucia'),
  AppCountry('bl', 'São Bartolomeu', 'St. Barthélemy'),
  AppCountry('kn', 'São Cristóvão e Névis', 'St. Kitts & Nevis'),
  AppCountry('mf', 'São Martinho', 'St. Martin'),
  AppCountry('pm', 'São Pedro e Miquelão', 'St. Pierre & Miquelon'),
  AppCountry('st', 'São Tomé e Príncipe', 'São Tomé & Príncipe'),
  AppCountry('vc', 'São Vicente e Granadinas', 'St. Vincent & Grenadines'),
  AppCountry('sc', 'Seicheles', 'Seychelles'),
  AppCountry('sn', 'Senegal', 'Senegal'),
  AppCountry('sl', 'Serra Leoa', 'Sierra Leone'),
  AppCountry('rs', 'Sérvia', 'Serbia'),
  AppCountry('sg', 'Singapura', 'Singapore'),
  AppCountry('sx', 'Sint Maarten', 'Sint Maarten'),
  AppCountry('sy', 'Síria', 'Syria'),
  AppCountry('so', 'Somália', 'Somalia'),
  AppCountry('lk', 'Sri Lanka', 'Sri Lanka'),
  AppCountry('sd', 'Sudão', 'Sudan'),
  AppCountry('ss', 'Sudão do Sul', 'South Sudan'),
  AppCountry('se', 'Suécia', 'Sweden'),
  AppCountry('ch', 'Suíça', 'Switzerland'),
  AppCountry('sr', 'Suriname', 'Suriname'),
  AppCountry('sj', 'Svalbard e Jan Mayen', 'Svalbard & Jan Mayen'),
  AppCountry('tj', 'Tadjiquistão', 'Tajikistan'),
  AppCountry('th', 'Tailândia', 'Thailand'),
  AppCountry('tw', 'Taiwan', 'Taiwan'),
  AppCountry('tz', 'Tanzânia', 'Tanzania'),
  AppCountry('io', 'Território Britânico do Oceano Índico', 'British Indian Ocean Territory'),
  AppCountry('tf', 'Territórios Franceses do Sul', 'French Southern Territories'),
  AppCountry('tl', 'Timor-Leste', 'Timor-Leste'),
  AppCountry('tg', 'Togo', 'Togo'),
  AppCountry('tk', 'Tokelau', 'Tokelau'),
  AppCountry('to', 'Tonga', 'Tonga'),
  AppCountry('tt', 'Trinidad e Tobago', 'Trinidad & Tobago'),
  AppCountry('tn', 'Tunísia', 'Tunisia'),
  AppCountry('tm', 'Turcomenistão', 'Turkmenistan'),
  AppCountry('tr', 'Turquia', 'Türkiye'),
  AppCountry('tv', 'Tuvalu', 'Tuvalu'),
  AppCountry('ua', 'Ucrânia', 'Ukraine'),
  AppCountry('ug', 'Uganda', 'Uganda'),
  AppCountry('uy', 'Uruguai', 'Uruguay'),
  AppCountry('uz', 'Uzbequistão', 'Uzbekistan'),
  AppCountry('vu', 'Vanuatu', 'Vanuatu'),
  AppCountry('ve', 'Venezuela', 'Venezuela'),
  AppCountry('vn', 'Vietnã', 'Vietnam'),
  AppCountry('wf', 'Wallis e Futuna', 'Wallis & Futuna'),
  AppCountry('zm', 'Zâmbia', 'Zambia'),
  AppCountry('zw', 'Zimbábue', 'Zimbabwe'),
];

/// Lista básica: o que aparece sem procurar. Ordem de
/// relevância pra mídia, não alfabética — Brasil e os
/// grandes produtores primeiro, dorama/anime logo atrás.
const basicCountryCodes = <String>[
  'br', 'us', 'jp', 'kr', 'gb', 'cn', 'tw', 'hk', 'th', 'in',
  'fr', 'de', 'es', 'it', 'mx', 'ar', 'pt', 'ca', 'au', 'tr',
];

List<AppCountry> get basicCountries => [
  for (final code in basicCountryCodes)
    for (final c in appCountries)
      if (c.code == code) c,
];

AppCountry? countryByCode(String? code) {
  if (code == null) return null;
  final wanted = code.trim().toLowerCase();
  for (final c in appCountries) {
    if (c.code == wanted) return c;
  }
  return null;
}

String countryName(String? code) =>
    countryByCode(code)?.name ?? (code ?? '');

/// Apelidos que as fontes usam e o nome oficial não cobre:
/// sem eles, item vindo como "USA"/"Korea"/"Holland" não
/// casava com o país escolhido e sumia da grade.
const _countryAliases = <String, List<String>>{
  'us': ['usa', 'united states of america', 'estados unidos', 'eua'],
  'gb': ['uk', 'united kingdom', 'great britain', 'britain', 'england', 'inglaterra'],
  'kr': ['korea', 'coreia', 'republic of korea'],
  'kp': ['north korea', 'democratic peoples republic of korea'],
  'nl': ['holland', 'netherlands', 'paises baixos'],
  'cz': ['czech republic', 'tchequia'],
  'ru': ['russian federation'],
  'ir': ['iran'],
  'sy': ['syrian arab republic'],
  'la': ['lao peoples democratic republic'],
  'md': ['moldova', 'republic of moldova'],
  'bo': ['bolivia'],
  've': ['venezuela'],
  'tz': ['tanzania'],
  'fm': ['micronesia'],
  'ps': ['palestine', 'palestinian territory'],
  'va': ['vatican', 'holy see'],
  'bn': ['brunei darussalam'],
  'cd': ['congo democratic republic', 'democratic republic of the congo', 'congo kinshasa'],
  'cg': ['congo republic', 'republic of the congo', 'congo brazzaville'],
  'ci': ['ivory coast'],
  'fk': ['falkland islands'],
  'sh': ['saint helena'],
  'mo': ['macao'],
  'tw': ['taiwan province of china'],
  'sz': ['swaziland', 'suazilandia'],
  'tl': ['east timor'],
  'mm': ['burma', 'birmania'],
  'cv': ['cape verde'],
  'st': ['sao tome and principe'],
  'ag': ['antigua and barbuda'],
  'ba': ['bosnia and herzegovina'],
  'kn': ['saint kitts and nevis'],
  'lc': ['saint lucia'],
  'vc': ['saint vincent and the grenadines'],
  'tt': ['trinidad and tobago'],
  'ae': ['uae'],
};

/// Dobra acento e pontuação pra procura/casamento: "japao"
/// acha Japão, "coreia" acha Coreia do Sul. A normalização
/// antiga apagava a letra acentuada (Japão virava "japo") e
/// a procura com o nome inteiro não casava.
String foldSearchText(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñýÿøå';
  const to = 'aaaaaeeeeiiiiooooouuuucnyyoa';
  final lowered = s
      .toLowerCase()
      .replaceAll('æ', 'ae')
      .replaceAll('œ', 'oe')
      .replaceAll('ß', 'ss');
  final b = StringBuffer();
  for (final ch in lowered.split('')) {
    final i = from.indexOf(ch);
    if (i >= 0) {
      b.write(to[i]);
    } else if (RegExp(r'[a-z0-9]').hasMatch(ch)) {
      b.write(ch);
    } else {
      b.write(' ');
    }
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _countryMatchesQuery(AppCountry c, String q) {
  if (c.code == q) return true;
  if (foldSearchText(c.name).contains(q)) return true;
  if (foldSearchText(c.englishName).contains(q)) return true;
  for (final alias in _countryAliases[c.code] ?? const <String>[]) {
    if (foldSearchText(alias).contains(q)) return true;
  }
  return false;
}

/// Sem procura: lista básica. Com procura: qualquer um dos
/// 249, pelo nome em português/inglês, apelido ou código.
List<AppCountry> searchCountries(String query) {
  final q = foldSearchText(query);
  if (q.isEmpty) return basicCountries;
  final found = [
    for (final c in appCountries)
      if (_countryMatchesQuery(c, q)) c,
  ];
  // Código exato primeiro ("kr" é Coreia do Sul, não
  // Ucrânia só porque "Ukraine" contém as letras), depois
  // quem começa com a procura.
  int rank(AppCountry c) => c.code == q
      ? 0
      : foldSearchText(c.name).startsWith(q)
          ? 1
          : 2;
  found.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : a.name.compareTo(b.name);
  });
  return found;
}

/// País do item (código ou nome, como cada fonte manda)
/// casa com o código do filtro? Desconhecido não casa.
bool countryMatchesCode(String? country, String code) {
  final raw = country?.trim().toLowerCase();
  if (raw == null || raw.isEmpty) return false;
  if (raw == code) return true;
  final wanted = countryByCode(code);
  if (wanted == null) return false;
  final folded = foldSearchText(raw);
  if (folded == foldSearchText(wanted.name)) return true;
  if (folded == foldSearchText(wanted.englishName)) return true;
  for (final alias in _countryAliases[code] ?? const <String>[]) {
    if (folded == foldSearchText(alias)) return true;
  }
  return false;
}

/// Código ISO do país como a fonte mandou (código, nome em
/// português/inglês ou apelido), ou null se não reconhecer.
/// A base local usa pra filtrar sem rede: nome fora do mapa
/// antigo de ~20 países voltava cru e nunca casava com o
/// código escolhido.
String? countryCodeOf(String? country) {
  final raw = country?.trim().toLowerCase();
  if (raw == null || raw.isEmpty) return null;
  if (countryByCode(raw) != null) return raw;
  final folded = foldSearchText(raw);
  for (final c in appCountries) {
    if (folded == foldSearchText(c.name) ||
        folded == foldSearchText(c.englishName)) {
      return c.code;
    }
    for (final alias in _countryAliases[c.code] ?? const <String>[]) {
      if (folded == foldSearchText(alias)) return c.code;
    }
  }
  return null;
}
