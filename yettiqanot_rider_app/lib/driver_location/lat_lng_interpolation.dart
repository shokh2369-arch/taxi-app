import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Linear interpolation between [a] and [b] (t in 0..1).
LatLng lerpLatLng(LatLng a, LatLng b, double t) {
  final u = t.clamp(0.0, 1.0);
  return LatLng(
    a.latitude + (b.latitude - a.latitude) * u,
    a.longitude + (b.longitude - a.longitude) * u,
  );
}

/// Initial bearing from [from] to [to] in degrees [0, 360), clockwise from north.
double bearingDegrees(LatLng from, LatLng to) {
  final lat1 = from.latitude * math.pi / 180.0;
  final lat2 = to.latitude * math.pi / 180.0;
  final dLon = (to.longitude - from.longitude) * math.pi / 180.0;
  final y = math.sin(dLon) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  final brng = math.atan2(y, x) * 180.0 / math.pi;
  return (brng + 360.0) % 360.0;
}

/// Shortest-path angle interpolation (degrees).
double lerpAngleDeg(double fromDeg, double toDeg, double t) {
  var delta = (toDeg - fromDeg) % 360.0;
  if (delta > 180.0) delta -= 360.0;
  if (delta < -180.0) delta += 360.0;
  return (fromDeg + delta * t.clamp(0.0, 1.0)) % 360.0;
}
