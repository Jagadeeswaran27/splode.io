import 'package:intl/intl.dart';

/// Formats a friend's last-seen timestamp using explicit phrasing
/// (e.g. `Last seen just now`, `Last seen 5m ago`, `Last seen yesterday`,
/// `Last seen Dec 27`).
String formatLastSeen(DateTime lastSeen, {DateTime? now}) {
  final current = (now ?? DateTime.now()).toLocal();
  final local = lastSeen.toLocal();
  final diff = current.difference(local);

  if (diff.isNegative || diff.inSeconds < 60) {
    return 'Last seen just now';
  }
  if (diff.inMinutes < 60) {
    return 'Last seen ${diff.inMinutes}m ago';
  }

  final todayStart = DateTime(current.year, current.month, current.day);
  final seenDayStart = DateTime(local.year, local.month, local.day);
  final dayDiff = todayStart.difference(seenDayStart).inDays;

  if (diff.inHours < 24 && dayDiff <= 0) {
    return 'Last seen ${diff.inHours}h ago';
  }
  if (dayDiff == 1) {
    return 'Last seen yesterday';
  }
  if (dayDiff < 7) {
    return 'Last seen ${dayDiff}d ago';
  }
  if (local.year == current.year) {
    return 'Last seen ${DateFormat('MMM d').format(local)}';
  }
  return 'Last seen ${DateFormat('MMM d, y').format(local)}';
}
