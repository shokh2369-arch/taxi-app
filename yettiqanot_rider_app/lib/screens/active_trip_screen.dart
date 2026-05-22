import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../driver_location/driver_location_repository.dart';
import '../driver_location/smoothed_driver_tracker.dart';
import '../l10n/app_localizations.dart';
import '../l10n/trip_status_display_label.dart';
import '../map/live_trip_map_view.dart';
import '../map/minimal_map_attribution.dart';
import '../map/premium_map_widgets.dart';
import '../map/trip_camera_helper.dart';
import '../models/driver_location.dart';
import '../services/in_app_notification_store.dart';
import 'trip_finished_price_screen.dart';
import '../services/app_foreground.dart';
import '../services/rider_api_service.dart';
import '../services/rider_trip_ws.dart';
import '../services/trip_local_notifications.dart';
import '../widgets/press_scale.dart';

/// In-progress trip: live map, status, driver, and cancel.
/// Polls `GET /trip/:id` and WebSocket for updates; on [FINISHED] navigates
/// to [TripFinishedPriceScreen].
class ActiveTripScreen extends StatefulWidget {
  const ActiveTripScreen({
    super.key,
    required this.riderApi,
    required this.tripId,
    required this.inAppNotificationStore,
  });

  final RiderApiService riderApi;
  final String tripId;
  final InAppNotificationStore inAppNotificationStore;

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen>
    with SingleTickerProviderStateMixin {
  RiderTripWs? _ws;
  StreamSubscription<String>? _wsSub;
  Timer? _pollTimer;
  Timer? _refreshDebounce;
  bool _refreshBusy = false;
  DateTime? _lastRefreshAt;

  late final MapController _mapController;
  late final SmoothedDriverTracker _driverTracker;
  late final DebouncedTripCamera _debouncedCamera;
  bool _followDriver = true;

  RiderTripSnapshot? _snapshot;
  bool _initialLoading = true;
  String? _error;
  bool _cancelBusy = false;

  /// Becomes true once the app has been backgrounded at least once while
  /// this screen is mounted. Used to still fire a single OS notification
  /// on resume for status changes that happened while backgrounded.
  bool _wasBackgroundedSinceLastNotify = false;

  /// True after we have shown the "Driver found" celebration banner once
  /// for this trip (so it doesn't fire repeatedly on each refresh).
  bool _announcedDriverFound = false;

  bool _navigatedToFinished = false;

  DateTime? _lastDriverIngestAt;
  DriverLocation? _pendingDriverIngest;
  Timer? _pendingDriverIngestTimer;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _driverTracker = SmoothedDriverTracker(vsync: this);
    _debouncedCamera = DebouncedTripCamera();
    _driverTracker.addListener(_scheduleCameraFit);
    AppForeground.isForeground.addListener(_onAppForegroundChanged);
    _bootstrap();
  }

  LatLng? _pickupFromSnapshot(RiderTripSnapshot? snap) {
    if (snap == null || !snap.hasPickup) return null;
    return LatLng(snap.pickupLat!, snap.pickupLng!);
  }

  void _ingestDriverFromSnapshot(RiderTripSnapshot snap) {
    if (!snap.hasDriverLocation) return;
    _ingestDriverLocation(
      DriverLocation(
        latLng: LatLng(snap.driverLat!, snap.driverLng!),
        headingDeg: snap.driverHeading,
      ),
    );
  }

  /// At most one driver fix per second (WS/poll can burst faster).
  void _ingestDriverLocation(DriverLocation fix) {
    final now = DateTime.now();
    final last = _lastDriverIngestAt;
    if (last != null && now.difference(last) < const Duration(seconds: 1)) {
      _pendingDriverIngest = fix;
      _pendingDriverIngestTimer ??= Timer(
        () {
          final wait = const Duration(seconds: 1) - now.difference(last);
          return wait.isNegative ? Duration.zero : wait;
        }(),
        _flushPendingDriverIngest,
      );
      return;
    }
    _lastDriverIngestAt = now;
    _pendingDriverIngest = null;
    _pendingDriverIngestTimer?.cancel();
    _pendingDriverIngestTimer = null;
    _driverTracker.ingest(fix);
  }

  void _flushPendingDriverIngest() {
    _pendingDriverIngestTimer = null;
    if (!mounted) return;
    final pending = _pendingDriverIngest;
    if (pending == null) return;
    _pendingDriverIngest = null;
    _lastDriverIngestAt = DateTime.now();
    _driverTracker.ingest(pending);
  }

