import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AlertEntry {
  final String title;
  final String body;
  final DateTime time;
  final String? id;
  bool read;

  AlertEntry({
    required this.title,
    required this.body,
    DateTime? time,
    this.id,
    this.read = false,
  }) : time = time ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'title': title,
        'body': body,
        'time': time.toIso8601String(),
        'read': read,
        if (id != null) 'id': id,
      };

  factory AlertEntry.fromJson(Map<String, dynamic> json) => AlertEntry(
        title: (json['title'] ?? '').toString(),
        body: (json['body'] ?? '').toString(),
        time: DateTime.tryParse((json['time'] ?? '').toString()) ?? DateTime.now(),
        id: json['id']?.toString(),
        read: json['read'] == true,
      );
}

class AlertHistoryService extends ChangeNotifier {
  AlertHistoryService._internal();
  static final AlertHistoryService instance = AlertHistoryService._internal();

  static const _storageKey = 'alert_history_v1';
  static const _maxEntries = 30;
  static const _dedupWindow = Duration(seconds: 8);

  final List<AlertEntry> _alerts = [];

  List<AlertEntry> get alerts => List.unmodifiable(_alerts.reversed);

  int get unreadCount => _alerts.where((a) => !a.read).length;

  Future<void> load() async {
    _alerts
      ..clear()
      ..addAll(await _read());
    notifyListeners();
  }

  /// Grava o aviso e atualiza a lista em memória deste isolate.
  /// Retorna false quando o mesmo texto chegou de novo em poucos segundos
  /// (FCM + notificação local, ou o rádio repetindo o código).
  Future<bool> addAlert(AlertEntry entry) async {
    final stored = await _append(entry);
    if (stored == null) return false;
    _alerts
      ..clear()
      ..addAll(stored);
    notifyListeners();
    return true;
  }

  /// Usado no isolate de segundo plano, que não compartilha esta lista.
  static Future<bool> persistIncoming(String title, String body, {String? id}) async {
    final stored = await _append(AlertEntry(title: title, body: body, id: id));
    return stored != null;
  }

  void markAllRead() {
    for (var a in _alerts) {
      a.read = true;
    }
    notifyListeners();
    _write(_alerts);
  }

  void clear() {
    _alerts.clear();
    notifyListeners();
    _write(_alerts);
  }

  static Future<List<AlertEntry>?> _append(AlertEntry entry) async {
    final current = await _read();
    if (entry.id != null && current.any((item) => item.id == entry.id)) {
      return null;
    }
    if (current.isNotEmpty) {
      final last = current.last;
      final sameText = last.title == entry.title && last.body == entry.body;
      if (sameText && entry.time.difference(last.time).abs() < _dedupWindow) {
        return null;
      }
    }
    current.add(entry);
    while (current.length > _maxEntries) {
      current.removeAt(0);
    }
    await _write(current);
    return current;
  }

  static Future<List<AlertEntry>> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) => AlertEntry.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(List<AlertEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(entries.map((entry) => entry.toJson()).toList()),
    );
  }
}
