import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'profiles.dart';
import 'qr_text.dart';
import 'secure_transfer.dart';
import 'settings.dart';
import 'text_context_menu.dart';

/// Tela de transferência app↔app: um aparelho mostra o QR,
/// o outro escaneia dentro do PotePlay e conecta direto na
/// rede local. Confirmação nos dois lados, sessão de 5 min.
/// Retorna true só quando a importação foi concluída neste
/// aparelho (a primeira tela usa isso pra pular a configuração).
Future<bool> showSecureTransferDialog(
  BuildContext context, {
  required ProfileStore profileStore,
  required AppSettings settings,
  required Future<void> Function() onImported,
  SecureTransferLink? initialLink,
  bool startReceiving = false,
  bool firstSetup = false,
}) async {
  final imported = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _SecureTransferDialog(
      profileStore: profileStore,
      settings: settings,
      onImported: onImported,
      initialLink: initialLink,
      startReceiving: startReceiving,
      firstSetup: firstSetup,
    ),
  );
  return imported ?? false;
}

enum _Phase {
  choose,
  server,
  clientConfirm,
  waitingApproval,
  preview,
  done,
  error,
}

class _SecureTransferDialog extends StatefulWidget {
  const _SecureTransferDialog({
    required this.profileStore,
    required this.settings,
    required this.onImported,
    this.initialLink,
    this.startReceiving = false,
    this.firstSetup = false,
  });
  final ProfileStore profileStore;
  final AppSettings settings;
  final Future<void> Function() onImported;
  final SecureTransferLink? initialLink;
  final bool startReceiving;
  final bool firstSetup;

  @override
  State<_SecureTransferDialog> createState() => _SecureTransferDialogState();
}

