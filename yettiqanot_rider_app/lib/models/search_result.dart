/// Forward-geocoding hit from Nominatim (or compatible APIs).
class SearchResult {
  const SearchResult({
    required this.displayName,
    required this.lat,
    required this.lng,
    required this.shortName,
    this.subtitle = '',
  });

  final String displayName;
  final double lat;
  final double lng;

  /// Street / POI line (bold in the list).
  final String shortName;

  /// City, district, etc. (grey subtitle).
  final String subtitle;

  factory SearchResult.fromNominatim(Map<String, dynamic> json) {
    final display = (json['display_name'] as String?)?.trim() ?? '';
    final lat = double.tryParse('${json['lat']}') ?? 0;
    final lng = double.tryParse('${json['lon']}') ?? 0;

    var shortName = display;
    var subtitle = '';

    final address = json['address'];
    if (address is Map<String, dynamic>) {
      shortName = _shortFromAddress(address) ?? _firstSegment(display);
      subtitle = _subtitleFromAddress(address, display, shortName);
    } else {
      shortName = _firstSegment(display);
      final idx = display.indexOf(',');
      if (idx != -1) {
        subtitle = display.substring(idx + 1).trim();
      }
    }

    if (subtitle.isEmpty) {
      final idx = display.indexOf(',');
      if (idx != -1) subtitle = display.substring(idx + 1).trim();
    }

    return SearchResult(
      displayName: display.isEmpty ? shortName : display,
      lat: lat,
      lng: lng,
      shortName: shortName.isEmpty ? display : shortName,
      subtitle: subtitle,
    );
  }

  static String _firstSegment(String display) {
    final idx = display.indexOf(',');
    return idx == -1 ? display.trim() : display.substring(0, idx).trim();
  }

  static String? _shortFromAddress(Map<String, dynamic> a) {
    String? pick(String k) {
      final v = a[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
      return null;
    }

    final road = pick('road') ??
        pick('pedestrian') ??
        pick('footway') ??
        pick('path');
    final house = pick('house_number');
    if (road != null) {
      return house == null ? road : '$road, $house';
    }

    final poi = pick('amenity') ?? pick('shop') ?? pick('tourism');
    if (poi != null) return poi;

    final name = pick('name');
    if (name != null) return name;

    return pick('neighbourhood') ??
        pick('suburb') ??
        pick('quarter') ??
        pick('city_district');
  }

  static String _subtitleFromAddress(
    Map<String, dynamic> a,
    String display,
    String shortName,
  ) {
    String? pick(String k) {
      final v = a[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
      return null;
    }

    final parts = <String>[];
    final hood = pick('neighbourhood') ?? pick('suburb') ?? pick('quarter');
    final city = pick('city') ?? pick('town') ?? pick('village');
    final state = pick('state') ?? pick('region');

    if (hood != null && hood != shortName) parts.add(hood);
    if (city != null && city != shortName && !parts.contains(city)) {
      parts.add(city);
    }
    if (state != null && !parts.contains(state)) parts.add(state);

    if (parts.isNotEmpty) return parts.join(', ');

    final idx = display.indexOf(',');
    if (idx == -1) return '';
    return display.substring(idx + 1).trim();
  }
}
