import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ReverseGeocodingService {
  ReverseGeocodingService({
    http.Client? client,
    this.enableLogs = true,
    this.cacheMaxAge = const Duration(minutes: 2),
    this.cacheMaxDistanceMeters = 100,
    this.maxRetries = 3,
    this.minRequestInterval = const Duration(milliseconds: 1100),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final bool enableLogs;
  final Duration cacheMaxAge;
  final double cacheMaxDistanceMeters;
  final int maxRetries;
  final Duration minRequestInterval;

  static const _kCacheLat = 'rg_cache_lat';
  static const _kCacheLng = 'rg_cache_lng';
  static const _kCacheName = 'rg_cache_name';
  static const _kCacheTs = 'rg_cache_ts_ms';

  // Nominatim usage policy expects low request rates (rule of thumb: <= 1 req/sec).
  // We enforce global, cross-instance throttling and serialization.
  static Future<void> _rateQueue = Future<void>.value();
  static DateTime _lastCallAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<String> reverseGeocode(
    LatLng p, {
    String? acceptLanguage,
    Duration requestTimeout = const Duration(seconds: 10),
  }) async {
    final cached = await _readCacheIfValid(p);
    if (cached != null) {
      _log('cache(hit) "$cached"');
      return cached;
    }

    final name = await _fetchWithRetry(
      p,
      acceptLanguage: acceptLanguage,
      timeout: requestTimeout,
    );

    if (name != null && name.trim().isNotEmpty) {
      await _writeCache(p, name.trim());
      return name.trim();
    }

    return 'Unknown area';
  }

  Future<String?> _readCacheIfValid(LatLng p) async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_kCacheName);
    final ts = prefs.getInt(_kCacheTs);
    final lat = prefs.getDouble(_kCacheLat);
    final lng = prefs.getDouble(_kCacheLng);
    if (name == null || ts == null || lat == null || lng == null) return null;

    final age = DateTime.now().millisecondsSinceEpoch - ts;
    if (age > cacheMaxAge.inMilliseconds) return null;

    final d = _haversineMeters(p.latitude, p.longitude, lat, lng);
    if (d > cacheMaxDistanceMeters) return null;

    return name;
  }

  Future<void> _writeCache(LatLng p, String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kCacheLat, p.latitude);
    await prefs.setDouble(_kCacheLng, p.longitude);
    await prefs.setString(_kCacheName, name);
    await prefs.setInt(_kCacheTs, DateTime.now().millisecondsSinceEpoch);
  }

  Future<String?> _fetchWithRetry(
    LatLng p, {
    String? acceptLanguage,
    required Duration timeout,
  }) async {
    for (var attempt = 0; attempt < maxRetries; attempt++) {
      final delay = Duration(milliseconds: 500 * (1 << attempt));
      if (attempt > 0) {
        _log('retry in ${delay.inMilliseconds}ms');
        await Future<void>.delayed(delay);
      }

      final res = await _fetchOnce(
        p,
        acceptLanguage: acceptLanguage,
        timeout: timeout,
      );

      if (res == null) return null;
      if (res.shouldRetry) continue;
      return res.name;
    }
    return null;
  }

  Future<_FetchResult?> _fetchOnce(
    LatLng p, {
    String? acceptLanguage,
    required Duration timeout,
  }) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': p.latitude.toString(),
        'lon': p.longitude.toString(),
        'zoom': '18',
        'addressdetails': '1',
      });

      final headers = <String, String>{
        // Nominatim requires a meaningful UA.
        'User-Agent': 'yettiqanot_rider_app/1.0 (Flutter; reverse-geocoding)',
      };
      if (acceptLanguage != null && acceptLanguage.trim().isNotEmpty) {
        headers['Accept-Language'] = acceptLanguage.trim();
      }

      final res = await _enqueueRateLimited(() async {
        _log('GET $uri');
        final r = await _client.get(uri, headers: headers).timeout(timeout);
        _log('status=${r.statusCode}');
        return r;
      });

      if (res.statusCode == 429) {
        return const _FetchResult(shouldRetry: true);
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return const _FetchResult(shouldRetry: false);
      }

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final address = decoded['address'];
      if (address is! Map<String, dynamic>) {
        return const _FetchResult(shouldRetry: false);
      }

      String? poiName;
      final dn = decoded['name'];
      if (dn is String && dn.trim().isNotEmpty) {
        poiName = dn.trim();
      }

      final street = _formatAddress(address);
      final name = _combinePoiNameWithStreet(poiName, street);
      return _FetchResult(name: name, shouldRetry: false);
    } on TimeoutException catch (e) {
      _log('timeout=$e');
      return const _FetchResult(shouldRetry: true);
    } catch (e) {
      _log('error=$e');
      return const _FetchResult(shouldRetry: false);
    }
  }

  Future<T> _enqueueRateLimited<T>(Future<T> Function() task) {
    final completer = Completer<T>();
    _rateQueue = _rateQueue.then((_) async {
      final now = DateTime.now();
      final elapsed = now.difference(_lastCallAt);
      final waitFor = minRequestInterval - elapsed;
      if (!waitFor.isNegative) {
        await Future<void>.delayed(waitFor);
      }
      _lastCallAt = DateTime.now();
      try {
        completer.complete(await task());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  /// Nominatim sets [decoded.name] for POIs (shops, buildings). Prepend when it
  /// is distinct from the street line so riders see where the trip ends.
  static String _combinePoiNameWithStreet(String? poiName, String street) {
    if (poiName == null || poiName.isEmpty) return street;
    final pl = poiName.toLowerCase();
    final sl = street.toLowerCase();
    if (sl.contains(pl) || pl.contains(sl)) return street;
    return '$poiName · $street';
  }

  String _formatAddress(Map<String, dynamic> a) {
    String? s(String k) => (a[k] as String?)?.trim().isNotEmpty == true ? (a[k] as String).trim() : null;

    final road = s('road') ?? s('pedestrian') ?? s('footway') ?? s('path');
    final house = s('house_number');
    if (road != null) {
      return house == null ? road : '$road, $house';
    }

    final hood = s('neighbourhood') ?? s('suburb') ?? s('quarter') ?? s('city_district');
    final city = s('city') ?? s('town') ?? s('village') ?? s('municipality');
    if (hood != null && city != null) return '$hood, $city';
    if (city != null) return city;

    final state = s('state') ?? s('region');
    final country = s('country');
    if (state != null && country != null) return '$state, $country';
    if (country != null) return country;

    return 'Unknown area';
  }

  double _haversineMeters(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a = (sin(dLat / 2) * sin(dLat / 2)) +
        cos(_deg2rad(lat1)) *
            cos(_deg2rad(lat2)) *
            (sin(dLon / 2) * sin(dLon / 2));
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

  double _deg2rad(double d) => d * 0.017453292519943295;

  void _log(String msg) {
    if (!enableLogs) return;
    debugPrint('[ReverseGeocoding] $msg');
  }
}

class _FetchResult {
  const _FetchResult({this.name, required this.shouldRetry});

  final String? name;
  final bool shouldRetry;
}

