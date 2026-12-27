// Voltar do Detalhe na TV fraca (Leandro, 27/12/2026,
// 0.2.10): caiu num Descobrir preto, sem navegar. Corpo
// preto da casa só com rota acima do Shell; Shell no topo
// mostra o catálogo mesmo com flag vazada, e o contador
// do Detalhe soma/tirar uma vez só, com dono.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/simkl.dart';

const _item = MediaItem(
  title: 'Filme de Teste',
  year: 2026,
  endpointType: 'movies',
  rating: 8.0,
  genres: ['Drama'],
  overview: 'Um filme pra voltar dele.',
  runtime: 100,
  status: 'released',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('corpo preto só com rota acima do Shell', () {
    expect(
      shellHouseBlackBody(houseActive: true, shellOnTop: false),
      isTrue,
    );
    // Flag vazada com Shell no topo: catálogo aparece.
    expect(
      shellHouseBlackBody(houseActive: true, shellOnTop: true),
      isFalse,
    );
    expect(
      shellHouseBlackBody(houseActive: false, shellOnTop: false),
      isFalse,
    );
    expect(
      shellHouseBlackBody(houseActive: false, shellOnTop: true),
      isFalse,
    );
  });

  testWidgets('Detalhe na TV fraca soma e tira a casa uma vez', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final wasTv = AppSettings.deviceIsTv;
    final wasMemory = AppSettings.deviceTotalMemoryMb;
    final wasLowRam = AppSettings.deviceLowRam;
    AppSettings.deviceIsTv = true;
    AppSettings.deviceTotalMemoryMb = 917;
    AppSettings.deviceLowRam = true;
    detailHouseActive.value = 0;
    addTearDown(() {
      AppSettings.deviceIsTv = wasTv;
      AppSettings.deviceTotalMemoryMb = wasMemory;
      AppSettings.deviceLowRam = wasLowRam;
      detailHouseActive.value = 0;
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: appSettings.theme(Brightness.dark),
        home: const DetailPage(item: _item),
      ),
    );
    await tester.pump();
    expect(detailHouseActive.value, 1);

    // Capacidade relida no meio não pode vazar a contagem:
    // quem somou tira, independente do weakTv do dispose.
    AppSettings.deviceTotalMemoryMb = 4096;
    AppSettings.deviceLowRam = false;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(detailHouseActive.value, 0);
  });

  test('observador de rotas e pouso de foco ligados', () {
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, contains('navigatorObservers: [routeStackObserver]'));
    expect(source, contains('routeStackTick,'));
    expect(source, contains('shellOnTop: shellRouteIsOnTop'));
    expect(source, contains('_bodyWasHouseBlack && !houseBlack'));
    expect(source, contains('focus is FocusScopeNode'));
    expect(source, contains('_houseCounted'));
  });
}
