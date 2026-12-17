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
Future<StreamSource?> resolveTrailerSource(TrailerInfo trailer) async {
  final yt = YoutubeExplode();
  try {
    final manifest = await yt.videos.streamsClient
        .getManifest(trailer.youtubeId)
        .timeout(const Duration(seconds: 20));
    final videos =
        manifest.videoOnly
            .where((s) => s.videoResolution.height <= 720)
            .toList()
          ..sort(
            (a, b) =>
                a.videoResolution.height.compareTo(b.videoResolution.height),
          );
    final audios = [...manifest.audioOnly]
      ..sort(
        (a, b) => a.bitrate.bitsPerSecond.compareTo(b.bitrate.bitsPerSecond),
      );
    if (videos.isNotEmpty && audios.isNotEmpty) {
      // Na maior altura, prefere codec leve (AV1 pesa na TV
      // fraca/APU sem GPU; H.264/VP9 decodificam fácil).
      final top = videos
          .where(
            (v) =>
                v.videoResolution.height == videos.last.videoResolution.height,
          )
          .toList();
      final video = top.firstWhere(
        (v) => !v.videoCodec.startsWith('av01'),
        orElse: () => top.last,
      );
      return StreamSource(
        addonId: 'youtube-trailer',
        addonName: 'YouTube',
        name: trailer.name,
        title: '${trailer.name} · ${video.qualityLabel}',
        url: video.url.toString(),
        audioUrl: audios.last.url.toString(),
      );
    }
    final muxed = [...manifest.muxed]
      ..sort(
        (a, b) => a.videoResolution.height.compareTo(b.videoResolution.height),
      );
    if (muxed.isNotEmpty) {
      final best = muxed.last;
      return StreamSource(
        addonId: 'youtube-trailer',
        addonName: 'YouTube',
        name: trailer.name,
        title: '${trailer.name} · ${best.qualityLabel}',
        url: best.url.toString(),
      );
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    yt.close();
  }
}
