// Relatório de erro opt-in pro GitHub, sem token embutido:
// o app NUNCA envia nada sozinho. Com o consentimento ligado
// em Configurações → Sobre, a pessoa toca em "Relatar no
// GitHub", vê a prévia exata do texto e só então abre a issue
// pré-preenchida no navegador (ou lê o QR com o celular, na
// TV) e envia com a própria conta, podendo editar antes.
// Sem token no app = ninguém posta em nome de ninguém e um
// APK vazado não vira chave de spam no repositório.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, MethodChannel;
import 'package:material_ui/material_ui.dart';

import 'qr_text.dart';
import 'tv_add_extension.dart' show pickLanIpv4;

/// Repositório público do projeto (mesmo do Sobre/atualizações).
const String potePlayRepo = 'tavernadopote/PotePlay';

/// Texto de consentimento mostrado no interruptor e na prévia.
/// Claro e completo: o que vai, o que nunca vai e que nada sai
/// do aparelho sem a pessoa tocar e confirmar no GitHub.
const String errorReportConsentText =
    'Desligado por padrão. Ligando, aparece o botão de relatar '
    'erro — mas nada é enviado automaticamente: você vê a '
    'prévia do texto e só abre a página do GitHub se tocar no '
    'botão, enviando com a sua conta e podendo editar antes. '
    'O relatório leva só versão do app, aparelho, sistema, '
    'motor de vídeo e um resumo da fonte (extensão, qualidade '
    'e servidor, sem o endereço completo). Nunca leva nome, '
    'e-mail, login, token, senha, chave, histórico, biblioteca '
    'nem o que você estava assistindo.';

/// Limpa um texto livre pro relatório: URL vira só
/// esquema://servidor (caminho e query podem carregar token,
/// sessão e até o nome do arquivo), e-mail some, pares
/// chave=valor sensíveis e sequências longas tipo token/hash
/// viram reticências, caminho de pasta pessoal vira ~.
String sanitizeReportText(String text) {
  var out = text.replaceAllMapped(
    RegExp(r'https?://[^\s/@:]+:[^\s/@]+@([^\s/?#]+)[^\s]*'),
    (m) => 'https://${m.group(1)}/…',
  );
  out = out.replaceAllMapped(
    RegExp(r'(https?://[^\s/?#]+)[^\s]*'),
    (m) => '${m.group(1)}/…',
  );
  out = out.replaceAll(RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+'), '…@…');
  out = out.replaceAllMapped(
    RegExp(
      r'\b(token|jwt|sid|api[_-]?key|auth|authorization|password|'
      r'senha|secret|pin|cookie)(\s*[:=]\s*)(?:Bearer\s+)?[^\s&,;]+',
      caseSensitive: false,
    ),
    (m) => '${m.group(1)}${m.group(2)}…',
  );
  // Hash/token solto: sequência longa sem espaço de letras e
  // dígitos misturados (infoHash, JWT sem ponto etc.).
  out = out.replaceAllMapped(
    RegExp(
      r'\b(?=[A-Za-z0-9_-]*\d)(?=[A-Za-z0-9_-]*[A-Za-z])'
      r'[A-Za-z0-9_-]{32,}\b',
    ),
    (_) => '…',
  );
  out = out.replaceAll(RegExp(r'/(?:home|Users)/[^/\s]+'), '~');
  return out;
}

/// Resumo seguro da fonte que falhou/travou: extensão,
/// qualidade, tamanho e só o servidor (ou P2P). Sem URL
/// completa, sem nome de arquivo, sem título do conteúdo.
String sourceDescriptor({
  required String addonName,
  required String qualityLabel,
  String? url,
  bool isTorrent = false,
  String? sizeLabel,
}) {
  final parts = <String>[
    'extensão ${sanitizeReportText(addonName)}',
    'qualidade $qualityLabel',
    if (sizeLabel != null && sizeLabel.isNotEmpty) 'tamanho $sizeLabel',
  ];
  if (isTorrent) {
    parts.add('P2P/torrent');
  } else if (url != null && url.isNotEmpty) {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty) {
      parts.add('${uri.scheme}://${uri.host}');
    } else {
      parts.add('endereço local/arquivo');
    }
  }
  return parts.join(' · ');
}

