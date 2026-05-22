import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'map_marker_decode_size.dart';
import 'map_marker_sizes.dart';
import 'pickup_default_marker_icon.dart';

/// Pickup location marker: vector default (same look as [pickup_default.png]),
/// [pickup_custom.png] when [custom] is true (user-chosen pickup on the map),
/// or [liveTripCharacterAssetPath] when [liveTripCharacterPin] is true (active trip
/// map only — rider waiting at pickup).
///
/// On [flutter_map], use [MapMarkerSizes.scaledPickupDefaultSide] for [Marker.width]
/// / [height] and [MapMarkerSizes.pickupDefaultMarkerAlignment] so [Marker.point]
/// is the **center** of the icon (default / custom). For [liveTripCharacterPin],
/// use [MapMarkerSizes.scaledRiderPinWidth] / [scaledRiderPinHeight] and
/// [MapMarkerSizes.riderPinMarkerAlignment] so [Marker.point] is the pin tip.
///
/// Centered overlay (pickup screen) may use [scale] alone; map layers pass
/// [scale] = [MapMarkerSizes.markerScaleForZoom].
class RiderPickupPinMarker extends StatelessWidget {
  const RiderPickupPinMarker({
    super.key,
    this.scale = 1,
    this.custom = false,
    this.liveTripCharacterPin = false,
  });

  /// Legacy path; default pickup is drawn with [PickupDefaultMarkerIcon] so web
  /// does not depend on this asset loading.
  static const String assetPath = 'assets/images/markers/pickup_default.png';
  static const String customAssetPath =
      'assets/images/markers/pickup_custom.png';
  static const String liveTripCharacterAssetPath =
      'assets/images/markers/rider-pickup-pin.png';

  /// Logical side length at [MapMarkerSizes.markerScaleReferenceZoom].
  static double get width => MapMarkerSizes.pickupDefaultSide;
  static double get height => MapMarkerSizes.pickupDefaultSide;

  final double scale;

  /// When true, loads [customAssetPath]; on error, shows the default vector icon.
  final bool custom;

  /// Active-trip map: show [liveTripCharacterAssetPath] (ignores [custom]).
  final bool liveTripCharacterPin;

  @override
  Widget build(BuildContext context) {
    final side = MapMarkerSizes.pickupDefaultSide * scale;

    if (liveTripCharacterPin) {
      final w = MapMarkerSizes.riderPinWidth * scale;
      final h = MapMarkerSizes.riderPinHeight * scale;
      final decode = mapMarkerDecodePixels(
        context: context,
        layoutWidth: w,
        layoutHeight: h,
      );
      Widget paintedFallback() => PickupDefaultMarkerIcon(size: side);
      final image = Image.asset(
        liveTripCharacterAssetPath,
        width: w,
        height: h,
        fit: BoxFit.contain,
        filterQuality: kIsWeb ? FilterQuality.medium : FilterQuality.high,
        isAntiAlias: true,
        gaplessPlayback: !kIsWeb,
        cacheWidth: decode.cacheWidth,
        cacheHeight: decode.cacheHeight,
        errorBuilder: (context, error, stackTrace) {
          assert(() {
            debugPrint(
              'RiderPickupPinMarker live-trip asset failed ($liveTripCharacterAssetPath): $error',
            );
            return true;
          }());
          return paintedFallback();
        },
      );
      return Center(child: kIsWeb ? image : RepaintBoundary(child: image));
    }

    if (!custom) {
      final icon = PickupDefaultMarkerIcon(size: side);
      return Center(child: kIsWeb ? icon : RepaintBoundary(child: icon));
    }

    final decode = mapMarkerDecodePixels(
      context: context,
      layoutWidth: side,
      layoutHeight: side,
    );

    Widget paintedFallback() => PickupDefaultMarkerIcon(size: side);

    final image = Image.asset(
      customAssetPath,
      width: side,
      height: side,
      fit: BoxFit.contain,
      filterQuality: kIsWeb ? FilterQuality.medium : FilterQuality.high,
      isAntiAlias: true,
      gaplessPlayback: !kIsWeb,
      cacheWidth: decode.cacheWidth,
      cacheHeight: decode.cacheHeight,
      errorBuilder: (context, error, stackTrace) {
        assert(() {
          debugPrint(
            'RiderPickupPinMarker custom asset failed ($customAssetPath): $error',
          );
          return true;
        }());
        return paintedFallback();
      },
    );

    return Center(child: kIsWeb ? image : RepaintBoundary(child: image));
  }
}
