import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, GZipCodec, Platform;

import 'package:flutter/services.dart' show MethodChannel;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_version.dart';
import 'extensions.dart';
import 'external_player.dart';
import 'player.dart';
import 'settings.dart';
import 'simkl.dart';

/// Canais ao vivo das listas do próprio usuário (M3U/M3U8).
/// O PotePlay não embute lista nenhuma: quem adiciona é o usuário,
/// por URL, arquivo local ou colando o conteúdo.

class Channel {
  const Channel({
    required this.name,
    required this.url,
    this.logo,
    this.group,
    this.tvgId,
    this.number,
    this.playlistId,
    this.cmd,
    this.streamId,
    this.httpHeaders = const {},
  });
  final String name;
  final String url;
  final String? logo;
  final String? group;
  final String? tvgId;

  /// Número da lista (tvg-chno) ou posição; editável pelo usuário.
  final int? number;

  /// Lista de origem e dados pra resolver a URL na hora de abrir
  /// (Stalker: [cmd] vira link via create_link; Xtream: [streamId]
  /// serve pro EPG curto).
  final String? playlistId;
  final String? cmd;
  final String? streamId;

  /// Headers que o canal exige (#EXTVLCOPT ou sufixo |Header=valor
  /// na URL, comuns em listas IPTV): User-Agent, Referer etc.
  final Map<String, String> httpHeaders;

  Channel withUrl(String newUrl) => Channel(
    name: name,
    url: newUrl,
    logo: logo,
    group: group,
    tvgId: tvgId,
    number: number,
    playlistId: playlistId,
    cmd: cmd,
    streamId: streamId,
    httpHeaders: httpHeaders,
  );

  Channel withPlaylistId(String id) => Channel(
    name: name,
    url: url,
    logo: logo,
    group: group,
    tvgId: tvgId,
    number: number,
    playlistId: id,
    cmd: cmd,
    streamId: streamId,
    httpHeaders: httpHeaders,
  );

  /// Identidade estável do canal: a URL NÃO serve — listas
  /// geradas (Pluto e afins) trocam o token da URL a cada
  /// atualização, e favorito/numeração sumiriam junto.
  String get key {
    // Id do canal no caminho da URL (Pluto: /channel/<id>/)
    // desambigua tvg-id repetido na mesma lista.
    final pathId = RegExp(r'/channel/([^/]+)/').firstMatch(url)?.group(1);
    // Uma identidade só, por prioridade: compor tudo quebra o
    // casamento quando a lista muda grupo/nome entre gerações.
    final id = (streamId != null && streamId!.isNotEmpty)
        ? 'stream:$streamId'
        : (cmd != null && cmd!.isNotEmpty)
        ? 'cmd:$cmd'
        : pathId != null
        ? 'path:$pathId'
        : (tvgId != null && tvgId!.isNotEmpty)
        ? 'id:$tvgId'
        : 'nome:${group ?? ''}|$name';
    return '${playlistId ?? ''}|$id';
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'url': url,
    if (logo != null) 'logo': logo,
    if (group != null) 'group': group,
    if (tvgId != null) 'tvgId': tvgId,
    if (number != null) 'number': number,
    if (playlistId != null) 'playlistId': playlistId,
    if (cmd != null) 'cmd': cmd,
    if (streamId != null) 'streamId': streamId,
    if (httpHeaders.isNotEmpty) 'httpHeaders': httpHeaders,
  };

  factory Channel.fromJson(Map<String, dynamic> j) => Channel(
    name: '${j['name'] ?? 'Canal'}',
    url: '${j['url']}',
    logo: j['logo']?.toString(),
    group: j['group']?.toString(),
    tvgId: j['tvgId']?.toString(),
    number: (j['number'] as num?)?.toInt(),
    playlistId: j['playlistId']?.toString(),
    cmd: j['cmd']?.toString(),
    streamId: j['streamId']?.toString(),
    httpHeaders: ((j['httpHeaders'] as Map?) ?? const {}).map(
      (k, v) => MapEntry('$k', '$v'),
    ),
  );
}

/// Esportes é categoria agregadora automática (além de Todos/
/// Favoritos): junta canais de esporte espalhados pelas pastas
/// da lista, reconhecidos pelo grupo ou pelo nome — a lista do
/// usuário nem sempre tem uma pasta "Esportes" arrumada.
bool channelLooksSports(Channel c) {
  String norm(String v) {
    const accents = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'é': 'e',
      'ê': 'e',
      'í': 'i',
      'ó': 'o',
      'ô': 'o',
      'õ': 'o',
      'ú': 'u',
      'ç': 'c',
    };
    final buf = StringBuffer(' ');
    for (final ch in v.toLowerCase().split('')) {
      final x = accents[ch] ?? ch;
      buf.write(RegExp(r'[a-z0-9]').hasMatch(x) ? x : ' ');
    }
    return '${buf.toString().replaceAll(RegExp(r'\s+'), ' ')} ';
  }

  final text = norm('${c.group ?? ''} ${c.name}');
  const words = [
    'esporte',
    'esportes',
    'sport',
    'sports',
    'futebol',
    'football',
    'soccer',
    'basquete',
    'basketball',
    'volei',
    'volleyball',
    'tenis',
    'tennis',
    'golfe',
    'golf',
    'corrida',
    'racing',
    'motorsport',
    'formula 1',
    'motogp',
    'moto gp',
    'ufc',
    'mma',
    'boxe',
    'boxing',
    'luta',
    'olimp',
    'olympic',
    'espn',
    'sportv',
    'premiere',
    'dazn',
    'bein',
    'nba',
    'nfl',
    'mlb',
    'nhl',
    'f1',
    'champions',
    'libertadores',
    'brasileirao',
  ];
  return words.any((w) => text.contains(' $w ') || text.contains(' $w'));
}

class ChannelPlaylist {
  const ChannelPlaylist({
    required this.id,
    required this.name,
    required this.channels,
    this.sourceUrl,
    this.kind = 'm3u',
    this.server,
    this.username,
    this.password,
    this.mac,
  });
  final String id;
  final String name;
  final List<Channel> channels;
  final String? sourceUrl;

  /// 'm3u' | 'xtream' | 'stalker'. Credenciais ficam SÓ no aparelho
  /// (shared_preferences local), nunca no Git nem em log.
  final String kind;
  final String? server;
  final String? username;
  final String? password;
  final String? mac;

  String get kindLabel => switch (kind) {
    'xtream' => 'Xtream',
    'stalker' => 'Stalker',
    _ => 'M3U',
  };

  /// Origem sem vazar credencial na tela.
  String get originLabel {
    if (kind == 'xtream') return '$kindLabel · ${server ?? ''}';
    if (kind == 'stalker') return '$kindLabel · ${server ?? ''}';
    return sourceUrl ?? kindLabel;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (sourceUrl != null) 'sourceUrl': sourceUrl,
    'kind': kind,
    if (server != null) 'server': server,
    if (username != null) 'username': username,
    if (password != null) 'password': password,
    if (mac != null) 'mac': mac,
    'channels': channels.map((c) => c.toJson()).toList(),
  };

