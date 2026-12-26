import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:client/data/services/game_persistence_service.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/presentation/game/providers/game_provider.dart';

class _NoopBotHistoryManager extends BotHistoryManager {
  final List<({String difficulty, String result, bool isRanked})> recorded = [];

  _NoopBotHistoryManager(super.ref);

  @override
  Future<int> recordMatch(
    String difficulty,
    String result, {
    bool isRanked = false,
  }) async {
    recorded.add((difficulty: difficulty, result: result, isRanked: isRanked));
    return isRanked ? -5 : 0;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'quitGame cancels in-flight bot turn so abandoned match is not re-saved',
    () async {
      late _NoopBotHistoryManager botManager;
      final persistence = GamePersistenceService();

      final container = ProviderContainer(
        overrides: [
          gamePersistenceServiceProvider.overrideWithValue(persistence),
          botHistoryManagerProvider.overrideWith((ref) {
            botManager = _NoopBotHistoryManager(ref);
            return botManager;
          }),
        ],
      );
      addTearDown(container.dispose);

      const config = MatchConfig(
        rows: 6,
        cols: 4,
        isRanked: true,
        players: [
          PlayerConfig(id: 'p1', name: 'Player 1', colorValue: 0xFFD4A44C),
          PlayerConfig(
            id: 'p2',
            name: 'Tactician Bot',
            colorValue: 0xFFF5F0E8,
            isAi: true,
            aiDifficulty: AiDifficulty.hard,
          ),
        ],
      );

      container.read(matchConfigProvider.notifier).state = config;
      final notifier = container.read(gameStateProvider.notifier);
      notifier.initialize(config);

      // Player makes move 1; bot thinking timer (600ms) + isolate starts right after.
      final moved = await notifier.processMove(0, 0);
      expect(moved, isTrue);
      expect(container.read(gameStateProvider).turnCount, 1);

      // Quit immediately while the bot is still thinking.
      notifier.quitGame();
      expect(botManager.recorded, hasLength(1));
      expect(botManager.recorded.first.result, 'loss');
      expect(botManager.recorded.first.isRanked, isTrue);

      // Wait longer than the bot's 600ms thinking delay + isolate execution.
      await Future<void>.delayed(const Duration(milliseconds: 900));

      // Bot must NOT have played a move or resurrected the saved game.
      expect(container.read(gameStateProvider).turnCount, 1);
      expect(await persistence.loadSavedGame(), isNull);
    },
  );
}
