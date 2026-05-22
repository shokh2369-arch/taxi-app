import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'map_premium_theme.dart';

/// Small, unobtrusive map data attribution (Carto / OSM).
class MinimalMapAttribution extends StatelessWidget {
  const MinimalMapAttribution({super.key});

  Future<void> _openCarto() async {
    final uri = Uri.parse('https://carto.com/attributions');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 6),
          child: GestureDetector(
            onTap: _openCarto,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: MapPremiumTheme.cardColor(brightness)
                    .withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '© CARTO © OSM',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 0.2,
                  color: MapPremiumTheme.primaryText(brightness)
                      .withValues(alpha: 0.45),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
