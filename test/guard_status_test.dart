import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_hub/screens/status_board.dart';
import 'package:sentinel_hub/services/guard_service.dart';

void main() {
  test('status do Guard guarda internet, olho e câmeras', () {
    final st = GuardStatus.fromJson({
      'armed': true,
      'scheduleActive': true,
      'personModel': 'ok',
      'internet': true,
      'fcmConfigured': true,
      'warnings': ['armado, porém nenhuma câmera online'],
      'cameras': [
        {'id': 1, 'name': 'Varanda', 'state': 'online', 'isActive': true},
        {'id': 2, 'name': 'Quintal', 'state': 'offline', 'isActive': true},
      ],
    });

    expect(st.active, isTrue);
    expect(st.cameras, 2);
    expect(st.internet, isTrue);
    expect(st.personModel, 'ok');
    expect(st.cameraStates.first['name'], 'Varanda');
    expect(st.warnings, isNotEmpty);
  });

  test('status antigo sem internet continua válido', () {
    final st = GuardStatus.fromJson({
      'armed': false,
      'scheduleActive': false,
      'cameras': [],
    });
    expect(st.internet, isNull);
    expect(st.personModel, 'off');
  });

  testWidgets('aba Status mostra peças e câmeras', (tester) async {
    final st = GuardStatus.fromJson({
      'armed': true,
      'scheduleActive': true,
      'personModel': 'ok',
      'internet': false,
      'warnings': ['notebook sem internet; o push não sai de casa'],
      'cameras': [
        {'id': 1, 'name': 'Varanda', 'state': 'online', 'isActive': true},
      ],
    });

    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatusBoard(
          loading: false,
          guardOnline: true,
          phoneOnline: true,
          status: st,
          error: null,
          onRefresh: () async {},
        ),
      ),
    ));

    expect(find.text('ESTADO DA CASA'), findsOneWidget);
    expect(find.text('Guard'), findsOneWidget);
    expect(find.text('Internet da casa'), findsOneWidget);
    expect(find.text('Sem conexão'), findsOneWidget);
    expect(find.text('Olho de pessoa'), findsOneWidget);
    expect(find.text('Varanda'), findsOneWidget);
    expect(find.text('No ar'), findsOneWidget);
    expect(
      find.text('O notebook está sem internet. Os avisos não saem de casa.'),
      findsOneWidget,
    );
  });

  testWidgets('aba Status distingue Guard fora e celular sem internet',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatusBoard(
          loading: false,
          guardOnline: false,
          phoneOnline: false,
          status: null,
          error: 'Guard não respondeu',
          onRefresh: () async {},
        ),
      ),
    ));

    expect(find.text('Guard sem resposta'), findsOneWidget);
    expect(
      find.text(
          'Este aparelho está sem internet. Confira a conexão daqui antes de olhar a casa.'),
      findsOneWidget,
    );
    expect(find.text('Sem o Guard, as câmeras não aparecem.'), findsOneWidget);
  });
}
