import 'package:material_ui/material_ui.dart';

import 'settings.dart';

/// Popup central de contenção ao escolher torrent na mão
/// num aparelho fraco ou com RAM apertada (25/12/2026).
///
/// Mostra a RAM livre lida na hora, explica onde o trabalho
/// P2P acontece e nasce com foco em **Cancelar** — no
/// controle, OK distraído não inicia torrent; seta alcança
/// **Continuar**. Voltar do controle cancela (diálogo modal).
///
/// Quando o aviso de privacidade do motor local ainda está
/// pendente, quem chama passa [onDisableTorrent] e o popup
/// ganha **Desligar torrent** (28/12/2026): recusar uma vez
/// (Cancelar) não desliga nada — "agora não" não é "nunca" —
/// mas quem não quer torrent desliga ali mesmo, sem caçar
/// a configuração, e as fontes P2P somem da lista.
Future<bool> showTorrentWeakDevicePopup(
  BuildContext context, {
  required TorrentMode mode,
  required int freeRamMb,
  required int totalRamMb,
  bool blocked = false,
  String? extraReason,
  VoidCallback? onDisableTorrent,
}) async {
  final ram = freeRamMb > 0
      ? totalRamMb > 0
            ? 'RAM livre agora: $freeRamMb MB de $totalRamMb MB.'
            : 'RAM livre agora: $freeRamMb MB.'
      : 'RAM livre agora: sem leitura neste aparelho.';
  final where = switch (mode) {
    TorrentMode.off =>
      'Torrent/P2P está desligado neste perfil; nada é iniciado.',
    TorrentMode.local =>
      'O motor torrent roda neste aparelho enquanto a fonte '
          'toca: consome RAM, armazenamento temporário e envia '
          '(upload) os pedaços já baixados. Ele é encerrado ao '
          'fechar o player ou trocar de fonte — nada fica '
          'rodando em segundo plano.',
    TorrentMode.debrid =>
      'O trabalho torrent fica no serviço debrid e este '
          'aparelho só toca o vídeo HTTP. Mesmo assim, com pouca '
          'RAM livre o player pode engasgar.',
    TorrentMode.server =>
      'O trabalho torrent fica no servidor da rede e este '
          'aparelho só toca o vídeo HTTP. Mesmo assim, com pouca '
          'RAM livre o player pode engasgar.',
  };
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        blocked
            ? 'Fonte bloqueada neste aparelho'
            : 'Torrent em aparelho fraco',
      ),
      content: Text(
        [
          ram,
          where,
          if (extraReason != null && extraReason.trim().isNotEmpty)
            extraReason.trim(),
          if (!blocked)
            'Continuar é escolha sua; cancelar volta pras fontes '
                'sem iniciar nada.',
          if (onDisableTorrent != null)
            'Se não quiser torrent, Desligar torrent tira as '
                'fontes P2P da lista neste perfil — dá pra religar '
                'em Configurações → Torrent/P2P.',
        ].join('\n\n'),
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancelar'),
        ),
        if (onDisableTorrent != null)
          TextButton(
            onPressed: () {
              onDisableTorrent();
              Navigator.of(dialogContext).pop(false);
            },
            child: const Text('Desligar torrent'),
          ),
        if (!blocked)
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continuar'),
          ),
      ],
    ),
  );
  return ok ?? false;
}
