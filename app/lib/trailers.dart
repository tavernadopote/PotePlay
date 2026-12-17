import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'extensions.dart';
import 'simkl.dart';

/// Resolve o stream tocável de um trailer do YouTube pra tocar
/// DENTRO do app (libmpv), sem abrir outro app/navegador
/// (Leandro, 16/12/2026).
///
/// O YouTube entrega vídeo e áudio em streams separados acima de
/// 360p: pegamos o melhor vídeo até 720p (leve pra TV fraca) +
/// o melhor áudio, e o player junta via `audio-file` do libmpv.
/// Se só houver o stream muxado (áudio+vídeo juntos, até 360p),
/// usa ele. Sem stream nenhum: null — quem chama avisa, sem
/// fingir que tocou.
///
/// Altura escolhida entre as disponíveis: a maior até 720p;
/// se TODAS passarem de 720p (trailer só em 1080p+), a menor
/// delas — tocar pesado é melhor que não tocar. Null sem
/// nenhuma altura válida.
int? pickTrailerHeight(List<int> heights) {
  final valid = heights.where((h) => h > 0).toList()..sort();
  if (valid.isEmpty) return null;
  final within = valid.where((h) => h <= 720).toList();
  return within.isNotEmpty ? within.last : valid.first;
}

/// Último erro de resolução (pra tela mostrar o motivo real em
/// vez de "não consegui" genérico).
String? lastTrailerError;

const _trailerHeaders = {
  'User-Agent':
      'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  'Referer': 'https://www.youtube.com/',
};

Future<StreamSource?> resolveTrailerSource(TrailerInfo trailer) async {
  final yt = YoutubeExplode();
  try {
    // O YouTube barra alguns clientes/IPs ("confirme que não é
    // robô"): tenta o padrão e clientes alternativos que
    // costumam passar (androidVr/androidSdkless) antes de desistir.
    StreamManifest? manifest;
    Object? lastError;
    for (final clients in <List<YoutubeApiClient>?>[
      null,
      [YoutubeApiClient.androidVr],
      [YoutubeApiClient.androidSdkless],
    ]) {
      try {
        manifest = await yt.videos.streamsClient
            .getManifest(trailer.youtubeId, ytClients: clients)
            .timeout(const Duration(seconds: 20));
        if (manifest.streams.isNotEmpty) break;
      } catch (e) {
        lastError = e;
      }
    }
    if (manifest == null) {
      lastTrailerError = '$lastError';
      return null;
    }
    lastTrailerError = null;
    final chosenHeight = pickTrailerHeight([
      for (final s in manifest.videoOnly) s.videoResolution.height,
    ]);
    final videos = chosenHeight == null
        ? const []
        : manifest.videoOnly
              .where((s) => s.videoResolution.height == chosenHeight)
              .toList();
    final audios = [...manifest.audioOnly]
      ..sort(
        (a, b) => a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond),
      );
    if (videos.isNotEmpty && audios.isNotEmpty) {
      // Na altura escolhida, prefere codec leve (AV1 pesa na TV
      // fraca/APU sem GPU; H.264/VP9 decodificam fácil).
      final video = videos.firstWhere(
        (v) => !v.videoCodec.startsWith('av01'),
        orElse: () => videos.last,
      );
      return StreamSource(
        addonId: 'youtube-trailer',
        addonName: 'YouTube',
        name: trailer.name,
        title: '${trailer.name} · ${video.qualityLabel}',
        url: video.url.toString(),
        audioUrl: audios.last.url.toString(),
        httpHeaders: _trailerHeaders,
      );
    }
    final muxedHeight = pickTrailerHeight([
      for (final s in manifest.muxed) s.videoResolution.height,
    ]);
    final muxed = muxedHeight == null
        ? const []
        : manifest.muxed
              .where((s) => s.videoResolution.height == muxedHeight)
              .toList();
    if (muxed.isNotEmpty) {
      final best = muxed.last;
      return StreamSource(
        addonId: 'youtube-trailer',
        addonName: 'YouTube',
        name: trailer.name,
        title: '${trailer.name} · ${best.qualityLabel}',
        url: best.url.toString(),
        httpHeaders: _trailerHeaders,
      );
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    yt.close();
  }
}
