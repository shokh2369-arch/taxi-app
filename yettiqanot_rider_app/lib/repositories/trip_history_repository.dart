import 'dart:async';

import '../services/rider_api_service.dart';

/// Loads paginated trip history from `GET /v1/rider/trips` (Bearer).
class TripHistoryRepository {
  TripHistoryRepository(
    this._api, {
    this.pageSize = 20,
  });

  final RiderApiService _api;
  final int pageSize;

  final List<RiderTripHistoryItem> _items = [];
  String? _nextCursor;

  final StreamController<List<RiderTripHistoryItem>> _controller =
      StreamController<List<RiderTripHistoryItem>>.broadcast();

  /// Latest rows (newest first). Emits after [refresh] / [loadMore].
  Stream<List<RiderTripHistoryItem>> watchHistory() => _controller.stream;

  bool get hasNextPage =>
      _nextCursor != null && _nextCursor!.trim().isNotEmpty;

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(List<RiderTripHistoryItem>.unmodifiable(_items));
    }
  }

  /// Replaces the list with the first page.
  Future<void> refresh() async {
    final page = await _api.fetchTripHistoryPage(
      limit: pageSize,
      cursor: null,
    );
    _items
      ..clear()
      ..addAll(page.items);
    _nextCursor = page.nextCursor;
    _sortNewestFirst();
    _emit();
  }

  /// Appends the next page when [hasNextPage] is true.
  Future<void> loadMore() async {
    final c = _nextCursor?.trim();
    if (c == null || c.isEmpty) return;

    final page = await _api.fetchTripHistoryPage(
      limit: pageSize,
      cursor: c,
    );
    for (final item in page.items) {
      if (!_items.any((e) => e.id == item.id)) {
        _items.add(item);
      }
    }
    _nextCursor = page.nextCursor;
    _sortNewestFirst();
    _emit();
  }

  void _sortNewestFirst() {
    _items.sort((a, b) {
      final ta = a.occurredAt;
      final tb = b.occurredAt;
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return tb.compareTo(ta);
    });
  }

  void dispose() {
    _controller.close();
  }
}
