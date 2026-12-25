import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config_transfer.dart';
import 'profiles.dart';
import 'settings.dart';
import 'tv_add_extension.dart' show rankLanIpv4Candidates;

/// Transferência segura app↔app na rede local (Leandro,
/// 24/12/2026): perfis, configurações e logins via QR dentro
/// do próprio PotePlay — sem navegador, sem nuvem.
///
/// Desenho de segurança:
/// - sessão temporária (5 min), uso único, só IP privado da
///   mesma rede;
/// - a chave de 32 bytes nasce no aparelho que mostra o QR e
///   viaja só dentro do QR/link colado, nunca pela rede;
/// - confirmação nos dois aparelhos antes de liberar/aceitar;
/// - alternativa manual só pra RECEBER: endereço curto sob o QR
///   abre, no computador da mesma rede, uma página local pra
///   colar/escolher o arquivo de configuração exportado (sem
///   logins). Exige o código de 6 dígitos, expira junto com a
///   sessão, aceita uma vez e nada importa antes da confirmação
///   neste aparelho e da prévia de importação;
/// - pacote cifrado ChaCha20 + HMAC-SHA256 (encrypt-then-MAC),
///   chaves derivadas separadas pra cifrar e autenticar;
/// - PIN de perfil não viaja (hash salgado com o id antigo
///   nem validaria no destino).
const secureTransferFormat = 'poteplay-secure-transfer';
const secureTransferVersion = 1;
const secureTransferTimeout = Duration(minutes: 5);
const maxSecureTransferBytes = 2 << 20;

const _profileSecretKeys = [
  'simkl_access_token',
  'simkl_refresh_token',
  'simkl_token_expires_at',
  'anilist_token',
  'anilist_user_name',
  'trakt_access_token',
  'trakt_refresh_token',
  'trakt_token_expires_at',
  'trakt_user_name',
  'debrid_api_key',
];
const _globalSecretKeys = [
  'tmdb_api_key',
  'tmdb_owner_profile',
  'tmdb_shared',
  'tmdb_hidden_profiles',
  'trakt_client_id',
  'trakt_client_secret',
  'mal_client_id',
  'anilist_client_id',
];

String _prefixFor(String profileId) =>
    profileId == ProfileStore.defaultId ? '' : 'profile_${profileId}_';

