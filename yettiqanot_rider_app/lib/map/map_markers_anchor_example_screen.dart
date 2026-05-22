import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'app_osm_tile_layer.dart';
import 'map_marker_sizes.dart';
import 'map_options_config.dart';
import 'rider_pickup_pin_marker.dart';
import 'trip_driver_car_marker.dart';

/// Minimal [flutter_map] demo: rider pin + driver car with web-matched sizes and anchors.
///
/// Run: `flutter run -t lib/main_map_markers_example.dart -d chrome`
class MapMarkersAnchorExampleScreen extends StatefulWidget {
  const MapMarkersAnchorExampleScreen({super.key});

  /// Sample coordinates (Samarkand area).
  static final LatLng riderPinPoint = LatLng(39.6588, 66.9615);
  static final LatLng driverCarPoint = LatLng(39.6602, 66.9630);

  @override
  State<MapMarkersAnchorExampleScreen> createState() =>
      _MapMarkersAnchorExampleScreenState();
}

class _MapMarkersAnchorExampleScreenState
    extends State<MapMarkersAnchorExampleScreen> {
  static const double _initialZoom = 14.5;

  double _zoom = _initialZoom;

  @override
  Widget build(BuildContext context) {
    final midLat =
        (MapMarkersAnchorExampleScreen.riderPinPoint.latitude +
            MapMarkersAnchorExampleScreen.driverCarPoint.latitude) /
        2;
    final midLng =
        (MapMarkersAnchorExampleScreen.riderPinPoint.longitude +
            MapMarkersAnchorExampleScreen.driverCarPoint.longitude) /
        2;

    final scale = MapMarkerSizes.markerScaleForZoom(_zoom);

    return Scaffold(
      appBar: AppBar(title: const Text('Map markers (sizes + anchors)')),
      body: FlutterMap(
        options: MapOptions(
          initialCenter: LatLng(midLat, midLng),
          initialZoom: _initialZoom,
          backgroundColor: kOsmFlutterMapBackgroundColor,
          cameraConstraint: const CameraConstraint.unconstrained(),
          interactionOptions: kAppMapInteractionOptions,
          onPositionChanged: (camera, _) {
            final z = camera.zoom;
            if (z != _zoom) {
              setState(() => _zoom = z);
            }
          },
        ),
        children: [
          const AppOsmTileLayer(
            keepBuffer: 4,
          ),
          MarkerLayer(
            markers: [
              Marker(
                point: MapMarkersAnchorExampleScreen.riderPinPoint,
                width: MapMarkerSizes.scaledPickupDefaultSide(_zoom),
                height: MapMarkerSizes.scaledPickupDefaultSide(_zoom),
                alignment: MapMarkerSizes.pickupDefaultMarkerAlignment,
                child: RiderPickupPinMarker(scale: scale),
              ),
              Marker(
                point: MapMarkersAnchorExampleScreen.driverCarPoint,
                width: MapMarkerSizes.scaledDriverCarMarkerExtent(_zoom),
                height: MapMarkerSizes.scaledDriverCarMarkerExtent(_zoom),
                alignment: Alignment.center,
                child: TripDriverCarMarker(headingDeg: 38, scale: scale),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
