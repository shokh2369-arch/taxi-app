import 'package:flutter/material.dart';

/// Yandex-style taxi map chrome (light + dark).
abstract final class MapPremiumTheme {
  static const Color accent = Color(0xFFFFD600);
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color mapBackgroundLight = Color(0xFFF5F5F5);
  static const Color mapBackgroundDark = Color(0xFF1C1C1E);

  /// Map canvas / tile letterbox — always light (UI chrome can still be dark).
  static const Color mapCanvasBackground = mapBackgroundLight;
  static const Color cardLight = Colors.white;
  static const Color cardDark = Color(0xFF2C2C2E);
  static const Color userLocationBlue = Color(0xFF2196F3);

  static const double cornerRadius = 12;

  static Color mapBackground(Brightness brightness) =>
      brightness == Brightness.dark ? mapBackgroundDark : mapBackgroundLight;

  /// Use for [FlutterMap] and tiles; ignores app theme so the map never goes black.
  static Color mapBackgroundForMap(Brightness brightness) => mapCanvasBackground;

  static Color cardColor(Brightness brightness) =>
      brightness == Brightness.dark ? cardDark : cardLight;

  static Color primaryText(Brightness brightness) =>
      brightness == Brightness.dark ? Colors.white : textPrimary;

  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.10),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ];

  static BoxDecoration cardDecoration({
    required Brightness brightness,
    double radius = cornerRadius,
  }) =>
      BoxDecoration(
        color: cardColor(brightness),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: cardShadow,
      );
}

/// Shared map camera defaults (street-level pickup / trip).
abstract final class MapPremiumDefaults {
  static const double initialZoom = 15;
  static const double minZoom = 5;
  static const double maxZoom = 18;
}
