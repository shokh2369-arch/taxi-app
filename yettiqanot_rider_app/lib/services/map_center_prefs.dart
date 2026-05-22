import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the last map center so the pickup screen can open on the right area
/// before GPS finishes.
class MapCenterPrefs {
  MapCenterPrefs._();

  static const _latKey = 'map_last_center_lat';
  static const _lngKey = 'map_last_center_lng';

  static Future<LatLng?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble(_latKey);
    final lng = prefs.getDouble(_lngKey);
    if (lat == null || lng == null) return null;
    if (!lat.isFinite || !lng.isFinite) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    return LatLng(lat, lng);
  }

  static Future<void> write(LatLng center) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_latKey, center.latitude);
    await prefs.setDouble(_lngKey, center.longitude);
  }
}