/// Pacote completo (config sem segredos + logins allowlist).
/// Só existe em memória e cifrado na rede; nunca é salvo.
Future<Map<String, dynamic>> buildSecureTransferPayload({
  required ProfileStore profileStore,
  required AppSettings settings,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final configJson = await exportConfigTransferJson(
    profileStore: profileStore,
    settings: settings,
  );
  Map<String, dynamic> secretsOf(String prefix, List<String> keys) => {
    for (final k in keys)
      if (prefs.get('$prefix$k') != null) k: prefs.get('$prefix$k'),
  };
  return {
    'format': secureTransferFormat,
    'version': secureTransferVersion,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'config': jsonDecode(configJson),
    'profileSecrets': {
      for (final p in profileStore.profiles)
        p.name: secretsOf(_prefixFor(p.id), _profileSecretKeys),
    },
    'globalSecrets': secretsOf('', _globalSecretKeys),
  };
}

class SecureTransferPreview {
  const SecureTransferPreview({
    required this.profiles,
    required this.logins,
    required this.extensions,
    required this.channelLists,
  });
  final List<String> profiles;
  final List<String> logins;
  final int extensions;
  final int channelLists;
  String get summaryPtBr =>
      '${profiles.length} perfil(is): ${profiles.join(', ')} · '
      '${logins.length} login(ns)${logins.isEmpty ? '' : ' (${logins.join(', ')})'} · '
      '$extensions extensão(ões) · $channelLists lista(s) de canais. '
      'PIN de perfil não viaja.';
}

Map<String, dynamic> _decodePayload(String text) {
  if (text.length > maxSecureTransferBytes) {
    throw const FormatException('Pacote de transferência grande demais.');
  }
  final decoded = jsonDecode(text);
  if (decoded is! Map ||
      decoded['format'] != secureTransferFormat ||
      decoded['version'] != secureTransferVersion ||
      decoded['config'] is! Map) {
    throw const FormatException('Pacote de transferência inválido.');
  }
  return decoded.cast<String, dynamic>();
}

SecureTransferPreview previewSecureTransfer(String text) {
  final root = _decodePayload(text);
  final config = (root['config'] as Map).cast<String, dynamic>();
  final profiles = <String>[
    for (final p in (config['profiles'] as List? ?? const []))
      if (p is Map && p['name'] != null) '${p['name']}',
  ];
  final logins = <String>[];
  final byProfile = root['profileSecrets'];
  if (byProfile is Map) {
    for (final e in byProfile.entries) {
      final secrets = e.value;
      if (secrets is! Map) continue;
      if (secrets['simkl_refresh_token'] != null) {
        logins.add('Simkl (${e.key})');
      }
      if (secrets['anilist_token'] != null) logins.add('AniList (${e.key})');
      if (secrets['trakt_refresh_token'] != null) {
        logins.add('Trakt (${e.key})');
      }
      if (secrets['debrid_api_key'] != null) logins.add('Debrid (${e.key})');
    }
  }
  final global = root['globalSecrets'];
  if (global is Map && global['tmdb_api_key'] != null) logins.add('TMDB');
  return SecureTransferPreview(
    profiles: profiles,
    logins: logins,
    extensions: (config['extensions'] as List? ?? const []).length,
    channelLists: (config['channelLists'] as List? ?? const []).length,
  );
}

/// Aplica config + logins. Perfil casa por nome (criado ou
/// atualizado pela importação normal); login vai pro prefixo
/// do perfil correspondente no destino.
Future<ConfigImportReport> applySecureTransferPayload(
  String text, {
  required ProfileStore profileStore,
  required AppSettings settings,
}) async {
  final root = _decodePayload(text);
  final report = await applyConfigTransfer(
    decodeConfigTransfer(jsonEncode(root['config'])),
    profileStore: profileStore,
    settings: settings,
  );
  final prefs = await SharedPreferences.getInstance();
  Future<void> writeSecrets(
    String prefix,
    Map secrets,
    List<String> keys,
  ) async {
    for (final k in keys) {
      final v = secrets[k];
      if (v == null) continue;
      switch (v) {
        case String s:
          await prefs.setString('$prefix$k', s);
        case int i:
          await prefs.setInt('$prefix$k', i);
        case bool b:
          await prefs.setBool('$prefix$k', b);
        case List l:
          await prefs.setStringList('$prefix$k', l.map((e) => '$e').toList());
      }
    }
  }

  final byProfile = root['profileSecrets'];
  if (byProfile is Map) {
    for (final e in byProfile.entries) {
      if (e.value is! Map) continue;
      Profile? target;
      for (final p in profileStore.profiles) {
        if (p.name.trim().toLowerCase() == '${e.key}'.trim().toLowerCase()) {
          target = p;
          break;
        }
      }
      if (target == null) continue;
      await writeSecrets(
        _prefixFor(target.id),
        (e.value as Map).cast<String, dynamic>(),
        _profileSecretKeys,
      );
    }
  }
  final global = root['globalSecrets'];
  if (global is Map) {
    await writeSecrets('', global.cast<String, dynamic>(), _globalSecretKeys);
  }
  return report;
}

// ---------------------------------------------------------------------------
// ChaCha20 + HMAC-SHA256 (encrypt-then-MAC), sem dependência nova.
// ---------------------------------------------------------------------------

int _rotl32(int v, int c) => ((v << c) | (v >> (32 - c))) & 0xffffffff;

void _quarterRound(Uint32List x, int a, int b, int c, int d) {
  x[a] = (x[a] + x[b]) & 0xffffffff;
  x[d] = _rotl32(x[d] ^ x[a], 16);
  x[c] = (x[c] + x[d]) & 0xffffffff;
  x[b] = _rotl32(x[b] ^ x[c], 12);
  x[a] = (x[a] + x[b]) & 0xffffffff;
  x[d] = _rotl32(x[d] ^ x[a], 8);
  x[c] = (x[c] + x[d]) & 0xffffffff;
  x[b] = _rotl32(x[b] ^ x[c], 7);
}

/// ChaCha20 (RFC 8439): chave 32 bytes, nonce 12, contador inicial.
Uint8List chacha20Crypt(
  Uint8List input, {
  required List<int> key,
  required List<int> nonce,
  int counter = 1,
}) {
  int word(List<int> b, int i) =>
      b[i] | (b[i + 1] << 8) | (b[i + 2] << 16) | (b[i + 3] << 24);
  final constants = utf8.encode('expand 32-byte k');
  final out = Uint8List(input.length);
  var blockCounter = counter;
  for (var offset = 0; offset < input.length; offset += 64) {
    final state = Uint32List(16);
    for (var i = 0; i < 4; i++) {
      state[i] = word(constants, i * 4);
      state[4 + i] = word(key, i * 4);
      state[8 + i] = word(key, 16 + i * 4);
    }
    state[12] = blockCounter++;
    for (var i = 0; i < 3; i++) {
      state[13 + i] = word(nonce, i * 4);
    }
    final work = Uint32List.fromList(state);
    for (var round = 0; round < 10; round++) {
      _quarterRound(work, 0, 4, 8, 12);
      _quarterRound(work, 1, 5, 9, 13);
      _quarterRound(work, 2, 6, 10, 14);
      _quarterRound(work, 3, 7, 11, 15);
      _quarterRound(work, 0, 5, 10, 15);
      _quarterRound(work, 1, 6, 11, 12);
      _quarterRound(work, 2, 7, 8, 13);
      _quarterRound(work, 3, 4, 9, 14);
    }
    for (var i = 0; i < 64 && offset + i < input.length; i++) {
      final w = (work[i ~/ 4] + state[i ~/ 4]) & 0xffffffff;
      out[offset + i] = input[offset + i] ^ ((w >> (8 * (i % 4))) & 0xff);
    }
  }
  return out;
}

List<int> _deriveKey(List<int> master, String label, List<int> nonce) =>
    Hmac(sha256, master).convert([...utf8.encode(label), ...nonce]).bytes;

String encryptSecureTransfer(String plaintext, List<int> masterKey) {
  final rnd = Random.secure();
  final nonce = List.generate(12, (_) => rnd.nextInt(256));
  final cipher = chacha20Crypt(
    Uint8List.fromList(utf8.encode(plaintext)),
    key: _deriveKey(masterKey, 'poteplay-transfer-enc', nonce),
    nonce: nonce,
  );
  final tag = Hmac(
    sha256,
    _deriveKey(masterKey, 'poteplay-transfer-mac', nonce),
  ).convert([...nonce, ...cipher]).bytes;
  return jsonEncode({
    'format': 'poteplay-secure-transfer-envelope',
    'version': 1,
    'nonce': base64Url.encode(nonce),
    'cipher': base64Url.encode(cipher),
    'tag': base64Url.encode(tag),
  });
}

String decryptSecureTransfer(String envelope, List<int> masterKey) {
  final decoded = jsonDecode(envelope);
  if (decoded is! Map ||
      decoded['format'] != 'poteplay-secure-transfer-envelope') {
    throw const FormatException('Envelope de transferência inválido.');
  }
  final nonce = base64Url.decode('${decoded['nonce']}');
  final cipher = base64Url.decode('${decoded['cipher']}');
  final tag = base64Url.decode('${decoded['tag']}');
  final expected = Hmac(
    sha256,
    _deriveKey(masterKey, 'poteplay-transfer-mac', nonce),
  ).convert([...nonce, ...cipher]).bytes;
  var diff = tag.length ^ expected.length;
  for (var i = 0; i < min(tag.length, expected.length); i++) {
    diff |= tag[i] ^ expected[i];
  }
  if (diff != 0) {
    throw const FormatException(
      'Transferência recusada: pacote adulterado ou chave errada.',
    );
  }
  return utf8.decode(
    chacha20Crypt(
      Uint8List.fromList(cipher),
      key: _deriveKey(masterKey, 'poteplay-transfer-enc', nonce),
      nonce: nonce,
    ),
  );
}

// ---------------------------------------------------------------------------
// Sessão local app↔app.
// ---------------------------------------------------------------------------

enum SecureTransferServerRole { sender, receiver }

enum SecureTransferState { waiting, claimed, approved, done, denied, expired }

class SecureTransferLink {
  const SecureTransferLink({
    required this.host,
    required this.port,
    required this.key,
    required this.code,
    required this.scannerSends,
    this.alternateHosts = const [],
  });
  final String host;
  final List<String> alternateHosts;
  List<String> get hosts => [host, ...alternateHosts];
  final int port;
  final List<int> key;
  final String code;

  /// true: quem escaneia envia (QR no destino, ex. TV).
  /// false: quem escaneia recebe (QR na origem).
  final bool scannerSends;

  /// Endereço curto mostrado sob o QR pra colar a configuração
  /// exportada pelo computador (só no papel receiver).
  String get manualAddress => 'http://$host:$port';

  String get proof => Hmac(
    sha256,
    key,
  ).convert(utf8.encode('poteplay-transfer-proof:$code')).toString();

  String encode() => Uri(
    scheme: 'poteplay',
    host: 'transfer',
    queryParameters: {
      'mode': scannerSends ? 'send' : 'receive',
      'host': host,
      'port': '$port',
      'key': base64Url.encode(key),
      'code': code,
      if (alternateHosts.isNotEmpty) 'hosts': hosts.join(','),
    },
  ).toString();

  static SecureTransferLink? tryParse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'poteplay' || uri.host != 'transfer') {
      return null;
    }
    final host = uri.queryParameters['host'] ?? '';
    final hosts = (uri.queryParameters['hosts'] ?? host)
        .split(',')
        .map((h) => h.trim())
        .where((h) => h.isNotEmpty)
        .toList();
    final port = int.tryParse(uri.queryParameters['port'] ?? '');
    final code = uri.queryParameters['code'] ?? '';
    if (!isPrivateLanIp(host) ||
        hosts.isEmpty ||
        hosts.first != host ||
        hosts.any((h) => !isPrivateLanIp(h)) ||
        port == null ||
        port <= 0 ||
        code.length != 6) {
      return null;
    }
    try {
      final key = base64Url.decode(uri.queryParameters['key'] ?? '');
      if (key.length != 32) return null;
      return SecureTransferLink(
        host: host,
        port: port,
        key: key,
        code: code,
        scannerSends: uri.queryParameters['mode'] == 'send',
        alternateHosts: hosts.skip(1).toList(),
      );
    } catch (_) {
      return null;
    }
  }
}

