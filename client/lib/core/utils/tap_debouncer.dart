/// Prevents accidental double-taps from pushing the same route twice.
class TapDebouncer {
  final Duration cooldown;
  DateTime? _lastAllowedAt;

  TapDebouncer({this.cooldown = const Duration(milliseconds: 500)});

  /// Returns `true` if the action should execute, or `false` if still inside
  /// the debounce [cooldown] window.
  bool allow() {
    final now = DateTime.now();
    if (_lastAllowedAt != null && now.difference(_lastAllowedAt!) < cooldown) {
      return false;
    }
    _lastAllowedAt = now;
    return true;
  }
}
