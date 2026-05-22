import 'package:flutter/material.dart';

import 'map/map_markers_anchor_example_screen.dart';

/// Entrypoint for the marker size/anchor smoke test.
///
/// ```bash
/// flutter run -t lib/main_map_markers_example.dart -d chrome
/// ```
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: MapMarkersAnchorExampleScreen(),
    ),
  );
}
