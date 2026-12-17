import 'dart:async';
import 'dart:convert';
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
/// Só o positivo é cacheado: negativo cacheado fazia instalar o
/// mpv com o app aberto continuar "não encontrado" até reiniciar.
Future<bool> executableInstalled(String name) async {
  if (_detectCache[name] == true) return true;
  var found = false;
  if (Platform.isLinux || Platform.isMacOS) {
    try {
      final r = await Process.run('which', [name]);
      found = r.exitCode == 0 && '${r.stdout}'.trim().isNotEmpty;
    } catch (_) {
      found = false;
    }
  }
  if (found) _detectCache[name] = true;
  return found;
}

/// Headers sem duplicar por caixa: 'User-Agent' do app e
/// 'user-agent' da fonte são o mesmo header — o da fonte vence
/// (é ela que sabe o que o servidor exige). Chave sai como a
/// fonte escreveu; valor sem quebra de linha.
Map<String, String> dedupeHeaders(Map<String, String> headers) {
  final byLower = <String, MapEntry<String, String>>{
    'user-agent': const MapEntry('User-Agent', appUserAgent),
  };
  for (final e in headers.entries) {
    final key = e.key.trim();
    final value = e.value.replaceAll(RegExp(r'[\r\n]'), ' ').trim();
    if (key.isEmpty || value.isEmpty) continue;
    byLower[key.toLowerCase()] = MapEntry(key, value);
  }
  return {for (final e in byLower.values) e.key: e.value};
}

String? _headerValue(Map<String, String> headers, String name) {
  for (final e in headers.entries) {
    if (e.key.toLowerCase() == name) return e.value;
  }
  return null;
}

/// Argumentos do MPV do sistema: URL, headers, posição inicial,
/// título, idiomas preferidos e legendas externas da fonte —
/// tudo que ele aceita.
List<String> mpvArgs({
  required String url,
  required String title,
  Map<String, String> headers = const {},
  Duration? start,
  String? audioLang,
  String? subLang,
  List<String> subFiles = const [],
}) {
  final allHeaders = dedupeHeaders(headers);
  // http-header-fields é lista separada por vírgula: vírgula (e
  // barra) dentro do valor precisa de escape, senão o mpv corta
  // o header no meio e o resto vira header inventado.
  String escape(String v) => v.replaceAll(r'\', r'\\').replaceAll(',', r'\,');
  return [
    '--force-media-title=$title',
    if (start != null && start > Duration.zero) '--start=${start.inSeconds}',
    if (audioLang != null && audioLang.isNotEmpty) '--alang=$audioLang',
    if (subLang != null && subLang.isNotEmpty) '--slang=$subLang',
    for (final sub in subFiles)
      if (sub.isNotEmpty) '--sub-file=$sub',
    '--http-header-fields=${allHeaders.entries.map((e) => '${e.key}: ${escape(e.value)}').join(',')}',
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
  final ua = _headerValue(headers, 'user-agent') ?? appUserAgent;
  final referer =
      _headerValue(headers, 'referer') ?? _headerValue(headers, 'referrer');
  return [
    '--meta-title=$title',
    if (start != null && start > Duration.zero)
      '--start-time=${start.inSeconds}',
    '--http-user-agent=$ua',
    if (referer != null) '--http-referrer=$referer',
    url,
  ];
}

/// Texto de erro sem token: corta a query de qualquer URL e
/// mascara pares chave=valor sensíveis (stderr do mpv e
/// ProcessException carregam a URL inteira da fonte).
String sanitizeExternalError(String text) {
  var out = text.replaceAllMapped(
    RegExp(r'(https?://[^\s?]+)\?[^\s]*'),
    (m) => '${m.group(1)}?…',
  );
  out = out.replaceAllMapped(
    RegExp(
      r'\b(token|jwt|sid|api[_-]?key|auth|password|secret)=[^\s&,;]+',
      caseSensitive: false,
    ),
    (m) => '${m.group(1)}=…',
  );
  return out;
}

/// Resultado de uma sessão no player externo.
class ExternalSession {
  const ExternalSession({required this.elapsed, this.error});
  final Duration elapsed;
  final String? error;
}

/// Roda o player externo drenando stdout/stderr: pipe não lido
/// enche (mpv/VLC são falantes) e o processo trava esperando
/// alguém ler — o vídeo congelava sem erro nenhum. Saída de
/// erro rápida (exit ≠ 0 em poucos segundos) é falha de
/// abertura e vira erro visível, não "assistiu 3 segundos";
/// sessão longa que fecha com código estranho é o usuário
/// encerrando, não erro.
Future<ExternalSession> _runExternal(
  String executable,
  List<String> args,
  String displayName,
) async {
  final sw = Stopwatch()..start();
  final proc = await Process.start(executable, args);
  final stderrTail = StringBuffer();
  final drained = Future.wait([
    proc.stdout.drain<void>().catchError((_) {}),
    proc.stderr
        .transform(utf8.decoder)
        .listen((chunk) {
          stderrTail.write(chunk);
          final text = stderrTail.toString();
          if (text.length > 2000) {
            stderrTail.clear();
            stderrTail.write(text.substring(text.length - 2000));
          }
        })
        .asFuture<void>()
        .catchError((_) {}),
  ]);
  final exitCode = await proc.exitCode;
  await drained;
  final elapsed = sw.elapsed;
  if (exitCode != 0 && elapsed < const Duration(seconds: 10)) {
    final detail = sanitizeExternalError(
      stderrTail.toString().trim().split('\n').last.trim(),
    );
    return ExternalSession(
      elapsed: elapsed,
      error:
          'O $displayName fechou com erro (código $exitCode) logo '
          'ao abrir.${detail.isEmpty ? '' : '\n$detail'}',
    );
  }
  return ExternalSession(elapsed: elapsed);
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
        return await _runExternal(
          'mpv',
          mpvArgs(
            url: url,
            title: title,
            headers: source.httpHeaders,
            start: start,
            audioLang: appSettings.audioLang,
            subLang: appSettings.subLang,
            subFiles: [for (final s in source.externalSubtitles) s.url],
          ),
          'MPV',
        );
      case PlayerEngine.vlc:
        if (!await executableInstalled('vlc')) {
          return const ExternalSession(
            elapsed: Duration.zero,
            error:
                'VLC não encontrado. Instale o vlc ou volte pro '
                'player interno em Configurações → Player.',
          );
        }
        return await _runExternal(
          'vlc',
          vlcArgs(
            url: url,
            title: title,
            headers: source.httpHeaders,
            start: start,
          ),
          'VLC',
        );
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
              'headers': dedupeHeaders(source.httpHeaders),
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
    return ExternalSession(
      elapsed: sw.elapsed,
      error: sanitizeExternalError('$e'),
    );
  }
}
