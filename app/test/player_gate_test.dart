import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/player.dart';

void main() {
  tearDown(PlayerGate.leave);

  test('PlayerGate: um player por vez', () {
    expect(PlayerGate.isOpen, isFalse);
    expect(PlayerGate.tryEnter(), isTrue);
    expect(PlayerGate.isOpen, isTrue);
    // Aberturas repetidas enquanto um player está aberto/abrindo
    // são recusadas (bug dos ~5 players empilhados, 16/12/2026).
    expect(PlayerGate.tryEnter(), isFalse);
    expect(PlayerGate.tryEnter(), isFalse);
    PlayerGate.leave();
    expect(PlayerGate.isOpen, isFalse);
    // Depois que fecha, abrir de novo funciona.
    expect(PlayerGate.tryEnter(), isTrue);
  });
}