  factory ChannelPlaylist.fromJson(Map<String, dynamic> j) => ChannelPlaylist(
    id: '${j['id']}',
    name: '${j['name'] ?? 'Lista'}',
    sourceUrl: j['sourceUrl']?.toString(),
    kind: '${j['kind'] ?? 'm3u'}',
    server: j['server']?.toString(),
    username: j['username']?.toString(),
    password: j['password']?.toString(),
    mac: j['mac']?.toString(),
    channels: ((j['channels'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Channel.fromJson(e.cast<String, dynamic>()))
        .toList(),
  );
}

/// URL de EPG declarada no cabeçalho da lista
/// (#EXTM3U x-tvg-url="..." / url-tvg / tvg-url): listas do
/// GitHub (Pluto e afins) já trazem o XMLTV ali — ignorar
/// isso deixava a grade vazia até o usuário colar na mão.
String? parseM3uEpgUrl(String body) {
  for (final raw in const LineSplitter().convert(body)) {
    final line = raw.trim();
    if (!line.startsWith('#EXTM3U')) continue;
    for (final m in RegExp(
      r"""([\w-]+)\s*=\s*"([^"]+)"|([\w-]+)\s*=\s*'([^']+)'""",
    ).allMatches(line)) {
      final key = (m.group(1) ?? m.group(3) ?? '').toLowerCase();
      if (key == 'x-tvg-url' || key == 'url-tvg' || key == 'tvg-url') {
        // Pode vir mais de uma separada por vírgula: a primeira.
        return (m.group(2) ?? m.group(4) ?? '').split(',').first.trim();
      }
    }
    return null;
  }
  return null;
}

/// Bytes do EPG -> texto: XMLTV do GitHub costuma vir
/// .xml.gz; decodificar gzip como UTF-8 gerava lixo e grade
/// vazia sem erro nenhum. Detecta pela assinatura 1f 8b.
String decodeEpgBytes(List<int> bytes) {
  final gzipped =
      bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;
  final raw = gzipped ? GZipCodec().decode(bytes) : bytes;
  return utf8.decode(raw, allowMalformed: true);
}

/// Validade do token embutido na URL do canal (listas geradas
/// tipo Pluto: `...master.m3u8?...&jwt=...`, JWT com `exp` de
/// ~24 h). Sem token ou sem `exp` legível: null (não dá pra
/// saber — quem decide é a tentativa de tocar).
DateTime? channelTokenExpiry(String url) {
  final jwt = Uri.tryParse(url)?.queryParameters['jwt'];
  if (jwt == null) return null;
  final parts = jwt.split('.');
  if (parts.length < 2) return null;
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final exp = (jsonDecode(payload) as Map)['exp'];
    if (exp is num) {
      return DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
    }
  } catch (_) {}
  return null;
}

/// Token vencido ou vencendo (margem de 2 min): tocar assim é
/// 401 na certa — a lista precisa ser rebuscada antes.
bool channelTokenExpired(String url, {DateTime? now}) {
  final expiry = channelTokenExpiry(url);
  if (expiry == null) return false;
  return expiry.isBefore(
    (now ?? DateTime.now()).add(const Duration(minutes: 2)),
  );
}

/// Parse M3U/M3U8: #EXTINF com tvg-id, tvg-logo, group-title,
/// tvg-chno; nome depois da vírgula; URL na linha seguinte.
List<Channel> parseM3u(String body) {
  final channels = <Channel>[];
  Map<String, String> attrs = {};
  var headers = <String, String>{};
  var name = '';
  for (final raw in const LineSplitter().convert(body)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF')) {
      attrs = {
        for (final m in RegExp(r'([\w-]+)="([^"]*)"').allMatches(line))
          m.group(1)!.toLowerCase(): m.group(2)!,
      };
      final comma = line.lastIndexOf(',');
      name = comma >= 0 ? line.substring(comma + 1).trim() : '';
      if (name.isEmpty) name = attrs['tvg-name'] ?? 'Canal';
    } else if (line.startsWith('#EXTVLCOPT:')) {
      // #EXTVLCOPT:http-user-agent=... / http-referrer=...
      final opt = line.substring('#EXTVLCOPT:'.length);
      final eq = opt.indexOf('=');
      if (eq > 0) {
        final key = opt.substring(0, eq).trim().toLowerCase();
        final value = opt.substring(eq + 1).trim();
        if (key == 'http-user-agent') headers['User-Agent'] = value;
        if (key == 'http-referrer' || key == 'http-referer') {
          headers['Referer'] = value;
        }
      }
      continue;
    } else if (line.startsWith('#')) {
      continue;
    } else {
      // Sufixo comum em listas IPTV: url|User-Agent=...&Referer=...
      var url = line;
      final pipe = line.indexOf('|');
      if (pipe > 0) {
        url = line.substring(0, pipe);
        for (final part in line.substring(pipe + 1).split('&')) {
          final eq = part.indexOf('=');
          if (eq > 0) {
            headers[part.substring(0, eq).trim()] = Uri.decodeComponent(
              part.substring(eq + 1).trim(),
            );
          }
        }
      }
      channels.add(
        Channel(
          name: name.isEmpty ? 'Canal ${channels.length + 1}' : name,
          url: url,
          logo: attrs['tvg-logo'],
          group: attrs['group-title'],
          tvgId: attrs['tvg-id'],
          number: int.tryParse(
            attrs['tvg-chno'] ?? attrs['channel-number'] ?? '',
          ),
          httpHeaders: headers,
        ),
      );
      attrs = {};
      headers = {};
      name = '';
    }
  }
  return channels;
}

class EpgProgramme {
  const EpgProgramme({
    required this.channelId,
    required this.start,
    required this.stop,
    required this.title,
  });
  final String channelId;
  final DateTime start;
  final DateTime stop;
  final String title;
}

/// EPG XMLTV opcional (URL do usuário). Parse enxuto por regex —
/// sem dependência de XML, pensando na TV de 1 GB.
class Epg {
  const Epg(this.byChannel);
  final Map<String, List<EpgProgramme>> byChannel;

  static DateTime? _date(String raw) {
    // 20261214203000 -0300
    final m = RegExp(
      r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})\s*([+-]\d{4})?',
    ).firstMatch(raw.trim());
    if (m == null) return null;
    var dt = DateTime.utc(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6)!),
    );
    final tz = m.group(7);
    if (tz != null) {
      final sign = tz.startsWith('-') ? -1 : 1;
      final off = Duration(
        hours: int.parse(tz.substring(1, 3)),
        minutes: int.parse(tz.substring(3, 5)),
      );
      dt = dt.subtract(off * sign);
    }
    return dt.toLocal();
  }

  static String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .trim();

  /// Chave de casamento sem acento/caixa/pontuação:
  /// "Pluto TV Ação!" casa com "pluto tv acao".
  static String matchKey(String s) {
    const accents = {
      'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
      'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
      'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c', 'ñ': 'n',
    };
    final lower = s.toLowerCase();
    final buf = StringBuffer();
    for (final ch in lower.split('')) {
      final c = accents[ch] ?? ch;
      if (RegExp(r'[a-z0-9]').hasMatch(c)) buf.write(c);
    }
    return buf.toString();
  }

  factory Epg.parse(String xml) {
    final byChannel = <String, List<EpgProgramme>>{};
    // Nome de exibição -> id, pra casar com tvg-id ou nome do canal.
    final aliases = <String, String>{};
    for (final m in RegExp(
      r"""<channel\s+id=(?:"([^"]+)"|'([^']+)')[^>]*>(.*?)</channel>""",
      dotAll: true,
    ).allMatches(xml)) {
      final id = (m.group(1) ?? m.group(2))!;
      aliases[id.toLowerCase()] = id;
      aliases[matchKey(id)] = id;
      for (final d in RegExp(
        r'<display-name[^>]*>([^<]*)</display-name>',
      ).allMatches(m.group(3)!)) {
        final name = _unescape(d.group(1)!);
        aliases[name.toLowerCase()] = id;
        aliases[matchKey(name)] = id;
      }
    }
    for (final m in RegExp(
      r'<programme\s+([^>]*)>(.*?)</programme>',
      dotAll: true,
    ).allMatches(xml)) {
      final attrs = {
        for (final a in RegExp(r'(\w+)="([^"]*)"').allMatches(m.group(1)!))
          a.group(1)!: a.group(2)!,
      };
      final start = _date(attrs['start'] ?? '');
      final stop = _date(attrs['stop'] ?? '');
      final channel = attrs['channel'];
      if (start == null || stop == null || channel == null) continue;
      final titleMatch = RegExp(
        r'<title[^>]*>(?:<!\[CDATA\[(.*?)\]\]>|([^<]*))</title>',
        dotAll: true,
      ).firstMatch(m.group(2)!);
      final title = titleMatch?.group(1) ?? titleMatch?.group(2);
      byChannel
          .putIfAbsent(channel, () => [])
          .add(
            EpgProgramme(
              channelId: channel,
              start: start,
              stop: stop,
              title: _unescape(title ?? ''),
            ),
          );
    }
    // Apelidos viram chaves apontando pra mesma lista.
    for (final e in aliases.entries) {
      final list = byChannel[e.value];
      if (list != null) byChannel.putIfAbsent(e.key, () => list);
    }
    for (final list in byChannel.values) {
      list.sort((a, b) => a.start.compareTo(b.start));
    }
    return Epg(byChannel);
  }

  List<EpgProgramme>? _listFor(Channel channel) =>
      byChannel[channel.tvgId] ??
      byChannel[channel.tvgId?.toLowerCase()] ??
      byChannel[channel.name.toLowerCase()] ??
      byChannel[matchKey(channel.tvgId ?? '')] ??
      byChannel[matchKey(channel.name)];

  /// Grade do canal de agora em diante (coluna de horários).
  List<EpgProgramme> programmesFor(Channel channel, {int limit = 30}) {
    final list = _listFor(channel);
    if (list == null) return const [];
    final now = DateTime.now();
    return [
      for (final p in list)
        if (p.stop.isAfter(now)) p,
    ].take(limit).toList();
  }

  /// Agora e a seguir de um canal (casa por tvg-id ou nome).
  ({EpgProgramme? now, EpgProgramme? next}) nowNext(Channel channel) {
    final list = _listFor(channel);
    if (list == null) return (now: null, next: null);
    final now = DateTime.now();
    EpgProgramme? current;
    EpgProgramme? next;
    for (final p in list) {
      if (!now.isBefore(p.start) && now.isBefore(p.stop)) current = p;
      if (p.start.isAfter(now)) {
        next = p;
        break;
      }
    }
    return (now: current, next: next);
  }
}

