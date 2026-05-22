import 'dart:async';

/// Web build: no IO WebSocket with custom headers; use HTTP polling only.
class RiderTripWs {
  RiderTripWs._();

  Stream<String> get messages => const Stream<String>.empty();

  Future<void> close() async {}

  static RiderTripWs? connect({
    required String tripId,
    required String accessToken,
  }) =>
      null;
}
