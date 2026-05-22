import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Target decode size for marker PNGs so they stay sharp on high-DPI screens and
/// after flutter_map compositing.
///
/// On **web**, returns `null` cache dimensions — decoded-size hints have caused
/// rendering issues; full-res decode is used instead.
///
/// [layoutWidth] / [layoutHeight] are the same logical px used for [Image] layout.
({int? cacheWidth, int? cacheHeight}) mapMarkerDecodePixels({
  required BuildContext context,
  required double layoutWidth,
  required double layoutHeight,
}) {
  if (kIsWeb) {
    return (cacheWidth: null, cacheHeight: null);
  }
  final dpr = View.maybeOf(context)?.devicePixelRatio ??
      MediaQuery.maybeDevicePixelRatioOf(context) ??
      1.0;
  // Map markers are transformed with the camera; a little extra headroom avoids
  // soft edges after scale.
  const supersample = 1.35;
  final cw = math.max(
    1,
    math.min(8192, (layoutWidth * dpr * supersample).round()),
  );
  final ch = math.max(
    1,
    math.min(8192, (layoutHeight * dpr * supersample).round()),
  );
  return (cacheWidth: cw, cacheHeight: ch);
}
