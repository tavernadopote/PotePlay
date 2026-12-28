import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart' show posterDecodeWidth;
import 'package:poteplay/settings/design_system.dart';

void main() {
  group('tokens onda 1', () {
    test('margem de página: 16 estreito, 24 largo e TV', () {
      expect(PoteSpace.pageMargin(width: 400, tv: false), 16);
      expect(PoteSpace.pageMargin(width: 1280, tv: false), 24);
      expect(PoteSpace.pageMargin(width: 400, tv: true), 24);
    });

    test('escala tipográfica completa com fontScale e piso 12', () {
      final t = PoteType.textTheme(1.25);
      expect(t.titleLarge!.fontSize, 25);
      expect(t.bodyMedium!.fontSize, 13 * 1.25);
      expect(t.labelSmall!.fontSize, greaterThanOrEqualTo(12));
      expect(t.displayLarge!.fontSize, 50);
      final base = PoteType.textTheme(1);
      for (final s in [
        base.displayLarge,
        base.headlineMedium,
        base.titleMedium,
        base.bodySmall,
        base.labelSmall,
      ]) {
        expect(s!.fontSize, greaterThanOrEqualTo(PoteType.minSize));
      }
    });

    test('orçamento de blur e decode minúsculo', () {
      expect(PoteBlur.maxPerScreen, 2);
      expect(PoteBlur.adultDecodeWidth, lessThan(48));
      expect(PoteBlur.tinyDecodeWidth, lessThan(96));
      // Decode minúsculo esticado amostra bicúbico: com a
      // amostragem simples cada pixel virava um
      // quadradinho sobre o borrão da capa adulta
      // (Leandro, 28/12/2026, grade no PC).
      expect(PoteBlur.tinyFilterQuality, FilterQuality.high);
    });
  });

  group('RamPlan com consumidor', () {
    test('posterDecodeWidth respeita o teto do plano', () {
      expect(
        posterDecodeWidth(
          displayWidth: 200,
          devicePixelRatio: 2,
          performance: false,
        ),
        342,
      );
      expect(
        posterDecodeWidth(
          displayWidth: 200,
          devicePixelRatio: 2,
          performance: false,
          planCap: 185,
        ),
        185,
      );
    });

    test('preferredMaxHeight 720 aperta a fila automática', () {
      StreamSource src(String name) => StreamSource(
        addonId: 'a',
        addonName: 'A',
        name: name,
        url: 'https://x/$name.mkv',
      );
      final mixed = [src('1080p'), src('720p')];
      expect(
        capSourcesForWeakTv(mixed, preferredMaxHeight: 720).map((s) => s.name),
        ['720p'],
      );
      expect(
        capSourcesForWeakTv(mixed, preferredMaxHeight: 1080).map((s) => s.name),
        ['1080p', '720p'],
      );
    });
  });

  testWidgets('vidro fingido e componentes sem BackdropFilter', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Scaffold(
          body: ListView(
            children: [
              const PageHeader(title: 'Título', subtitle: 'sub'),
              SearchFilterBar(
                searchField: const TextField(),
                onFilters: () {},
                activeFilters: 2,
              ),
              const ChipRow(
                children: [
                  ChoiceChip(label: Text('Todos'), selected: true),
                  ChoiceChip(label: Text('Filmes'), selected: false),
                ],
              ),
              const SectionHeader(title: 'Seção'),
              PoteButton(label: 'Assistir', onPressed: () {}),
              PoteButton(label: 'Detalhes', primary: false, onPressed: () {}),
              const PotePanel(child: Text('painel')),
              const FakeGlassSurface(child: Text('campo')),
              const SizedBox(
                height: 200,
                child: PoteStateView.empty(message: 'Nada aqui.'),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Título'), findsOneWidget);
    expect(find.text('Filtros'), findsOneWidget);
    expect(find.text('Nada aqui.'), findsOneWidget);
  });
}
