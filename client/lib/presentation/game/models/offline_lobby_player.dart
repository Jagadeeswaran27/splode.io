import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/ai_difficulty.dart';

/// Shared palette for local Pass & Play players.
const List<Color> kPlayerColors = [
  Color(0xFFD4A44C), // Amber
  Color(0xFFF5F0E8), // Cream
  Color(0xFF14B8A6), // Teal
  Color(0xFFF43F5E), // Rose
];

/// Maximum number of AI bots allowed in a single Pass & Play session.
const int kMaxPassAndPlayBots = 1;

/// AI difficulties available inside Pass & Play (casual party balance).
const List<AiDifficulty> kPassAndPlayBotDifficulties = [
  AiDifficulty.easy,
  AiDifficulty.medium,
];

/// Available board sizes for Pass & Play setup.
enum GridSizeOption {
  small(6, 4, '6×4', '2 max', 2),
  medium(9, 6, '9×6', '4 max', 4),
  large(12, 8, '12×8', '4 max', 4);

  final int rows;
  final int cols;
  final String label;
  final String subtitle;
  final int maxPlayers;

  const GridSizeOption(
    this.rows,
    this.cols,
    this.label,
    this.subtitle,
    this.maxPlayers,
  );
}

/// Mutable seat state managed by `OfflineMatchSetupScreen`.
class OfflineLobbySeat {
  final TextEditingController nameController;
  Color color;
  bool isAi;
  AiDifficulty aiDifficulty;

  OfflineLobbySeat({
    required this.nameController,
    required this.color,
    this.isAi = false,
    this.aiDifficulty = AiDifficulty.easy,
  });

  void dispose() => nameController.dispose();
}
