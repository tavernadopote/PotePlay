import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'simkl.dart';
import 'tmdb.dart';

/// client_id do Simkl (padrão embutido; trocável em Configurações).
final clientIdNotifier = ValueNotifier<String>(defaultClientId);

/// Idioma da sinopse: pt (TMDB, exige chave do usuário) ou en (Simkl).
final overviewLangNotifier = ValueNotifier<String>('pt');

/// Chave TMDB do próprio usuário (opcional; sem ela, sinopse do Simkl).
final tmdbKeyNotifier = ValueNotifier<String>('');

/// Sessão do Simkl (AUTH V2).
final simklAuth = SimklAuth();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Leveza extrema: cache de imagens pequeno (TV alvo: 1 GB de RAM).
  PaintingBinding.instance.imageCache
    ..maximumSize = 100
    ..maximumSizeBytes = 16 << 20;
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getString('simkl_client_id')?.trim() ?? '';
  clientIdNotifier.value = saved.isEmpty ? defaultClientId : saved;
  overviewLangNotifier.value = prefs.getString('overview_lang') ?? 'pt';
  tmdbKeyNotifier.value = prefs.getString('tmdb_api_key') ?? '';
  await simklAuth.load();
  runApp(const PotePlayApp());
}

SimklApi get api => SimklApi(clientIdNotifier.value.trim(), auth: simklAuth);

