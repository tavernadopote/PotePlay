// QR Code de texto sem dependência nova: encoder próprio (byte mode,
// correção de erro nível M, versões 1–10) + widget que desenha os
// módulos com CustomPaint.
//
// Uso pensado: na TV, mostrar um QR com a URL (de addon, de login…)
// para a pessoa apontar a câmera do celular em vez de digitar a URL
// com o controle remoto.
//
// Capacidade no nível M (bytes UTF-8): v1=14, v2=26, v3=42, v4=62,
// v5=84, v6=106, v7=122, v8=152, v9=180, v10=213. Acima disso o
// encoder lança [QrTooLongException] e o widget mostra o texto puro.
//
// O encoder segue a norma ISO/IEC 18004: segmentação byte mode,
// Reed–Solomon sobre GF(256), entrelaçamento de blocos, padrões de
// função, informação de formato/versão e escolha da máscara pelas
// quatro regras de penalidade. Validado nos testes contra matrizes
// de referência geradas por uma biblioteca QR independente (segno).
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Texto grande demais para caber num QR até a versão máxima.
class QrTooLongException implements Exception {
  QrTooLongException(this.byteLength, this.maxBytes);
  final int byteLength;
  final int maxBytes;
  @override
  String toString() =>
      'QrTooLongException: $byteLength bytes (máximo $maxBytes)';
}

/// Um QR Code já codificado: matriz de módulos escuros/claros.
class QrCode {
  QrCode._(this.version, this.mask, this._modules);

  /// Versão do QR (1–10). O lado tem `17 + 4 * version` módulos.
  final int version;

  /// Máscara aplicada (0–7), escolhida pela menor penalidade.
  final int mask;

  final List<List<bool>> _modules;

  /// Lado da matriz em módulos, sem a margem de silêncio (quiet zone).
  int get size => _modules.length;

  /// `true` se o módulo em ([x], [y]) é escuro. Origem no canto
  /// superior esquerdo, x para a direita, y para baixo.
  bool isDark(int x, int y) => _modules[y][x];

  /// Linhas da matriz como strings de '1' (escuro) e '0' (claro).
  /// Útil para testes e depuração.
  List<String> get rows => [
    for (final row in _modules) row.map((dark) => dark ? '1' : '0').join(),
  ];
}

/// Maior versão suportada por este encoder.
const int qrMaxVersion = 10;

/// Capacidade máxima em bytes (UTF-8) no nível M, versão 10.
const int qrMaxBytes = 213;

// Tabelas do nível M, versões 1–10 (índice = versão - 1).
const List<int> _eccPerBlockM = [10, 16, 26, 18, 24, 16, 18, 22, 22, 26];
const List<int> _numBlocksM = [1, 1, 1, 2, 2, 4, 4, 4, 5, 5];

/// Codifica [text] (UTF-8) num QR byte mode, nível M, usando a menor
/// versão que couber (até [maxVersion]).
///
/// Lança [QrTooLongException] se o texto não couber.
QrCode encodeQrText(String text, {int maxVersion = qrMaxVersion}) {
  return encodeQrBytes(utf8.encode(text), maxVersion: maxVersion);
}

/// Igual a [encodeQrText], mas a partir de bytes já prontos.
QrCode encodeQrBytes(List<int> data, {int maxVersion = qrMaxVersion}) {
  if (maxVersion < 1 || maxVersion > qrMaxVersion) {
    throw ArgumentError.value(maxVersion, 'maxVersion', 'deve ser 1–10');
  }
  for (var version = 1; version <= maxVersion; version++) {
    final dataCapacityBits = _numDataCodewords(version) * 8;
    final headerBits = 4 + (version <= 9 ? 8 : 16);
    if (headerBits + data.length * 8 <= dataCapacityBits) {
      final codewords = _makeDataCodewords(data, version);
      final all = _addEccAndInterleave(codewords, version);
      return _drawMatrix(version, all);
    }
  }
  throw QrTooLongException(data.length, qrMaxBytes);
}

int _numRawDataModules(int version) {
  var result = (16 * version + 128) * version + 64;
  if (version >= 2) {
    final numAlign = version ~/ 7 + 2;
    result -= (25 * numAlign - 10) * numAlign - 55;
    if (version >= 7) result -= 36;
  }
  return result;
}

int _numDataCodewords(int version) =>
    _numRawDataModules(version) ~/ 8 -
    _eccPerBlockM[version - 1] * _numBlocksM[version - 1];