bool isPrivateLanIp(String host) {
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) {
    return false;
  }
  final a = parts[0]!, b = parts[1]!;
  return a == 10 ||
      a == 127 ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 192 && b == 168);
}

/// Servidor da sessão no aparelho que mostra o QR. Só aceita
/// um pareamento, expira em 5 min e fecha ao concluir/recusar.
class SecureTransferServer extends ChangeNotifier {
  SecureTransferServer({required this.role, this.payloadEnvelope});

  final SecureTransferServerRole role;

  /// Envelope cifrado pronto (papel sender). No receiver,
  /// chega pelo POST depois da confirmação dos dois lados.
  String? payloadEnvelope;
  SecureTransferState state = SecureTransferState.waiting;
  SecureTransferLink? link;
  DateTime? expiresAt;

  /// Configuração exportada colada pelo computador, aguardando
  /// confirmação neste aparelho. Nunca é importada direto do POST.
  String? manualConfigText;
  bool get manualClaim => manualConfigText != null;
  HttpServer? _server;
  Timer? _timer;
  bool _payloadServed = false;
  int _manualWrongCodes = 0;

  Future<bool> start({String? hostOverride}) async {
    var candidates = hostOverride == null ? <String>[] : [hostOverride];
    if (hostOverride == null) {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      candidates = rankLanIpv4Candidates([
        for (final i in interfaces)
          for (final a in i.addresses)
            (interfaceName: i.name, address: a.address),
      ]);
    }
    if (candidates.isEmpty || !isPrivateLanIp(candidates.first)) {
      return false;
    }
    final ip = candidates.first;
    final rnd = Random.secure();
    final key = List.generate(32, (_) => rnd.nextInt(256));
    final code = List.generate(6, (_) => rnd.nextInt(10)).join();
    _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    link = SecureTransferLink(
      host: ip,
      port: _server!.port,
      key: key,
      code: code,
      scannerSends: role == SecureTransferServerRole.receiver,
      alternateHosts: candidates.skip(1).take(4).toList(),
    );
    expiresAt = DateTime.now().add(secureTransferTimeout);
    _timer = Timer(secureTransferTimeout, () {
      if (state != SecureTransferState.done) {
        manualConfigText = null;
        state = SecureTransferState.expired;
        notifyListeners();
      }
      close();
    });
    _server!.listen(_handle, onError: (_) {});
    notifyListeners();
    return true;
  }

