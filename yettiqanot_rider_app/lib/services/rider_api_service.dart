import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';

class RiderApiException implements Exception {
  RiderApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.retryAfterSeconds,
  });

  /// Backend `error.code` (e.g. `telegram_not_linked`, `abuse_blocked`), or
  /// one of the app-side synthetic codes: `timeout`, `network`,
  /// `invalid_response`, `api_not_configured`.
  final String code;

  /// Backend `error.message` if the response had a JSON envelope, otherwise
  /// a generic fallback that callers may localize.
  final String message;

  final int? statusCode;

  /// Seconds until the rider can retry. Sourced (in priority order) from
  /// the JSON error body's `retry_after_seconds` / `retryAfterSeconds`
  /// fields and the `Retry-After` HTTP header.
  final int? retryAfterSeconds;

  /// Backend anti-abuse: rider has been temporarily blocked from creating
  /// new requests after too many post-accept cancellations. Returned as
  /// HTTP 403 from `POST /v1/rider/requests`.
  bool get isAbuseBlocked => code == 'abuse_blocked';

  @override
  String toString() => 'RiderApiException($code): $message';
}

class RiderRideRequestView {
  RiderRideRequestView({
    required this.id,
    this.estimatedPriceSom,
    this.etaMinutes,
  });

  /// Ride request id from the API (numeric or UUID string).
  final String id;

  /// Server `estimated_price` after `POST .../destination` (integer so'm).
  final int? estimatedPriceSom;
  final int? etaMinutes;
}

/// Response from `POST .../confirm` (idempotent: same JSON if already confirmed).
class RiderConfirmResult {
  RiderConfirmResult({
    required this.requestId,
    this.status,
    required this.destinationConfirmed,
    this.tripId,
  });

  factory RiderConfirmResult.fromJson(
    Map<String, dynamic> json, {
    String? fallbackRequestId,
  }) {
    final root = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final rawId = root['request_id'] ?? root['requestId'];
    final id =
        RiderApiService.parseStringId(rawId) ?? fallbackRequestId;
    if (id == null) {
      throw RiderApiException(
        code: 'invalid_response',
        message: 'Missing request_id after confirm',
      );
    }
    final dc = root['destination_confirmed'] ?? root['destinationConfirmed'];
    final ok = root['ok'] == true || root['ok'] == 1;
    final tripId = RiderApiService.parseStringId(
          root['trip_id'] ??
              root['tripId'] ??
              (root['trip'] is Map ? (root['trip'] as Map)['id'] : null) ??
              (root['trip'] is Map ? (root['trip'] as Map)['trip_id'] : null),
        ) ??
        RiderApiService.parseStringId(
          (root['data'] is Map ? (root['data'] as Map)['trip_id'] : null),
        );
    return RiderConfirmResult(
      requestId: id,
      status: root['status']?.toString(),
      destinationConfirmed: dc == true || dc == 1 || ok,
      tripId: tripId,
    );
  }

  final String requestId;
  final String? status;
  final bool destinationConfirmed;
  final String? tripId;
}

/// Result of polling `GET /v1/rider/trips/active` while waiting for assignment.
class RiderActiveTripAssignment {
  const RiderActiveTripAssignment({
    this.tripId,
    this.assignmentEnded = false,
  });

  /// Non-empty trip id when a driver has been assigned / trip exists.
  final String? tripId;

  /// When true, stop polling: request will not complete (cancelled, expired, …).
  final bool assignmentEnded;
}

/// Snapshot from `GET /trip/:id` (shape varies; fields are best-effort).
class RiderTripSnapshot {
  RiderTripSnapshot({
    required this.id,
    required this.status,
    this.driverId,
    this.driverPresent = false,
    this.driverName,
    this.driverPhone,
    this.driverCarMake,
    this.driverCarModel,
    this.driverCarPlate,
    this.driverCarColor,
    this.driverRating,
    this.driverPhotoUrl,
    this.driverLat,
    this.driverLng,
    this.driverHeading,
    this.pickupLat,
    this.pickupLng,
    this.dropLat,
    this.dropLng,
    this.fareEstimate,
    this.raw,
  });

  final String id;
  final String status;

  /// Internal driver user id (string) when the backend returns `driver.id`.
  final String? driverId;

  /// True when the backend returned a `driver` object, even if identity fields
  /// (name/phone) are currently missing.
  final bool driverPresent;

  final String? driverName;
  final String? driverPhone;
  final String? driverCarMake;
  final String? driverCarModel;
  final String? driverCarPlate;
  final String? driverCarColor;
  final double? driverRating;
  final String? driverPhotoUrl;

  /// Live driver coordinates from `GET /trip/:id` and the trip WebSocket.
  /// Both must be non-null for the rider map to plot the driver marker.
  final double? driverLat;
  final double? driverLng;

  /// Optional bearing (degrees, 0–360) used to rotate the car marker.
  final double? driverHeading;

  /// Pickup/drop coordinates so the rider's live trip map can show the route
  /// endpoints without an extra request.
  final double? pickupLat;
  final double? pickupLng;
  final double? dropLat;
  final double? dropLng;

  final double? fareEstimate;
  final Map<String, dynamic>? raw;

  bool get hasDriverLocation => driverLat != null && driverLng != null;
  bool get hasPickup => pickupLat != null && pickupLng != null;
  bool get hasDrop => dropLat != null && dropLng != null;

  /// Returns a copy of this snapshot with updated live fields. Used by the
  /// active-trip screen so a `driver_location` WebSocket frame can apply
  /// immediately, without needing a full `_refresh()` round-trip.
  RiderTripSnapshot copyWith({
    double? driverLat,
    double? driverLng,
    double? driverHeading,
  }) {
    return RiderTripSnapshot(
      id: id,
      status: status,
      driverId: driverId,
      driverPresent: driverPresent,
      driverName: driverName,
      driverPhone: driverPhone,
      driverCarMake: driverCarMake,
      driverCarModel: driverCarModel,
      driverCarPlate: driverCarPlate,
      driverCarColor: driverCarColor,
      driverRating: driverRating,
      driverPhotoUrl: driverPhotoUrl,
      driverLat: driverLat ?? this.driverLat,
      driverLng: driverLng ?? this.driverLng,
      driverHeading: driverHeading ?? this.driverHeading,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      dropLat: dropLat,
      dropLng: dropLng,
      fareEstimate: fareEstimate,
      raw: raw,
    );
  }

  /// True once the driver record (name or phone) is populated, i.e. a
  /// driver has accepted the request and the rider can see who is coming.
  bool get hasDriver {
    final n = driverName?.trim();
    final p = driverPhone?.trim();
    return (n != null && n.isNotEmpty) || (p != null && p.isNotEmpty);
  }

  /// True when the server indicates that a driver is assigned (WAITING/ARRIVED/STARTED)
  /// and includes a `driver` object (even if name/phone are not yet populated).
  bool get isDriverAssigned {
    final s = status.toUpperCase();
    final assignedStatus = s == 'WAITING' || s == 'ARRIVED' || s == 'STARTED';
    if (!assignedStatus) return false;
    if (driverPresent) return true;
    final id = driverId?.trim();
    if (id != null && id.isNotEmpty) return true;
    final phone = driverPhone?.trim();
    if (phone != null && phone.isNotEmpty) return true;
    return false;
  }

  /// Best-effort "Toyota Cobalt" / "Cobalt" string for the driver card.
  String? get carDescription {
    final make = driverCarMake?.trim();
    final model = driverCarModel?.trim();
    if ((make == null || make.isEmpty) && (model == null || model.isEmpty)) {
      return null;
    }
    if (make == null || make.isEmpty) return model;
    if (model == null || model.isEmpty) return make;
    return '$make $model';
  }

  bool get isTerminal {
    final s = status.toUpperCase();
    return s == 'FINISHED' ||
        s == 'CANCELLED' ||
        s == 'CANCELED' ||
        s == 'CANCELLED_BY_RIDER' ||
        s == 'CANCELLED_BY_DRIVER';
  }

  bool get canRiderCancel {
    if (isTerminal) return false;
    final s = status.toUpperCase();
    return s == 'WAITING' || s == 'ARRIVED' || s == 'STARTED';
  }
}

