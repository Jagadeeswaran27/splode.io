import 'package:flutter/services.dart';

/// Centralized haptic feedback helper gated by the user's Settings toggle.
abstract final class SplodeHaptics {
  static bool enabled = true;

  static Future<void> lightImpact() {
    if (!enabled) return Future.value();
    return HapticFeedback.lightImpact();
  }

  static Future<void> selectionClick() {
    if (!enabled) return Future.value();
    return HapticFeedback.selectionClick();
  }
}