  void _scheduleCameraFit() {
    if (!_followDriver) return;
    final pickup = _pickupFromSnapshot(_snapshot);
    if (pickup == null) return;
    _debouncedCamera.scheduleFit(() {
      if (!mounted || !_followDriver) return;
      final pts = <LatLng>[
        pickup,
        if (_driverTracker.displayLatLng != null) _driverTracker.displayLatLng!,
      ];
      fitMapToPoints(
        _mapController,
        points: pts,
        padding: const EdgeInsets.all(40),
      );
    });
  }

  void _onAppForegroundChanged() {
    if (!mounted) return;
    if (!AppForeground.isForeground.value) {
      _wasBackgroundedSinceLastNotify = true;
    }
  }

  Future<void> _bootstrap() async {
    await _refresh();
    if (!mounted) return;
    _connectWs();
    _startFallbackPolling();
  }

  void _connectWs() {
    final token = widget.riderApi.accessToken;
    if (token == null || token.isEmpty) return;
    final ws = RiderTripWs.connect(
      tripId: widget.tripId,
      accessToken: token,
    );
    if (ws == null) return;
    _ws = ws;
    _wsSub = ws.messages.listen(
      _onWsMessage,
      onError: (_) {},
      onDone: () {
        // Server closed; rely on polling and let user retry by reopening.
      },
    );
  }

  void _onWsMessage(String raw) {
    if (raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;

      final ty = decoded['type']?.toString();
      if (ty == 'driver_location') {
        final tid = decoded['trip_id']?.toString() ?? decoded['tripId']?.toString();
        if (tid == null || tid != widget.tripId) return;
        final fix = WebSocketDriverLocationParser.fromJsonString(raw);
        if (fix != null) {
          _ingestDriverLocation(fix);
        }
        _requestRefresh();
        return;
      }

      final inner = decoded['trip'] ?? decoded['data'] ?? decoded;
      if (inner is Map<String, dynamic>) {
        final hasTripFields = inner.containsKey('id') ||
            inner.containsKey('trip_id') ||
            inner.containsKey('status');
        if (hasTripFields) {
          _requestRefresh();
          return;
        }
      }
      if (decoded.containsKey('status') || decoded.containsKey('event')) {
        _requestRefresh();
      }
    } catch (_) {
      // Non-JSON messages are ignored; periodic polling will reconcile.
    }
  }