/// Corpo da issue em Markdown: espaços pra pessoa contar o
/// que houve + ambiente técnico já limpo. [diagnostic] é o
/// diagnóstico copiável existente (versão, motor, última
/// reprodução, ajustes do player), passado por
/// [sanitizeReportText] de novo por segurança.
String buildErrorReport({
  required String appVersion,
  required String device,
  required String layout,
  required String diagnostic,
  String? errorSummary,
}) {
  final lines = <String>[
    '## O que aconteceu',
    '',
    '<!-- Conta aqui o que você viu (travou, fechou, tela preta…). -->',
    '',
    '## O que eu esperava',
    '',
    '<!-- O que era pra acontecer. -->',
    '',
    '## Como reproduzir',
    '',
    '1. ',
    '2. ',
    '',
    '## Ambiente (preenchido pelo app, com meu consentimento)',
    '',
    '- PotePlay: $appVersion',
    '- Aparelho: ${sanitizeReportText(device)}',
    '- Interface: $layout',
    if (errorSummary != null && errorSummary.trim().isNotEmpty)
      '- Erro visto: ${sanitizeReportText(errorSummary.trim())}',
    '',
    '```text',
    sanitizeReportText(diagnostic.trim()),
    '```',
    '',
    '_Relatório montado pelo app e revisado por mim antes de '
        'enviar. Sem dados pessoais, login ou endereço completo '
        'de fonte._',
  ];
  return lines.join('\n');
}

/// URL da issue nova pré-preenchida. Título curto e corpo
/// limitado: URL gigante quebra em navegador/QR e o GitHub
/// recusa; o excedente do diagnóstico é cortado com aviso
/// (o botão Copiar leva o texto inteiro).
String githubIssueUrl({
  required String title,
  required String body,
  int maxUrlBytes = 7000,
}) {
  String build(String b) => Uri.https(
    'github.com',
    '/$potePlayRepo/issues/new',
    {'title': title, 'body': b},
  ).toString();
  var url = build(body);
  if (utf8.encode(url).length <= maxUrlBytes) return url;
  // Corta o corpo pela metade até caber (poucas voltas).
  var cut = body;
  while (cut.length > 200) {
    cut = cut.substring(0, cut.length ~/ 2);
    url = build(
      '$cut\n\n_(diagnóstico cortado pra caber no '
      'link; o texto completo foi copiado no aparelho.)_',
    );
    if (utf8.encode(url).length <= maxUrlBytes) return url;
  }
  return build('Relatório pelo app (diagnóstico cortado).');
}

/// Versão enxuta da URL pra caber no QR da TV (o encoder
/// próprio vai até 213 bytes): título curto + ambiente em
/// linhas curtas. Se ainda não couber, corta o ambiente —
/// o celular abre a issue e a pessoa completa lá.
String githubIssueQrUrl({
  required String appVersion,
  required String device,
  required String layout,
  String? errorSummary,
  int maxBytes = qrMaxBytes,
}) {
  String build(String body) => Uri.https(
    'github.com',
    '/$potePlayRepo/issues/new',
    {'title': 'Erro no PotePlay $appVersion', 'body': body},
  ).toString();
  final full = [
    'O que aconteceu: ',
    'PotePlay $appVersion',
    sanitizeReportText(device),
    'Interface: $layout',
    if (errorSummary != null && errorSummary.trim().isNotEmpty)
      sanitizeReportText(errorSummary.trim().split('\n').first),
  ].join('\n');
  var body = full;
  var url = build(body);
  while (utf8.encode(url).length > maxBytes && body.length > 40) {
    body = body.substring(0, body.length - 20).trimRight();
    url = build(body);
  }
  return url;
}

