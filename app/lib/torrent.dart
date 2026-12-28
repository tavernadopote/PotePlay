import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:b_encode_decode/b_encode_decode.dart';
import 'package:crypto/crypto.dart';
import 'package:dtorrent_task_v2/dtorrent_task_v2.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'disk_cache.dart';
import 'extensions.dart';
import 'settings.dart';

/// Torrent/P2P opcional (0.1.7).
///
/// Regras que este arquivo garante:
/// - Suporte nasce ligado, mas nenhum motor é residente:
///   resolver só é chamado no clique manual e a sessão
///   local é encerrada ao fechar/trocar a fonte.
/// - Só entra por escolha manual: Assistir automático,
///   fallback e próximo episódio nunca escolhem P2P.
/// - Nenhum conteúdo, extensão, tracker ou chave embutidos:
///   infoHash/trackers vêm da fonte da extensão que a pessoa
///   instalou; debrid usa a chave da própria pessoa.
/// - TV fraca nunca roda o motor local. Nela, P2P só via
///   debrid ou servidor na rede, que devolvem HTTP leve —
///   o mesmo HTTP que um Chromecast tocaria no futuro.
/// - Motor local: sessão temporária em cache, arquivo
///   escolhido só, servidor HTTP próprio em loopback com
///   token (nunca o servidor LAN sem autenticação do pacote),
///   limpeza ao fechar/trocar de fonte.

typedef TorrentProgress = void Function(String message);

class TorrentException implements Exception {
  const TorrentException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Foto viva do motor torrent local durante a reprodução.
/// Velocidades do pacote vêm em KiB/s. [fileProgress] é do
/// arquivo escolhido (0..1), não do torrent inteiro — num
/// torrent com vários episódios, a porcentagem do conjunto
/// enganaria quem está assistindo a um arquivo só.
class TorrentLiveStats {
  const TorrentLiveStats({
    required this.seeds,
    required this.peers,
    required this.downloadKiBps,
    required this.uploadKiBps,
    required this.fileProgress,
  });

  /// Peers conectados que já têm o arquivo inteiro.
  final int seeds;

  /// Todos os peers conectados agora (seeds incluídos).
  final int peers;
  final double downloadKiBps;
  final double uploadKiBps;
  final double fileProgress;

  String get label =>
      '$seeds ${seeds == 1 ? 'seed' : 'seeds'} · '
      '$peers ${peers == 1 ? 'peer' : 'peers'} · '
      '↓ ${formatTorrentSpeed(downloadKiBps)} · '
      '↑ ${formatTorrentSpeed(uploadKiBps)} · '
      '${(fileProgress.clamp(0, 1) * 100).round()}% do arquivo';
}

/// KiB/s do motor virando texto legível no HUD.
String formatTorrentSpeed(double kiBps) {
  if (!kiBps.isFinite || kiBps < 1) return '0 KB/s';
  if (kiBps < 1024) return '${kiBps.round()} KB/s';
  final mib = kiBps / 1024;
  if (mib < 1024) {
    return '${mib.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '')} MB/s';
  }
  final gib = mib / 1024;
  return '${gib.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '')} GB/s';
}

/// Relógio da espera P2P na tela (m:ss): sem ele, "Procurando
/// peers e metadados…" parado parece travado pra sempre e a
/// pessoa não sabe se já passou 10 s ou 4 min.
String formatTorrentElapsed(Duration elapsed) {
  final total = elapsed.inSeconds < 0 ? 0 : elapsed.inSeconds;
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
}

/// Quanto tempo sem NENHUM avanço (metadados parados, nenhuma
/// peça nova do começo, velocidade zero) antes de desistir e
/// descer pra próxima fonte — em vez de esperar o prazo cheio
/// da pasta Torrent/P2P olhando um spinner morto. Um quinto do
/// prazo, entre 30 s e 90 s: metadado/peça que vai andar anda
/// nos primeiros segundos; fonte que declarou 0 seeders ganha
/// a janela curta, porque provavelmente não vai sair do lugar
/// (declaração pode estar velha, por isso não corta na hora).
Duration torrentStallWindow(Duration deadline, {int? declaredSeeders}) {
  if (declaredSeeders == 0) return const Duration(seconds: 30);
  final fifth = deadline ~/ 5;
  if (fifth < const Duration(seconds: 30)) {
    return const Duration(seconds: 30);
  }
  if (fifth > const Duration(seconds: 90)) {
    return const Duration(seconds: 90);
  }
  return fifth;
}

/// Rótulo da espera dos metadados com diagnóstico: relógio,
/// progresso quando existe, seeders que a fonte declarou e
/// trackers que vieram com ela. Sem inventar peers conectados
/// — o baixador de metadados não expõe esse número.
String torrentMetadataLabel({
  required Duration elapsed,
  int? percent,
  int? declaredSeeders,
  required int trackers,
}) {
  final parts = <String>[
    if (percent != null && percent > 0)
      'Metadados do torrent… $percent%'
    else
      'Procurando peers e metadados…',
    formatTorrentElapsed(elapsed),
    if (declaredSeeders != null)
      declaredSeeders == 0
          ? 'fonte declarou 0 seeders'
          : 'fonte declarou $declaredSeeders '
                '${declaredSeeders == 1 ? 'seeder' : 'seeders'}',
    trackers == 0
        ? 'sem trackers (só DHT)'
        : '$trackers ${trackers == 1 ? 'tracker' : 'trackers'}',
  ];
  return parts.join(' · ');
}

/// Resultado de resolver uma fonte P2P num HTTP tocável.
/// [dispose] encerra a sessão local (motor/servidor
/// loopback/pasta temporária); debrid/servidor não têm o
/// que encerrar aqui.
class TorrentResolution {
  const TorrentResolution({
    required this.source,
    required this.label,
    this.dispose,
    this.liveStats,
  });

  /// Mesma fonte, agora com URL HTTP. Identidade P2P
  /// (infoHash/fileIdx/legenda) preservada.
  final StreamSource source;
  final String label;
  final Future<void> Function()? dispose;

  /// Seeds/peers/velocidade ao vivo — só o motor local tem
  /// esses números. Debrid/servidor devolvem HTTP pronto:
  /// inventar velocidade ali seria mentira, então fica null
  /// e o HUD mostra só o modo + seeders que a fonte declarou.
  final ValueListenable<TorrentLiveStats?>? liveStats;
}

/// Arquivo dentro do torrent, já normalizado dos formatos
/// de cada serviço/motor.
class TorrentFileChoice {
  const TorrentFileChoice({
    required this.index,
    required this.path,
    required this.size,
    this.id,
    this.link,
  });

  final int index;
  final String path;
  final int size;

  /// Id próprio do serviço (Real-Debrid/TorBox), quando há.
  final Object? id;

  /// Link ainda bloqueado do serviço (AllDebrid/Premiumize).
  final String? link;

