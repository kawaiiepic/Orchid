import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One persistent FIFO per remembered account. SharedPreferences updates its
/// cache synchronously, so keep each read-modify-write free of await points.
class PendingListens {
  PendingListens(this._prefs, String owner)
      : _key = 'orchid_pending_listens_v1_$owner';

  final SharedPreferences _prefs;
  final String _key;
  static const capacity = 500;

  List<String> get _rows => _prefs.getStringList(_key) ?? [];

  Map<String, dynamic>? _decode(String row) {
    try {
      final data = jsonDecode(row);
      if (data is Map<String, dynamic> &&
          data['eventId'] is String &&
          data['startedAt'] is int) {
        return data;
      }
    } on FormatException {
      // A damaged entry must not block subsequent listens.
    }
    return null;
  }

  Future<void> add(Map<String, dynamic> event) async {
    final rows = _rows;
    if (rows.any((row) => _decode(row)?['eventId'] == event['eventId'])) return;
    rows.add(jsonEncode(event));
    if (rows.length > capacity) rows.removeRange(0, rows.length - capacity);
    await _prefs.setStringList(_key, rows);
  }

  bool get isEmpty => _rows.isEmpty;

  Future<void> drain({
    required bool Function() canSend,
    required Future<void> Function(Map<String, dynamic>) send,
  }) async {
    while (canSend()) {
      final row = _rows.firstOrNull;
      if (row == null) return;
      final event = _decode(row);
      // POST /history rejects starts older than seven days.
      final oldest = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 7 * 86400;
      if (event != null && (event['startedAt'] as int) >= oldest) {
        await send(event);
      }
      // New listens may have arrived or evicted this row during the request.
      final remaining = _rows;
      if (!remaining.remove(row)) continue;
      if (remaining.isEmpty) {
        await _prefs.remove(_key);
      } else {
        await _prefs.setStringList(_key, remaining);
      }
    }
  }
}