/// One row from `GET /v1/rider/trips` (history / paginated list).
class RiderTripHistoryItem {
  RiderTripHistoryItem({
    required this.id,
    this.requestId,
    required this.status,
    this.pickupLabel,
    this.dropLabel,
    this.fareSom,
    this.distanceMeters,
    this.occurredAt,
  });

  /// `trip_id`
  final String id;

  /// Optional `request_id` from the backend row.
  final String? requestId;
  final String status;
  final String? pickupLabel;
  final String? dropLabel;
  final int? fareSom;

  /// `distance_m` / `distanceM` when the backend provides it.
  final int? distanceMeters;

  /// Prefer `finished_at`, else `cancelled_at`, else other timestamps.
  final DateTime? occurredAt;
}

/// Page from `GET /v1/rider/trips?limit=&cursor=`.
class RiderTripHistoryPage {
  const RiderTripHistoryPage({
    required this.items,
    this.nextCursor,
  });

  final List<RiderTripHistoryItem> items;

  /// Opaque cursor for the next page, if any.
  final String? nextCursor;
}

/// One row from `GET /v1/rider/notifications` (Bearer).
class RiderNotificationItem {
  const RiderNotificationItem({
    this.id,
    this.title,
    required this.body,
    this.createdAt,
  });

  final String? id;
  final String? title;
  final String body;
  final DateTime? createdAt;
}

/// Rider documents: `user_terms` + `privacy_policy_user` per backend rules.
class RiderLegalSnapshot {
  RiderLegalSnapshot({
    required this.isCompliant,
    this.acceptBody,
  });

  final bool isCompliant;
  final Map<String, dynamic>? acceptBody;

  factory RiderLegalSnapshot.fromApi(Map<String, dynamic> data) {
    final root = _unwrapData(data);
    if (root['compliant'] == true) {
      return RiderLegalSnapshot(isCompliant: true);
    }
    if (root['rider_compliant'] == true) {
      return RiderLegalSnapshot(isCompliant: true);
    }
    if (root['all_accepted'] == true) {
      return RiderLegalSnapshot(isCompliant: true);
    }
    if (root['legal_ok'] == true) {
      return RiderLegalSnapshot(isCompliant: true);
    }

    final pending = root['pending'] ??
        root['must_accept'] ??
        root['pending_documents'];
    if (pending is List && pending.isEmpty) {
      return RiderLegalSnapshot(isCompliant: true);
    }

    final body = <String, dynamic>{};
    if (pending is List) {
      final ids = <dynamic>[];
      final types = <String>{};
      for (final p in pending) {
        if (p is Map) {
          if (p['id'] != null) ids.add(p['id']);
          final ty = p['type'] ?? p['document_type'];
          if (ty != null) types.add(ty.toString());
        }
      }
      if (ids.isNotEmpty) body['document_ids'] = ids;
      if (types.isNotEmpty) body['document_types'] = types.toList();
    }
    final payload = root['acceptance_payload'];
    if (payload is Map) {
      body.addAll(Map<String, dynamic>.from(payload));
    }

    return RiderLegalSnapshot(
      isCompliant: false,
      acceptBody: body.isEmpty ? null : body,
    );
  }

  /// Backend requires Telegram initData on `/legal/*` — native Bearer may not apply.
  factory RiderLegalSnapshot.unavailableAssumedOk() {
    return RiderLegalSnapshot(isCompliant: true);
  }
}

Map<String, dynamic> _unwrapData(Map<String, dynamic> data) {
  final inner = data['data'];
  if (inner is Map<String, dynamic>) return inner;
  return data;
}

/// One entry from `GET /v1/rider/legal/active` → `documents[]`.
class RiderLegalActiveDocument {
  RiderLegalActiveDocument({
    required this.documentType,
    required this.version,
    required this.content,
  });

  final String documentType;
  final int version;
  final String content;
}

