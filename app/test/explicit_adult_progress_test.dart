// Borrão só adulto explícito + progresso numa escrita só
// (31/12/2026): 18 comum (Nosso Destino/Fallout) não borra
// mais a capa; hentai/18 restricted/label adulto borra.
// Progresso grava mapa JSON numa chave (1 fsync) com
// coalescing do save periódico, lendo o legado.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/player.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('explicitAdult: borrão só adulto explícito', () {
    test('18 comum não borra, mas continua adulto pro perfil', () {
      const fallout = MediaItem(
        title: 'Fallout',
        endpointType: 'tv',
        genres: ['Drama', 'Sci-Fi'],
        certification: 'TV-MA',
      );
      const nossoDestino = MediaItem(
        title: 'Nosso Destino',
        endpointType: 'tv',
        genres: ['Drama'],
        certification: '18',
      );
      const nc17 = MediaItem(title: 'Filme NC-17', certification: 'NC-17');
      const rPlus = MediaItem(
        title: 'Anime R+',
        endpointType: 'anime',
        certification: 'R+ - Mild Nudity',
      );
      for (final item in [fallout, nossoDestino, nc17, rPlus]) {
        expect(item.explicitAdult, isFalse, reason: item.title);
        // Esconder do perfil/infantil e trava de registro
        // continuam enxergando o 18.
        expect(item.looksAdult, isTrue, reason: item.title);
      }
    });

    test('hentai, 18 restricted, Rx/R18 e label adulto borram', () {
      const casos = [
        MediaItem(title: 'H', endpointType: 'anime', genres: ['Hentai']),
        MediaItem(
          title: 'H PG-13 errado',
          endpointType: 'anime',
          genres: ['Hentai'],
          certification: 'PG-13',
        ),
        MediaItem(title: 'T', endpointType: 'anime', tags: ['18 restricted']),
        MediaItem(title: 'Rx', endpointType: 'anime', certification: 'Rx'),
        MediaItem(title: 'R18', endpointType: 'anime', certification: 'R18'),
        MediaItem(title: 'Adulto', endpointType: 'anime', tags: ['Adult']),
        MediaItem(
          title: 'Ecchi sexual',
          endpointType: 'anime',
          genres: ['Ecchi'],
          tags: ['Sexual Content'],
        ),
      ];
      for (final item in casos) {
        expect(item.explicitAdult, isTrue, reason: item.title);
      }
    });

    test('label fraco com classificação abaixo de 18 não borra', () {
      const ecchiPg13 = MediaItem(
        title: 'Ecchi PG-13',
        endpointType: 'anime',
        genres: ['Ecchi', 'Comedy'],
        certification: 'PG-13',
      );
      expect(ecchiPg13.explicitAdult, isFalse);
      // Demografia não é conteúdo adulto.
      const mumu = MediaItem(
        title: 'Me and the Alien MuMu',
        endpointType: 'anime',
        tags: ['Primarily Adult Cast'],
      );
      expect(mumu.explicitAdult, isFalse);
      const drama = MediaItem(title: 'Drama', genres: ['Drama']);
      expect(drama.explicitAdult, isFalse);
      // Ecchi leve não borra (Even the Student Council,
      // Leandro 31/12/2026); o adulto de verdade chega com
      // Rx/isAdult e borra pelo caso acima. Ecchi continua
      // adulto pro perfil/infantil.
      const ecchiLeve = MediaItem(
        title: 'Even the Student Council Has Its Holes!',
        endpointType: 'anime',
        genres: ['Comedy', 'Ecchi'],
        certification: '18',
      );
      expect(ecchiLeve.explicitAdult, isFalse);
      expect(ecchiLeve.looksAdult, isTrue);
    });
  });

  group('PlaybackProgress: mapa JSON numa escrita só', () {
    const item = MediaItem(title: 'Filme', simklId: 7);

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      PlaybackProgress.clearForTest();
      appSettings.keyPrefix = '';
    });
    tearDown(() {
      PlaybackProgress.clearForTest();
      appSettings.keyPrefix = '';
    });

    test('save grava só o mapa, sem chaves legadas', () async {
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 20),
        const Duration(hours: 2),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {playbackProgressMapSuffix});
      final map = decodePlaybackProgressMap(
        prefs.getString(playbackProgressMapSuffix),
      );
      final entry = map[PlaybackProgress.keyFor(item, null)];
      expect(entry?.secs, 1200);
      expect(entry?.dur, 7200);
      expect(entry?.at, isNotNull);
      expect(
        await PlaybackProgress.load(item, null),
        const Duration(minutes: 20),
      );
      expect(
        await PlaybackProgress.loadFraction(item, null),
        closeTo(1200 / 7200, 0.0001),
      );
    });

    test('legado continua lendo e mapa novo vence o legado', () async {
      final key = PlaybackProgress.keyFor(item, null);
      SharedPreferences.setMockInitialValues({
        key: 600,
        '${key}_dur': 3600,
        '${key}_at': 1000,
      });
      expect(
        await PlaybackProgress.load(item, null),
        const Duration(minutes: 10),
      );
      expect(
        await PlaybackProgress.loadFraction(item, null),
        closeTo(600 / 3600, 0.0001),
      );
      // Save novo vai pro mapa e vence o legado velho.
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 30),
        const Duration(hours: 1),
      );
      expect(
        await PlaybackProgress.load(item, null),
        const Duration(minutes: 30),
      );
    });

    test('legado mais recente que o mapa vence (downgrade)', () async {
      final key = PlaybackProgress.keyFor(item, null);
      SharedPreferences.setMockInitialValues({
        playbackProgressMapSuffix: jsonEncode({
          key: {'p': 600, 'd': 3600, 'at': 1000},
        }),
        key: 900,
        '${key}_dur': 3600,
        '${key}_at': 2000,
      });
      expect(
        await PlaybackProgress.load(item, null),
        const Duration(minutes: 15),
      );
    });

    test('perto do fim limpa mapa e legado', () async {
      final key = PlaybackProgress.keyFor(item, null);
      SharedPreferences.setMockInitialValues({
        key: 600,
        '${key}_dur': 3600,
        '${key}_at': 1000,
      });
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 59),
        const Duration(hours: 1),
      );
      expect(await PlaybackProgress.load(item, null), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(key), isFalse);
      expect(prefs.containsKey('${key}_dur'), isFalse);
      expect(prefs.containsKey('${key}_at'), isFalse);
    });

    test('periódico coalesce: 2º save na janela não grava', () async {
      // Primeiro periódico grava na hora (janela vazia).
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 20),
        const Duration(hours: 2),
        periodic: true,
      );
      final prefs = await SharedPreferences.getInstance();
      final gravado = prefs.getString(playbackProgressMapSuffix);
      // Segundo dentro da janela: só memória, disco intacto,
      // mas a leitura já enxerga a posição nova.
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 21),
        const Duration(hours: 2),
        periodic: true,
      );
      expect(prefs.getString(playbackProgressMapSuffix), gravado);
      expect(
        await PlaybackProgress.load(item, null),
        const Duration(minutes: 21),
      );
      // Save de saída grava na hora o estado coalescido.
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 21),
        const Duration(hours: 2),
      );
      expect(prefs.getString(playbackProgressMapSuffix), isNot(gravado));
    });

    test('duração desconhecida mantém a conhecida e perfil separa', () async {
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 20),
        const Duration(hours: 2),
      );
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 30),
        Duration.zero,
      );
      expect(
        await PlaybackProgress.loadFraction(item, null),
        closeTo(1800 / 7200, 0.0001),
      );

      appSettings.keyPrefix = 'profile_outro_';
      expect(await PlaybackProgress.load(item, null), isNull);
      await PlaybackProgress.save(
        item,
        null,
        const Duration(minutes: 5),
        const Duration(hours: 1),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.containsKey('profile_outro_$playbackProgressMapSuffix'),
        isTrue,
      );
      appSettings.keyPrefix = '';
      expect(
        await PlaybackProgress.load(item, null),
        const Duration(minutes: 30),
      );
    });
  });
}