  void approve() {
    if (state != SecureTransferState.claimed) return;
    final manual = manualConfigText;
    if (manual != null && link != null) {
      // Arquivo exportado não leva logins: vira o mesmo pacote da
      // prévia/importação, com segredos vazios, só depois do sim
      // neste aparelho.
      payloadEnvelope = encryptSecureTransfer(
        jsonEncode({
          'format': secureTransferFormat,
          'version': secureTransferVersion,
          'exportedAt': DateTime.now().toUtc().toIso8601String(),
          'config': jsonDecode(manual),
          'profileSecrets': const <String, dynamic>{},
          'globalSecrets': const <String, dynamic>{},
        }),
        link!.key,
      );
      manualConfigText = null;
      state = SecureTransferState.done;
    } else {
      state = SecureTransferState.approved;
    }
    notifyListeners();
  }

  void deny() {
    manualConfigText = null;
    state = SecureTransferState.denied;
    notifyListeners();
    Timer(const Duration(seconds: 2), close);
  }

  bool get _expired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  bool _codeOk(String? code) {
    final expected = link?.code;
    if (code == null || expected == null || code.length != expected.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < code.length; i++) {
      diff |= code.codeUnitAt(i) ^ expected.codeUnitAt(i);
    }
    return diff == 0;
  }

