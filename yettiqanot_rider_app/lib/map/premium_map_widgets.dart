import 'package:flutter/material.dart';

import 'map_premium_theme.dart';

/// White rounded search / destination bar (Uber / Yandex style).
class PremiumWhereToBar extends StatelessWidget {
  const PremiumWhereToBar({
    super.key,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MapPremiumTheme.cornerRadius),
        child: Ink(
          decoration: MapPremiumTheme.cardDecoration(brightness: brightness),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 48,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: MapPremiumTheme.primaryText(brightness),
                    ),
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

/// Yellow accent circle FAB — my location.
class PremiumMyLocationFab extends StatelessWidget {
  const PremiumMyLocationFab({
    super.key,
    required this.onPressed,
    this.icon = Icons.my_location,
  });

  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MapPremiumTheme.cardLight,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MapPremiumTheme.cornerRadius),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(MapPremiumTheme.cornerRadius),
        child: Ink(
          width: 52,
          height: 52,
          decoration: MapPremiumTheme.cardDecoration(
            brightness: Brightness.light,
          ),
          child: Center(
            child: Icon(
              icon,
              color: MapPremiumTheme.textPrimary,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}

/// Top pickup address card.
class PremiumPickupAddressCard extends StatelessWidget {
  const PremiumPickupAddressCard({
    super.key,
    required this.title,
    required this.line1,
    this.line2 = '',
  });

  final String title;
  final String line1;
  final String line2;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: MapPremiumTheme.cardDecoration(brightness: brightness),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: MapPremiumTheme.primaryText(brightness)
                  .withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            line1,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: MapPremiumTheme.primaryText(brightness),
            ),
          ),
          if (line2.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              line2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: MapPremiumTheme.primaryText(brightness)
                    .withValues(alpha: 0.55),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Wraps ride quote / order UI with rounded top sheet styling.
class PremiumRideBottomSheet extends StatelessWidget {
  const PremiumRideBottomSheet({
    super.key,
    required this.child,
    this.topRadius = 20,
  });

  final Widget child;
  final double topRadius;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Container(
      decoration: BoxDecoration(
        color: MapPremiumTheme.cardColor(brightness),
        borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Profile / settings chip (top-right).
class PremiumMapIconButton extends StatelessWidget {
  const PremiumMapIconButton({
    super.key,
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MapPremiumTheme.cornerRadius),
        child: Ink(
          width: 48,
          height: 48,
          decoration: MapPremiumTheme.cardDecoration(brightness: brightness),
          child: Icon(
            icon,
            color: MapPremiumTheme.primaryText(brightness),
          ),
        ),
      ),
    );
  }
}

/// Yellow square action (e.g. chevron / taxi confirm).
class PremiumYellowIconButton extends StatelessWidget {
  const PremiumYellowIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 48,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MapPremiumTheme.accent,
      borderRadius: BorderRadius.circular(MapPremiumTheme.cornerRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MapPremiumTheme.cornerRadius),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: MapPremiumTheme.textPrimary),
        ),
      ),
    );
  }
}
