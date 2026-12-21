/// Game mode for online matchmaking queues.
enum OnlineMode {
  ranked(
    apiValue: 'ranked',
    label: 'RANKED',
    subtitle: '± BP Rating Stakes',
  ),
  casual(
    apiValue: 'casual',
    label: 'CASUAL',
    subtitle: 'Unrated • No BP Loss',
  );

  final String apiValue;
  final String label;
  final String subtitle;

  const OnlineMode({
    required this.apiValue,
    required this.label,
    required this.subtitle,
  });
}

/// Turn clock options matching the Go backend matchmaking pools.
enum OnlineTimeControl {
  blitz(seconds: 15, label: '15s', tag: 'BLITZ'),
  rapid(seconds: 30, label: '30s', tag: 'RAPID'),
  classic(seconds: 60, label: '60s', tag: 'CLASSIC');

  final int seconds;
  final String label;
  final String tag;

  const OnlineTimeControl({
    required this.seconds,
    required this.label,
    required this.tag,
  });
}

/// Board dimension options matching the Go backend matchmaking pools.
enum OnlineGridOption {
  small(rows: 6, cols: 4, label: '6×4', tag: 'COMPACT'),
  medium(rows: 9, cols: 6, label: '9×6', tag: 'STANDARD'),
  large(rows: 12, cols: 8, label: '12×8', tag: 'ARENA');

  final int rows;
  final int cols;
  final String label;
  final String tag;

  const OnlineGridOption({
    required this.rows,
    required this.cols,
    required this.label,
    required this.tag,
  });
}

/// Mirrors the Go matchmaker's expanding BP search window schedule.
String searchWindowLabel(int elapsedSeconds) {
  if (elapsedSeconds < 5) return '±100 BP';
  if (elapsedSeconds < 10) return '±200 BP';
  if (elapsedSeconds < 20) return '±350 BP';
  if (elapsedSeconds < 30) return '±500 BP';
  return 'ANY BP';
}

/// Formats elapsed search seconds as `m:ss`.
String formatElapsed(int elapsedSeconds) {
  final minutes = elapsedSeconds ~/ 60;
  final seconds = (elapsedSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
