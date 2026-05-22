import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/reverse_geocoding_service.dart';
import '../services/rider_api_service.dart';

String _formatSomInt(int value) {
  final s = value.abs().toString();
  final out = StringBuffer();
  var count = 0;
  for (var i = s.length - 1; i >= 0; i--) {
    if (count > 0 && count % 3 == 0) out.write(' ');
    out.write(s[i]);
    count++;
  }
  return out.toString().split('').reversed.join();
}

String? _addressFromDynamic(dynamic node) {
  if (node == null) return null;
  if (node is String) {
    final t = node.trim();
    return t.isEmpty ? null : t;
  }
  if (node is Map) {
    final map = Map<String, dynamic>.from(node);
    for (final k in const [
      'name',
      'address',
      'formatted_address',
      'formattedAddress',
      'label',
      'title',
      'display_name',
      'displayName',
    ]) {
      final v = map[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
  }
  return null;
}

bool _oneLineContainsOther(String a, String b) {
  final al = a.toLowerCase().trim();
  final bl = b.toLowerCase().trim();
  if (al.isEmpty || bl.isEmpty) return false;
  return bl.contains(al) || al.contains(bl);
}

/// Builds "place · street" when the API exposes both a POI/label and an address.
String? _composedPlaceLine(dynamic geoNode) {
  if (geoNode == null) return null;
  if (geoNode is String) {
    final t = geoNode.trim();
    return t.isEmpty ? null : t;
  }
  if (geoNode is! Map) return null;
  final m = Map<String, dynamic>.from(geoNode);

  String? pick(Iterable<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  final place = pick(const [
    'place_name',
    'placeName',
    'poi_name',
    'poiName',
    'establishment',
    'building_name',
    'buildingName',
  ]);
  final labelName = pick(const ['name', 'label', 'title']);
  final venue = place ?? labelName;

  final street = pick(const [
    'address',
    'formatted_address',
    'formattedAddress',
    'street',
    'road',
  ]);

  if (venue != null && street != null) {
    if (_oneLineContainsOther(venue, street)) {
      return street.length >= venue.length ? street : venue;
    }
    return '$venue · $street';
  }
  return venue ?? street ?? _addressFromDynamic(geoNode);
}

String? _stringField(Map<String, dynamic>? raw, List<String> keys) {
  if (raw == null) return null;
  for (final k in keys) {
    final v = raw[k];
    if (v is String && v.trim().isNotEmpty) return v.trim();
  }
  return null;
}

String _tripDetailStatusLabel(AppLocalizations l10n, String raw) {
  final s = raw.toUpperCase().trim();
  if (s.isEmpty) return l10n.t('statusUnknown');
  if (s == 'FINISHED' || s == 'DONE' || s == 'COMPLETED') {
    return l10n.t('statusFinished');
  }
  if (s.contains('CANCEL')) {
    return l10n.t('statusCancelled');
  }
  if (s == 'STARTED' || s == 'IN_PROGRESS') {
    return l10n.t('statusInProgress');
  }
  if (s == 'ARRIVED') return l10n.t('statusArrived');
  if (s == 'WAITING') return l10n.t('statusOnTheWay');
  return l10n.t('statusUnknown');
}

/// Read-only trip detail from `GET /trip/:id` (no live map / WebSocket).
class TripHistoryDetailScreen extends StatefulWidget {
  const TripHistoryDetailScreen({
    super.key,
    required this.riderApi,
    required this.tripId,
  });

  final RiderApiService riderApi;
  final String tripId;

  @override
  State<TripHistoryDetailScreen> createState() =>
      _TripHistoryDetailScreenState();
}

class _TripHistoryDetailScreenState extends State<TripHistoryDetailScreen> {
  final ReverseGeocodingService _reverseGeocoding = ReverseGeocodingService(
    enableLogs: kDebugMode,
  );

  RiderTripSnapshot? _snapshot;
  bool _loading = true;
  String? _error;
  String? _pickupLine;
  String? _dropLine;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<String?> _resolvePlaceLine({
    required Map<String, dynamic>? raw,
    required dynamic geoNode,
    required List<String> topLevelNameKeys,
    required double? lat,
    required double? lng,
    required String? acceptLanguage,
  }) async {
    var line = _composedPlaceLine(geoNode);
    final named = _stringField(raw, topLevelNameKeys);
    if (named != null && line != null) {
      if (!_oneLineContainsOther(named, line)) {
        line = '$named · $line';
      }
    } else {
      line ??= named;
    }
    if (line != null) return line;

    if (lat == null || lng == null) return null;

    try {
      final place = await _reverseGeocoding.reverseGeocode(
        LatLng(lat, lng),
        acceptLanguage: acceptLanguage,
        requestTimeout: const Duration(seconds: 10),
      );
      final t = place.trim();
      if (t.isEmpty || t == 'Unknown area') return null;
      return t;
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _pickupLine = null;
      _dropLine = null;
    });
    try {
      final s = await widget.riderApi.getTrip(widget.tripId);
      if (!mounted) return;

      final raw = s.raw;
      final acceptLanguage = Localizations.localeOf(context).toLanguageTag();

      final pickup = await _resolvePlaceLine(
        raw: raw,
        geoNode: raw?['pickup'],
        topLevelNameKeys: const [
          'pickup_name',
          'pickupName',
          'pickup_address',
          'pickupAddress',
        ],
        lat: s.pickupLat,
        lng: s.pickupLng,
        acceptLanguage: acceptLanguage,
      );
      if (!mounted) return;

      final dropNode =
          raw?['drop'] ?? raw?['destination'] ?? raw?['dropoff'];
      final drop = await _resolvePlaceLine(
        raw: raw,
        geoNode: dropNode,
        topLevelNameKeys: const [
          'drop_place_name',
          'dropPlaceName',
          'destination_place_name',
          'destinationPlaceName',
          'drop_name',
          'dropName',
          'destination_name',
          'destinationName',
          'drop_address',
          'dropAddress',
        ],
        lat: s.dropLat,
        lng: s.dropLng,
        acceptLanguage: acceptLanguage,
      );
      if (!mounted) return;

      setState(() {
        _snapshot = s;
        _pickupLine = pickup;
        _dropLine = drop;
        _loading = false;
        _error = null;
      });
    } on RiderApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _snapshot = null;
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _snapshot = null;
        _loading = false;
        _error = AppLocalizations.of(context).t('tripHistoryDetailError');
      });
    }
  }

  Future<void> _callDriver(String? phone) async {
    final p = phone?.trim();
    if (p == null || p.isEmpty) return;
    final uri = Uri.parse('tel:${p.replaceAll(' ', '')}');
    try {
      await launchUrl(uri);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('tripHistoryDetail')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge,
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _load,
                            child: Text(l10n.t('retry')),
                          ),
                        ],
                      ),
                    ),
                  )
                : _buildBody(l10n, theme),
      ),
    );
  }

  Widget _buildBody(
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final s = _snapshot!;
    final fare = s.fareEstimate;
    final fareText = fare == null
        ? '—'
        : '${_formatSomInt(fare.round())} so‘m';

    final children = <Widget>[
      Text(
        _tripDetailStatusLabel(l10n, s.status),
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 20),
    ];

    if (_pickupLine != null && _pickupLine!.isNotEmpty) {
      children.add(_section(theme, l10n.t('pickupShort'), _pickupLine!));
      children.add(const SizedBox(height: 12));
    }
    if (_dropLine != null && _dropLine!.isNotEmpty) {
      children.add(_section(theme, l10n.t('destinationShort'), _dropLine!));
      children.add(const SizedBox(height: 12));
    }

    children.add(_section(theme, l10n.t('fare'), fareText));

    final driverName = s.driverName?.trim();
    final hasDriverName = driverName != null && driverName.isNotEmpty;
    final hasDriverPhone =
        s.driverPhone != null && s.driverPhone!.trim().isNotEmpty;
    final hasCarInfo = s.carDescription != null;
    final hasPlate =
        s.driverCarPlate != null && s.driverCarPlate!.trim().isNotEmpty;
    final showDriverSection =
        hasDriverName || hasDriverPhone || hasCarInfo || hasPlate;

    if (showDriverSection) {
      children.add(const SizedBox(height: 20));
      children.add(
        Text(
          l10n.t('driver'),
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.hintColor,
          ),
        ),
      );
      if (hasDriverName) {
        children.add(const SizedBox(height: 6));
        children.add(
          Text(
            driverName,
            style: theme.textTheme.titleMedium,
          ),
        );
      } else {
        children.add(const SizedBox(height: 6));
      }
      if (hasDriverPhone) {
        children.add(const SizedBox(height: 8));
        children.add(
          FilledButton.tonalIcon(
            onPressed: () => _callDriver(s.driverPhone),
            icon: const Icon(Icons.call_outlined),
            label: Text(l10n.t('callDriver')),
          ),
        );
      }
      if (hasCarInfo) {
        children.add(const SizedBox(height: 8));
        children.add(
          Text(
            '${l10n.t('car')}: ${s.carDescription}',
            style: theme.textTheme.bodyMedium,
          ),
        );
      }
      if (hasPlate) {
        children.add(const SizedBox(height: 4));
        children.add(
          Text(
            '${l10n.t('plate')}: ${s.driverCarPlate}',
            style: theme.textTheme.bodyMedium,
          ),
        );
      }
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: children,
    );
  }

  Widget _section(ThemeData theme, String label, String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.hintColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}
