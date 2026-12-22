import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';

/// Client ID oficial do PotePlay na AniList: pendente de
/// registro (conta do Leandro em anilist.co/settings/developer,
/// redirect `https://anilist.co/api/v2/oauth/pin`). Enquanto
/// vazio, quem quiser usa Client ID próprio em Contas →
/// AniList. Client Secret nunca entra no app: o fluxo é o
/// implícito (página web de aprovação da AniList devolve o
/// token na página PIN; na TV o celular aprova e envia o
/// token pelo QR — ver anilist_phone_login.dart). Quando o
/// registro oficial sair, colar o ID aqui e o campo de ID
/// próprio some da tela sozinho.
const officialAniListClientId = '';

/// Extrai o token do que a pessoa colou: o token puro, a
/// URL inteira da página PIN (`#access_token=…`) ou o par
/// `access_token=…`. Devolve '' se não houver nada.
String extractAniListToken(String raw) {
  var value = raw.trim();
  final marker = value.indexOf('access_token=');
  if (marker >= 0) {
    value = value.substring(marker + 'access_token='.length);
    final end = value.indexOf(RegExp(r'[&\s#]'));
    if (end >= 0) value = value.substring(0, end);
    try {
      value = Uri.decodeComponent(value);
    } catch (_) {
      // Token já veio puro; segue como está.
    }
  }
  return value.replaceAll(RegExp(r'^"|"$'), '').trim();
}

/// Login AniList por perfil: token colado do PIN, válido
/// ~1 ano, sem refresh (expirou, conecta de novo). Token
/// nunca exporta nem vai pro Git; fica só no aparelho.
class AniListAuth extends ChangeNotifier {
  AniListAuth({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String keyPrefix = '';
  String? _token;
  String? _userName;
  String? _ownClientId;
  bool _busy = false;

  bool get isConnected => _token != null && _token!.isNotEmpty;
  bool get busy => _busy;
  String? get token => _token;
  String? get userName => _userName;
  String get ownClientId => _ownClientId ?? '';
  String get effectiveClientId => officialAniListClientId.isNotEmpty
      ? officialAniListClientId
      : ownClientId.trim();
  bool get canAuthorize => effectiveClientId.isNotEmpty;

  /// URL da página web de aprovação da AniList (OAuth
  /// implícito): a pessoa aprova no navegador e a AniList
  /// mostra o token na página PIN pra trazer de volta. No
  /// PC/celular abre direto; na TV quem abre é o celular,
  /// pelo QR da página local (anilist_phone_login.dart).
  Uri? authorizeUri() {
    if (!canAuthorize) return null;
    return Uri.parse('https://anilist.co/api/v2/oauth/authorize').replace(
      queryParameters: {
        'client_id': effectiveClientId,
        'response_type': 'token',
      },
    );
  }

  Future<void> loadForProfile(String profileId) async {
    keyPrefix = profileId == 'padrao' ? '' : 'profile_${profileId}_';
    _token = null;
    _userName = null;
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('${keyPrefix}anilist_token');
    _userName = prefs.getString('${keyPrefix}anilist_user_name');
    _ownClientId = prefs.getString('anilist_client_id');
    notifyListeners();
  }

  Future<void> saveOwnClientId(String value) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = value.trim();
    if (clean.isEmpty) {
      await prefs.remove('anilist_client_id');
      _ownClientId = null;
    } else {
      await prefs.setString('anilist_client_id', clean);
      _ownClientId = clean;
    }
    notifyListeners();
  }

  /// Valida o token colado pedindo o Viewer; só salva se a
  /// AniList reconhecer. Devolve o nome do usuário.
  Future<String> connectWithToken(String rawToken) async {
    final token = extractAniListToken(rawToken);
    if (token.isEmpty) throw StateError('Cole o token da AniList.');
    _busy = true;
    notifyListeners();
    try {
      final res = await _client
          .post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'User-Agent': 'PotePlay/$appVersion',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'query': 'query { Viewer { id name } }'}),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw StateError(
          'A AniList não reconheceu esse token (${res.statusCode}). '
          'Confira se copiou inteiro e se ainda não venceu.',
        );
      }
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      final viewer = ((data as Map?)?['data'] as Map?)?['Viewer'] as Map?;
      final name = viewer?['name']?.toString().trim() ?? '';
      if (name.isEmpty) {
        throw StateError('A AniList não reconheceu esse token.');
      }
      _token = token;
      _userName = name;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('${keyPrefix}anilist_token', token);
      await prefs.setString('${keyPrefix}anilist_user_name', name);
      return name;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    _token = null;
    _userName = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('${keyPrefix}anilist_token');
    await prefs.remove('${keyPrefix}anilist_user_name');
    notifyListeners();
  }
}

/// Instância do perfil ativo (troca junto com o perfil).
final aniListAuth = AniListAuth();
