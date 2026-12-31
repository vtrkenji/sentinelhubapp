import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:media_kit/media_kit.dart';

import 'config/app_config.dart';
import 'firebase_options.dart';
import 'screens/home_screen.dart';
import 'services/alert_history_service.dart';
import 'services/app_globals.dart';
import 'services/app_nav.dart';
import 'services/doorbell_alert.dart';
import 'services/fcm_subscription_service.dart';

// Global keys are provided by services/app_globals.dart

// FCM global state
const String _androidNotificationChannelId = 'campainha_alertas';
const String _androidNotificationChannelName = 'Campainha';

late FlutterLocalNotificationsPlugin _fcmNotificationsPlugin;

const AndroidNotificationChannel _highPriorityChannel = AndroidNotificationChannel(
  _androidNotificationChannelId,
  _androidNotificationChannelName,
  description: 'Alertas de campainha e segurança do aplicativo kTsentinel.',
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
);

FlutterLocalNotificationsPlugin _createLocalNotificationsPlugin() =>
    FlutterLocalNotificationsPlugin();

Future<void> _initializeForegroundNotifications(
  FlutterLocalNotificationsPlugin plugin,
) async {
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@drawable/ic_stat_notify');

  const initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
  );

    await plugin.initialize(
    initializationSettings,
    onDidReceiveNotificationResponse: (NotificationResponse response) {
      debugPrint('[kTsentinel FCM] Notificação tocada: ${response.payload ?? "sem payload"}');
      openAlert(alertFromPayload(response.payload));
    },
  );

  final androidPlugin =
      plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.createNotificationChannel(_highPriorityChannel);
}

void _showAlertNotification(FlutterLocalNotificationsPlugin plugin, IncomingAlert alert) {
  plugin.show(
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
    alert.title,
    alert.body,
    NotificationDetails(
      android: AndroidNotificationDetails(
        _androidNotificationChannelId,
        _androidNotificationChannelName,
        channelDescription: _highPriorityChannel.description,
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        ticker: 'Campainha kTsentinel',
        icon: '@drawable/ic_stat_notify',
      ),
    ),
    payload: alert.encode(),
  );
}

IncomingAlert? _pendingAlert;
DateTime? _lastAlertOpen;

IncomingAlert alertFromMessage(RemoteMessage message) {
  return alertFromPush(
    notificationTitle: message.notification?.title,
    notificationBody: message.notification?.body,
    data: message.data.map((key, value) => MapEntry(key, value.toString())),
  );
}

void openAlert(IncomingAlert alert) {
  final now = DateTime.now();
  if (_lastAlertOpen != null && now.difference(_lastAlertOpen!) < const Duration(seconds: 2)) {
    return;
  }
  final nav = navigatorKey.currentState;
  if (nav == null) {
    _pendingAlert = alert;
    return;
  }
  _lastAlertOpen = now;
  nav.popUntil((route) => route.isFirst);
  AppNav.openAlerts(eventId: alert.guardEventId);
}

Future<void> _recordPush(RemoteMessage message) async {
  final alert = alertFromMessage(message);
  await AlertHistoryService.persistIncoming(
    alert.title,
    alert.body,
    id: message.messageId,
  );
}

// ============================================================================
// FIREBASE CLOUD MESSAGING (FCM) INITIALIZATION AND HANDLERS
// ============================================================================

Future<void> _initializeFirebaseForAndroid() async {
  if (!Platform.isAndroid) {
    debugPrint('[kTsentinel FCM] Plataforma não Android: Firebase FCM desativado.');
    return;
  }

  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    debugPrint('[kTsentinel FCM] Firebase inicializado com sucesso no Android.');
  } catch (e, stackTrace) {
    debugPrint('[kTsentinel FCM] Erro ao inicializar Firebase no Android: $e\n$stackTrace');
  }
}

