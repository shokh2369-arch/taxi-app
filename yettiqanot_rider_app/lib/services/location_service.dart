import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationAccuracyMode { balanced, high }

class LocationService {
  const LocationService({this.enableLogs = true});

  final bool enableLogs;

  /// Last known device position when permission and services allow it.
  /// Does not show the system permission dialog.
  Future<Position?> getLastKnownPositionIfPermitted() async {
    if (!await _canReadLocation()) return null;
    try {
      final last = await Geolocator.getLastKnownPosition();
      _log('lastKnownOnly=${_posStr(last)}');
      return last;
    } catch (e) {
      _log('lastKnownOnly(error)=$e');
      return null;
    }
  }

  Future<Position?> getCurrentPosition({
    LocationAccuracyMode mode = LocationAccuracyMode.balanced,
    Duration timeout = const Duration(seconds: 10),
    bool preferRecentLastKnown = true,
  }) async {
    if (!await _ensureLocationAccess()) return null;

    if (preferRecentLastKnown) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) {
          final age = DateTime.now().difference(last.timestamp);
          if (age <= const Duration(minutes: 5)) {
            _log('recentLastKnown=${_posStr(last)} age=${age.inSeconds}s');
            return last;
          }
        }
      } catch (e) {
        _log('recentLastKnown(error)=$e');
      }
    }

    final accuracy = mode == LocationAccuracyMode.high
        ? LocationAccuracy.high
        : LocationAccuracy.medium;

    Position? current;
    try {
      current = await _withTimeout(
        Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(accuracy: accuracy),
        ),
        timeout,
      );
      _log('currentPosition=${_posStr(current)}');
    } catch (e) {
      _log('currentPosition(error)=$e');
      current = null;
    }
    if (current != null) return current;

    try {
      final last = await Geolocator.getLastKnownPosition();
      _log('lastKnownPosition=${_posStr(last)}');
      return last;
    } catch (e) {
      _log('lastKnownPosition(error)=$e');
      return null;
    }
  }

  Future<bool> _canReadLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    final perm = await Geolocator.checkPermission();
    return perm == LocationPermission.whileInUse ||
        perm == LocationPermission.always;
  }

  Future<bool> _ensureLocationAccess() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    _log('serviceEnabled=$serviceEnabled');
    if (!serviceEnabled) return false;

    var perm = await Geolocator.checkPermission();
    _log('permission(check)=$perm');
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
      _log('permission(request)=$perm');
    }
    return perm == LocationPermission.whileInUse ||
        perm == LocationPermission.always;
  }

  Future<T> _withTimeout<T>(Future<T> f, Duration timeout) async {
    return await f.timeout(timeout);
  }

  String _posStr(Position? p) {
    if (p == null) return 'null';
    return '${p.latitude},${p.longitude} acc=${p.accuracy}';
  }

  void _log(String msg) {
    if (!enableLogs) return;
    debugPrint('[LocationService] $msg');
  }
}
