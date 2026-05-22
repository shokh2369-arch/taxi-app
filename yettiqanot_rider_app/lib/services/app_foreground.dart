import 'package:flutter/foundation.dart';

/// Tracks whether the app is currently in the foreground.
///
/// This is used to suppress OS notifications while the user is actively using
/// the app, but still allow them when the app is backgrounded.
class AppForeground {
  AppForeground._();

  static final ValueNotifier<bool> isForeground = ValueNotifier<bool>(true);

  static void set(bool value) {
    if (isForeground.value == value) return;
    isForeground.value = value;
  }
}