class _SecureTransferDialogState extends State<_SecureTransferDialog> {
  _Phase _phase = _Phase.choose;
  SecureTransferServer? _server;
  SecureTransferLink? _link;
  String? _message;
  String? _payloadText;
  SecureTransferPreview? _preview;
  final _pasteController = TextEditingController();
  bool _busy = false;
  bool _imported = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialLink != null) {
      _link = widget.initialLink;
      _phase = _Phase.clientConfirm;
    } else if (widget.startReceiving) {
      // Primeira tela: já nasce recebendo, sem menu de direção.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startServer(false);
      });
    }
  }

  @override
  void dispose() {
    _server?.dispose();
    _pasteController.dispose();
    super.dispose();
  }

  Future<String> _buildPayloadText() async => jsonEncode(
    await buildSecureTransferPayload(
      profileStore: widget.profileStore,
      settings: widget.settings,
    ),
  );

  Future<void> _startServer(bool sending) async {
    setState(() => _busy = true);
    try {
      final server = SecureTransferServer(
        role: sending
            ? SecureTransferServerRole.sender
            : SecureTransferServerRole.receiver,
      );
      _server = server;
      server.addListener(_onServerChanged);
      if (!await server.start()) {
        throw const FormatException(
          'Não achei rede local neste aparelho. Confira o Wi-Fi.',
        );
      }
      if (sending) {
        server.payloadEnvelope = encryptSecureTransfer(
          await _buildPayloadText(),
          server.link!.key,
        );
      }
      if (mounted) {
        setState(() {
          _phase = _Phase.server;
          _busy = false;
        });
      }
    } catch (e) {
      _fail(_friendlyError(e));
    }
  }

  String _friendlyError(Object e) {
    if (e is SocketException || e is TimeoutException) {
      return 'Não consegui falar com o outro aparelho na rede local. '
          'Confira o mesmo Wi-Fi, a tela de pareamento aberta lá e, '
          'no PC, o firewall liberando o PotePlay na rede privada.';
    }
    return '$e'.replaceFirst('FormatException: ', '');
  }

  void _onServerChanged() {
    if (!mounted) return;
    final server = _server;
    if (server == null) return;
    if (server.state == SecureTransferState.done &&
        server.role == SecureTransferServerRole.receiver &&
        server.payloadEnvelope != null &&
        _phase != _Phase.preview) {
      try {
        _payloadText = decryptSecureTransfer(
          server.payloadEnvelope!,
          server.link!.key,
        );
        _preview = previewSecureTransfer(_payloadText!);
        setState(() => _phase = _Phase.preview);
      } catch (e) {
        _fail(_friendlyError(e));
      }
      return;
    }
    if (server.state == SecureTransferState.done &&
        server.role == SecureTransferServerRole.sender) {
      setState(() {
        _phase = _Phase.done;
        _message = 'Transferência entregue ao outro aparelho.';
      });
      return;
    }
    setState(() {});
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const _QrScannerPage()));
    if (!mounted || raw == null) return;
    final link = SecureTransferLink.tryParse(raw);
    if (link == null) {
      _fail('Esse QR não é de transferência do PotePlay.');
      return;
    }
    setState(() {
      _link = link;
      _phase = _Phase.clientConfirm;
      _message = null;
    });
  }

  void _paste() {
    final link = SecureTransferLink.tryParse(_pasteController.text);
    if (link == null) {
      _fail('Link inválido. Cole o link poteplay://transfer inteiro.');
      return;
    }
    setState(() {
      _link = link;
      _phase = _Phase.clientConfirm;
      _message = null;
    });
  }

  Future<void> _runClient() async {
    final link = _link!;
    final client = SecureTransferClient(link);
    setState(() {
      _busy = true;
      _phase = _Phase.waitingApproval;
      _message =
          'Aguardando confirmação no outro aparelho '
          '(código ${link.code})…';
    });
    try {
      await client.claim();
      final deadline = DateTime.now().add(secureTransferTimeout);
      while (true) {
        final state = await client.status();
        if (state == SecureTransferState.approved) break;
        if (state == SecureTransferState.denied ||
            state == SecureTransferState.expired ||
            DateTime.now().isAfter(deadline)) {
          throw const FormatException(
            'O outro aparelho recusou ou a sessão expirou.',
          );
        }
        await Future<void>.delayed(const Duration(seconds: 1));
        if (!mounted) return;
      }
      if (link.scannerSends) {
        final envelope = encryptSecureTransfer(
          await _buildPayloadText(),
          link.key,
        );
        await client.uploadEnvelope(envelope);
        if (mounted) {
          setState(() {
            _phase = _Phase.done;
            _message = 'Enviado. Confirme a importação no outro aparelho.';
            _busy = false;
          });
        }
      } else {
        final envelope = await client.fetchEnvelope();
        _payloadText = decryptSecureTransfer(envelope, link.key);
        _preview = previewSecureTransfer(_payloadText!);
        await client.ack();
        if (mounted) {
          setState(() {
            _phase = _Phase.preview;
            _busy = false;
          });
        }
      }
    } catch (e) {
      _fail(_friendlyError(e));
    }
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final report = await applySecureTransferPayload(
        _payloadText!,
        profileStore: widget.profileStore,
        settings: widget.settings,
      );
      await widget.onImported();
      _imported = true;
      if (mounted) {
        setState(() {
          _phase = _Phase.done;
          _message =
              '${report.summaryPtBr} '
              '${(_preview?.logins.isNotEmpty ?? false) ? 'Logins importados. ' : ''}'
              '${widget.firstSetup ? 'Configuração inicial pulada: já pode assistir.' : ''}';
          _busy = false;
        });
      }
    } catch (e) {
      _fail(_friendlyError(e));
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.error;
      _message = message.replaceFirst('FormatException: ', '');
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final server = _server;
    return AlertDialog(
      title: Text(
        widget.firstSetup
            ? 'Importar de outro aparelho'
            : 'Parear celular com TV',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: switch (_phase) {
            _Phase.choose => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'TV mostra o QR, celular escaneia dentro do '
                  'PotePlay. Perfis, configurações e logins cifrados '
                  'na mesma rede, código igual nos dois aparelhos e '
                  'confirmação/cancelamento dos dois lados. Sessão de '
                  '5 minutos, uso único, sem nuvem. Ao receber, sob '
                  'o QR também vai um endereço curto pra colar, no '
                  'computador, o arquivo de configuração exportado '
                  '(sem logins), com o mesmo código e expiração.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _startServer(true),
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('ENVIAR deste aparelho: mostrar QR'),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : () => _startServer(false),
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('RECEBER neste aparelho: mostrar QR'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _scan,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Escanear QR do outro aparelho'),
                ),
                const SizedBox(height: 16),
                TextField(
                  contextMenuBuilder: poteTextContextMenu(),
                  controller: _pasteController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Ou cole o link de transferência',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _busy ? null : _paste,
                  child: const Text('Usar link colado'),
                ),
              ],
            ),
            _Phase.server => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  server!.role == SecureTransferServerRole.sender
                      ? 'ENVIAR daqui para o outro aparelho. No '
                            'celular, escaneie este QR dentro do '
                            'PotePlay. Inclui logins — só libere pro '
                            'seu aparelho.'
                      : 'RECEBER aqui do outro aparelho. No celular '
                            'que tem seus perfis e logins, escaneie '
                            'este QR dentro do PotePlay: a conexão é '
                            'direta e automatizada.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                QrTextView(text: server.link!.encode(), size: 260),
                const SizedBox(height: 8),
                Text(
                  'Código de confirmação: ${server.link!.code}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (server.role == SecureTransferServerRole.receiver) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Sem o celular? No computador da mesma rede, '
                    'abra este endereço curto e cole o arquivo de '
                    'configuração exportado:',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    server.link!.manualAddress,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Digite lá o código acima. Expira em 5 minutos, '
                    'aceita uma vez, não leva logins e nada importa '
                    'antes de você confirmar aqui.',
                    textAlign: TextAlign.center,
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    server.link!.encode(),
                    style: const TextStyle(fontSize: 11),
                    maxLines: 3,
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 12),
                const SizedBox(height: 8),
                Text(
                  'Escutando em ${server.link!.hosts.map((h) => '$h:${server.link!.port}').join(', ')}. '
                  'Se o celular não conectar, confira o mesmo Wi-Fi '
                  'e libere o PotePlay no firewall/rede privada do PC.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                if (server.state == SecureTransferState.waiting)
                  const Text('Aguardando o outro aparelho escanear…'),
                if (server.state == SecureTransferState.claimed) ...[
                  Text(
                    server.manualClaim
                        ? 'Um computador colou o arquivo de '
                              'configuração exportado e digitou o '
                              'código ${server.link!.code}. Confira '
                              'se é o seu computador; cancelar não '
                              'importa nada.'
                        : server.role == SecureTransferServerRole.sender
                        ? 'O outro aparelho quer RECEBER daqui. '
                              'Confira se o código bate nos dois; '
                              'cancelar não envia nada.'
                        : 'O outro aparelho quer ENVIAR para cá. '
                              'Confira se o código bate nos dois; '
                              'cancelar não recebe nada.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton(
                        onPressed: server.deny,
                        child: const Text('Cancelar'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        autofocus: true,
                        onPressed: server.approve,
                        child: Text(
                          server.role == SecureTransferServerRole.sender
                              ? 'Liberar envio'
                              : 'Aceitar recebimento',
                        ),
                      ),
                    ],
                  ),
                ],
                if (server.state == SecureTransferState.approved)
                  const Text('Confirmado. Transferindo cifrado…'),
                if (server.state == SecureTransferState.expired)
                  const Text('Sessão expirada. Feche e comece de novo.'),
                if (server.state == SecureTransferState.denied)
                  const Text('Transferência recusada.'),
              ],
            ),
            _Phase.clientConfirm => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _link!.scannerSends
                      ? 'ENVIAR daqui: perfis, configurações e logins '
                            'deste aparelho para o aparelho do código '
                            '${_link!.code}?'
                      : 'RECEBER aqui: perfis, configurações e logins '
                            'do aparelho do código ${_link!.code}?',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Confira se o código é o mesmo nos dois aparelhos. '
                  'O outro lado também precisa confirmar.',
                ),
                const SizedBox(height: 16),
                FilledButton(
                  autofocus: true,
                  onPressed: _busy ? null : _runClient,
                  child: Text(_link!.scannerSends ? 'Enviar' : 'Receber'),
                ),
              ],
            ),
            _Phase.waitingApproval => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(_message ?? '', textAlign: TextAlign.center),
              ],
            ),
            _Phase.preview => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Pacote recebido e decifrado. Confira antes de '
                  'importar:',
                ),
                const SizedBox(height: 8),
                Text(_preview!.summaryPtBr),
                const SizedBox(height: 8),
                Text(
                  (_preview!.logins.isEmpty)
                      ? 'Arquivo exportado não leva logins. Perfil '
                            'de mesmo nome atualiza ajustes; nada é '
                            'apagado.'
                      : 'Perfil de mesmo nome atualiza ajustes e '
                            'login; nada é apagado.',
                ),
                const SizedBox(height: 16),
                FilledButton(
                  autofocus: true,
                  onPressed: _busy ? null : _import,
                  child: const Text('Importar agora'),
                ),
              ],
            ),
            _Phase.done || _Phase.error => Text(_message ?? ''),
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy && _phase == _Phase.waitingApproval
              ? null
              : () => Navigator.pop(context, _imported),
          child: Text(_phase == _Phase.done ? 'Fechar' : 'Cancelar'),
        ),
      ],
    );
  }
}

class _QrScannerPage extends StatefulWidget {
  const _QrScannerPage();
  @override
  State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return Scaffold(
        appBar: AppBar(title: const Text('Escanear QR')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Este aparelho não tem câmera de leitura aqui. '
              'Mostre o QR nele e escaneie com o celular, ou cole '
              'o link de transferência.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Escanear QR do PotePlay')),
      body: MobileScanner(
        controller: _controller,
        onDetect: (capture) {
          if (_done) return;
          for (final barcode in capture.barcodes) {
            final raw = barcode.rawValue;
            if (raw != null && SecureTransferLink.tryParse(raw) != null) {
              _done = true;
              Navigator.pop(context, raw);
              return;
            }
          }
        },
        errorBuilder: (context, error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Não deu pra abrir a câmera (${error.errorCode.name}). '
              'Confira a permissão de câmera ou cole o link.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
