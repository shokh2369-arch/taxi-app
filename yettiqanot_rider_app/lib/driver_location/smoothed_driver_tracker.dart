import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/driver_location.dart';
import 'lat_lng_interpolation.dart';

/// Smooths incoming [DriverLocation] fixes: interpolates position over
/// [interpolationDuration], cancels/restarts if a newer fix arrives mid-tween.
///
/// **First fix:** snaps immediately (nothing to interpolate from).
/// **Large jump:** if distance &gt; [jumpSnapMeters], snaps (bad GPS / resume).
/// **App resume:** repository should emit a fresh fix; large time gaps may snap
/// if the jump threshold is exceeded.
class SmoothedDriverTracker extends ChangeNotifier {
  SmoothedDriverTracker({
    required TickerProvider vsync,
    this.interpolationDuration = const Duration(milliseconds: 1200),
    this.jumpSnapMeters = 800,
    this.minHeadingApplyMs = 400,
  }) {
    _controller = AnimationController(vsync: vsync, duration: interpolationDuration)
      ..addListener(_onAnimTick);
  }
  final Duration interpolationDuration;
  final double jumpSnapMeters;
  final int minHeadingApplyMs;

  late final AnimationController _controller;

  static const Distance _distance = Distance();

  LatLng? _display;
  LatLng? _animFrom;
  LatLng? _animTo;
  double? _headingDeg;
  DateTime? _lastHeadingApply;

  LatLng? get displayLatLng => _display;
  double? get displayHeadingDeg => _headingDeg;

  /// Ingest a new fix (call from repo stream listener).
  void ingest(DriverLocation fix) {
    final target = fix.latLng;

    if (_display == null) {
      _display = target;
      _headingDeg = _rawHeadingOrNull(fix, previous: null, next: target);
      notifyListeners();
      return;
    }

    // Sample current position if a tween is in flight (cancel/replace).
    if (_controller.isAnimating && _animFrom != null && _animTo != null) {
      _display = lerpLatLng(_animFrom!, _animTo!, _controller.value);
    }
    _controller.stop();

    final meters =
        _distance.as(LengthUnit.Meter, _display!, target).toDouble();
    if (meters > jumpSnapMeters) {
      _display = target;
      _headingDeg = _rawHeadingOrNull(fix, previous: null, next: target);
      _animFrom = null;
      _animTo = null;
      notifyListeners();
      return;
    }

    _animFrom = _display;
    _animTo = target;
    _controller.duration = interpolationDuration;
    _headingDeg = _smoothHeading(
      fix,
      previous: _animFrom,
      next: target,
    );
    _controller.forward(from: 0);
    notifyListeners();
  }

  void _onAnimTick() {
    if (_animFrom != null && _animTo != null) {
      _display = lerpLatLng(_animFrom!, _animTo!, _controller.value);
    }
    if (_controller.isCompleted) {
      _animFrom = null;
      _animTo = null;
    }
    notifyListeners();
  }

  double? _rawHeadingOrNull(
    DriverLocation fix, {
    required LatLng? previous,
    required LatLng next,
  }) {
    final h = fix.headingDeg;
    if (h != null && h.isFinite) return h % 360.0;
    if (previous != null) return bearingDegrees(previous, next);
    return _headingDeg;
  }

  /// Clamp bearing update rate; blend with previous to reduce jitter when GPS
  /// heading flickers or geometry bearing jumps frame-to-frame.
  double? _smoothHeading(
    DriverLocation fix, {
    required LatLng? previous,
    required LatLng next,
  }) {
    final raw = _rawHeadingOrNull(fix, previous: previous, next: next);
    if (raw == null) return _headingDeg;

    final now = DateTime.now();
    if (_headingDeg == null || _lastHeadingApply == null) {
      _lastHeadingApply = now;
      return raw;
    }
    final dt = now.difference(_lastHeadingApply!).inMilliseconds;
    if (dt < minHeadingApplyMs) {
      return _headingDeg;
    }
    _lastHeadingApply = now;
    return lerpAngleDeg(_headingDeg!, raw, 0.4);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
