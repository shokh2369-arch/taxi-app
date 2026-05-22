import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';

import '../services/uzbekistan_offline_map_store.dart';

/// Warms map subsystems before the first [FlutterMap] paints.
class MapTileCache {
  MapTileCache._();

  static Future<void> warmUp() async {
    if (kIsWeb) return;
    try {
      BuiltInMapCachingProvider.getOrCreateInstance(
        overrideFreshAge: const Duration(days: 14),
      );
    } catch (_) {
      // Network cache is best-effort.
    }
    await UzbekistanOfflineMapStore.ensureInstalled();
  }
}