/// Background handler for FCM messages when app is closed or in background.
/// This must be a top-level function as per Firebase Messaging documentation.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('[kTsentinel FCM] Mensagem recebida em segundo plano');
  debugPrint('[kTsentinel FCM] Dados: ${message.data}');
  debugPrint('[kTsentinel FCM] Título: ${message.notification?.title ?? message.data['title'] ?? 'sem título'}');
  debugPrint('[kTsentinel FCM] Corpo: ${message.notification?.body ?? message.data['body'] ?? 'sem corpo'}');

  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

    final plugin = _createLocalNotificationsPlugin();
    await _initializeForegroundNotifications(plugin);

    await _recordPush(message);
    // Com payload de notificação o Android já mostra o aviso. Um show() local
    // aqui gerava o segundo balão (e, no Samsung, um ícone inválido derrubava o app).
    if (message.notification == null) {
      _showAlertNotification(plugin, alertFromMessage(message));
      debugPrint('[kTsentinel FCM] Notificação local exibida em segundo plano');
    }
  } catch (e, stackTrace) {
    debugPrint('[kTsentinel FCM] Erro ao processar mensagem em segundo plano: $e\n$stackTrace');
  }
}



// ============================================================================
// FUNÇÃO MAIN
// ============================================================================
void main() {
  // TUDO deve estar dentro do runZonedGuarded para evitar o erro "Zone mismatch"
  runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();
    MediaKit.ensureInitialized();

    if (Platform.isAndroid) {
      await _initializeFirebaseForAndroid();
    } else {
      debugPrint('[kTsentinel] Plataforma não Android: Firebase/FCM não inicializado.');
    }

    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      debugPrint('FlutterError capturado: ${details.exceptionAsString()}');
      if (details.stack != null) {
        debugPrint(details.stack.toString());
      }
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      return Material(
        color: AppConfig.backgroundColor,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Text(
              'O aplicativo encontrou um erro inesperado.\nTente reiniciar.\n\n${details.exceptionAsString()}',
              style: const TextStyle(color: AppConfig.textColor, fontSize: 16),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    };

    runApp(const SentinelApp());
  }, (error, stackTrace) {
    debugPrint('Erro não capturado: $error');
    debugPrint(stackTrace.toString());
  });
}

// ============================================================================
// APLICAÇÃO (UI)
// ============================================================================
class SentinelApp extends StatefulWidget {
  const SentinelApp({super.key});

  @override
  State<SentinelApp> createState() => _SentinelAppState();
}

