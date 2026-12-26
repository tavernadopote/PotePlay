// Cérebro central de RAM 0.1.16 (Leandro, 23/12/2026):
// uma decisão só pra buffer/qualidade/cache/imagens/
// animações/pré-carga/extensões, degradar suave sem matar
// e recuperar com folga (histerese anti-oscilação).
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/device.dart';
import 'package:poteplay/memory_house.dart';
import 'package:poteplay/ram_brain.dart';

void main() {
  test('TCL 98MB livres: crítico, casa cheia, 720p, buffer pelo livre', () {
    final plan = decideRamPlan(
      memory: const DeviceMemory(totalMb: 917, availableMb: 98),
      weakTv: true,
      performanceMode: true,
    );
    expect(plan.pressure, RamPressure.critico);
    expect(plan.houseLevel, PlayerHouseLevel.full);
    expect(plan.preferredMaxHeight, 720);
    expect(plan.bufferTargetBytes, inInclusiveRange(8 << 20, 24 << 20));
    expect(plan.bufferMaxMs, 20000);
    expect(plan.prefetch, isFalse);
    expect(plan.extensionConcurrency, 1);
    expect(plan.animations, isFalse);
  });

  test('TV fraca com folga: 1080p como na 0.2.0 (TCL decodifica)', () {
    final plan = decideRamPlan(
      memory: const DeviceMemory(totalMb: 917, availableMb: 500),
      weakTv: true,
      performanceMode: true,
    );
    expect(plan.preferredMaxHeight, 1080);
    // Buffer folgado da 0.2.0: livre/4 preso 8–24 MiB.
    expect(plan.bufferTargetBytes, 24 << 20);
    // Com folga, TV fraca busca em lote pequeno (2).
    expect(plan.extensionConcurrency, 2);
  });

  test('folga em aparelho forte: nada cortado', () {
    final plan = decideRamPlan(
      memory: const DeviceMemory(totalMb: 4096, availableMb: 2000),
      weakTv: false,
      performanceMode: false,
    );
    expect(plan.pressure, RamPressure.folga);
    expect(plan.houseLevel, PlayerHouseLevel.none);
    expect(plan.preferredMaxHeight, 1080);
    expect(plan.prefetch, isTrue);
    expect(plan.animations, isTrue);
    expect(plan.extensionConcurrency, 8);
  });

  test('histerese: melhorar exige margem, não oscila', () {
    final brain = RamBrain();
    brain.observe(
      const DeviceMemory(totalMb: 917, availableMb: 98),
      weakTv: true,
      performanceMode: true,
    );
    expect(brain.pressure, RamPressure.critico);
    // 150MB ainda não recupera (margem 180).
    brain.observe(
      const DeviceMemory(totalMb: 917, availableMb: 150),
      weakTv: true,
      performanceMode: true,
    );
    expect(brain.pressure, RamPressure.critico);
    brain.observe(
      const DeviceMemory(totalMb: 917, availableMb: 300),
      weakTv: true,
      performanceMode: true,
    );
    expect(brain.pressure, RamPressure.normal);
  });

  test('durante o vídeo degrada suave e recupera com folga', () {
    final brain = RamBrain();
    RamAction act(int free) => brain.observeDuringPlayback(
      DeviceMemory(totalMb: 917, availableMb: free),
      weakTv: true,
      performanceMode: true,
    );
    expect(act(90), RamAction.releaseLightCaches);
    expect(act(80), RamAction.suggestLighterSource);
    expect(act(420), RamAction.recover);
    expect(brain.report, contains('cérebro RAM'));
    expect(brain.decisions, isNotEmpty);
  });

  test('lowMemory pesa mesmo com livre médio', () {
    expect(
      rawRamPressure(
        const DeviceMemory(totalMb: 917, availableMb: 160, lowMemory: true),
      ),
      RamPressure.critico,
    );
  });
}