/// HTTP client for `POST /v1/rider/auth/*` and protected rider endpoints.
class RiderApiService {
  RiderApiService(this._prefs, {http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final SharedPreferences _prefs;
  final http.Client _http;

  static const _kAccess = 'rider_access_token';
  static const _kRefresh = 'rider_refresh_token';
  static const _kExpires = 'rider_access_expires_epoch_ms';

  String? get accessToken => _prefs.getString(_kAccess);

  Future<void> clearTokens() async {
    await _prefs.remove(_kAccess);
    await _prefs.remove(_kRefresh);
    await _prefs.remove(_kExpires);
  }

  Future<void> _setTokensFromResponse(Map<String, dynamic> data) async {
    final root = _unwrap(data);
    final access = root['access_token'] as String? ?? root['accessToken'] as String?;
    final refresh = root['refresh_token'] as String? ?? root['refreshToken'] as String?;
    final expiresIn = root['expires_in'] ?? root['expiresIn'];
    if (access == null || refresh == null) {
      throw RiderApiException(
        code: 'invalid_token_response',
        message: 'Missing tokens in response',
      );
    }
    final sec = expiresIn is int
        ? expiresIn
        : (expiresIn is num ? expiresIn.toInt() : 3600);
    await _prefs.setString(_kAccess, access);
    await _prefs.setString(_kRefresh, refresh);
    final expMs = DateTime.now().millisecondsSinceEpoch + sec * 1000;
    await _prefs.setInt(_kExpires, expMs);
  }

  bool get isAccessExpired {
    final exp = _prefs.getInt(_kExpires);
    if (exp == null) return false;
    return DateTime.now().millisecondsSinceEpoch > exp - 60000;
  }

  /// Returns true if access or refreshed session is available.
  Future<bool> restoreSessionIfNeeded() async {
    final access = _prefs.getString(_kAccess);
    final refresh = _prefs.getString(_kRefresh);
    if (access != null && access.isNotEmpty && !isAccessExpired) {
      return true;
    }
    if (refresh == null || refresh.isEmpty) return false;
    try {
      await _refreshInternal(refresh);
      return true;
    } catch (_) {
      await clearTokens();
      return false;
    }
  }

  Map<String, dynamic> _unwrap(Map<String, dynamic> data) {
    var cur = data;
    // Some gateways wrap twice: { "data": { "data": { ... } } }.
    for (var i = 0; i < 3; i++) {
      final inner = cur['data'];
      if (inner is Map<String, dynamic>) {
        cur = inner;
      } else {
        break;
      }
    }
    return cur;
  }

  Future<void> _refreshInternal(String refreshToken) async {
    _ensureConfigured();
    final uri = Uri.parse('${ApiConfig.baseUrl}/v1/rider/auth/refresh');
    final http.Response res;
    try {
      res = await _http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(_httpTimeout);
    } on TimeoutException {
      throw RiderApiException(
        code: 'timeout',
        message: 'Server javob bermadi, qaytadan urining.',
      );
    } on SocketException {
      throw RiderApiException(
        code: 'network',
        message: 'Internet aloqasi yo‘q.',
      );
    }
    final data = _decodeJson(res.body);
    if (res.statusCode >= 400) {
      throw _errFrom(data, res.statusCode,
          headers: res.headers, rawBody: res.body);
    }
    await _setTokensFromResponse(data);
  }

  String _fallbackHttpMessage(int status) {
    switch (status) {
      case 400:
        return 'So‘rov noto‘g‘ri (400).';
      case 401:
        return 'Kirish kerak yoki sessiya eskirgan (401).';
      case 403:
        return 'Ruxsat berilmagan (403).';
      case 404:
        return 'Bu amal serverda yo‘q (404). Buyurtma APIlari (/v1/rider/requests) backendda yoqilgan va Render’ga joylanganini tekshiring.';
      case 409:
        return 'So‘rov ziddiy (409).';
      case 429:
        return 'Juda ko‘p so‘rov (429). Biroz kutib qayta urining.';
      case 502:
      case 503:
        return 'Server vaqtincha ishlamayapti ($status). Keyinroq urining.';
      default:
        return 'So‘rov bajarilmadi (HTTP $status).';
    }
  }

  RiderApiException _errFrom(
    Map<String, dynamic>? data,
    int status, {
    Map<String, String>? headers,
    String? rawBody,
  }) {
    final headerRetry = _parseRetryAfter(headers);
    final err = data?['error'];
    if (err is Map) {
      final code = err['code']?.toString() ?? 'http_$status';
      final msg = err['message']?.toString() ?? _fallbackHttpMessage(status);
      // Allow the backend to surface a precise countdown alongside the error
      // (e.g. `abuse_blocked`'s 30-minute window) without relying on the
      // global `Retry-After` header.
      final bodyRetry = _readRetryAfterFromBody(err) ??
          _readRetryAfterFromBody(data);
      return RiderApiException(
        code: code,
        message: msg,
        statusCode: status,
        retryAfterSeconds: bodyRetry ?? headerRetry,
      );
    }
    final text = rawBody?.trim() ?? '';
    if (text.isNotEmpty &&
        text.length <= 400 &&
        !text.toLowerCase().startsWith('<!') &&
        !text.contains('<html')) {
      return RiderApiException(
        code: 'http_$status',
        message: text,
        statusCode: status,
        retryAfterSeconds: headerRetry,
      );
    }
    return RiderApiException(
      code: 'http_$status',
      message: _fallbackHttpMessage(status),
      statusCode: status,
      retryAfterSeconds: headerRetry,
    );
  }

  /// Extracts `retry_after_seconds` / `retryAfterSeconds` (or `retry_after`)
  /// from a JSON error envelope. Accepts `int`, `double`, or numeric string.
  int? _readRetryAfterFromBody(dynamic node) {
    if (node is! Map) return null;
    final v = node['retry_after_seconds'] ??
        node['retryAfterSeconds'] ??
        node['retry_after'] ??
        node['retryAfter'];
    if (v is int) return v >= 0 ? v : null;
    if (v is num) {
      final n = v.toInt();
      return n >= 0 ? n : null;
    }
    if (v is String) {
      final n = int.tryParse(v.trim());
      if (n == null || n < 0) return null;
      return n;
    }
    return null;
  }

  /// `Retry-After` is either delta-seconds or an HTTP-date. We only honor the
  /// delta-seconds form (the only one this backend emits) and ignore the rest.
  int? _parseRetryAfter(Map<String, String>? headers) {
    if (headers == null || headers.isEmpty) return null;
    final raw = headers['retry-after'] ?? headers['Retry-After'];
    if (raw == null) return null;
    final n = int.tryParse(raw.trim());
    if (n == null || n < 0) return null;
    return n;
  }

  Map<String, dynamic> _decodeJson(String body) {
    if (body.isEmpty) return {};
    try {
      final v = jsonDecode(body);
      return v is Map<String, dynamic> ? v : {};
    } catch (_) {
      return {};
    }
  }

  void _ensureConfigured() {
    if (!ApiConfig.isConfigured) {
      throw RiderApiException(
        code: 'api_not_configured',
        message:
            'Set YETTIQANOT_API_BASE (e.g. flutter run --dart-define=YETTIQANOT_API_BASE=https://api.example.com)',
      );
    }
  }

  /// Network-level timeout for any one HTTP attempt. Server-induced waits
  /// (Render cold starts, OSRM, etc.) are tracked separately by callers.
  static const Duration _httpTimeout = Duration(seconds: 15);

  /// Raw HTTP with the same auth / refresh / error behavior as [_request].
  Future<http.Response> _exchange(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool bearer = false,
    int retries = 1,
  }) async {
    _ensureConfigured();
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final headers = <String, String>{
      if (body != null) 'Content-Type': 'application/json',
    };
    if (bearer) {
      final t = _prefs.getString(_kAccess);
      if (t != null && t.isNotEmpty) {
        headers['Authorization'] = 'Bearer $t';
      }
    }

    if (kDebugMode) {
      debugPrint('[RiderApi] $method $uri');
    }

    late http.Response res;
    try {
      if (method == 'GET') {
        res = await _http.get(uri, headers: headers).timeout(_httpTimeout);
      } else if (method == 'POST') {
        res = await _http
            .post(
              uri,
              headers: headers,
              body: body == null ? null : jsonEncode(body),
            )
            .timeout(_httpTimeout);
      } else {
        throw StateError('Unsupported $method');
      }
    } on TimeoutException catch (e) {
      if (kDebugMode) {
        debugPrint('[RiderApi] $method $path -> TIMEOUT $e');
      }
      throw RiderApiException(
        code: 'timeout',
        message: 'Server javob bermadi, qaytadan urining.',
      );
    } on SocketException catch (e) {
      if (kDebugMode) {
        debugPrint('[RiderApi] $method $path -> NETWORK $e');
      }
      throw RiderApiException(
        code: 'network',
        message: 'Internet aloqasi yo‘q yoki server javob bermayapti.',
      );
    } on http.ClientException catch (e) {
      if (kDebugMode) {
        debugPrint('[RiderApi] $method $path -> CLIENT $e');
      }
      throw RiderApiException(
        code: 'network',
        message: 'Tarmoq xatosi: ${e.message}',
      );
    }

    if (kDebugMode) {
      debugPrint('[RiderApi] $method $path -> ${res.statusCode}');
    }

    if (res.statusCode == 401 && retries > 0 && bearer) {
      final r = _prefs.getString(_kRefresh);
      if (r != null && r.isNotEmpty) {
        try {
          await _refreshInternal(r);
          return _exchange(method, path, body: body, bearer: bearer, retries: 0);
        } catch (_) {
          await clearTokens();
        }
      }
    }

    if (res.statusCode >= 400) {
      final data = _decodeJson(res.body);
      if (kDebugMode) {
        final err = data['error'];
        final c = err is Map ? err['code']?.toString() : null;
        debugPrint(
          '[RiderApi] $method $path -> ${res.statusCode} '
          'error.code=${c ?? '(none)'}',
        );
        if (path.contains('/destination')) {
          final b = res.body.length > 2500
              ? '${res.body.substring(0, 2500)}…'
              : res.body;
          debugPrint('[RiderApi] destination error raw body: $b');
        }
      }
      throw _errFrom(data, res.statusCode,
          headers: res.headers, rawBody: res.body);
    }

    return res;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool bearer = false,
    int retries = 1,
  }) async {
    final res = await _exchange(method, path,
        body: body, bearer: bearer, retries: retries);
    // 204 No Content (e.g. cancel) or empty success body — no JSON.
    if (res.statusCode == 204 || res.body.trim().isEmpty) {
      return {};
    }
    return _decodeJson(res.body);
  }

  /// GET only: decoded JSON root may be a [Map] or [List].
  Future<dynamic> _requestGetJsonRoot(
    String path, {
    bool bearer = true,
    int retries = 1,
  }) async {
    final res = await _exchange('GET', path, bearer: bearer, retries: retries);
    if (res.statusCode == 204 || res.body.trim().isEmpty) {
      return null;
    }
    try {
      return jsonDecode(res.body);
    } catch (_) {
      return null;
    }
  }

  Future<void> requestCode(String phoneE164) async {
    await _request(
      'POST',
      '/v1/rider/auth/request-code',
      body: {'phone': phoneE164},
    );
  }

  Future<void> verifyCode(String phoneE164, String code) async {
    final data = await _request(
      'POST',
      '/v1/rider/auth/verify-code',
      body: {'phone': phoneE164, 'code': code.trim()},
    );
    await _setTokensFromResponse(data);
  }

  Future<void> logout() async {
    try {
      await _request(
        'POST',
        '/v1/rider/auth/logout',
        body: <String, dynamic>{},
        bearer: true,
      );
    } catch (_) {
      // Best-effort; always clear local session.
    }
    await clearTokens();
  }

  String? _parseRequestId(Map<String, dynamic> data) {
    final root = _unwrap(data);
    final req = root['request'];
    if (req is Map) {
      final m = Map<String, dynamic>.from(req);
      final id = parseStringId(m['id']) ??
          parseStringId(m['request_id']) ??
          parseStringId(m['requestId']);
      if (id != null) return id;
    }
    return parseStringId(root['id']) ??
        parseStringId(root['request_id']) ??
        parseStringId(root['requestId']);
  }