/// Monta os codewords de dados: indicador de modo (0100), contagem de
/// bytes, os bytes, terminador, alinhamento e bytes de enchimento
/// alternados 0xEC/0x11.
List<int> _makeDataCodewords(List<int> data, int version) {
  final capacityBits = _numDataCodewords(version) * 8;
  final bits = <int>[];
  void appendBits(int value, int length) {
    for (var i = length - 1; i >= 0; i--) {
      bits.add((value >>> i) & 1);
    }
  }

  appendBits(0x4, 4); // byte mode
  appendBits(data.length, version <= 9 ? 8 : 16);
  for (final byte in data) {
    appendBits(byte, 8);
  }
  // Terminador + alinhamento ao próximo byte.
  final terminator = math.min(4, capacityBits - bits.length);
  appendBits(0, terminator);
  appendBits(0, (8 - bits.length % 8) % 8);
  // Enchimento alternado até encher a capacidade.
  for (var pad = 0xEC; bits.length < capacityBits; pad ^= 0xEC ^ 0x11) {
    appendBits(pad, 8);
  }
  final codewords = List<int>.filled(bits.length ~/ 8, 0);
  for (var i = 0; i < bits.length; i++) {
    codewords[i ~/ 8] |= bits[i] << (7 - i % 8);
  }
  return codewords;
}

/// Divide os dados em blocos, calcula o ECC Reed–Solomon de cada um e
/// entrelaça dados e ECC na ordem final de colocação.
List<int> _addEccAndInterleave(List<int> data, int version) {
  final numBlocks = _numBlocksM[version - 1];
  final eccPerBlock = _eccPerBlockM[version - 1];
  final totalCodewords = _numRawDataModules(version) ~/ 8;
  final shortBlockLen = totalCodewords ~/ numBlocks;
  final numLongBlocks = totalCodewords % numBlocks;
  final divisor = _reedSolomonDivisor(eccPerBlock);

  final blocks = <List<int>>[];
  var offset = 0;
  for (var i = 0; i < numBlocks; i++) {
    final dataLen =
        shortBlockLen - eccPerBlock + (i >= numBlocks - numLongBlocks ? 1 : 0);
    final blockData = data.sublist(offset, offset + dataLen);
    offset += dataLen;
    final ecc = _reedSolomonRemainder(blockData, divisor);
    // Blocos curtos ganham um buraco no fim para o entrelaçamento
    // pular a posição que só os blocos longos têm.
    if (i < numBlocks - numLongBlocks) {
      blocks.add([...blockData, 0, ...ecc]);
    } else {
      blocks.add([...blockData, ...ecc]);
    }
  }

  final result = <int>[];
  final maxLen = blocks.map((b) => b.length).reduce(math.max);
  for (var i = 0; i < maxLen; i++) {
    for (var j = 0; j < blocks.length; j++) {
      // Pula o buraco dos blocos curtos (posição logo após os dados).
      if (i != shortBlockLen - eccPerBlock || j >= numBlocks - numLongBlocks) {
        if (i < blocks[j].length) result.add(blocks[j][i]);
      }
    }
  }
  return result;
}

/// Polinômio gerador Reed–Solomon de grau [degree] sobre GF(256) com
/// polinômio primitivo x^8+x^4+x^3+x^2+1 (0x11D), gerador 2.
List<int> _reedSolomonDivisor(int degree) {
  final result = List<int>.filled(degree, 0);
  result[degree - 1] = 1;
  var root = 1;
  for (var i = 0; i < degree; i++) {
    for (var j = 0; j < result.length; j++) {
      result[j] = _gfMultiply(result[j], root);
      if (j + 1 < result.length) result[j] ^= result[j + 1];
    }
    root = _gfMultiply(root, 0x02);
  }
  return result;
}

List<int> _reedSolomonRemainder(List<int> data, List<int> divisor) {
  final result = List<int>.filled(divisor.length, 0, growable: true);
  for (final byte in data) {
    final factor = byte ^ result.removeAt(0);
    result.add(0);
    for (var i = 0; i < result.length; i++) {
      result[i] ^= _gfMultiply(divisor[i], factor);
    }
  }
  return result;
}

int _gfMultiply(int x, int y) {
  var z = 0;
  for (var i = 7; i >= 0; i--) {
    z = (z << 1) ^ ((z >>> 7) * 0x11D);
    if (((y >>> i) & 1) != 0) z ^= x;
  }
  return z;
}

