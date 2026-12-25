// Adicionar extensão na TV pelo celular (Leandro, 21/12/2026):
// digitar manifest longo com controle é sofrimento. A TV abre
// um servidor local TEMPORÁRIO, mostra QR, o celular (mesma
// rede) abre a página, cola o link/configuração da extensão e
// envia; a TV recebe e pede confirmação antes de instalar.
//
// Segurança: token aleatório de 128 bits no caminho (sem ele,
// 404), servidor só existe enquanto o diálogo está aberto,
// aceita UMA submissão, corpo com teto de 8 KB, expira em
// 5 minutos e fecha ao cancelar/receber. Nada é instalado
// sem a confirmação na TV (nome + host da extensão).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'qr_text.dart';

/// Escolhe o IPv4 da rede local entre os endereços dados:
/// prefere faixas privadas (192.168, 10, 172.16–31).
String? pickLanIpv4(List<String> addresses) {
  bool isPrivate(String ip) {
    final p = ip.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.any((e) => e == null)) return false;
    return p[0] == 192 && p[1] == 168 ||
        p[0] == 10 ||
        (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31);
  }

  for (final ip in addresses) {
    if (isPrivate(ip)) return ip;
  }
  for (final ip in addresses) {
    if (!ip.startsWith('127.')) return ip;
  }
  return null;
}

/// Endereços privados candidatos, do mais provável pro menos:
/// interface física (Wi-Fi/cabo) antes de virtual/VPN/container,
/// que no PC costuma anunciar IP inalcançável pro celular.
List<String> rankLanIpv4Candidates(
  Iterable<({String interfaceName, String address})> entries,
) {
  bool isPrivate(String ip) {
    final p = ip.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.any((e) => e == null)) return false;
    return p[0] == 192 && p[1] == 168 ||
        p[0] == 10 ||
        (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31);
  }

  int interfaceScore(String raw) {
    final name = raw.toLowerCase();
    const virtual = [
      'docker',
      'veth',
      'virbr',
      'tun',
      'tap',
      'zt',
      'tailscale',
      'vmnet',
      'vbox',
      'virtual',
      'wg',
      'hamachi',
      'zerotier',
    ];
    if (virtual.any(name.contains) || name.startsWith('br-')) return 2;
    const physical = [
      'wlan',
      'wifi',
      'wi-fi',
      'eth',
      'enp',
      'eno',
      'ens',
      'wlp',
      'ethernet',
    ];
    return physical.any(name.contains) ? 0 : 1;
  }

  int addressScore(String ip) => ip.startsWith('192.168.')
      ? 0
      : ip.startsWith('10.')
      ? 1
      : 2;
  final seen = <String>{};
  final ranked = <({int score, int order, String address})>[];
  var order = 0;
  for (final e in entries) {
    if (!isPrivate(e.address) || !seen.add(e.address)) continue;
    ranked.add((
      score: interfaceScore(e.interfaceName) * 10 + addressScore(e.address),
      order: order++,
      address: e.address,
    ));
  }
  ranked.sort((a, b) {
    final byScore = a.score.compareTo(b.score);
    return byScore != 0 ? byScore : a.order.compareTo(b.order);
  });
  return [for (final e in ranked) e.address];
}

String _newToken() {
  final rnd = Random.secure();
  return List.generate(
    16,
    (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

/// Página local que o celular abre: campo do link (com a
/// configuração embutida, se houver) e botão de enviar.
String tvExtensionFormPage(String token) =>
    '''
<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>PotePlay — adicionar extensão</title>
<style>body{font-family:system-ui,sans-serif;margin:24px;background:#111;color:#eee}
input,button{width:100%;font-size:17px;padding:14px;border-radius:12px;box-sizing:border-box}
input{margin:12px 0;background:#222;color:#eee;border:1px solid #444}
button{background:#7c5cff;color:#fff;border:0;font-weight:600}
p{color:#bbb;line-height:1.45}</style></head>
<body><h2>Adicionar extensão ao PotePlay</h2>
<p>Cole o endereço da extensão (o <b>manifest.json</b> dela, ou o
link <b>stremio://</b>). Se a extensão tiver configuração, cole o
link completo já configurado — a configuração vai junto no link.</p>
<form method="post" action="/$token/enviar">
<input name="url" type="url" required autofocus
 placeholder="https://…/manifest.json" autocomplete="off">
<button type="submit">Enviar para a TV</button></form>
<p>Depois de enviar, confirme a instalação na tela da TV.
Este endereço funciona uma única vez e expira em poucos minutos.</p>
</body></html>''';

const _donePage = '''
<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>PotePlay</title></head>
<body style="font-family:system-ui,sans-serif;margin:24px;background:#111;color:#eee">
<h2>Enviado!</h2><p>Confirme a instalação na tela da TV.
Pode fechar esta página.</p></body></html>''';

/// Servidor temporário de recebimento. Uso único.
class TvExtensionReceiver {
  TvExtensionReceiver({this.timeout = const Duration(minutes: 5)});

  final Duration timeout;
  HttpServer? _server;
  Timer? _timer;
  final _result = Completer<String?>();
  String _token = '';
  bool _done = false;

  /// URL pra QR (null se não achou IP da rede local).
  String? url;

  Future<String?> get result => _result.future;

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
    _timer = Timer(timeout, () => _finish(null));
    _server!.listen(_handle, onError: (_) => _finish(null));
    return true;
  }

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path;
    if (_done || !path.startsWith('/$_token/')) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    if (req.method == 'GET') {
      req.response.headers.contentType = ContentType.html;
      req.response.write(tvExtensionFormPage(_token));
      await req.response.close();
      return;
    }
    if (req.method != 'POST' || path != '/$_token/enviar') {
      req.response.statusCode = HttpStatus.methodNotAllowed;
      await req.response.close();
      return;
    }
    // Teto de corpo: link legítimo é bem menor que 8 KB.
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
    final link = (form['url'] ?? '').trim();
    req.response.headers.contentType = ContentType.html;
    req.response.write(_donePage);
    await req.response.close();
    _finish(link.isEmpty ? null : link);
  }

  void _finish(String? link) {
    if (_done) return;
    _done = true;
    _timer?.cancel();
    _server?.close(force: true);
    if (!_result.isCompleted) _result.complete(link);
  }

  void cancel() => _finish(null);
}

/// Diálogo na TV: QR + endereço, espera o celular enviar.
/// Retorna o link recebido ou null (cancelado/expirou/sem rede).
Future<String?> showTvAddExtensionDialog(BuildContext context) async {
  final receiver = TvExtensionReceiver();
  final started = await receiver.start();
  if (!context.mounted) {
    receiver.cancel();
    return null;
  }
  if (!started) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sem rede local'),
        content: const Text(
          'Não achei o endereço da TV na rede local. '
          'Confira se a TV está no Wi-Fi/cabo e tente de novo.',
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
    return null;
  }
  // Fecha o diálogo sozinho quando o celular enviar/expirar.
  final linkFuture = receiver.result;
  final link = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      unawaited(
        linkFuture.then((received) {
          if (dialogContext.mounted) {
            Navigator.of(dialogContext).pop(received);
          }
        }),
      );
      return AlertDialog(
        title: const Text('Adicionar extensão pelo celular'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrTextView(text: receiver.url!, size: 240),
            const SizedBox(height: 12),
            const Text(
              'Aponte a câmera do celular (mesma rede da TV), '
              'cole o link da extensão e envie. '
              'A confirmação aparece aqui na TV.',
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
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Cancelar'),
          ),
        ],
      );
    },
  );
  receiver.cancel();
  return link;
}
