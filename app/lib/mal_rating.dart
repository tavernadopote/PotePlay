import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_version.dart';

/// Faixa fina de anime pelo MyAnimeList (MAL), via idMal que
/// a AniList/Simkl já entregam. A AniList só marca adulto ou
/// não (isAdult); o MAL separa G/PG/PG-13/R/R+/Rx.
///
/// A API oficial do MAL (v2) lê dado público só com o
/// Client ID do app no header X-MAL-CLIENT-ID, sem login do
/// usuário. O registro oficial do PotePlay está pendente
/// (conta do Leandro em myanimelist.net/apiconfig); enquanto
/// isso, Contas aceita um Client ID próprio. Client Secret
/// nunca entra no app. Sem Client ID, nada é buscado e a
/// faixa continua vindo de Simkl/TMDB/base local.
const officialMalClientId = '';

/// MAL → faixa brasileira (Livre/10/12/14/16/18), sempre
/// arredondando pra cima na dúvida (restrição de perfil
/// infantil erra pro lado seguro):
/// G (todas as idades) → Livre; PG (crianças, orientação
/// dos pais) → 10; PG-13 (13+) → 14; R (17+, violência e
/// palavrão) → 18 na faixa BR (idade mínima 17 bloqueia o
/// teto 16); R+ (nudez leve) → 18; Rx (hentai) → 18.
({String br, int age})? malRatingToBr(String? rating) {
  final r = rating?.trim().toLowerCase().replaceAll('_', '-');
  if (r == null || r.isEmpty) return null;
  if (r == 'g' || r.startsWith('g -') || r.startsWith('g-')) {
    return (br: 'L', age: 0);
  }
  if (r == 'pg' || r.startsWith('pg -') || r.startsWith('pg-children')) {
    return (br: '10', age: 10);
  }
  if (r == 'pg-13' || r == 'pg13' || r.startsWith('pg-13')) {
    return (br: '14', age: 13);
  }
  if (r == 'rx' || r.startsWith('rx')) return (br: '18', age: 18);
  if (r == 'r+' || r == 'rplus' || r.startsWith('r+')) {
    return (br: '18', age: 18);
  }
  if (r == 'r' || r == 'r17' || r.startsWith('r -') || r.startsWith('r-17')) {
    return (br: '18', age: 17);
  }
  return null;
}

/// Cliente mínimo da API oficial do MAL: só a faixa etária
/// de um anime pelo idMal. Falha = null (nunca inventa faixa).
class MalRatingApi {
  MalRatingApi({required this.clientId, http.Client? client})
    : _client = client ?? http.Client();

  final String clientId;
  final http.Client _client;

  Future<String?> ratingOf(String malId) async =>
      (await ratingAndPosterOf(malId)).rating;

  /// Faixa + capa (`main_picture`) na MESMA chamada: a capa
  /// do MAL é reserva do card quando a principal (AniList)
  /// e a do Simkl não cabem no molde pôster (Leandro,
  /// 26/12/2026) — sem gastar chamada extra por isso.
  Future<({String? rating, String? posterUrl})> ratingAndPosterOf(
    String malId,
  ) async {
    final id = int.tryParse(malId.trim());
    if (id == null || clientId.trim().isEmpty) {
      return (rating: null, posterUrl: null);
    }
    final res = await _client
        .get(
          Uri.parse(
            'https://api.myanimelist.net/v2/anime/$id'
            '?fields=rating,main_picture',
          ),
          headers: {
            'X-MAL-CLIENT-ID': clientId.trim(),
            'Accept': 'application/json',
            'User-Agent': 'PotePlay/$appVersion',
          },
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return (rating: null, posterUrl: null);
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (data is! Map) return (rating: null, posterUrl: null);
    final rating = data['rating']?.toString().trim();
    final picture = data['main_picture'];
    final poster = picture is Map
        ? (picture['large'] ?? picture['medium'])?.toString().trim()
        : null;
    return (
      rating: (rating == null || rating.isEmpty) ? null : rating,
      posterUrl: (poster == null || poster.isEmpty) ? null : poster,
    );
  }

  /// Certificação no formato do app (código MAL normalizado:
  /// G/PG/PG-13/R/R+/Rx) pra certificationAge/ageBandOf
  /// mapearem pra faixa BR num lugar só.
  static String? certificationOf(String? rating) {
    final mapped = malRatingToBr(rating);
    if (mapped == null) return null;
    final r = rating!.trim().toLowerCase().replaceAll('_', '-');
    if (r.startsWith('pg-13') || r == 'pg13') return 'PG-13';
    if (r.startsWith('rx')) return 'Rx';
    if (r.startsWith('r+') || r == 'rplus') return 'R+';
    if (r == 'r' || r == 'r17' || r.startsWith('r -')) return 'R';
    if (r == 'pg' || r.startsWith('pg')) return 'PG';
    return 'G';
  }
}
