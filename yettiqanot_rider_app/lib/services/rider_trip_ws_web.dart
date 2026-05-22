import 'dart:async';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/api_config.dart';

/// Web / HTML build: browser WebSocket cannot send custom headers, so the URL
/// includes `access_token` (see [ApiConfig.tripWebSocketUri]). The backend must
/// accept the same token via query as it does via `Authorization` on native.
class RiderTripWs {
  RiderTripWs._(this._channel);

  final WebSocketChannel _channel;

  Stream<String> get messages =>
      _channel.stream.map((e) => e is String ? e : '$e');

  Future<void> close() async {
    await _channel.sink.close();
  }

  static RiderTripWs? connect({
    required String tripId,
    required String accessToken,
  }) {
    final uri = ApiConfig.tripWebSocketUri(
      tripId,
      accessToken: accessToken,
    );
    if (uri == null) return null;
    try {
      final channel = WebSocketChannel.connect(uri);
      return RiderTripWs._(channel);
    } catch (_) {
      return null;
    }
  }
}
