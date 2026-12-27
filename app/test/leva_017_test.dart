// Leva 0.1.7 (21/12/2026): modelo de card unificado —
// card compacto (título dentro da capa) vale na Home
// (carrossel), Descobrir e páginas de conteúdo; antes só
// a grade respeitava e a Home ficava diferente.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appSettings.contentViewMode = ContentViewMode.confortavel;
    appSettings.layout = LayoutMode.phone;
  });
  tearDown(() {
    appSettings.contentViewMode = ContentViewMode.confortavel;
    appSettings.layout = LayoutMode.auto;
  });

  test('rótulos do modelo de card', () {
    expect(ContentViewMode.confortavel.label, 'Card confortável');
    expect(ContentViewMode.compacta.label, 'Card compacto');
    expect(ContentViewMode.lista.label, 'Lista detalhada');
  });

  const item = MediaItem(
    title: 'Titulo Modelo Card',
    endpointType: 'movies',
    simklId: 7,
    year: 2024,
    rating: 8.0,
  );

  testWidgets('card compacto no carrossel da Home: título dentro, '
      'altura menor', (tester) async {
    appSettings.contentViewMode = ContentViewMode.compacta;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: PosterCard(item: item, adaptiveWidth: 150),
          ),
        ),
      ),
    );
    await tester.pump();
    // Título uma vez só (dentro da capa, sem bloco embaixo).
    expect(find.text('Titulo Modelo Card'), findsOneWidget);
    final size = tester.getSize(find.byType(PosterCard));
    expect(
      size.height,
      posterCardHeight(150, CardImageFormat.poster, compact: true),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('card compacto: degradê do título recortado no raio '
      'da capa', (tester) async {
    appSettings.contentViewMode = ContentViewMode.compacta;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: PosterCard(item: item, adaptiveWidth: 150),
          ),
        ),
      ),
    );
    await tester.pump();
    // Recorte único da capa inteira (27/12/2026): o degradê
    // quadrado vazava ponta nos cantos inferiores porque só
    // o pôster tinha ClipRRect. Agora título/degradê, selos
    // e progresso moram dentro do mesmo recorte arredondado.
    final clip = tester.widget<ClipRRect>(
      find.byKey(const ValueKey('poster-clip')),
    );
    expect(
      clip.borderRadius,
      BorderRadius.circular(appSettings.geoRadius(10)),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('poster-clip')),
        matching: find.text('Titulo Modelo Card'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('card confortável no carrossel: título embaixo, '
      'altura padrão', (tester) async {
    appSettings.contentViewMode = ContentViewMode.confortavel;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: PosterCard(item: item, adaptiveWidth: 150),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Titulo Modelo Card'), findsOneWidget);
    final size = tester.getSize(find.byType(PosterCard));
    expect(
      size.height,
      posterCardHeight(150, CardImageFormat.poster, compact: false),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('grade compacta: célula na altura exata do card', (tester) async {
    appSettings.contentViewMode = ContentViewMode.compacta;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PosterGrid(items: [item])),
      ),
    );
    await tester.pump();
    final size = tester.getSize(find.byType(PosterCard));
    expect(
      size.height,
      posterCardHeight(size.width, CardImageFormat.poster, compact: true),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('selos menores no card compacto', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SourcePill(item: item),
              SourcePill(item: item, compact: true),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final pills = find.byKey(const ValueKey('poster-source-pill'));
    expect(pills, findsNWidgets(2));
    expect(tester.getSize(pills.first).height, 26);
    expect(tester.getSize(pills.last).height, 24);
  });

  testWidgets('altura reservada da fileira acompanha o modelo', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    appSettings.layout = LayoutMode.auto;
    appSettings.contentViewMode = ContentViewMode.confortavel;
    expect(
      homeRowPlaceholderHeight(ctx),
      posterCardHeight(150, CardImageFormat.poster, compact: false) + 14,
    );
    appSettings.contentViewMode = ContentViewMode.compacta;
    expect(
      homeRowPlaceholderHeight(ctx),
      posterCardHeight(150, CardImageFormat.poster, compact: true) + 14,
    );
  });
}
