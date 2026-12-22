// Relatório de erro opt-in pro GitHub, sem token embutido:
// o app NUNCA envia nada sozinho. Com o consentimento ligado
// em Configurações → Sobre, a pessoa toca em "Relatar no
// GitHub", vê a prévia exata do texto e só então abre a issue
// pré-preenchida no navegador (ou lê o QR com o celular, na
// TV) e envia com a própria conta, podendo editar antes.
// Sem token no app = ninguém posta em nome de ninguém e um
// APK vazado não vira chave de spam no repositório.

import 'dart:convert';
import 'dart:io' show Platform, Process;

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, MethodChannel;
import 'package:material_ui/material_ui.dart';

import 'qr_text.dart';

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
                const Text(
                  'Na TV, aponta a câmera do celular pra abrir a '
                  'issue já preenchida com o resumo:',
                ),
                const SizedBox(height: 8),
                Center(child: QrTextView(text: qrUrl, size: 220)),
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
                content: QrTextView(text: qrUrl, size: 240),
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
