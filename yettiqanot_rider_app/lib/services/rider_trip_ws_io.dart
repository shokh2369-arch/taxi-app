import 'dart:async';

import 'package:web_socket_channel/io.dart';

import '../config/api_config.dart';

/// Live trip events on the shared hub (`GET /ws?trip_id=...`).
///
/// Uses `Authorization: Bearer <access_token>` like the HTTP client.
class RiderTripWs {
  RiderTripWs._(this._channel);

  final IOWebSocketChannel _channel;

  Stream<String> get messages =>
      _channel.stream.map((e) => e is String ? e : '$e');

  Future<void> close() async {
    await _channel.sink.close();
  }

  static RiderTripWs? connect({
    required String tripId,
    required String accessToken,
  }) {
    final uri = ApiConfig.tripWebSocketUri(tripId);
    if (uri == null) return null;
    final channel = IOWebSocketChannel.connect(
      uri,
      headers: <String, dynamic>{
        'Authorization': 'Bearer $accessToken',
      },
    );
    return RiderTripWs._(channel);
  }
}
