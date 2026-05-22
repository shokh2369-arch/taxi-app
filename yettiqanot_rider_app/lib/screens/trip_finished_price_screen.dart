import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../l10n/trip_status_display_label.dart';
import '../services/in_app_notification_store.dart';
import '../services/rider_api_service.dart';
import '../services/trip_local_notifications.dart';
import '../services/app_foreground.dart';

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

/// Shown when a live trip reaches [FINISHED] — highlights the final fare.
class TripFinishedPriceScreen extends StatefulWidget {
  const TripFinishedPriceScreen({
    super.key,
    required this.riderApi,
    required this.tripId,
    required this.inAppNotificationStore,
    this.initialSnapshot,
  });

  final RiderApiService riderApi;
  final String tripId;
  final InAppNotificationStore inAppNotificationStore;
  final RiderTripSnapshot? initialSnapshot;

  @override
  State<TripFinishedPriceScreen> createState() => _TripFinishedPriceScreenState();
}

class _TripFinishedPriceScreenState extends State<TripFinishedPriceScreen> {
  RiderTripSnapshot? _snapshot;
  bool _loading = true;
  String? _error;
  Timer? _farePollTimer;
  bool _announcedTripFinishedFare = false;

  @override
  void initState() {
    super.initState();
    _snapshot = widget.initialSnapshot;
    if (_snapshot != null) {
      _loading = false;
      final snap = _snapshot!;
      if (snap.fareEstimate != null) {
        // Localizations are not available during initState.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeNotifyFare(snap);
        });
      }
      if (snap.fareEstimate == null) {
        _startFarePolling();
      }
    } else {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _farePollTimer?.cancel();
    _farePollTimer = null;
    super.dispose();
  }

  void _startFarePolling() {
    _farePollTimer?.cancel();
    var tries = 0;
    _farePollTimer = Timer.periodic(const Duration(seconds: 2), (t) {
      tries++;
      if (!mounted || tries > 15 || _snapshot?.fareEstimate != null) {
        t.cancel();
        _farePollTimer = null;
        return;
      }
      unawaited(_load(silent: true));
    });
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final snap = await widget.riderApi.getTrip(widget.tripId);
      if (!mounted) return;
      setState(() {
        _snapshot = snap;
        _loading = false;
        _error = null;
      });
      _maybeNotifyFare(snap);
      if (snap.fareEstimate != null) {
        _farePollTimer?.cancel();
        _farePollTimer = null;
      }
    } on RiderApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  void _maybeNotifyFare(RiderTripSnapshot snap) {
    if (_announcedTripFinishedFare) return;
    final fare = snap.fareEstimate;
    if (fare == null) return;
    _announcedTripFinishedFare = true;
    final l10n = AppLocalizations.of(context);
    final body = l10n
        .t('notificationTripFinishedFareBody')
        .replaceAll('{price}', _formatSomInt(fare.round()));
    final showOs = !AppForeground.isForeground.value;
    unawaited(
      TripLocalNotifications.showTripStatusChanged(
        title: l10n.t('statusFinished'),
        body: body,
        persistTo: widget.inAppNotificationStore,
        tripId: widget.tripId,
        showSystemNotification: showOs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('tripFinishedPriceTitle')),
        automaticallyImplyLeading: false,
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
                : _buildContent(l10n, theme),
      ),
    );
  }

  Widget _buildContent(AppLocalizations l10n, ThemeData theme) {
    final snap = _snapshot;
    final fare = snap?.fareEstimate;
    final fareText = fare == null
        ? '—'
        : '${_formatSomInt(fare.round())} so‘m';

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle,
                    color: Colors.green,
                    size: 44,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  tripStatusDisplayLabel(l10n, snap?.status ?? 'FINISHED'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.t('tripFinishedPriceSubtitle'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.hintColor,
                  ),
                ),
                const SizedBox(height: 32),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Text(
                        l10n.t('fare'),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.hintColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (fare == null && _farePollTimer != null)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else
                        Text(
                          fareText,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(l10n.t('done')),
            ),
          ),
        ),
      ],
    );
  }
}