  String _manualHtml(String body) {
    final remaining = expiresAt == null
        ? secureTransferTimeout.inMinutes
        : expiresAt!.difference(DateTime.now()).inMinutes + 1;
    return '''<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>PotePlay — colar configuração</title>
<style>body{font-family:system-ui,sans-serif;max-width:720px;margin:40px auto;padding:0 20px;line-height:1.45}textarea{width:100%;min-height:220px}input,textarea,button{font:inherit;padding:10px}button{cursor:pointer}.code{width:160px;font-size:24px;letter-spacing:4px}</style>
</head><body><h1>Colar configuração no PotePlay</h1>
<p>Mesma rede, uso único. Esta página expira em até $remaining minuto(s). Nada é importado antes de você confirmar no aparelho que mostrou o QR e conferir a prévia lá.</p>
$body</body></html>''';
  }

  Future<void> _replyHtml(HttpResponse res, int status, String body) async {
    res.statusCode = status;
    res.headers.contentType = ContentType.html;
    res.headers.set('X-Content-Type-Options', 'nosniff');
    res.headers.set('Referrer-Policy', 'no-referrer');
    res.headers.set(
      'Content-Security-Policy',
      "default-src 'none'; style-src 'unsafe-inline'; "
          "script-src 'unsafe-inline'; form-action 'self'; "
          "base-uri 'none'; connect-src 'self'",
    );
    res.write(_manualHtml(body));
    await res.close();
  }

