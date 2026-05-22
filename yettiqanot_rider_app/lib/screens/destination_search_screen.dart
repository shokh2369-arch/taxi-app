import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../l10n/app_localizations.dart';
import '../models/search_result.dart';
import '../services/place_search_service.dart';

/// Pickup + destination text search; returns [PickedPlace] on selection.
class PickedPlace {
  const PickedPlace({required this.latLng, required this.address});

  final LatLng latLng;
  final String address;
}

class DestinationSearchScreen extends StatefulWidget {
  const DestinationSearchScreen({
    super.key,
    required this.pickupAddress,
    required this.pickupLatLng,
    this.onOpenMapPicker,
  });

  final String pickupAddress;
  final LatLng pickupLatLng;

  /// Opens map picker for the "To" field; should return [PickedPlace] or null.
  final Future<PickedPlace?> Function(BuildContext context, LatLng? initial)?
      onOpenMapPicker;

  @override
  State<DestinationSearchScreen> createState() =>
      _DestinationSearchScreenState();
}

class _DestinationSearchScreenState extends State<DestinationSearchScreen> {
  final PlaceSearchService _searchService = PlaceSearchService();
  late final TextEditingController _pickup = TextEditingController(
    text: widget.pickupAddress,
  );
  final _to = TextEditingController();
  LatLng? _toLatLng;

  Timer? _debounce;
  List<SearchResult> _results = [];
  bool _searching = false;
  bool _searchCompleted = false;

  @override
  void initState() {
    super.initState();
    _to.addListener(_onToTextChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _to.removeListener(_onToTextChanged);
    _pickup.dispose();
    _to.dispose();
    super.dispose();
  }

  void _onToTextChanged() {
    final q = _to.text.trim();
    _debounce?.cancel();
    if (q.length < 2) {
      setState(() {
        _results = [];
        _searching = false;
        _searchCompleted = false;
      });
      return;
    }
    setState(() {
      _searching = true;
      _searchCompleted = false;
    });
    _debounce = Timer(const Duration(milliseconds: 500), () {
      unawaited(_runSearch(q));
    });
  }

  Future<void> _runSearch(String query) async {
    final locale = Localizations.localeOf(context);
    final lang = locale.countryCode == null
        ? '${locale.languageCode},ru'
        : '${locale.languageCode}-${locale.countryCode},${locale.languageCode},ru';

    try {
      final hits = await _searchService.searchPlaces(
        query,
        acceptLanguage: lang,
      );
      if (!mounted) return;
      if (_to.text.trim() != query) return;
      setState(() {
        _results = hits;
        _searching = false;
        _searchCompleted = true;
      });
    } catch (_) {
      if (!mounted) return;
      if (_to.text.trim() != query) return;
      setState(() {
        _results = [];
        _searching = false;
        _searchCompleted = true;
      });
    }
  }

  void _selectResult(SearchResult hit) {
    _toLatLng = LatLng(hit.lat, hit.lng);
    Navigator.of(context).pop(
      PickedPlace(latLng: _toLatLng!, address: hit.displayName),
    );
  }

  Future<void> _openMapPicker() async {
    final open = widget.onOpenMapPicker;
    if (open == null) return;
    final result = await open(context, _toLatLng ?? widget.pickupLatLng);
    if (result == null || !mounted) return;
    setState(() {
      _toLatLng = result.latLng;
      _to.text = result.address;
    });
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final query = _to.text.trim();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      children: [
                        _SearchRow(
                          controller: _pickup,
                          dotColor: const Color(0xFFFFD400),
                          hintText: l10n.t('pickupLocation'),
                          trailingText: l10n.t('map'),
                          readOnly: true,
                          onTrailingTap: () {},
                        ),
                        const SizedBox(height: 10),
                        _SearchRow(
                          controller: _to,
                          dotColor: Colors.red,
                          hintText: l10n.t('to'),
                          trailingText: l10n.t('map'),
                          autofocus: true,
                          onTrailingTap: _openMapPicker,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildResultsBody(l10n, theme, query)),
          ],
        ),
      ),
    );
  }

  Widget _buildResultsBody(
    AppLocalizations l10n,
    ThemeData theme,
    String query,
  ) {
    if (_searching) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (query.length < 2) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            l10n.t('placeSearchTypeHint'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.hintColor,
            ),
          ),
        ),
      );
    }

    if (_searchCompleted && _results.isEmpty) {
      return Center(
        child: Text(
          l10n.t('addressNotFound'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.hintColor,
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final hit = _results[index];
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          elevation: 0,
          shadowColor: Colors.black26,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _selectResult(hit),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.place_outlined,
                      color: theme.colorScheme.primary.withValues(alpha: 0.85),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hit.shortName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF1A1A1A),
                            ),
                          ),
                          if (hit.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              hit.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.hintColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SearchRow extends StatelessWidget {
  const _SearchRow({
    required this.controller,
    required this.dotColor,
    required this.hintText,
    required this.trailingText,
    required this.onTrailingTap,
    this.autofocus = false,
    this.readOnly = false,
  });

  final TextEditingController controller;
  final Color dotColor;
  final String hintText;
  final String trailingText;
  final VoidCallback onTrailingTap;
  final bool autofocus;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: autofocus,
              readOnly: readOnly,
              style: const TextStyle(color: Color(0xFF1A1A1A)),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: hintText,
                hintStyle: TextStyle(color: theme.hintColor),
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: onTrailingTap,
            icon: const Icon(Icons.place_outlined, size: 18),
            label: Text(trailingText),
          ),
        ],
      ),
    );
  }
}
