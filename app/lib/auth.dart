import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Login Simkl AUTH V2: authorization code + PKCE S256 (obrigatório).
/// No AUTH V2, busca/descobrir exigem usuário logado (Bearer); só o
/// catálogo por ID é público. Scope pedido: media:read media:write
/// (omitir ou errar o scope devolve token só de leitura, em silêncio).
class SimklAuth extends ChangeNotifier {
  SimklAuth({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _tokenUrl = 'https://api.simkl.com/oauth2/token';
  static const _revokeUrl = 'https://api.simkl.com/oauth2/revoke';
  static const scope = 'media:read media:write';

  // Redirects registrados no app do Simkl (match exato, caractere a caractere).
  static const androidRedirect = 'poteplay://auth';
  static const desktopRedirect = 'http://127.0.0.1:8765/callback';

  /// Prefixo das chaves do perfil ativo ('' = perfil padrão, legado).
  String keyPrefix = '';
  String? _accessToken;
  String? _refreshToken;
  DateTime? _expiresAt;
  bool _busy = false;

  bool get isLoggedIn => _refreshToken != null;
  bool get busy => _busy;

  /// Escopo dos caches pessoais (biblioteca/estado): perfil + conta,
  /// sem expor token. Trocar de conta no mesmo perfil não mistura
  /// a biblioteca de um com a do outro.
  String get accountScope {
    final token = _refreshToken;
    if (token == null) return '${keyPrefix}anon';
    final hash = sha256.convert(utf8.encode(token)).toString();
    return '$keyPrefix${hash.substring(0, 16)}';
  }

  // TODO(segurança): shared_preferences não é cofre. Antes de distribuir,
  // mover tokens para armazenamento seguro da plataforma (Keystore no
  // Android, libsecret no Linux). Tokens NUNCA vão para o Git.
  Future<void> loadForProfile(String profileId) async {
    keyPrefix = profileId == 'padrao' ? '' : 'profile_${profileId}_';
    _accessToken = null;
    _refreshToken = null;
    _expiresAt = null;
    await load();
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString('${keyPrefix}simkl_access_token');
    _refreshToken = prefs.getString('${keyPrefix}simkl_refresh_token');
    final exp = prefs.getInt('${keyPrefix}simkl_token_expires_at');
    _expiresAt = exp == null ? null : DateTime.fromMillisecondsSinceEpoch(exp);
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    if (_accessToken == null) {
      await prefs.remove('${keyPrefix}simkl_access_token');
      await prefs.remove('${keyPrefix}simkl_refresh_token');
      await prefs.remove('${keyPrefix}simkl_token_expires_at');
    } else {
      await prefs.setString('${keyPrefix}simkl_access_token', _accessToken!);
      await prefs.setString('${keyPrefix}simkl_refresh_token', _refreshToken!);
      await prefs.setInt(
        '${keyPrefix}simkl_token_expires_at',
        _expiresAt!.millisecondsSinceEpoch,
      );
    }
    notifyListeners();
  }

  static String _randomUrlSafe(int bytes) {
    final rnd = Random.secure();
    return base64Url
        .encode(List.generate(bytes, (_) => rnd.nextInt(256)))
        .replaceAll('=', '');
  }

  /// Par PKCE: verifier de 43+ caracteres e challenge S256.
  static (String verifier, String challenge) pkcePair() {
    final verifier = _randomUrlSafe(48); // 64 caracteres
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    return (verifier, challenge);
  }

  Uri _authorizeUri(
    String clientId,
    String redirect,
    String challenge,
    String state,
  ) {
    return Uri.parse('https://simkl.com/oauth2/authorize').replace(
      queryParameters: {
        'response_type': 'code',
        'client_id': clientId,
        'redirect_uri': redirect,
        'scope': scope,
        'state': state,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
      },
    );
  }

  /// Faz login abrindo o navegador do sistema. Linux: servidor loopback
  /// temporário em 127.0.0.1:8765. Android: deep link poteplay://auth.
  Future<void> login(String clientId) async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      final (verifier, challenge) = pkcePair();
      final state = _randomUrlSafe(24);
      final String redirect;
      final String code;
      if (Platform.isAndroid) {
        redirect = androidRedirect;
        code = await _loginAndroid(
          _authorizeUri(clientId, redirect, challenge, state),
          state,
        );
      } else if (Platform.isLinux) {
        redirect = desktopRedirect;
        code = await _loginLoopback(
          _authorizeUri(clientId, redirect, challenge, state),
          state,
        );
      } else {
        throw SimklAuthException('Login ainda não suportado nesta plataforma.');
      }
      await _exchange(clientId, {
        'grant_type': 'authorization_code',
        'code': code,
        'code_verifier': verifier,
        'redirect_uri': redirect,
      });
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<String> _loginLoopback(Uri authorize, String state) async {
    HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8765);
    } on SocketException {
      throw SimklAuthException(
        'A porta 8765 está ocupada; feche o que a usa e tente de novo.',
      );
    }
    try {
      final result = Completer<String>();
      final sub = server.listen((req) async {
        final q = req.uri.queryParameters;
        final ok = q['state'] == state && q['code'] != null;
        req.response
          ..headers.contentType = ContentType.html
          ..write(
            '<meta charset="utf-8"><body style="font-family:sans-serif;'
            'background:#000;color:#eee;text-align:center;padding-top:20vh">'
            '<h2>${ok ? 'Login feito! Pode voltar ao PotePlay.' : 'Algo deu errado no login.'}</h2>',
          );
        await req.response.close();
        if (!result.isCompleted) {
          if (ok) {
            result.complete(q['code']);
          } else {
            result.completeError(
              SimklAuthException(
                q['error_description'] ?? q['error'] ?? 'Login cancelado.',
              ),
            );
          }
        }
      });
      await Process.start('xdg-open', [authorize.toString()]);
      try {
        return await result.future.timeout(const Duration(minutes: 5));
      } on TimeoutException {
        throw SimklAuthException('Tempo esgotado esperando o login.');
      } finally {
        await sub.cancel();
      }
    } finally {
      await server.close(force: true);
    }
  }

