// Entrar com AniList na TV pelo celular (Leandro,
// 22/12/2026): a AniList TEM página web de aprovação
// (OAuth implícito), igual ao gesto do Simkl — mas ela não
// tem device flow: depois de aprovar, a página PIN mostra
// um token pra copiar de volta pro app. Copiar/colar token
// com controle na TV é sofrimento, então o caminho é o
// mesmo padrão do "adicionar extensão pelo celular":
//
// 1. TV abre servidor local TEMPORÁRIO e mostra QR.
// 2. Celular (mesma rede) abre a página local e toca em
//    "Entrar com AniList" — página de aprovação oficial.
// 3. Aprovou, a AniList mostra o token (PIN); a pessoa
//    copia, volta pra página local, cola e envia.
// 4. A TV recebe, valida no Viewer e conecta o perfil.
//
// Segurança: token aleatório de 128 bits no caminho (sem
// ele, 404), servidor só enquanto o diálogo está aberto,
// corpo com teto de 8 KB, expira em 10 minutos, fecha ao
// conectar/cancelar. O link pra AniList vai com
// rel="noreferrer" pra não vazar o endereço local (com o
// token do caminho) no Referer. O token da AniList só
// atravessa a rede local, direto pra TV; nunca é logado.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'anilist_auth.dart';
import 'qr_text.dart';
import 'tv_add_extension.dart' show pickLanIpv4;

