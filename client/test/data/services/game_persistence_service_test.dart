import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:client/data/services/game_persistence_service.dart';
import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/match_config.dart';

MatchConfig _config() => const MatchConfig(
  rows: 6,
  cols: 4,
  isRanked: true,
  players: [
    PlayerConfig(id: 'p1', name: 'Hero', colorValue: 0xFFD4A44C),
    PlayerConfig(
      id: 'p2',
      name: 'Bot',
      colorValue: 0xFFF5F0E8,
      isAi: true,
      aiDifficulty: AiDifficulty.hard,
    ),
  ],
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('GamePersistenceService', () {
    test('saves and loads an in-progress game accurately', () async {
      final service = GamePersistenceService();
      final config = _config();
      final initial = GameEngine.createInitialState(6, 4, ['p1', 'p2']);
      final moved = GameEngine.processMove(initial, 0, 0, 'p1').last;

      await service.saveGame(moved, config);
      final loaded = await service.loadSavedGame();

      expect(loaded, isNotNull);
      expect(loaded!.state.turnCount, 1);
      expect(loaded.state.board[0][0].ownerId, 'p1');
      expect(loaded.state.board[0][0].orbCount, 1);
      expect(loaded.config.isRanked, isTrue);
      expect(loaded.config.players[1].aiDifficulty, AiDifficulty.hard);
    });

    test('clears saved game when saving a finished state', () async {
      final service = GamePersistenceService();
      final config = _config();
      final initial = GameEngine.createInitialState(6, 4, ['p1', 'p2']);

      await service.saveGame(initial, config);
      expect(await service.loadSavedGame(), isNotNull);

      final finished = initial.copyWith(isGameOver: true, winner: () => 'p1');
      await service.saveGame(finished, config);
      expect(await service.loadSavedGame(), isNull);
    });

    test('recovers cleanly from corrupted stored JSON', () async {
      SharedPreferences.setMockInitialValues({
        'splode_saved_game_state': '{not valid json',
        'splode_saved_match_config': '{}',
      });
      final service = GamePersistenceService();

      expect(await service.loadSavedGame(), isNull);
    });
  });
}