/// Desenha a matriz: padrões de função, dados com cada máscara
/// candidata e escolhe a de menor penalidade.
QrCode _drawMatrix(int version, List<int> allCodewords) {
  final size = version * 4 + 17;
  // null = módulo ainda livre (vai receber dado/máscara).
  final base = List.generate(size, (_) => List<bool?>.filled(size, null));
  _drawFunctionPatterns(base, version);
  _drawCodewords(base, allCodewords);

  List<List<bool>>? best;
  var bestMask = 0;
  var bestPenalty = 1 << 62;
  for (var mask = 0; mask < 8; mask++) {
    final modules = [
      for (final row in base) [for (final cell in row) cell ?? false],
    ];
    _applyMask(base, modules, mask);
    _drawFormatBits(modules, mask);
    final penalty = _penaltyScore(modules);
    if (penalty < bestPenalty) {
      bestPenalty = penalty;
      bestMask = mask;
      best = modules;
    }
  }
  return QrCode._(version, bestMask, best!);
}

void _setFunction(List<List<bool?>> m, int x, int y, bool dark) {
  if (x >= 0 && x < m.length && y >= 0 && y < m.length) m[y][x] = dark;
}

void _drawFunctionPatterns(List<List<bool?>> m, int version) {
  final size = m.length;
  // Linhas de temporização (timing).
  for (var i = 0; i < size; i++) {
    _setFunction(m, 6, i, i % 2 == 0);
    _setFunction(m, i, 6, i % 2 == 0);
  }
  // Padrões de localização (finder) nos três cantos.
  _drawFinder(m, 3, 3);
  _drawFinder(m, size - 4, 3);
  _drawFinder(m, 3, size - 4);
  // Padrões de alinhamento.
  final align = _alignmentPositions(version);
  for (var i = 0; i < align.length; i++) {
    for (var j = 0; j < align.length; j++) {
      // Não desenha por cima dos finders.
      final corner =
          (i == 0 && j == 0) ||
          (i == 0 && j == align.length - 1) ||
          (i == align.length - 1 && j == 0);
      if (!corner) _drawAlignment(m, align[j], align[i]);
    }
  }
  // Reserva as áreas da informação de formato (valor real entra
  // depois, pois depende da máscara) e marca o módulo escuro fixo.
  _drawFormatBitsNullable(m, 0);
  _drawVersionBits(m, version);
}

void _drawFinder(List<List<bool?>> m, int cx, int cy) {
  for (var dy = -4; dy <= 4; dy++) {
    for (var dx = -4; dx <= 4; dx++) {
      final dist = math.max(dx.abs(), dy.abs());
      _setFunction(m, cx + dx, cy + dy, dist != 2 && dist != 4);
    }
  }
}