String _newToken() {
  final rnd = Random.secure();
  return List.generate(
    16,
    (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String _escapeHtml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Página local que o celular abre: passo a passo, botão
/// pra página oficial de aprovação e campo do token.
String aniListPhoneLoginPage({
  required String token,
  required String authorizeUrl,
  String? error,
}) {
  final errorBlock = error == null
      ? ''
      : '<p class="erro">${_escapeHtml(error)} '
            'Confira o token e tente enviar de novo — '
            'a TV continua esperando.</p>';
  return '''
<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>PotePlay — entrar com AniList</title>
<style>body{font-family:system-ui,sans-serif;margin:24px;background:#111;color:#eee}
a.botao,button{display:block;width:100%;font-size:17px;padding:14px;border-radius:12px;box-sizing:border-box;text-align:center;text-decoration:none}
a.botao{background:#02a9ff;color:#fff;font-weight:600;margin:16px 0}
textarea{width:100%;font-size:15px;padding:14px;border-radius:12px;box-sizing:border-box;margin:12px 0;background:#222;color:#eee;border:1px solid #444}
button{background:#7c5cff;color:#fff;border:0;font-weight:600}
p,li{color:#bbb;line-height:1.45}
.erro{color:#ff9d9d}</style></head>
<body><h2>Entrar com AniList no PotePlay</h2>
<ol>
<li>Toque no botão abaixo e aprove na página da AniList
(entre na sua conta se ela pedir).</li>
<li>Depois de aprovar, a AniList mostra um <b>token</b>:
copie ele inteiro.</li>
<li>Volte pra esta página (botão voltar do navegador),
cole o token aqui embaixo e envie pra TV.</li>
</ol>
<a class="botao" rel="noreferrer" href="${_escapeHtml(authorizeUrl)}">Entrar com AniList</a>
$errorBlock
<form method="post" action="/$token/enviar">
<textarea name="token" rows="4" required
 placeholder="Cole aqui o token que a AniList mostrou"
 autocomplete="off" autocapitalize="off" spellcheck="false"></textarea>
<button type="submit">Enviar para a TV</button></form>
<p>O token vai só pra TV, nesta rede, e a página fecha
assim que conectar. Não compartilhe o token com ninguém.</p>
</body></html>''';
}

const _donePage = '''
<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>PotePlay</title></head>
<body style="font-family:system-ui,sans-serif;margin:24px;background:#111;color:#eee">
<h2>Conectado!</h2><p>A AniList entrou no PotePlay.
Pode fechar esta página e olhar pra TV.</p></body></html>''';

/// Recebe o token do celular e tenta conectar. [onToken]
/// devolve null quando conectou, ou a mensagem de erro pra
/// mostrar no celular (a TV segue esperando nova tentativa).
class AniListPhoneLoginReceiver {
  AniListPhoneLoginReceiver({
    required this.authorizeUrl,
    required this.onToken,
    this.timeout = const Duration(minutes: 10),
  });

  final String authorizeUrl;
  final Future<String?> Function(String token) onToken;
  final Duration timeout;

  HttpServer? _server;
  Timer? _timer;
  final _result = Completer<bool>();
  String _token = '';
  bool _done = false;

  /// URL pra QR (null se não achou IP da rede local).
  String? url;

  /// true = conectou; false = cancelado/expirou.
  Future<bool> get result => _result.future;

  Future<bool> start() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    final ip = pickLanIpv4([
      for (final i in interfaces)
        for (final a in i.addresses) a.address,
    ]);
    if (ip == null) return false;
    _token = _newToken();
    _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    url = 'http://$ip:${_server!.port}/$_token/';
    _timer = Timer(timeout, () => _finish(false));
    _server!.listen(_handle, onError: (_) => _finish(false));
    return true;
  }

  Future<void> _respond(HttpRequest req, String html) async {
    req.response.headers.contentType = ContentType.html;
    req.response.headers.set('Cache-Control', 'no-store');
    req.response.headers.set('Referrer-Policy', 'no-referrer');
    req.response.write(html);
    await req.response.close();
  }

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path;
    if (_done || !path.startsWith('/$_token/')) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    if (req.method == 'GET') {
      await _respond(
        req,
        aniListPhoneLoginPage(token: _token, authorizeUrl: authorizeUrl),
      );
      return;
    }
    if (req.method != 'POST' || path != '/$_token/enviar') {
      req.response.statusCode = HttpStatus.methodNotAllowed;
      await req.response.close();
      return;
    }
    // Teto de corpo: token legítimo é bem menor que 8 KB.
    final bytes = <int>[];
    await for (final chunk in req) {
      bytes.addAll(chunk);
      if (bytes.length > 8192) {
        req.response.statusCode = HttpStatus.requestEntityTooLarge;
        await req.response.close();
        return;
      }
    }
    final form = Uri.splitQueryString(utf8.decode(bytes));
    final token = extractAniListToken(form['token'] ?? '');
    String? error;
    if (token.isEmpty) {
      error = 'Cole o token que a AniList mostrou.';
    } else {
      error = await onToken(token);
    }
    if (_done) return;
    if (error != null) {
      // Não conectou: devolve a página com o erro e segue
      // esperando — sem precisar escanear o QR de novo.
      await _respond(
        req,
        aniListPhoneLoginPage(
          token: _token,
          authorizeUrl: authorizeUrl,
          error: error,
        ),
      );
      return;
    }
    await _respond(req, _donePage);
    _finish(true);
  }

  void _finish(bool connected) {
    if (_done) return;
    _done = true;
    _timer?.cancel();
    _server?.close(force: true);
    if (!_result.isCompleted) _result.complete(connected);
  }

  void cancel() => _finish(false);
}

/// Diálogo na TV (ou PC): QR + endereço, espera o celular
/// aprovar na AniList e enviar o token. [onToken] conecta
/// de verdade (valida no Viewer); erro volta pro celular.
/// Retorna true se conectou.
Future<bool> showAniListPhoneLoginDialog(
  BuildContext context, {
  required Uri authorizeUri,
  required Future<String?> Function(String token) onToken,
}) async {
  final receiver = AniListPhoneLoginReceiver(
    authorizeUrl: authorizeUri.toString(),
    onToken: onToken,
  );
  final started = await receiver.start();
  if (!context.mounted) {
    receiver.cancel();
    return false;
  }
  if (!started) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sem rede local'),
        content: const Text(
          'Não achei o endereço deste aparelho na rede local. '
          'Confira se ele está no Wi-Fi/cabo e tente de novo — '
          'ou entre pelo navegador e cole o token no campo '
          'de reserva.',
        ),
        actions: [
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
    return false;
  }
  final resultFuture = receiver.result;
  final connected = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      unawaited(
        resultFuture.then((done) {
          if (dialogContext.mounted) {
            Navigator.of(dialogContext).pop(done);
          }
        }),
      );
      return AlertDialog(
        title: const Text('Entrar com AniList pelo celular'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrTextView(text: receiver.url!, size: 240),
            const SizedBox(height: 12),
            const Text(
              'Aponte a câmera do celular (mesma rede): ele abre '
              'a página de aprovação da AniList, você aprova lá '
              'e envia o token de volta pra cá. Nada pra '
              'digitar com o controle.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            SelectableText(
              receiver.url!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Text('Esperando o celular…'),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () {
              receiver.cancel();
              Navigator.of(dialogContext).pop(false);
            },
            child: const Text('Cancelar'),
          ),
        ],
      );
    },
  );
  receiver.cancel();
  return connected ?? false;
}