class PotePlayApp extends StatelessWidget {
  const PotePlayApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2ECC71),
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'PotePlay',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: Colors.black,
        visualDensity: VisualDensity.compact,
        textTheme: const TextTheme(
          titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          bodyMedium: TextStyle(fontSize: 13),
          bodySmall: TextStyle(fontSize: 12),
          labelSmall: TextStyle(fontSize: 11),
        ),
      ),
      home: const Shell(),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;
  static const _destinations = [
    (Icons.home_outlined, Icons.home, 'Início'),
    (Icons.search_outlined, Icons.search, 'Busca'),
    (Icons.explore_outlined, Icons.explore, 'Descobrir'),
    (Icons.bookmark_border, Icons.bookmark, 'Minha Lista'),
    (Icons.settings_outlined, Icons.settings, 'Configurações'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(onSearch: () => setState(() => _index = 1)),
      const SearchPage(),
      const DiscoverPage(),
      const LibraryPage(),
      const SettingsPage(),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final body = IndexedStack(index: _index, children: pages);
    if (!wide) {
      return Scaffold(
        body: SafeArea(child: body),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            for (final d in _destinations)
              NavigationDestination(
                icon: Icon(d.$1),
                selectedIcon: Icon(d.$2),
                label: d.$3,
              ),
          ],
        ),
      );
    }
    // PC/TV: barra lateral estreita, só ícones.
    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 64,
            color: const Color(0xFF0A0A0A),
            child: Column(
              children: [
                const SizedBox(height: 16),
                Icon(
                  Icons.sports_bar,
                  color: Theme.of(context).colorScheme.primary,
                  size: 28,
                ),
                const SizedBox(height: 24),
                for (var i = 0; i < _destinations.length; i++)
                  IconButton(
                    tooltip: _destinations[i].$3,
                    icon: Icon(
                      _index == i ? _destinations[i].$2 : _destinations[i].$1,
                    ),
                    color: _index == i
                        ? Theme.of(context).colorScheme.primary
                        : null,
                    onPressed: () => setState(() => _index = i),
                  ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class NoClientBanner extends StatelessWidget {
  const NoClientBanner({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: simklAuth,
      builder: (context, _) {
        if (simklAuth.isLoggedIn) return const SizedBox.shrink();
        return Card(
          color: const Color(0xFF1A1405),
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: ListTile(
            leading: const Icon(Icons.key_outlined, color: Colors.amber),
            title: const Text('Entre com sua conta do Simkl'),
            subtitle: const Text(
              'No Simkl atual, buscar e descobrir exigem login. '
              'Enquanto isso, mostramos dados de exemplo.',
            ),
            trailing: FilledButton(
              onPressed: simklAuth.busy ? null : () => loginSimkl(context),
              child: Text(simklAuth.busy ? 'Abrindo…' : 'Entrar'),
            ),
          ),
        );
      },
    );
  }
}


/// Convite de login: catálogo padrão é anônimo; só o pessoal
/// (histórico/favoritos) e busca/descobrir pedem conta no Simkl.
class LoginInvite extends StatelessWidget {
  const LoginInvite({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: simklAuth,
      builder: (context, _) {
        if (simklAuth.isLoggedIn) return const SizedBox.shrink();
        return Card(
          color: const Color(0xFF101410),
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: simklAuth.busy ? null : () => loginSimkl(context),
                  icon: const Icon(Icons.key_outlined, size: 18),
                  label: Text(
                    simklAuth.busy
                        ? 'Abrindo…'
                        : 'Faça login no Simkl para ver seu histórico e favoritos',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<void> loginSimkl(BuildContext context) async {
  try {
    await simklAuth.login(clientIdNotifier.value.trim());
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Login no Simkl feito!')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }
}

class PosterCard extends StatelessWidget {
  const PosterCard({super.key, required this.item});
  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final url = item.posterUrl;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      hoverColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
      focusColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.22),
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => DetailPage(item: item))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                color: const Color(0xFF161616),
                child: url == null
                    ? Center(
                        child: Text(
                          item.title
                              .replaceFirst('Exemplo: ', '')
                              .characters
                              .first,
                          style: TextStyle(
                            fontSize: 40,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      )
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        cacheWidth: 240,
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(Icons.image_not_supported_outlined),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          Text(
            [
              if (item.airDate != null)
                '${item.airDate!.day.toString().padLeft(2, '0')}/${item.airDate!.month.toString().padLeft(2, '0')} ${item.airDate!.hour.toString().padLeft(2, '0')}:${item.airDate!.minute.toString().padLeft(2, '0')}',
              if (item.episodeLabel != null) item.episodeLabel!,
              if (item.airDate == null && item.year != null) '${item.year}',
              if (item.airDate == null) item.typeLabel,
              if (item.rating != null) '★ ${item.rating!.toStringAsFixed(1)}',
              if (item.isSample) 'exemplo',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Colors.white60),
          ),
        ],
      ),
    );
  }
}

class PosterGrid extends StatelessWidget {
  const PosterGrid({super.key, required this.items, this.footer});
  final List<MediaItem> items;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = (c.maxWidth / 150).floor().clamp(2, 8);
        return GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 14,
            crossAxisSpacing: 12,
            childAspectRatio: 0.52,
          ),
          itemCount: items.length + (footer == null ? 0 : 1),
          itemBuilder: (context, i) =>
              i < items.length ? PosterCard(item: items[i]) : footer!,
        );
      },
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onSearch});
  final VoidCallback onSearch;

  void _openCalendar(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const CalendarPage()),
  );
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<(HomeData, List<MediaItem>)> _future = _load();

  Future<(HomeData, List<MediaItem>)> _load({bool force = false}) async {
    final home = await api.home(force: force);
    var history = const <MediaItem>[];
    if (simklAuth.isLoggedIn) {
      try {
        history = await api.history();
      } catch (_) {
        history = const [];
      }
    }
    return (home, history);
  }

  void _reload() => setState(() => _future = _load(force: true));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('PotePlay'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Atualizar',
            onPressed: _reload,
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: 'Calendário da semana',
            onPressed: () => widget._openCalendar(context),
          ),
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Busca',
            onPressed: widget.onSearch,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: simklAuth,
        builder: (context, _) => FutureBuilder<(HomeData, List<MediaItem>)>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError || snap.data == null || snap.data!.$1.isEmpty) {
              return _HomeMessage(
                icon: Icons.cloud_off_outlined,
                text: snap.hasError
                    ? 'Não deu para carregar o catálogo agora.'
                    : 'Nada por aqui ainda.',
                onRetry: _reload,
              );
            }
            final (home, history) = snap.data!;
            final banner = [
              ...home.trendingAnime,
              ...home.trendingMovies,
              ...home.trendingTv,
            ].where((e) => e.fanartUrl != null).firstOrNull;
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (banner != null) _Banner(item: banner),
                if (!simklAuth.isLoggedIn)
                  const LoginInvite(
                    text:
                        'O catálogo em alta e o calendário são abertos, '
                        'sem conta. Seu histórico e favoritos ficam '
                        'guardados na sua conta do Simkl.',
                  ),
                if (history.isNotEmpty)
                  _Carousel(title: 'Continuar / últimos assistidos', items: history),
                _Carousel(title: 'Em alta · Anime', items: home.trendingAnime),
                _Carousel(title: 'Em alta · Filmes', items: home.trendingMovies),
                _Carousel(title: 'Em alta · Séries', items: home.trendingTv),
                _Carousel(
                  title: 'Calendário · Anime da semana',
                  items: home.calendarAnime,
                  onTitleTap: () => widget._openCalendar(context),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HomeMessage extends StatelessWidget {
  const _HomeMessage({required this.icon, required this.text, this.onRetry});
  final IconData icon;
  final String text;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 40, color: Colors.white38),
        const SizedBox(height: 12),
        Text(text, style: const TextStyle(color: Colors.white70)),
        if (onRetry != null) ...[
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onRetry, child: const Text('Tentar de novo')),
        ],
      ],
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.item});
  final MediaItem item;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return Container(
      height: wide ? 300 : 210,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            item.fanartUrl!,
            fit: BoxFit.cover,
            cacheWidth: 960,
            errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xFF161616)),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black87],
                stops: [0.35, 1],
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Em alta',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                Text(
                  [
                    if (item.year != null) '${item.year}',
                    item.typeLabel,
                    if (item.rating != null)
                      '★ ${item.rating!.toStringAsFixed(1)}',
                    ...item.genres.take(3),
                  ].join(' · '),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: null,
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text('Assistir (em breve)'),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => DetailPage(item: item)),
                      ),
                      child: const Text('Detalhes'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Carousel extends StatefulWidget {
  const _Carousel({required this.title, required this.items, this.onTitleTap});
  final String title;
  final List<MediaItem> items;
  final VoidCallback? onTitleTap;
  @override
  State<_Carousel> createState() => _CarouselState();
}

class _CarouselState extends State<_Carousel> {
  final _controller = ScrollController();
  bool _hover = false;

  void _scroll(double delta) => _controller.animateTo(
    (_controller.offset + delta).clamp(
      0,
      _controller.position.maxScrollExtent,
    ),
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeOut,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final cardW = wide ? 150.0 : 118.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
          child: InkWell(
            onTap: widget.onTitleTap,
            borderRadius: BorderRadius.circular(6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (widget.onTitleTap != null)
                  const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
        MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: Stack(
            children: [
              SizedBox(
                height: cardW / 0.62,
                child: ListView.builder(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: widget.items.length,
                  itemBuilder: (context, i) => SizedBox(
                    width: cardW,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: PosterCard(item: widget.items[i]),
                    ),
                  ),
                ),
              ),
              if (wide && _hover) ...[
                Positioned(
                  left: 4,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: IconButton.filledTonal(
                      tooltip: 'Voltar',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => _scroll(-cardW * 4),
                    ),
                  ),
                ),
                Positioned(
                  right: 4,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: IconButton.filledTonal(
                      tooltip: 'Avançar',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => _scroll(cardW * 4),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.initialQuery});
  final String? initialQuery;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final _controller = TextEditingController(text: widget.initialQuery ?? '');
  String _type = 'all';

  @override
  void initState() {
    super.initState();
    if ((widget.initialQuery ?? '').isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _search());
    }
  }
  List<MediaItem> _items = const [];
  int _page = 1;
  bool _loading = false;
  bool _hasMore = false;
  String? _error;
  String _lastQuery = '';

  Future<void> _search({bool more = false}) async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    final a = api;
    if (!simklAuth.isLoggedIn) return; // convite na tela, sem erro
    setState(() {
      _loading = true;
      _error = null;
      if (!more) _page = 1;
    });
    try {
      final results = await a.search(_type, q, page: more ? _page + 1 : 1);
      if (!mounted) return;
      setState(() {
        _lastQuery = q;
        _items = more ? [..._items, ...results] : results;
        if (more) _page++;
        _hasMore = results.length >= 50 && _page < 20;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.black, title: const Text('Busca')),
      body: Column(
        children: [
          const LoginInvite(
            text:
                'Buscar no catálogo do Simkl pede login (regra atual '
                'do Simkl). Em alta e calendário na Início são abertos.',
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Filme, série ou anime…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward),
                  tooltip: 'Buscar',
                  onPressed: _search,
                ),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final t in const [
                  ('all', 'Todos'),
                  ('movie', 'Filmes'),
                  ('tv', 'Séries'),
                  ('anime', 'Anime'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t.$2),
                      selected: _type == t.$1,
                      onSelected: (_) {
                        setState(() => _type = t.$1);
                        if (_lastQuery.isNotEmpty) _search();
                      },
                    ),
                  ),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          Expanded(
            child: _items.isEmpty
                ? const Center(
                    child: Text(
                      'Digite um título e busque no catálogo do Simkl.',
                    ),
                  )
                : PosterGrid(
                    items: _items,
                    footer: _hasMore
                        ? Center(
                            child: FilledButton.tonal(
                              onPressed: _loading
                                  ? null
                                  : () => _search(more: true),
                              child: const Text('Carregar mais'),
                            ),
                          )
                        : null,
                  ),
          ),
        ],
      ),
    );
  }
}

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});
  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  DiscoverFilters _f = const DiscoverFilters();
  List<MediaItem> _items = const [];
  int _page = 0;
  int? _total;
  int? _pageCount;
  bool _loading = false;
  bool _started = false;
  String? _error;

  static const _genres = <String, List<(String, String)>>{
    'movie': [
      ('all', 'Todos'), ('action', 'Ação'), ('adventure', 'Aventura'),
      ('animation', 'Animação'), ('comedy', 'Comédia'), ('crime', 'Crime'),
      ('documentary', 'Documentário'), ('drama', 'Drama'),
      ('family', 'Família'), ('fantasy', 'Fantasia'), ('history', 'História'),
      ('horror', 'Terror'), ('mystery', 'Mistério'), ('romance', 'Romance'),
      ('science-fiction', 'Ficção científica'), ('thriller', 'Suspense'),
      ('war', 'Guerra'), ('western', 'Faroeste'),
    ],
    'tv': [
      ('all', 'Todos'), ('action', 'Ação'), ('adventure', 'Aventura'),
      ('animation', 'Animação'), ('children', 'Infantil'),
      ('comedy', 'Comédia'), ('crime', 'Crime'),
      ('documentary', 'Documentário'), ('drama', 'Drama'),
      ('family', 'Família'), ('fantasy', 'Fantasia'), ('horror', 'Terror'),
      ('korean-drama', 'Dorama coreano'), ('mini-series', 'Minissérie'),
      ('mystery', 'Mistério'), ('reality', 'Reality'),
      ('romance', 'Romance'), ('science-fiction', 'Ficção científica'),
      ('soap', 'Novela'), ('thriller', 'Suspense'), ('war', 'Guerra'),
      ('western', 'Faroeste'),
    ],
    'anime': [
      ('all', 'Todos'), ('action', 'Ação'), ('adventure', 'Aventura'),
      ('comedy', 'Comédia'), ('drama', 'Drama'), ('fantasy', 'Fantasia'),
      ('horror', 'Terror'), ('isekai', 'Isekai'), ('josei', 'Josei'),
      ('magic', 'Magia'), ('martial-arts', 'Artes marciais'),
      ('mecha', 'Mecha'), ('military', 'Militar'), ('music', 'Música'),
      ('mystery', 'Mistério'), ('parody', 'Paródia'),
      ('psychological', 'Psicológico'), ('romance', 'Romance'),
      ('samurai', 'Samurai'), ('school', 'Escolar'), ('sci-fi', 'Sci-fi'),
      ('seinen', 'Seinen'), ('shoujo', 'Shoujo'), ('shounen', 'Shounen'),
      ('slice-of-life', 'Slice of life'), ('space', 'Espaço'),
      ('sports', 'Esporte'), ('super-power', 'Superpoder'),
      ('supernatural', 'Sobrenatural'), ('thriller', 'Suspense'),
      ('vampire', 'Vampiro'),
    ],
  };

  static const _countries = [
    ('all', 'Qualquer país'), ('br', 'Brasil'), ('us', 'EUA'),
    ('gb', 'Reino Unido'), ('jp', 'Japão'), ('kr', 'Coreia do Sul'),
    ('cn', 'China'), ('tw', 'Taiwan'), ('hk', 'Hong Kong'),
    ('th', 'Tailândia'), ('in', 'Índia'), ('fr', 'França'),
    ('de', 'Alemanha'), ('es', 'Espanha'), ('it', 'Itália'),
    ('mx', 'México'), ('ar', 'Argentina'), ('pt', 'Portugal'),
    ('ca', 'Canadá'), ('au', 'Austrália'),
  ];

  static const _sorts = [
    ('popular-this-month', 'Populares do mês'),
    ('popular-this-week', 'Populares da semana'),
    ('popular-all-time', 'Populares de sempre'),
    ('release-date', 'Data de lançamento'),
    ('rank', 'Melhor avaliados'),
    ('voted', 'Mais votados'),
    ('watched', 'Mais assistidos'),
  ];

  @override
  void initState() {
    super.initState();
    simklAuth.addListener(_onAuth);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    simklAuth.removeListener(_onAuth);
    super.dispose();
  }

  void _onAuth() {
    if (simklAuth.isLoggedIn && !_started) _load();
  }

  Future<void> _load({bool more = false}) async {
    if (!simklAuth.isLoggedIn || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _started = true;
    });
    try {
      final r = await api.discover(_f, page: more ? _page + 1 : 1);
      if (!mounted) return;
      setState(() {
        _items = more ? [..._items, ...r.items] : r.items;
        _page = r.page;
        _total = r.totalItems;
        _pageCount = r.pageCount;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _apply(DiscoverFilters f) {
    setState(() => _f = f);
    _load();
  }

  bool get _hasMore =>
      _pageCount != null ? _page < _pageCount! : _items.length >= 60;

  Widget _dropdown<T>({
    required T value,
    required List<(T, String)> options,
    required ValueChanged<T> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white24),
        borderRadius: BorderRadius.circular(20),
      ),
      child: DropdownButton<T>(
        value: value,
        isDense: true,
        underline: const SizedBox.shrink(),
        style: const TextStyle(fontSize: 13, color: Colors.white),
        dropdownColor: const Color(0xFF141414),
        items: [
          for (final o in options)
            DropdownMenuItem(value: o.$1, child: Text(o.$2)),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final years = <(int, String)>[
      (0, 'Qualquer ano'),
      for (var y = 2026; y >= 1960; y--) (y, '$y'),
    ];
    final countText = _total == null
        ? '${_items.length} títulos'
        : '${_items.length} de $_total títulos'
              '${_f.minRating != null ? ' (nota filtrada nos carregados)' : ''}';
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Descobrir'),
        actions: [
          if (!_f.isDefault)
            TextButton.icon(
              onPressed: () => _apply(
                DiscoverFilters(type: _f.type),
              ),
              icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
              label: const Text('Limpar filtros'),
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LoginInvite(
            text:
                'Descobrir com filtros pede login no Simkl. '
                'Em alta e calendário na Início são abertos.',
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: [
                for (final t in const [
                  ('movie', 'Filmes'),
                  ('tv', 'Séries'),
                  ('anime', 'Anime'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t.$2),
                      selected: _f.type == t.$1,
                      onSelected: (_) => _apply(
                        DiscoverFilters(type: t.$1, sort: _f.sort),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                _dropdown<String>(
                  value: _f.genre,
                  options: _genres[_f.type]!,
                  onChanged: (v) => _apply(_f.copyWith(genre: v)),
                ),
                const SizedBox(width: 8),
                _dropdown<int>(
                  value: _f.year ?? 0,
                  options: years,
                  onChanged: (v) => _apply(
                    v == 0
                        ? _f.copyWith(clearYear: true)
                        : _f.copyWith(year: v),
                  ),
                ),
                const SizedBox(width: 8),
                if (_f.type != 'anime') ...[
                  _dropdown<String>(
                    value: _f.country,
                    options: _countries,
                    onChanged: (v) => _apply(_f.copyWith(country: v)),
                  ),
                  const SizedBox(width: 8),
                ],
                _dropdown<double>(
                  value: _f.minRating ?? 0,
                  options: const [
                    (0.0, 'Qualquer nota'),
                    (6.0, 'Nota 6+'),
                    (7.0, 'Nota 7+'),
                    (8.0, 'Nota 8+'),
                    (9.0, 'Nota 9+'),
                  ],
                  onChanged: (v) => _apply(
                    v == 0
                        ? _f.copyWith(clearRating: true)
                        : _f.copyWith(minRating: v),
                  ),
                ),
                const SizedBox(width: 8),
                _dropdown<String>(
                  value: _f.sort,
                  options: _sorts,
                  onChanged: (v) => _apply(_f.copyWith(sort: v)),
                ),
              ],
            ),
          ),
          if (_f.type == 'anime' || _f.type == 'tv')
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  for (final t in (_f.type == 'anime'
                      ? const [
                          ('all', 'Todos os formatos'),
                          ('tv', 'TV'),
                          ('movies', 'Filme'),
                          ('ovas', 'OVA'),
                          ('onas', 'ONA'),
                          ('specials', 'Especial'),
                          ('music', 'Música'),
                        ]
                      : const [
                          ('all', 'Todos os formatos'),
                          ('series', 'Série'),
                          ('mini-series', 'Minissérie'),
                          ('specials', 'Especial'),
                        ]))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(t.$2),
                        selected:
                            (_f.type == 'anime' ? _f.animeType : _f.tvType) ==
                            t.$1,
                        onSelected: (_) => _apply(
                          _f.type == 'anime'
                              ? _f.copyWith(animeType: t.$1)
                              : _f.copyWith(tvType: t.$1),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ),
                  TextButton(
                    onPressed: _load,
                    child: const Text('Tentar de novo'),
                  ),
                ],
              ),
            ),
          if (_started && _error == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Text(
                countText,
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ),
          Expanded(
            child: _items.isEmpty
                ? Center(
                    child: Text(
                      !simklAuth.isLoggedIn
                          ? 'Entre com sua conta do Simkl para descobrir.'
                          : _loading
                          ? 'Carregando…'
                          : 'Nada com esses filtros. Tente afrouxar um pouco.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : PosterGrid(
                    items: _items,
                    footer: _hasMore
                        ? Center(
                            child: FilledButton.tonal(
                              onPressed: _loading
                                  ? null
                                  : () => _load(more: true),
                              child: Text(
                                _loading
                                    ? 'Carregando…'
                                    : 'Carregar mais (página ${_page + 1}'
                                          '${_pageCount != null ? ' de $_pageCount' : ''})',
                              ),
                            ),
                          )
                        : null,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Minha Lista: as listas do Simkl do usuário (status × tipo).
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  static const _statuses = [
    ('watching', 'Assistindo'),
    ('plantowatch', 'Quero assistir'),
    ('completed', 'Assistido'),
    ('hold', 'Em pausa'),
    ('dropped', 'Abandonado'),
  ];
  static const _types = [
    ('all', 'Todos'),
    ('movies', 'Filmes'),
    ('tv', 'Séries'),
    ('anime', 'Anime'),
  ];

  String _status = 'watching';
  String _type = 'all';
  Future<List<MediaItem>>? _future;
  bool _wasLoggedIn = simklAuth.isLoggedIn;

  @override
  void initState() {
    super.initState();
    simklAuth.addListener(_onAuth);
    if (_wasLoggedIn) _load();
  }

  @override
  void dispose() {
    simklAuth.removeListener(_onAuth);
    super.dispose();
  }

  void _onAuth() {
    if (!mounted) return;
    final logged = simklAuth.isLoggedIn;
    if (logged != _wasLoggedIn) {
      _wasLoggedIn = logged;
      setState(() {
        _future = logged ? api.library(_status, _type) : null;
      });
    }
  }

  void _load() => setState(() => _future = api.library(_status, _type));

  Widget _chips(
    List<(String, String)> options,
    String selected,
    ValueChanged<String> onPick,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(o.$2),
                selected: selected == o.$1,
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  onPick(o.$1);
                  if (simklAuth.isLoggedIn) _load();
                },
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Minha Lista'),
        actions: [
          if (simklAuth.isLoggedIn)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Atualizar',
              onPressed: _load,
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: simklAuth,
        builder: (context, _) {
          if (!simklAuth.isLoggedIn) {
            return ListView(
              children: const [
                LoginInvite(
                  text:
                      'Suas listas ficam na sua conta do Simkl: '
                      'assistindo, quero assistir, assistidos e mais.',
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              _chips(_statuses, _status, (v) => _status = v),
              const SizedBox(height: 6),
              _chips(_types, _type, (v) => _type = v),
              Expanded(
                child: FutureBuilder<List<MediaItem>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snap.hasError) {
                      return _HomeMessage(
                        icon: Icons.cloud_off_outlined,
                        text: '${snap.error}',
                        onRetry: _load,
                      );
                    }
                    final items = snap.data ?? const <MediaItem>[];
                    if (items.isEmpty) {
                      return const _HomeMessage(
                        icon: Icons.bookmark_border,
                        text: 'Nada nesta lista ainda.',
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: Text(
                            '${items.length} '
                            '${items.length == 1 ? 'título' : 'títulos'}',
                            style: const TextStyle(color: Colors.white60),
                          ),
                        ),
                        Expanded(child: PosterGrid(items: items)),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Calendário da semana: episódios de anime de hoje até +7 dias,
/// agrupados por dia (CDN público do Simkl, sem login).
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late Future<List<MediaItem>> _future = api.calendarWeek();

  void _reload() => setState(() => _future = api.calendarWeek());

  static const _weekdays = [
    'segunda-feira',
    'terça-feira',
    'quarta-feira',
    'quinta-feira',
    'sexta-feira',
    'sábado',
    'domingo',
  ];

  String _dayLabel(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = day.difference(today).inDays;
    final dd = day.day.toString().padLeft(2, '0');
    final mm = day.month.toString().padLeft(2, '0');
    final name = switch (diff) {
      0 => 'Hoje',
      1 => 'Amanhã',
      _ => _weekdays[day.weekday - 1],
    };
    return '$name · $dd/$mm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Calendário · Anime da semana'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Atualizar',
            onPressed: _reload,
          ),
        ],
      ),
      body: FutureBuilder<List<MediaItem>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return _HomeMessage(
              icon: Icons.cloud_off_outlined,
              text: 'Não deu para carregar o calendário agora.',
              onRetry: _reload,
            );
          }
          final items = snap.data ?? const <MediaItem>[];
          if (items.isEmpty) {
            return const _HomeMessage(
              icon: Icons.calendar_month_outlined,
              text: 'Nenhum episódio de anime nesta semana.',
            );
          }
          final byDay = <DateTime, List<MediaItem>>{};
          for (final item in items) {
            final d = item.airDate;
            if (d == null) continue;
            byDay.putIfAbsent(DateTime(d.year, d.month, d.day), () => []).add(item);
          }
          final days = byDay.keys.toList()..sort();
          final width = MediaQuery.sizeOf(context).width;
          final cols = (width / 150).floor().clamp(2, 8);
          return CustomScrollView(
            slivers: [
              for (final day in days) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
                    child: Text(
                      '${_dayLabel(day)} · ${byDay[day]!.length} episódios',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.52,
                    ),
                    itemCount: byDay[day]!.length,
                    itemBuilder: (context, i) =>
                        PosterCard(item: byDay[day]![i]),
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          );
        },
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _controller = TextEditingController(
    text: clientIdNotifier.value,
  );
  late final TextEditingController _tmdbController = TextEditingController(
    text: tmdbKeyNotifier.value,
  );

  Future<void> _save() async {
    final value = _controller.text.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('simkl_client_id', value);
    clientIdNotifier.value = value;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('client_id salvo neste aparelho.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Configurações'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Simkl',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: simklAuth,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  simklAuth.isLoggedIn
                      ? 'Você está conectado ao Simkl.'
                      : 'Buscar e descobrir exigem login no Simkl.',
                ),
                const SizedBox(height: 8),
                if (simklAuth.isLoggedIn)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await simklAuth.logout(clientIdNotifier.value.trim());
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Você saiu do Simkl.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.logout),
                    label: const Text('Sair do Simkl'),
                  )
                else
                  FilledButton.icon(
                    onPressed: simklAuth.busy
                        ? null
                        : () => loginSimkl(context),
                    icon: const Icon(Icons.login),
                    label: Text(
                      simklAuth.busy
                          ? 'Abrindo o navegador…'
                          : 'Entrar com Simkl',
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'O client_id do PotePlay já vem embutido (ele é público). '
            'Troque abaixo só se você registrou seu próprio aplicativo '
            'em simkl.com/settings/developer.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            decoration: const InputDecoration(
              labelText: 'client_id do Simkl',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: _save, child: const Text('Salvar')),
          ),
          const Divider(height: 40),
          const Text(
            'Sinopse e elenco',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text(
            'O Simkl só entrega sinopse em inglês e não tem elenco. '
            'Com uma chave gratuita do TMDB (themoviedb.org/settings/api), '
            'o PotePlay busca a sinopse em português e o elenco. '
            'Sem chave, fica a sinopse do Simkl.',
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(
            valueListenable: overviewLangNotifier,
            builder: (context, lang, _) => SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'pt', label: Text('Português')),
                ButtonSegment(value: 'en', label: Text('Inglês')),
              ],
              selected: {lang},
              onSelectionChanged: (v) async {
                overviewLangNotifier.value = v.first;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('overview_lang', v.first);
              },
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tmdbController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Chave do TMDB (opcional)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () async {
                final value = _tmdbController.text.trim();
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('tmdb_api_key', value);
                tmdbKeyNotifier.value = value;
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Chave do TMDB salva neste aparelho.'),
                    ),
                  );
                }
              },
              child: const Text('Salvar chave'),
            ),
          ),
          const Divider(height: 40),
          const Text(
            'Sobre',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text(
            'PotePlay 0.1.0 — protótipo da Taverna do Pote. Catálogo pelo '
            'Simkl; extensões e player vêm depois. Feito para ser leve: '
            'pôsteres pequenos, cache limitado e nada de blur pesado, '
            'pensando numa TV com 1 GB de RAM.',
          ),
        ],
      ),
    );
  }
}

class DetailPage extends StatefulWidget {
  const DetailPage({super.key, required this.item});
  final MediaItem item;
  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late MediaItem _item = widget.item;
  bool _loading = false;
  List<EpisodeItem> _episodes = const [];
  bool _loadingEps = false;
  String? _epsError;
  String? _listStatus;
  Set<String> _watched = {};
  final Set<String> _busyEps = {};
  bool _busyList = false;
  TmdbExtras? _extras;
  String? _season; // temporada selecionada no carrossel de episódios

  bool get _isSeries => _item.endpointType != 'movies';
  bool get _loggedIn => simklAuth.isLoggedIn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final a = api;
    if (_item.simklId != null) {
      setState(() => _loading = true);
      try {
        final full = await a.detail(_item);
        if (mounted && full != null) setState(() => _item = full);
      } catch (_) {}
      if (mounted) setState(() => _loading = false);
    }
    // Sinopse localizada + elenco via TMDB (chave do usuário; sem
    // chave ou sem id tmdb, fica a sinopse em inglês do Simkl).
    final tmdbKey = tmdbKeyNotifier.value.trim();
    if (tmdbKey.isNotEmpty && _item.tmdbId != null) {
      try {
        final extras = await TmdbApi(tmdbKey).extras(
          _item.endpointType,
          _item.tmdbId!,
          language: overviewLangNotifier.value == 'pt' ? 'pt-BR' : 'en-US',
        );
        if (mounted && extras != null) setState(() => _extras = extras);
      } catch (_) {}
    }
    if (_isSeries && _item.simklId != null) {
      setState(() => _loadingEps = true);
      try {
        final eps = await a.episodes(_item);
        if (mounted) setState(() => _episodes = eps);
      } catch (e) {
        if (mounted) setState(() => _epsError = e.toString());
      }
      if (mounted) setState(() => _loadingEps = false);
    }
    if (_loggedIn && _item.simklId != null) {
      try {
        final state = await a.watchState(_item);
        if (mounted) {
          setState(() {
            _listStatus = state.list;
            _watched = state.watchedEpisodes;
          });
        }
      } catch (_) {}
    }
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _toggleEpisode(EpisodeItem ep) async {
    if (!_loggedIn) {
      _snack('Entre com sua conta do Simkl para marcar episódios.');
      return;
    }
    final target = !_watched.contains(ep.key);
    setState(() => _busyEps.add(ep.key));
    try {
      await api.setEpisodeWatched(_item, ep, target);
      if (mounted) {
        setState(() => target ? _watched.add(ep.key) : _watched.remove(ep.key));
      }
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busyEps.remove(ep.key));
    }
  }

  Future<void> _setStatus(String status, String label) async {
    if (!_loggedIn) {
      _snack('Entre com sua conta do Simkl para usar suas listas.');
      return;
    }
    setState(() => _busyList = true);
    try {
      if (!_isSeries && status == 'completed') {
        await api.setMovieWatched(_item, true);
      } else {
        await api.setListStatus(_item, status);
      }
      if (mounted) setState(() => _listStatus = status);
      _snack('Marcado como $label no Simkl.');
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busyList = false);
    }
  }

  void _searchFor(String term) => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => SearchPage(initialQuery: term)),
  );

  String get _statusLabel => switch (_item.status) {
    'ended' => 'Finalizado',
    'airing' || 'returning series' => 'Em exibição',
    'upcoming' => 'Em breve',
    final s => s ?? '',
  };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final fanart = _item.fanartUrl;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            backgroundColor: Colors.black,
            expandedHeight: fanart == null ? null : (wide ? 320 : 220),
            pinned: true,
            title: Text(_item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            flexibleSpace: fanart == null
                ? null
                : FlexibleSpaceBar(
                    background: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          fanart,
                          fit: BoxFit.cover,
                          cacheWidth: 960,
                          errorBuilder: (_, _, _) =>
                              const ColoredBox(color: Color(0xFF161616)),
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.black45, Colors.transparent, Colors.black],
                              stops: [0, 0.4, 1],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          SliverToBoxAdapter(child: _header(context, wide)),
          if (_isSeries) ..._episodeSlivers(context),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, bool wide) {
    final url = _item.posterUrl;
    final posterW = wide ? 160.0 : 116.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: posterW,
                  height: posterW * 1.5,
                  color: const Color(0xFF161616),
                  child: url == null
                      ? const Center(child: Icon(Icons.movie_outlined, size: 48))
                      : Image.network(
                          url,
                          fit: BoxFit.cover,
                          cacheWidth: 320,
                          errorBuilder: (_, _, _) =>
                              const Center(child: Icon(Icons.image_not_supported_outlined)),
                        ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_item.title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      [
                        if (_item.year != null) '${_item.year}',
                        _item.typeLabel,
                        if (_item.rating != null) '★ ${_item.rating!.toStringAsFixed(1)}',
                        if (_item.epCount != null) '${_item.epCount} episódios',
                        if (_statusLabel.isNotEmpty) _statusLabel,
                        if (_listStatus != null) 'Na sua lista: ${_listLabel(_listStatus!)}',
                        if (_item.isSample) 'exemplo',
                      ].join(' · '),
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    if (_item.network != null ||
                        (_extras?.networks.isNotEmpty ?? false) ||
                        _item.studios.isNotEmpty ||
                        _item.director != null) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          // Serviço, estúdio e diretor clicáveis igual
                          // ao gênero: abre a Busca com o nome (a API
                          // não filtra catálogo por pessoa/estúdio).
                          for (final n in <String>{
                            if (_item.network != null) _item.network!,
                            ...?_extras?.networks,
                          })
                            ActionChip(
                              avatar: const Icon(Icons.tv, size: 14),
                              label: Text(n, style: const TextStyle(fontSize: 12)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _searchFor(n),
                            ),
                          for (final st in _item.studios)
                            ActionChip(
                              avatar: const Icon(Icons.business_outlined, size: 14),
                              label: Text(st, style: const TextStyle(fontSize: 12)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _searchFor(st),
                            ),
                          if (_item.director != null)
                            ActionChip(
                              avatar: const Icon(Icons.movie_outlined, size: 14),
                              label: Text(
                                _item.director!,
                                style: const TextStyle(fontSize: 12),
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _searchFor(_item.director!),
                            ),
                        ],
                      ),
                    ],
                    if (_item.genres.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final g in _item.genres)
                            ActionChip(
                              label: Text(g, style: const TextStyle(fontSize: 12)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => SearchPage(initialQuery: g),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: null,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('Assistir (em breve)'),
              ),
              FilledButton.tonalIcon(
                onPressed: null,
                icon: const Icon(Icons.list, size: 18),
                label: const Text('Fontes (em breve)'),
              ),
              PopupMenuButton<String>(
                enabled: !_busyList,
                tooltip: 'Adicionar à lista do Simkl',
                onSelected: (v) => _setStatus(v, _listLabel(v)),
                itemBuilder: (_) => [
                  for (final s in const [
                    ('plantowatch', 'Quero assistir'),
                    ('watching', 'Assistindo'),
                    ('completed', 'Assistido'),
                    ('hold', 'Em pausa'),
                    ('dropped', 'Abandonado'),
                  ])
                    PopupMenuItem(
                      value: s.$1,
                      child: Row(
                        children: [
                          Icon(
                            _listStatus == s.$1 ? Icons.check : Icons.bookmark_border,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(s.$2),
                        ],
                      ),
                    ),
                ],
                child: IgnorePointer(
                  child: OutlinedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: Text(
                      _listStatus == null ? 'Minha lista' : _listLabel(_listStatus!),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Text(
            _extras?.overview ??
                _item.overview ??
                'Sem sinopse por aqui ainda.',
          ),
          if (_extras != null && _extras!.cast.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'Elenco',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 148,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _extras!.cast.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final c = _extras!.cast[i];
                  return InkWell(
                    onTap: () => _searchFor(c.name),
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                    width: 84,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 84,
                            height: 84,
                            color: const Color(0xFF161616),
                            child: c.photoUrl == null
                                ? const Center(
                                    child: Icon(Icons.person_outline, size: 36),
                                  )
                                : Image.network(
                                    c.photoUrl!,
                                    fit: BoxFit.cover,
                                    cacheWidth: 185,
                                    errorBuilder: (_, _, _) => const Center(
                                      child: Icon(Icons.person_outline, size: 36),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                        if (c.character != null)
                          Text(
                            c.character!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white54,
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
        ],
      ),
    );
  }

  String _listLabel(String s) => switch (s) {
    'plantowatch' => 'Quero assistir',
    'watching' => 'Assistindo',
    'completed' => 'Assistido',
    'hold' => 'Em pausa',
    'dropped' => 'Abandonado',
    _ => s,
  };

  /// Episódios somente em carrossel horizontal de cards maiores,
  /// com seletor de temporada (decisão do Leandro testando).
  List<Widget> _episodeSlivers(BuildContext context) {
    if (_loadingEps) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    if (_epsError != null) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_epsError!, style: const TextStyle(color: Colors.redAccent)),
          ),
        ),
      ];
    }
    if (_episodes.isEmpty) return const [];
    final groups = <String, List<EpisodeItem>>{};
    for (final ep in _episodes) {
      final name = ep.isSpecial
          ? 'Especiais'
          : (_item.endpointType == 'anime'
                ? 'Episódios'
                : 'Temporada ${ep.season ?? 1}');
      groups.putIfAbsent(name, () => []).add(ep);
    }
    final selected = groups.containsKey(_season) ? _season! : groups.keys.first;
    final eps = groups[selected]!;
    final watchedCount = _episodes.where((e) => _watched.contains(e.key)).length;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final cardW = wide ? 280.0 : 240.0;
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(
            _loggedIn
                ? 'Episódios · $watchedCount de ${_episodes.length} assistidos'
                : 'Episódios',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      if (groups.length > 1)
        SliverToBoxAdapter(
          child: SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final name in groups.keys)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(name, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      selected: name == selected,
                      onSelected: (_) => setState(() => _season = name),
                    ),
                  ),
              ],
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: cardW * 9 / 16 + 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            itemCount: eps.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _episodeCard(context, eps[i], cardW),
          ),
        ),
      ),
    ];
  }

  Widget _episodeCard(BuildContext context, EpisodeItem ep, double cardW) {
    final watched = _watched.contains(ep.key);
    final busy = _busyEps.contains(ep.key);
    final date = ep.date;
    final primary = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: cardW,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: cardW,
                  height: cardW * 9 / 16,
                  color: const Color(0xFF161616),
                  child: ep.imgUrl == null
                      ? Center(
                          child: Text(
                            '${ep.number}',
                            style: TextStyle(color: primary, fontSize: 28),
                          ),
                        )
                      : Image.network(
                          ep.imgUrl!,
                          fit: BoxFit.cover,
                          cacheWidth: 420,
                          errorBuilder: (_, _, _) =>
                              Center(child: Text('${ep.number}')),
                        ),
                ),
              ),
              Positioned(
                right: 6,
                bottom: 6,
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: busy
                      ? const Padding(
                          padding: EdgeInsets.all(8),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: watched
                              ? 'Desmarcar assistido'
                              : 'Marcar assistido',
                          icon: Icon(
                            watched
                                ? Icons.check_circle
                                : Icons.check_circle_outline,
                            color: watched ? primary : Colors.white70,
                          ),
                          onPressed: ep.aired ? () => _toggleEpisode(ep) : null,
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${ep.number}. ${ep.title ?? 'Episódio ${ep.number}'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: watched ? Colors.white54 : null,
            ),
          ),
          Text(
            [
              if (!ep.aired) 'Ainda não saiu',
              if (date != null)
                '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}',
              if (ep.runtime != null) '${ep.runtime} min',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Colors.white54),
          ),
        ],
      ),
    );
  }
}
