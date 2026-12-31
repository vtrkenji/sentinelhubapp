import 'package:flutter/foundation.dart';

/// Navegação principal do app. O push abre a aba Alertas.
class AppNav {
  static const cameras = 0;
  static const alerts = 1;
  static const house = 2;
  static const settings = 3;

  static final tab = ValueNotifier<int>(cameras);
  static final focusEventId = ValueNotifier<int?>(null);

  static void openAlerts({int? eventId}) {
    focusEventId.value = eventId;
    tab.value = alerts;
  }
}
