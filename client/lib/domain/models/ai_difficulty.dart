/// Defines the difficulty levels for the AI opponent.
enum AiDifficulty {
  /// Random/Chaos bot. No lookahead.
  easy,

  /// Greedy bot. Looks 1 move ahead.
  medium,

  /// Tactician bot. Minimax, looks 2 moves ahead.
  hard,

  /// Grandmaster bot. Iterative Deepening with a device-independent node budget.
  expert;

  static const int easyColorValue = 0xFF3B82F6;
  static const int mediumColorValue = 0xFF14B8A6;
  static const int hardColorValue = 0xFF8B5CF6;
  static const int expertColorValue = 0xFFF43F5E;

  /// Canonical ARGB32 accent color used for this bot in VS Bot matches and replays.
  int get colorValue => switch (this) {
    AiDifficulty.easy => easyColorValue,
    AiDifficulty.medium => mediumColorValue,
    AiDifficulty.hard => hardColorValue,
    AiDifficulty.expert => expertColorValue,
  };
}