/// Listas, favoritos, numeração editável e EPG — tudo local/global.
class ChannelStore extends ChangeNotifier {
  ChannelStore([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;
  final List<ChannelPlaylist> playlists = [];
  final Set<String> favorites = {};
  final Map<String, int> customNumbers = {};
  String epgUrl = '';
  Epg? epg;

  List<Channel> get allChannels => [for (final p in playlists) ...p.channels];

  int numberOf(Channel c, int index) =>
      customNumbers[c.key] ?? c.number ?? index + 1;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    playlists.clear();
    try {
      final raw = prefs.getString('channel_playlists_v1');
      if (raw != null && raw.isNotEmpty) {
        for (final e in jsonDecode(raw) as List) {
          playlists.add(
            ChannelPlaylist.fromJson((e as Map).cast<String, dynamic>()),
          );
        }
      }
    } catch (_) {}
    // Canal salvo antigo pode não ter playlistId: amarra na
    // lista dona (a chave estável depende disso).
    for (var i = 0; i < playlists.length; i++) {
      final p = playlists[i];
      if (p.channels.any((c) => c.playlistId == null)) {
        playlists[i] = ChannelPlaylist(
          id: p.id,
          name: p.name,
          channels: [for (final c in p.channels) c.withPlaylistId(p.id)],
          sourceUrl: p.sourceUrl,
          kind: p.kind,
          server: p.server,
          username: p.username,
          password: p.password,
          mac: p.mac,
        );
      }
    }
    // Favoritos/numeração antigos eram chaveados pela URL:
    // migra pra chave estável casando pela URL salva.
    final byOldKey = {for (final c in allChannels) c.url: c.key};
    favorites
      ..clear()
      ..addAll(
        (prefs.getStringList('channel_favorites') ?? const []).map(
          (k) => byOldKey[k] ?? k,
        ),
      );
    customNumbers.clear();
    try {
      final raw = prefs.getString('channel_numbers');
      if (raw != null) {
        (jsonDecode(raw) as Map).forEach(
          (k, v) =>
              customNumbers[byOldKey['$k'] ?? '$k'] = (v as num).toInt(),
        );
      }
    } catch (_) {}
    epgUrl = prefs.getString('epg_url') ?? '';
    notifyListeners();
    if (epgUrl.isNotEmpty) unawaited(refreshEpg());
    // Lista M3U por URL é rebuscada sozinha: o token dentro
    // da URL de cada canal (Pluto e afins) vence em ~24 h e a
    // cópia salva vira 401 — o Arvio abre porque busca de
    // novo. Falha mantém a cópia salva, sem erro na tela.
    unawaited(_refreshUrlPlaylists());
  }

  Future<void> _refreshUrlPlaylists() async {
    for (final p in List.of(playlists)) {
      if (p.kind != 'm3u' || (p.sourceUrl ?? '').isEmpty) continue;
      try {
        await refreshPlaylist(p);
      } catch (_) {}
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'channel_playlists_v1',
      jsonEncode(playlists.map((p) => p.toJson()).toList()),
    );
    await prefs.setStringList('channel_favorites', favorites.toList());
    await prefs.setString('channel_numbers', jsonEncode(customNumbers));
    await prefs.setString('epg_url', epgUrl);
    notifyListeners();
  }

  Future<ChannelPlaylist> _add(String name, String body, String? url) async {
    final channels = parseM3u(body);
    if (channels.isEmpty) {
      throw const FormatException(
        'Nenhum canal encontrado — isso parece uma lista M3U?',
      );
    }
    final id = 'pl${DateTime.now().millisecondsSinceEpoch}';
    final playlist = ChannelPlaylist(
      id: id,
      name: name.trim().isEmpty ? 'Minha lista' : name.trim(),
      channels: [for (final c in channels) c.withPlaylistId(id)],
      sourceUrl: url,
    );
    playlists.add(playlist);
    // EPG declarado na lista entra sozinho se o usuário ainda
    // não configurou um (o dele sempre vence).
    final declared = parseM3uEpgUrl(body);
    if (epgUrl.isEmpty && declared != null && declared.isNotEmpty) {
      epgUrl = declared;
      unawaited(refreshEpg().catchError((_) {}));
    }
    await _save();
    return playlist;
  }

  Future<ChannelPlaylist> addFromUrl(String name, String rawUrl) async {
    var url = rawUrl.trim();
    if (!url.contains('://')) url = 'https://$url';
    final res = await _client
        .get(Uri.parse(url), headers: {'User-Agent': appUserAgent})
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('A lista respondeu ${res.statusCode}.');
    }
    return _add(name, utf8.decode(res.bodyBytes, allowMalformed: true), url);
  }

  Future<ChannelPlaylist> addFromFile(String name, String path) async {
    final body = await File(path.trim()).readAsString();
    return _add(name, body, null);
  }

  Future<ChannelPlaylist> addFromText(String name, String body) =>
      _add(name, body, null);

  Future<void> removePlaylist(ChannelPlaylist playlist) async {
    playlists.remove(playlist);
    await _save();
  }

  Future<void> renamePlaylist(ChannelPlaylist playlist, String name) async {
    final i = playlists.indexOf(playlist);
    if (i < 0 || name.trim().isEmpty) return;
    playlists[i] = ChannelPlaylist(
      id: playlist.id,
      name: name.trim(),
      channels: playlist.channels,
      sourceUrl: playlist.sourceUrl,
      kind: playlist.kind,
      server: playlist.server,
      username: playlist.username,
      password: playlist.password,
      mac: playlist.mac,
    );
    await _save();
  }

  Future<void> movePlaylist(int index, int delta) async {
    final target = index + delta;
    if (target < 0 || target >= playlists.length) return;
    final p = playlists.removeAt(index);
    playlists.insert(target, p);
    await _save();
  }

  Future<void> toggleFavorite(Channel channel) async {
    favorites.contains(channel.key)
        ? favorites.remove(channel.key)
        : favorites.add(channel.key);
    await _save();
  }

  Future<void> setNumber(Channel channel, int? number) async {
    if (number == null) {
      customNumbers.remove(channel.key);
    } else {
      customNumbers[channel.key] = number;
    }
    await _save();
  }

  Future<void> setEpgUrl(String url) async {
    epgUrl = url.trim();
    await _save();
    if (epgUrl.isNotEmpty) await refreshEpg();
  }

  // ----- Xtream / Stalker -----
  final Map<String, ({String? now, String? next})> shortEpg = {};
  final Map<String, String> _stalkerTokens = {};

