import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/driver_location.dart';

import '../driver_location/driver_location_repository.dart';
import '../driver_location/smoothed_driver_tracker.dart';
import '../map/live_trip_map_view.dart';
import '../map/trip_camera_helper.dart';

/// Demo: mock fixes every 2s → [SmoothedDriverTracker] → [LiveTripMapView].
///
/// Run: `flutter run -t lib/main_mock_driver_map.dart -d chrome` (or device).
class MockDriverMapDemoScreen extends StatefulWidget {
  const MockDriverMapDemoScreen({super.key});

  @override
  State<MockDriverMapDemoScreen> createState() => _MockDriverMapDemoScreenState();
}

class _MockDriverMapDemoScreenState extends State<MockDriverMapDemoScreen>
    with SingleTickerProviderStateMixin {
  static const LatLng _origin = LatLng(39.6588, 66.9615);

  late final MapController _mapController;
  late final MockDriverLocationRepository _repo;
  late final SmoothedDriverTracker _tracker;
  late final DebouncedTripCamera _debounced;

  StreamSubscription<DriverLocation>? _fixSub;
  bool _followDriver = true;

  // Fixed pickup for bounds (driver starts at [_origin] and walks away).
  late final LatLng _pickup;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pickup = LatLng(_origin.latitude + 0.0022, _origin.longitude + 0.001);
    _repo = MockDriverLocationRepository(
      interval: const Duration(seconds: 2),
      origin: _origin,
    );
    _tracker = SmoothedDriverTracker(vsync: this);
    _debounced = DebouncedTripCamera();
    _tracker.addListener(_scheduleCameraFit);
    _fixSub = _repo.fixes.listen(_tracker.ingest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleCameraFit());
  }

  void _scheduleCameraFit() {
    if (!_followDriver) return;
    _debounced.scheduleFit(() {
      if (!mounted || !_followDriver) return;
      final pts = <LatLng>[
        ?_tracker.displayLatLng,
        _pickup,
      ];
      fitMapToPoints(_mapController, points: pts);
    });
  }

  @override
  void dispose() {
    _fixSub?.cancel();
    _tracker.removeListener(_scheduleCameraFit);
    _tracker.dispose();
    _repo.dispose();
    _debounced.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mock driver map')),
      body: LiveTripMapView(
        mapController: _mapController,
        pickup: _pickup,
        driverTracker: _tracker,
        onMapUserGesture: () => setState(() => _followDriver = false),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          setState(() => _followDriver = true);
          _scheduleCameraFit();
        },
        child: const Icon(Icons.my_location),
      ),
    );
  }
}
