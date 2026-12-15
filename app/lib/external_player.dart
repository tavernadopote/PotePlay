import 'dart:io' show Platform, Process;

import 'package:flutter/services.dart' show MethodChannel;

import 'app_version.dart';
import 'extensions.dart';
import 'settings.dart';

/// Player externo (MPV/VLC do sistema ou player do aparelho).
///
/// Honestidade de desenho: embutir MPV/VLC dentro da janela do
/// Flutter no Linux não é viável de forma simples — o externo
/// abre em janela própria, com a fluidez madura dele. O interno
/// (libmpv embutido) continua sendo o padrão.

final _detectCache = <String, bool>{};

/// O executável existe neste sistema? (Linux/macOS via `which`.)
Future<bool> executableInstalled(String name) async {
  final cached = _detectCache[name];
  if (cached != null) return cached;
  var found = false;
  if (Platform.isLinux || Platform.isMacOS) {
    try {
      final r = await Process.run('which', [name]);
      found = r.exitCode == 0 && '${r.stdout}'.trim().isNotEmpty;
    } catch (_) {
      found = false;
    }
  }
  _detectCache[name] = found;
  return found;
}

/// Argumentos do MPV do sistema: URL, headers, posição inicial,
/// título e idiomas preferidos — tudo que ele aceita.
List<String> mpvArgs({
  required String url,
  required String title,
  Map<String, String> headers = const {},
  Duration? start,
  String? audioLang,
  String? subLang,
}) {
  final allHeaders = {'User-Agent': appUserAgent, ...headers};
  return [
    '--force-media-title=$title',
    if (start != null && start > Duration.zero)
      '--start=${start.inSeconds}',
    if (audioLang != null && audioLang.isNotEmpty) '--alang=$audioLang',
    if (subLang != null && subLang.isNotEmpty) '--slang=$subLang',
    '--http-header-fields=${allHeaders.entries.map((e) => '${e.key}: ${e.value}').join(',')}',
    url,
  ];
}

/// Argumentos do VLC: ele só aceita User-Agent e Referer como
/// headers HTTP — o resto a fonte pode recusar (limite dele).
List<String> vlcArgs({
  required String url,
  required String title,
  Map<String, String> headers = const {},
  Duration? start,
}) {
  final ua = headers['User-Agent'] ?? headers['user-agent'] ?? appUserAgent;
  final referer = headers['Referer'] ?? headers['referer'];
  return [
    '--meta-title=$title',
    if (start != null && start > Duration.zero)
      '--start-time=${start.inSeconds}',
    '--http-user-agent=$ua',
    if (referer != null) '--http-referrer=$referer',
    url,
  ];
}

/// Resultado de uma sessão no player externo.
class ExternalSession {
  const ExternalSession({required this.elapsed, this.error});
  final Duration elapsed;
  final String? error;
}

/// Abre a fonte no player externo escolhido e espera ele fechar
/// (no Android, só dispara o intent — não dá pra saber quando
/// volta, então elapsed é zero e quem chama não estima nada).
Future<ExternalSession> launchExternalPlayer({
  required PlayerEngine engine,
  required StreamSource source,
  required String title,
  Duration? start,
}) async {
  final url = source.url;
  if (url == null || url.isEmpty) {
    return const ExternalSession(
      elapsed: Duration.zero,
      error: 'Esta fonte não tem endereço de vídeo.',
    );
  }
  final sw = Stopwatch()..start();
  try {
    switch (engine) {
      case PlayerEngine.mpvSystem:
        if (!await executableInstalled('mpv')) {
          return const ExternalSession(
            elapsed: Duration.zero,
            error:
                'MPV do sistema não encontrado. Instale o mpv ou '
                'volte pro player interno em Configurações → Player.',
          );
        }
        final proc = await Process.start(
          'mpv',
          mpvArgs(
            url: url,
            title: title,
            headers: source.httpHeaders,
            start: start,
            audioLang: appSettings.audioLang,
            subLang: appSettings.subLang,
          ),
        );
        await proc.exitCode;
      case PlayerEngine.vlc:
        if (!await executableInstalled('vlc')) {
          return const ExternalSession(
            elapsed: Duration.zero,
            error:
                'VLC não encontrado. Instale o vlc ou volte pro '
                'player interno em Configurações → Player.',
          );
        }
        final proc = await Process.start(
          'vlc',
          vlcArgs(
            url: url,
            title: title,
            headers: source.httpHeaders,
            start: start,
          ),
        );
        await proc.exitCode;
      case PlayerEngine.device:
        if (!Platform.isAndroid) {
          return const ExternalSession(
            elapsed: Duration.zero,
            error:
                'Player do aparelho só existe no Android. No PC, '
                'use MPV/VLC do sistema ou o interno.',
          );
        }
        final ok = await const MethodChannel('poteplay/player')
            .invokeMethod<bool>('openExternal', {
              'url': url,
              'title': title,
              'positionMs': start?.inMilliseconds ?? 0,
              'headers': {
                'User-Agent': appUserAgent,
                ...source.httpHeaders,
              },
            });
        if (ok != true) {
          return const ExternalSession(
            elapsed: Duration.zero,
            error: 'Nenhum player do aparelho aceitou abrir o vídeo.',
          );
        }
        // Intent disparado: sem como medir o tempo lá fora.
        return const ExternalSession(elapsed: Duration.zero);
      case PlayerEngine.internal:
        return const ExternalSession(elapsed: Duration.zero);
    }
  } catch (e) {
    return ExternalSession(elapsed: sw.elapsed, error: '$e');
  }
  return ExternalSession(elapsed: sw.elapsed);
}
