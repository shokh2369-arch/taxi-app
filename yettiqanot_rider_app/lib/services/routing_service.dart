import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// OSRM driving route between two points.
class OsrmRoute {
  const OsrmRoute({
    required this.distanceMeters,
    required this.durationSeconds,
  });

  /// Road distance in meters as reported by OSRM.
  final double distanceMeters;

  /// Estimated driving duration in seconds as reported by OSRM.
  final double durationSeconds;

  double get distanceKm => distanceMeters / 1000.0;
  double get durationMinutes => durationSeconds / 60.0;
}

/// Wraps an OSRM `route` HTTP endpoint.
///
/// Default base URL is the public OSRM demo server
/// (`https://router.project-osrm.org`). The demo server has rate limits and
/// **must not** be used in production — set [baseUrl] (or the
/// `YETTIQANOT_OSRM_BASE` dart-define) to a self-hosted instance for a real
/// deployment.
class OsrmRoutingService {
  OsrmRoutingService({
    http.Client? client,
    String? baseUrl,
    this.enableLogs = false,
  })  : _client = client ?? http.Client(),
        baseUrl = (baseUrl ??
                const String.fromEnvironment(
                  'YETTIQANOT_OSRM_BASE',
                  defaultValue: 'https://router.project-osrm.org',
                ))
            .trim();

  final http.Client _client;
  final String baseUrl;
  final bool enableLogs;

  /// Returns the driving route between [from] and [to] or `null` if the
  /// request failed (network error, non-2xx, malformed body, OSRM `code`
  /// other than `Ok`, etc.). Callers should fall back to haversine.
  Future<OsrmRoute?> route(
    LatLng from,
    LatLng to, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final root = baseUrl.isEmpty ? '' : _trimSlash(baseUrl);
    if (root.isEmpty) return null;

    final origin =
        '${from.longitude.toStringAsFixed(6)},${from.latitude.toStringAsFixed(6)}';
    final dest =
        '${to.longitude.toStringAsFixed(6)},${to.latitude.toStringAsFixed(6)}';
    final uri =
        Uri.parse('$root/route/v1/driving/$origin;$dest').replace(
      queryParameters: const <String, String>{
        'overview': 'false',
        'alternatives': 'false',
        'steps': 'false',
      },
    );

    try {
      _log('GET $uri');
      final res = await _client.get(uri, headers: const {
        'User-Agent': 'yettiqanot_rider_app/1.0 (Flutter; routing)',
      }).timeout(timeout);
      _log('status=${res.statusCode}');
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body);
      if (data is! Map<String, dynamic>) return null;
      if (data['code'] != 'Ok') return null;

      final routes = data['routes'];
      if (routes is! List || routes.isEmpty) return null;
      final first = routes.first;
      if (first is! Map) return null;

      final distance = (first['distance'] as num?)?.toDouble();
      final duration = (first['duration'] as num?)?.toDouble();
      if (distance == null || duration == null) return null;
      if (!distance.isFinite || !duration.isFinite) return null;
      if (distance < 0 || duration < 0) return null;

      return OsrmRoute(
        distanceMeters: distance,
        durationSeconds: duration,
      );
    } on TimeoutException catch (e) {
      _log('timeout=$e');
      return null;
    } catch (e) {
      _log('error=$e');
      return null;
    }
  }

  String _trimSlash(String s) {
    return s.endsWith('/') ? s.substring(0, s.length - 1) : s;
  }

  void _log(String msg) {
    if (!enableLogs) return;
    debugPrint('[OsrmRouting] $msg');
  }
}
