// QR próprio (byte mode, nível M, versões 1–10).
//
// As matrizes de referência foram geradas com a biblioteca
// python-qrcode (byte mode forçado, correção M) e conferidas módulo
// a módulo. Além disso, um extrator independente lê a matriz de
// volta (desfaz máscara, pula padrões de função) e confere que os
// codewords decodificam para o texto original — inclusive na
// versão 10, onde a escolha de máscara pode diferir entre
// bibliotecas (qualquer máscara gera QR válido; a informação de
// formato anuncia qual foi usada).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/qr_text.dart';

void main() {
  group('matrizes de referência', () {
    test('hello: matriz idêntica à referência', () {
      final qr = encodeQrText('HELLO');
      expect(qr.version, 1);
      expect(qr.mask, 4);
      expect(qr.size, 21);
      expect(qr.rows, [
        '111111101101001111111',
        '100000100110101000001',
        '101110100111101011101',
        '101110101001001011101',
        '101110101000101011101',
        '100000101011001000001',
        '111111101010101111111',
        '000000001111100000000',
        '100010111111011111001',
        '000111001011100101111',
        '101100101011001110010',
        '111001000100011010000',
        '001011100100111000110',
        '000000001110111001011',
        '111111101100110001010',
        '100000100001100100010',
        '101110101001001110101',
        '101110100001100001011',
        '101110100111001111000',
        '100000100100011000000',
        '111111101000111110101',
      ]);
    });

    test('url: matriz idêntica à referência', () {
      final qr = encodeQrText('https://exemplo.com/addon/manifest.json');
      expect(qr.version, 3);
      expect(qr.mask, 6);
      expect(qr.size, 29);
      expect(qr.rows, [
        '11111110111001000110001111111',
        '10000010110110100001101000001',
        '10111010110101101011101011101',
        '10111010011011011100101011101',
        '10111010100111101011001011101',
        '10000010011101101000101000001',
        '11111110101010101010101111111',
        '00000000010001011001100000000',
        '10011111100000101101010010111',
        '00111101100011111111010110110',
        '00010110001101010000010010100',
        '11001101011010000111101001001',
        '10110011111001110010101100001',
        '01111000110100111110101111111',
        '10110011101000110101100110101',
        '10100101100001111000001110101',
        '01100011100110011001100101000',
        '11111101011100010011100010110',
        '11110111110011110101000111001',
        '11001001101101001000011001100',
        '11110011010011011100111111110',
        '00000000100111010010100011000',
        '11111110100011010111101011000',
        '10000010100111010101100010010',
        '10111010101101011001111111001',
        '10111010110100111110000100001',
        '10111010000011010101010110111',
        '10000010000011001010010111101',
        '11111110110001000001111010000',
      ]);
    });

    test('utf8: matriz idêntica à referência', () {
      final qr = encodeQrText('https://exemplo.com/ação?nome=José');
      expect(qr.version, 3);
      expect(qr.mask, 0);
      expect(qr.size, 29);
      expect(qr.rows, [
        '11111110000101111011101111111',
        '10000010111001001010101000001',
        '10111010001100011101101011101',
        '10111010010111010111001011101',
        '10111010111101100010001011101',
        '10000010001000101000101000001',
        '11111110101010101010101111111',
        '00000000001110000011000000000',
        '10101010010110000110100010010',
        '00100000001111001100101001001',
        '01000111001000100110001110111',
        '10100100100011101110110010010',
        '11110110000110111101111001011',
        '00111001101000101000011001001',
        '01011110000101001100010111011',
        '01110001110100000111110001010',
        '10111110101110011111111001011',
        '01111000011111011010111001101',
        '10101110011000100100010010011',
        '01101000001101111110101111010',
        '10110010101000110101111110000',
        '00000000110000100001100010111',
        '11111110000011000101101011011',
        '10000010001000011100100011000',
        '10111010111010001100111110011',
        '10111010011000001000110010111',
        '10111010110010100100100111001',
        '10000010011100111111101000010',
        '11111110111111011101100110011',
      ]);
    });

    test('long150: matriz idêntica à referência', () {
      final qr = encodeQrText(
        'https://exemplo.com/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      );
      expect(qr.version, 8);
      expect(qr.mask, 1);
      expect(qr.size, 49);
      expect(qr.rows, [
        '1111111010111010100100101010101010101100101111111',
        '1000001000100001110000100010001000100011101000001',
        '1011101010001101000011110111011100010101101011101',
        '1011101000011010100101010101010100110101001011101',
        '1011101001101000100111111110101010101000001011101',
        '1000001010011110010101100010001000100010001000001',
        '1111111010101010101010101010101010101010101111111',
        '0000000000111000101001100010100010001000100000000',
        '1010001100110101101101111110101010101011000100101',
        '0110010001101100100100010101010101010101010100001',
        '1000001101010011110010111101110111011100110110101',
        '0010110110100000010001001000100010001000001011010',
        '1010011110011100000111001010101010111011010011011',
        '1101010011110000101110010101010101011101000100011',
        '1111001110110000111100111101110111000100110110101',
        '1111000100000001010111001000100010001000000011000',
        '0011111110010100110101001010101010101011001011010',
        '1000100110100100110100010101010101010101010101001',
        '0001101110001011001010111101110111011100110111101',
        '0010100101011111001001001000100010001100000111010',
        '0010001111010100010101001010101010001010001110011',
        '1101010000101001000100010101010101010101010110001',
        '1100111110010111100011111111110111011100111110101',
        '0000100011010000111001100010100010001000100011010',
        '0111101011011111001101101010101010101010101011011',
        '0001100011111110101101100011010101010100100010001',
        '1010111111100111110010111111110111011101111110101',
        '1100110010001011111000000010100010001001101001010',
        '0111101001000000111111110110101010101011011101011',
        '0110100000110101101000110101010111000100010100001',
        '0101111000110111000010001011110001000101101010101',
        '0010010000101100100000000010100010001001101001001',
        '0101111110111101110101110110101010101011000101001',
        '0111110011100000110100110101010101010100011101001',
        '0011001001100110110010001011110111011101111011101',
        '0011010100100111000000000010100011101111101001010',
        '1111111111111111110101110110101010001011011100011',
        '0001010001000010011100110101010101010100010100001',
        '0100011101111111100010001011110111011001101010101',
        '0111000111100101001000000010100010001001101001010',
        '1110001100111000011101111110101010101011111111011',
        '0000000011110011101100100011010101010101100010001',
        '1111111010001010000010101011110111011100101010101',
        '1000001001001001011000100010100010001001100011010',
        '1011101001010000111100111110101110101010111111011',
        '1011101001101001110100101001010101000100100110010',
        '1011101010011010010011101011110001011100101010110',
        '1000001001101000110001010100100010001001010001000',
        '1111111010001100001100111100101010101011110111001',
      ]);
    });
  });

  group('estrutura', () {
    test('finders, timing e módulo escuro fixo', () {
      final qr = encodeQrText('https://exemplo.com/addon/manifest.json');
      // Finder superior esquerdo: anel externo escuro, miolo 3x3.
      expect(qr.isDark(0, 0), isTrue);
      expect(qr.isDark(6, 0), isTrue);
      expect(qr.isDark(1, 1), isFalse);
      expect(qr.isDark(3, 3), isTrue);
      expect(qr.isDark(7, 0), isFalse); // separador
      // Finders dos outros cantos.
      expect(qr.isDark(qr.size - 1, 0), isTrue);
      expect(qr.isDark(0, qr.size - 1), isTrue);
      // Timing alterna começando e terminando escuro.
      expect(qr.isDark(8, 6), isTrue);
      expect(qr.isDark(9, 6), isFalse);
      expect(qr.isDark(6, 8), isTrue);
      // Módulo escuro fixo.
      expect(qr.isDark(8, qr.size - 8), isTrue);
    });

    test('informação de formato anuncia nível M e a máscara usada', () {
      for (final text in ['oi', 'https://exemplo.com/x', 'a' * 100]) {
        final qr = encodeQrText(text);
        var bits = 0;
        final coords = <(int, int)>[
          for (var i = 0; i <= 5; i++) (8, i),
          (8, 7),
          (8, 8),
          (7, 8),
          for (var i = 9; i < 15; i++) (14 - i, 8),
        ];
        for (var i = 0; i < 15; i++) {
          if (qr.isDark(coords[i].$1, coords[i].$2)) bits |= 1 << i;
        }
        final data = (bits ^ 0x5412) >> 10;
        expect(data >> 3, 0, reason: 'nível M = bits 00');
        expect(data & 7, qr.mask);
      }
    });
  });

  group('capacidade', () {
    test('menor versão que cabe', () {
      expect(encodeQrText('a' * 14).version, 1);
      expect(encodeQrText('a' * 15).version, 2);
      expect(encodeQrText('a' * 42).version, 3);
      expect(encodeQrText('a' * 43).version, 4);
      expect(encodeQrText('a' * 180).version, 9);
      expect(encodeQrText('a' * 181).version, 10);
      expect(encodeQrText('a' * qrMaxBytes).version, 10);
      expect(encodeQrText('a' * qrMaxBytes).size, 57);
    });

    test('acima do máximo lança QrTooLongException', () {
      expect(
        () => encodeQrText('a' * (qrMaxBytes + 1)),
        throwsA(isA<QrTooLongException>()),
      );
    });

    test('conta bytes UTF-8, não caracteres', () {
      // 'á' = 2 bytes: 7 caracteres = 14 bytes, ainda versão 1.
      expect(encodeQrText('á' * 7).version, 1);
      expect(encodeQrText('á' * 8).version, 2);
    });
  });

  group('decodificação de volta', () {
    test('versão 10 (200 bytes) decodifica para o texto original', () {
      final text = 'x' * 200;
      final qr = encodeQrText(text);
      expect(qr.version, 10);
      expect(_decodeByteMode(qr), text);
    });

    test('URL longa de addon decodifica para o texto original', () {
      final text = 'https://exemplo.com/${'a' * 130}';
      final qr = encodeQrText(text);
      expect(qr.version, 8);
      expect(_decodeByteMode(qr), text);
    });
  });

  group('widget', () {
    testWidgets('desenha o QR no tamanho pedido', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(child: QrTextView(text: 'https://exemplo.com')),
        ),
      );
      final paint = tester.widget<CustomPaint>(find.byType(CustomPaint).last);
      expect(paint.size, const Size.square(240));
      expect(find.bySemanticsLabel('QR Code: https://exemplo.com'), findsOne);
    });

    testWidgets('texto longo demais mostra o texto puro', (tester) async {
      final text = 'a' * (qrMaxBytes + 1);
      await tester.pumpWidget(MaterialApp(home: QrTextView(text: text)));
      expect(find.text('Texto longo demais para o QR:'), findsOne);
      expect(find.text(text), findsOne);
    });
  });
}

