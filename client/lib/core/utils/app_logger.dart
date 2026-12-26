import 'package:flutter/foundation.dart';

/// Lightweight centralized logger for debug diagnostics.
///
/// Prints only in debug/profile builds via [debugPrint]. Swap the body with
/// Crashlytics/Sentry forwarding when error reporting is added.
class AppLogger {
  const AppLogger._();

  static void warn(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!kDebugMode) return;
    final suffix = error != null ? ' | $error' : '';
    debugPrint('[$tag] WARN: $message$suffix');
    if (stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }

  static void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!kDebugMode) return;
    final suffix = error != null ? ' | $error' : '';
    debugPrint('[$tag] ERROR: $message$suffix');
    if (stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }
}
