import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sentinel_hub/services/alert_history_service.dart';
import 'package:sentinel_hub/services/doorbell_alert.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('tira o código RF do texto e usa o fallback da campainha', () {
    final alert = alertFromPush(
      notificationTitle: 'kTsentinel - Casa',
      notificationBody: 'Campainha acionada! Codigo RF: 482193',
    );

    expect(alert.title, 'kTsentinel - Casa');
    expect(alert.body, 'Campainha acionada!');
  });

  test('mensagem só de dados cai no texto padrão', () {
    final alert = alertFromPush(data: {'type': 'doorbell'});
    expect(alert.title, 'kTsentinel - Casa');
    expect(alert.body, 'Campainha acionada');
    expect(alert.source, 'doorbell');
    expect(alert.guardEventId, isNull);
  });

  test('push de saúde do Guard abre o painel, sem foto de evento', () {
    final alert = alertFromPush(data: {
      'source': 'guard',
      'kind': 'health',
      'title': 'kTsentinel - Casa',
      'body': 'Câmera offline: Varanda',
    });

    expect(alert.source, 'guard');
    expect(alert.kind, 'health');
    expect(alert.isHealth, isTrue);
    expect(alert.guardEventId, isNull);
    expect(alert.body, 'Câmera offline: Varanda');
  });

  test('push do Guard aponta o evento para abrir a foto', () {
    final alert = alertFromPush(data: {
      'source': 'guard',
      'kind': 'loiter',
      'title': 'kTsentinel - Casa',
      'body': 'Pessoa parada há 5s: Camera 1 às 12:00:00',
      'eventId': '42',
      'cameraId': '1',
      'cameraName': 'Camera 1',
    });

    expect(alert.source, 'guard');
    expect(alert.kind, 'loiter');
    expect(alert.guardEventId, 42);

    final roundTrip = alertFromPayload(alert.encode());
    expect(roundTrip.guardEventId, 42);
    expect(roundTrip.cameraName, 'Camera 1');
  });

  test('o mesmo push não entra duas vezes no histórico', () async {
    final first = await AlertHistoryService.persistIncoming(
      'kTsentinel - Casa',
      'Campainha acionada',
      id: 'msg-1',
    );
    final second = await AlertHistoryService.persistIncoming(
      'kTsentinel - Casa',
      'Campainha acionada',
      id: 'msg-1',
    );

    expect(first, isTrue);
    expect(second, isFalse);

    await AlertHistoryService.instance.load();
    expect(AlertHistoryService.instance.alerts, hasLength(1));
    expect(AlertHistoryService.instance.unreadCount, 1);
  });
}