  Future<dynamic> _getJson(Uri uri, {Map<String, String>? headers}) async {
    final res = await _client
        .get(uri, headers: {'User-Agent': appUserAgent, ...?headers})
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw Exception('O servidor respondeu ${res.statusCode}.');
    }
    return jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
  }

  Uri _xtreamUri(
    ChannelPlaylist p,
    String action, [
    Map<String, String>? extra,
  ]) => Uri.parse('${p.server}/player_api.php').replace(
    queryParameters: {
      'username': p.username ?? '',
      'password': p.password ?? '',
      'action': action,
      ...?extra,
    },
  );

  Future<List<Channel>> _fetchXtream(ChannelPlaylist p) async {
    final auth = await _getJson(
      Uri.parse('${p.server}/player_api.php').replace(
        queryParameters: {
          'username': p.username ?? '',
          'password': p.password ?? '',
        },
      ),
    );
    final userInfo = (auth as Map?)?['user_info'] as Map?;
    if (userInfo == null || '${userInfo['auth']}' != '1') {
      throw Exception('Xtream recusou o login — confira usuário e senha.');
    }
    final cats = await _getJson(_xtreamUri(p, 'get_live_categories'));
    final categories = <String, String>{
      for (final e in (cats as List? ?? const []).whereType<Map>())
        '${e['category_id']}': '${e['category_name'] ?? ''}',
    };
    final streams = await _getJson(_xtreamUri(p, 'get_live_streams'));
    return parseXtreamStreams(
      (streams as List?) ?? const [],
      categories,
      server: p.server!,
      username: p.username!,
      password: p.password!,
      playlistId: p.id,
    );
  }

  Future<ChannelPlaylist> addXtream(
    String name,
    String server,
    String username,
    String password,
  ) async {
    final playlist = ChannelPlaylist(
      id: 'pl${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Xtream' : name.trim(),
      channels: const [],
      kind: 'xtream',
      server: normalizeServer(server),
      username: username.trim(),
      password: password.trim(),
    );
    final channels = await _fetchXtream(playlist);
    if (channels.isEmpty) {
      throw const FormatException('Nenhum canal ao vivo nessa conta Xtream.');
    }
    final full = ChannelPlaylist(
      id: playlist.id,
      name: playlist.name,
      channels: channels,
      kind: 'xtream',
      server: playlist.server,
      username: playlist.username,
      password: playlist.password,
    );
    playlists.add(full);
    await _save();
    return full;
  }

  Map<String, String> _stalkerHeaders(ChannelPlaylist p, [String? token]) => {
    'User-Agent':
        'Mozilla/5.0 (QtEmbedded; U; Linux; C) AppleWebKit/533.3 '
        '(KHTML, like Gecko) MAG200 stbapp ver: 2 rev: 250 Safari/533.3',
    'X-User-Agent': 'Model: MAG250; Link: WiFi',
    'Cookie': 'mac=${p.mac}; stb_lang=pt; timezone=America/Fortaleza',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Uri _stalkerUri(ChannelPlaylist p, Map<String, String> params) =>
      Uri.parse('${p.server}/server/load.php')
          .replace(queryParameters: {'JsHttpRequest': '1-xml', ...params});

  Future<String> _stalkerToken(ChannelPlaylist p) async {
    final cached = _stalkerTokens[p.id];
    if (cached != null) return cached;
    final hs = await _getJson(
      _stalkerUri(p, {'type': 'stb', 'action': 'handshake', 'token': ''}),
      headers: _stalkerHeaders(p),
    );
    final token = '${((hs as Map?)?['js'] as Map?)?['token'] ?? ''}';
    if (token.isEmpty) {
      throw Exception('Stalker recusou o handshake — confira portal e MAC.');
    }
    _stalkerTokens[p.id] = token;
    // get_profile ativa a sessão em muitos portais.
    try {
      await _getJson(
        _stalkerUri(p, {'type': 'stb', 'action': 'get_profile'}),
        headers: _stalkerHeaders(p, token),
      );
    } catch (_) {}
    return token;
  }

  Future<List<Channel>> _fetchStalker(ChannelPlaylist p) async {
    final token = await _stalkerToken(p);
    final genres = <String, String>{};
    try {
      final g = await _getJson(
        _stalkerUri(p, {'type': 'itv', 'action': 'get_genres'}),
        headers: _stalkerHeaders(p, token),
      );
      for (final e
          in (((g as Map?)?['js'] as List?) ?? const []).whereType<Map>()) {
        genres['${e['id']}'] = '${e['title'] ?? ''}';
      }
    } catch (_) {}
    var data = const <dynamic>[];
    try {
      final all = await _getJson(
        _stalkerUri(p, {'type': 'itv', 'action': 'get_all_channels'}),
        headers: _stalkerHeaders(p, token),
      );
      data = (((all as Map?)?['js'] as Map?)?['data'] as List?) ?? const [];
    } catch (_) {}
    if (data.isEmpty) {
      final ordered = await _getJson(
        _stalkerUri(p, {
          'type': 'itv',
          'action': 'get_ordered_list',
          'genre': '*',
          'force_ch_link_check': '',
          'fav': '0',
          'sortby': 'number',
          'hd': '0',
          'p': '1',
        }),
        headers: _stalkerHeaders(p, token),
      );
      data = (((ordered as Map?)?['js'] as Map?)?['data'] as List?) ?? const [];
    }
    return parseStalkerChannels(data, playlistId: p.id, genres: genres);
  }

  Future<ChannelPlaylist> addStalker(
    String name,
    String portal,
    String mac,
  ) async {
    final playlist = ChannelPlaylist(
      id: 'pl${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Stalker' : name.trim(),
      channels: const [],
      kind: 'stalker',
      server: normalizePortal(portal),
      mac: mac.trim().toUpperCase(),
    );
    final channels = await _fetchStalker(playlist);
    if (channels.isEmpty) {
      throw const FormatException('Nenhum canal nesse portal Stalker.');
    }
    final full = ChannelPlaylist(
      id: playlist.id,
      name: playlist.name,
      channels: channels,
      kind: 'stalker',
      server: playlist.server,
      mac: playlist.mac,
    );
    playlists.add(full);
    await _save();
    return full;
  }

  /// Rebusca os canais da lista na origem. M3U por URL também:
  /// antes ela nunca era rebuscada e o token da URL de cada
  /// canal (Pluto: JWT de ~24 h) vencia na cópia salva —
  /// canal eternamente carregando/401, enquanto o EPG (que
  /// era rebuscado) aparecia normal. M3U de arquivo/texto não
  /// tem origem pra rebuscar: mantém como está.
  Future<void> refreshPlaylist(ChannelPlaylist p) async {
    final List<Channel> channels;
    switch (p.kind) {
      case 'xtream':
        channels = await _fetchXtream(p);
      case 'stalker':
        channels = await _fetchStalker(p);
      default:
        final source = p.sourceUrl ?? '';
        if (source.isEmpty) return;
        final res = await _client
            .get(Uri.parse(source), headers: {'User-Agent': appUserAgent})
            .timeout(const Duration(seconds: 20));
        if (res.statusCode != 200) {
          throw Exception('A lista respondeu ${res.statusCode}.');
        }
        final body = utf8.decode(res.bodyBytes, allowMalformed: true);
        channels = [
          for (final c in parseM3u(body)) c.withPlaylistId(p.id),
        ];
        final declared = parseM3uEpgUrl(body);
        if (epgUrl.isEmpty && declared != null && declared.isNotEmpty) {
          epgUrl = declared;
          unawaited(refreshEpg().catchError((_) {}));
        }
    }
    if (channels.isEmpty) return;
    final i = playlists.indexWhere((e) => e.id == p.id);
    if (i < 0) return;
    playlists[i] = ChannelPlaylist(
      id: p.id,
      name: p.name,
      channels: channels,
      sourceUrl: p.sourceUrl,
      kind: p.kind,
      server: p.server,
      username: p.username,
      password: p.password,
      mac: p.mac,
    );
    await _save();
  }

  ChannelPlaylist? _playlistOf(Channel c) {
    for (final p in playlists) {
      if (p.id == c.playlistId) return p;
    }
    return null;
  }

  /// URL final pra tocar: Stalker resolve o cmd via create_link;
  /// M3U com token vencido rebusca a lista e devolve a URL
  /// fresca do mesmo canal (app aberto por dias, token de
  /// ~24 h — sem isso é 401 mesmo com a lista atualizada na
  /// abertura). Rebusca falhou: devolve a salva e o player
  /// mostra o erro de verdade.
  Future<String> resolveUrl(Channel channel) async {
    final p = _playlistOf(channel);
    if (p != null &&
        p.kind == 'm3u' &&
        (p.sourceUrl ?? '').isNotEmpty &&
        channelTokenExpired(channel.url)) {
      try {
        await refreshPlaylist(p);
        final fresh = _playlistOf(channel)?.channels.where(
          (c) => c.key == channel.key,
        );
        if (fresh != null && fresh.isNotEmpty) return fresh.first.url;
      } catch (_) {}
      return channel.url;
    }
    if (p == null || p.kind != 'stalker' || channel.cmd == null) {
      return channel.url;
    }
    final token = await _stalkerToken(p);
    final res = await _getJson(
      _stalkerUri(p, {
        'type': 'itv',
        'action': 'create_link',
        'cmd': channel.cmd!,
        'series': '0',
        'forced_storage': '0',
        'disable_ad': '0',
        'download': '0',
        'force_ch_link_check': '0',
      }),
      headers: _stalkerHeaders(p, token),
    );
    final cmd = stripStalkerCmd(
      '${(((res as Map?)?['js'] as Map?)?['cmd'] ?? '')}',
    );
    return cmd.isEmpty ? channel.url : cmd;
  }

  /// EPG curto do Xtream pro canal selecionado (cache em memória).
  Future<void> loadShortEpg(Channel channel) async {
    final p = _playlistOf(channel);
    if (p == null || p.kind != 'xtream' || channel.streamId == null) return;
    if (shortEpg.containsKey(channel.key)) return;
    try {
      final j = await _getJson(
        _xtreamUri(p, 'get_short_epg', {
          'stream_id': channel.streamId!,
          'limit': '2',
        }),
      );
      shortEpg[channel.key] = parseXtreamShortEpg(
        (j as Map).cast<String, dynamic>(),
      );
      notifyListeners();
    } catch (_) {}
  }

  Future<void> refreshEpg() async {
    if (epgUrl.isEmpty) return;
    final res = await _client
        .get(Uri.parse(epgUrl), headers: {'User-Agent': appUserAgent})
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('O EPG respondeu ${res.statusCode}.');
    }
    epg = Epg.parse(decodeEpgBytes(res.bodyBytes));
    notifyListeners();
  }
}

/// ---------- Xtream Codes (servidor/usuário/senha do usuário) ----------

