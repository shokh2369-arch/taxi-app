import 'package:flutter/material.dart';

import 'screens/mock_driver_map_demo_screen.dart';

/// Minimal entrypoint for the live-map demo (mock driver fixes every 2s).
///
/// ```bash
/// flutter run -t lib/main_mock_driver_map.dart -d chrome
/// ```
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: MockDriverMapDemoScreen(),
    ),
  );
}
