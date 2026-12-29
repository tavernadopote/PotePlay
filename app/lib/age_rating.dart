/// Selo de classificação etária no sistema do país da
/// pessoa (Leandro, 29/12/2026): a fonte entrega códigos de
/// outro sistema (PG-13 do MAL, TV-14, Rx...) e a linha de
/// metadados escondia a faixa no meio do texto. Aqui a idade
/// mínima conhecida ([MediaItem.certificationAge]) converte
/// pro selo local — no Brasil, o ClassInd (L verde, 10 azul,
/// 12 amarelo, 14 laranja, 16 vermelho, 18 preto).
///
/// Conversão é por idade mínima, sempre arredondando PRA
/// CIMA pra próxima faixa do país (PG-13 = 13 vira 14 no BR;
/// R = 17 vira 18): selo nunca promete menos restrição do
/// que a fonte declarou. País sem sistema conhecido cai no
/// selo numérico genérico ("12+"), nunca inventa sistema.
/// Sem idade conhecida, nenhum selo — classificação
/// desconhecida não vira "Livre" por chute.
///
/// O país é automático pelo aparelho, que nem o idioma
/// (Leandro, 29/12/2026): por padrão o selo segue o país
/// que o aparelho informa; quem quiser muda só a
/// localização da faixa etária em Configurações →
/// Localização, sem mexer em idioma nem título localizado.
library;

/// Um selo pronto pra desenhar: rótulo curto, cores do
/// sistema local (ARGB) e a faixa que ele representa.
typedef AgeRatingSealData = ({
  String label,
  int background,
  int foreground,
  int bandAge,
  String country,
});

/// Faixas de um sistema: (idade mínima da faixa, rótulo,
/// fundo ARGB, texto ARGB), da menor pra maior.
typedef _Band = (int, String, int, int);

const _white = 0xFFFFFFFF;
const _black = 0xFF000000;

/// Sistemas conhecidos. Cor só onde ela é parte do selo
/// oficial/reconhecível (BR ClassInd, BBFC, FSK...); nos
/// demais, fundo escuro neutro com texto branco — o rótulo
/// é quem identifica, sem fingir cor oficial que não existe.
const _systems = <String, List<_Band>>{
  // Brasil — ClassInd: L/10/12/14/16/18 com as cores oficiais.
  'BR': [
    (0, 'L', 0xFF009739, _white),
    (10, '10', 0xFF009FE3, _white),
    (12, '12', 0xFFFFD200, _black),
    (14, '14', 0xFFF39200, _white),
    (16, '16', 0xFFE30613, _white),
    (18, '18', 0xFF000000, _white),
  ],
  // Portugal — M/3, M/6, M/12, M/16, M/18.
  'PT': [
    (0, 'M/3', 0xFF009739, _white),
    (6, 'M/6', 0xFF009FE3, _white),
    (12, 'M/12', 0xFFFFD200, _black),
    (16, 'M/16', 0xFFE30613, _white),
    (18, 'M/18', 0xFF000000, _white),
  ],
  // Espanha — TP/7/12/16/18.
  'ES': [
    (0, 'TP', 0xFF009739, _white),
    (7, '7', 0xFF009FE3, _white),
    (12, '12', 0xFFFFD200, _black),
    (16, '16', 0xFFE30613, _white),
    (18, '18', 0xFF000000, _white),
  ],
  // Alemanha — FSK 0/6/12/16/18.
  'DE': [
    (0, 'FSK 0', 0xFFFFFFFF, _black),
    (6, 'FSK 6', 0xFFFFD200, _black),
    (12, 'FSK 12', 0xFF009739, _white),
    (16, 'FSK 16', 0xFF009FE3, _white),
    (18, 'FSK 18', 0xFFE30613, _white),
  ],
  // Reino Unido/Irlanda — BBFC U/PG/12/15/18.
  'GB': [
    (0, 'U', 0xFF009739, _white),
    (10, 'PG', 0xFFFFD200, _black),
    (12, '12', 0xFFF39200, _white),
    (15, '15', 0xFFE30613, _white),
    (18, '18', 0xFF000000, _white),
  ],
  'IE': [
    (0, 'G', 0xFF009739, _white),
    (10, 'PG', 0xFFFFD200, _black),
    (12, '12', 0xFFF39200, _white),
    (15, '15', 0xFFE30613, _white),
    (18, '18', 0xFF000000, _white),
  ],
  // França — TP/-10/-12/-16/-18.
  'FR': [
    (0, 'TP', 0xFF009739, _white),
    (10, '-10', 0xFF009FE3, _white),
    (12, '-12', 0xFFFFD200, _black),
    (16, '-16', 0xFFE30613, _white),
    (18, '-18', 0xFF000000, _white),
  ],
  // Itália — T/6+/14+/18+.
  'IT': [
    (0, 'T', 0xFF009739, _white),
    (6, '6+', 0xFF009FE3, _white),
    (14, '14+', 0xFFF39200, _white),
    (18, '18+', 0xFF000000, _white),
  ],
  // Japão — G/PG12/R15+/R18+ (Eirin).
  'JP': [
    (0, 'G', 0xFF009739, _white),
    (12, 'PG12', 0xFFFFD200, _black),
    (15, 'R15+', 0xFFF39200, _white),
    (18, 'R18+', 0xFF000000, _white),
  ],
  // Coreia do Sul — ALL/12/15/19.
  'KR': [
    (0, 'ALL', 0xFF009739, _white),
    (12, '12', 0xFFFFD200, _black),
    (15, '15', 0xFFF39200, _white),
    (19, '19', 0xFF000000, _white),
  ],
  // México — AA/A/B/B15/C/D.
  'MX': [
    (0, 'AA', 0xFF009739, _white),
    (10, 'A', 0xFF009FE3, _white),
    (12, 'B', 0xFFFFD200, _black),
    (15, 'B15', 0xFFF39200, _white),
    (18, 'C', 0xFFE30613, _white),
  ],
  // Argentina — ATP/+13/+16/+18.
  'AR': [
    (0, 'ATP', 0xFF009739, _white),
    (13, '+13', 0xFFFFD200, _black),
    (16, '+16', 0xFFE30613, _white),
    (18, '+18', 0xFF000000, _white),
  ],
};