  /// Backend `POST .../destination` → `estimated_price` / variants (integer so'm).
  int? _parseDestinationPriceSom(Map<String, dynamic> data) {
    int? coerce(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.round();
      if (v is String) {
        final t = v.trim().replaceAll(RegExp(r'[\s,_]'), '');
        return int.tryParse(t);
      }
      return null;
    }

    final root = _unwrap(data);
    const priceKeys = <String>[
      'estimated_price',
      'estimatedPrice',
      'estimated_fare',
      'estimatedFare',
      'fare_estimate',
      'fareEstimate',
      'fare',
      'total_price',
      'totalPrice',
      'price',
      'price_som',
      'priceSom',
      'amount',
      'total',
    ];

    int? scanMap(Map<String, dynamic> m, {int depth = 0}) {
      if (depth > 6) return null;
      for (final k in priceKeys) {
        final x = coerce(m[k]);
        if (x != null) return x;
      }
      final nestedObjects = <String>[
        'request',
        'ride_request',
        'rideRequest',
        'quote',
        'estimate',
        'pricing',
        'fare_breakdown',
        'fareBreakdown',
        'result',
        'payload',
      ];
      for (final nk in nestedObjects) {
        final child = m[nk];
        if (child is Map) {
          final hit = scanMap(Map<String, dynamic>.from(child), depth: depth + 1);
          if (hit != null) return hit;
        }
      }
      return null;
    }

    final direct = scanMap(root);
    if (direct != null) return direct;

    // Rare: price only under `meta` / `extras`.
    for (final k in ['meta', 'extras', '_meta']) {
      final child = root[k];
      if (child is Map) {
        final hit = scanMap(Map<String, dynamic>.from(child), depth: 1);
        if (hit != null) return hit;
      }
    }
    return null;
  }

  int? _parseEta(Map<String, dynamic> data) {
    final root = _unwrap(data);
    final req = root['request'];
    if (req is Map) {
      for (final k in ['eta_minutes', 'etaMinutes', 'eta_mins']) {
        final p = req[k];
        if (p is int) return p;
        if (p is num) return p.toInt();
      }
    }
    return null;
  }