  static const _channel = MethodChannel('poteplay/auth');

  Future<String> _loginAndroid(Uri authorize, String state) async {
    final result = Completer<String>();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onCallback' && !result.isCompleted) {
        final uri = Uri.tryParse(call.arguments.toString());
        final q = uri?.queryParameters ?? const {};
        if (q['state'] == state && q['code'] != null) {
          result.complete(q['code']);
        } else {
          result.completeError(
            SimklAuthException(
              q['error_description'] ?? q['error'] ?? 'Login cancelado.',
            ),
          );
        }
      }
    });
    try {
      await _channel.invokeMethod('openUrl', authorize.toString());
      return await result.future.timeout(const Duration(minutes: 5));
    } on TimeoutException {
      throw SimklAuthException('Tempo esgotado esperando o login.');
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }

  Future<void> _exchange(String clientId, Map<String, String> body) async {
    final uri = Uri.parse(_tokenUrl).replace(
      queryParameters: {
        'client_id': clientId,
        'app-name': 'PotePlay',
        'app-version': '0.1.0',
      },
    );
    final res = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'client_id': clientId, ...body},
        )
        .timeout(const Duration(seconds: 20));
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode != 200 || data is! Map) {
      final err = data is Map
          ? (data['error_description'] ?? data['error'] ?? res.statusCode)
          : res.statusCode;
      throw SimklAuthException('Simkl recusou o login: $err');
    }
    _accessToken = data['access_token']?.toString();
    _refreshToken = data['refresh_token']?.toString() ?? _refreshToken;
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 604800;
    _expiresAt = DateTime.now().add(Duration(seconds: expiresIn));
    if (_accessToken == null || _refreshToken == null) {
      throw SimklAuthException('Resposta de login incompleta do Simkl.');
    }
    await _save();
  }

  /// Token válido para chamadas autenticadas; renova se expirado/perto.
  /// Retorna null se não estiver logado ou a renovação falhar.
  Future<String?> validAccessToken(String clientId) async {
    if (_accessToken == null) return null;
    final soon = DateTime.now().add(const Duration(minutes: 5));
    if (_expiresAt != null && _expiresAt!.isAfter(soon)) return _accessToken;
    return refresh(clientId);
  }

  Future<String?> refresh(String clientId) async {
    if (_refreshToken == null) return null;
    try {
      await _exchange(clientId, {
        'grant_type': 'refresh_token',
        'refresh_token': _refreshToken!,
      });
      return _accessToken;
    } catch (_) {
      // Refresh recusado (revogado/expirado): volta a deslogado.
      _accessToken = null;
      _refreshToken = null;
      _expiresAt = null;
      await _save();
      return null;
    }
  }

  Future<void> logout(String clientId) async {
    final token = _accessToken;
    _accessToken = null;
    _refreshToken = null;
    _expiresAt = null;
    await _save();
    if (token != null) {
      try {
        await _client
            .post(
              Uri.parse(_revokeUrl).replace(
                queryParameters: {
                  'client_id': clientId,
                  'app-name': 'PotePlay',
                  'app-version': '0.1.0',
                },
              ),
              headers: {'Content-Type': 'application/x-www-form-urlencoded'},
              body: {'client_id': clientId, 'token': token},
            )
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        // Sair localmente já vale; revogação é bônus.
      }
    }
  }
}

class SimklAuthException implements Exception {
  SimklAuthException(this.message);
  final String message;
  @override
  String toString() => message;
}