/// Extrator de teste: desfaz a máscara, pula os módulos de função e
/// lê os codewords na ordem de colocação; depois interpreta o
/// segmento byte mode (só versões com um bloco ou sem
/// entrelaçamento complexo o bastante para o texto sair direto —
/// aqui usamos versões em que os dados vêm antes do ECC no fluxo
/// entrelaçado apenas quando há um bloco; para vários blocos,
/// desentrelaça usando as tabelas do nível M).
String _decodeByteMode(QrCode qr) {
  final size = qr.size;
  final functionModules = _functionModuleMap(qr.version);
  final bits = <int>[];
  var right = size - 1;
  while (right >= 1) {
    if (right == 6) right = 5;
    for (var vert = 0; vert < size; vert++) {
      for (var j = 0; j < 2; j++) {
        final x = right - j;
        final upward = ((right + 1) & 2) == 0;
        final y = upward ? size - 1 - vert : vert;
        if (!functionModules[y][x]) {
          var dark = qr.isDark(x, y);
          if (_maskBit(qr.mask, x, y)) dark = !dark;
          bits.add(dark ? 1 : 0);
        }
      }
    }
    right -= 2;
  }
  final codewords = <int>[];
  for (var i = 0; i + 8 <= bits.length; i += 8) {
    var byte = 0;
    for (var j = 0; j < 8; j++) {
      byte = (byte << 1) | bits[i + j];
    }
    codewords.add(byte);
  }
  final data = _deinterleaveData(codewords, qr.version);
  // Segmento byte mode: 0100 + contagem (8 ou 16 bits) + bytes.
  final dataBits = <int>[];
  for (final byte in data) {
    for (var i = 7; i >= 0; i--) {
      dataBits.add((byte >> i) & 1);
    }
  }
  int read(int start, int length) {
    var value = 0;
    for (var i = 0; i < length; i++) {
      value = (value << 1) | dataBits[start + i];
    }
    return value;
  }

  expect(read(0, 4), 0x4, reason: 'indicador byte mode');
  final countBits = qr.version <= 9 ? 8 : 16;
  final count = read(4, countBits);
  final bytes = <int>[];
  for (var i = 0; i < count; i++) {
    bytes.add(read(4 + countBits + i * 8, 8));
  }
  return utf8.decode(bytes);
}

