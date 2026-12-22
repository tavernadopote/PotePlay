// Regressão 17/12/2026: abrir canal tem o mesmo gate + tela
// de carregamento do Assistir (clique repetido empilhava
// players), canal 24h de extensão é ao vivo (não episódio de
// série) e logo de canal não é recortado como pôster.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/channels.dart';
import 'package:poteplay/extensions.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/smart_logo.dart';
import 'package:poteplay/simkl.dart';

/// Store com resolução sob controle do teste: cada resolveUrl
/// fica esperando o completer, pra contar chamadas e cancelar
/// no meio.
class _SlowStore extends ChannelStore {
  int resolves = 0;
  final pending = <Completer<String>>[];

  @override
  Future<String> resolveUrl(Channel channel) {
    resolves++;
    final completer = Completer<String>();
    pending.add(completer);
    return completer.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => PlayerGate.leave());

  testWidgets('clique repetido em canal resolve uma vez só, com tela de '
      'carregamento; cancelar descarta e solta o gate', (tester) async {
    final store = _SlowStore();
    const channel = Channel(
      name: 'Desenhos 24h',
      url: 'https://exemplo/canal.m3u8',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  openChannelPlayer(context, channel, store: store),
              child: const Text('abrir canal'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('abrir canal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(find.text('Abrindo o canal…'), findsOneWidget);
    expect(store.resolves, 1);
    expect(PlayerGate.isOpen, isTrue);

    // Segundo clique (o gesto que empilhava): gate barra,
    // nenhuma resolução nova.
    await tester.tap(find.text('Abrindo o canal…'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(store.resolves, 1);

    // Cancelar desiste: resolução termina atrás, nada abre.
    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    // Transição de saída da rota + folga.
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(PlayLoadingPage), findsNothing);
    store.pending.last.complete(channel.url);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayerPage), findsNothing);
    expect(PlayerGate.isOpen, isFalse);

    // Gate soltou: abrir de novo resolve de verdade (2ª vez).
    await tester.tap(find.text('abrir canal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayLoadingPage), findsOneWidget);
    expect(store.resolves, 2);
    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    store.pending.last.complete(channel.url);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PlayerPage), findsNothing);
    expect(PlayerGate.isOpen, isFalse);
  });

  test('canal 24h de extensão é ao vivo, não episódio de série', () {
    // Tipo série + nome 24h (canal personalizado de desenho).
    final desenho = mediaItemFromMeta({
      'id': 'desenhos-24h',
      'type': 'series',
      'name': 'Desenhos 24h',
      'poster': 'https://x/logo.png',
    });
    expect(desenho.isLive, isTrue);
    expect(desenho.sourceId, 'desenhos-24h');

    // Tipos do protocolo pra canal.
    for (final type in ['channel', 'tv', 'live']) {
      final item = mediaItemFromMeta({
        'id': 'c1',
        'type': type,
        'name': 'Canal Qualquer',
      });
      expect(item.isLive, isTrue, reason: type);
    }

    // Contexto de catálogo live marca mesmo sem pista no meta.
    final doCatalogo = mediaItemFromMeta({
      'id': 'c2',
      'type': 'series',
      'name': 'Programação Contínua',
    }, liveCatalog: true);
    expect(doCatalogo.isLive, isTrue);

    // Série comum continua série.
    final serie = mediaItemFromMeta({
      'id': 'tt123',
      'type': 'series',
      'name': 'Uma Série Normal',
    });
    expect(serie.isLive, isFalse);
  });

  testWidgets('logo de canal no card é contido, sem recorte', (tester) async {
    const live = MediaItem(
      title: 'Desenhos 24h',
      endpointType: 'tv',
      externalPosterUrl: 'https://x/logo-horizontal.png',
      sourceType: 'channel',
      sourceId: 'desenhos-24h',
      isLive: true,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PosterCard(item: live, adaptiveWidth: 150),
        ),
      ),
    );
    await tester.pump();
    // Logo contido (SmartLogo) e card quadrado de verdade:
    // altura = largura + textos, não a do pôster 2:3.
    expect(find.byType(SmartLogo), findsOneWidget);
    final size = tester.getSize(find.byType(PosterCard));
    expect(size.width, 150);
    expect(
      size.height,
      posterCardHeight(150, CardImageFormat.square, compact: false),
    );
  });
}
