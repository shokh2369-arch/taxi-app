import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/retry.dart';

import '../services/uzbekistan_offline_map_store.dart';
import 'map_options_config.dart';
import 'map_premium_theme.dart' show MapPremiumDefaults, MapPremiumTheme;
import 'uzbekistan_hybrid_tile_provider.dart';

/// Letterboxing behind map tiles — always light so the basemap stays readable in dark app theme.
Color mapFlutterBackground(BuildContext context) =>
    MapPremiumTheme.mapCanvasBackground;

/// Shared HTTP client for all map screens. [NetworkTileProvider.dispose] is a
/// no-op so [TileLayer] teardown never closes this client (that caused blank maps).
final http.Client kAppOsmTileHttpClient = RetryClient(http.Client());

/// One process-wide provider; [abortObsoleteRequests] is false so startup GPS /
/// recenter animations do not cancel every in-flight tile.
final NetworkTileProvider kAppOsmTileProvider = _AppOsmTileProvider();

class _AppOsmTileProvider extends NetworkTileProvider {
  _AppOsmTileProvider()
      : super(
          httpClient: kAppOsmTileHttpClient,
          abortObsoleteRequests: false,
          headers: const {
            'User-Agent':
                'YettiQanotRider/1.0 (uz.yettiqanot.rider; contact: support@yettiqanot.uz)',
          },
        );

  @override
  Future<void> dispose() async {}
}

/// Basemap: white Carto Positron online; bundled MBTiles only when offline / no network tile.
class AppOsmTileLayer extends StatefulWidget {
  const AppOsmTileLayer({
    super.key,
    this.keepBuffer = 4,
    this.panBuffer = 1,
    this.forceDark = false,
  });

  final int keepBuffer;
  final int panBuffer;
  final bool forceDark;

  static const String osmUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const String cartoLightUrlTemplate =
      'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png';

  static const String cartoDarkUrlTemplate =
      'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png';

  static const List<String> cartoSubdomains = ['a', 'b', 'c', 'd'];

  /// White minimal taxi-style map (Carto Positron).
  static String primaryUrlTemplate({bool forceDark = false}) =>
      forceDark ? cartoDarkUrlTemplate : cartoLightUrlTemplate;

  static String fallbackUrlTemplate({bool forceDark = false}) =>
      forceDark ? osmUrlTemplate : osmUrlTemplate;

  @override
  State<AppOsmTileLayer> createState() => _AppOsmTileLayerState();
}

class _AppOsmTileLayerState extends State<AppOsmTileLayer> {
  final StreamController<void> _resetTiles = StreamController<void>.broadcast();
  TileProvider? _tileProvider;

  @override
  void initState() {
    super.initState();
    unawaited(_initProvider());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _resetTiles.add(null);
    });
  }

  Future<void> _initProvider() async {
    if (kIsWeb) {
      _setProvider(kAppOsmTileProvider);
      return;
    }

    final offline = await UzbekistanOfflineMapStore.ensureInstalled();
    if (!mounted) return;

    // White Carto tiles from network; offline MBTiles (OSM-colored) only as backup.
    if (offline != null) {
      _setProvider(
        UzbekistanHybridTileProvider(offline: offline, preferOnline: true),
      );
    } else {
      _setProvider(kAppOsmTileProvider);
    }
  }

  void _setProvider(TileProvider provider) {
    if (!mounted) return;
    setState(() => _tileProvider = provider);
    _resetTiles.add(null);
  }

  @override
  void dispose() {
    unawaited(_resetTiles.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = _tileProvider ?? kAppOsmTileProvider;
    return TileLayer(
      key: ValueKey(
        _tileProvider is UzbekistanHybridTileProvider
            ? 'app_hybrid_tile_layer'
            : 'app_network_tile_layer',
      ),
      reset: _resetTiles.stream,
      urlTemplate: AppOsmTileLayer.primaryUrlTemplate(forceDark: widget.forceDark),
      fallbackUrl:
          AppOsmTileLayer.fallbackUrlTemplate(forceDark: widget.forceDark),
      subdomains: AppOsmTileLayer.cartoSubdomains,
      userAgentPackageName: 'uz.yettiqanot.rider',
      tileProvider: provider,
      keepBuffer: widget.keepBuffer,
      panBuffer: widget.panBuffer,
      minZoom: MapPremiumDefaults.minZoom,
      maxZoom: MapPremiumDefaults.maxZoom,
      maxNativeZoom: 19,
      retinaMode: false,
      tileDisplay: const TileDisplay.instantaneous(),
      tileUpdateTransformer: kAppMapTileUpdateTransformer,
    );
  }
}

/// @deprecated Use [mapFlutterBackground].
const Color kOsmFlutterMapBackgroundColor = MapPremiumTheme.mapCanvasBackground;
