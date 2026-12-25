import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/text_context_menu.dart';

void main() {
  Future<void> mockClipboard(WidgetTester tester, String text) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.getData') return {'text': text};
          if (call.method == 'Clipboard.hasStrings') {
            return {'value': text.isNotEmpty};
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
  }

  testWidgets('campo oculto: clique direito oferece Colar e cola', (
    tester,
  ) async {
    await mockClipboard(tester, 'token-colado');
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(
            controller: controller,
            obscureText: true,
            contextMenuBuilder: poteTextContextMenu(obscureText: true),
            decoration: const InputDecoration(
              labelText: 'Token da AniList (reserva)',
            ),
          ),
        ),
      ),
    );
    final field = find.byType(TextField);
    // Clique direito sem foco prévio: era aqui que o menu
    // padrão nascia sem Colar.
    await tester.tap(field, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Cut'), findsNothing);
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(controller.text, 'token-colado');
  });

  testWidgets('campo comum: menu garante Colar', (tester) async {
    await mockClipboard(tester, 'busca-colada');
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(
            controller: controller,
            contextMenuBuilder: poteTextContextMenu(),
            decoration: const InputDecoration(labelText: 'Buscar'),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(controller.text, 'busca-colada');
  });

  testWidgets('endereço da extensão: clique direito oferece Colar e cola', (
    tester,
  ) async {
    await mockClipboard(tester, 'https://ext.exemplo/manifest.json');
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.light),
        home: const Scaffold(
          body: SingleChildScrollView(child: ExtensionsManager()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final field = find.widgetWithText(TvTextField, 'Endereço da extensão');
    expect(field, findsOneWidget);
    await tester.tap(field, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    final inner = tester.widget<TextField>(
      find.descendant(of: field, matching: find.byType(TextField)),
    );
    expect(inner.controller!.text, 'https://ext.exemplo/manifest.json');
  });

  test('auditoria: nenhum campo cru nasce sem menu Colar', () {
    final offenders = <String>[];
    final fieldPattern = RegExp(
      r'\b(TextField|TextFormField|CupertinoTextField|CupertinoSearchTextField|SearchBar)\s*\(',
    );
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final match in fieldPattern.allMatches(source)) {
        // TvTextField é o componente do app e já liga o menu
        // padrão; o TextField interno dele recebe o fallback.
        final before = source.substring(
          match.start >= 2 ? match.start - 2 : 0,
          match.start,
        );
        if (before == 'Tv') continue;
        var depth = 0;
        var end = match.end - 1;
        for (; end < source.length; end++) {
          if (source[end] == '(') depth++;
          if (source[end] == ')' && --depth == 0) break;
        }
        final constructor = source.substring(match.start, end + 1);
        if (!constructor.contains('contextMenuBuilder:')) {
          final line =
              '\n'.allMatches(source.substring(0, match.start)).length + 1;
          offenders.add('${entity.path}:$line ${match.group(1)}');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