  /// Normalizes ids returned as int, num, or String (e.g. UUID).
  static String? parseStringId(dynamic v) {
    if (v == null) return null;
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? null : t;
    }
    if (v is int) return '$v';
    if (v is num) return '${v.toInt()}';
    final s = '$v'.trim();
    return s.isEmpty ? null : s;
  }

  /// Parses `GET /v1/rider/trips/active` — `trip` may be null or an object with `id`.
  static String? parseActiveTripId(Map<String, dynamic> data) {
    final root = _unwrapActiveTripPayload(data);
    final trip = root['trip'];
    if (trip == null) return null;
    if (trip is! Map) return null;
    final m = Map<String, dynamic>.from(trip);
    return parseStringId(m['id'] ?? m['trip_id']);
  }

  /// Same unwrapping as [parseActiveTripId] (handles nested `data`).
  static Map<String, dynamic> _unwrapActiveTripPayload(
    Map<String, dynamic> data,
  ) {
    var cur = data;
    for (var i = 0; i < 3; i++) {
      final inner = cur['data'];
      if (inner is Map<String, dynamic>) {
        cur = Map<String, dynamic>.from(inner);
      } else {
        break;
      }
    }
    return cur;
  }

  /// After confirm, [trip] is often null until assignment — keep polling unless
  /// the payload clearly indicates a terminal request state.
  static RiderActiveTripAssignment parseActiveTripAssignment(
    Map<String, dynamic> data,
  ) {
    final tid = parseActiveTripId(data);
    if (tid != null && tid.isNotEmpty) {
      return RiderActiveTripAssignment(tripId: tid);
    }
    final root = _unwrapActiveTripPayload(data);

    bool terminalStatus(dynamic v) {
      if (v == null) return false;
      final t = v.toString().trim().toLowerCase().replaceAll(' ', '_');
      if (t.isEmpty) return false;
      const exact = <String>{
        'cancelled',
        'canceled',
        'expired',
        'rejected',
        'failed',
        'request_expired',
        'no_longer_available',
        'timed_out',
        'timeout',
      };
      if (exact.contains(t)) return true;
      return t.contains('cancel') ||
          t.contains('expired') ||
          t.contains('reject');
    }

    bool scanRequestLikeMap(Map<String, dynamic> m) {
      for (final k in const [
        'status',
        'state',
        'request_status',
        'requestStatus',
      ]) {
        if (terminalStatus(m[k])) return true;
      }
      return false;
    }

    for (final key in const [
      'request',
      'ride_request',
      'rideRequest',
      'active_request',
      'activeRequest',
      'pending_request',
      'pendingRequest',
    ]) {
      final node = root[key];
      if (node is Map) {
        if (scanRequestLikeMap(Map<String, dynamic>.from(node))) {
          return const RiderActiveTripAssignment(assignmentEnded: true);
        }
      }
    }

    return const RiderActiveTripAssignment();
  }

  /// When JSON nests a partial `trip` map, `driver` / `driver_pos` may only exist
  /// on the parent object (same shape as bot clients). Merge so coords/identity
  /// are not dropped.
  static Map<String, dynamic> _tripMapForParsing(Map<String, dynamic> root) {
    final nested = root['trip'];
    if (nested is! Map) {
      return Map<String, dynamic>.from(root);
    }
    final trip = Map<String, dynamic>.from(nested);
    void mergeIfAbsent(String key) {
      if (trip.containsKey(key) && trip[key] != null) return;
      final v = root[key];
      if (v != null) trip[key] = v;
    }
    for (final key in const [
      'id',
      'trip_id',
      'status',
      'driver',
      'driver_info',
      'driverInfo',
      'driver_pos',
      'driverPos',
      'pickup',
      'drop',
      'fare',
      'fare_amount',
      'fareAmount',
      'estimated_price',
      'estimatedPrice',
      'driver_lat',
      'driverLng',
      'driver_lng',
      'driverLat',
    ]) {
      mergeIfAbsent(key);
    }
    return trip;
  }

  /// Reads latitude from GeoJSON-style or Go-exported `Lat` keys.
  static double? readMapLat(Map map) =>
      readDouble(map['lat']) ??
      readDouble(map['latitude']) ??
      readDouble(map['Lat']);

  /// Reads longitude from GeoJSON-style or Go-exported `Lng` keys.
  static double? readMapLng(Map map) =>
      readDouble(map['lng']) ??
      readDouble(map['lon']) ??
      readDouble(map['longitude']) ??
      readDouble(map['Lng']);

  /// Non-empty trimmed phone string, or `null` (for display / tel: links).
  static String? trimNonEmptyPhone(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  /// First non-empty phone from common API keys.
  static String? phoneFromContactMap(Map<String, dynamic> m) {
    return trimNonEmptyPhone(
          m['phone'] ??
              m['mobile'] ??
              m['phone_e164'] ??
              m['phoneE164'] ??
              m['tel'],
        ) ??
        trimNonEmptyPhone(m['user_phone'] ?? m['userPhone']);
  }

  static Map<String, dynamic>? _driverInfoFromMaps(
    Map<String, dynamic> trip,
    Map<String, dynamic> root,
  ) {
    for (final src in [trip, root]) {
      final raw = src['driver_info'] ?? src['driverInfo'];
      if (raw is Map) return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  /// Display name from `driver` or `driver_info` maps. Order (first non-empty
  /// after trim): `name` → `full_name` / `fullName` → `first_name`+`last_name`.
  /// Matches GET /trip/:id contract (snake_case primary; camelCase optional).
  static String? displayNameFromPersonMap(Map<String, dynamic> m) {
    String? pick(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    final primary = pick(m['name']);
    if (primary != null) return primary;

    final legacyFull = pick(m['full_name']) ?? pick(m['fullName']);
    if (legacyFull != null) return legacyFull;

    final fn = pick(m['first_name']) ?? pick(m['firstName']);
    final ln = pick(m['last_name']) ?? pick(m['lastName']);
    if (fn != null && ln != null) return '$fn $ln';
    if (fn != null) return fn;
    if (ln != null) return ln;
    return null;
  }

  /// Shallow redaction for debug logs (mask phone-like fields).
  static Map<String, Object?> _redactedDriverMapForLog(Map<String, dynamic> m) {
    final out = <String, Object?>{};
    for (final e in m.entries) {
      final k = e.key.toString();
      final low = k.toLowerCase();
      if (low == 'phone' ||
          low == 'mobile' ||
          low.contains('phone') ||
          low == 'tel') {
        out[k] = _maskPhoneForLog(e.value?.toString());
      } else if (e.value is Map) {
        out[k] = '(nested Map)';
      } else {
        out[k] = e.value;
      }
    }
    return out;
  }

  static void _debugLogDriverMapIfNameMissing({
    required Map<String, dynamic>? dMap,
    required bool driverPresent,
    required String? driverName,
    required String tripId,
  }) {
    if (!kDebugMode || dMap == null || !driverPresent) return;
    final n = driverName?.trim();
    if (n != null && n.isNotEmpty) return;
    debugPrint(
      '[RiderApi] GET /trip/$tripId driver.name empty after parse — '
      'check JSON: is driver.name absent or empty? '
      'redactedMap=${_redactedDriverMapForLog(dMap)}',
    );
  }

  /// Debug-only: mask phone for logs (no full number).
  static String _maskPhoneForLog(String? p) {
    if (p == null || p.isEmpty) return '∅';
    if (p.length <= 4) return '***(${p.length})';
    return '${p.substring(0, 2)}…${p.substring(p.length - 2)} (len=${p.length})';
  }

  RiderTripSnapshot _parseTripSnapshot(Map<String, dynamic> data) {
    final root = _unwrap(data);
    final trip = _tripMapForParsing(root);
    final id =
        RiderApiService.parseStringId(trip['id'] ?? trip['trip_id']) ?? '';
    final status = trip['status']?.toString() ?? '';
    final statusU = status.toUpperCase();
    String? driverId;
    var driverPresent = false;
    String? driverName;
    String? driverPhone;
    String? carMake;
    String? carModel;
    String? carPlate;
    String? carColor;
    String? photoUrl;
    double? rating;
    final d = trip['driver'];
    final dMap = d is Map ? Map<String, dynamic>.from(d) : null;
    final looksLikeDriverIdentity = dMap != null &&
        (dMap.containsKey('id') ||
            dMap.containsKey('user_id') ||
            dMap.containsKey('userId') ||
            dMap.containsKey('phone') ||
            dMap.containsKey('name') ||
            dMap.containsKey('full_name') ||
            dMap.containsKey('fullName') ||
            dMap.containsKey('first_name') ||
            dMap.containsKey('firstName') ||
            dMap.containsKey('last_name') ||
            dMap.containsKey('lastName') ||
            dMap.containsKey('car') ||
            dMap.containsKey('vehicle') ||
            dMap.containsKey('location'));
    // Backward-compat: `driver` might still be a legacy position object in some
    // snapshots. Only treat it as a "driver object" if it has identity-ish keys.
    if (dMap != null && looksLikeDriverIdentity) {
      driverPresent = true;
      driverId = RiderApiService.parseStringId(
        dMap['id'] ?? dMap['user_id'] ?? dMap['userId'],
      );
      driverName = displayNameFromPersonMap(dMap);
      driverPhone = phoneFromContactMap(dMap);
      photoUrl = dMap['photo_url']?.toString() ??
          dMap['photoUrl']?.toString() ??
          dMap['avatar_url']?.toString() ??
          dMap['avatarUrl']?.toString();
      final r = dMap['rating'] ?? dMap['avg_rating'] ?? dMap['avgRating'];
      if (r is num) rating = r.toDouble();
      final car = dMap['car'] ?? dMap['vehicle'];
      if (car is Map) {
        final cm = Map<String, dynamic>.from(car);
        carMake = cm['make']?.toString() ?? cm['brand']?.toString();
        carModel = cm['model']?.toString();
        carPlate = cm['plate']?.toString() ??
            cm['license_plate']?.toString() ??
            cm['number']?.toString();
        carColor = cm['color']?.toString();
      }
      // Some backends flatten car fields onto the driver object.
      carMake ??= dMap['car_make']?.toString() ?? dMap['carMake']?.toString();
      carModel ??= dMap['car_model']?.toString() ?? dMap['carModel']?.toString();
      carPlate ??= dMap['car_plate']?.toString() ??
          dMap['carPlate']?.toString() ??
          dMap['plate']?.toString() ??
          dMap['license_plate']?.toString();
      carColor ??= dMap['car_color']?.toString() ?? dMap['carColor']?.toString();
    }

    // Legacy mini-app block: same underlying phone as driver.* when drivers.phone
    // was empty and users.phone was used server-side.
    final diMap = _driverInfoFromMaps(trip, root);
    final phoneFromDriver = trimNonEmptyPhone(driverPhone);
    final phoneFromDriverInfo =
        diMap == null ? null : phoneFromContactMap(diMap);
    driverPhone = phoneFromDriver ?? phoneFromDriverInfo;

    if (diMap != null) {
      final dn = driverName?.trim();
      if (dn == null || dn.isEmpty) {
        final n = displayNameFromPersonMap(diMap);
        if (n != null) driverName = n;
      }
      String? pickDi(dynamic v) {
        if (v == null) return null;
        final s = v.toString().trim();
        return s.isEmpty ? null : s;
      }

      carPlate ??= pickDi(diMap['plate']) ??
          pickDi(diMap['license_plate']) ??
          pickDi(diMap['licensePlate']);
      carColor ??= pickDi(diMap['color']);
      final carType = pickDi(diMap['car_type']) ??
          pickDi(diMap['carType']) ??
          pickDi(diMap['vehicle_type']) ??
          pickDi(diMap['vehicleType']);
      if (carType != null) {
        final mk = carMake?.trim();
        final md = carModel?.trim();
        if ((mk == null || mk.isEmpty) && (md == null || md.isEmpty)) {
          carModel = carType;
        }
      }
    }

    // Trip-level fallbacks (some hubs put the car on the trip itself).
    final tripCar = trip['car'] ?? trip['vehicle'];
    if (tripCar is Map) {
      carMake ??= tripCar['make']?.toString() ?? tripCar['brand']?.toString();
      carModel ??= tripCar['model']?.toString();
      carPlate ??= tripCar['plate']?.toString() ??
          tripCar['license_plate']?.toString() ??
          tripCar['number']?.toString();
      carColor ??= tripCar['color']?.toString();
    }
    carPlate ??= trip['car_plate']?.toString() ??
        trip['carPlate']?.toString() ??
        trip['plate']?.toString();

    // --- Driver / pickup / drop coordinates ---------------------------------
    double? driverLat;
    double? driverLng;
    double? driverHeading;
    // Location preference order (per backend contract):
    // 1) driver.location.lat/lng
    // 2) driver.lat/lng
    // 3) driver_pos.lat/lng
    // 4) legacy driver{lat,lng} (when `driver` is a position object)
    if (driverPresent && dMap != null) {
      final loc = dMap['location'];
      if (loc is Map) {
        final lm = Map<String, dynamic>.from(loc);
        driverLat = readMapLat(lm);
        driverLng = readMapLng(lm);
      }
      driverLat ??= readMapLat(dMap);
      driverLng ??= readMapLng(dMap);
      driverHeading = _readDouble(dMap['heading']) ??
          _readDouble(dMap['bearing']) ??
          _readDouble(dMap['course']);
    }
    // Trip-level driver_pos alias.
    final driverPos = trip['driver_pos'] ?? trip['driverPos'];
    if ((driverLat == null || driverLng == null) && driverPos is Map) {
      final pm = Map<String, dynamic>.from(driverPos);
      driverLat ??= readMapLat(pm);
      driverLng ??= readMapLng(pm);
    }
    // Legacy `driver` as a lat/lng object (only if it wasn't a driver identity object).
    if ((driverLat == null || driverLng == null) &&
        !driverPresent &&
        dMap != null) {
      driverLat ??= readMapLat(dMap);
      driverLng ??= readMapLng(dMap);
    }
    driverLat ??= _readDouble(trip['driver_lat']) ??
        _readDouble(trip['driverLat']);
    driverLng ??= _readDouble(trip['driver_lng']) ??
        _readDouble(trip['driverLng']);
    driverHeading ??= _readDouble(trip['driver_heading']) ??
        _readDouble(trip['driverHeading']);

    double? pickupLat = _readDouble(trip['pickup_lat']) ??
        _readDouble(trip['pickupLat']);
    double? pickupLng = _readDouble(trip['pickup_lng']) ??
        _readDouble(trip['pickupLng']);
    final pickupObj = trip['pickup'];
    if (pickupObj is Map) {
      final pm = Map<String, dynamic>.from(pickupObj);
      pickupLat ??= readMapLat(pm);
      pickupLng ??= readMapLng(pm);
    }

    double? dropLat = _readDouble(trip['drop_lat']) ??
        _readDouble(trip['dropLat']) ??
        _readDouble(trip['destination_lat']) ??
        _readDouble(trip['destinationLat']);
    double? dropLng = _readDouble(trip['drop_lng']) ??
        _readDouble(trip['dropLng']) ??
        _readDouble(trip['destination_lng']) ??
        _readDouble(trip['destinationLng']);
    final dropObj = trip['drop'] ?? trip['destination'] ?? trip['dropoff'];
    if (dropObj is Map) {
      final dm = Map<String, dynamic>.from(dropObj);
      dropLat ??= readMapLat(dm);
      dropLng ??= readMapLng(dm);
    }

    double? fare;
    if (statusU == 'FINISHED') {
      final fa = trip['fare_amount'] ??
          trip['fareAmount'] ??
          root['fare_amount'] ??
          root['fareAmount'];
      if (fa is num) {
        fare = fa.toDouble();
      }
    }
    if (fare == null) {
      final f = trip['fare'] ??
          trip['estimated_fare'] ??
          trip['estimated_price'] ??
          trip['normalized_fare'];
      if (f is num) fare = f.toDouble();
    }
    if (fare == null) {
      final rf = root['fare'] ??
          root['estimated_price'] ??
          root['estimatedPrice'] ??
          root['estimated_fare'];
      if (rf is num) fare = rf.toDouble();
    }

    if (kDebugMode) {
      debugPrint(
        '[RiderApi] GET /trip snapshot id=$id status=$status '
        'driverName=${driverName == null || driverName.trim().isEmpty ? "∅" : "(set)"} '
        'driver.phone=${_maskPhoneForLog(phoneFromDriver)} '
        'driver_info.phone=${_maskPhoneForLog(phoneFromDriverInfo)} '
        'resolved=${_maskPhoneForLog(driverPhone)} '
        '(driverPresent=$driverPresent driver_infoKeys=${diMap?.keys.toList() ?? []})',
      );
    }
    _debugLogDriverMapIfNameMissing(
      dMap: dMap,
      driverPresent: driverPresent,
      driverName: driverName,
      tripId: id.isEmpty ? '(no id)' : id,
    );

    return RiderTripSnapshot(
      id: id,
      status: status,
      driverId: driverId,
      driverPresent: driverPresent,
      driverName: driverName,
      driverPhone: driverPhone,
      driverCarMake: carMake,
      driverCarModel: carModel,
      driverCarPlate: carPlate,
      driverCarColor: carColor,
      driverRating: rating,
      driverPhotoUrl: photoUrl,
      driverLat: driverLat,
      driverLng: driverLng,
      driverHeading: driverHeading,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      dropLat: dropLat,
      dropLng: dropLng,
      fareEstimate: fare,
      raw: Map<String, dynamic>.from(trip),
    );
  }

  /// Coerces an arbitrary JSON value to a finite double, or `null`.
  /// Exposed so that callers (e.g. WebSocket frame parsers) can reuse the
  /// same string/num normalisation we apply to `/trip/:id`.
  static double? readDouble(dynamic v) => _readDouble(v);

  static double? _readDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v.isFinite ? v : null;
    if (v is int) return v.toDouble();
    if (v is num) {
      final d = v.toDouble();
      return d.isFinite ? d : null;
    }
    if (v is String) {
      final d = double.tryParse(v.trim());
      if (d == null || !d.isFinite) return null;
      return d;
    }
    return null;
  }

  /// Bot parity: pending row with pickup only (`handleLocation` insert).
  /// Body matches native API contract: `{ pickup_lat, pickup_lng }`.
  Future<RiderRideRequestView> createRequest({
    required double lat,
    required double lng,
    String? clientRequestId,
  }) async {
    final map = <String, dynamic>{
      'pickup_lat': lat,
      'pickup_lng': lng,
      'pickupLat': lat,
      'pickupLng': lng,
    };
    if (clientRequestId != null) {
      map['client_request_id'] = clientRequestId;
      map['clientRequestId'] = clientRequestId;
    }
    final data = await _request(
      'POST',
      '/v1/rider/requests',
      body: map,
      bearer: true,
    );
    final id = _parseRequestId(data);
    if (id == null) {
      throw RiderApiException(
        code: 'invalid_response',
        message: 'Missing request id',
      );
    }
    return RiderRideRequestView(
      id: id,
      estimatedPriceSom: _parseDestinationPriceSom(data),
    );
  }

  /// Bot parity: same ride_requests row — drop + server [estimated_price].
  /// Body: `{ drop_lat, drop_lng, drop_name? }`.
  /// Response (among supported shapes): `{ "ok": true, "estimated_price": <int> }`
  /// or wrapped in `{ "data": ... }`.
  Future<RiderRideRequestView> setDestination({
    required String requestId,
    required double lat,
    required double lng,
    String? name,
  }) async {
    final map = <String, dynamic>{
      'drop_lat': lat,
      'drop_lng': lng,
      'dropLat': lat,
      'dropLng': lng,
    };
    if (name != null && name.isNotEmpty) {
      map['drop_name'] = name;
      map['dropName'] = name;
    }
    final data = await _request(
      'POST',
      '/v1/rider/requests/$requestId/destination',
      body: map,
      bearer: true,
    );
    final price = _parseDestinationPriceSom(data);
    if (kDebugMode && price == null && data.isNotEmpty) {
      final u = _unwrap(data);
      if (u.isNotEmpty) {
        debugPrint(
          '[RiderApi] POST .../destination: no parsable price; keys=${u.keys.toList()}',
        );
      }
    }
    return RiderRideRequestView(
      id: requestId,
      estimatedPriceSom: price,
      etaMinutes: _parseEta(data),
    );
  }

  Future<RiderConfirmResult> confirmRequest(String requestId) async {
    final data = await _request(
      'POST',
      '/v1/rider/requests/$requestId/confirm',
      body: <String, dynamic>{},
      bearer: true,
    );
    if (data.isEmpty) {
      return RiderConfirmResult(
        requestId: requestId,
        destinationConfirmed: true,
      );
    }
    return RiderConfirmResult.fromJson(
      data,
      fallbackRequestId: requestId,
    );
  }

  /// Optional/forward-compatible request-cancel for the dispatch window
  /// (driver not assigned yet, no trip_id). Backend may not implement this
  /// route; callers should treat 404 as "not supported".
  ///
  /// Tries:
  /// - `POST /v1/rider/requests/:id/cancel` (no body)
  /// - `POST /v1/rider/requests/cancel` body `{ "request_id": ... }`
  Future<void> cancelRequest(String requestId) async {
    try {
      await _request(
        'POST',
        '/v1/rider/requests/$requestId/cancel',
        body: <String, dynamic>{},
        bearer: true,
      );
    } on RiderApiException catch (e) {
      if (e.statusCode != 404) rethrow;
      await _request(
        'POST',
        '/v1/rider/requests/cancel',
        body: {'request_id': requestId},
        bearer: true,
      );
    }
  }

  /// Native rider (Bearer) trip cancellation.
  ///
  /// Backend supports:
  /// - `POST /v1/rider/trips/:trip_id/cancel` (no body)
  /// - `POST /v1/rider/trips/cancel` body `{ "trip_id": "..." }`
  Future<void> cancelTrip(String tripId) async {
    try {
      await _request(
        'POST',
        '/v1/rider/trips/$tripId/cancel',
        bearer: true,
      );
    } on RiderApiException catch (e) {
      if (e.statusCode != 404) rethrow;
      await _request(
        'POST',
        '/v1/rider/trips/cancel',
        body: {'trip_id': tripId},
        bearer: true,
      );
    }
  }

  /// Polling fallback; shape depends on backend. Returns decoded JSON.
  Future<Map<String, dynamic>> getActiveTrip() async {
    // Primary (spec): /v1/rider/trips/active
    try {
      return await _request('GET', '/v1/rider/trips/active', bearer: true);
    } on RiderApiException catch (e) {
      // Some deployments expose a singular form.
      if (e.statusCode == 404) {
        return _request('GET', '/v1/rider/trip/active', bearer: true);
      }
      rethrow;
    }
  }

  /// `GET /trip/:id` — same trip resource as WebSocket domain (no Bearer on this route).
  Future<RiderTripSnapshot> getTrip(String tripId) async {
    final data = await _request('GET', '/trip/$tripId', bearer: false);
    final s = _parseTripSnapshot(data);
    if (s.id.isEmpty) {
      return RiderTripSnapshot(
        id: tripId,
        status: s.status,
        driverId: s.driverId,
        driverPresent: s.driverPresent,
        driverName: s.driverName,
        driverPhone: s.driverPhone,
        driverCarMake: s.driverCarMake,
        driverCarModel: s.driverCarModel,
        driverCarPlate: s.driverCarPlate,
        driverCarColor: s.driverCarColor,
        driverRating: s.driverRating,
        driverPhotoUrl: s.driverPhotoUrl,
        driverLat: s.driverLat,
        driverLng: s.driverLng,
        driverHeading: s.driverHeading,
        pickupLat: s.pickupLat,
        pickupLng: s.pickupLng,
        dropLat: s.dropLat,
        dropLng: s.dropLng,
        fareEstimate: s.fareEstimate,
        raw: s.raw,
      );
    }
    return s;
  }

  /// `GET /v1/rider/trips` (Bearer) — paginated completed/cancelled trips for the rider.
  ///
  /// Query: `limit` (e.g. 20), optional opaque `cursor` from the previous page’s
  /// `next_cursor` / `nextCursor` field.
  Future<RiderTripHistoryPage> fetchTripHistoryPage({
    int limit = 20,
    String? cursor,
  }) async {
    var lim = limit;
    if (lim < 1) lim = 1;
    // Server: max 50 (see GET /v1/rider/trips).
    if (lim > 50) lim = 50;
    final params = <String, String>{'limit': '$lim'};
    final c = cursor?.trim();
    if (c != null && c.isNotEmpty) params['cursor'] = c;
    final query = Uri(queryParameters: params).query;
    final path =
        query.isEmpty ? '/v1/rider/trips' : '/v1/rider/trips?$query';
    final data = await _request('GET', path, bearer: true);
    return _parseTripHistoryPage(data);
  }

  /// `GET /v1/rider/notifications` (Bearer).
  Future<List<RiderNotificationItem>> fetchRiderNotifications({
    int limit = 50,
  }) async {
    var lim = limit;
    if (lim < 1) lim = 1;
    if (lim > 100) lim = 100;
    final path = '/v1/rider/notifications?limit=$lim';
    final root = await _requestGetJsonRoot(path, bearer: true);
    final out = _parseNotificationsDynamic(root);
    if (kDebugMode) {
      debugPrint(
        '[RiderApi] GET $path -> parsed ${out.length} server notification(s)',
      );
    }
    return out;
  }

  List<RiderNotificationItem> _parseNotificationsDynamic(dynamic root) {
    if (root == null) return [];
    if (root is List) {
      return _parseNotificationsFromRawList(root);
    }
    if (root is Map<String, dynamic>) {
      return _parseNotificationsList(root);
    }
    if (root is Map) {
      return _parseNotificationsList(Map<String, dynamic>.from(root));
    }
    return [];
  }

  List<RiderNotificationItem> _parseNotificationsList(Map<String, dynamic> data) {
    final root = _unwrap(data);
    List<dynamic>? rawList;

    void pick(dynamic node) {
      if (node is List) rawList = node;
    }

    pick(root['notifications']);
    pick(root['items']);
    pick(root['messages']);
    pick(root['results']);
    pick(root['announcements']);
    pick(root['rows']);
    pick(root['records']);
    pick(root['list']);
    pick(root['data']);
    if (rawList == null && data['data'] is List) {
      pick(data['data']);
    }
    if (rawList == null && data['notifications'] is List) {
      pick(data['notifications']);
    }

    if (rawList == null) return [];

    return _parseNotificationsFromRawList(rawList!);
  }

  List<RiderNotificationItem> _parseNotificationsFromRawList(List<dynamic> rawList) {
    final out = <RiderNotificationItem>[];
    for (final item in rawList) {
      if (item is! Map) continue;
      final row = _parseNotificationRow(Map<String, dynamic>.from(item));
      if (row != null) out.add(row);
    }
    out.sort((a, b) {
      final ta = a.createdAt;
      final tb = b.createdAt;
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return tb.compareTo(ta);
    });
    return out;
  }

  RiderNotificationItem? _parseNotificationRow(Map<String, dynamic> m) {
    String? pickTitle() {
      for (final k in const [
        'title',
        'subject',
        'headline',
        'heading',
        'summary',
      ]) {
        final v = m[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return null;
    }

    String? pickBody() {
      for (final k in const [
        'body',
        'message',
        'text',
        'content',
        'description',
        'detail',
        'details',
      ]) {
        final v = m[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return null;
    }

    final body = pickBody();
    if (body == null) return null;

    final id = parseStringId(m['id'] ?? m['notification_id'] ?? m['notificationId']);

    DateTime? createdAt;
    for (final k in const [
      'created_at',
      'createdAt',
      'sent_at',
      'sentAt',
      'published_at',
      'publishedAt',
      'updated_at',
      'updatedAt',
    ]) {
      createdAt = _parseApiDate(m[k]);
      if (createdAt != null) break;
    }

    return RiderNotificationItem(
      id: id,
      title: pickTitle(),
      body: body,
      createdAt: createdAt,
    );
  }

  static bool _isTerminalHistoryRow(String status) {
    final s = status.toUpperCase().trim();
    if (s.isEmpty) return false;
    if (s == 'FINISHED' || s == 'DONE' || s == 'COMPLETED') return true;
    if (s == 'CANCELLED' ||
        s == 'CANCELED' ||
        s == 'CANCELLED_BY_DRIVER' ||
        s == 'CANCELLED_BY_RIDER' ||
        s.contains('CANCEL')) {
      return true;
    }
    return false;
  }

  static String? _parseNextCursor(Map<String, dynamic> root) {
    dynamic pick(dynamic node) {
      if (node == null) return null;
      if (node is String && node.trim().isNotEmpty) return node.trim();
      if (node is Map) {
        return pick(node['next_cursor']) ??
            pick(node['nextCursor']) ??
            pick(node['cursor']);
      }
      return null;
    }

    final direct = pick(root['next_cursor']) ??
        pick(root['nextCursor']) ??
        pick(root['cursor']);
    if (direct is String) return direct;
    final meta = root['meta'];
    if (meta is Map) {
      final m = Map<String, dynamic>.from(meta);
      final inner = pick(m['next_cursor']) ?? pick(m['nextCursor']);
      if (inner is String) return inner;
    }
    final page = root['page'];
    if (page is Map) {
      final p = Map<String, dynamic>.from(page);
      final inner = pick(p['next_cursor']) ?? pick(p['nextCursor']);
      if (inner is String) return inner;
    }
    return null;
  }

  RiderTripHistoryPage _parseTripHistoryPage(Map<String, dynamic> data) {
    final root = _unwrap(data);
    final items = _parseTripHistoryList(data)
        .where((e) => _isTerminalHistoryRow(e.status))
        .toList();
    final next =
        _parseNextCursor(root) ?? _parseNextCursor(Map<String, dynamic>.from(data));
    return RiderTripHistoryPage(items: items, nextCursor: next);
  }

  static DateTime? _parseApiDate(dynamic v) {
    if (v == null) return null;
    if (v is int) {
      return DateTime.fromMillisecondsSinceEpoch(v > 2000000000000 ? v : v * 1000,
          isUtc: true)
          .toLocal();
    }
    if (v is num) {
      final n = v.toInt();
      return DateTime.fromMillisecondsSinceEpoch(n > 2000000000000 ? n : n * 1000,
          isUtc: true)
          .toLocal();
    }
    if (v is String) {
      final t = v.trim();
      if (t.isEmpty) return null;
      return DateTime.tryParse(t)?.toLocal();
    }
    return null;
  }

  static String? _addressLabel(dynamic node) {
    if (node == null) return null;
    if (node is String) {
      final t = node.trim();
      return t.isEmpty ? null : t;
    }
    if (node is Map) {
      final map = Map<String, dynamic>.from(node);
      for (final k in const [
        'name',
        'address',
        'formatted_address',
        'formattedAddress',
        'label',
        'title',
        'text',
        'display_name',
        'displayName',
      ]) {
        final v = map[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
    }
    return null;
  }

  static String? _trimString(dynamic v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }

  static int? _parseHistoryFareSom(Map<String, dynamic> trip) {
    int? coerce(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.round();
      if (v is String) {
        final t = v.trim().replaceAll(RegExp(r'[\s,_]'), '');
        return int.tryParse(t);
      }
      return null;
    }

    for (final k in const [
      'fare_amount',
      'fareAmount',
      'fare',
      'total_price',
      'totalPrice',
      'estimated_price',
      'estimatedPrice',
    ]) {
      final x = coerce(trip[k]);
      if (x != null) return x;
    }
    return null;
  }

  static int? _parseHistoryDistanceM(Map<String, dynamic> trip) {
    for (final k in const ['distance_m', 'distanceM']) {
      final v = trip[k];
      if (v is int) return v;
      if (v is num) return v.round();
      if (v is String) {
        final t = v.trim().replaceAll(RegExp(r'[\s,_]'), '');
        return int.tryParse(t);
      }
    }
    return null;
  }

  static RiderTripHistoryItem? _parseTripHistoryRow(Map<String, dynamic> m) {
    final trip =
        RiderApiService._tripMapForParsing(Map<String, dynamic>.from(m));

    final id = RiderApiService.parseStringId(
          trip['id'] ?? trip['trip_id'] ?? m['trip_id'] ?? m['id'],
        ) ??
        RiderApiService.parseStringId(m['trip_id']);
    if (id == null) return null;

    final status = trip['status']?.toString() ?? m['status']?.toString() ?? '';

    final requestId = RiderApiService.parseStringId(
      trip['request_id'] ??
          trip['requestId'] ??
          m['request_id'] ??
          m['requestId'],
    );

    final pickupLabel = _addressLabel(trip['pickup']) ??
        _addressLabel(trip['pickup_address']) ??
        _addressLabel(trip['pickupAddress']) ??
        _addressLabel(trip['pickup_summary']) ??
        _addressLabel(trip['pickupSummary']) ??
        _addressLabel(trip['from']) ??
        _trimString(trip['pickup_name']) ??
        _trimString(trip['pickupName']);
    final dropObj = trip['drop'] ?? trip['destination'] ?? trip['dropoff'];
    final dropLabel = _addressLabel(dropObj) ??
        _addressLabel(trip['drop_address']) ??
        _addressLabel(trip['dropAddress']) ??
        _addressLabel(trip['drop_summary']) ??
        _addressLabel(trip['dropSummary']) ??
        _addressLabel(trip['to']) ??
        _trimString(trip['drop_name']) ??
        _trimString(trip['dropName']);

    DateTime? occurredAt;
    occurredAt = _parseApiDate(
      trip['finished_at'] ??
          trip['finishedAt'] ??
          m['finished_at'] ??
          m['finishedAt'],
    );
    occurredAt ??= _parseApiDate(
      trip['cancelled_at'] ??
          trip['cancelledAt'] ??
          m['cancelled_at'] ??
          m['cancelledAt'],
    );
    if (occurredAt == null) {
      for (final k in const [
        'ended_at',
        'endedAt',
        'completed_at',
        'completedAt',
        'updated_at',
        'updatedAt',
        'created_at',
        'createdAt',
        'started_at',
        'startedAt',
      ]) {
        occurredAt = _parseApiDate(trip[k] ?? m[k]);
        if (occurredAt != null) break;
      }
    }

    return RiderTripHistoryItem(
      id: id,
      requestId: requestId,
      status: status,
      pickupLabel: pickupLabel,
      dropLabel: dropLabel,
      fareSom: _parseHistoryFareSom(trip),
      distanceMeters: _parseHistoryDistanceM(trip),
      occurredAt: occurredAt,
    );
  }

  List<RiderTripHistoryItem> _parseTripHistoryList(Map<String, dynamic> data) {
    final root = _unwrap(data);
    List<dynamic>? rawList;

    void pick(dynamic node) {
      if (node is List) rawList = node;
    }

    pick(root['trips']);
    pick(root['items']);
    pick(root['history']);
    pick(root['results']);
    pick(root['data']);
    if (rawList == null && data['data'] is List) {
      pick(data['data']);
    }
    if (rawList == null && data['trips'] is List) {
      pick(data['trips']);
    }

    if (rawList == null) return [];

    final out = <RiderTripHistoryItem>[];
    for (final item in rawList!) {
      if (item is! Map) continue;
      final row = _parseTripHistoryRow(Map<String, dynamic>.from(item));
      if (row != null) out.add(row);
    }
    out.sort((a, b) {
      final ta = a.occurredAt;
      final tb = b.occurredAt;
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return tb.compareTo(ta);
    });
    return out;
  }

  /// Rider Bearer API — same as [acceptRiderLegalNative]. Do not use `POST /legal/accept`.
  Future<void> acceptLegal([Map<String, dynamic>? body]) async {
    await acceptRiderLegalNative(body);
  }

  /// `GET /v1/rider/legal/active` — Bearer only (no Telegram initData).
  Future<List<RiderLegalActiveDocument>> fetchRiderLegalActiveDocuments() async {
    final data = await _request(
      'GET',
      '/v1/rider/legal/active',
      bearer: true,
    );
    final root = _unwrap(data);
    final rawDocs =
        root['documents'] ?? root['legal_documents'] ?? root['items'];
    if (rawDocs is! List) {
      throw RiderApiException(
        code: 'invalid_response',
        message: 'Server javobida hujjatlar ro‘yxati yo‘q.',
      );
    }
    final out = <RiderLegalActiveDocument>[];
    for (final item in rawDocs) {
      if (item is! Map) continue;
      final m = Map<String, dynamic>.from(item);
      final ty = (m['document_type'] ?? m['type'])?.toString().trim() ?? '';
      if (ty.isEmpty) continue;
      final verRaw = m['version'];
      var version = 0;
      if (verRaw is int) {
        version = verRaw;
      } else if (verRaw is num) {
        version = verRaw.toInt();
      }
      final content = _pickLegalDocumentContent(m);
      out.add(
        RiderLegalActiveDocument(
          documentType: ty,
          version: version,
          content: content,
        ),
      );
    }
    return out;
  }

  static String _pickLegalDocumentContent(Map<String, dynamic> m) {
    for (final k in <String>[
      'content',
      'html',
      'body',
      'text',
      'markdown',
    ]) {
      final v = m[k];
      if (v is String && v.trim().isNotEmpty) return v;
    }
    return '';
  }

  /// First matching document from [acceptedTypes] (case-insensitive).
  Future<String> fetchLegalDocumentContent(List<String> acceptedTypes) async {
    if (acceptedTypes.isEmpty) {
      throw RiderApiException(
        code: 'invalid_request',
        message: 'No document types requested',
      );
    }
    final want = acceptedTypes.map((e) => e.toLowerCase().trim()).toSet();
    final docs = await fetchRiderLegalActiveDocuments();
    if (kDebugMode && docs.isNotEmpty) {
      debugPrint(
        '[RiderApi] legal/active document types: '
        '${docs.map((d) => d.documentType).join(", ")}',
      );
    }
    for (final d in docs) {
      if (!want.contains(d.documentType.toLowerCase())) continue;
      if (d.content.trim().isEmpty) {
        throw RiderApiException(
          code: 'legal_document_missing',
          message: 'Hujjat mazmuni bo‘sh.',
        );
      }
      return d.content;
    }
    throw RiderApiException(
      code: 'legal_document_missing',
      message: 'So‘ralgan hujjat topilmadi.',
    );
  }

  /// Optional: `POST /v1/rider/legal/accept` with Bearer (e.g. after in-app review).
  Future<void> acceptRiderLegalNative([Map<String, dynamic>? body]) async {
    await _request(
      'POST',
      '/v1/rider/legal/accept',
      body: body ?? <String, dynamic>{},
      bearer: true,
    );
  }
}
