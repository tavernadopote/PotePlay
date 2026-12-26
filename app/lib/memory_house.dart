import 'device.dart';

/// Casa de 1 GB (Leandro, 23/12/2026): "se tá no player não
/// tem pq tá na memória outras coisas; o problema é o
/// gerenciamento dessa memória — temos um app inteiro para
/// administrar em uma casa de 1 GB de RAM".
///
/// Regra: tocando vídeo, a casa é do player. Catálogo,
/// imagens, listas, extensões, timers e pré-buscas liberam/
/// suspendem; fica só o estado mínimo de retorno (rota,
/// aba, rolagem e dados já carregados moram no estado das
/// páginas, que NÃO é destruído — suspender não é matar,
/// senão voltar vira recarregar tudo com travamento).
/// Ao sair, restaura sem recarregar: caches voltam do disco
/// sob demanda e o teto de imagens volta ao tamanho normal.
///
/// Adaptativo, sem capar função: TV forte/folga não perde
/// nada; apertado libera o leve; TV fraca (TCL 917 MB)
/// arruma a casa inteira.
enum PlayerHouseLevel {
  /// Folga: nada muda.
  none,

  /// RAM apertada agora: solta caches leves de sessão.
  light,

  /// TV fraca: solta caches, suspende catálogo/timers/
  /// pré-buscas e encolhe o cache de imagens durante o vídeo.
  full,
}

PlayerHouseLevel playerHouseLevel({
  required bool weakTv,
  required bool memoryTight,
  required bool performanceMode,
}) {
  if (weakTv) return PlayerHouseLevel.full;
  if (memoryTight || performanceMode) return PlayerHouseLevel.light;
  return PlayerHouseLevel.none;
}

/// Foto de RAM num momento da reprodução (antes/durante/
/// depois), pro diagnóstico provar o gerenciamento com
/// número, não com promessa.
class MemorySnapshot {
  const MemorySnapshot(this.label, this.memory);
  final String label;
  final DeviceMemory memory;

  String get line {
    final m = memory;
    if (m.totalMb <= 0) return '$label ?';
    return '$label ${m.availableMb}/${m.totalMb}MB livres'
        '${m.lowMemory ? ' (lowMemory)' : ''}';
  }
}

/// Último relatório da casa (antes → durante → depois),
/// lido pelo diagnóstico copiável. Sessão só: não persiste,
/// não exporta, sem dado pessoal.
String? lastMemoryHouseReport;

/// Arrumação da casa ao entrar/sair do player, idempotente:
/// entrar duas vezes (troca de fonte/episódio dentro do
/// player) não arruma de novo; sair sem entrar não restaura
/// nada. Os efeitos reais (cache, TickerMode, tetos) são
/// injetados por quem chama — aqui mora só a decisão.
class PlayerHousekeeper {
  PlayerHousekeeper({
    required this.releaseLightCaches,
    required this.suspendCatalog,
    required this.restoreCatalog,
  });

  /// Solta imagens decodificadas/caches leves de sessão.
  final void Function() releaseLightCaches;

  /// Suspende catálogo/timers/pré-buscas e encolhe tetos
  /// durante o vídeo (estado das páginas fica intacto).
  final void Function() suspendCatalog;

  /// Restaura tetos/suspensão ao sair, sem recarregar dados.
  final void Function() restoreCatalog;

  PlayerHouseLevel _level = PlayerHouseLevel.none;
  bool _inside = false;
  bool get active => _level != PlayerHouseLevel.none;
  PlayerHouseLevel get level => _level;

  final List<MemorySnapshot> _snapshots = [];
  List<MemorySnapshot> get snapshots => List.unmodifiable(_snapshots);

  /// Entra no player: registra o antes e arruma conforme o
  /// nível. Retorna o nível aplicado.
  PlayerHouseLevel enter({
    required PlayerHouseLevel level,
    required DeviceMemory before,
  }) {
    if (_inside) return _level;
    _inside = true;
    _level = level;
    _snapshots
      ..clear()
      ..add(MemorySnapshot('antes', before));
    if (level == PlayerHouseLevel.none) return level;
    releaseLightCaches();
    if (level == PlayerHouseLevel.full) suspendCatalog();
    return level;
  }

  /// Foto depois de arrumar a casa e ANTES do decoder
  /// nascer: prova no diagnóstico que a RAM foi liberada
  /// pro player, não só prometida.
  void released(DeviceMemory memory) {
    if (!_inside) return;
    _snapshots.removeWhere((s) => s.label.startsWith('liberado'));
    _snapshots.add(MemorySnapshot('liberado (meta 220MB)', memory));
  }

  /// Foto durante a reprodução (depois do arranque, quando
  /// buffer/decoder já alocaram).
  /// Foto depois de restaurar catálogo/tetos na saída:
  /// o pico de retorno também precisa aparecer no log.
  void restored(DeviceMemory memory) {
    _snapshots.removeWhere((s) => s.label == 'restaurado');
    _snapshots.add(MemorySnapshot('restaurado', memory));
    final report =
        'casa 1GB (${_level.name}): '
        '${_snapshots.map((s) => s.line).join(' → ')}';
    lastMemoryHouseReport = report;
  }

  void during(DeviceMemory memory) {
    if (!_inside) return; // foto atrasada não suja o relatório
    _snapshots.removeWhere((s) => s.label == 'durante');
    _snapshots.add(MemorySnapshot('durante', memory));
  }

  /// Sai do player: foto do depois, restaura e fecha o
  /// relatório da casa. Estado de retorno mínimo já estava
  /// guardado nas páginas — nada recarrega aqui.
  String exit(DeviceMemory after) {
    _snapshots.removeWhere((s) => s.label == 'depois');
    _snapshots.add(MemorySnapshot('depois', after));
    final report =
        'casa 1GB (${_level.name}): '
        '${_snapshots.map((s) => s.line).join(' → ')}';
    lastMemoryHouseReport = report;
    if (_level == PlayerHouseLevel.full) restoreCatalog();
    _inside = false;
    _level = PlayerHouseLevel.none;
    return report;
  }
}
