import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/driver_location.dart';

/// Pushes parsed [DriverLocation] fixes (poll, WebSocket, mock, etc.).
abstract class DriverLocationRepository {
  Stream<DriverLocation> get fixes;

  /// Cancel timers / close controllers. Stream listeners must cancel separately.
  void dispose();
}

/// Emits a synthetic route every [interval] for UI testing without a backend.
///
/// Run: `flutter run -t lib/main_mock_driver_map.dart`
class MockDriverLocationRepository implements DriverLocationRepository {
  MockDriverLocationRepository({
    this.interval = const Duration(seconds: 2),
    LatLng? origin,
    this.stepMeters = 14,
  })  : _cursor = origin ?? const LatLng(39.6588, 66.9615),
        _controller = StreamController<DriverLocation>.broadcast() {
    _controller.add(
      DriverLocation(latLng: _cursor, timestamp: DateTime.now()),
    );
    var tick = 0;
    _timer = Timer.periodic(interval, (_) {
      tick++;
      // Cumulative steps with slowly changing bearing (tests smoothing + rotation).
      final bearingDeg = (tick * 9.0) % 360.0;
      final rad = bearingDeg * math.pi / 180.0;
      final dLat = math.cos(rad) * (stepMeters / 111111.0);
      final dLng = math.sin(rad) *
          (stepMeters / (111111.0 * math.cos(_cursor.latitude * math.pi / 180.0)));
      _cursor = LatLng(_cursor.latitude + dLat, _cursor.longitude + dLng);
      _controller.add(
        DriverLocation(
          latLng: _cursor,
          headingDeg: tick.isEven ? bearingDeg : null,
          speedMps: 8 + (tick % 3),
          timestamp: DateTime.now(),
        ),
      );
    });
  }

  final Duration interval;
  LatLng _cursor;
  final double stepMeters;
  final StreamController<DriverLocation> _controller;
  Timer? _timer;

  @override
  Stream<DriverLocation> get fixes => _controller.stream;

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    unawaited(_controller.close());
  }
}

/// Optional: bridge raw WebSocket JSON strings into [DriverLocation].
class WebSocketDriverLocationParser {
  static DriverLocation? fromJsonString(String raw) {
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final ty = decoded['type']?.toString();
      if (ty == 'driver_location') {
        return DriverLocation.tryParseMap(decoded);
      }
      final inner = decoded['payload'];
      if (inner is Map<String, dynamic>) {
        return DriverLocation.tryParseMap(inner);
      }
      return DriverLocation.tryParseMap(decoded);
    } catch (_) {
      return null;
    }
  }
}
