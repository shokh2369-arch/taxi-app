import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

const _kPrefsKey = 'rider_in_app_notifications_v1';
const _kMaxItems = 200;

/// A single in-app notification persisted locally (trip status, fare, etc.).
class InAppNotificationEntry {
  const InAppNotificationEntry({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.createdAtMs,
    this.tripId,
  });

  final String id;
  final String title;
  final String body;
  final String kind;
  final int createdAtMs;

  /// When set, [kind] `trip_status` rows with the same id share one list item.
  final String? tripId;

  DateTime get createdAt => DateTime.fromMillisecondsSinceEpoch(
        createdAtMs,
        isUtc: true,
      ).toLocal();

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'kind': kind,
        't': createdAtMs,
        if (tripId != null && tripId!.isNotEmpty) 'trip_id': tripId,
      };

  static InAppNotificationEntry? fromJson(Map<String, dynamic> m) {
    final id = m['id']?.toString();
    final body = m['body']?.toString();
    if (id == null || id.isEmpty || body == null || body.trim().isEmpty) {
      return null;
    }
    final t = m['t'];
    final ms = t is int
        ? t
        : (t is num
            ? t.toInt()
            : DateTime.now().millisecondsSinceEpoch);
    final rawTrip = m['trip_id']?.toString().trim();
    return InAppNotificationEntry(
      id: id,
      title: (m['title']?.toString() ?? '').trim(),
      body: body.trim(),
      kind: (m['kind']?.toString() ?? 'general').trim(),
      createdAtMs: ms,
      tripId: (rawTrip != null && rawTrip.isNotEmpty) ? rawTrip : null,
    );
  }
}

/// Persists rider-facing notifications on device (no backend inbox).
class InAppNotificationStore {
  InAppNotificationStore(this._prefs);

  final SharedPreferences _prefs;

  Future<List<InAppNotificationEntry>> load() async {
    final raw = _prefs.getString(_kPrefsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final out = <InAppNotificationEntry>[];
      for (final e in decoded) {
        if (e is Map) {
          final row = InAppNotificationEntry.fromJson(
            Map<String, dynamic>.from(e),
          );
          if (row != null) out.add(row);
        }
      }
      out.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<void> add({
    required String title,
    required String body,
    String kind = 'general',
  }) async {
    final titleT = title.trim();
    final bodyT = body.trim();
    if (bodyT.isEmpty) return;

    final list = await load();
    final id =
        '${DateTime.now().microsecondsSinceEpoch}_${list.length}';
    list.insert(
      0,
      InAppNotificationEntry(
        id: id,
        title: titleT,
        body: bodyT,
        kind: kind,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    while (list.length > _kMaxItems) {
      list.removeLast();
    }
    await _save(list);
  }

  /// One row per [tripId]: updates title/body/time instead of appending.
  Future<void> upsertTripStatus({
    required String tripId,
    required String title,
    required String body,
  }) async {
    final titleT = title.trim();
    final bodyT = body.trim();
    final tid = tripId.trim();
    if (bodyT.isEmpty || tid.isEmpty) return;

    final list = await load();
    final idx = list.indexWhere(
      (e) => e.kind == 'trip_status' && e.tripId == tid,
    );
    final now = DateTime.now().millisecondsSinceEpoch;

    if (idx >= 0) {
      final old = list[idx];
      list[idx] = InAppNotificationEntry(
        id: old.id,
        title: titleT,
        body: bodyT,
        kind: 'trip_status',
        tripId: tid,
        createdAtMs: now,
      );
    } else {
      final id = '${DateTime.now().microsecondsSinceEpoch}_${list.length}';
      list.insert(
        0,
        InAppNotificationEntry(
          id: id,
          title: titleT,
          body: bodyT,
          kind: 'trip_status',
          tripId: tid,
          createdAtMs: now,
        ),
      );
    }
    list.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    while (list.length > _kMaxItems) {
      list.removeLast();
    }
    await _save(list);
  }

  Future<void> _save(List<InAppNotificationEntry> list) async {
    final enc = jsonEncode(list.map((e) => e.toJson()).toList());
    await _prefs.setString(_kPrefsKey, enc);
  }

  Future<void> clear() async {
    await _prefs.remove(_kPrefsKey);
  }
}