bool _maskBit(int mask, int x, int y) {
  switch (mask) {
    case 0:
      return (x + y) % 2 == 0;
    case 1:
      return y % 2 == 0;
    case 2:
      return x % 3 == 0;
    case 3:
      return (x + y) % 3 == 0;
    case 4:
      return (x ~/ 3 + y ~/ 2) % 2 == 0;
    case 5:
      return (x * y) % 2 + (x * y) % 3 == 0;
    case 6:
      return ((x * y) % 2 + (x * y) % 3) % 2 == 0;
    default:
      return ((x + y) % 2 + (x * y) % 3) % 2 == 0;
  }
}

List<List<bool>> _functionModuleMap(int version) {
  final size = version * 4 + 17;
  final map = List.generate(size, (_) => List<bool>.filled(size, false));
  void mark(int x, int y) {
    if (x >= 0 && x < size && y >= 0 && y < size) map[y][x] = true;
  }

  for (var i = 0; i < size; i++) {
    mark(6, i);
    mark(i, 6);
  }
  void finder(int cx, int cy) {
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        mark(cx + dx, cy + dy);
      }
    }
  }

  finder(3, 3);
  finder(size - 4, 3);
  finder(3, size - 4);
  final align = _alignmentPositions(version);
  for (var i = 0; i < align.length; i++) {
    for (var j = 0; j < align.length; j++) {
      final corner =
          (i == 0 && j == 0) ||
          (i == 0 && j == align.length - 1) ||
          (i == align.length - 1 && j == 0);
      if (corner) continue;
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          mark(align[j] + dx, align[i] + dy);
        }
      }
    }
  }
  // Informação de formato + módulo escuro.
  for (var i = 0; i < 9; i++) {
    mark(8, i);
    mark(i, 8);
  }
  for (var i = 0; i < 8; i++) {
    mark(size - 1 - i, 8);
    mark(8, size - 1 - i);
  }
  // Informação de versão.
  if (version >= 7) {
    for (var i = 0; i < 18; i++) {
      mark(size - 11 + i % 3, i ~/ 3);
      mark(i ~/ 3, size - 11 + i % 3);
    }
  }
  return map;
}

