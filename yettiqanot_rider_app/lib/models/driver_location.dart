import 'package:latlong2/latlong.dart';

import '../services/rider_api_service.dart';

/// One driver GPS sample from poll or WebSocket.
class DriverLocation {
  const DriverLocation({
    required this.latLng,
    this.headingDeg,
    this.speedMps,
    this.timestamp,
  });

  final LatLng latLng;

  /// Degrees, 0 = north, clockwise (typical navigation / compass).
  final double? headingDeg;

  /// Ground speed in m/s when the backend sends it.
  final double? speedMps;

  /// Server or client time of the fix (optional).
  final DateTime? timestamp;

  /// Best-effort parse from WS `driver_location` payload, nested `payload`,
  /// or flat trip `driver` / `driver_pos` style maps.
  static DriverLocation? tryParseMap(Map<String, dynamic> m) {
    double? lat = RiderApiService.readDouble(m['lat']) ??
        RiderApiService.readDouble(m['latitude']);
    double? lng = RiderApiService.readDouble(m['lng']) ??
        RiderApiService.readDouble(m['lon']) ??
        RiderApiService.readDouble(m['longitude']);
    double? h = RiderApiService.readDouble(m['heading']) ??
        RiderApiService.readDouble(m['bearing']) ??
        RiderApiService.readDouble(m['course']) ??
        RiderApiService.readDouble(m['driver_heading']) ??
        RiderApiService.readDouble(m['driverHeading']);
    double? speed = RiderApiService.readDouble(m['speed']) ??
        RiderApiService.readDouble(m['speed_mps']) ??
        RiderApiService.readDouble(m['speedMps']);
    DateTime? ts;
    final tr = m['timestamp'] ?? m['time'] ?? m['ts'];
    if (tr is int) {
      ts = DateTime.fromMillisecondsSinceEpoch(tr);
    } else if (tr is String) {
      ts = DateTime.tryParse(tr);
    }

    if (lat == null || lng == null) {
      final nested = m['payload'] ?? m['location'] ?? m['position'];
      if (nested is Map) {
        final nm = Map<String, dynamic>.from(nested);
        lat ??= RiderApiService.readDouble(nm['lat']) ??
            RiderApiService.readDouble(nm['latitude']);
        lng ??= RiderApiService.readDouble(nm['lng']) ??
            RiderApiService.readDouble(nm['lon']) ??
            RiderApiService.readDouble(nm['longitude']);
        h ??= RiderApiService.readDouble(nm['heading']) ??
            RiderApiService.readDouble(nm['bearing']);
      }
    }
    if (lat == null || lng == null) return null;
    return DriverLocation(
      latLng: LatLng(lat, lng),
      headingDeg: h,
      speedMps: speed,
      timestamp: ts,
    );
  }
}