  Future<void> _handleManual(HttpRequest req) async {
    final res = req.response;
    if (role != SecureTransferServerRole.receiver || _expired) {
      return _replyHtml(
        res,
        HttpStatus.gone,
        '<p>Sessão expirada ou indisponível. Gere um QR novo no aparelho.</p>',
      );
    }
    if (req.method == 'GET' &&
        (req.uri.path == '/' || req.uri.path == '/colar')) {
      if (state != SecureTransferState.waiting) {
        return _replyHtml(
          res,
          HttpStatus.conflict,
          '<p>Esta sessão já foi usada. Gere um QR novo se precisar.</p>',
        );
      }
      return _replyHtml(res, HttpStatus.ok, '''
<form method="post" action="/manual">
<p><label>Código de confirmação mostrado sob o QR<br>
<input class="code" name="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required></label></p>
<p><label>Arquivo de configuração exportado<br>
<input id="file" type="file" accept=".json,application/json,text/plain"></label></p>
<p><label>Ou cole o conteúdo do arquivo<br>
<textarea name="config" required placeholder="Cole aqui o JSON exportado do PotePlay"></textarea></label></p>
<p>O arquivo exportado leva perfis e configurações, sem logins. Para levar logins, escaneie o QR dentro do PotePlay no celular.</p>
<button type="submit">Enviar para confirmação</button>
</form>
<script>
document.getElementById('file').addEventListener('change', async (e) => {
  const file = e.target.files[0];
  if (file) document.querySelector('textarea[name=config]').value = await file.text();
});
</script>''');
    }
    if (req.method == 'GET' && req.uri.path == '/manual/status') {
      if (!_codeOk(req.uri.queryParameters['code'])) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }
      res.headers.contentType = ContentType.text;
      res.write(switch (state) {
        SecureTransferState.claimed =>
          'Recebido. Confirme no aparelho que mostrou o QR.',
        SecureTransferState.done =>
          'Confirmado no aparelho. Conclua a importação na prévia dele.',
        SecureTransferState.denied =>
          'Recusado no aparelho. Nada foi importado.',
        SecureTransferState.expired => 'Sessão expirada. Nada foi importado.',
        _ => 'Aguardando.',
      });
      await res.close();
      return;
    }
    if (req.method != 'POST' || req.uri.path != '/manual') {
      return _replyHtml(res, HttpStatus.notFound, '<p>Não encontrado.</p>');
    }
    if (state != SecureTransferState.waiting) {
      return _replyHtml(
        res,
        HttpStatus.conflict,
        '<p>Esta sessão já foi usada. Nada foi importado por aqui.</p>',
      );
    }
    if ((req.contentLength) > maxConfigTransferBytes + 65536) {
      return _replyHtml(
        res,
        HttpStatus.requestEntityTooLarge,
        '<p>Arquivo grande demais (máx. 1 MB).</p>',
      );
    }
    final bytes = <int>[];
    await for (final chunk in req) {
      bytes.addAll(chunk);
      if (bytes.length > maxConfigTransferBytes + 65536) {
        return _replyHtml(
          res,
          HttpStatus.requestEntityTooLarge,
          '<p>Arquivo grande demais (máx. 1 MB).</p>',
        );
      }
    }
    Map<String, String> form;
    try {
      form = Uri.splitQueryString(utf8.decode(bytes));
    } catch (_) {
      return _replyHtml(res, HttpStatus.badRequest, '<p>Envio inválido.</p>');
    }
    if (!_codeOk(form['code'])) {
      _manualWrongCodes++;
      if (_manualWrongCodes >= 5) {
        state = SecureTransferState.denied;
        notifyListeners();
        Timer(const Duration(seconds: 2), close);
      }
      return _replyHtml(
        res,
        HttpStatus.forbidden,
        '<p>Código incorreto. Confira o código sob o QR.</p>',
      );
    }
    final config = form['config']?.trim() ?? '';
    try {
      decodeConfigTransfer(config);
    } on FormatException catch (e) {
      return _replyHtml(
        res,
        HttpStatus.badRequest,
        '<p>${e.message}</p><p><a href="/">Tentar de novo</a></p>',
      );
    }
    manualConfigText = config;
    state = SecureTransferState.claimed;
    notifyListeners();
    final code = link!.code;
    return _replyHtml(res, HttpStatus.ok, '''
<p id="status">Recebido. Confira se o código <strong>$code</strong> é o mesmo e confirme no aparelho que mostrou o QR. Nada foi importado ainda.</p>
<script>
setInterval(async () => {
  try {
    const r = await fetch('/manual/status?code=$code');
    if (r.ok) document.getElementById('status').textContent = await r.text();
  } catch (_) {}
}, 1500);
</script>''');
  }

  bool _proofOk(String? proof) {
    final expected = link?.proof;
    if (proof == null || expected == null || proof.length != expected.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < proof.length; i++) {
      diff |= proof.codeUnitAt(i) ^ expected.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    res.headers.set('Cache-Control', 'no-store');
    Future<void> reply(int status, [Object? body]) async {
      res.statusCode = status;
      if (body != null) {
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode(body));
      }
      await res.close();
    }

    try {
      if (req.uri.path == '/' ||
          req.uri.path == '/colar' ||
          req.uri.path.startsWith('/manual')) {
        return await _handleManual(req);
      }
      final proof =
          req.uri.queryParameters['proof'] ?? req.headers.value('x-proof');
      if (!_proofOk(proof)) return await reply(HttpStatus.notFound);
      switch ('${req.method} ${req.uri.path}') {
        case 'POST /claim':
          if (state != SecureTransferState.waiting) {
            return await reply(HttpStatus.conflict);
          }
          state = SecureTransferState.claimed;
          notifyListeners();
          return await reply(HttpStatus.ok, {'state': state.name});
        case 'GET /status':
          return await reply(HttpStatus.ok, {'state': state.name});
        case 'GET /payload':
          if (role != SecureTransferServerRole.sender ||
              state != SecureTransferState.approved ||
              _payloadServed ||
              payloadEnvelope == null) {
            return await reply(HttpStatus.conflict);
          }
          _payloadServed = true;
          state = SecureTransferState.done;
          notifyListeners();
          return await reply(HttpStatus.ok, {'envelope': payloadEnvelope});
        case 'POST /payload':
          if (role != SecureTransferServerRole.receiver ||
              state != SecureTransferState.approved ||
              payloadEnvelope != null) {
            return await reply(HttpStatus.conflict);
          }
          final body = await utf8.decoder.bind(req).join();
          if (body.length > maxSecureTransferBytes) {
            return await reply(HttpStatus.requestEntityTooLarge);
          }
          final decoded = jsonDecode(body);
          final envelope = decoded is Map ? decoded['envelope'] : null;
          if (envelope is! String) return await reply(HttpStatus.badRequest);
          payloadEnvelope = envelope;
          state = SecureTransferState.done;
          notifyListeners();
          return await reply(HttpStatus.ok, {'state': state.name});
        case 'POST /ack':
          state = SecureTransferState.done;
          notifyListeners();
          return await reply(HttpStatus.ok, {'state': state.name});
        default:
          return await reply(HttpStatus.notFound);
      }
    } catch (_) {
      return await reply(HttpStatus.badRequest);
    }
  }

  void close() {
    _timer?.cancel();
    _server?.close(force: true);
    _server = null;
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}

