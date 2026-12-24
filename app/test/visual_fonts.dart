// Fontes reais pros goldens locais (23/12/2026): sem isto o
// texto vira barra Ahem e ícone vira quadrado, e ninguém
// consegue conferir alinhamento/truncamento de verdade.
// Roboto + MaterialIcons vêm do cache do próprio Flutter;
// DejaVu é reserva. Ausência não derruba CI (golden local).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

bool _loaded = false;

List<String> _materialFontDirs() {
  final dirs = <String>[];
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null && root.isNotEmpty) {
    dirs.add('$root/bin/cache/artifacts/material_fonts');
  }
  // .../bin/cache/dart-sdk/bin/dart -> .../bin/cache/artifacts
  final exe = File(Platform.resolvedExecutable);
  final cache = exe.parent.parent.parent;
  dirs.add('${cache.path}/artifacts/material_fonts');
  dirs.add(
    '${Platform.environment['HOME']}/workspace/tools/flutter/bin/cache/'
    'artifacts/material_fonts',
  );
  return dirs;
}

Future<void> _addFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var added = false;
  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() == 0) continue;
    final bytes = file.readAsBytesSync();
    loader.addFont(
      Future.value(ByteData.sublistView(Uint8List.fromList(bytes))),
    );
    added = true;
  }
  if (added) await loader.load();
}

Future<void> loadPoteVisualFonts() async {
  if (_loaded) return;
  _loaded = true;
  final dirs = _materialFontDirs();
  await _addFont('Roboto', [
    for (final d in dirs) ...[
      '$d/Roboto-Regular.ttf',
      '$d/Roboto-Medium.ttf',
      '$d/Roboto-Bold.ttf',
    ],
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
  ]);
  await _addFont('MaterialIcons', [
    for (final d in dirs) '$d/MaterialIcons-Regular.otf',
  ]);
}

/// Golden local: compara quando o PNG existe e não está vazio;
/// com `--update-goldens` sempre grava (inclusive o que falta).
/// No CI os PNGs não vão pro repo, então ausência não falha;
/// localmente, `POTE_REQUIRE_GOLDENS=1` transforma ausência em
/// falha pra prova visual não passar no escuro.
Future<void> expectPoteGolden(Finder finder, String name) async {
  final file = File('test/goldens/$name');
  final exists = file.existsSync() && file.lengthSync() > 0;
  if (!exists && !autoUpdateGoldenFiles) {
    if (Platform.environment['POTE_REQUIRE_GOLDENS'] == '1') {
      fail('Golden ausente ou vazio: test/goldens/$name');
    }
    return;
  }
  await expectLater(finder, matchesGoldenFile('goldens/$name'));
}