String _escapeHtml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Página que o celular abre pelo QR da TV: relatório COMPLETO
/// (não o resumo enxuto que cabia no QR), com copiar e abrir a
/// issue pré-preenchida. Servida só na rede local, com token,
/// enquanto o diálogo da TV estiver aberto.
String errorReportPhonePage({required String body, required String issueUrl}) =>
    '''
<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>PotePlay — relatório de erro</title>
<style>body{font-family:system-ui,sans-serif;margin:20px;background:#111;color:#eee}
textarea{width:100%;min-height:46vh;font:13px ui-monospace,monospace;padding:12px;
border-radius:12px;box-sizing:border-box;background:#1c1c22;color:#eee;border:1px solid #444}
a,button{display:block;width:100%;font-size:17px;padding:14px;border-radius:12px;
box-sizing:border-box;text-align:center;margin-top:12px}
button{background:#2a2a33;color:#eee;border:1px solid #555;font-weight:600}
a{background:#7c5cff;color:#fff;text-decoration:none;font-weight:700}
p{color:#bbb;line-height:1.45}#ok{color:#8ee6a0;min-height:1.4em}</style></head>
<body><h2>Relatório de erro do PotePlay</h2>
<p>Este é o texto completo que a TV montou. Copie ou abra a
issue já preenchida no GitHub, revise e envie com a sua conta.
Nada foi enviado ainda.</p>
<textarea id="relatorio" readonly>${_escapeHtml(body)}</textarea>
<button id="copiar" type="button">Copiar relatório</button>
<p id="ok" role="status"></p>
<a href="${_escapeHtml(issueUrl)}" rel="noreferrer">Abrir no GitHub</a>
<p>Esta página só existe enquanto o diálogo estiver aberto na
TV, na mesma rede. Feche o diálogo para encerrar.</p>
<script>
document.getElementById('copiar').addEventListener('click', async () => {
  const t = document.getElementById('relatorio');
  const ok = document.getElementById('ok');
  try { await navigator.clipboard.writeText(t.value); }
  catch (e) { t.focus(); t.select(); document.execCommand('copy'); }
  ok.textContent = 'Relatório copiado.';
});
</script></body></html>''';

/// Página que o celular abre pelo QR do Diagnóstico (Sobre):
/// o diagnóstico COMPLETO pra copiar e colar onde for pedir
/// ajuda. Sem GitHub aqui — copiar é o destino; relatar é o
/// botão vizinho, com consentimento próprio. O texto já vem
/// sanitizado de quem chama (mesma limpeza do relatório), e a
/// prévia na TV mostra exatamente este texto.
String diagnosticPhonePage({required String diagnostic}) =>
    '''
<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>PotePlay — diagnóstico</title>
<style>body{font-family:system-ui,sans-serif;margin:20px;background:#111;color:#eee}
textarea{width:100%;min-height:46vh;font:13px ui-monospace,monospace;padding:12px;
border-radius:12px;box-sizing:border-box;background:#1c1c22;color:#eee;border:1px solid #444}
button{display:block;width:100%;font-size:17px;padding:14px;border-radius:12px;
box-sizing:border-box;text-align:center;margin-top:12px}
button{background:#7c5cff;color:#fff;border:0;font-weight:700}
p{color:#bbb;line-height:1.45}#ok{color:#8ee6a0;min-height:1.4em}</style></head>
<body><h2>Diagnóstico do PotePlay</h2>
<p>Este é o diagnóstico completo que a TV montou. Copie e
cole onde for pedir ajuda. Nada foi enviado pra lugar
nenhum.</p>
<textarea id="diagnostico" readonly>${_escapeHtml(diagnostic)}</textarea>
<button id="copiar" type="button">Copiar diagnóstico</button>
<p id="ok" role="status"></p>
<p>Esta página só existe enquanto o diálogo estiver aberto na
TV, na mesma rede. Feche o diálogo para encerrar.</p>
<script>
document.getElementById('copiar').addEventListener('click', async () => {
  const t = document.getElementById('diagnostico');
  const ok = document.getElementById('ok');
  try { await navigator.clipboard.writeText(t.value); }
  catch (e) { t.focus(); t.select(); document.execCommand('copy'); }
  ok.textContent = 'Diagnóstico copiado.';
});
</script></body></html>''';

/// Servidor local temporário de página pro celular (mesmo
/// padrão do adicionar extensão pelo celular): token de 128
/// bits no caminho, sem ele 404, só GET da página, expira e
/// fecha com o diálogo. Nada sai da rede local por aqui.
/// Relatório de erro e diagnóstico usam este mesmo servidor —
/// um padrão seguro só, sem cópia divergindo.
class LocalPhonePageServer {
  LocalPhonePageServer({
    required this.page,
    this.timeout = const Duration(minutes: 10),
  });

  /// HTML servido no caminho com token.
  final String page;
  final Duration timeout;
  HttpServer? _server;
  Timer? _timer;
  String _token = '';
  String? url;

  /// Código curto de reserva (6 caracteres): quem não
  /// consegue ler o QR digita o endereço com este código.
  /// Vale só enquanto o diálogo estiver aberto, na rede local.
  String? get shortCode =>
      _token.isEmpty ? null : _token.substring(0, 6).toUpperCase();

