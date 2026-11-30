/// Texto que o app mostra quando a campainha (ou o Guard) manda um push.
class IncomingAlert {
  final String title;
  final String body;

  const IncomingAlert({required this.title, required this.body});
}

/// O gateway manda título e corpo no notification payload. Mensagens só de
/// dados usam as mesmas chaves. O código RF fica no log do WT32, não na tela.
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
  return IncomingAlert(title: title, body: body);
}

String _firstText(List<String?> values) {
  for (final value in values) {
    final text = value?.trim();
    if (text != null && text.isNotEmpty) return text;
  }
  return '';
}
