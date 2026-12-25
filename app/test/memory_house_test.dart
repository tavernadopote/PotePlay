// Casa de 1 GB (Leandro, 23/12/2026): tocando vídeo, o
// resto do app libera/suspende; sair restaura sem
// recarregar. Adaptativo, sem capar função.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/device.dart';
import 'package:poteplay/memory_house.dart';

void main() {
  test('nível: TV fraca arruma tudo, apertado solta leve, folga nada', () {
    expect(
      playerHouseLevel(weakTv: true, memoryTight: false, performanceMode: true),
      PlayerHouseLevel.full,
    );
    expect(
      playerHouseLevel(weakTv: false, memoryTight: true, performanceMode: false),
      PlayerHouseLevel.light,
    );
    expect(
      playerHouseLevel(weakTv: false, memoryTight: false, performanceMode: true),
      PlayerHouseLevel.light,
    );
    expect(
      playerHouseLevel(weakTv: false, memoryTight: false, performanceMode: false),
      PlayerHouseLevel.none,
    );
  });

  test('entrar/sair: libera, suspende, restaura uma vez só', () {
    var released = 0, suspended = 0, restored = 0;
    final house = PlayerHousekeeper(
      releaseLightCaches: () => released++,
      suspendCatalog: () => suspended++,
      restoreCatalog: () => restored++,
    );
    house.enter(
      level: PlayerHouseLevel.full,
      before: const DeviceMemory(totalMb: 917, availableMb: 98),
    );
    // Troca de fonte/episódio dentro do player não rearruma.
    house.enter(
      level: PlayerHouseLevel.full,
      before: const DeviceMemory(totalMb: 917, availableMb: 90),
    );
    expect(released, 1);
    expect(suspended, 1);
    house.released(const DeviceMemory(totalMb: 917, availableMb: 240));
    house.during(const DeviceMemory(totalMb: 917, availableMb: 210));
    final report = house.exit(
      const DeviceMemory(totalMb: 917, availableMb: 260),
    );
    expect(restored, 1);
    expect(report, contains('antes 98/917MB'));
    expect(report, contains('liberado (meta 220MB) 240/917MB'));
    expect(report, contains('durante 210/917MB'));
    expect(report, contains('depois 260/917MB'));
    expect(lastMemoryHouseReport, report);
    // Foto atrasada depois de sair não suja o relatório.
    house.during(const DeviceMemory(totalMb: 917, availableMb: 1));
    expect(lastMemoryHouseReport, report);
  });

  test('folga: nada libera nem suspende, foto ainda registra', () {
    var touched = 0;
    final house = PlayerHousekeeper(
      releaseLightCaches: () => touched++,
      suspendCatalog: () => touched++,
      restoreCatalog: () => touched++,
    );
    house.enter(
      level: PlayerHouseLevel.none,
      before: const DeviceMemory(totalMb: 4096, availableMb: 2000),
    );
    final report = house.exit(
      const DeviceMemory(totalMb: 4096, availableMb: 1900),
    );
    expect(touched, 0);
    expect(report, contains('casa 1GB (none)'));
  });
}