  Future<bool> start({String? hostOverride}) async {
    var ip = hostOverride;
    if (ip == null) {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      ip = pickLanIpv4([
        for (final i in interfaces)
          for (final a in i.addresses) a.address,
      ]);
    }
    if (ip == null) return false;
    final rnd = Random.secure();
    _token = List.generate(
      16,
      (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    url = 'http://$ip:${_server!.port}/$_token/';
    _timer = Timer(timeout, close);
    _server!.listen(_handle, onError: (_) => close());
    return true;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    res.headers.set('Cache-Control', 'no-store');
    res.headers.set('Referrer-Policy', 'no-referrer');
    res.headers.set('X-Content-Type-Options', 'nosniff');
    final path = req.uri.path.toLowerCase();
    if (req.method != 'GET' ||
        (path != '/$_token/' && path != '/${shortCode?.toLowerCase()}/')) {
      res.statusCode = HttpStatus.notFound;
      await res.close();
      return;
    }
    res.headers.contentType = ContentType.html;
    res.write(page);
    await res.close();
  }

  void close() {
    _timer?.cancel();
    _server?.close(force: true);
    _server = null;
  }
}

/// Servidor do relatório de erro (página completa + GitHub).
class ErrorReportPhoneServer extends LocalPhonePageServer {
  ErrorReportPhoneServer({
    required String body,
    required String issueUrl,
    super.timeout,
  }) : super(page: errorReportPhonePage(body: body, issueUrl: issueUrl));
}

/// Servidor do diagnóstico (página de copiar, sem envio).
class DiagnosticPhoneServer extends LocalPhonePageServer {
  DiagnosticPhoneServer({required String diagnostic, super.timeout})
    : super(page: diagnosticPhonePage(diagnostic: diagnostic));
}

/// Abre [url] no navegador do sistema (mesmo caminho do
/// /configure de extensão e da página de release).
Future<void> openReportUrl(String url) async {
  if (Platform.isLinux || Platform.isMacOS) {
    await Process.start(Platform.isLinux ? 'xdg-open' : 'open', [url]);
  } else {
    await const MethodChannel('poteplay/auth').invokeMethod('openUrl', url);
  }
}

/// Prévia do relatório com consentimento: mostra EXATAMENTE
/// o texto que vai pra issue e só abre o navegador/QR se a
/// pessoa tocar. Na TV o caminho é o QR (celular abre e
/// envia); fora dela, abrir direto ou copiar.
Future<void> showErrorReportDialog(
  BuildContext context, {
  required String appVersion,
  required String device,
  required String layout,
  required String diagnostic,
  String? errorSummary,
  bool preferQr = false,
}) {
  final body = buildErrorReport(
    appVersion: appVersion,
    device: device,
    layout: layout,
    diagnostic: diagnostic,
    errorSummary: errorSummary,
  );
  final url = githubIssueUrl(title: 'Erro no PotePlay $appVersion', body: body);
  final qrUrl = githubIssueQrUrl(
    appVersion: appVersion,
    device: device,
    layout: layout,
    errorSummary: errorSummary,
  );
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Relatar erro no GitHub'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Nada foi enviado ainda. Este é o texto exato que '
                'vai pra página do GitHub, onde você revisa, '
                'completa e envia com a sua conta — sem conta, '
                'dá pra copiar e colar onde quiser.',
              ),
              const SizedBox(height: 12),
              SelectableText(
                body,
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
              ),
              if (preferQr) ...[
                const SizedBox(height: 16),
                Center(
                  child: _LocalPhoneQr(
                    server: ErrorReportPhoneServer(
                      body: body,
                      issueUrl: url,
                    ),
                    fallbackUrl: qrUrl,
                    localHint:
                        'Aponte a câmera do celular (mesma rede): '
                        'abre uma página com o relatório completo '
                        'pra copiar ou abrir no GitHub.',
                    fallbackHint:
                        'Sem rede local: o QR abre a issue com o '
                        'resumo. O texto completo está acima pra '
                        'copiar.',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: body));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Relatório copiado.')),
              );
            }
          },
          icon: const Icon(Icons.copy_outlined, size: 18),
          label: const Text('Copiar'),
        ),
        if (!preferQr)
          TextButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Abrir no celular'),
                content: _LocalPhoneQr(
                  server: ErrorReportPhoneServer(body: body, issueUrl: url),
                  fallbackUrl: qrUrl,
                  localHint:
                      'Aponte a câmera do celular (mesma rede): '
                      'abre uma página com o relatório completo '
                      'pra copiar ou abrir no GitHub.',
                  fallbackHint:
                      'Sem rede local: o QR abre a issue com o '
                      'resumo. O texto completo está acima pra '
                      'copiar.',
                  size: 240,
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Fechar'),
                  ),
                ],
              ),
            ),
            icon: const Icon(Icons.qr_code_2_outlined, size: 18),
            label: const Text('QR'),
          ),
        FilledButton.icon(
          onPressed: () async {
            await openReportUrl(url);
            if (context.mounted) Navigator.pop(context);
          },
          icon: const Icon(Icons.open_in_new, size: 18),
          label: const Text('Abrir no GitHub'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    ),
  );
}

