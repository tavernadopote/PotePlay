import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'extensions.dart';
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
  });
  final String name;
  final String url;
  final String? logo;
  final String? group;
  final String? tvgId;

  /// Número da lista (tvg-chno) ou posição; editável pelo usuário.
  final int? number;

  String get key => url;

  Map<String, dynamic> toJson() => {
    'name': name,
    'url': url,
    if (logo != null) 'logo': logo,
    if (group != null) 'group': group,
    if (tvgId != null) 'tvgId': tvgId,
    if (number != null) 'number': number,
  };

  factory Channel.fromJson(Map<String, dynamic> j) => Channel(
    name: '${j['name'] ?? 'Canal'}',
    url: '${j['url']}',
    logo: j['logo']?.toString(),
    group: j['group']?.toString(),
    tvgId: j['tvgId']?.toString(),
    number: (j['number'] as num?)?.toInt(),
  );
}

class ChannelPlaylist {
  const ChannelPlaylist({
    required this.id,
    required this.name,
    required this.channels,
    this.sourceUrl,
  });
  final String id;
  final String name;
  final List<Channel> channels;
  final String? sourceUrl;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (sourceUrl != null) 'sourceUrl': sourceUrl,
    'channels': channels.map((c) => c.toJson()).toList(),
  };

  factory ChannelPlaylist.fromJson(Map<String, dynamic> j) => ChannelPlaylist(
    id: '${j['id']}',
    name: '${j['name'] ?? 'Lista'}',
    sourceUrl: j['sourceUrl']?.toString(),
    channels: ((j['channels'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Channel.fromJson(e.cast<String, dynamic>()))
        .toList(),
  );
}

/// Parse M3U/M3U8: #EXTINF com tvg-id, tvg-logo, group-title,
/// tvg-chno; nome depois da vírgula; URL na linha seguinte.
List<Channel> parseM3u(String body) {
  final channels = <Channel>[];
  Map<String, String> attrs = {};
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
    } else if (line.startsWith('#')) {
      continue;
    } else {
      channels.add(
        Channel(
          name: name.isEmpty ? 'Canal ${channels.length + 1}' : name,
          url: line,
          logo: attrs['tvg-logo'],
          group: attrs['group-title'],
          tvgId: attrs['tvg-id'],
          number: int.tryParse(
            attrs['tvg-chno'] ?? attrs['channel-number'] ?? '',
          ),
        ),
      );
      attrs = {};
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

  factory Epg.parse(String xml) {
    final byChannel = <String, List<EpgProgramme>>{};
    // Nome de exibição -> id, pra casar com tvg-id ou nome do canal.
    final aliases = <String, String>{};
    for (final m in RegExp(
      r'<channel\s+id="([^"]+)"[^>]*>(.*?)</channel>',
      dotAll: true,
    ).allMatches(xml)) {
      final id = m.group(1)!;
      aliases[id.toLowerCase()] = id;
      for (final d in RegExp(
        r'<display-name[^>]*>([^<]*)</display-name>',
      ).allMatches(m.group(2)!)) {
        aliases[_unescape(d.group(1)!).toLowerCase()] = id;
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
      final title = RegExp(r'<title[^>]*>([^<]*)</title>')
          .firstMatch(m.group(2)!)
          ?.group(1);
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

  /// Agora e a seguir de um canal (casa por tvg-id ou nome).
  ({EpgProgramme? now, EpgProgramme? next}) nowNext(Channel channel) {
    final list =
        byChannel[channel.tvgId] ??
        byChannel[channel.tvgId?.toLowerCase()] ??
        byChannel[channel.name.toLowerCase()];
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
    favorites
      ..clear()
      ..addAll(prefs.getStringList('channel_favorites') ?? const []);
    customNumbers.clear();
    try {
      final raw = prefs.getString('channel_numbers');
      if (raw != null) {
        (jsonDecode(raw) as Map).forEach(
          (k, v) => customNumbers['$k'] = (v as num).toInt(),
        );
      }
    } catch (_) {}
    epgUrl = prefs.getString('epg_url') ?? '';
    notifyListeners();
    if (epgUrl.isNotEmpty) unawaited(refreshEpg());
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
    final playlist = ChannelPlaylist(
      id: 'pl${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Minha lista' : name.trim(),
      channels: channels,
      sourceUrl: url,
    );
    playlists.add(playlist);
    await _save();
    return playlist;
  }

  Future<ChannelPlaylist> addFromUrl(String name, String rawUrl) async {
    var url = rawUrl.trim();
    if (!url.contains('://')) url = 'https://$url';
    final res = await _client
        .get(Uri.parse(url), headers: {'User-Agent': 'PotePlay/0.0.13'})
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

  Future<void> refreshEpg() async {
    if (epgUrl.isEmpty) return;
    final res = await _client
        .get(Uri.parse(epgUrl), headers: {'User-Agent': 'PotePlay/0.0.13'})
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('O EPG respondeu ${res.statusCode}.');
    }
    epg = Epg.parse(utf8.decode(res.bodyBytes, allowMalformed: true));
    notifyListeners();
  }
}

/// Aba Canais: grade com número/logo/nome, busca, favoritos, grupos,
/// agora/a seguir do EPG e prévia opcional (desligada por padrão).
class ChannelsPage extends StatefulWidget {
  const ChannelsPage({
    super.key,
    required this.store,
    required this.settings,
    required this.openChannel,
  });
  final ChannelStore store;
  final AppSettings settings;

  /// Abre o canal no player (injetado pra não acoplar navegação).
  final void Function(BuildContext, Channel) openChannel;

  @override
  State<ChannelsPage> createState() => _ChannelsPageState();
}

class _ChannelsPageState extends State<ChannelsPage> {
  String _query = '';
  String? _group;
  bool _onlyFavorites = false;
  Channel? _selected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Canais'),
        actions: [
          IconButton(
            icon: const Icon(Icons.playlist_add),
            tooltip: 'Adicionar lista M3U',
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
              'M3U/M3U8 por URL, arquivo ou colando o conteúdo.',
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
                  (_query.isEmpty ||
                      all[i].name.toLowerCase().contains(_query.toLowerCase())))
                (index: i, channel: all[i]),
          ];
          return Column(
            children: [
              if (widget.settings.channelPreview && _selected != null)
                _ChannelPreview(
                  key: ValueKey(_selected!.url),
                  channel: _selected!,
                  onTap: () => widget.openChannel(context, _selected!),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Buscar canal',
                    prefixIcon: Icon(Icons.search, size: 18),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    ChoiceChip(
                      label: const Text('Todos'),
                      selected: _group == null && !_onlyFavorites,
                      onSelected: (_) => setState(() {
                        _group = null;
                        _onlyFavorites = false;
                      }),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      avatar: const Icon(Icons.star, size: 14),
                      label: const Text('Favoritos'),
                      selected: _onlyFavorites,
                      onSelected: (v) => setState(() => _onlyFavorites = v),
                    ),
                    for (final g in groups) ...[
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(g),
                        selected: _group == g,
                        onSelected: (v) =>
                            setState(() => _group = v ? g : null),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? _empty('Nenhum canal com esse filtro.', null)
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, i) =>
                            _tile(filtered[i].channel, filtered[i].index),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _empty(String text, Widget? action) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.live_tv_outlined, size: 44, color: Colors.white38),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 14), action],
        ],
      ),
    ),
  );

  Widget _tile(Channel channel, int index) {
    final store = widget.store;
    final favorite = store.favorites.contains(channel.key);
    final epg = store.epg?.nowNext(channel);
    String hhmm(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return ListTile(
      dense: true,
      selected: _selected?.key == channel.key,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 44,
            child: Text(
              '${store.numberOf(channel, index)}',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: Colors.white60,
              ),
            ),
          ),
          const SizedBox(width: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: 52,
              height: 36,
              color: const Color(0xFF161616),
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
      subtitle: Text(
        [
          if (epg?.now != null)
            'Agora ${hhmm(epg!.now!.start)} · ${epg.now!.title}',
          if (epg?.next != null)
            'A seguir ${hhmm(epg!.next!.start)} · ${epg.next!.title}',
          if (epg?.now == null && channel.group != null) channel.group!,
        ].join('\n'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11),
      ),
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
        // Sem prévia: tocou, tocou. Com prévia: primeiro mostra a
        // prévia muda; tocar de novo (ou nela) abre o player.
        if (!widget.settings.channelPreview) {
          widget.openChannel(context, channel);
        }
      },
      onLongPress: () => widget.openChannel(context, channel),
    );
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
            border: OutlineInputBorder(),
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
    var mode = 'url';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Adicionar lista M3U'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(
                    labelText: 'Nome da lista',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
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
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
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
      final playlist = switch (mode) {
        'file' => await widget.store.addFromFile(name.text, source.text),
        'text' => await widget.store.addFromText(name.text, source.text),
        _ => await widget.store.addFromUrl(name.text, source.text),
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Prévia do canal'),
                subtitle: const Text(
                  'Mostra o canal tocando mudo no topo da grade. '
                  'Desligada por padrão: na TV fraca, o vídeo só '
                  'carrega quando você abre o canal.',
                ),
                value: widget.settings.channelPreview,
                onChanged: widget.settings.setChannelPreview,
              ),
              const Divider(),
              for (final playlist in widget.store.playlists)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.playlist_play_outlined),
                  title: Text(playlist.name),
                  subtitle: Text(
                    '${playlist.channels.length} canais'
                    '${playlist.sourceUrl != null ? ' · ${playlist.sourceUrl}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Remover lista',
                    onPressed: () => widget.store.removePlaylist(playlist),
                  ),
                ),
              const Divider(),
              const Text('Guia de programação (EPG XMLTV, opcional)'),
              const SizedBox(height: 8),
              TextField(
                controller: epgController,
                decoration: const InputDecoration(
                  labelText: 'URL do EPG (.xml)',
                  border: OutlineInputBorder(),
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

/// Prévia muda no topo da grade (só quando ligada nas configurações).
class _ChannelPreview extends StatefulWidget {
  const _ChannelPreview({super.key, required this.channel, this.onTap});
  final Channel channel;
  final VoidCallback? onTap;
  @override
  State<_ChannelPreview> createState() => _ChannelPreviewState();
}

class _ChannelPreviewState extends State<_ChannelPreview> {
  late final Player _player;
  late final VideoController _controller;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _controller = VideoController(_player);
    _player.setVolume(0);
    _player.open(Media(widget.channel.url));
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        height: 190,
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Video(controller: _controller, controls: NoVideoControls),
            Positioned(
              left: 12,
              bottom: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    '${widget.channel.name} · prévia muda — toque pra abrir',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Abre um canal no player do PotePlay.
Future<void> openChannelPlayer(BuildContext context, Channel channel) {
  final item = MediaItem(
    title: channel.name,
    endpointType: 'tv',
    externalPosterUrl: channel.logo,
    isLive: true,
  );
  final source = StreamSource(
    addonId: 'canais',
    addonName: channel.group ?? 'Canais',
    name: channel.name,
    url: channel.url,
  );
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlayerPage(item: item, source: source),
    ),
  );
}
