import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map_mbtiles/flutter_map_mbtiles.dart';
import 'package:path_provider/path_provider.dart';

/// Ships [uzbekistan.mbtiles] inside the APK and copies it to app storage on first run.
abstract final class UzbekistanOfflineMapStore {
  static const String assetPath = 'assets/maps/uzbekistan.mbtiles';
  static const String fileName = 'uzbekistan.mbtiles';

  static String? _installedPath;
  static MbTilesTileProvider? _tileProvider;
  static Future<MbTilesTileProvider?>? _installFuture;

  /// Opened MBTiles provider, or null on web / missing asset.
  static MbTilesTileProvider? get tileProvider => _tileProvider;

  static Future<MbTilesTileProvider?> ensureInstalled() {
    if (kIsWeb) return Future.value(null);
    return _installFuture ??= _install();
  }

  static Future<MbTilesTileProvider?> _install() async {
    if (_tileProvider != null) return _tileProvider;

    try {
      final path = await _copyAssetToDisk();
      if (path == null) return null;
      _installedPath = path;
      _tileProvider = MbTilesTileProvider.fromPath(path: path);
      if (kDebugMode) {
        debugPrint('[UzbekistanOfflineMapStore] ready at $_installedPath');
      }
      return _tileProvider;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[UzbekistanOfflineMapStore] install failed: $e');
      }
      return null;
    }
  }

  static Future<String?> _copyAssetToDisk() async {
    if (_installedPath != null) {
      final existing = File(_installedPath!);
      if (await existing.exists() && await existing.length() > 0) {
        return _installedPath;
      }
    }

    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (bytes.isEmpty) return null;

    final dir = await getApplicationSupportDirectory();
    final mapsDir = Directory('${dir.path}/maps');
    if (!await mapsDir.exists()) {
      await mapsDir.create(recursive: true);
    }
    final out = File('${mapsDir.path}/$fileName');
    if (!await out.exists() || await out.length() != bytes.length) {
      await out.writeAsBytes(bytes, flush: true);
    }
    return out.path;
  }
}