List<int> _alignmentPositions(int version) {
  if (version == 1) return const [];
  final num = version ~/ 7 + 2;
  final step = (version * 4 + num * 2 + 1) ~/ (num * 2 - 2) * 2;
  final size = version * 4 + 17;
  final result = List<int>.filled(num, 0);
  result[0] = 6;
  var pos = size - 7;
  for (var i = num - 1; i >= 1; i--, pos -= step) {
    result[i] = pos;
  }
  return result;
}

/// Desentrelaça os blocos do nível M e devolve só os codewords de
/// dados, na ordem original.
List<int> _deinterleaveData(List<int> codewords, int version) {
  const eccPerBlock = [10, 16, 26, 18, 24, 16, 18, 22, 22, 26];
  const numBlocks = [1, 1, 1, 2, 2, 4, 4, 4, 5, 5];
  final blocks = numBlocks[version - 1];
  final ecc = eccPerBlock[version - 1];
  final total = codewords.length;
  final shortBlockLen = total ~/ blocks;
  final numLong = total % blocks;
  final shortDataLen = shortBlockLen - ecc;
  final blockData = List.generate(blocks, (_) => <int>[]);
  var index = 0;
  // Parte de dados entrelaçada (blocos curtos têm um a menos).
  for (var i = 0; i <= shortDataLen; i++) {
    for (var b = 0; b < blocks; b++) {
      final isLong = b >= blocks - numLong;
      if (i < shortDataLen || isLong) {
        blockData[b].add(codewords[index++]);
      }
    }
  }
  return [for (final block in blockData) ...block];
}
