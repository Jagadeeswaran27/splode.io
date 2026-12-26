/// Canonical board dimension presets shared across VS Bot, Pass & Play,
/// and Online Multiplayer modes.
enum GridSizeOption {
  small(6, 4, '6×4', '2 max', 2, 'COMPACT'),
  medium(9, 6, '9×6', '4 max', 4, 'STANDARD'),
  large(12, 8, '12×8', '4 max', 4, 'ARENA');

  final int rows;
  final int cols;
  final String label;
  final String subtitle;
  final int maxPlayers;
  final String tag;

  const GridSizeOption(
    this.rows,
    this.cols,
    this.label,
    this.subtitle,
    this.maxPlayers,
    this.tag,
  );
}
