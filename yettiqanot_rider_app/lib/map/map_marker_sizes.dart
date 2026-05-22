import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Logical sizes and [flutter_map] [Marker] anchors aligned with the web mini app.
///
/// **flutter_map** uses logical pixels on [Marker.width] / [Marker.height];
/// images lay out at these sizes and the engine scales for
/// [MediaQuery.devicePixelRatio] (no separate [ImageConfiguration] step).
///
/// **Base sizes** (at [markerScaleReferenceZoom]): tuned smaller on device than
/// the web mini app’s 70 / 76 so markers don’t dominate the street geometry.
///
/// **Zoom scaling** ([markerScaleForZoom]): sizes above are defined at
/// [markerScaleReferenceZoom]. Each +1 zoom level doubles map pixel resolution
/// (Web Mercator / slippy tiles), so marker logical sizes scale by `2^(zoom − ref)`
/// so icons stay proportionate to roads and blocks. Capped by
/// [markerScaleMin] / [markerScaleMax].
///
/// **Google Maps note** (not used here): [BitmapDescriptor.fromAssetImage] needs
/// `ImageConfiguration(devicePixelRatio: …)` so decoded bitmap density matches
/// intended logical size; or decode with `dart:ui` and [BitmapDescriptor.fromBytes].
abstract final class MapMarkerSizes {
  /// [markerScaleForZoom] uses this as `2^(zoom - ref)` baseline (match [MapOptions.initialZoom]).
  static const double markerScaleReferenceZoom = 15;

  /// Clamp so markers stay tappable and not enormous at min/max zoom.
  static const double markerScaleMin = 0.35;
  static const double markerScaleMax = 1.75;

  /// Multiplier for marker layout at [zoom] (1.0 at [markerScaleReferenceZoom]).
  static double markerScaleForZoom(double zoom) {
    final raw = math.pow(2, zoom - markerScaleReferenceZoom).toDouble();
    return raw.clamp(markerScaleMin, markerScaleMax);
  }

  /// Slot for the rider / pickup pin at [markerScaleReferenceZoom].
  static const double riderPinWidth = 32;
  static const double riderPinHeight = 32;
  static const Size riderPinSlotSize = Size(riderPinWidth, riderPinHeight);

  /// Use only if the PNG’s transparent padding requires a taller slot; then
  /// nudge with `Marker.computePixelAlignment` (flutter_map) or trim the asset.
  // e.g. static const Size riderPinSlotSize = Size(70, 72);

  /// [flutter_map] anchor: geographic [Marker.point] must coincide with the **pin tip**
  /// (bottom-center of the bitmap inside the slot). That is the **bottom** edge of the
  /// width×height box. Use [Alignment.topCenter] so the point sits on that edge
  /// (see [Marker] alignment math in flutter_map).
  static const Alignment riderPinMarkerAlignment = Alignment.topCenter;

  /// Square pickup marker ([pickup_default.png] / [pickup_custom.png]); lat/lng = **center** of the icon.
  static const double pickupDefaultSide = 36;

  static const Alignment pickupDefaultMarkerAlignment = Alignment.center;

  static double scaledPickupDefaultSide(double zoom) =>
      pickupDefaultSide * markerScaleForZoom(zoom);

  /// Driver car drawable size at [markerScaleReferenceZoom].
  static const double driverCarWidth = 26;
  static const double driverCarHeight = 26;
  static const Size driverCarSize = Size(driverCarWidth, driverCarHeight);

  /// Layer box ≥ rotated bounding circle of the car (+ small margin). Center anchor.
  static double get driverCarMarkerExtent {
    final m = math.max(driverCarWidth, driverCarHeight);
    return m * math.sqrt2 * 1.06;
  }

  static double scaledRiderPinWidth(double zoom) =>
      riderPinWidth * markerScaleForZoom(zoom);

  static double scaledRiderPinHeight(double zoom) =>
      riderPinHeight * markerScaleForZoom(zoom);

  static double scaledDriverCarMarkerExtent(double zoom) =>
      driverCarMarkerExtent * markerScaleForZoom(zoom);
}
