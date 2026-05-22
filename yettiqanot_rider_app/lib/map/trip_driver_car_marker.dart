import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'map_marker_decode_size.dart';
import 'map_marker_sizes.dart';

/// Top-down driver car artwork (transparent PNG); rotated by [headingDeg] when set.
///
/// Asset is **228×384** (tall); drawn in [MapMarkerSizes.driverCarSize] with
/// [BoxFit.contain]. Map: use [MapMarkerSizes.driverCarMarkerExtent] on [Marker]
/// with [Alignment.center] so lat/lng is the icon center; [Transform.rotate]
/// uses [Alignment.center].
///
/// Decode size follows [devicePixelRatio] via [mapMarkerDecodePixels] for crisp output.
///
/// Pass [scale] = [MapMarkerSizes.markerScaleForZoom] on the live map so the car
/// scales with zoom like the basemap.
class TripDriverCarMarker extends StatelessWidget {
  const TripDriverCarMarker({super.key, this.headingDeg, this.scale = 1});

  static const String assetPath = 'assets/images/markers/driver_car_top.png';

  static double get markerExtent => MapMarkerSizes.driverCarMarkerExtent;

  final double? headingDeg;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final radians = (headingDeg == null || !headingDeg!.isFinite)
        ? 0.0
        : headingDeg! * math.pi / 180.0;

    final w = MapMarkerSizes.driverCarWidth * scale;
    final h = MapMarkerSizes.driverCarHeight * scale;
    final extent = MapMarkerSizes.driverCarMarkerExtent * scale;

    final decode = mapMarkerDecodePixels(
      context: context,
      layoutWidth: w,
      layoutHeight: h,
    );
    final carImage = Image.asset(
      assetPath,
      width: w,
      height: h,
      fit: BoxFit.contain,
      isAntiAlias: true,
      gaplessPlayback: true,
      filterQuality: FilterQuality.high,
      cacheWidth: decode.cacheWidth,
      cacheHeight: decode.cacheHeight,
      errorBuilder: (context, error, stackTrace) {
        assert(() {
          debugPrint('TripDriverCarMarker asset failed: $error');
          return true;
        }());
        return _buildFallbackCar(w, h);
      },
    );

    return SizedBox(
      width: extent,
      height: extent,
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              bottom: h * 0.02,
              child: Container(
                width: w * 0.62,
                height: (12 * scale).clamp(4, 24),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            Transform.rotate(
              angle: radians,
              alignment: Alignment.center,
              filterQuality: FilterQuality.high,
              child: RepaintBoundary(
                child: carImage,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _buildFallbackCar(double w, double h) {
    return Container(
      width: w,
      height: h,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF4FC3F7),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black87, width: 1.5),
      ),
      child: Icon(
        Icons.directions_car,
        color: Colors.white,
        size: (w * 0.45).roundToDouble(),
      ),
    );
  }
}
