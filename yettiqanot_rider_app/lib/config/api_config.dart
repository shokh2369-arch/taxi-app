/// Backend **HTTPS origin only**, no trailing slash. All JSON over HTTPS.
///
/// Set at build/run time (replace with your API host):
/// `flutter run --dart-define=YETTIQANOT_API_BASE=https://api.example.com`
///
/// Native rider flows use **`/v1/rider/*`** (Bearer). Do **not** call
/// `GET /legal/active` from this app (that path expects Telegram `init_data`).
class ApiConfig {
  static String get baseUrl {
    const raw = String.fromEnvironment(
      'YETTIQANOT_API_BASE',
      defaultValue: 'https://taxi-2r2j.onrender.com',
    );
    final u = raw.trim();
    if (u.isEmpty) return '';
    return u.endsWith('/') ? u.substring(0, u.length - 1) : u;
  }

  static bool get isConfigured => baseUrl.isNotEmpty && Uri.tryParse(baseUrl) != null;

  /// When native `POST /v1/rider/requests` is not deployed, the app sends riders
  /// here to complete ordering like the Telegram bot.
  static String get riderTelegramBotUrl {
    const raw = String.fromEnvironment(
      'YETTIQANOT_RIDER_TELEGRAM_BOT',
      defaultValue: 'https://t.me/YettiQanot_taxibot',
    );
    final u = raw.trim();
    if (u.isEmpty) return 'https://t.me/YettiQanot_taxibot';
    return u;
  }

  /// WebSocket origin (`wss://` / `ws://`) derived from [baseUrl].
  static String get wsBaseUrl {
    final b = baseUrl;
    if (b.isEmpty) return '';
    if (b.startsWith('https://')) return 'wss://${b.substring(8)}';
    if (b.startsWith('http://')) return 'ws://${b.substring(7)}';
    return '';
  }

  /// `GET /ws?trip_id=...` for trip hub.
  ///
  /// Native (IO) clients usually authenticate with `Authorization: Bearer` on
  /// the WebSocket handshake. **Browsers cannot set that header**, so for web
  /// builds pass [accessToken] and the server should accept `access_token`
  /// (or implement an equivalent query param) on `GET /ws`.
  static Uri? tripWebSocketUri(
    String tripId, {
    String? accessToken,
  }) {
    final root = wsBaseUrl;
    if (root.isEmpty) return null;
    final qp = <String, String>{'trip_id': tripId};
    final t = accessToken?.trim();
    if (t != null && t.isNotEmpty) {
      qp['access_token'] = t;
    }
    return Uri.parse('$root/ws').replace(queryParameters: qp);
  }
}

