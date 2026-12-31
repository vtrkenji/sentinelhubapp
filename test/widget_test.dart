// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sentinel_hub/config/app_config.dart';
import 'package:sentinel_hub/main.dart';
import 'package:sentinel_hub/services/app_nav.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AppNav.tab.value = AppNav.cameras;
    AppNav.focusEventId.value = null;
  });

  testWidgets('App loads kTsentinel command center', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SentinelApp());

    expect(find.bySemanticsLabel('kTsentinel logo'), findsOneWidget);
  });

  testWidgets('Home screen shows empty state when no cameras are registered',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SentinelApp());
    await tester.pumpAndSettle();

    expect(find.text('Nenhuma câmera cadastrada'), findsOneWidget);
    expect(find.text('Câmeras'), findsOneWidget);
    expect(find.text('Alertas'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_rounded), findsNothing);
    expect(find.text('Casa'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);
  });

  testWidgets('Ajustes reúne vigia, câmeras, módulos e atualizações',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SentinelApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();

    expect(find.text('Funções e horários'), findsOneWidget);
    expect(find.text('Conexão do Guard'), findsOneWidget);
    expect(find.text('Câmeras'), findsWidgets);
    expect(find.text('Módulos ESP32'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Atualizações'), 200);
    expect(find.text('Atualizações'), findsOneWidget);
  });

  testWidgets('Home shows one place when a camera has several RTSP URLs',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'saved_cameras': json.encode([
        {
          'id': 1,
          'name': 'Portao',
          'rtspUrl': 'rtsp://127.0.0.1/portao',
          'isActive': true,
        },
        {
          'id': 2,
          'name': 'Varanda',
          'rtspUrl': 'rtsp://127.0.0.1/varanda',
          'extraRtspUrls': ['rtsp://127.0.0.1/varanda2'],
          'isActive': true,
        },
      ]),
    });
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SentinelApp());
    await tester.pumpAndSettle();

    expect(find.text('Portao'), findsWidgets);
    expect(find.text('Varanda'), findsWidgets);
    expect(find.text('Varanda 2'), findsOneWidget);
    expect(find.text('Conectar todas'), findsOneWidget);

    final cards = tester.widgetList<Card>(find.byType(Card));
    expect(cards, isNotEmpty);
    for (final card in cards) {
      final shape = card.shape! as RoundedRectangleBorder;
      expect(shape.side.color, AppConfig.accentColor);
    }
  });

  testWidgets('Home groups cameras that share a group name',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'saved_cameras': json.encode([
        {
          'id': 1,
          'name': 'Portao',
          'rtspUrl': 'rtsp://127.0.0.1/portao',
          'isActive': true,
        },
        {
          'id': 2,
          'name': 'Varanda',
          'rtspUrl': 'rtsp://127.0.0.1/varanda',
          'groupName': 'Varanda',
          'isActive': true,
        },
        {
          'id': 3,
          'name': 'Varanda2',
          'rtspUrl': 'rtsp://127.0.0.1/varanda2',
          'groupName': 'Varanda',
          'isActive': true,
        },
      ]),
    });
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SentinelApp());
    await tester.pumpAndSettle();

    expect(find.text('Portao'), findsWidgets);
    expect(find.text('Varanda'), findsWidgets);
    expect(find.text('Varanda2'), findsOneWidget);
    expect(find.text('Conectar todas'), findsOneWidget);
  });
}
