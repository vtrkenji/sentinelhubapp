import 'dart:convert';

/// Aviso que chega por FCM. Campainha antiga manda só título e corpo.
/// O Guard manda source, kind e eventId para abrir a foto certa.
class IncomingAlert {
  final String title;
  final String body;
  final String source;
  final String kind;
  final String? eventId;
  final String? cameraId;
  final String? cameraName;

  const IncomingAlert({
    required this.title,
    required this.body,
    this.source = 'doorbell',
    this.kind = 'doorbell',
    this.eventId,
    this.cameraId,
    this.cameraName,
  });

  int? get guardEventId =>
      source == 'guard' && kind != 'health' ? int.tryParse(eventId ?? '') : null;

  bool get isHealth => source == 'guard' && kind == 'health';

  String encode() => jsonEncode({
        'source': source,
        'kind': kind,
        'title': title,
        'body': body,
        if (eventId != null) 'eventId': eventId,
        if (cameraId != null) 'cameraId': cameraId,
        if (cameraName != null) 'cameraName': cameraName,
      });
}

IncomingAlert alertFromPush({
  String? notificationTitle,
  String? notificationBody,
  Map<String, String> data = const {},
}) {
  final title = _firstText([
    notificationTitle,
    data['title'],
    'kTsentinel - Casa',
  ]);
  var body = _firstText([
    notificationBody,
    data['body'],
    data['message'],
    'Campainha acionada',
  ]);
  body = body
      .replaceAll(RegExp(r'\s*C[oó]digo RF:\s*\d+', caseSensitive: false), '')
      .trim();
  if (body.isEmpty) body = 'Campainha acionada';

  final source = data['source'] == 'guard' ? 'guard' : 'doorbell';
  final kind = _firstText([
    data['kind'],
    source == 'guard' ? 'motion' : 'doorbell',
  ]);
  return IncomingAlert(
    title: title,
    body: body,
    source: source,
    kind: kind,
    eventId: _optional(data['eventId']),
    cameraId: _optional(data['cameraId']),
    cameraName: _optional(data['cameraName']),
  );
}

/// Payload da notificação local. Texto antigo da campainha continua abrindo o histórico.
IncomingAlert alertFromPayload(String? payload) {
  if (payload == null || payload.isEmpty || payload == 'campainha') {
    return alertFromPush();
  }
  try {
    final decoded = jsonDecode(payload);
    if (decoded is Map) {
      return alertFromPush(
        data: decoded.map((key, value) => MapEntry(key.toString(), value.toString())),
      );
    }
  } catch (_) {}
  return alertFromPush();
}

String? _optional(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return null;
  return text;
}

String _firstText(List<String?> values) {
  for (final value in values) {
    final text = value?.trim();
    if (text != null && text.isNotEmpty) return text;
  }
  return '';
}
