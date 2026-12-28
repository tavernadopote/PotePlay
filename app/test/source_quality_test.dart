import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/app_version.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';

StreamSource _src(
  String title, {
  String? name,
  String? description,
  bool p2p = false,
  int? seeders,
  String? size,
}) {
  return StreamSource(
    addonId: 'a',
    addonName: 'Extensão A',
    name: name,
    title: title,
    description: description,
    url: p2p ? null : 'https://exemplo/v.mp4',
    infoHash: p2p ? '0123456789abcdef0123456789abcdef01234567' : null,
    seeders: seeders,
    sizeLabel: size,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await appSettings.loadForProfile('padrao');
  });

  group('detecção de qualidade', () {
    final cases = <String, SourceQuality>{
      'Filme.2024.2160p.WEB-DL': SourceQuality.q2160,
      'Addon 4K\nFilme UHD': SourceQuality.q2160,
      'Filme 3840x2160': SourceQuality.q2160,
      'Filme.1440p.WEB': SourceQuality.q1440,
      'Filme QHD': SourceQuality.q1440,
      'Filme.1080p.BluRay': SourceQuality.q1080,
      'Full HD dublado': SourceQuality.q1080,
      'Filme 1920x1080': SourceQuality.q1080,
      'Filme.720p.HDTV': SourceQuality.q720,
      'Filme HD': SourceQuality.q720,
      'Filme.480p.DVDRip': SourceQuality.q480,
      'Filme SD': SourceQuality.q480,
      'Filme.360p': SourceQuality.q360OrLess,
      'Filme.240p': SourceQuality.q360OrLess,
      'Filme.2024.HDCAM': SourceQuality.cam,
      // CAM vence a resolução citada: continua gravação de câmera.
      'Filme 1080p CAM': SourceQuality.cam,
      'Filme HDTS': SourceQuality.cam,
      'Filme gravação de câmera': SourceQuality.cam,
      'Filme.WEB-DL.x264-GRUPO': SourceQuality.unknown,
      '': SourceQuality.unknown,
    };
    for (final e in cases.entries) {
      test('"${e.key}" -> ${e.value.label}', () {
        expect(detectSourceQuality(e.key), e.value);
      });
    }

    test('usa o texto completo: name, title e description', () {
      final s = _src(
        'Filme sem resolução no título',
        name: 'Extensão',
        description: '👤 10 · 1.2 GB · 720p',
      );
      expect(s.quality, SourceQuality.q720);
    });
  });

  group('dublado/legendado', () {
    test('detecta sem inventar', () {
      expect(detectSourceLanguages('Filme dublado 1080p'), ['Dublado']);
      expect(detectSourceLanguages('Filme legendado'), ['Legendado']);
      expect(detectSourceLanguages('Filme DUAL 720p'), ['Dublado e legendado']);
      expect(detectSourceLanguages('Filme 1080p WEB-DL'), isEmpty);
    });
  });

  test('fonte guarda todos os campos que a extensão entrega', () {
    final s = StreamSource.fromJson(
      {
        'name': 'Extensão\n1080p',
        'title': 'Filme.2024.1080p.dublado.mkv\n👤 42 · 1.4 GB',
        'description': 'linha um\nlinha dois',
        'infoHash': '0123456789abcdef0123456789abcdef01234567',
        'fileIdx': 3,
        'sources': ['tracker:udp://tracker.exemplo:1337'],
        'subtitles': [
          {'url': 'https://exemplo/pt.srt', 'lang': 'pt'},
          {'url': 'https://exemplo/en.srt', 'lang': 'en'},
        ],
        'behaviorHints': {
          'filename': 'Filme.2024.1080p.dublado.mkv',
          'videoSize': 1503238553,
          'notWebReady': true,
          'bingeGroup': 'grupo-1',
          'proxyHeaders': {
            'request': {'User-Agent': 'Agente Y'},
          },
        },
      },
      addonId: 'a',
      addonName: 'Extensão A',
      addonLogo: 'https://exemplo/logo.png',
    );
    expect(s.addonLogo, 'https://exemplo/logo.png');
    expect(s.filename, 'Filme.2024.1080p.dublado.mkv');
    expect(s.videoSizeBytes, 1503238553);
    expect(s.sizeBytes, 1503238553);
    expect(s.notWebReady, isTrue);
    expect(s.bingeGroup, 'grupo-1');
    expect(s.trackerSources, ['tracker:udp://tracker.exemplo:1337']);
    expect(s.subtitleLangs, ['pt', 'en']);
    expect(s.fileIdx, 3);
    expect(s.seeders, 42);
    expect(s.quality, SourceQuality.q1080);
    expect(s.languageLabels, ['Dublado']);
    // Título completo, todas as linhas — nada cortado na primeira.
    expect(s.fullTitle, 'Filme.2024.1080p.dublado.mkv\n👤 42 · 1.4 GB');
    expect(s.displayTitle, 'Filme.2024.1080p.dublado.mkv');
  });

  group('filtro e prioridade', () {
    final sources = [
      _src('Filme 720p', size: '800 MB'),
      _src('Filme 2160p', size: '8 GB'),
      _src('Filme 1080p CAM'),
      _src('Filme 1080p', size: '1.4 GB'),
      _src('Filme sem info'),
    ];

    test('melhor qualidade: maior resolução primeiro, CAM por último', () {
      final r = filterAndSortSources(
        sources,
        allowed: {...SourceQuality.values},
        priority: SourcePriority.quality,
      );
      expect(r.hidden, 0);
      expect(r.visible.map((s) => s.quality), [
        SourceQuality.q2160,
        SourceQuality.q1080,
        SourceQuality.q720,
        SourceQuality.unknown,
        SourceQuality.cam,
      ]);
    });

    test('desmarcar 4K e CAM esconde só elas (teto é escolha)', () {
      final allowed = {...SourceQuality.values}
        ..remove(SourceQuality.q2160)
        ..remove(SourceQuality.cam);
      final r = filterAndSortSources(
        sources,
        allowed: allowed,
        priority: SourcePriority.quality,
      );
      expect(r.hidden, 2);
      expect(r.visible.first.quality, SourceQuality.q1080);
      // Mostrar mesmo assim traz de volta, ainda ordenado.
      final shown = filterAndSortSources(
        sources,
        allowed: allowed,
        priority: SourcePriority.quality,
        showHidden: true,
      );
      expect(shown.visible, hasLength(5));
      expect(shown.hidden, 2);
    });

    test('tudo desligado: nada visível, tudo contado como escondido', () {
      final r = filterAndSortSources(
        sources,
        allowed: {},
        priority: SourcePriority.quality,
      );
      expect(r.visible, isEmpty);
      expect(r.hidden, sources.length);
      // É daqui que o Assistir automático cai pra melhor disponível.
      final fallback = filterAndSortSources(
        sources,
        allowed: {},
        priority: SourcePriority.quality,
        showHidden: true,
      );
      expect(fallback.visible.first.quality, SourceQuality.q2160);
    });

    test('melhor sinal: HTTP primeiro, P2P por seeders, menor arquivo', () {
      final mixed = [
        _src('P2P 1080p', p2p: true, seeders: 10, size: '1 GB'),
        _src('HTTP 720p grande', size: '2 GB'),
        _src('P2P 720p', p2p: true, seeders: 500, size: '900 MB'),
        _src('HTTP 1080p pequeno', size: '700 MB'),
      ];
      final r = filterAndSortSources(
        mixed,
        allowed: {...SourceQuality.values},
        priority: SourcePriority.signal,
      );
      expect(r.visible.map((s) => s.displayTitle), [
        'HTTP 1080p pequeno',
        'HTTP 720p grande',
        'P2P 720p',
        'P2P 1080p',
      ]);
    });

    test('seeders mínimos: só torrent é cortado, HTTP fica', () {
      final sem = _src('P2P 0', p2p: true, seeders: 0);
      final poucos = _src('P2P 4', p2p: true, seeders: 4);
      final muitos = _src('P2P 40', p2p: true, seeders: 40);
      final semDeclaracao = _src('P2P ?', p2p: true);
      final http = _src('HTTP');
      // Qualquer: ninguém sai.
      for (final s in [sem, poucos, muitos, semDeclaracao, http]) {
        expect(sourcePassesMinSeeders(s, 0), isTrue);
      }
      // Com seeders (1+): 0 e sem declaração saem, HTTP fica.
      expect(sourcePassesMinSeeders(sem, 1), isFalse);
      expect(sourcePassesMinSeeders(semDeclaracao, 1), isFalse);
      expect(sourcePassesMinSeeders(poucos, 1), isTrue);
      expect(sourcePassesMinSeeders(http, 1), isTrue);
      // Mínimo maior corta quem está abaixo, HTTP continua.
      expect(sourcePassesMinSeeders(poucos, 10), isFalse);
      expect(sourcePassesMinSeeders(muitos, 10), isTrue);
      expect(sourcePassesMinSeeders(http, 100), isTrue);
    });

    test('mais seeders: quantidade manda, HTTP por último', () {
      final mixed = [
        _src('HTTP 1080p', size: '700 MB'),
        _src('P2P 2 seeders', p2p: true, seeders: 2, size: '40 MB'),
        _src('P2P sem declaração', p2p: true, size: '40 MB'),
        _src('P2P 500 grande', p2p: true, seeders: 500, size: '2 GB'),
        _src('P2P 500 pequeno', p2p: true, seeders: 500, size: '900 MB'),
        _src('P2P 0 seeders', p2p: true, seeders: 0, size: '40 MB'),
      ]..sort(compareSourcesBySeeders);
      expect(mixed.map((s) => s.displayTitle), [
        // Empate em 500: arquivo menor primeiro.
        'P2P 500 pequeno',
        'P2P 500 grande',
        'P2P 2 seeders',
        'P2P 0 seeders',
        'P2P sem declaração',
        'HTTP 1080p',
      ]);
    });

    test('empate mantém a ordem de chegada (hierarquia)', () {
      final same = [_src('Primeira 1080p'), _src('Segunda 1080p')];
      final r = filterAndSortSources(
        same,
        allowed: {...SourceQuality.values},
        priority: SourcePriority.quality,
      );
      expect(r.visible.map((s) => s.displayTitle), [
        'Primeira 1080p',
        'Segunda 1080p',
      ]);
    });
  });

  test('qualidades e prioridade persistem por perfil', () async {
    final settings = AppSettings();
    await settings.loadForProfile('padrao');
    expect(settings.allowedQualities, {...SourceQuality.values});
    expect(settings.sourcePriority, SourcePriority.quality);
    settings.setQualityAllowed(SourceQuality.q2160, false);
    settings.setQualityAllowed(SourceQuality.cam, false);
    settings.setSourcePriority(SourcePriority.signal);
    // Espera as gravações assíncronas assentarem.
    await Future<void>.delayed(Duration.zero);

    final reloaded = AppSettings();
    await reloaded.loadForProfile('padrao');
    expect(reloaded.allowedQualities, isNot(contains(SourceQuality.q2160)));
    expect(reloaded.allowedQualities, isNot(contains(SourceQuality.cam)));
    expect(reloaded.allowedQualities, contains(SourceQuality.q1080));
    expect(reloaded.sourcePriority, SourcePriority.signal);

    // Outro perfil não herda: volta ao padrão tudo ligado.
    final other = AppSettings();
    await other.loadForProfile('outro');
    expect(other.allowedQualities, {...SourceQuality.values});
    expect(other.sourcePriority, SourcePriority.quality);
  });

  test('diagnóstico copiável junta versão, motor e configurações', () {
    final settings = AppSettings()
      ..lastPlaybackDiagnostic = 'codec h264 · hwdec vaapi · fps 24'
      ..setQualityAllowed(SourceQuality.cam, false);
    final report = settings.diagnosticReport(
      'Motor de vídeo: libmpv v0.38 · ffmpeg 7.1',
    );
    expect(report, contains('PotePlay $appVersion'));
    expect(report, contains('libmpv v0.38 · ffmpeg 7.1'));
    expect(report, contains('Motor escolhido: Interno'));
    expect(report, contains('Decodificador: Placa de vídeo'));
    expect(report, contains('Qualidade de reprodução: Automática'));
    expect(report, contains('Sincronia de vídeo: audio'));
    expect(report, contains('Última reprodução: codec h264'));
    expect(report, isNot(contains('CAM/TS')));
  });

  testWidgets('dados da fonte mostram tudo, sem cortar', (tester) async {
    final s = StreamSource.fromJson(
      {
        'name': 'Extensão\n1080p',
        'title': 'Filme.2024.1080p.dublado.mkv\n👤 42 · 1.4 GB',
        'description': 'descrição completa\nda extensão',
        'infoHash': '0123456789abcdef0123456789abcdef01234567',
        'fileIdx': 3,
        'behaviorHints': {'filename': 'Filme.2024.1080p.dublado.mkv'},
      },
      addonId: 'a',
      addonName: 'Extensão A',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showSourceData(context, s),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Dados da fonte'), findsOneWidget);
    expect(find.textContaining('1080p'), findsWidgets);
    expect(find.textContaining('descrição completa'), findsWidgets);
    expect(find.textContaining('0123456789abcdef'), findsWidgets);
    expect(find.text('3'), findsOneWidget); // fileIdx
    expect(find.textContaining('Dublado'), findsWidgets);
  });

  testWidgets('configurações: cada qualidade liga/desliga sozinha', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Player e fontes'),
      200,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      ),
    );
    await Scrollable.ensureVisible(tester.element(find.text('Player e fontes').first), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Player e fontes').first);
    await tester.pumpAndSettle();
    // Chips compactos lado a lado, um por qualidade, todos ligados.
    // ("Só modificadas" da lista de pastas virou ícone, não chip.)
    expect(find.byType(FilterChip), findsNWidgets(SourceQuality.values.length));
    for (final label in [
      '4K',
      '1440p',
      '1080p',
      '720p',
      '480p',
      '360p ou menor',
      'CAM/TS',
      'Sem informação',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Hierarquia das fontes'), findsOneWidget);
    expect(find.text('1. Idioma'), findsOneWidget);
    expect(find.text('2. Qualidade'), findsOneWidget);
    expect(find.text('3. Sinal'), findsOneWidget);
    // Desliga só o CAM; o resto continua ligado.
    await Scrollable.ensureVisible(
      tester.element(find.text('CAM/TS')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('CAM/TS'));
    await tester.pumpAndSettle();
    expect(appSettings.allowedQualities, isNot(contains(SourceQuality.cam)));
    expect(appSettings.allowedQualities, contains(SourceQuality.q2160));
  });

  testWidgets('sobre: copiar diagnóstico vai pra área de transferência', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Sobre'),
      200,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      ),
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Sobre').first),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sobre').first);
    await tester.pumpAndSettle();
    // Pasta aberta em tela própria: o botão mora mais abaixo
    // na lista do conteúdo, rola até ele.
    await tester.scrollUntilVisible(
      find.text('Copiar diagnóstico'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Copiar diagnóstico'), findsOneWidget);
    await tester.tap(find.text('Copiar diagnóstico'));
    await tester.pumpAndSettle();
    expect(copied, isNotNull);
    expect(copied, contains('PotePlay $appVersion'));
    expect(copied, contains('Motor de vídeo:'));
    expect(copied, contains('Última reprodução:'));
    expect(find.text('Copiado!'), findsOneWidget);
  });
}