  void _requestRefresh({bool silent = true}) {
    // Debounce WS-driven refresh storms; polling still ensures <=6s staleness.
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      unawaited(_refresh(silent: silent));
    });
  }

  void _startFallbackPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted) return;
      unawaited(_refresh(silent: true));
    });
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!mounted) return;
    if (_refreshBusy) return;
    final last = _lastRefreshAt;
    if (last != null) {
      final since = DateTime.now().difference(last);
      // Never hit /trip more than ~1x/sec from UI events.
      if (since.inMilliseconds < 900) return;
    }
    _refreshBusy = true;
    _lastRefreshAt = DateTime.now();
    if (!silent) {
      setState(() {
        _error = null;
      });
    }
    try {
      final snap = await widget.riderApi.getTrip(widget.tripId);
      if (!mounted) return;
      final previous = _snapshot;
      final prevStatus = previous?.status.trim().toUpperCase() ?? '';
      final nextStatus = snap.status.trim().toUpperCase();
      if (kDebugMode) {
        final rawDriver = snap.raw?['driver'];
        debugPrint(
          '[ActiveTrip] /trip/${widget.tripId} '
          'status=${snap.status} '
          'driverPresent=${snap.driverPresent} '
          'driverId=${snap.driverId ?? "(null)"} '
          'driverName=${snap.driverName ?? "(null)"} '
          'driverPhone=${snap.driverPhone ?? "(null)"} '
          'hasDriverLocation=${snap.hasDriverLocation} '
          'raw.driverType=${rawDriver == null ? "(null)" : rawDriver.runtimeType}',
        );
        if (rawDriver is Map) {
          debugPrint(
            '[ActiveTrip] raw.driver keys=${rawDriver.keys.toList()}',
          );
        }
      }
      final wasDriverless = !(_snapshot?.isDriverAssigned ?? false);
      setState(() {
        _snapshot = snap;
        _initialLoading = false;
        _error = null;
      });
      _ingestDriverFromSnapshot(snap);
      _scheduleCameraFit();
      final l10n = AppLocalizations.of(context);
      final statusLabel = tripStatusDisplayLabel(l10n, snap.status);
      final statusChanged = previous == null || prevStatus != nextStatus;

      final shouldNotify =
          statusChanged && nextStatus != 'FINISHED';
      final shouldPingOs = previous != null &&
          shouldNotify &&
          (!AppForeground.isForeground.value ||
              _wasBackgroundedSinceLastNotify);
      if (shouldNotify) {
        unawaited(
          TripLocalNotifications.showTripStatusChanged(
            title: l10n.t('tripStatus'),
            body: statusLabel,
            persistTo: widget.inAppNotificationStore,
            tripId: widget.tripId,
            showSystemNotification: shouldPingOs,
          ),
        );
      }
      if (shouldPingOs) {
        _wasBackgroundedSinceLastNotify = false;
      }
      if (snap.isDriverAssigned && wasDriverless && !_announcedDriverFound) {
        _announcedDriverFound = true;
        _showDriverFoundBanner(snap);
      }
      if (snap.isTerminal && !_navigatedToFinished) {
        _navigatedToFinished = true;
        if (nextStatus == 'FINISHED') {
          _openFinishedPrice(snap);
        } else {
          _stopLiveUpdates();
          if (mounted) Navigator.of(context).maybePop();
        }
      }
    } on RiderApiException catch (e) {
      if (!mounted) return;
      if (kDebugMode) {
        debugPrint(
          '[ActiveTrip] refresh failed silent=$silent code=${e.code} '
          'status=${e.statusCode} msg=${e.message}',
        );
      }
      setState(() {
        _initialLoading = false;
        // Background poll/WS refresh must not flash a network banner when we
        // already have trip data — only surface errors when there is nothing
        // to show or the user explicitly pulled to refresh.
        if (!silent || _snapshot == null) {
          _error = e.message;
        }
      });
    } catch (e) {
      if (!mounted) return;
      if (kDebugMode) {
        debugPrint('[ActiveTrip] refresh failed silent=$silent err=$e');
      }
      setState(() {
        _initialLoading = false;
        if (!silent || _snapshot == null) {
          _error = e.toString();
        }
      });
    } finally {
      _refreshBusy = false;
    }
  }

  void _stopLiveUpdates() {
    _pollTimer?.cancel();
    _pollTimer = null;
    unawaited(_wsSub?.cancel());
    _wsSub = null;
    unawaited(_ws?.close());
    _ws = null;
  }

  void _openFinishedPrice(RiderTripSnapshot snap) {
    _stopLiveUpdates();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => TripFinishedPriceScreen(
          riderApi: widget.riderApi,
          tripId: widget.tripId,
          inAppNotificationStore: widget.inAppNotificationStore,
          initialSnapshot: snap,
        ),
      ),
    );
  }

  void _showDriverFoundBanner(RiderTripSnapshot snap) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final name = snap.driverName?.trim();
    final body = (name != null && name.isNotEmpty)
        ? '${l10n.t('driverFoundBody')} ($name)'
        : l10n.t('driverFoundBody');
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.green.shade600,
        duration: const Duration(seconds: 4),
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.t('driverFound'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cancelTrip() async {
    if (_snapshot == null || !_snapshot!.canRiderCancel) return;
    final l10n = AppLocalizations.of(context);
    final snap = _snapshot!;
    final body = snap.isDriverAssigned
        ? l10n.t('cancelTripBodyDriverFound')
        : l10n.t('cancelTripBody');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('cancelTripTitle')),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.t('no')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.t('yes')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    setState(() => _cancelBusy = true);
    try {
      await widget.riderApi.cancelTrip(widget.tripId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.t('tripCancelled'))),
      );
      // Refresh once so we hit the terminal branch.
      await _refresh();
    } on RiderApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _cancelBusy = false);
    }
  }

  Future<void> _callDriver() async {
    final phone = _snapshot?.driverPhone;
    if (phone == null || phone.trim().isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone.trim());
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Best-effort dialer launch; ignore failures.
    }
  }

  @override
  void dispose() {
    _driverTracker.removeListener(_scheduleCameraFit);
    _driverTracker.dispose();
    _debouncedCamera.dispose();
    AppForeground.isForeground.removeListener(_onAppForegroundChanged);
    _pollTimer?.cancel();
    _pollTimer = null;
    _refreshDebounce?.cancel();
    _refreshDebounce = null;
    _pendingDriverIngestTimer?.cancel();
    _pendingDriverIngestTimer = null;
    unawaited(_wsSub?.cancel());
    _wsSub = null;
    final w = _ws;
    _ws = null;
    if (w != null) unawaited(w.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final snap = _snapshot;

    final pickup = _pickupFromSnapshot(snap);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('activeTripTitle')),
      ),
      body: _initialLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: pickup == null
                      ? ColoredBox(
                          color: theme.colorScheme.surfaceContainerLow,
                          child: Center(
                            child: Icon(
                              Icons.map_outlined,
                              size: 48,
                              color: theme.hintColor,
                            ),
                          ),
                        )
                      : Stack(
                          children: [
                            LiveTripMapView(
                              mapController: _mapController,
                              pickup: pickup,
                              driverTracker: _driverTracker,
                              onMapUserGesture: () {
                                if (_followDriver) {
                                  setState(() => _followDriver = false);
                                }
                              },
                            ),
                            const MinimalMapAttribution(),
                            if (!_followDriver)
                              Positioned(
                                right: 12,
                                bottom: 12,
                                child: PremiumMyLocationFab(
                                  onPressed: () {
                                    setState(() => _followDriver = true);
                                    _scheduleCameraFit();
                                  },
                                ),
                              ),
                          ],
                        ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * 0.42,
                      ),
                      child: _ActiveTripSheet(
                        snapshot: snap,
                        error: _error,
                        cancelBusy: _cancelBusy,
                        l10n: l10n,
                        theme: theme,
                        onCall: _callDriver,
                        onCancel: _cancelTrip,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Trip-in-progress card: status, driver, and cancel.
class _ActiveTripSheet extends StatelessWidget {
  const _ActiveTripSheet({
    required this.snapshot,
    required this.error,
    required this.cancelBusy,
    required this.l10n,
    required this.theme,
    required this.onCall,
    required this.onCancel,
  });

  final RiderTripSnapshot? snapshot;
  final String? error;
  final bool cancelBusy;
  final AppLocalizations l10n;
  final ThemeData theme;
  final VoidCallback onCall;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final statusU = (s?.status ?? '').toUpperCase();
    final showDriverCard = (s != null) &&
        (s.isDriverAssigned ||
            statusU == 'WAITING' ||
            statusU == 'ARRIVED' ||
            statusU == 'STARTED');
    final canCancel = (s?.canRiderCancel ?? false) && !(s?.isTerminal ?? false);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatusRow(
                status: s?.status ?? '',
                l10n: l10n,
                theme: theme,
              ),
              const SizedBox(height: 12),
              if (showDriverCard) ...[
                _DriverRow(
                  snapshot: s,
                  l10n: l10n,
                  theme: theme,
                  onCall: onCall,
                ),
              ] else ...[
                _SearchingDriverRow(l10n: l10n, theme: theme),
              ],
              if (error != null) ...[
                const SizedBox(height: 10),
                _SheetError(text: error!, theme: theme),
              ],
              if (canCancel) ...[
                const SizedBox(height: 14),
                SizedBox(
                  height: 50,
                  child: PressScale(
                    enabled: !cancelBusy,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        elevation: 0,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        foregroundColor: theme.colorScheme.error,
                        disabledForegroundColor: theme.colorScheme.error
                            .withValues(alpha: 0.38),
                        disabledBackgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        side: BorderSide(
                          color: theme.colorScheme.error
                              .withValues(alpha: 0.45),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: cancelBusy ? null : onCancel,
                      icon: cancelBusy
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: theme.colorScheme.error,
                              ),
                            )
                          : const Icon(Icons.close),
                      label: Text(l10n.t('cancelTrip')),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.status,
    required this.l10n,
    required this.theme,
  });

  final String status;
  final AppLocalizations l10n;
  final ThemeData theme;

  static (String, IconData, Color) _meta(
    String status,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final label = tripStatusDisplayLabel(l10n, status);
    final s = status.trim().toUpperCase();
    if (s == 'PENDING' || s == 'ASSIGNED') {
      return (label, Icons.search, theme.colorScheme.primary);
    }
    if (s == 'WAITING') {
      return (label, Icons.directions_car, theme.colorScheme.primary);
    }
    if (s == 'ARRIVED') {
      return (label, Icons.location_on, Colors.orange);
    }
    if (s == 'STARTED') {
      return (label, Icons.local_taxi, Colors.green);
    }
    if (s == 'FINISHED') {
      return (label, Icons.check_circle, Colors.green);
    }
    if (s.startsWith('CANCEL')) {
      return (label, Icons.cancel, theme.colorScheme.error);
    }
    return (label, Icons.info_outline, theme.hintColor);
  }

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = _meta(status, l10n, theme);
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('tripStatus'),
                style: theme.textTheme.labelSmall?.copyWith(color: theme.hintColor),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Compact driver row matching the booking sheet style: avatar + name on
/// the left, vehicle/plate underneath, and a circular call button on the
/// right when the driver phone is known.
class _DriverRow extends StatelessWidget {
  const _DriverRow({
    required this.snapshot,
    required this.l10n,
    required this.theme,
    required this.onCall,
  });

  final RiderTripSnapshot snapshot;
  final AppLocalizations l10n;
  final ThemeData theme;
  final VoidCallback onCall;

  static String? _vehicleHeadline(String? car, String? plate) {
    final c = car?.trim();
    final p = plate?.trim();
    if ((c == null || c.isEmpty) && (p == null || p.isEmpty)) return null;
    if (c == null || c.isEmpty) return p!.toUpperCase();
    if (p == null || p.isEmpty) return c;
    return '$c · ${p.toUpperCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final name = snapshot.driverName?.trim();
    final phone = snapshot.driverPhone?.trim();
    final hasName = name != null && name.isNotEmpty;
    final car = snapshot.carDescription;
    final plate = snapshot.driverCarPlate?.trim();
    final vehicleLine = _vehicleHeadline(car, plate);
    // Phone is omitted here — the call button dials [driverPhone] when present.
    final titleText = hasName ? name : (vehicleLine ?? l10n.t('driver'));
    final color = snapshot.driverCarColor?.trim();
    final rating = snapshot.driverRating;
    final photo = snapshot.driverPhotoUrl?.trim();
    final accent = theme.colorScheme.primary;

    final subtitleParts = <String>[];
    if (hasName) {
      if (car != null && car.isNotEmpty) {
        subtitleParts
            .add(color != null && color.isNotEmpty ? '$car · $color' : car);
      }
    } else if (color != null && color.isNotEmpty) {
      subtitleParts.add(color);
    }

    final showPlateChip =
        hasName && plate != null && plate.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: accent.withValues(alpha: 0.18),
            foregroundImage: (photo != null && photo.isNotEmpty)
                ? NetworkImage(photo)
                : null,
            child: Icon(Icons.person, color: accent, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        titleText,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (rating != null) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.star, size: 14, color: Colors.amber),
                      const SizedBox(width: 2),
                      Text(
                        rating.toStringAsFixed(1),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
                if (subtitleParts.isNotEmpty)
                  Text(
                    subtitleParts.join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.hintColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (showPlateChip) ...[
                  const SizedBox(height: 6),
                  _PlateChip(plate: plate, theme: theme),
                ],
              ],
            ),
          ),
          if (phone != null && phone.isNotEmpty) ...[
            const SizedBox(width: 8),
            _CircleIconButton(
              icon: Icons.call,
              onTap: onCall,
              filled: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _PlateChip extends StatelessWidget {
  const _PlateChip({required this.plate, required this.theme});

  final String plate;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Text(
        plate.toUpperCase(),
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _SearchingDriverRow extends StatelessWidget {
  const _SearchingDriverRow({required this.l10n, required this.theme});

  final AppLocalizations l10n;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.t('searchingDriver'),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetError extends StatelessWidget {
  const _SheetError({required this.text, required this.theme});

  final String text;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
    );
  }
}

/// Round, elevated icon button used for the floating back/recenter/call
/// affordances. The yellow `filled` variant matches the booking flow's
/// primary action color.
class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.onTap,
    this.icon,
    this.child,
    this.filled = false,
  }) : assert(
          (icon != null) != (child != null),
          'Provide exactly one of icon or child',
        );

  final IconData? icon;
  final Widget? child;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = filled ? const Color(0xFFFFD400) : theme.colorScheme.surface;
    final fg = filled ? Colors.black : theme.colorScheme.onSurface;
    return Material(
      color: bg,
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: theme.shadowColor,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: child ?? Icon(icon!, color: fg),
          ),
        ),
      ),
    );
  }
}

