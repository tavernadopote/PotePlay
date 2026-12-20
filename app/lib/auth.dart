import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';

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

  /// Device flow (RFC 8628) pra TV: pede o código, a tela
  /// mostra QR da verification_uri_complete + user_code, e
  /// o polling conclui quando a pessoa aprova no celular.
  /// Sem navegador na TV, sem client_secret.
  Future<DeviceLogin> startDeviceLogin(String clientId) async {
    final uri = Uri.parse('https://api.simkl.com/oauth2/device').replace(
      queryParameters: {
        'client_id': clientId,
        'app-name': 'PotePlay',
        'app-version': appVersion,
      },
    );
    final res = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'client_id': clientId, 'scope': scope},
        )
        .timeout(const Duration(seconds: 20));
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (res.statusCode != 200 || data is! Map) {
      throw SimklAuthException(
        'Simkl recusou o login por código: '
        '${data is Map ? (data['error_description'] ?? data['error'] ?? res.statusCode) : res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    return DeviceLogin(
      deviceCode: '${data['device_code']}',
      userCode: '${data['user_code']}',
      verificationUri: '${data['verification_uri'] ?? 'https://simkl.com/pin'}',
      verificationUriComplete:
          data['verification_uri_complete']?.toString() ??
          'https://simkl.com/pin?user_code=${data['user_code']}',
      expiresIn: (data['expires_in'] as num?)?.toInt() ?? 900,
      interval: (data['interval'] as num?)?.toInt() ?? 5,
    );
  }

  /// Polling do device flow até aprovar, negar ou expirar.
  /// [cancelled] permite fechar o diálogo e parar.
  Future<void> pollDeviceLogin(
    String clientId,
    DeviceLogin device, {
    bool Function()? cancelled,
  }) async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      var interval = device.interval < 1 ? 5 : device.interval;
      final deadline = DateTime.now().add(Duration(seconds: device.expiresIn));
      while (DateTime.now().isBefore(deadline)) {
        if (cancelled?.call() ?? false) {
          throw SimklAuthException('Login cancelado.');
        }
        await Future<void>.delayed(Duration(seconds: interval));
        if (cancelled?.call() ?? false) {
          throw SimklAuthException('Login cancelado.');
        }
        try {
          await _exchange(clientId, {
            'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
            'device_code': device.deviceCode,
          });
          return;
        } on SimklAuthException catch (e) {
          switch (e.errorCode) {
            case 'authorization_pending':
              continue;
            case 'slow_down':
              interval += 5;
              continue;
            case 'access_denied':
              throw SimklAuthException('Login negado no celular.');
            case 'expired_token':
              throw SimklAuthException('O código expirou; tente de novo.');
            default:
              rethrow;
          }
        }
      }
      throw SimklAuthException('O código expirou; tente de novo.');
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
        // Requisição estranha ao retorno do OAuth (favicon.ico do
        // navegador, sondagem na porta): ignora e continua
        // esperando o retorno de verdade, sem derrubar o login.
        if (!q.containsKey('state') &&
            !q.containsKey('code') &&
            !q.containsKey('error')) {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          return;
        }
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
        'app-version': appVersion,
      },
    );
    final res = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'client_id': clientId, ...body},
        )
        .timeout(const Duration(seconds: 20));
    // Corpo não-JSON (página de erro de proxy/CDN) é falha
    // transitória, não recusa: nada é mutado.
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (res.statusCode != 200 || data is! Map) {
      final err = data is Map
          ? (data['error_description'] ?? data['error'] ?? res.statusCode)
          : res.statusCode;
      throw SimklAuthException(
        'Simkl recusou o login: $err',
        statusCode: res.statusCode,
        errorCode: data is Map ? data['error']?.toString() : null,
      );
    }
    // Valida TUDO antes de mutar: resposta incompleta não pode
    // deixar access novo pareado com refresh/expiração velhos.
    String? nonEmpty(dynamic v) {
      final s = v?.toString().trim() ?? '';
      return s.isEmpty ? null : s;
    }

    final access = nonEmpty(data['access_token']);
    final rotated = nonEmpty(data['refresh_token']);
    final isRefresh = body['grant_type'] == 'refresh_token';
    // Refresh pode não rotacionar (aí o atual continua valendo, é
    // a mesma conta); login novo SEM refresh não herda o refresh
    // da conta anterior — seria parear contas diferentes.
    final refresh = rotated ?? (isRefresh ? _refreshToken : null);
    if (access == null || refresh == null) {
      throw SimklAuthException('Resposta de login incompleta do Simkl.');
    }
    final expiresIn =
        (data['expires_in'] as num?)?.toInt() ??
        int.tryParse('${data['expires_in']}') ??
        604800;
    _accessToken = access;
    _refreshToken = refresh;
    _expiresAt = DateTime.now().add(Duration(seconds: expiresIn));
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
    } on SimklAuthException catch (e) {
      // Só recusa confirmada (invalid_grant/401) desloga. Erro
      // transitório (5xx, corpo ilegível, resposta incompleta)
      // mantém os tokens: a próxima tentativa pode dar certo e
      // o usuário não perde a sessão por uma falha passageira.
      if (e.confirmedInvalid) {
        _accessToken = null;
        _refreshToken = null;
        _expiresAt = null;
        await _save();
      }
      return null;
    } catch (_) {
      // Rede/timeout: transitório, mantém a sessão guardada.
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
                  'app-version': appVersion,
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
  SimklAuthException(this.message, {this.statusCode, this.errorCode});
  final String message;
  final int? statusCode;
  final String? errorCode;

  /// Recusa confirmada do servidor: o refresh token não vale
  /// mais (revogado/expirado). Qualquer outra falha é transitória
  /// e não pode apagar a sessão guardada.
  bool get confirmedInvalid =>
      statusCode == 401 || errorCode == 'invalid_grant';

  @override
  String toString() => message;
}

/// Código do device flow: [deviceCode] é credencial de
/// polling (nunca mostrar/logar); [userCode] e a URL completa
/// são o que a pessoa vê/escaneia.
class DeviceLogin {
  const DeviceLogin({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.verificationUriComplete,
    required this.expiresIn,
    required this.interval,
  });
  final String deviceCode;
  final String userCode;
  final String verificationUri;
  final String verificationUriComplete;
  final int expiresIn;
  final int interval;
}