/// EUA separa filme (MPA) de TV (TV Parental Guidelines):
/// o selo segue o tipo da mídia.
const _usFilm = <_Band>[
  (0, 'G', 0xFF009739, _white),
  (10, 'PG', 0xFFFFD200, _black),
  (13, 'PG-13', 0xFFF39200, _white),
  (17, 'R', 0xFFE30613, _white),
  (18, 'NC-17', 0xFF000000, _white),
];
const _usTv = <_Band>[
  (0, 'TV-Y', 0xFF009739, _white),
  (7, 'TV-Y7', 0xFF009FE3, _white),
  (10, 'TV-PG', 0xFFFFD200, _black),
  (14, 'TV-14', 0xFFF39200, _white),
  (18, 'TV-MA', 0xFF000000, _white),
];

/// Países com sistema de classificação próprio mapeado —
/// são as opções da escolha manual em Localização. País
/// fora da lista (no automático) cai no selo numérico.
const ageRatingSystemCountries = <String>[
  'BR', 'PT', 'ES', 'DE', 'GB', 'IE', 'FR', 'IT',
  'JP', 'KR', 'MX', 'AR', 'US',
];

/// Preferência salva válida: 'device' (automático) ou um
/// país com sistema mapeado.
bool isValidAgeRatingCountryPref(String? v) =>
    v == 'device' || ageRatingSystemCountries.contains(v);

/// País do selo a partir da preferência: automático segue
/// o país do aparelho (sem país informado, BR — o app
/// nasce pt-BR); escolha manual vence o aparelho.
String resolveAgeRatingCountry({
  required String preference,
  String? deviceCountry,
}) {
  if (preference != 'device' &&
      ageRatingSystemCountries.contains(preference)) {
    return preference;
  }
  final cc = deviceCountry?.trim().toUpperCase();
  return cc == null || cc.isEmpty ? 'BR' : cc;
}

/// Selo de [age] (idade mínima conhecida) no sistema de
/// [country] (código ISO, ex.: 'BR'). Null sem idade
/// conhecida. [isSeries] só muda o sistema dos EUA.
AgeRatingSealData? ageRatingSeal({
  required int? age,
  required String? country,
  bool isSeries = false,
}) {
  if (age == null || age < 0) return null;
  final cc = (country ?? '').trim().toUpperCase();
  final bands = cc == 'US'
      ? (isSeries ? _usTv : _usFilm)
      : _systems[cc];
  if (bands == null) {
    // País sem sistema mapeado: selo numérico honesto com a
    // idade declarada, sem inventar faixa oficial.
    return (
      label: age == 0 ? '0+' : '$age+',
      background: 0xFF212121,
      foreground: _white,
      bandAge: age,
      country: cc,
    );
  }
  // Primeira faixa que cobre a idade (arredonda pra cima);
  // acima da maior, a maior é o teto do sistema.
  final band = bands.firstWhere(
    (b) => age <= b.$1,
    orElse: () => bands.last,
  );
  return (
    label: band.$2,
    background: band.$3,
    foreground: band.$4,
    bandAge: band.$1,
    country: cc,
  );
}

/// Texto acessível/tooltip do selo: nomeia a faixa no país
/// da pessoa e preserva o código original da fonte, pra
/// conversão nunca esconder de onde veio ("14 anos (PG-13)").
String ageRatingSealDescription(
  AgeRatingSealData seal, {
  String? originalCode,
}) {
  final band = seal.bandAge == 0
      ? 'Livre para todas as idades'
      : 'Não recomendado para menores de ${seal.bandAge} anos';
  final code = originalCode?.trim();
  return code == null || code.isEmpty || code == seal.label
      ? band
      : '$band ($code)';
}
