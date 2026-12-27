import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/ai_difficulty.dart';

/// Display metadata for each VS Bot difficulty card.
class AiDifficultyData {
  final String label;
  final String botName;
  final String subtitle;
  final Color color;
  final int dangerLevel;

  const AiDifficultyData({
    required this.label,
    required this.botName,
    required this.subtitle,
    required this.color,
    required this.dangerLevel,
  });
}

const Map<AiDifficulty, AiDifficultyData> kAiDifficulties = {
  AiDifficulty.easy: AiDifficultyData(
    label: 'EASY',
    botName: 'Chaos Bot',
    subtitle: 'Plays randomly.\nHighly unpredictable.',
    color: Color(AiDifficulty.easyColorValue),
    dangerLevel: 1,
  ),
  AiDifficulty.medium: AiDifficultyData(
    label: 'MEDIUM',
    botName: 'Greedy Bot',
    subtitle: 'Looks 1 move ahead.\nPrioritizes immediate gain.',
    color: Color(AiDifficulty.mediumColorValue),
    dangerLevel: 2,
  ),
  AiDifficulty.hard: AiDifficultyData(
    label: 'HARD',
    botName: 'Tactician Bot',
    subtitle: 'Thinks 3 moves ahead.\nExploits tactical weaknesses.',
    color: Color(AiDifficulty.hardColorValue),
    dangerLevel: 3,
  ),
  AiDifficulty.expert: AiDifficultyData(
    label: 'EXPERT',
    botName: 'Grandmaster Bot',
    subtitle: 'Evaluates thousands of futures.\nUtterly unforgiving.',
    color: Color(AiDifficulty.expertColorValue),
    dangerLevel: 4,
  ),
};
