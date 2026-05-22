import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Batches rapid fit requests so the camera does not thrash when fixes arrive
/// faster than animations complete.
class DebouncedTripCamera {
  DebouncedTripCamera({this.debounce = const Duration(milliseconds: 500)});

  final Duration debounce;
  Timer? _timer;

  void scheduleFit(void Function() fn) {
    _timer?.cancel();
    _timer = Timer(debounce, fn);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Fit [controller] to [points] with padding; no-op if fewer than two points
/// unless [allowSingle] centers on the lone point.
void fitMapToPoints(
  MapController controller, {
  required List<LatLng> points,
  EdgeInsets padding = const EdgeInsets.fromLTRB(48, 96, 48, 320),
  double maxZoom = 17,
  bool allowSingle = true,
}) {
  if (points.isEmpty) return;
  if (points.length == 1) {
    if (!allowSingle) return;
    try {
      controller.move(points.first, 16);
    } catch (_) {}
    return;
  }
  final bounds = LatLngBounds.fromPoints(points);
  try {
    controller.fitCamera(
      CameraFit.bounds(bounds: bounds, padding: padding, maxZoom: maxZoom),
    );
  } catch (_) {}
}