class _SentinelAppState extends State<SentinelApp> {
  @override
  void initState() {
    super.initState();
    AlertHistoryService.instance.load();
    if (Platform.isAndroid) {
      _iniciarServicosComSeguranca();
    } else {
      debugPrint('[kTsentinel] Sistema operacional não Android: sem serviços de FCM.');
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = _pendingAlert;
      if (pending != null) {
        _pendingAlert = null;
        openAlert(pending);
      }
    });
  }

  Future<void> _iniciarServicosComSeguranca() async {
    debugPrint('[kTsentinel FCM] Inicializando serviços de notificações do app.');
    _fcmNotificationsPlugin = _createLocalNotificationsPlugin();
    await _requestNotificationPermission();
    await _initializeFCMService();
  }

  Future<void> _initializeFCMService() async {
    try {
      _fcmNotificationsPlugin = _createLocalNotificationsPlugin();
      await _initializeForegroundNotifications(_fcmNotificationsPlugin);

      debugPrint('[kTsentinel FCM] Inicializando Firebase Cloud Messaging...');

      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      final status = settings.authorizationStatus;
      if (status == AuthorizationStatus.authorized ||
          status == AuthorizationStatus.provisional) {
        debugPrint('[kTsentinel FCM] Permissões de notificação concedidas');
      } else {
        debugPrint('[kTsentinel FCM] Permissões de notificação não concedidas. Status: $status');
      }

      final token = await FirebaseMessaging.instance.getToken();
      debugPrint('[kTsentinel FCM] Token FCM: $token');

      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        debugPrint('[kTsentinel FCM] Mensagem recebida em primeiro plano');
        debugPrint('[kTsentinel FCM] Título: ${message.notification?.title ?? message.data['title'] ?? 'sem título'}');
        debugPrint('[kTsentinel FCM] Corpo: ${message.notification?.body ?? message.data['body'] ?? 'sem corpo'}');

        try {
          final alert = alertFromMessage(message);
          await AlertHistoryService.instance.addAlert(
            AlertEntry(title: alert.title, body: alert.body, id: message.messageId),
          );
          _showAlertNotification(_fcmNotificationsPlugin, alert);
        } catch (e, stackTrace) {
          debugPrint('[kTsentinel FCM] Erro ao processar mensagem em primeiro plano: $e\n$stackTrace');
        }
      });

      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) async {
        debugPrint('[kTsentinel FCM] Abertura via toque na notificação: ${message.data}');
        await _recordPush(message);
        await AlertHistoryService.instance.load();
        openAlert(alertFromMessage(message));
      });

      final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        debugPrint('[kTsentinel FCM] Notificação aberta ao iniciar o app: ${initialMessage.data}');
        await _recordPush(initialMessage);
        await AlertHistoryService.instance.load();
        openAlert(alertFromMessage(initialMessage));
      }

      // Subscribe to all module FCM topics
      await _subscribeToAllModuleTopics();
    } catch (e, stackTrace) {
      debugPrint('[kTsentinel FCM] Falha ao inicializar Firebase Cloud Messaging: $e\n$stackTrace');
    }
  }

  Future<void> _subscribeToAllModuleTopics() async {
    await FcmSubscriptionService.subscribeToAllModuleTopics();
  }

  Future<void> _requestNotificationPermission() async {
    if (!Platform.isAndroid) return;

    final androidPlugin =
        _fcmNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidPlugin != null) {
      final granted = await androidPlugin.requestNotificationsPermission();
      debugPrint('[kTsentinel FCM] Permissão de notificação do plugin local: $granted');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'kTsentinel',
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: AppConfig.backgroundColor,
        canvasColor: AppConfig.backgroundColor,
        cardColor: AppConfig.cardColor,
        primaryColor: AppConfig.accentColor,
        colorScheme: const ColorScheme.dark(
          primary: AppConfig.accentColor,
          secondary: AppConfig.accentColor,
          surface: AppConfig.cardColor,
          error: AppConfig.alertColor,
          onPrimary: AppConfig.backgroundColor,
          onSecondary: AppConfig.backgroundColor,
          onSurface: AppConfig.textColor,
          onError: AppConfig.backgroundColor,
        ),
        textTheme: ThemeData.dark().textTheme.apply(
              bodyColor: AppConfig.textColor,
              displayColor: AppConfig.textColor,
            ),
        appBarTheme: AppBarTheme(
          backgroundColor: AppConfig.cardColor.withAlpha((0.92 * 255).round()),
          elevation: 0,
          iconTheme: const IconThemeData(color: AppConfig.accentColor),
          titleTextStyle: const TextStyle(
            color: AppConfig.textColor,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
          actionsIconTheme: const IconThemeData(color: AppConfig.accentColor),
        ),
        inputDecorationTheme: InputDecorationTheme(
          fillColor: AppConfig.cardColor,
          filled: true,
          hintStyle: const TextStyle(color: AppConfig.mutedTextColor),
          labelStyle: TextStyle(color: AppConfig.textColor.withAlpha((0.92 * 255).round())),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: AppConfig.accentColor.withAlpha((0.16 * 255).round())),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: AppConfig.accentColor.withAlpha((0.16 * 255).round())),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: AppConfig.accentColor.withAlpha((0.40 * 255).round())),
          ),
        ),
        cardTheme: CardThemeData(
          color: AppConfig.cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppConfig.accentColor.withAlpha((0.10 * 255).round())),
          ),
          elevation: 2,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppConfig.accentColor,
            foregroundColor: AppConfig.backgroundColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppConfig.accentColor,
            side: BorderSide(color: AppConfig.accentColor.withAlpha((0.30 * 255).round())),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: AppConfig.accentColor,
          ),
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
          backgroundColor: AppConfig.cardColor,
          selectedItemColor: AppConfig.accentColor,
          unselectedItemColor: AppConfig.textColor.withAlpha((0.68 * 255).round()),
          selectedIconTheme: const IconThemeData(color: AppConfig.accentColor),
          unselectedIconTheme: IconThemeData(color: AppConfig.textColor.withAlpha((0.68 * 255).round())),
          type: BottomNavigationBarType.fixed,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF090E13),
          indicatorColor: AppConfig.accentColor.withAlpha(40),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              color: selected ? AppConfig.accentColor : AppConfig.mutedTextColor,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color: selected ? AppConfig.accentColor : AppConfig.mutedTextColor,
            );
          }),
        ),
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: AppConfig.cardColor,
          contentTextStyle: TextStyle(color: AppConfig.textColor),
          actionTextColor: AppConfig.accentColor,
        ),
      ),
      home: const HomeScreen(), // A sua tela principal original!
    );
  }
}