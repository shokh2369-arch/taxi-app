import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Fraction of total [size] reserved for the pin stem under the marker body
/// (tuned to match the taller stem on [pickup_custom.png] / custom location).
const double kPickupDefaultStickHeightFraction = 0.24;

/// Stem width as a fraction of the body side length.
///
/// Sized so the rendered stem matches the **4 logical-px** stick used under
/// the custom-location pin in `_pickupMapCenterPin` (`main.dart`): at the
/// pickup-screen default scale of 1.35, body = 36 * 1.35 * (1 - 0.24) ≈ 36.94,
/// and 36.94 * 0.108 ≈ 4 px.
const double kPickupDefaultStickWidthFractionOfBody = 0.108;

/// [pickup_default.png] (original art) for locate / recenter buttons; falls back
/// to [PickupDefaultMarkerIcon] if loading fails (e.g. web asset 404).
class PickupDefaultAssetIcon extends StatelessWidget {
  const PickupDefaultAssetIcon({super.key, required this.size});

  static const String assetPath = 'assets/images/markers/pickup_default.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    final bodyH = size * (1 - kPickupDefaultStickHeightFraction);
    final stickW = bodyH * kPickupDefaultStickWidthFractionOfBody;
    final overlap = size * 0.015;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: bodyH,
            child: Image.asset(
              assetPath,
              fit: BoxFit.contain,
              filterQuality: kIsWeb ? FilterQuality.medium : FilterQuality.high,
              isAntiAlias: true,
              gaplessPlayback: !kIsWeb,
              errorBuilder: (context, error, stackTrace) =>
                  PickupDefaultMarkerIcon(size: size, includeStick: false),
            ),
          ),
          Positioned(
            left: size / 2 - stickW / 2,
            top: bodyH - overlap,
            width: stickW,
            height: size * kPickupDefaultStickHeightFraction + overlap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF000000),
                borderRadius: BorderRadius.circular(stickW * 0.35),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Vector equivalent of [assets/images/markers/pickup_default.png]: yellow rounded
/// square, white border, black GPS-style crosshair, plus stem under the body
/// (custom-location style). Avoids web asset 404 / empty bundle issues.
///
/// When [includeStick] is false, only the square body is drawn in the full
/// [size] (for stacking with a separate stem, e.g. [PickupDefaultAssetIcon]
/// error fallback).
class PickupDefaultMarkerIcon extends StatelessWidget {
  const PickupDefaultMarkerIcon({
    super.key,
    required this.size,
    this.includeStick = true,
  });

  final double size;

  /// When false, draws only the crosshair tile (no pin stem).
  final bool includeStick;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _PickupDefaultMarkerPainter(includeStick: includeStick),
    );
  }
}

class _PickupDefaultMarkerPainter extends CustomPainter {
  _PickupDefaultMarkerPainter({required this.includeStick});

  final bool includeStick;

  static const Color _yellow = Color(0xFFFFE926);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stickH = includeStick ? s * kPickupDefaultStickHeightFraction : 0.0;
    final bodyS = s - stickH;
    final left = (s - bodyS) / 2;
    final rect = Rect.fromLTWH(left, 0, bodyS, bodyS);

    final borderW = bodyS * 0.12;
    final rOuter = bodyS * 0.22;
    final outer = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rOuter),
    );
    final innerRect = rect.deflate(borderW);
    final rInner = (rOuter - borderW).clamp(0.0, rOuter);
    final inner = RRect.fromRectAndRadius(
      innerRect,
      Radius.circular(rInner),
    );

    canvas.drawRRect(outer, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawRRect(inner, Paint()..color = _yellow);

    final c = rect.center;
    final dotR = bodyS * 0.052;
    canvas.drawCircle(c, dotR, Paint()..color = const Color(0xFF000000));

    final ringMidR = bodyS * 0.138;
    final ringStroke = bodyS * 0.038;
    canvas.drawCircle(
      c,
      ringMidR,
      Paint()
        ..color = const Color(0xFF000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringStroke
        ..isAntiAlias = true,
    );

    final tickLen = bodyS * 0.09;
    final tickThick = bodyS * 0.065;
    final gap = bodyS * 0.022;
    final dist = ringMidR + ringStroke / 2 + gap + tickLen / 2;
    final tickRadius = Radius.circular(tickThick * 0.22);

    void tick(Offset center) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center,
            width: tickThick,
            height: tickLen,
          ),
          tickRadius,
        ),
        Paint()..color = const Color(0xFF000000),
      );
    }

    tick(Offset(c.dx, c.dy - dist));
    tick(Offset(c.dx, c.dy + dist));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(c.dx - dist, c.dy),
          width: tickLen,
          height: tickThick,
        ),
        tickRadius,
      ),
      Paint()..color = const Color(0xFF000000),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(c.dx + dist, c.dy),
          width: tickLen,
          height: tickThick,
        ),
        tickRadius,
      ),
      Paint()..color = const Color(0xFF000000),
    );

    if (includeStick) {
      final stickW = bodyS * kPickupDefaultStickWidthFractionOfBody;
      final overlap = bodyS * 0.02;
      final stickTop = bodyS - overlap;
      final stickBottom = s;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(s / 2, (stickTop + stickBottom) / 2),
            width: stickW,
            height: stickBottom - stickTop,
          ),
          Radius.circular(stickW * 0.35),
        ),
        Paint()..color = const Color(0xFF000000)..isAntiAlias = true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PickupDefaultMarkerPainter oldDelegate) =>
      oldDelegate.includeStick != includeStick;
}
