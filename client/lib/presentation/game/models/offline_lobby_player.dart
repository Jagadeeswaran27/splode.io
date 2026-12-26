import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/ai_difficulty.dart';
export 'package:client/domain/models/grid_size_option.dart';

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