String normalizeServer(String raw) {
  var s = raw.trim();
  if (!s.contains('://')) s = 'http://$s';
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

String _b64(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  try {
    return utf8.decode(base64.decode(raw));
  } catch (_) {
    return raw;
  }
}

/// Canais ao vivo do Xtream a partir das respostas JSON da API.
List<Channel> parseXtreamStreams(
  List<dynamic> streams,
  Map<String, String> categories, {
  required String server,
  required String username,
  required String password,
  required String playlistId,
}) {
  final out = <Channel>[];
  for (final e in streams.whereType<Map>()) {
    final j = e.cast<String, dynamic>();
    final id = '${j['stream_id'] ?? ''}';
    if (id.isEmpty) continue;
    out.add(
      Channel(
        name: '${j['name'] ?? 'Canal'}',
        url: '$server/live/$username/$password/$id.m3u8',
        logo: (j['stream_icon'] as String?)?.isEmpty ?? true
            ? null
            : j['stream_icon'] as String,
        group: categories['${j['category_id']}'],
        tvgId: (j['epg_channel_id'] as String?)?.isEmpty ?? true
            ? null
            : j['epg_channel_id'] as String,
        number: int.tryParse('${j['num'] ?? ''}'),
        playlistId: playlistId,
        streamId: id,
      ),
    );
  }
  return out;
}

/// EPG curto do Xtream: agora/a seguir (títulos vêm em base64).
({String? now, String? next}) parseXtreamShortEpg(Map<String, dynamic> j) {
  final list = (j['epg_listings'] as List?) ?? const [];
  final titles = [
    for (final e in list.whereType<Map>())
      _b64((e.cast<String, dynamic>())['title']?.toString()),
  ];
  return (
    now: titles.isNotEmpty && titles.first.isNotEmpty ? titles.first : null,
    next: titles.length > 1 && titles[1].isNotEmpty ? titles[1] : null,
  );
}

/// ---------- Stalker / MAG (portal + MAC do usuário) ----------

/// Aceita portal com ou sem /c/ no fim; devolve a base sem barra.
String normalizePortal(String raw) {
  var s = normalizeServer(raw);
  if (s.endsWith('/c')) s = s.substring(0, s.length - 2);
  return s;
}

/// cmd do Stalker costuma vir "ffmpeg http://..." — tira o prefixo.
String stripStalkerCmd(String cmd) {
  var c = cmd.trim();
  for (final prefix in ['ffmpeg ', 'ffrt ', 'ffrt2 ', 'ffrt3 ', 'auto ']) {
    if (c.toLowerCase().startsWith(prefix)) c = c.substring(prefix.length);
  }
  return c.trim();
}

/// Canais do get_all_channels/get_ordered_list (js.data).
List<Channel> parseStalkerChannels(
  List<dynamic> data, {
  required String playlistId,
  Map<String, String> genres = const {},
}) {
  final out = <Channel>[];
  for (final e in data.whereType<Map>()) {
    final j = e.cast<String, dynamic>();
    final cmd = stripStalkerCmd('${j['cmd'] ?? ''}');
    if (cmd.isEmpty) continue;
    out.add(
      Channel(
        name: '${j['name'] ?? 'Canal'}',
        url: cmd,
        logo: (j['logo'] as String?)?.isEmpty ?? true
            ? null
            : j['logo'] as String,
        group:
            genres['${j['tv_genre_id']}'] ??
            (j['genre'] as String?) ??
            (j['tv_genre'] as String?),
        number: int.tryParse('${j['number'] ?? ''}'),
        playlistId: playlistId,
        cmd: cmd,
        streamId: '${j['id'] ?? ''}',
      ),
    );
  }
  return out;
}

/// Aba Canais: grade com número/logo/nome, busca, favoritos, grupos,
/// agora/a seguir do EPG e prévia opcional (desligada por padrão).
class ChannelsPage extends StatefulWidget {
  const ChannelsPage({
    super.key,
    required this.store,
    required this.settings,
    required this.openChannel,
    this.embeddedPlayerBuilder,
  });
  final ChannelStore store;
  final AppSettings settings;

  /// Abre o canal no player (injetado pra não acoplar navegação).
  final void Function(BuildContext, Channel) openChannel;

  /// Player embutido da página de assistir no celular (vídeo no
  /// topo, EPG embaixo). Null = PlayerPage ao vivo de verdade;
  /// injetável pra teste não subir libmpv.
  final Widget Function(BuildContext, Channel)? embeddedPlayerBuilder;

  @override
  State<ChannelsPage> createState() => _ChannelsPageState();
}

class _ChannelsPageState extends State<ChannelsPage> {
  String _query = '';
  String? _group;
  bool _onlyFavorites = false;
  bool _onlySports = false;
  Channel? _selected;
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Categoria é escolha única: selecionar Esportes/Favoritos/
  /// uma pasta limpa as outras (e a busca). Antes os filtros
  /// compunham em E — pasta "Filmes" selecionada + Esportes
  /// dava interseção vazia, mas a contagem ao lado do nome é
  /// global: "Esportes 12" com lista vazia ao clicar.
  void _selectCategory({
    String? group,
    bool favorites = false,
    bool sports = false,
  }) {
    setState(() {
      _group = group;
      _onlyFavorites = favorites;
      _onlySports = sports;
      _query = '';
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Canais'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_input_antenna_outlined),
            tooltip: 'TV aberta',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const OpenTvPage())),
          ),
          IconButton(
            icon: const Icon(Icons.playlist_add),
            tooltip: 'Adicionar lista (M3U, Xtream ou Stalker)',
            onPressed: _addPlaylist,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Listas e EPG',
            onPressed: _manage,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([widget.store, widget.settings]),
        builder: (context, _) {
          final store = widget.store;
          if (store.playlists.isEmpty) {
            return _empty(
              'Nenhuma lista ainda.\n'
              'O PotePlay não traz lista embutida: adicione a sua '
              'M3U/M3U8, Xtream Codes ou Stalker/MAG. '
              'Credenciais ficam só neste aparelho.',
              FilledButton.icon(
                onPressed: _addPlaylist,
                icon: const Icon(Icons.playlist_add, size: 18),
                label: const Text('Adicionar lista'),
              ),
            );
          }
          final all = store.allChannels;
          final groups = {
            for (final c in all)
              if (c.group != null && c.group!.isNotEmpty) c.group!,
          }.toList()..sort();
          final filtered = [
            for (var i = 0; i < all.length; i++)
              if ((_group == null || all[i].group == _group) &&
                  (!_onlyFavorites || store.favorites.contains(all[i].key)) &&
                  (!_onlySports || channelLooksSports(all[i])) &&
                  (_query.isEmpty ||
                      all[i].name.toLowerCase().contains(_query.toLowerCase())))
                (index: i, channel: all[i]),
          ];
          // Tela inteira em colunas: categorias | canais | grade.
          // Sem reprodução na lista: vídeo só no player.
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1000;
              final medium = constraints.maxWidth >= 680;
              final channelsCol = Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                    child: TextField(
                      controller: _searchController,
                      decoration: const InputDecoration(
                        labelText: 'Buscar canal',
                        prefixIcon: Icon(Icons.search, size: 18),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  Expanded(
                    child: filtered.isEmpty
                        ? _empty('Nenhum canal com esse filtro.', null)
                        : ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (context, i) => _tile(
                              filtered[i].channel,
                              filtered[i].index,
                              mobile: !medium,
                            ),
                          ),
                  ),
                ],
              );
              if (!medium) return _mobileHome(groups, all, filtered);
              // Organização da referência (TV/PC): categorias 1/4
              // e, no restante, cada linha é o botão do canal
              // (1/4 da tela) com o EPG dele como continuação da
              // própria linha — não é coluna separada de grade.
              // Médio: categorias 1/3 + canais 2/3, sem EPG largo.
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 1, child: _categoryColumn(groups, all)),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 3, child: _channelRows(filtered)),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 1, child: _categoryColumn(groups, all)),
                  const VerticalDivider(width: 1),
                  Expanded(flex: 2, child: channelsCol),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Celular: categorias (Todos, Favoritos e as pastas da lista
  /// IPTV/extensão) com busca no topo. Tocar numa categoria vai
  /// direto pro player no topo (primeiro canal dela), estilo
  /// YouTube — sem lista intermediária; embaixo do player fica a
  /// lista rolável dos canais da categoria com EPG por linha.
  /// Buscando, os resultados aparecem aqui e tocar abre igual.
  Widget _mobileHome(
    List<String> groups,
    List<Channel> all,
    List<({int index, Channel channel})> filtered,
  ) {
    final counts = <String, int>{};
    for (final c in all) {
      if (c.group != null && c.group!.isNotEmpty) {
        counts[c.group!] = (counts[c.group!] ?? 0) + 1;
      }
    }
    void openCategory(String title, List<Channel> channels) {
      if (channels.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Nenhum canal em $title ainda.')),
        );
        return;
      }
      _watchMobile(channels.first, channels: channels, title: title);
    }

    Widget row(String label, int count, IconData icon, VoidCallback onTap) =>
        ListTile(
          leading: Icon(icon),
          title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(count == 1 ? '1 canal' : '$count canais'),
          trailing: const Icon(Icons.play_circle_outline),
          onTap: onTap,
        );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            controller: _searchController,
            decoration: const InputDecoration(
              labelText: 'Buscar canal',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: _query.isNotEmpty
              ? (filtered.isEmpty
                    ? _empty('Nenhum canal com esse nome.', null)
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, i) => _tile(
                          filtered[i].channel,
                          filtered[i].index,
                          mobile: true,
                          mobileChannels: [for (final f in filtered) f.channel],
                          mobileTitle: 'Busca',
                        ),
                      ))
              : ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    row(
                      'Todos',
                      all.length,
                      Icons.live_tv_outlined,
                      () => openCategory('Todos', all),
                    ),
                    row(
                      'Favoritos',
                      all
                          .where(
                            (c) => widget.store.favorites.contains(c.key),
                          )
                          .length,
                      Icons.star_border,
                      () => openCategory('Favoritos', [
                        for (final c in all)
                          if (widget.store.favorites.contains(c.key)) c,
                      ]),
                    ),
                    if (all.any(channelLooksSports))
                      row(
                        'Esportes',
                        all.where(channelLooksSports).length,
                        Icons.sports_soccer_outlined,
                        () => openCategory('Esportes', [
                          for (final c in all)
                            if (channelLooksSports(c)) c,
                        ]),
                      ),
                    if (groups.isNotEmpty) const Divider(height: 16),
                    for (final g in groups)
                      row(
                        g,
                        counts[g] ?? 0,
                        Icons.folder_outlined,
                        () => openCategory(g, [
                          for (final c in all)
                            if (c.group == g) c,
                        ]),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _categoryColumn(List<String> groups, List<Channel> all) {
    final counts = <String, int>{};
    for (final c in all) {
      if (c.group != null && c.group!.isNotEmpty) {
        counts[c.group!] = (counts[c.group!] ?? 0) + 1;
      }
    }
    Widget row(
      String label,
      int count,
      bool selected,
      VoidCallback onTap, {
      IconData? icon,
    }) => ListTile(
      dense: true,
      selected: selected,
      leading: icon == null ? null : Icon(icon, size: 18),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(
        '$count',
        style: TextStyle(
          fontSize: 11,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: onTap,
    );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            'Categorias',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
        row(
          'Todos',
          all.length,
          _group == null && !_onlyFavorites && !_onlySports,
          _selectCategory,
          icon: Icons.live_tv_outlined,
        ),
        row(
          'Favoritos',
          // Contagem = canais que a lista mostra (favorito de
          // lista removida não conta).
          all.where((c) => widget.store.favorites.contains(c.key)).length,
          _onlyFavorites,
          () => _onlyFavorites
              ? _selectCategory()
              : _selectCategory(favorites: true),
          icon: Icons.star_border,
        ),
        if (all.any(channelLooksSports))
          row(
            'Esportes',
            all.where(channelLooksSports).length,
            _onlySports,
            () => _onlySports
                ? _selectCategory()
                : _selectCategory(sports: true),
            icon: Icons.sports_soccer_outlined,
          ),
        const Divider(height: 16),
        for (final g in groups)
          row(
            g,
            counts[g] ?? 0,
            _group == g,
            () => _group == g
                ? _selectCategory()
                : _selectCategory(group: g),
          ),
      ],
    );
  }

  /// TV/PC largo: busca + régua de horas e, abaixo, uma linha
  /// por canal — botão do canal (1/4 da tela) e o EPG dele no
  /// restante da linha, como na referência. Tocar/OK no canal
  /// abre o player; o EPG é só leitura (sem parada de foco).
  Widget _channelRows(List<({int index, Channel channel})> filtered) {
    final now = DateTime.now();
    final windowStart = DateTime(now.year, now.month, now.day, now.hour);
    final windowEnd = windowStart.add(const Duration(hours: 4));
    String hhmm(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            controller: _searchController,
            decoration: const InputDecoration(
              labelText: 'Buscar canal',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        // Régua alinhada com as faixas de EPG das linhas:
        // mesmo flex do botão do canal à esquerda.
        Row(
          children: [
            const Expanded(flex: 1, child: SizedBox.shrink()),
            Expanded(
              flex: 2,
              child: _epgRuler(windowStart, windowEnd, now, hhmm),
            ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: filtered.isEmpty
              ? _empty('Nenhum canal com esse filtro.', null)
              : ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final channel = filtered[i].channel;
                    final selected = _selected?.key == channel.key;
                    return Material(
                      color: selected
                          ? Theme.of(context).colorScheme.primaryContainer
                                .withValues(alpha: 0.35)
                          : Colors.transparent,
                      child: SizedBox(
                        height: 78,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 1,
                              child: _tile(
                                channel,
                                filtered[i].index,
                                inRow: true,
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: _epgStrip(
                                channel,
                                windowStart,
                                windowEnd,
                                now,
                                hhmm,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Régua de horas compartilhada pelas linhas (marca de hora
  /// cheia, meia hora discreta, linha do agora com o horário).
  Widget _epgRuler(
    DateTime windowStart,
    DateTime windowEnd,
    DateTime now,
    String Function(DateTime) hhmm,
  ) {
    final scheme = Theme.of(context).colorScheme;
    const rulerHeight = 26.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final totalMinutes = windowEnd.difference(windowStart).inMinutes;
          double x(DateTime t) =>
              (t.difference(windowStart).inMinutes / totalMinutes * width)
                  .clamp(0, width);
          final nowX = x(now);
          return SizedBox(
            height: rulerHeight,
            child: Stack(
              children: [
                for (var h = 0; h <= 4; h++) ...[
                  Positioned(
                    left: (x(windowStart.add(Duration(hours: h))) - 20).clamp(
                      0,
                      width - 40,
                    ),
                    top: 8,
                    width: 40,
                    child: Text(
                      hhmm(windowStart.add(Duration(hours: h))),
                      textAlign: h == 0
                          ? TextAlign.left
                          : h == 4
                          ? TextAlign.right
                          : TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (h < 4)
                    Positioned(
                      left: x(windowStart.add(Duration(hours: h, minutes: 30))),
                      top: rulerHeight - 8,
                      child: Container(
                        width: 1,
                        height: 8,
                        color: scheme.outlineVariant,
                      ),
                    ),
                ],
                Positioned(
                  left: (nowX - 26).clamp(0, width - 52),
                  top: 0,
                  width: 52,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(
                        appSettings.geoRadius(8),
                      ),
                    ),
                    child: Text(
                      hhmm(now),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Faixa de EPG de um canal na própria linha: blocos
  /// proporcionais à duração na janela da régua, linha do
  /// agora cruzando. Sem grade, agora/a seguir curto ou o
  /// aviso discreto — nunca uma coluna separada.
  Widget _epgStrip(
    Channel channel,
    DateTime windowStart,
    DateTime windowEnd,
    DateTime now,
    String Function(DateTime) hhmm,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final programmes = [
      for (final p in widget.store.epg?.programmesFor(channel) ?? const [])
        if (p.start.isBefore(windowEnd) && p.stop.isAfter(windowStart)) p,
    ];
    if (programmes.isEmpty) {
      final short = widget.store.shortEpg[channel.key];
      final text = [
        if (short?.now != null) 'Agora · ${short!.now}',
        if (short?.next != null) 'A seguir · ${short!.next}',
      ].join('   ');
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text.isEmpty ? 'Sem grade pra este canal' : text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final totalMinutes = windowEnd.difference(windowStart).inMinutes;
          double x(DateTime t) =>
              (t.difference(windowStart).inMinutes / totalMinutes * width)
                  .clamp(0, width);
          return Stack(
            children: [
              for (final p in programmes)
                Positioned(
                  left: x(p.start) + 1,
                  top: 0,
                  width: (x(p.stop) - x(p.start) - 2).clamp(
                    28,
                    width - x(p.start),
                  ),
                  height: height,
                  child: _epgBlock(p, now, hhmm),
                ),
              Positioned(
                left: x(now) - 1,
                top: 0,
                bottom: 0,
                child: Container(width: 2, color: scheme.primary),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _epgBlock(
    EpgProgramme p,
    DateTime now,
    String Function(DateTime) hhmm,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isNow = !now.isBefore(p.start) && now.isBefore(p.stop);
    final progress = isNow
        ? now.difference(p.start).inSeconds /
              p.stop.difference(p.start).inSeconds.clamp(1, 1 << 31)
        : 0.0;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: isNow
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(appSettings.geoRadius(8)),
        border: Border.all(
          color: isNow ? scheme.primary : scheme.outlineVariant,
          width: isNow ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${hhmm(p.start)}–${hhmm(p.stop)}${isNow ? ' · Agora' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isNow ? FontWeight.w700 : FontWeight.w400,
              color: isNow
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Expanded(
            child: Text(
              p.title.isEmpty ? 'Sem título' : p.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isNow ? FontWeight.w700 : FontWeight.w400,
                color: isNow ? scheme.onPrimaryContainer : scheme.onSurface,
              ),
            ),
          ),
          if (isNow)
            LinearProgressIndicator(
              value: progress.clamp(0, 1),
              minHeight: 3,
              backgroundColor: scheme.primary.withValues(alpha: 0.25),
            ),
        ],
      ),
    );
  }

  Widget _empty(String text, Widget? action) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.live_tv_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.38),
          ),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 14), action],
        ],
      ),
    ),
  );

  Widget _tile(
    Channel channel,
    int index, {
    bool inRow = false,
    bool mobile = false,
    List<Channel> mobileChannels = const [],
    String mobileTitle = 'Canais',
  }) {
    final store = widget.store;
    final favorite = store.favorites.contains(channel.key);
    final epg = store.epg?.nowNext(channel);
    final short = store.shortEpg[channel.key];
    String hhmm(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return ListTile(
      dense: true,
      selected: _selected?.key == channel.key,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${store.numberOf(channel, index)}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
          ),
          const SizedBox(width: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(appSettings.geoRadius(6)),
            child: Container(
              width: 46,
              height: 34,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: channel.logo == null
                  ? const Icon(Icons.live_tv_outlined, size: 18)
                  : Image.network(
                      channel.logo!,
                      fit: BoxFit.contain,
                      cacheWidth: 120,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.live_tv_outlined, size: 18),
                    ),
            ),
          ),
        ],
      ),
      title: Text(channel.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: inRow
          ? null
          : Text(
              [
                if (epg?.now != null)
                  'Agora ${hhmm(epg!.now!.start)} · ${epg.now!.title}',
                if (epg?.next != null)
                  'A seguir ${hhmm(epg!.next!.start)} · ${epg.next!.title}',
                if (epg?.now == null && short?.now != null)
                  'Agora · ${short!.now}',
                if (epg?.now == null && short?.next != null)
                  'A seguir · ${short!.next}',
                if (epg?.now == null &&
                    short?.now == null &&
                    channel.group != null)
                  channel.group!,
              ].join('\n'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
      // Botão do canal é 1/4 da tela: estrela + opções
      // compactas; tocar/OK abre o player.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(
              favorite ? Icons.star : Icons.star_border,
              size: 19,
              color: favorite ? Colors.amber : null,
            ),
            tooltip: favorite ? 'Desfavoritar' : 'Favoritar',
            onPressed: () => store.toggleFavorite(channel),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, size: 19),
            onSelected: (v) {
              if (v == 'number') _editNumber(channel, index);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'number',
                child: Text('Editar número do canal'),
              ),
            ],
          ),
        ],
      ),
      onTap: () {
        setState(() => _selected = channel);
        widget.store.loadShortEpg(channel);
        // Largo: o botão do canal abre o player (o EPG ao lado
        // é só leitura). Celular: página de assistir (player
        // no topo, EPG embaixo). Médio: player cheio.
        {
          if (mobile) {
            _watchMobile(
              channel,
              channels: mobileChannels.isEmpty ? [channel] : mobileChannels,
              title: mobileTitle,
            );
          } else {
            _open(channel);
          }
        }
      },
      onLongPress: () => _open(channel),
    );
  }

  Future<void> _open(Channel channel) async {
    try {
      final url = await widget.store.resolveUrl(channel);
      if (mounted) widget.openChannel(context, channel.withUrl(url));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  /// Celular: assistir com player no topo e EPG/lista embaixo.
  /// Player externo continua abrindo fora, como antes.
  Future<void> _watchMobile(
    Channel channel, {
    required List<Channel> channels,
    required String title,
  }) async {
    if (appSettings.playerEngine != PlayerEngine.internal) {
      await _open(channel);
      return;
    }
    if (!PlayerGate.tryEnter()) return;
    try {
      final url = await widget.store.resolveUrl(channel);
      if (!mounted) return;
      final resolved = channel.withUrl(url);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChannelWatchPage(
            store: widget.store,
            initial: resolved,
            channels: channels,
            title: title,
            playerBuilder:
                widget.embeddedPlayerBuilder ??
                (context, ch) => _livePlayer(ch, embedded: true),
            onEditNumber: (ch) => _editNumber(
              ch,
              widget.store.allChannels.indexWhere((c) => c.key == ch.key),
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      PlayerGate.leave();
    }
  }

  Future<void> _editNumber(Channel channel, int index) async {
    final controller = TextEditingController(
      text: '${widget.store.numberOf(channel, index)}',
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Número de ${channel.name}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Número (vazio = voltar ao da lista)',
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (value == null) return;
    await widget.store.setNumber(
      channel,
      value.trim().isEmpty ? null : int.tryParse(value.trim()),
    );
  }

  Future<void> _addPlaylist() async {
    final name = TextEditingController();
    final source = TextEditingController();
    final user = TextEditingController();
    final pass = TextEditingController();
    var kind = 'm3u';
    var mode = 'url';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Adicionar lista de canais'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'm3u', label: Text('M3U')),
                      ButtonSegment(value: 'xtream', label: Text('Xtream')),
                      ButtonSegment(value: 'stalker', label: Text('Stalker')),
                    ],
                    selected: {kind},
                    onSelectionChanged: (v) => setLocal(() => kind = v.first),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'Nome da lista',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (kind == 'm3u') ...[
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'url', label: Text('URL')),
                        ButtonSegment(value: 'file', label: Text('Arquivo')),
                        ButtonSegment(value: 'text', label: Text('Colar')),
                      ],
                      selected: {mode},
                      onSelectionChanged: (v) => setLocal(() => mode = v.first),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: source,
                      minLines: mode == 'text' ? 5 : 1,
                      maxLines: mode == 'text' ? 8 : 1,
                      decoration: InputDecoration(
                        labelText: switch (mode) {
                          'url' => 'URL da lista .m3u/.m3u8',
                          'file' => 'Caminho do arquivo neste aparelho',
                          _ => 'Conteúdo da lista',
                        },
                        isDense: true,
                      ),
                    ),
                  ] else if (kind == 'xtream') ...[
                    TextField(
                      controller: source,
                      decoration: const InputDecoration(
                        labelText: 'Servidor (ex.: http://servidor:8080)',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: user,
                      decoration: const InputDecoration(
                        labelText: 'Usuário',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: pass,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Senha',
                        isDense: true,
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: source,
                      decoration: const InputDecoration(
                        labelText: 'Portal (ex.: http://portal/c/)',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: user,
                      decoration: const InputDecoration(
                        labelText: 'MAC (ex.: 00:1A:79:XX:XX:XX)',
                        isDense: true,
                      ),
                    ),
                  ],
                  if (kind != 'm3u') ...[
                    const SizedBox(height: 8),
                    Text(
                      'As credenciais ficam só neste aparelho.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.62),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Adicionar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final playlist = switch (kind) {
        'xtream' => await widget.store.addXtream(
          name.text,
          source.text,
          user.text,
          pass.text,
        ),
        'stalker' => await widget.store.addStalker(
          name.text,
          source.text,
          user.text,
        ),
        _ => switch (mode) {
          'file' => await widget.store.addFromFile(name.text, source.text),
          'text' => await widget.store.addFromText(name.text, source.text),
          _ => await widget.store.addFromUrl(name.text, source.text),
        },
      };
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${playlist.name}: ${playlist.channels.length} canais.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _manage() async {
    final epgController = TextEditingController(text: widget.store.epgUrl);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([widget.store, widget.settings]),
        builder: (context, _) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: [
              const Text(
                'Listas e EPG',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              for (final playlist in widget.store.playlists)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.playlist_play_outlined),
                  title: Text(playlist.name),
                  subtitle: Text(
                    '${playlist.channels.length} canais · '
                    '${playlist.originLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (playlist.kind != 'm3u' ||
                          (playlist.sourceUrl ?? '').isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.refresh),
                          tooltip: 'Atualizar canais',
                          onPressed: () async {
                            try {
                              await widget.store.refreshPlaylist(playlist);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(e.toString())),
                                );
                              }
                            }
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Remover lista',
                        onPressed: () => widget.store.removePlaylist(playlist),
                      ),
                    ],
                  ),
                ),
              const Divider(),
              const Text('Guia de programação (EPG XMLTV, opcional)'),
              const SizedBox(height: 8),
              TextField(
                controller: epgController,
                decoration: const InputDecoration(
                  labelText: 'URL do EPG (.xml)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonal(
                  onPressed: () async {
                    try {
                      await widget.store.setEpgUrl(epgController.text);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('EPG atualizado.')),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(e.toString())));
                      }
                    }
                  },
                  child: const Text('Salvar e atualizar EPG'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Abre um canal no player do PotePlay. Um player por vez
/// (PlayerGate): toque repetido não empilha players.
/// Player ao vivo (interno) de um canal, cheio ou embutido.
Widget _livePlayer(Channel channel, {bool embedded = false}) {
  return PlayerPage(
    item: MediaItem(
      title: channel.name,
      endpointType: 'tv',
      externalPosterUrl: channel.logo,
      isLive: true,
    ),
    source: StreamSource(
      addonId: 'canais',
      addonName: channel.group ?? 'Canais',
      name: channel.name,
      url: channel.url,
      // UA de navegador já na fonte: vale pro player interno
      // (extrai pra propriedade do mpv) e pro externo.
      httpHeaders: playbackHeaders(channel.httpHeaders, isLive: true),
    ),
    embedded: embedded,
  );
}

/// Celular: assistir estilo YouTube — player no topo (16:9,
/// ~1/4+ da tela), voltar fixo no topo esquerdo, favorito e
/// opções logo abaixo do vídeo e, ocupando a metade de baixo,
/// a lista rolável com o dedo dos canais da categoria, uma
/// linha por canal com o EPG de agora. Tocar troca o canal
/// sem sair da página.
class ChannelWatchPage extends StatefulWidget {
  const ChannelWatchPage({
    super.key,
    required this.store,
    required this.initial,
    required this.channels,
    required this.title,
    required this.playerBuilder,
    required this.onEditNumber,
  });
  final ChannelStore store;
  final Channel initial;
  final List<Channel> channels;
  final String title;
  final Widget Function(BuildContext, Channel) playerBuilder;
  final void Function(Channel) onEditNumber;

  @override
  State<ChannelWatchPage> createState() => _ChannelWatchPageState();
}

class _ChannelWatchPageState extends State<ChannelWatchPage> {
  late Channel _current = widget.initial;
  final _scroll = ScrollController();
  bool _switching = false;

  @override
  void initState() {
    super.initState();
    widget.store.loadShortEpg(_current);
    // Lista já nasce rolada até o canal tocando.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final i = widget.channels.indexWhere((c) => c.key == _current.key);
      if (i > 2 && _scroll.hasClients) {
        _scroll.jumpTo((i * 72.0).clamp(0, _scroll.position.maxScrollExtent));
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _switch(Channel channel) async {
    if (channel.key == _current.key || _switching) return;
    setState(() => _switching = true);
    try {
      final url = await widget.store.resolveUrl(channel);
      if (!mounted) return;
      setState(() => _current = channel.withUrl(url));
      widget.store.loadShortEpg(_current);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: KeyedSubtree(
                    key: ValueKey(_current.key),
                    child: widget.playerBuilder(context, _current),
                  ),
                ),
                Positioned(
                  left: 4,
                  top: 4,
                  child: IconButton(
                    icon: const Icon(
                      Icons.arrow_back,
                      color: Colors.white,
                      size: 20,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black38,
                    ),
                    tooltip: 'Voltar',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                if (_switching)
                  const Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black45,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
              ],
            ),
            ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) {
                final favorite = widget.store.favorites.contains(_current.key);
                final epg = widget.store.epg?.nowNext(_current);
                final short = widget.store.shortEpg[_current.key];
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _current.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              [
                                if (epg?.now != null) epg!.now!.title,
                                if (epg?.now == null && short?.now != null)
                                  short!.now!,
                                if (_current.group != null) _current.group!,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          favorite ? Icons.star : Icons.star_border,
                          color: favorite ? Colors.amber : null,
                        ),
                        tooltip: favorite ? 'Desfavoritar' : 'Favoritar',
                        onPressed: () => widget.store.toggleFavorite(_current),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert),
                        tooltip: 'Opções do canal',
                        onSelected: (v) {
                          if (v == 'number') {
                            widget.onEditNumber(_current);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'number',
                            child: Text('Editar número do canal'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text(
                '${widget.title} · ${widget.channels.length} canais',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: widget.store,
                builder: (context, _) => ListView.builder(
                  controller: _scroll,
                  itemCount: widget.channels.length,
                  itemBuilder: (context, i) =>
                      _channelLine(widget.channels[i], i),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Uma linha por canal: número, logo, nome e o programa de
  /// agora do EPG (com horário); o tocando fica destacado.
  Widget _channelLine(Channel channel, int index) {
    final store = widget.store;
    final selected = channel.key == _current.key;
    final epg = store.epg?.nowNext(channel);
    final short = store.shortEpg[channel.key];
    String hhmm(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now();
    final progress = epg?.now == null
        ? null
        : (now.difference(epg!.now!.start).inSeconds /
                  epg.now!.stop
                      .difference(epg.now!.start)
                      .inSeconds
                      .clamp(1, 1 << 31))
              .clamp(0.0, 1.0);
    return ListTile(
      selected: selected,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${store.numberOf(channel, store.allChannels.indexWhere((c) => c.key == channel.key))}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
          ),
          const SizedBox(width: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(appSettings.geoRadius(6)),
            child: Container(
              width: 52,
              height: 36,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: channel.logo == null
                  ? const Icon(Icons.live_tv_outlined, size: 18)
                  : Image.network(
                      channel.logo!,
                      fit: BoxFit.contain,
                      cacheWidth: 120,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.live_tv_outlined, size: 18),
                    ),
            ),
          ),
        ],
      ),
      title: Text(channel.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (epg?.now != null)
                '${hhmm(epg!.now!.start)}–${hhmm(epg.now!.stop)} · ${epg.now!.title}',
              if (epg?.now == null && short?.now != null)
                'Agora · ${short!.now}',
              if (epg?.next != null)
                'A seguir ${hhmm(epg!.next!.start)} · ${epg.next!.title}',
              if (epg?.now == null &&
                  short?.now == null &&
                  channel.group != null)
                channel.group!,
            ].join('\n'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11),
          ),
          if (progress != null) ...[
            const SizedBox(height: 4),
            LinearProgressIndicator(value: progress, minHeight: 3),
          ],
        ],
      ),
      trailing: selected
          ? Icon(
              Icons.graphic_eq,
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            )
          : null,
      onTap: () => _switch(channel),
    );
  }
}

Future<void> openChannelPlayer(BuildContext context, Channel channel) async {
  if (!PlayerGate.tryEnter()) return;
  try {
    await _openChannelPlayerInner(context, channel);
  } finally {
    PlayerGate.leave();
  }
}

Future<void> _openChannelPlayerInner(
  BuildContext context,
  Channel channel,
) async {
  final source = StreamSource(
    addonId: 'canais',
    addonName: channel.group ?? 'Canais',
    name: channel.name,
    url: channel.url,
    httpHeaders: playbackHeaders(channel.httpHeaders, isLive: true),
  );
  // Player externo também vale pra live (sem progresso pra salvar).
  if (appSettings.playerEngine != PlayerEngine.internal) {
    final session = await launchExternalPlayer(
      engine: appSettings.playerEngine,
      source: source,
      title: channel.name,
    );
    if (session.error != null && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(session.error!)));
    }
    return;
  }
  if (!context.mounted) return;
  await Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => _livePlayer(channel)));
}

/// TV aberta como ponte: o Android não deixa app de terceiro usar o
/// sintonizador embutido nem ler a grade dele. No Android/TV, abre o
/// app de TV do sistema; no PC, explica o caminho.
class OpenTvPage extends StatefulWidget {
  const OpenTvPage({super.key});
  @override
  State<OpenTvPage> createState() => _OpenTvPageState();
}

class _OpenTvPageState extends State<OpenTvPage> {
  String? _error;

  Future<void> _openSystemTv() async {
    try {
      final ok = await const MethodChannel('poteplay/tv')
          .invokeMethod<bool>('openTvApp');
      if (ok != true && mounted) {
        setState(
          () => _error =
              'Não achei o app de TV do sistema neste aparelho. '
              'Abra ele pelo menu da TV — o PotePlay continua aqui '
              'quando você voltar.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = Platform.isAndroid;
    return Scaffold(
      appBar: AppBar(title: const Text('TV aberta')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.settings_input_antenna_outlined,
                  size: 52,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.38),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Os canais abertos da antena vivem no app de TV do '
                  'sistema: o Android não permite que outro app use o '
                  'sintonizador embutido nem leia a grade dele.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  isAndroid
                      ? 'Toque abaixo pra abrir o app de TV daqui. '
                            'Pra voltar, é só trocar de app.'
                      : 'No PC não há sintonizador: esta ponte funciona '
                            'na TV/celular Android, abrindo o app de TV '
                            'do sistema.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.6),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ],
                if (isAndroid) ...[
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _openSystemTv,
                    icon: const Icon(Icons.live_tv_outlined, size: 18),
                    label: const Text('Abrir app de TV do sistema'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
