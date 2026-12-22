import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart';

void main() {
  testWidgets('placeholder da fileira tem altura exata da carregada',
      (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      }),
    ));
    // Largo + cabeçalho lateral (padrão): corpo + 14.
    expect(homeRowPlaceholderHeight(ctx),
        posterCardHeight(150, CardImageFormat.poster, compact: false) + 14);
    expect(
        homeRowPlaceholderHeight(ctx, kind: HomeRowKind.streaming), 132 + 14);
    expect(homeRowPlaceholderHeight(ctx, kind: HomeRowKind.sports), 168 + 14);
  });
}