/// Diagnóstico copiável pelo celular (Sobre → Diagnóstico,
/// item 13 da fila): na TV, Copiar não serve pra nada — o QR
/// abre página local temporária (token, mesma rede, expira e
/// fecha com o diálogo, mesmo padrão do relatório de erro)
/// com o diagnóstico completo pra copiar no celular. A prévia
/// mostra EXATAMENTE o texto que a página serve, já passado
/// pela mesma sanitização do relatório (sem dado pessoal
/// novo: é o mesmo diagnóstico do botão Copiar, limpo).
/// Nada é enviado pra fora da rede local.
Future<void> showDiagnosticQrDialog(
  BuildContext context, {
  required String diagnostic,
}) {
  final text = sanitizeReportText(diagnostic.trim());
  final scroll = ScrollController();
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Diagnóstico no celular'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // QR PRIMEIRO e grande (Leandro, 23/12/2026): antes
              // ele ficava depois do texto inteiro, fora da tela,
              // e a caixa não rolava pelo controle.
              Center(
                child: _LocalPhoneQr(
                  server: DiagnosticPhoneServer(diagnostic: text),
                  localHint:
                      'Aponte a câmera do celular (mesma rede): '
                      'abre o diagnóstico completo pra copiar. '
                      'Sem câmera, digite o endereço com o código '
                      'de reserva.',
                  fallbackHint:
                      'Sem rede local pra abrir a página no '
                      'celular — confira o Wi-Fi/cabo da TV. O '
                      'texto completo está abaixo, rolável.',
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Texto exato que o celular recebe (role com as '
                'setas do controle):',
              ),
              const SizedBox(height: 8),
              Container(
                height: 200,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Scrollbar(
                  controller: scroll,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: scroll,
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      text,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Diagnóstico copiado.')),
              );
            }
          },
          icon: const Icon(Icons.copy_outlined, size: 18),
          label: const Text('Copiar'),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );
}

/// QR da TV: aponta pra página local temporária no celular
/// (relatório completo ou diagnóstico). Sem rede local, cai
/// pro QR de reserva quando existe (issue enxuta); sem
/// reserva, avisa em vez de mostrar QR que não resolve.
class _LocalPhoneQr extends StatefulWidget {
  const _LocalPhoneQr({
    required this.server,
    required this.localHint,
    required this.fallbackHint,
    this.fallbackUrl,
    this.size = 320,
  });

  final LocalPhonePageServer server;
  final String localHint;
  final String fallbackHint;
  final String? fallbackUrl;
  final double size;

  @override
  State<_LocalPhoneQr> createState() => _LocalPhoneQrState();
}

class _LocalPhoneQrState extends State<_LocalPhoneQr> {
  late final LocalPhonePageServer _server = widget.server;
  bool? _started;

  @override
  void initState() {
    super.initState();
    _server.start().then((ok) {
      if (mounted) setState(() => _started = ok);
    });
  }

  @override
  void dispose() {
    _server.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_started == null) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final local = _started! ? _server.url : null;
    final qrText = local ?? widget.fallbackUrl;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (qrText != null)
          QrTextView(text: qrText, size: widget.size)
        else
          SizedBox(
            width: widget.size,
            height: widget.size,
            child: const Center(
              child: Icon(Icons.wifi_off_outlined, size: 48),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          local != null ? widget.localHint : widget.fallbackHint,
          textAlign: TextAlign.center,
        ),
        if (local != null) ...[
          const SizedBox(height: 6),
          if (_server.shortCode != null)
            Text(
              'Código de reserva: ${_server.shortCode}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: 3,
              ),
            ),
          SelectableText(
            local,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ],
    );
  }
}
