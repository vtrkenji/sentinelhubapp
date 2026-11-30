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