/// Cliente do aparelho que escaneou/colou o link.
class SecureTransferClient {
  SecureTransferClient(this.link);
  final SecureTransferLink link;
  String? _workingHost;

  Uri _uri(String path, String host) =>
      Uri(scheme: 'http', host: host, port: link.port, path: path);

  String _unreachable(Iterable<String> tried) =>
      'Não consegui falar com o outro aparelho '
      '(${tried.map((h) => '$h:${link.port}').join(', ')}). '
      'Confira: os dois no mesmo Wi-Fi/rede, a tela de pareamento '
      'aberta no outro aparelho e, no PC, o firewall liberando o '
      'PotePlay na rede privada. VPN ou rede virtual no PC também '
      'pode esconder o endereço certo; gere um QR novo e tente de novo.';

  Future<Map<String, dynamic>> _request(
    String method,
    String path, [
    Object? body,
    String? host,
  ]) async {
    final target = host ?? _workingHost ?? link.host;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final req = await client.openUrl(method, _uri(path, target));
      req.headers.set('x-proof', link.proof);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close().timeout(const Duration(seconds: 10));
      final text = await utf8.decoder.bind(res).join();
      if (res.statusCode != HttpStatus.ok) {
        throw SecureTransferHttpException(res.statusCode);
      }
      _workingHost = target;
      return (jsonDecode(text) as Map).cast<String, dynamic>();
    } on SocketException {
      throw FormatException(_unreachable([target]));
    } on TimeoutException {
      throw FormatException(_unreachable([target]));
    } finally {
      client.close(force: true);
    }
  }

  Future<void> claim() async {
    Object? lastError;
    for (final host in link.hosts) {
      try {
        await _request('POST', '/claim', null, host);
        return;
      } on SecureTransferHttpException catch (e) {
        // Chegou no servidor certo e ele recusou (sessão usada):
        // outro endereço não muda a resposta.
        if (e.statusCode == HttpStatus.conflict) rethrow;
        lastError = e;
      } catch (e) {
        lastError = e;
      }
    }
    if (link.hosts.length > 1) {
      throw FormatException(_unreachable(link.hosts));
    }
    throw lastError ?? FormatException(_unreachable(link.hosts));
  }

  Future<SecureTransferState> status() async {
    final body = await _request('GET', '/status');
    return SecureTransferState.values.firstWhere(
      (s) => s.name == body['state'],
      orElse: () => SecureTransferState.expired,
    );
  }

  Future<String> fetchEnvelope() async =>
      '${(await _request('GET', '/payload'))['envelope']}';
  Future<void> uploadEnvelope(String envelope) =>
      _request('POST', '/payload', {'envelope': envelope});
  Future<void> ack() => _request('POST', '/ack');
}

class SecureTransferHttpException extends FormatException {
  const SecureTransferHttpException(this.statusCode)
    : super('O outro aparelho recusou ou a sessão expirou.');
  final int statusCode;
}