void _drawAlignment(List<List<bool?>> m, int cx, int cy) {
  for (var dy = -2; dy <= 2; dy++) {
    for (var dx = -2; dx <= 2; dx++) {
      _setFunction(m, cx + dx, cy + dy, math.max(dx.abs(), dy.abs()) != 1);
    }
  }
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

/// Informação de formato: nível M = bits 00, mais a máscara, com
/// BCH(15,5) e XOR com 0x5412.
int _formatBits(int mask) {
  final data = mask; // (nível M = 0b00) << 3 | mask
  var rem = data;
  for (var i = 0; i < 10; i++) {
    rem = (rem << 1) ^ ((rem >>> 9) * 0x537);
  }
  return ((data << 10) | rem) ^ 0x5412;
}

void _drawFormatBitsNullable(List<List<bool?>> m, int mask) {
  final size = m.length;
  final bits = _formatBits(mask);
  bool bit(int i) => ((bits >>> i) & 1) != 0;
  // Primeira cópia, ao redor do finder superior esquerdo.
  for (var i = 0; i <= 5; i++) {
    _setFunction(m, 8, i, bit(i));
  }
  _setFunction(m, 8, 7, bit(6));
  _setFunction(m, 8, 8, bit(7));
  _setFunction(m, 7, 8, bit(8));
  for (var i = 9; i < 15; i++) {
    _setFunction(m, 14 - i, 8, bit(i));
  }
  // Segunda cópia, dividida entre os outros dois finders.
  for (var i = 0; i < 8; i++) {
    _setFunction(m, size - 1 - i, 8, bit(i));
  }
  for (var i = 8; i < 15; i++) {
    _setFunction(m, 8, size - 15 + i, bit(i));
  }
  // Módulo escuro fixo.
  _setFunction(m, 8, size - 8, true);
}

void _drawFormatBits(List<List<bool>> m, int mask) {
  final nullable = [
    for (final row in m) <bool?>[...row],
  ];
  _drawFormatBitsNullable(nullable, mask);
  for (var y = 0; y < m.length; y++) {
    for (var x = 0; x < m.length; x++) {
      m[y][x] = nullable[y][x]!;
    }
  }
}

/// Informação de versão (só versões >= 7): BCH(18,6), gerador 0x1F25.
void _drawVersionBits(List<List<bool?>> m, int version) {
  if (version < 7) return;
  final size = m.length;
  var rem = version;
  for (var i = 0; i < 12; i++) {
    rem = (rem << 1) ^ ((rem >>> 11) * 0x1F25);
  }
  final bits = (version << 12) | rem;
  for (var i = 0; i < 18; i++) {
    final dark = ((bits >>> i) & 1) != 0;
    _setFunction(m, size - 11 + i % 3, i ~/ 3, dark);
    _setFunction(m, i ~/ 3, size - 11 + i % 3, dark);
  }
}

/// Coloca os bits dos codewords em zigue-zague de duas colunas a
/// partir do canto inferior direito, pulando a coluna de timing (6).
/// Módulos livres que sobram são os bits de resto (0 antes da máscara).
void _drawCodewords(List<List<bool?>> m, List<int> data) {
  final size = m.length;
  var i = 0; // índice do bit
  for (var right = size - 1; right >= 1; right -= 2) {
    if (right == 6) right = 5;
    for (var vert = 0; vert < size; vert++) {
      for (var j = 0; j < 2; j++) {
        final x = right - j;
        final upward = ((right + 1) & 2) == 0;
        final y = upward ? size - 1 - vert : vert;
        if (m[y][x] == null) {
          var dark = false;
          if (i < data.length * 8) {
            dark = ((data[i ~/ 8] >>> (7 - i % 8)) & 1) != 0;
          }
          m[y][x] = dark;
          i++;
        }
      }
    }
  }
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
    case 7:
      return ((x + y) % 2 + (x * y) % 3) % 2 == 0;
    default:
      throw ArgumentError.value(mask, 'mask');
  }
}

/// Aplica a máscara só nos módulos de dados (os que não são de função
/// no desenho base). Como o base já tem dados colocados, marcamos os
/// de função redesenhando os padrões numa matriz de referência.
void _applyMask(List<List<bool?>> base, List<List<bool>> modules, int mask) {
  final size = modules.length;
  final functionModules = List.generate(
    size,
    (_) => List<bool?>.filled(size, null),
  );
  final version = (size - 17) ~/ 4;
  _drawFunctionPatterns(functionModules, version);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      if (functionModules[y][x] == null && _maskBit(mask, x, y)) {
        modules[y][x] = !modules[y][x];
      }
    }
  }
}

/// Penalidade total pelas quatro regras da norma (menor é melhor).
int _penaltyScore(List<List<bool>> m) {
  final size = m.length;
  var result = 0;
  final runHistory = List<int>.filled(7, 0);

  // Regras 1 e 3 nas linhas, depois nas colunas.
  for (var y = 0; y < size; y++) {
    var runColor = false;
    var runX = 0;
    runHistory.fillRange(0, runHistory.length, 0);
    for (var x = 0; x < size; x++) {
      if (m[y][x] == runColor) {
        runX++;
        if (runX == 5) {
          result += 3;
        } else if (runX > 5) {
          result++;
        }
      } else {
        _finderPenaltyAddHistory(runX, runHistory, size);
        if (!runColor) {
          result += _finderPenaltyCountPatterns(runHistory) * 40;
        }
        runColor = m[y][x];
        runX = 1;
      }
    }
    result +=
        _finderPenaltyTerminateAndCount(runColor, runX, runHistory, size) * 40;
  }
  for (var x = 0; x < size; x++) {
    var runColor = false;
    var runY = 0;
    runHistory.fillRange(0, runHistory.length, 0);
    for (var y = 0; y < size; y++) {
      if (m[y][x] == runColor) {
        runY++;
        if (runY == 5) {
          result += 3;
        } else if (runY > 5) {
          result++;
        }
      } else {
        _finderPenaltyAddHistory(runY, runHistory, size);
        if (!runColor) {
          result += _finderPenaltyCountPatterns(runHistory) * 40;
        }
        runColor = m[y][x];
        runY = 1;
      }
    }
    result +=
        _finderPenaltyTerminateAndCount(runColor, runY, runHistory, size) * 40;
  }

  // Regra 2: blocos 2x2 da mesma cor.
  for (var y = 0; y < size - 1; y++) {
    for (var x = 0; x < size - 1; x++) {
      final color = m[y][x];
      if (color == m[y][x + 1] &&
          color == m[y + 1][x] &&
          color == m[y + 1][x + 1]) {
        result += 3;
      }
    }
  }

  // Regra 4: proporção de módulos escuros perto de 50%.
  var dark = 0;
  for (final row in m) {
    for (final cell in row) {
      if (cell) dark++;
    }
  }
  final total = size * size;
  final k = ((dark * 20 - total * 10).abs() + total - 1) ~/ total - 1;
  result += k * 10;
  return result;
}

