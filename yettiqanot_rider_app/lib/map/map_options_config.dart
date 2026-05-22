import 'package:flutter_map/flutter_map.dart';

/// Shared [FlutterMap] interaction tuning (less inertia / rotation).
///
/// flutter_map has no `slideOnBoundaries`; disabling [InteractiveFlag.flingAnimation]
/// avoids post-pan glide similar to Leaflet `slideOnBoundaries: false`.
const InteractionOptions kAppMapInteractionOptions = InteractionOptions(
  flags: InteractiveFlag.all &
      ~InteractiveFlag.rotate &
      ~InteractiveFlag.flingAnimation,
);

/// Tile updates for [TileLayer.tileUpdateTransformer].
///
/// **Do not use [TileUpdateTransformers.debounce] here:** while the camera is
/// moving (programmatic tween, fling, or rapid GPS recenter), debounce can
/// reset its timer every frame so **no tiles load** until movement fully stops,
/// which looks like a blank gray map.
///
/// [TileUpdateTransformers.ignoreTapEvents] matches flutter_map defaults and
/// keeps tiles loading reliably during animations.
final TileUpdateTransformer kAppMapTileUpdateTransformer =
    TileUpdateTransformers.ignoreTapEvents;
