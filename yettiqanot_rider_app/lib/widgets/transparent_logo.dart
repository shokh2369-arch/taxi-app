import 'package:flutter/material.dart';

/// App logo with a true alpha channel (no white plate behind the artwork).
class TransparentAppLogo extends StatelessWidget {
  const TransparentAppLogo({
    super.key,
    this.height = 88,
  });

  static const String assetPath = 'assets/images/yettiqanot_logo.png';

  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
  }
}
