import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_mbtiles/flutter_map_mbtiles.dart';

import 'app_osm_tile_layer.dart';

/// White Carto online first; offline MBTiles when network tile is unavailable.
class UzbekistanHybridTileProvider extends TileProvider {
  UzbekistanHybridTileProvider({
    required MbTilesTileProvider offline,
    NetworkTileProvider? online,
    this.preferOnline = true,
  })  : _offline = offline,
        _online = online ?? kAppOsmTileProvider;

  /// When true, uses Carto (white) network tiles; offline fills gaps only offline.
  final bool preferOnline;

  final MbTilesTileProvider _offline;
  final NetworkTileProvider _online;

  @override
  bool get supportsCancelLoading => _online.supportsCancelLoading;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    if (preferOnline) {
      return _online.getImage(coordinates, options);
    }
    if (_hasOfflineTile(coordinates)) {
      return _offline.getImage(coordinates, options);
    }
    return _online.getImage(coordinates, options);
  }

  @override
  ImageProvider getImageWithCancelLoadingSupport(
    TileCoordinates coordinates,
    TileLayer options,
    Future<void> cancelLoading,
  ) {
    if (preferOnline) {
      return _online.getImageWithCancelLoadingSupport(
        coordinates,
        options,
        cancelLoading,
      );
    }
    if (_hasOfflineTile(coordinates)) {
      return _offline.getImage(coordinates, options);
    }
    return _online.getImageWithCancelLoadingSupport(
      coordinates,
      options,
      cancelLoading,
    );
  }

  bool _hasOfflineTile(TileCoordinates coordinates) {
    final z = coordinates.z;
    final tmsY = ((1 << z) - 1) - coordinates.y;
    final bytes = _offline.mbtiles.getTile(
      z: z,
      x: coordinates.x,
      y: tmsY,
    );
    return bytes != null && bytes.isNotEmpty;
  }

  @override
  void dispose() {
    // MBTiles DB lifetime is managed by [UzbekistanOfflineMapStore].
    super.dispose();
  }
}
