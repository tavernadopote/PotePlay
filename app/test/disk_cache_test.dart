// Cache em disco: limite percentual com teto e reserva, LRU.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/disk_cache.dart';

void main() {
  group('limite', () {
    test('percentual do livre, com teto', () {
      // 2 GB livres, 5% = 100 MB, teto 50 MB manda.
      expect(
        diskCacheLimit(
          freeBytes: 2 * 1024 * 1024 * 1024,
          config: const DiskCacheConfig(percent: 5, capMb: 50),
        ),
        50 * 1024 * 1024,
      );
      // 400 MB livres, 5% = 20 MB (abaixo do teto).
      expect(
        diskCacheLimit(
          freeBytes: 400 * 1024 * 1024,
          config: const DiskCacheConfig(percent: 5, capMb: 50),
        ),
        20 * 1024 * 1024,
      );
    });

    test('reserva nunca é ocupada', () {
      // 210 MB livres, reserva 200 MB: no máximo 10 MB, mesmo a 10%.
      expect(
        diskCacheLimit(
          freeBytes: 210 * 1024 * 1024,
          config: const DiskCacheConfig(percent: 10, capMb: 100),
        ),
        10 * 1024 * 1024,
      );
      // Abaixo da reserva: nada.
      expect(
        diskCacheLimit(
          freeBytes: 150 * 1024 * 1024,
          config: const DiskCacheConfig(percent: 10, capMb: 100),
        ),
        0,
      );
    });

    test('desligado e livre desconhecido', () {
      expect(
        diskCacheLimit(
          freeBytes: 1 << 30,
          config: const DiskCacheConfig(percent: 0),
        ),
        0,
      );
      expect(
        diskCacheLimit(
          freeBytes: null,
          config: const DiskCacheConfig(percent: 5, capMb: 50),
        ),
        10 * 1024 * 1024, // conservador
      );
    });
  });

  group('disco + LRU', () {
    late Directory dir;
    late DiskCache cache;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('poteplay-cache-test');
      // Livre de 1 MB, 10% = ~100 KB, reserva zero no teste.
      cache = DiskCache(
        directory: () async => dir,
        freeBytes: (_) async => 1024 * 1024,
        config: () => const DiskCacheConfig(percent: 10, capMb: 50),
        reserveBytes: 0,
        touchInterval: Duration.zero,
      );
    });
    tearDown(() async => dir.delete(recursive: true));

    test('guarda, lê e persiste entre instâncias', () async {
      await cache.put('a', 'valor-a');
      expect((await cache.get('a'))?.$1, 'valor-a');
      final outra = DiskCache(
        directory: () async => dir,
        freeBytes: (_) async => 1024 * 1024,
        config: () => const DiskCacheConfig(percent: 10, capMb: 50),
        reserveBytes: 0,
      );
      expect((await outra.get('a'))?.$1, 'valor-a');
    });

    test('LRU: o menos usado recentemente sai primeiro', () async {
      final chunk = 'x' * (40 * 1024); // ~40 KB; limite ~100 KB
      await cache.put('velho', chunk);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await cache.put('meio', chunk);
      // Tocar no velho o torna recente (força o toque LRU).
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(await cache.get('velho'), isNotNull);
      await cache.put('novo', chunk); // estoura: sai o 'meio'
      final usage = await cache.usage();
      expect(usage.$1, lessThanOrEqualTo(usage.$2));
      expect(await cache.get('novo'), isNotNull);
      expect(await cache.get('velho'), isNotNull); // tocado, fica
      expect(await cache.get('meio'), isNull); // menos usado, saiu
    });

    test('entrada maior que o limite não é guardada', () async {
      await cache.put('gigante', 'x' * (200 * 1024));
      expect(await cache.get('gigante'), isNull);
    });

    test('bytes de capa persistem entre instâncias', () async {
      await cache.putBytes('poster|https://x/capa.webp', [1, 2, 3, 250]);
      final outra = DiskCache(
        directory: () async => dir,
        freeBytes: (_) async => 1024 * 1024,
        config: () => const DiskCacheConfig(percent: 10, capMb: 50),
        reserveBytes: 0,
      );
      expect(await outra.getBytes('poster|https://x/capa.webp'), [
        1,
        2,
        3,
        250,
      ]);
    });

    test('prioridade: capa não expulsa texto da base local', () async {
      final chunk = 'x' * (40 * 1024);
      await cache.put('local-base-chunk-0', chunk, priority: 1);
      await cache.put('poster|a', chunk);
      await cache.put('poster|b', chunk); // estoura: sai capa, não texto
      expect(await cache.get('local-base-chunk-0'), isNotNull);
      final usage = await cache.usage();
      expect(usage.$1, lessThanOrEqualTo(usage.$2));
    });

    test('limpar esvazia', () async {
      await cache.put('a', '1');
      await cache.clear();
      expect(await cache.get('a'), isNull);
      expect((await cache.usage()).$1, 0);
    });
  });
}
