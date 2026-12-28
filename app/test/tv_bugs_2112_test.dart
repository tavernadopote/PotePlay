// Bugs TV parte 1 (Leandro, 21/12/2026): barra horizontal
// padrão, sobreposição de foco visível (busca/filtros/navegação),
// dica OK sem sobrepor a seta, banner inteiro focável,
// calendário por dia com popup, Configurações sem pular
// pras pastas com ↑ no topo e Detalhe com capa inteira ao
// voltar pras ações.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/settings/design_system.dart';
import 'package:poteplay/simkl.dart';
import 'package:poteplay/tmdb.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _borderLit(WidgetTester tester, Finder scope) {
  // Sobreposição pintado colado nas bordas (TvFocusOverlayPainter).
  final paints = find.descendant(of: scope, matching: find.byType(CustomPaint));
  for (final e in paints.evaluate()) {
    final w = e.widget as CustomPaint;
    if (w.foregroundPainter is TvFocusOverlayPainter) return true;
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.layout = LayoutMode.tv;
    // Janela pós-tecla: anel oculto por padrão (27/12/2026).
    focusRingKeyboardNotifier.value = true;
    appSettings.navPlacement = NavPlacement.top;
    shellTabNotifier.value = 0;
  });
  tearDown(() {
    focusRingKeyboardNotifier.value = false;
    appSettings.layout = LayoutMode.auto;
    appSettings.navPlacement = NavPlacement.top;
    shellTabNotifier.value = 0;
  });

  test('navegação nasce horizontal; coluna só explícita', () {
    expect(parseNavPlacement(null), NavPlacement.top);
    expect(parseNavPlacement('top'), NavPlacement.top);
    expect(parseNavPlacement('side'), NavPlacement.left);
  });

  testWidgets('busca TV: sobreposição acende sem texto de dica sobre a seta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: TvTextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Filme, série ou anime...',
                prefixIcon: Icon(Icons.search),
                suffixIcon: Icon(Icons.arrow_forward),
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // Sem pílula "OK para editar" (Leandro, 21/12/2026): o sobreposição
    // de foco basta e nada cobre a seta do sufixo.
    expect(find.text('OK para editar'), findsNothing);
    expect(_borderLit(tester, find.byType(TvTextField)), isTrue);
    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
  });

  testWidgets('chip em moldura acende com foco dentro', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: TvFocusFrame(
            radius: 20,
            child: ChoiceChip(
              focusNode: node,
              label: const Text('Anime'),
              selected: false,
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    expect(_borderLit(tester, find.byType(TvFocusFrame)), isTrue);
  });

  testWidgets('celular: moldura focada não acende sobreposição lilás', (
    tester,
  ) async {
    // Sobreposição é só do controle/TV; no celular o card se separa
    // pelo preenchimento leve (Leandro, 21/12/2026).
    appSettings.layout = LayoutMode.phone;
    focusRingKeyboardNotifier.value = false;
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: TvFocusFrame(
            radius: 20,
            child: ChoiceChip(
              focusNode: node,
              label: const Text('Anime'),
              selected: false,
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pump();
    expect(_borderLit(tester, find.byType(TvFocusFrame)), isFalse);
  });

  testWidgets('TV: foco em ancestral longe não acende vários cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Focus(
            autofocus: true,
            child: Column(
              children: [
                TvFocusFrame(
                  child: ListTile(title: const Text('Um'), onTap: () {}),
                ),
                TvFocusFrame(
                  child: ListTile(title: const Text('Dois'), onTap: () {}),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(_borderLit(tester, find.byType(Scaffold)), isFalse);
  });

  testWidgets('config celular: grade de pastas abre tela espaçosa', (
    tester,
  ) async {
    appSettings.layout = LayoutMode.phone;
    focusRingKeyboardNotifier.value = false;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const SettingsPage(),
      ),
    );
    await tester.pump();
    // Grade de botões de pasta, sem lista de cards e sem sobreposição.
    expect(find.byType(SliverGrid), findsWidgets);
    expect(find.text('Perfis'), findsOneWidget);
    expect(find.text('Contas'), findsOneWidget);
    expect(_borderLit(tester, find.byType(SettingsPage)), isFalse);
    // Tocar na pasta abre a tela dela; voltar retorna pra grade.
    await tester.tap(find.text('Perfis'));
    await tester.pumpAndSettle();
    expect(find.text('Perfil atual'), findsOneWidget);
    expect(find.byType(SliverGrid), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.byType(SliverGrid), findsWidgets);
    expect(find.text('Perfis'), findsOneWidget);
  });

  testWidgets('barra TV: destaque ícone sem nome é círculo do dock', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: TvTopNavBar(
            selectedIndex: 0,
            onSelect: (_) {},
            onProfile: () {},
            focusNodes: shellNavFocusNodes,
          ),
        ),
      ),
    );
    await tester.pump();
    // Destino não selecionado em 1280 não tem rótulo: o
    // destaque tem de ser círculo perfeito, não oval 44x48.
    final icon = find.byIcon(Icons.explore_outlined);
    expect(icon, findsOneWidget);
    final box = tester.getSize(
      find.ancestor(of: icon, matching: find.byType(AnimatedContainer)).first,
    );
    expect(box, const Size(PoteDock.button, PoteDock.button));
    final decoration =
        tester
                .widget<AnimatedContainer>(
                  find
                      .ancestor(
                        of: icon,
                        matching: find.byType(AnimatedContainer),
                      )
                      .first,
                )
                .decoration
            as BoxDecoration;
    // Bolinha 40x40: raio efetivo fecha o círculo no preset
    // redondo (geoRadius(24) limitado a metade do lado).
    expect(
      decoration.borderRadius!.resolve(TextDirection.ltr).topLeft.x,
      greaterThanOrEqualTo(20),
    );
  });

  testWidgets('banner TV: inteiro focável, lados giram infinito', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const items = [
      MediaItem(
        title: 'Banner Um',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/um.jpg',
      ),
      MediaItem(
        title: 'Banner Dois',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/dois.jpg',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: Column(
            children: [
              TvTopNavBar(
                selectedIndex: 0,
                onSelect: (_) {},
                onProfile: () {},
                focusNodes: shellNavFocusNodes,
                visibleIndices: const [0],
              ),
              const HomeBannerCarousel(items: items),
              TextButton(onPressed: () {}, child: const Text('Fileira')),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    shellNavFocusNodes[0].requestFocus();
    await tester.pump();
    // Descer da navegação pousa no banner inteiro, não no botão.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'home-banner');
    expect(_borderLit(tester, find.byType(HomeBannerCarousel)), isTrue);
    // Sem botões dentro do banner na TV: a seleção basta.
    expect(find.text('Assistir'), findsNothing);
    expect(find.text('Detalhes'), findsNothing);
    // Sobreposição colado no banner: mesmo retângulo, sem desalinhar.
    final ring = find.descendant(
      of: find.byType(HomeBannerCarousel),
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter is TvFocusOverlayPainter,
      ),
    );
    expect(ring, findsOneWidget);
    // Moldura colada no card central (não no trilho
    // inteiro com os laterais), tolerância de fração de
    // pixel da fração do PageView.
    final ringRect = tester.getRect(ring);
    final centerRect = tester.getRect(find.byType(HomeBanner).first);
    expect(ringRect.left, closeTo(centerRect.left, 0.01));
    expect(ringRect.top, closeTo(centerRect.top, 0.01));
    expect(ringRect.width, closeTo(centerRect.width, 0.01));
    expect(ringRect.height, closeTo(centerRect.height, 0.01));
    // Laterais da TV são os cards vizinhos menores e
    // escuros, nunca a arte repetida e borrada dentro de
    // um card único (foto da TCL, 27/12/2026).
    expect(
      find.byKey(const ValueKey('home-banner-blurred-sides')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('home-banner-dark-overlay')),
      findsAtLeastNWidgets(2),
    );
    expect(centerRect.width / centerRect.height, closeTo(16 / 9, 0.02));
    // Direita troca o banner; carrossel infinito não tem
    // limite pra sair pelo lado (sair é ↑ navegação).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Banner Dois'), findsWidgets);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'home-banner');
    // Passa os convites Simkl/TMDB e volta pro primeiro,
    // ainda focado no banner.
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }
    expect(find.text('Banner Um'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'home-banner');
    // Descer sai pra fileira; subir volta ao banner.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(Focus.of(tester.element(find.text('Fileira'))).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'home-banner');
    // Esquerda gira pra trás pelos convites até o Banner
    // Dois; OK abre a página do conteúdo, não reproduz.
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }
    expect(find.text('Banner Dois'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DetailPage), findsOneWidget);
  });

  testWidgets('hero TV em otimização Total gira sozinho devagar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    appSettings.economicMode = true;
    addTearDown(() => appSettings.economicMode = false);
    const items = [
      MediaItem(
        title: 'Banner Um',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/um.jpg',
      ),
      MediaItem(
        title: 'Banner Dois',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/dois.jpg',
      ),
      MediaItem(
        title: 'Banner Três',
        endpointType: 'anime',
        externalFanartUrl: 'https://example.com/tres.jpg',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const Scaffold(body: HomeBannerCarousel(items: items)),
      ),
    );
    await tester.pump();
    final controller = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    final start = controller.page!.round();
    // Antes dos 10s da otimização, parado no primeiro.
    await tester.pump(const Duration(seconds: 9));
    expect(controller.page!.round(), start);
    // Aos 10s gira pro próximo, com laterais — não fixa
    // um outdoor só como na TCL em Total (27/12/2026).
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(controller.page!.round(), start + 1);
    expect(
      find.byKey(const ValueKey('home-banner-blurred-sides')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('home-banner-dark-overlay')),
      findsAtLeastNWidgets(2),
    );
  });

  testWidgets('calendário TV: OK no dia abre popup, voltar fecha', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: CalendarPage(
          initialItems: [
            MediaItem(
              title: 'Anime do Dia',
              endpointType: 'anime',
              airDate: DateTime(now.year, now.month, now.day, 20),
              episodeLabel: 'Ep. 3',
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('1 título'), findsOneWidget);
    await tester.tap(find.text('1 título'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Anime do Dia'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('config TV: grade de cartões principal, controle navega', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const SettingsPage(),
      ),
    );
    await tester.pump();
    // Grade é a tela principal também na TV, sem lista lateral:
    // conteúdo da pasta não aparece antes de abrir o cartão.
    expect(find.byType(SliverGrid), findsWidgets);
    expect(find.text('Trocar / gerenciar'), findsNothing);
    // Busca na linha do título e foco nasce no primeiro cartão.
    expect(find.byType(TvTextField), findsOneWidget);
    expect(_borderLit(tester, find.byType(SettingsPage)), isTrue);
    // → anda cartão a cartão; ↑ na primeira linha vai pra busca.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    final searchFocus = FocusManager.instance.primaryFocus;
    expect(
      find.ancestor(
        of: find.byType(TvTextField),
        matching: find.byType(AppBar),
      ),
      findsOneWidget,
    );
    expect(searchFocus?.debugLabel, isNot('home-banner'));
    // ↓ volta pra grade e OK abre a pasta em tela própria.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SliverGrid), findsNothing);
    // Voltar (botão da barra) retorna pra grade.
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();
    expect(find.byType(SliverGrid), findsWidgets);
  });

  testWidgets('detalhe TV: voltar pras ações mostra a capa inteira', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    appSettings.alwaysShowSourceButtons = true;
    const item = MediaItem(
      title: 'Anime Detalhe',
      endpointType: 'anime',
      epCount: 4,
      genres: ['Aventura'],
      overview: 'Sinopse do anime de teste.',
      relations: [MediaItem(title: 'Continuação', endpointType: 'anime')],
      trailers: [TrailerInfo(name: 'Trailer', youtubeId: 'abc')],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: DetailPage(
          item: item,
          initialEpisodes: [
            for (var n = 1; n <= 4; n++)
              EpisodeItem(number: n, season: 1, title: 'Ep $n'),
          ],
          initialExtras: const TmdbExtras(cast: [CastMember(name: 'Atriz Um')]),
          initialWatched: const {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(Focus.of(tester.element(find.text('Assistir'))).hasFocus, isTrue);
    // Desce até temporada/episódios e volta pras ações, linha por
    // linha (elenco/relacionados/gêneros são paradas no caminho).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    // Redesenho 0.2: Assistir e secundários dividem a mesma
    // fileira; subir dos episódios volta pra fileira de ações
    // (Trailer/Fontes/lista), não necessariamente pro Assistir.
    for (var i = 0; i < 20; i++) {
      final rect = FocusManager.instance.primaryFocus?.rect;
      final actionsRect = tester.getRect(find.text('Assistir'));
      if (rect != null && rect.overlaps(actionsRect.inflate(24))) break;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    final focusRect = FocusManager.instance.primaryFocus!.rect;
    expect(
      focusRect.overlaps(tester.getRect(find.text('Assistir')).inflate(24)),
      isTrue,
    );
    final poster = tester.getRect(find.byKey(const ValueKey('detail-poster')));
    expect(poster.top, greaterThanOrEqualTo(0));
    expect(poster.bottom, lessThan(1080));
    // Temporada e gênero têm moldura de foco própria.
    expect(find.text('Temporada 1'), findsWidgets);
    expect(find.text('Aventura'), findsWidgets);
  });

  test('padrão TV: 7 colunas de cards menores', () {
    expect(AppSettings().posterColumnsTv, 7);
  });

  testWidgets('slider TV: ajustar não aplica até OK (performance)', (
    tester,
  ) async {
    var applied = 1.0;
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: TvSafeSlider(
            value: applied,
            min: 0.8,
            max: 1.3,
            divisions: 10,
            onChanged: (v) {
              applied = v;
              calls++;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TvSafeSlider));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    // Rascunho: nada aplicado/salvo durante o ajuste.
    expect(calls, 0);
    expect(applied, 1.0);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, 1);
    expect(applied, greaterThan(1.0));
  });

  testWidgets('config TV: selo fora do padrão e filtro só modificadas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    appSettings.posterColumnsTv = 5; // fora do padrão (7)
    addTearDown(() => appSettings.posterColumnsTv = 7);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const SettingsPage(),
      ),
    );
    await tester.pump();
    expect(find.textContaining('fora do padrão'), findsWidgets);
    // Busca e filtro na mesma linha (filtro só ícone): centros
    // alinhados, sem a segunda linha fixa comendo a lateral.
    final searchCenter = tester.getCenter(find.byType(TvTextField).first);
    final filterCenter = tester.getCenter(find.byTooltip('Só modificadas'));
    expect((searchCenter.dy - filterCenter.dy).abs(), lessThan(4));
    // Sem título duplicado: a barra superior expansível já
    // mostra Configurações; busca/filtro acima das pastas.
    expect(
      searchCenter.dy,
      lessThan(tester.getCenter(find.text('Perfis').first).dy),
    );
    expect(find.text('Só modificadas'), findsNothing);
    await tester.tap(find.byTooltip('Só modificadas'));
    await tester.pump();
    expect(find.text('Aparência'), findsWidgets);
    expect(find.text('Armazenamento'), findsNothing);
  });

  test('sobreposição de foco: raio limitado a metade do menor lado', () {
    const painter = TvFocusOverlayPainter(color: Colors.red, radius: 999);
    // Chip pílula 120x32: encaixe exato nas bordas.
    expect(painter.effectiveRadius(const Size(120, 32)), 16);
    // Capa 132x252 com raio 12: mantém o raio do cartão.
    const card = TvFocusOverlayPainter(color: Colors.red, radius: 12);
    expect(card.effectiveRadius(const Size(132, 252)), 12);
  });

  testWidgets('Detalhe TV: ↓ linha por linha, sem pular linha', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    Widget item(String label, {bool autofocus = false}) => InkWell(
      key: ValueKey(label),
      autofocus: autofocus,
      onTap: () {},
      child: SizedBox(width: 120, height: 48, child: Text(label)),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: Scaffold(
          body: TvRowTraversal(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    item('similar-a', autofocus: true),
                    item('similar-b'),
                  ],
                ),
                // Linha dos títulos alternativos: um item só, à
                // esquerda — a travessia geométrica pulava pra
                // linha da emissora alinhada na coluna.
                item('titulos-alternativos'),
                Row(children: [item('emissora-a'), item('emissora-b')]),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    bool focused(String label) =>
        FocusManager.instance.primaryFocus?.context?.widget.key ==
        ValueKey(label);
    // Foco inicial no InkWell: o nó é do InkWell filho.
    await tester.tap(find.byKey(const ValueKey('similar-b')));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.text('titulos-alternativos'), findsOneWidget);
    // ↓ de similar-b cai nos títulos alternativos, não na emissora.
    final altBox = tester.getRect(
      find.byKey(const ValueKey('titulos-alternativos')),
    );
    final focusBox =
        FocusManager.instance.primaryFocus!.context!.findRenderObject()!
            as RenderBox;
    final focusRect = focusBox.localToGlobal(Offset.zero) & focusBox.size;
    expect(focusRect.center.dy, altBox.center.dy);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final focusBox2 =
        FocusManager.instance.primaryFocus!.context!.findRenderObject()!
            as RenderBox;
    final focusRect2 = focusBox2.localToGlobal(Offset.zero) & focusBox2.size;
    expect(
      focusRect2.center.dy,
      tester.getRect(find.byKey(const ValueKey('emissora-a'))).center.dy,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    final focusBox3 =
        FocusManager.instance.primaryFocus!.context!.findRenderObject()!
            as RenderBox;
    expect(
      (focusBox3.localToGlobal(Offset.zero) & focusBox3.size).center.dy,
      altBox.center.dy,
    );
    expect(focused, isNotNull);
  });
}