/// Empurra uma sequência para o histórico; a primeira sequência da
/// linha/coluna ganha a margem de silêncio (clara) do começo.
void _finderPenaltyAddHistory(int run, List<int> history, int size) {
  if (history[0] == 0) run += size;
  for (var i = history.length - 1; i > 0; i--) {
    history[i] = history[i - 1];
  }
  history[0] = run;
}

/// Conta padrões tipo finder (1:1:3:1:1 com quatro módulos claros de
/// um lado) no histórico de sequências, regra 3 da norma.
int _finderPenaltyCountPatterns(List<int> history) {
  final n = history[1];
  final core =
      n > 0 &&
      history[2] == n &&
      history[3] == n * 3 &&
      history[4] == n &&
      history[5] == n;
  var count = 0;
  if (core && history[0] >= n * 4 && history[6] >= n) count++;
  if (core && history[6] >= n * 4 && history[0] >= n) count++;
  return count;
}

int _finderPenaltyTerminateAndCount(
  bool currentRunColor,
  int currentRunLength,
  List<int> history,
  int size,
) {
  if (currentRunColor) {
    _finderPenaltyAddHistory(currentRunLength, history, size);
    currentRunLength = 0;
  }
  // Margem de silêncio clara no fim da linha/coluna.
  currentRunLength += size;
  _finderPenaltyAddHistory(currentRunLength, history, size);
  return _finderPenaltyCountPatterns(history);
}

/// Widget que mostra [text] como QR Code (fundo branco, módulos
/// pretos por padrão — contraste máximo para a câmera do celular).
///
/// Se o texto não couber (mais de [qrMaxBytes] bytes), mostra o texto
/// puro em vez de quebrar: na TV a pessoa ainda consegue ler/digitar.
class QrTextView extends StatelessWidget {
  const QrTextView({
    super.key,
    required this.text,
    this.size = 240,
    this.foreground = const Color(0xFF000000),
    this.background = const Color(0xFFFFFFFF),
    this.quietZoneModules = 4,
  });

  final String text;

  /// Lado do widget em pixels lógicos (inclui a margem de silêncio).
  final double size;
  final Color foreground;
  final Color background;

  /// Margem de silêncio em módulos (a norma pede 4).
  final int quietZoneModules;

  @override
  Widget build(BuildContext context) {
    QrCode? qr;
    try {
      qr = encodeQrText(text);
    } on QrTooLongException {
      qr = null;
    }
    if (qr == null) {
      return SizedBox(
        width: size,
        height: size,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Texto longo demais para o QR:'),
              const SizedBox(height: 8),
              SelectableText(text),
            ],
          ),
        ),
      );
    }
    return Semantics(
      label: 'QR Code: $text',
      child: CustomPaint(
        size: Size.square(size),
        painter: _QrPainter(qr, foreground, background, quietZoneModules),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.qr, this.foreground, this.background, this.quietZone);
  final QrCode qr;
  final Color foreground;
  final Color background;
  final int quietZone;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final totalModules = qr.size + quietZone * 2;
    final module = size.shortestSide / totalModules;
    // Centraliza caso o espaço não seja quadrado.
    final originX = (size.width - module * totalModules) / 2;
    final originY = (size.height - module * totalModules) / 2;
    final paint = Paint()..color = foreground;
    for (var y = 0; y < qr.size; y++) {
      for (var x = 0; x < qr.size; x++) {
        if (!qr.isDark(x, y)) continue;
        // +0.5 de folga evita frestas entre módulos vizinhos.
        canvas.drawRect(
          Rect.fromLTWH(
            originX + (x + quietZone) * module,
            originY + (y + quietZone) * module,
            module + 0.5,
            module + 0.5,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) =>
      old.qr != qr ||
      old.foreground != foreground ||
      old.background != background ||
      old.quietZone != quietZone;
}