  String get name => path.split(RegExp(r'[/\\]')).last;
}

const _videoExtensions = {
  'mkv',
  'mp4',
  'm4v',
  'avi',
  'mov',
  'webm',
  'wmv',
  'ts',
  'm2ts',
  'mpg',
  'mpeg',
  'flv',
  'ogv',
};

bool isVideoFileName(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 &&
      _videoExtensions.contains(name.substring(dot + 1).toLowerCase());
}

/// Trackers válidos da fonte (`tracker:<url>` do protocolo).
/// `dht:` é ignorado aqui: descoberta DHT é do motor/servidor,
/// não um endereço pra repassar. Teto de quantidade/tamanho
/// contra extensão hostil.
List<Uri> validatedTrackers(StreamSource source) {
  final out = <Uri>[];
  final seen = <String>{};
  for (final raw in source.trackerSources) {
    final value = raw.trim();
    if (!value.toLowerCase().startsWith('tracker:')) continue;
    final uri = Uri.tryParse(value.substring('tracker:'.length).trim());
    if (uri == null ||
        !{'udp', 'http', 'https', 'ws', 'wss'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        value.length > 500) {
      continue;
    }
    if (seen.add(uri.toString())) out.add(uri);
    if (out.length >= 20) break;
  }
  return out;
}

/// Magnet só com o que a fonte entregou: hash validado,
/// nome real do arquivo e trackers validados.
String buildMagnet(StreamSource source) {
  final hash = source.normalizedInfoHash;
  if (hash == null) {
    throw const TorrentException(
      'Esta fonte P2P veio com infoHash inválido — não dá pra usar.',
    );
  }
  final params = <String>['xt=urn:btih:$hash'];
  final filename = realVideoFilename(source);
  if (filename != null) params.add('dn=${Uri.encodeComponent(filename)}');
  for (final tracker in validatedTrackers(source)) {
    params.add('tr=${Uri.encodeComponent(tracker.toString())}');
  }
  return 'magnet:?${params.join('&')}';
}

/// Escolha do arquivo: fileIdx da extensão manda; depois
/// nome exato, fileMustInclude e, por fim, o maior vídeo
/// (regra do protocolo quando fileIdx não vem).
TorrentFileChoice chooseTorrentFile(
  List<TorrentFileChoice> files,
  StreamSource source,
) {
  if (files.isEmpty) {
    throw const TorrentException('O torrent não listou nenhum arquivo.');
  }
  final usable = files.where((f) => f.size > 0).toList();
  final pool = usable.isEmpty ? files : usable;
  final fileIdx = source.fileIdx;
  if (fileIdx != null) {
    for (final file in pool) {
      if (file.index == fileIdx) return file;
    }
  }
  final filename = realVideoFilename(source)?.toLowerCase();
  if (filename != null) {
    for (final file in pool) {
      if (file.name.toLowerCase() == filename) return file;
    }
  }
  final mustInclude = source.fileMustInclude;
  if (mustInclude != null && mustInclude.isNotEmpty) {
    final matcher = _safeFileMatcher(mustInclude);
    if (matcher != null) {
      final matches = pool.where((f) => matcher(f.path)).toList()
        ..sort((a, b) => b.size.compareTo(a.size));
      if (matches.isNotEmpty) return matches.first;
    }
  }
  final videos = pool.where((f) => isVideoFileName(f.name)).toList()
    ..sort((a, b) => b.size.compareTo(a.size));
  if (videos.isNotEmpty) return videos.first;
  return ([...pool]..sort((a, b) => b.size.compareTo(a.size))).first;
}

/// fileMustInclude é regex de extensão não confiável: padrão
/// complexo/perigoso vira busca literal simples, nunca regex
/// capaz de travar a TV em backtracking.
bool Function(String path)? _safeFileMatcher(String pattern) {
  final value = pattern.trim();
  if (value.isEmpty || value.length > 200) return null;
  final dangerous =
      value.contains(r'\1') ||
      value.contains('(?=') ||
      value.contains('(?!') ||
      value.contains('(?<') ||
      RegExp(r'\)[*+{]').hasMatch(value) ||
      RegExp(r'(\.\*){2,}').hasMatch(value);
  if (dangerous) {
    final needle = value.toLowerCase();
    return (path) => path.toLowerCase().contains(needle);
  }
  try {
    final regex = RegExp(value, caseSensitive: false);
    return (path) => path.length <= 1000 && regex.hasMatch(path);
  } catch (_) {
    final needle = value.toLowerCase();
    return (path) => path.toLowerCase().contains(needle);
  }
}

/// Caminho de arquivo de torrent seguro pra gravar em disco:
/// relativo, sem `..`, sem absoluto POSIX/Windows/drive, sem
/// segmento vazio ou NUL. Torrent hostil não escreve fora da
/// pasta temporária da sessão.
bool isSafeTorrentPath(String path) {
  final value = path.trim();
  if (value.isEmpty || value.length > 1000 || value.contains('\x00')) {
    return false;
  }
  if (value.startsWith('/') ||
      value.startsWith(r'\') ||
      RegExp(r'^[a-zA-Z]:').hasMatch(value)) {
    return false;
  }
  final segments = value.split(RegExp(r'[/\\]'));
  return segments.every(
    (segment) =>
        segment.isNotEmpty &&
        segment != '.' &&
        segment != '..' &&
        !segment.contains(':'),
  );
}

/// Endereço do servidor de streaming validado: HTTP(S) com
/// host, sem credencial/query/fragmento. Caminho base é
/// aceito (proxy reverso na rede da pessoa).
Uri? parseTorrentServerUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return null;
  if (!value.contains('://')) value = 'http://$value';
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  return uri.replace(path: path);
}

/// Resolve fonte P2P conforme a pasta Torrent/P2P.
/// [settings] é lido na hora da escolha manual; [client] e
/// [pollInterval] são injetáveis pra teste com mock.
class TorrentResolver {
  TorrentResolver({
    required this.settings,
    http.Client? client,
    this.pollInterval = const Duration(seconds: 3),
    this.requestTimeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client();

  final AppSettings settings;
  final Duration pollInterval;
  final Duration requestTimeout;
  final http.Client _client;

  Duration get _deadline => Duration(minutes: settings.torrentWaitMinutes);
  /// Null = Ilimitado valendo (aparelho forte ou avançado
  /// ligado); aparelho fraco sem avançado já vem com teto
  /// efetivo de 20 GB do settings.
  int? get _maxBytes {
    final gb = settings.effectiveTorrentMaxSizeGb;
    return gb == null ? null : gb * 1024 * 1024 * 1024;
  }

  Future<TorrentResolution> resolve(
    StreamSource source, {
    TorrentProgress? onProgress,
  }) async {
    if (!source.isP2p) {
      throw const TorrentException('Esta fonte não é P2P.');
    }
    final knownSize = source.sizeBytes;
    final maxBytes = _maxBytes;
    if (knownSize != null && maxBytes != null && knownSize > maxBytes) {
      throw TorrentException(
        'Arquivo de ${(knownSize / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB '
        'passa do teto de ${settings.effectiveTorrentMaxSizeGb} GB da pasta Torrent/P2P.',
      );
    }
    return switch (settings.torrentMode) {
      TorrentMode.off => throw const TorrentException(
        'Torrent/P2P desligado. Ligue em Configurações → Torrent/P2P.',
      ),
      TorrentMode.debrid => _resolveDebrid(source, onProgress),
      TorrentMode.server => _resolveServer(source, onProgress),
      TorrentMode.local => _resolveLocal(source, onProgress),
    };
  }

  void _checkChosenSize(TorrentFileChoice file) {
    final maxBytes = _maxBytes;
    if (maxBytes != null && file.size > maxBytes) {
      throw TorrentException(
        'Arquivo de ${(file.size / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB '
        'passa do teto de ${settings.effectiveTorrentMaxSizeGb} GB da pasta Torrent/P2P.',
      );
    }
  }

  StreamSource _httpSource(StreamSource source, String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const TorrentException(
        'O serviço devolveu um endereço de vídeo inválido.',
      );
    }
    // Headers da extensão não valem pro link gerado: fora,
    // pra não vazar token de um serviço pro outro.
    return StreamSource(
      addonId: source.addonId,
      addonName: source.addonName,
      addonLogo: source.addonLogo,
      name: source.name,
      title: source.title,
      description: source.description,
      filename: source.filename,
      url: url,
      infoHash: source.infoHash,
      fileIdx: source.fileIdx,
      seeders: source.seeders,
      sizeLabel: source.sizeLabel,
      videoSizeBytes: source.videoSizeBytes,
      videoHash: source.videoHash,
      fileMustInclude: source.fileMustInclude,
      bingeGroup: source.bingeGroup,
      trackerSources: source.trackerSources,
      externalSubtitles: source.externalSubtitles,
    );
  }

  // --- HTTP com teto e erro sem segredo -------------------

  Future<Object?> _requestJson(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    Object? body,
    bool form = false,
    bool allowEmpty = false,
    Duration? timeout,
  }) async {
    final request = http.Request(method, uri)
      ..headers.addAll({'User-Agent': 'PotePlay', ...headers});
    if (body is Map<String, String>) {
      request.bodyFields = body;
    } else if (body is String) {
      request.body = body;
      if (form) {
        request.headers['Content-Type'] = 'application/x-www-form-urlencoded';
      }
    } else if (body != null) {
      request.body = jsonEncode(body);
      request.headers['Content-Type'] = 'application/json';
    }
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(timeout ?? requestTimeout);
    } on TimeoutException {
      throw TorrentException(
        '${uri.host} demorou demais pra responder. Tenta de novo.',
      );
    } catch (_) {
      throw TorrentException(
        'Não consegui falar com ${uri.host}. Confere a rede e tenta de novo.',
      );
    }
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(
      timeout ?? requestTimeout,
    )) {
      bytes.addAll(chunk);
      if (bytes.length > 2 * 1024 * 1024) {
        throw TorrentException('${uri.host} devolveu resposta grande demais.');
      }
    }
    final text = utf8.decode(bytes, allowMalformed: true).trim();
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const TorrentException(
        'O serviço recusou a chave. Confere a chave na pasta Torrent/P2P '
        'e se a conta está ativa.',
      );
    }
    if (response.statusCode == 429) {
      throw TorrentException(
        '${uri.host} pediu pra esperar (limite de pedidos). '
        'Aguarda um pouco e tenta de novo.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TorrentException(
        '${uri.host} respondeu ${response.statusCode}. Tenta outra fonte.',
      );
    }
    if (text.isEmpty) {
      if (allowEmpty) return null;
      throw TorrentException('${uri.host} devolveu resposta vazia.');
    }
    try {
      return jsonDecode(text);
    } catch (_) {
      throw TorrentException('${uri.host} devolveu resposta inválida.');
    }
  }

  Map<String, dynamic> _asMap(Object? value) =>
      value is Map ? value.cast<String, dynamic>() : const {};

  List<dynamic> _asList(Object? value) => value is List ? value : const [];

  int _asInt(Object? value) =>
      value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? 0;

  Future<void> _waitTick(DateTime started, String timeoutMessage) async {
    if (DateTime.now().difference(started) > _deadline) {
      throw TorrentException(timeoutMessage);
    }
    await Future<void>.delayed(pollInterval);
  }

  // --- Debrid (chave do usuário, HTTP leve) ---------------

  Future<TorrentResolution> _resolveDebrid(
    StreamSource source,
    TorrentProgress? onProgress,
  ) {
    final key = settings.debridApiKey.trim();
    if (key.isEmpty) {
      throw const TorrentException(
        'Falta sua chave debrid em Configurações → Torrent/P2P.',
      );
    }
    final magnet = buildMagnet(source);
    return switch (settings.debridProvider) {
      DebridProvider.realDebrid => _realDebrid(source, magnet, key, onProgress),
      DebridProvider.allDebrid => _allDebrid(source, magnet, key, onProgress),
      DebridProvider.torBox => _torBox(source, magnet, key, onProgress),
      DebridProvider.premiumize => _premiumize(source, magnet, key, onProgress),
    };
  }

  Map<String, String> _bearer(String key) => {'Authorization': 'Bearer $key'};

  Future<TorrentResolution> _realDebrid(
    StreamSource source,
    String magnet,
    String key,
    TorrentProgress? onProgress,
  ) async {
    const base = 'https://api.real-debrid.com/rest/1.0';
    onProgress?.call('Enviando pro Real-Debrid…');
    final added = _asMap(
      await _requestJson(
        'POST',
        Uri.parse('$base/torrents/addMagnet'),
        headers: _bearer(key),
        body: {'magnet': magnet},
      ),
    );
    final id = '${added['id'] ?? ''}';
    if (id.isEmpty) {
      throw const TorrentException('Real-Debrid não aceitou o magnet.');
    }
    Future<void> cleanup() async {
      if (!settings.torrentRemoveFromDebrid) return;
      try {
        await _requestJson(
          'DELETE',
          Uri.parse('$base/torrents/delete/$id'),
          headers: _bearer(key),
          allowEmpty: true,
        );
      } catch (_) {}
    }

    try {
      final started = DateTime.now();
      TorrentFileChoice? chosen;
      var selected = false;
      while (true) {
        final info = _asMap(
          await _requestJson(
            'GET',
            Uri.parse('$base/torrents/info/$id'),
            headers: _bearer(key),
          ),
        );
        final status = '${info['status'] ?? ''}';
        if (status == 'error' ||
            status == 'magnet_error' ||
            status == 'virus' ||
            status == 'dead') {
          throw const TorrentException(
            'Real-Debrid não conseguiu baixar este torrent.',
          );
        }
        final files = [
          for (final (index, raw) in _asList(info['files']).indexed)
            if (raw is Map)
              TorrentFileChoice(
                index: index,
                path: '${raw['path'] ?? ''}',
                size: _asInt(raw['bytes']),
                id: raw['id'],
              ),
        ];
        if (!selected && files.isNotEmpty) {
          chosen = chooseTorrentFile(files, source);
          _checkChosenSize(chosen);
          onProgress?.call('Real-Debrid preparando o arquivo…');
          await _requestJson(
            'POST',
            Uri.parse('$base/torrents/selectFiles/$id'),
            headers: _bearer(key),
            body: {'files': '${chosen.id ?? chosen.index + 1}'},
            allowEmpty: true,
          );
          selected = true;
        }
        final links = _asList(info['links']);
        if (status == 'downloaded' && links.isNotEmpty) {
          onProgress?.call('Gerando link HTTP…');
          final unrestricted = _asMap(
            await _requestJson(
              'POST',
              Uri.parse('$base/unrestrict/link'),
              headers: _bearer(key),
              body: {'link': '${links.first}'},
            ),
          );
          final url = '${unrestricted['download'] ?? ''}';
          final resolution = TorrentResolution(
            source: _httpSource(source, url),
            label: 'Real-Debrid',
          );
          await cleanup();
          return resolution;
        }
        final progress = _asInt(info['progress']);
        onProgress?.call(
          progress > 0
              ? 'Real-Debrid baixando… $progress%'
              : 'Real-Debrid preparando…',
        );
        await _waitTick(
          started,
          'Real-Debrid demorou demais. O torrent pode estar sem seeders — '
          'tenta outra fonte ou aumenta a espera na pasta Torrent/P2P.',
        );
      }
    } catch (_) {
      await cleanup();
      rethrow;
    }
  }

  Future<TorrentResolution> _allDebrid(
    StreamSource source,
    String magnet,
    String key,
    TorrentProgress? onProgress,
  ) async {
    const base = 'https://api.alldebrid.com';
    onProgress?.call('Enviando pro AllDebrid…');
    final uploaded = _asMap(
      await _requestJson(
        'POST',
        Uri.parse('$base/v4/magnet/upload'),
        headers: _bearer(key),
        body: 'magnets[]=${Uri.encodeQueryComponent(magnet)}',
        form: true,
      ),
    );
    final magnets = _asList(_asMap(uploaded['data'])['magnets']);
    final first = magnets.isEmpty
        ? const <String, dynamic>{}
        : _asMap(magnets.first);
    if (first['error'] != null) {
      throw const TorrentException('AllDebrid não aceitou o magnet.');
    }
    final id = '${first['id'] ?? ''}';
    if (id.isEmpty) {
      throw const TorrentException('AllDebrid não aceitou o magnet.');
    }
    Future<void> cleanup() async {
      if (!settings.torrentRemoveFromDebrid) return;
      try {
        await _requestJson(
          'POST',
          Uri.parse('$base/v4/magnet/delete'),
          headers: _bearer(key),
          body: {'id': id},
          allowEmpty: true,
        );
      } catch (_) {}
    }

    try {
      final started = DateTime.now();
      var ready = first['ready'] == true;
      while (!ready) {
        final statusResponse = _asMap(
          await _requestJson(
            'POST',
            Uri.parse('$base/v4.1/magnet/status'),
            headers: _bearer(key),
            body: {'id': id},
          ),
        );
        final data = _asMap(statusResponse['data']);
        final rawMagnets = data['magnets'];
        final magnetStatus = rawMagnets is List
            ? (rawMagnets.isEmpty
                  ? const <String, dynamic>{}
                  : _asMap(rawMagnets.first))
            : _asMap(rawMagnets);
        final code = _asInt(magnetStatus['statusCode']);
        final label = '${magnetStatus['status'] ?? ''}'.toLowerCase();
        if (code >= 5 || label.contains('error')) {
          throw const TorrentException(
            'AllDebrid não conseguiu baixar este torrent.',
          );
        }
        ready = code == 4 || label.contains('ready');
        if (!ready) {
          onProgress?.call('AllDebrid baixando…');
          await _waitTick(
            started,
            'AllDebrid demorou demais. O torrent pode estar sem seeders — '
            'tenta outra fonte ou aumenta a espera na pasta Torrent/P2P.',
          );
        }
      }
      onProgress?.call('Gerando link HTTP…');
      final filesResponse = _asMap(
        await _requestJson(
          'POST',
          Uri.parse('$base/v4/magnet/files'),
          headers: _bearer(key),
          body: 'id[]=${Uri.encodeQueryComponent(id)}',
          form: true,
        ),
      );
      final fileMagnets = _asList(_asMap(filesResponse['data'])['magnets']);
      final files = <TorrentFileChoice>[];
      void collect(Object? node, String prefix) {
        for (final raw in _asList(node)) {
          final entry = _asMap(raw);
          final name = '${entry['n'] ?? entry['name'] ?? ''}';
          final path = prefix.isEmpty ? name : '$prefix/$name';
          final children = entry['e'] ?? entry['entries'] ?? entry['files'];
          if (children is List) {
            collect(children, path);
          } else if (name.isNotEmpty) {
            files.add(
              TorrentFileChoice(
                index: files.length,
                path: path,
                size: _asInt(entry['s'] ?? entry['size']),
                link: '${entry['l'] ?? entry['link'] ?? ''}',
              ),
            );
          }
        }
      }

      if (fileMagnets.isNotEmpty) {
        collect(_asMap(fileMagnets.first)['files'], '');
      }
      final chosen = chooseTorrentFile(files, source);
      _checkChosenSize(chosen);
      if (chosen.link == null || chosen.link!.isEmpty) {
        throw const TorrentException(
          'AllDebrid não entregou o link do arquivo.',
        );
      }
      final unlocked = _asMap(
        await _requestJson(
          'POST',
          Uri.parse('$base/v4/link/unlock'),
          headers: _bearer(key),
          body: {'link': chosen.link!},
        ),
      );
      final url = '${_asMap(unlocked['data'])['link'] ?? ''}';
      final resolution = TorrentResolution(
        source: _httpSource(source, url),
        label: 'AllDebrid',
      );
      await cleanup();
      return resolution;
    } catch (_) {
      await cleanup();
      rethrow;
    }
  }

  Future<TorrentResolution> _torBox(
    StreamSource source,
    String magnet,
    String key,
    TorrentProgress? onProgress,
  ) async {
    const base = 'https://api.torbox.app/v1/api';
    onProgress?.call('Enviando pro TorBox…');
    final created = _asMap(
      await _requestJson(
        'POST',
        Uri.parse('$base/torrents/createtorrent'),
        headers: _bearer(key),
        body: {
          'magnet': magnet,
          // 3 = não semear depois; 1 = automático da conta.
          'seed': settings.torrentRemoveFromDebrid ? '3' : '1',
          'allow_zip': 'false',
        },
      ),
    );
    if (created['success'] == false) {
      throw const TorrentException('TorBox não aceitou o magnet.');
    }
    final data = _asMap(created['data']);
    final id = '${data['torrent_id'] ?? data['id'] ?? ''}';
    if (id.isEmpty) {
      throw const TorrentException('TorBox não aceitou o magnet.');
    }
    Future<void> cleanup() async {
      if (!settings.torrentRemoveFromDebrid) return;
      try {
        await _requestJson(
          'POST',
          Uri.parse('$base/torrents/controltorrent'),
          headers: _bearer(key),
          body: {'torrent_id': int.tryParse(id) ?? id, 'operation': 'delete'},
          allowEmpty: true,
        );
      } catch (_) {}
    }

    try {
      final started = DateTime.now();
      while (true) {
        final list = _asMap(
          await _requestJson(
            'GET',
            Uri.parse('$base/torrents/mylist')
                .replace(queryParameters: {'id': id, 'bypass_cache': 'true'}),
            headers: _bearer(key),
          ),
        );
        final rawData = list['data'];
        final torrent = rawData is List
            ? (rawData.isEmpty
                  ? const <String, dynamic>{}
                  : _asMap(rawData.first))
            : _asMap(rawData);
        final state = '${torrent['download_state'] ?? ''}'.toLowerCase();
        if (state.contains('error') || state.contains('failed')) {
          throw const TorrentException(
            'TorBox não conseguiu baixar este torrent.',
          );
        }
        final finished =
            torrent['download_finished'] == true ||
            torrent['download_present'] == true ||
            state == 'completed' ||
            state == 'cached' ||
            state == 'uploading';
        final files = [
          for (final (index, raw) in _asList(torrent['files']).indexed)
            if (raw is Map)
              TorrentFileChoice(
                index: index,
                path: '${raw['name'] ?? raw['short_name'] ?? ''}',
                size: _asInt(raw['size']),
                id: raw['id'] ?? index,
              ),
        ];
        if (finished && files.isNotEmpty) {
          final chosen = chooseTorrentFile(files, source);
          _checkChosenSize(chosen);
          onProgress?.call('Gerando link HTTP…');
          // A chave vai só nesta chamada à API; o player
          // recebe o link CDN final, sem a chave na URL.
          final linkResponse = _asMap(
            await _requestJson(
              'GET',
              Uri.parse('$base/torrents/requestdl').replace(
                queryParameters: {
                  'token': key,
                  'torrent_id': id,
                  'file_id': '${chosen.id}',
                },
              ),
            ),
          );
          final url = '${linkResponse['data'] ?? ''}';
          final resolution = TorrentResolution(
            source: _httpSource(source, url),
            label: 'TorBox',
          );
          await cleanup();
          return resolution;
        }
        final progress = torrent['progress'];
        onProgress?.call(
          progress is num && progress > 0
              ? 'TorBox baixando… ${(progress * 100).round()}%'
              : 'TorBox preparando…',
        );
        await _waitTick(
          started,
          'TorBox demorou demais. O torrent pode estar sem seeders — '
          'tenta outra fonte ou aumenta a espera na pasta Torrent/P2P.',
        );
      }
    } catch (_) {
      await cleanup();
      rethrow;
    }
  }

  Future<TorrentResolution> _premiumize(
    StreamSource source,
    String magnet,
    String key,
    TorrentProgress? onProgress,
  ) async {
    const base = 'https://www.premiumize.me/api';
    onProgress?.call('Perguntando ao Premiumize…');
    // directdl resolve na hora quando já está em cache, sem
    // guardar nada na conta.
    try {
      final direct = _asMap(
        await _requestJson(
          'POST',
          Uri.parse('$base/transfer/directdl'),
          headers: _bearer(key),
          body: {'src': magnet},
        ),
      );
      final files = [
        for (final (index, raw) in _asList(direct['content']).indexed)
          if (raw is Map)
            TorrentFileChoice(
              index: index,
              path: '${raw['path'] ?? raw['name'] ?? ''}',
              size: _asInt(raw['size']),
              link: '${raw['stream_link'] ?? raw['link'] ?? ''}',
            ),
      ];
      if (direct['status'] == 'success' && files.isNotEmpty) {
        final chosen = chooseTorrentFile(files, source);
        _checkChosenSize(chosen);
        return TorrentResolution(
          source: _httpSource(source, chosen.link ?? ''),
          label: 'Premiumize',
        );
      }
    } on TorrentException catch (e) {
      if (e.message.contains('recusou a chave')) rethrow;
      // Sem cache: segue pra transferência normal.
    }

    onProgress?.call('Enviando pro Premiumize…');
    final created = _asMap(
      await _requestJson(
        'POST',
        Uri.parse('$base/transfer/create'),
        headers: _bearer(key),
        body: {'src': magnet},
      ),
    );
    final id = '${created['id'] ?? ''}';
    if (created['status'] != 'success' || id.isEmpty) {
      throw const TorrentException('Premiumize não aceitou o magnet.');
    }
    Future<void> cleanup() async {
      if (!settings.torrentRemoveFromDebrid) return;
      try {
        await _requestJson(
          'POST',
          Uri.parse('$base/transfer/delete'),
          headers: _bearer(key),
          body: {'id': id},
          allowEmpty: true,
        );
      } catch (_) {}
    }

    try {
      final started = DateTime.now();
      while (true) {
        final list = _asMap(
          await _requestJson(
            'GET',
            Uri.parse('$base/transfer/list'),
            headers: _bearer(key),
          ),
        );
        Map<String, dynamic>? transfer;
        for (final raw in _asList(list['transfers'])) {
          final entry = _asMap(raw);
          if ('${entry['id'] ?? ''}' == id) transfer = entry;
        }
        final status = '${transfer?['status'] ?? ''}';
        if (status == 'error') {
          throw const TorrentException(
            'Premiumize não conseguiu baixar este torrent.',
          );
        }
        if (status == 'finished' || status == 'seeding') {
          final files = <TorrentFileChoice>[];
          Future<void> collectFolder(String folderId, String prefix) async {
            final folder = _asMap(
              await _requestJson(
                'GET',
                Uri.parse('$base/folder/list')
                    .replace(queryParameters: {'id': folderId}),
                headers: _bearer(key),
              ),
            );
            for (final raw in _asList(folder['content'])) {
              final entry = _asMap(raw);
              final name = '${entry['name'] ?? ''}';
              final path = prefix.isEmpty ? name : '$prefix/$name';
              if (entry['type'] == 'folder') {
                await collectFolder('${entry['id'] ?? ''}', path);
              } else if (name.isNotEmpty) {
                files.add(
                  TorrentFileChoice(
                    index: files.length,
                    path: path,
                    size: _asInt(entry['size']),
                    link: '${entry['stream_link'] ?? entry['link'] ?? ''}',
                  ),
                );
              }
            }
          }

          final folderId = '${transfer?['folder_id'] ?? ''}';
          final fileId = '${transfer?['file_id'] ?? ''}';
          if (folderId.isNotEmpty) {
            await collectFolder(folderId, '');
          } else if (fileId.isNotEmpty) {
            final item = _asMap(
              await _requestJson(
                'GET',
                Uri.parse('$base/item/details')
                    .replace(queryParameters: {'id': fileId}),
                headers: _bearer(key),
              ),
            );
            files.add(
              TorrentFileChoice(
                index: 0,
                path: '${item['name'] ?? ''}',
                size: _asInt(item['size']),
                link: '${item['stream_link'] ?? item['link'] ?? ''}',
              ),
            );
          }
          final chosen = chooseTorrentFile(files, source);
          _checkChosenSize(chosen);
          final resolution = TorrentResolution(
            source: _httpSource(source, chosen.link ?? ''),
            label: 'Premiumize',
          );
          await cleanup();
          return resolution;
        }
        final progress = transfer?['progress'];
        onProgress?.call(
          progress is num && progress > 0
              ? 'Premiumize baixando… ${(progress * 100).round()}%'
              : 'Premiumize preparando…',
        );
        await _waitTick(
          started,
          'Premiumize demorou demais. O torrent pode estar sem seeders — '
          'tenta outra fonte ou aumenta a espera na pasta Torrent/P2P.',
        );
      }
    } catch (_) {
      await cleanup();
      rethrow;
    }
  }

  // --- Servidor de streaming na rede ----------------------
  //
  // Protocolo do servidor de streaming compatível com
  // Stremio (porta 11470): POST /{infoHash}/create com os
  // trackers da fonte, escolha do arquivo e GET
  // /{infoHash}/{fileIdx}/{filename} como HTTP comum com
  // Range. O aparelho forte roda o P2P; TV/Chromecast só
  // tocam o HTTP. Nenhum servidor vem embutido nem é
  // procurado sozinho: o endereço é o que a pessoa salvou.

  Future<TorrentResolution> _resolveServer(
    StreamSource source,
    TorrentProgress? onProgress,
  ) async {
    final base = parseTorrentServerUrl(settings.torrentServerUrl);
    if (base == null) {
      throw const TorrentException(
        'Endereço do servidor inválido na pasta Torrent/P2P. '
        'Exemplo: http://192.168.0.10:11470',
      );
    }
    final hash = source.normalizedInfoHash!;
    final trackers = validatedTrackers(source);
    onProgress?.call('Pedindo ao servidor na rede…');
    try {
      final created = _asMap(
        await _requestJson(
          'POST',
          base.replace(path: '${base.path}/$hash/create'),
          body: {
            'torrent': {'infoHash': hash},
            'peerSearch': {
              'sources': [
                for (final tracker in trackers) 'tracker:$tracker',
                for (final raw in source.trackerSources)
                  if (raw.trim().toLowerCase().startsWith('dht:')) raw.trim(),
              ],
              'min': 40,
              'max': 200,
            },
            if (source.fileIdx == null) 'guessFileIdx': <String, dynamic>{},
          },
          timeout: _deadline,
        ),
      );
      final files = [
        for (final (index, raw) in _asList(created['files']).indexed)
          if (raw is Map)
            TorrentFileChoice(
              index: _asInt(raw['idx'] ?? raw['index'] ?? index),
              path: '${raw['path'] ?? raw['name'] ?? ''}',
              size: _asInt(raw['length'] ?? raw['size']),
            ),
      ];
      if (files.isNotEmpty) {
        final chosen = chooseTorrentFile(files, source);
        _checkChosenSize(chosen);
        final url = base
            .replace(
              path:
                  '${base.path}/$hash/${chosen.index}/'
                  '${Uri.encodeComponent(chosen.name)}',
            )
            .toString();
        return TorrentResolution(
          source: _httpSource(source, url),
          label: 'Servidor na rede',
        );
      }
    } on TorrentException {
      if (source.fileIdx == null) rethrow;
      // Servidor antigo sem /create: URL direta com trackers.
    }
    final fileIdx = source.fileIdx;
    if (fileIdx == null) {
      throw const TorrentException(
        'O servidor não listou os arquivos deste torrent.',
      );
    }
    final url = base
        .replace(
          path: '${base.path}/$hash/$fileIdx',
          queryParameters: {
            if (trackers.isNotEmpty)
              'tr': trackers.map((t) => t.toString()).toList(),
          },
        )
        .toString();
    return TorrentResolution(
      source: _httpSource(source, url),
      label: 'Servidor na rede',
    );
  }

  // --- Motor local (só aparelho forte, nunca TV) ----------
  //
  // Aviso honesto, também mostrado na pasta de configurações:
  // P2P expõe o IP da pessoa a peers/trackers e envia
  // (upload) os pedaços já baixados enquanto assiste. O
  // pacote usado também tenta abrir porta no roteador
  // (UPnP/NAT-PMP), anuncia na rede local (LSD) e detecta o
  // IP externo num serviço de eco — por isso a primeira
  // escolha manual local pede confirmação explícita do
  // aviso, e o modo local nunca roda em TV.

  Future<TorrentResolution> _resolveLocal(
    StreamSource source,
    TorrentProgress? onProgress,
  ) async {
    if (AppSettings.deviceIsTv) {
      throw const TorrentException(
        'Motor torrent local não roda em TV fraca. Usa Debrid ou '
        'Servidor na rede na pasta Torrent/P2P — o trabalho pesado '
        'fica em outro aparelho e a TV só toca HTTP.',
      );
    }
    final hash = source.normalizedInfoHash!;
    final trackers = validatedTrackers(source);
    final cacheBase = await appCacheDirectory() ?? Directory.systemTemp;
    final sessionDir = Directory(
      '${cacheBase.path}/poteplay-torrent-'
      '${DateTime.now().microsecondsSinceEpoch}-'
      '${Random.secure().nextInt(1 << 30)}',
    );
    await sessionDir.create(recursive: true);
    MetadataDownloader? downloader;
    TorrentTask? task;
    HttpServer? server;
    Timer? statsTimer;
    final liveStats = ValueNotifier<TorrentLiveStats?>(null);
    var cleanedUp = false;
    Future<void> cleanup() async {
      if (cleanedUp) return;
      cleanedUp = true;
      statsTimer?.cancel();
      // liveStats não é descartado aqui: o HUD pode ainda
      // estar ouvindo neste frame ao trocar de fonte. Sem
      // timer ele nunca mais muda e é coletado com a sessão.
      try {
        await server?.close(force: true);
      } catch (_) {}
      try {
        await downloader?.stop();
      } catch (_) {}
      try {
        await task?.stop();
      } catch (_) {}
      try {
        if (await sessionDir.exists()) {
          await sessionDir.delete(recursive: true);
        }
      } catch (_) {}
    }

    // Prazo ÚNICO pra preparação inteira (metadados + ligar o
    // motor + começo do vídeo): antes cada etapa tinha o prazo
    // cheio da pasta, e uma fonte morta segurava a tela por até
    // 3× o configurado (15 min no padrão) sem dizer nada.
    final startedAt = DateTime.now();
    Duration remaining() {
      final left = _deadline - DateTime.now().difference(startedAt);
      return left.isNegative ? Duration.zero : left;
    }

    try {
      onProgress?.call(
        torrentMetadataLabel(
          elapsed: Duration.zero,
          declaredSeeders: source.seeders,
          trackers: trackers.length,
        ),
      );
      MetadataDownloader.setCacheDirectory('${sessionDir.path}/metadata');
      downloader = MetadataDownloader(hash, trackers: trackers);
      final metadata = await _downloadMetadata(
        downloader,
        hash,
        onProgress,
        source: source,
        trackers: trackers.length,
        startedAt: startedAt,
        remaining: remaining,
      );
      final model = _modelFromMetadata(metadata, hash, trackers);
      _validateLocalModel(model, source);
      final chosen = chooseTorrentFile([
        for (final (index, file) in model.files.indexed)
          if (!file.isPaddingFile && file.symlinkPath == null)
            TorrentFileChoice(index: index, path: file.path, size: file.length),
      ], source);
      _checkChosenSize(chosen);
      final free = await freeBytesForDirectory(sessionDir);
      const reserve = 512 * 1024 * 1024;
      if (free != null && chosen.size > free - reserve) {
        throw TorrentException(
          'Sem espaço temporário pra este arquivo '
          '(${(chosen.size / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB, '
          'livre ${(free / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB). '
          'Libera espaço ou usa Debrid/Servidor.',
        );
      }
      final bufferBytes = settings.effectiveTorrentLocalBufferMb * 1024 * 1024;
      task = TorrentTask.newTask(
        model,
        sessionDir.path,
        true,
        null,
        null,
        SequentialConfig(
          lookAheadSize: max(5, bufferBytes ~/ max(1, model.pieceLength)),
          criticalZoneSize: bufferBytes,
          adaptiveStrategy: true,
          minSpeedForSequential: 50 * 1024,
          autoDetectMoovAtom: true,
          seekLatencyTolerance: 2,
          enablePeerPriority: true,
          enableFastResumption: true,
        ),
      );
      onProgress?.call('Conectando aos peers…');
      await task.start().timeout(
        remaining(),
        onTimeout: () => throw TorrentException(
          'O motor local não ligou em '
          '${formatTorrentElapsed(DateTime.now().difference(startedAt))}. '
          'Tenta outra fonte.',
        ),
      );
      // Só o arquivo escolhido baixa; o resto é pulado.
      task.setFilePriorities({
        for (var i = 0; i < model.files.length; i++)
          i: i == chosen.index ? FilePriority.high : FilePriority.skip,
      });
      task.applySelectedFiles([chosen.index]);
      final fileManager = task.fileManager;
      if (fileManager == null || chosen.index >= fileManager.files.length) {
        throw const TorrentException('O motor local não abriu o arquivo.');
      }
      final downloadFile = fileManager.files[chosen.index];
      // Estatísticas vivas pro HUD: foto de 1 em 1 segundo,
      // só enquanto esta sessão local existe. O timer morre
      // no cleanup (trocar de fonte/fechar o player).
      TorrentLiveStats snapshot() => TorrentLiveStats(
        seeds: task!.seederNumber,
        peers: task.connectedPeersNumber,
        downloadKiBps: task.currentDownloadSpeed,
        uploadKiBps: task.uploadSpeed,
        fileProgress: downloadFile.downloadProgress / 100,
      );
      liveStats.value = snapshot();
      statsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!cleanedUp) liveStats.value = snapshot();
      });
      final token = _randomToken();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final activeTask = task;
      server.listen((request) {
        unawaited(
          serveTorrentRange(
            request,
            token: token,
            file: File(downloadFile.filePath),
            fileLength: chosen.size,
            fileOffset: downloadFile.offset,
            pieceLength: model.pieceLength,
            pieceAvailable: (piece) =>
                activeTask.fileManager?.localHave(piece) ?? false,
            onSeek: (byte) =>
                activeTask.setPlaybackPosition(downloadFile.offset + byte),
            pieceTimeout: _deadline,
          ).catchError((_) {}),
        );
      });
      // Espera o começo (ou o fim, pra MP4 com moov no fim)
      // ficar disponível antes de entregar pro player, com
      // progresso visível em vez de spinner mudo.
      await _waitInitialPieces(
        task,
        model,
        downloadFile.offset,
        chosen.size,
        bufferBytes,
        onProgress,
        source: source,
        startedAt: startedAt,
        remaining: remaining,
      );
      final url =
          'http://127.0.0.1:${server.port}/$token/'
          '${Uri.encodeComponent(chosen.name)}';
      return TorrentResolution(
        source: _httpSource(source, url),
        label: 'Torrent neste aparelho',
        dispose: cleanup,
        liveStats: liveStats,
      );
    } catch (_) {
      await cleanup();
      rethrow;
    } finally {
      MetadataDownloader.setCacheDirectory(null);
    }
  }

  Future<List<int>> _downloadMetadata(
    MetadataDownloader downloader,
    String hash,
    TorrentProgress? onProgress, {
    required StreamSource source,
    required int trackers,
    required DateTime startedAt,
    required Duration Function() remaining,
  }) async {
    final completer = Completer<List<int>>();
    var percent = 0;
    var lastAdvance = DateTime.now();
    final stall = torrentStallWindow(
      _deadline,
      declaredSeeders: source.seeders,
    );
    String label() => torrentMetadataLabel(
      elapsed: DateTime.now().difference(startedAt),
      percent: percent,
      declaredSeeders: source.seeders,
      trackers: trackers,
    );
    String diagnosis(String what) =>
        '$what em ${formatTorrentElapsed(DateTime.now().difference(startedAt))} '
        '(${percent > 0 ? 'metadados em $percent%' : 'nenhum metadado chegou'}'
        '${source.seeders != null ? ', fonte declarou ${source.seeders} seeders' : ''}'
        ', ${trackers == 0 ? 'sem trackers, só DHT' : '$trackers trackers'}). '
        'Provavelmente sem peers vivos — tenta outra fonte'
        '${source.seeders == 0 ? ' ou filtra Seeders 1+ nas Fontes' : ''}.';
    final listener = downloader.createListener();
    listener
      ..on<MetaDataDownloadProgress>((event) {
        final next = event.progress.round().clamp(0, 100);
        if (next > percent) {
          percent = next;
          lastAdvance = DateTime.now();
        }
        onProgress?.call(label());
      })
      ..on<MetaDataDownloadComplete>((event) {
        if (!completer.isCompleted) completer.complete(event.data);
      })
      ..on<MetaDataDownloadFailed>((event) {
        if (!completer.isCompleted) {
          completer.completeError(
            TorrentException(diagnosis('Não consegui os metadados')),
          );
        }
      });
    // Relógio de 1 em 1 segundo na tela + vigia de travamento:
    // progresso parado pela janela de stall desiste cedo e o
    // player desce pra próxima fonte, em vez de esperar o
    // prazo cheio olhando "Procurando peers…" congelado.
    final ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (completer.isCompleted) return;
      onProgress?.call(label());
      if (DateTime.now().difference(lastAdvance) > stall) {
        completer.completeError(
          TorrentException(
            diagnosis('Metadados parados, sem avanço'),
          ),
        );
      }
    });
    try {
      unawaited(downloader.startDownload());
      final data = await completer.future.timeout(
        remaining(),
        onTimeout: () =>
            throw TorrentException(diagnosis('Metadados demoraram demais')),
      );
      if (data.length > 16 * 1024 * 1024) {
        throw const TorrentException('Metadados do torrent grandes demais.');
      }
      if (sha1.convert(data).toString() != hash) {
        throw const TorrentException(
          'Metadados não batem com o infoHash da fonte — recusado.',
        );
      }
      return data;
    } finally {
      ticker.cancel();
      listener.dispose();
      try {
        await downloader.stop();
      } catch (_) {}
    }
  }

  TorrentModel _modelFromMetadata(
    List<int> metadata,
    String hash,
    List<Uri> trackers,
  ) {
    final decoded = decode(Uint8List.fromList(metadata));
    if (decoded is! Map) {
      throw const TorrentException('Metadados do torrent inválidos.');
    }
    final parsed = TorrentParser.parseFromMap({
      'info': decoded.cast<String, dynamic>(),
    });
    if (parsed.infoHash != hash) {
      throw const TorrentException(
        'Metadados não batem com o infoHash da fonte — recusado.',
      );
    }
    // Os trackers da fonte entram como announces: sem isso o
    // motor só teria DHT pra achar peers.
    return TorrentModel(
      name: parsed.name,
      files: parsed.files,
      infoHashBuffer: parsed.infoHashBuffer,
      pieceLength: parsed.pieceLength,
      pieces: parsed.pieces,
      announces: trackers,
      nodes: const [],
      length: parsed.length,
      version: parsed.version,
      metaVersion: parsed.metaVersion,
      fileTree: parsed.fileTree,
      pieceLayers: parsed.pieceLayers,
      rootHash: parsed.rootHash,
      infoDictBytes: parsed.infoDictBytes,
      rawData: parsed.rawData,
    );
  }

  void _validateLocalModel(TorrentModel model, StreamSource source) {
    if (model.files.isEmpty || model.files.length > 1000) {
      throw const TorrentException('Torrent com arquivos demais — recusado.');
    }
    if (model.pieceLength <= 0 || model.pieceLength > 64 * 1024 * 1024) {
      throw const TorrentException('Torrent com peças inválidas — recusado.');
    }
    final pieces = model.pieces?.length ?? 0;
    if (pieces <= 0 || pieces > 200000) {
      throw const TorrentException('Torrent grande demais pro motor local.');
    }
    for (final file in model.files) {
      if (!isSafeTorrentPath(file.path) || file.length < 0) {
        throw const TorrentException(
          'Torrent com caminho de arquivo perigoso — recusado.',
        );
      }
    }
    final rawInfo = _asMap(_asMap(model.rawData)['info']);
    if (rawInfo['private'] == 1) {
      throw const TorrentException(
        'Torrent privado: o motor local usa DHT e poderia expor a '
        'atividade fora do tracker. Usa Debrid ou Servidor pra este.',
      );
    }
  }

  Future<void> _waitInitialPieces(
    TorrentTask task,
    TorrentModel model,
    int fileOffset,
    int fileLength,
    int bufferBytes,
    TorrentProgress? onProgress, {
    required StreamSource source,
    required DateTime startedAt,
    required Duration Function() remaining,
  }) async {
    final headEnd = min(fileLength, max(1024 * 1024, bufferBytes ~/ 4));
    final firstPiece = fileOffset ~/ model.pieceLength;
    final lastPiece =
        (fileOffset + max(0, headEnd - 1)) ~/ model.pieceLength;
    int readyPieces() {
      var ready = 0;
      for (var piece = firstPiece; piece <= lastPiece; piece++) {
        if (task.fileManager?.localHave(piece) ?? false) ready++;
      }
      return ready;
    }

    final totalPieces = lastPiece - firstPiece + 1;
    var ready = readyPieces();
    var lastAdvance = DateTime.now();
    final stall = torrentStallWindow(
      _deadline,
      declaredSeeders: source.seeders,
    );
    while (ready < totalPieces) {
      final seeds = task.seederNumber;
      final peers = task.connectedPeersNumber;
      final speed = task.currentDownloadSpeed;
      final elapsed = DateTime.now().difference(startedAt);
      String diagnosis(String what) =>
          '$what em ${formatTorrentElapsed(elapsed)} '
          '($seeds ${seeds == 1 ? 'seed conectado' : 'seeds conectados'}, '
          '$peers ${peers == 1 ? 'peer' : 'peers'}, '
          'começo $ready de $totalPieces peças'
          '${source.seeders != null ? ', fonte declarou ${source.seeders} seeders' : ''}). '
          'Tenta outra fonte ou aumenta a espera na pasta Torrent/P2P.';
      if (remaining() <= Duration.zero) {
        throw TorrentException(
          diagnosis('Peers demoraram demais pra entregar o começo'),
        );
      }
      if (DateTime.now().difference(lastAdvance) > stall) {
        throw TorrentException(
          diagnosis('Começo do vídeo parado, sem peça nova'),
        );
      }
      onProgress?.call(
        'Baixando o começo… ${formatTorrentElapsed(elapsed)}'
        ' · $seeds ${seeds == 1 ? 'seed' : 'seeds'}'
        ' · $peers ${peers == 1 ? 'peer' : 'peers'}'
        '${speed >= 1 ? ' · ↓ ${formatTorrentSpeed(speed)}' : ''}',
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final next = readyPieces();
      // Peça nova OU velocidade viva zeram a vigia: download
      // lento mas andando não é fonte morta.
      if (next > ready || task.currentDownloadSpeed >= 1) {
        lastAdvance = DateTime.now();
      }
      ready = next;
    }
  }

  String _randomToken() {
    final random = Random.secure();
    return List.generate(
      32,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}

/// Servidor HTTP de Range do motor local: só loopback, porta
/// aleatória, token no caminho, um arquivo só. Nunca entrega
/// buraco do arquivo esparso como zero: espera a peça chegar.
/// Seek avisa o motor pra priorizar a nova posição.
Future<void> serveTorrentRange(
  HttpRequest request, {
  required String token,
  required File file,
  required int fileLength,
  required int fileOffset,
  required int pieceLength,
  required bool Function(int piece) pieceAvailable,
  required void Function(int byte) onSeek,
  Duration pieceTimeout = const Duration(minutes: 5),
}) async {
  final response = request.response;
  try {
    final segments = request.uri.pathSegments;
    if (segments.isEmpty || segments.first != token) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    if (request.method != 'GET' && request.method != 'HEAD') {
      response.statusCode = HttpStatus.methodNotAllowed;
      await response.close();
      return;
    }
    var start = 0;
    var end = fileLength - 1;
    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range != null) {
      final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range.trim());
      if (match == null) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes */$fileLength',
        );
        await response.close();
        return;
      }
      final first = match.group(1)!;
      final last = match.group(2)!;
      if (first.isEmpty && last.isEmpty) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        await response.close();
        return;
      }
      if (first.isEmpty) {
        final suffix = int.parse(last);
        start = max(0, fileLength - suffix);
      } else {
        start = int.parse(first);
        if (last.isNotEmpty) end = min(end, int.parse(last));
      }
      if (start > end || start >= fileLength) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes */$fileLength',
        );
        await response.close();
        return;
      }
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/$fileLength',
      );
    }
    response.headers
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.contentTypeHeader, 'video/mp4')
      ..contentLength = end - start + 1;
    if (request.method == 'HEAD') {
      await response.close();
      return;
    }
    onSeek(start);
    const chunkSize = 256 * 1024;
    var position = start;
    while (position <= end) {
      final chunkEnd = min(end, position + chunkSize - 1);
      final firstPiece = (fileOffset + position) ~/ pieceLength;
      final lastPiece = (fileOffset + chunkEnd) ~/ pieceLength;
      final waitStarted = DateTime.now();
      for (var piece = firstPiece; piece <= lastPiece; piece++) {
        while (!pieceAvailable(piece)) {
          if (DateTime.now().difference(waitStarted) > pieceTimeout) {
            throw const TorrentException('Peça do torrent demorou demais.');
          }
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
      final access = await file.open();
      try {
        await access.setPosition(position);
        final bytes = await access.read(chunkEnd - position + 1);
        if (bytes.isEmpty) break;
        response.add(bytes);
        await response.flush();
        position += bytes.length;
      } finally {
        await access.close();
      }
    }
    await response.close();
  } catch (_) {
    try {
      await response.close();
    } catch (_) {}
  }
}
