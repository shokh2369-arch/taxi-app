import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/search_result.dart';

/// OpenStreetMap Nominatim forward search (Uzbekistan-focused).
class PlaceSearchService {
  PlaceSearchService({http.Client? client, this.enableLogs = true})
      : _client = client ?? http.Client();

  final http.Client _client;
  final bool enableLogs;

  static const _userAgent = 'YettiQanotRider/1.0 (uz.yettiqanot.rider; place-search)';

  static Future<void> _rateQueue = Future<void>.value();
  static DateTime _lastCallAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const _minInterval = Duration(milliseconds: 1100);

  /// Search places by free-text query. Returns up to 5 hits in Uzbekistan.
  Future<List<SearchResult>> searchPlaces(
    String query, {
    String acceptLanguage = 'uz,ru',
  }) async {
    final q = query.trim();
    if (q.length < 2) return [];

    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': q,
      'format': 'json',
      'limit': '5',
      'countrycodes': 'uz',
      'addressdetails': '1',
    });

    final headers = <String, String>{
      'User-Agent': _userAgent,
      'Accept-Language': acceptLanguage,
    };

    final res = await _enqueueRateLimited(
      () => _client.get(uri, headers: headers).timeout(const Duration(seconds: 12)),
    );

    _log('GET $uri status=${res.statusCode}');

    if (res.statusCode == 429) {
      throw PlaceSearchException('Nominatim rate limit (429)');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw PlaceSearchException('HTTP ${res.statusCode}');
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! List) return [];

    final out = <SearchResult>[];
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      final lat = double.tryParse('${item['lat']}');
      final lon = double.tryParse('${item['lon']}');
      if (lat == null || lon == null) continue;
      if (!lat.isFinite || !lon.isFinite) continue;
      out.add(SearchResult.fromNominatim(item));
    }
    return out;
  }

  Future<http.Response> _enqueueRateLimited(
    Future<http.Response> Function() task,
  ) {
    final completer = Completer<http.Response>();
    _rateQueue = _rateQueue.then((_) async {
      final now = DateTime.now();
      final waitFor = _minInterval - now.difference(_lastCallAt);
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

  void _log(String msg) {
    if (!enableLogs) return;
    debugPrint('[PlaceSearchService] $msg');
  }
}

class PlaceSearchException implements Exception {
  PlaceSearchException(this.message);
  final String message;

  @override
  String toString() => message;
}
