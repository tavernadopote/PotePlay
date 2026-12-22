import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';

/// Login Trakt por código de aparelho (device flow): a tela
/// mostra um código, a pessoa aprova em trakt.tv/activate
/// (celular/PC) e o app conclui sozinho — serve pra TV.
///
/// Exige Client ID + Client Secret de um app registrado.
/// O oficial do PotePlay está pendente; enquanto isso, quem
/// quiser registra o próprio e cola os dois em Contas →
/// Trakt. ID/segredo/token ficam só no aparelho, por
/// perfil o token, e nada disso exporta.
class TraktAuth extends ChangeNotifier {
  TraktAuth({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String keyPrefix = '';
  String? _accessToken;
  String? _refreshToken;
  DateTime? _expiresAt;
  String? _userName;
  String? _ownClientId;
  String? _ownClientSecret;
  bool _busy = false;

  bool get isConnected => _accessToken != null && _accessToken!.isNotEmpty;
  bool get busy => _busy;
  String? get accessToken => _accessToken;
  String? get userName => _userName;
  String get ownClientId => _ownClientId ?? '';
  bool get hasOwnSecret => (_ownClientSecret ?? '').isNotEmpty;
  bool get canAuthorize => ownClientId.trim().isNotEmpty && hasOwnSecret;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'trakt-api-version': '2',
    'trakt-api-key': ownClientId.trim(),
    'User-Agent': 'PotePlay/$appVersion',
  };

  Future<void> loadForProfile(String profileId) async {
    keyPrefix = profileId == 'padrao' ? '' : 'profile_${profileId}_';
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString('${keyPrefix}trakt_access_token');
    _refreshToken = prefs.getString('${keyPrefix}trakt_refresh_token');
    _userName = prefs.getString('${keyPrefix}trakt_user_name');
    final exp = prefs.getInt('${keyPrefix}trakt_token_expires_at');
    _expiresAt = exp == null ? null : DateTime.fromMillisecondsSinceEpoch(exp);
    _ownClientId = prefs.getString('trakt_client_id');
    _ownClientSecret = prefs.getString('trakt_client_secret');
    notifyListeners();
  }

  Future<void> saveOwnCredentials(String clientId, String clientSecret) async {
    final prefs = await SharedPreferences.getInstance();
    if (clientId.trim().isNotEmpty) {
      await prefs.setString('trakt_client_id', clientId.trim());
      _ownClientId = clientId.trim();
    }
    if (clientSecret.trim().isNotEmpty) {
      await prefs.setString('trakt_client_secret', clientSecret.trim());
      _ownClientSecret = clientSecret.trim();
    }
    notifyListeners();
  }

  Future<void> _saveTokens(Map<String, dynamic> j) async {
    _accessToken = j['access_token']?.toString();
    _refreshToken = j['refresh_token']?.toString();
    final expiresIn = (j['expires_in'] as num?)?.toInt() ?? 7776000;
    _expiresAt = DateTime.now().add(Duration(seconds: expiresIn));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${keyPrefix}trakt_access_token', _accessToken!);
    if (_refreshToken != null) {
      await prefs.setString('${keyPrefix}trakt_refresh_token', _refreshToken!);
    }
    await prefs.setInt(
      '${keyPrefix}trakt_token_expires_at',
      _expiresAt!.millisecondsSinceEpoch,
    );
  }

  /// Pede o código de aparelho. Devolve código + URL pra
  /// pessoa aprovar; depois [pollDeviceToken] conclui.
  Future<
    ({
      String userCode,
      String verificationUrl,
      String deviceCode,
      int interval,
      int expiresIn,
    })
  >
  requestDeviceCode() async {
    if (!canAuthorize) {
      throw StateError(
        'Cole o Client ID e o Client Secret do seu app Trakt '
        'em Contas → Trakt primeiro.',
      );
    }
    final res = await _client
        .post(
          Uri.parse('https://api.trakt.tv/oauth/device/code'),
          headers: _headers,
          body: jsonEncode({'client_id': ownClientId.trim()}),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw StateError('Trakt recusou o código (${res.statusCode}).');
    }
    final j = (jsonDecode(utf8.decode(res.bodyBytes)) as Map)
        .cast<String, dynamic>();
    return (
      userCode: j['user_code'].toString(),
      verificationUrl:
          j['verification_url']?.toString() ?? 'https://trakt.tv/activate',
      deviceCode: j['device_code'].toString(),
      interval: (j['interval'] as num?)?.toInt() ?? 5,
      expiresIn: (j['expires_in'] as num?)?.toInt() ?? 600,
    );
  }

  /// Espera a aprovação e guarda os tokens. 400 = ainda não
  /// aprovou (normal); expirou/cancelou vira erro explicado.
  Future<String> pollDeviceToken({
    required String deviceCode,
    required int interval,
    required int expiresIn,
    Future<void> Function(Duration)? delay,
  }) async {
    _busy = true;
    notifyListeners();
    try {
      final wait = delay ?? Future.delayed;
      final deadline = DateTime.now().add(Duration(seconds: expiresIn));
      while (DateTime.now().isBefore(deadline)) {
        await wait(Duration(seconds: interval));
        final res = await _client
            .post(
              Uri.parse('https://api.trakt.tv/oauth/device/token'),
              headers: _headers,
              body: jsonEncode({
                'code': deviceCode,
                'client_id': ownClientId.trim(),
                'client_secret': _ownClientSecret!.trim(),
              }),
            )
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) {
          await _saveTokens(
            (jsonDecode(utf8.decode(res.bodyBytes)) as Map)
                .cast<String, dynamic>(),
          );
          _userName = await _fetchUserName();
          final prefs = await SharedPreferences.getInstance();
          if (_userName != null) {
            await prefs.setString('${keyPrefix}trakt_user_name', _userName!);
          }
          return _userName ?? 'usuário Trakt';
        }
        if (res.statusCode == 400) continue; // aguardando aprovação
        if (res.statusCode == 404 || res.statusCode == 410) {
          throw StateError('Código expirado. Peça um novo e aprove de novo.');
        }
        if (res.statusCode == 418) {
          throw StateError('Aprovação negada no Trakt.');
        }
        throw StateError('Trakt respondeu ${res.statusCode} no login.');
      }
      throw StateError('Tempo esgotado esperando a aprovação no Trakt.');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<String?> _fetchUserName() async {
    try {
      final res = await _client
          .get(
            Uri.parse('https://api.trakt.tv/users/me'),
            headers: {..._headers, 'Authorization': 'Bearer $_accessToken'},
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
      return (j['username'] ?? j['name'])?.toString();
    } catch (_) {
      return null;
    }
  }

  /// Token válido, renovando se estiver perto de vencer.
  Future<String?> validToken() async {
    if (!isConnected) return null;
    final exp = _expiresAt;
    if (exp != null &&
        exp.isBefore(DateTime.now().add(const Duration(days: 1))) &&
        _refreshToken != null &&
        canAuthorize) {
      try {
        final res = await _client
            .post(
              Uri.parse('https://api.trakt.tv/oauth/token'),
              headers: _headers,
              body: jsonEncode({
                'refresh_token': _refreshToken,
                'client_id': ownClientId.trim(),
                'client_secret': _ownClientSecret!.trim(),
                'redirect_uri': 'urn:ietf:wg:oauth:2.0:oob',
                'grant_type': 'refresh_token',
              }),
            )
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) {
          await _saveTokens(
            (jsonDecode(utf8.decode(res.bodyBytes)) as Map)
                .cast<String, dynamic>(),
          );
          notifyListeners();
        }
      } catch (_) {}
    }
    return _accessToken;
  }

  Future<void> disconnect() async {
    _accessToken = null;
    _refreshToken = null;
    _userName = null;
    _expiresAt = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('${keyPrefix}trakt_access_token');
    await prefs.remove('${keyPrefix}trakt_refresh_token');
    await prefs.remove('${keyPrefix}trakt_user_name');
    await prefs.remove('${keyPrefix}trakt_token_expires_at');
    notifyListeners();
  }
}

/// Instância do perfil ativo.
final traktAuth = TraktAuth();
