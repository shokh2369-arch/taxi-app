import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../driver_location/smoothed_driver_tracker.dart';
import 'animated_driver_car_marker.dart';
import 'app_osm_tile_layer.dart';
import 'map_marker_sizes.dart';
import 'map_options_config.dart';
import 'map_premium_theme.dart';
import 'rider_pickup_pin_marker.dart';

/// Premium live-trip map: Carto tiles, animated driver car, pickup pin.
class LiveTripMapView extends StatefulWidget {
  const LiveTripMapView({
    super.key,
    required this.mapController,
    required this.pickup,
    this.driverTracker,
    this.driverPoint,
    this.driverHeadingDeg,
    this.onMapUserGesture,
  });

  final MapController mapController;
  final LatLng pickup;
  final SmoothedDriverTracker? driverTracker;
  final LatLng? driverPoint;
  final double? driverHeadingDeg;
  final VoidCallback? onMapUserGesture;

  @override
  State<LiveTripMapView> createState() => _LiveTripMapViewState();
}

class _LiveTripMapViewState extends State<LiveTripMapView> {
  double _zoom = MapPremiumDefaults.initialZoom;

  bool get _driverOnMap =>
      widget.driverTracker?.displayLatLng != null || widget.driverPoint != null;

  Marker _buildPickupMarker() {
    final scale = MapMarkerSizes.markerScaleForZoom(_zoom);
    final driverOnMap = _driverOnMap;
    return Marker(
      key: const ValueKey('live_trip_pickup'),
      point: widget.pickup,
      width: driverOnMap
          ? MapMarkerSizes.scaledRiderPinWidth(_zoom)
          : MapMarkerSizes.scaledPickupDefaultSide(_zoom),
      height: driverOnMap
          ? MapMarkerSizes.scaledRiderPinHeight(_zoom)
          : MapMarkerSizes.scaledPickupDefaultSide(_zoom),
      alignment: driverOnMap
          ? MapMarkerSizes.riderPinMarkerAlignment
          : MapMarkerSizes.pickupDefaultMarkerAlignment,
      child: RiderPickupPinMarker(
        scale: scale,
        liveTripCharacterPin: driverOnMap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = mapFlutterBackground(context);
    return FlutterMap(
      mapController: widget.mapController,
      options: MapOptions(
        initialCenter: widget.driverTracker?.displayLatLng ??
            widget.driverPoint ??
            widget.pickup,
        initialZoom: MapPremiumDefaults.initialZoom,
        minZoom: MapPremiumDefaults.minZoom,
        maxZoom: MapPremiumDefaults.maxZoom,
        backgroundColor: bg,
        cameraConstraint: const CameraConstraint.unconstrained(),
        interactionOptions: kAppMapInteractionOptions,
        onPositionChanged: (camera, hasGesture) {
          final z = camera.zoom;
          if (z != _zoom) {
            setState(() => _zoom = z);
          }
          if (hasGesture) widget.onMapUserGesture?.call();
        },
      ),
      children: [
        const AppOsmTileLayer(
          keepBuffer: 4,
        ),
        MarkerLayer(
          key: const ValueKey('live_trip_pickup_layer'),
          markers: [_buildPickupMarker()],
        ),
        if (widget.driverTracker != null)
          _AnimatedDriverMarkerLayer(
            tracker: widget.driverTracker!,
            zoom: _zoom,
          )
        else if (widget.driverPoint != null)
          MarkerLayer(
            key: const ValueKey('live_trip_driver_layer_static'),
            markers: [
              Marker(
                key: const ValueKey('live_trip_driver'),
                point: widget.driverPoint!,
                width: MapMarkerSizes.scaledDriverCarMarkerExtent(_zoom),
                height: MapMarkerSizes.scaledDriverCarMarkerExtent(_zoom),
                alignment: Alignment.center,
                child: AnimatedDriverCarMarker(
                  headingDeg: widget.driverHeadingDeg,
                  scale: MapMarkerSizes.markerScaleForZoom(_zoom),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _AnimatedDriverMarkerLayer extends StatelessWidget {
  const _AnimatedDriverMarkerLayer({
    required this.tracker,
    required this.zoom,
  });

  final SmoothedDriverTracker tracker;
  final double zoom;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tracker,
      builder: (context, _) {
        final point = tracker.displayLatLng;
        if (point == null) return const SizedBox.shrink();
        final scale = MapMarkerSizes.markerScaleForZoom(zoom);
        return MarkerLayer(
          key: const ValueKey('live_trip_driver_layer'),
          markers: [
            Marker(
              key: const ValueKey('live_trip_driver'),
              point: point,
              width: MapMarkerSizes.scaledDriverCarMarkerExtent(zoom),
              height: MapMarkerSizes.scaledDriverCarMarkerExtent(zoom),
              alignment: Alignment.center,
              child: AnimatedDriverCarMarker(
                headingDeg: tracker.displayHeadingDeg,
                scale: scale,
              ),
            ),
          ],
        );
      },
    );
  }
}
