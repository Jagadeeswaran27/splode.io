import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:client/data/services/bot_history_service.dart';
import 'package:client/data/services/game_persistence_service.dart';
import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/presentation/game/providers/game_provider.dart';

class _NoopBotHistoryManager extends BotHistoryManager {
  final List<
    ({
      String difficulty,
      String result,
      bool isRanked,
      int? rows,
      int? cols,
      int turnCount,
      List<BotMatchMove> moves,
    })
  > recorded = [];

  _NoopBotHistoryManager(super.ref);

  @override
  Future<int> recordMatch(
    String difficulty,
    String result, {
    bool isRanked = false,
    int? rows,
    int? cols,
    int turnCount = 0,
    List<BotMatchMove> moves = const [],
  }) async {
    recorded.add((
      difficulty: difficulty,
      result: result,
      isRanked: isRanked,
      rows: rows,
      cols: cols,
      turnCount: turnCount,
      moves: moves,
    ));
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

      container.read(matchConfigProvider.notifier).set(config);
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
      expect(botManager.recorded.first.rows, 6);
      expect(botManager.recorded.first.cols, 4);
      expect(botManager.recorded.first.moves, hasLength(1));

      // Wait longer than the bot's 600ms thinking delay + isolate execution.
      await Future<void>.delayed(const Duration(milliseconds: 900));

      // Bot must NOT have played a move or resurrected the saved game.
      expect(container.read(gameStateProvider).turnCount, 1);
      expect(await persistence.loadSavedGame(), isNull);
    },
  );

  test('ranked bot turn deadline expires into a -5 BP timeout loss', () async {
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
          colorValue: 0xFF8B5CF6,
          isAi: true,
          aiDifficulty: AiDifficulty.hard,
        ),
      ],
    );

    container.read(matchConfigProvider.notifier).set(config);
    final notifier = container.read(gameStateProvider.notifier);
    notifier.initialize(config);

    // Ranked human turn gets a ~30s wall-clock deadline.
    final deadline = container.read(rankedTurnDeadlineProvider);
    expect(deadline, isNotNull);
    expect(
      deadline!.difference(DateTime.now()).inSeconds,
      inInclusiveRange(28, rankedBotTurnSeconds),
    );

    // Simulate returning from background after the deadline passed.
    container
        .read(rankedTurnDeadlineProvider.notifier)
        .set(DateTime.now().subtract(const Duration(seconds: 1)));
    notifier.checkRankedTurnTimeout();

    final ended = container.read(gameStateProvider);
    expect(ended.isGameOver, isTrue);
    expect(ended.winner, 'p2');
    expect(container.read(bpChangeProvider), -5);
    expect(container.read(rankedTurnDeadlineProvider), isNull);
    expect(botManager.recorded, hasLength(1));
    expect(botManager.recorded.first.result, 'loss');
    expect(botManager.recorded.first.isRanked, isTrue);
    expect(await persistence.loadSavedGame(), isNull);
  });

  test('casual bot matches do not start a ranked turn timer', () {
    final container = ProviderContainer(
      overrides: [
        gamePersistenceServiceProvider.overrideWithValue(
          GamePersistenceService(),
        ),
      ],
    );
    addTearDown(container.dispose);

    const config = MatchConfig(
      rows: 6,
      cols: 4,
      isRanked: false,
      players: [
        PlayerConfig(id: 'p1', name: 'Player 1', colorValue: 0xFFD4A44C),
        PlayerConfig(
          id: 'p2',
          name: 'Greedy Bot',
          colorValue: 0xFF14B8A6,
          isAi: true,
          aiDifficulty: AiDifficulty.medium,
        ),
      ],
    );

    container.read(matchConfigProvider.notifier).set(config);
    container.read(gameStateProvider.notifier).initialize(config);

    expect(container.read(rankedTurnDeadlineProvider), isNull);
  });

  test(
    'winning move holds back isGameOver until after post-wave settle delay',
    () async {
      final container = ProviderContainer(
        overrides: [
          gamePersistenceServiceProvider.overrideWithValue(
            GamePersistenceService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      const config = MatchConfig(
        rows: 3,
        cols: 3,
        players: [
          PlayerConfig(id: 'p1', name: 'Player 1', colorValue: 0xFFD4A44C),
          PlayerConfig(id: 'p2', name: 'Player 2', colorValue: 0xFFF5F0E8),
        ],
      );

      var state = GameEngine.createInitialState(3, 3, ['p1', 'p2']).copyWith(
        turnCount: 4,
        currentPlayerIndex: 0,
      );
      final board = state.cloneBoard();
      board[0][0] = const Cell(ownerId: 'p1', orbCount: 1);
      board[0][1] = const Cell(ownerId: 'p2', orbCount: 1);
      state = state.copyWith(board: board);

      container.read(matchConfigProvider.notifier).set(config);
      final notifier = container.read(gameStateProvider.notifier);
      notifier.state = state;

      final emissions = <(int elapsedMs, bool isGameOver, int p2Orbs)>[];
      final sw = Stopwatch()..start();
      container.listen<GameState>(gameStateProvider, (_, next) {
        int p2Orbs = 0;
        for (final row in next.board) {
          for (final cell in row) {
            if (cell.ownerId == 'p2') p2Orbs += cell.orbCount;
          }
        }
        emissions.add((sw.elapsedMilliseconds, next.isGameOver, p2Orbs));
      });

      final moved = await notifier.processMove(0, 0);
      expect(moved, isTrue);

      final firstSettledWin = emissions.firstWhere((e) => e.$3 == 0);
      expect(firstSettledWin.$2, isFalse);

      final gameOverEmission = emissions.firstWhere((e) => e.$2);
      expect(
        gameOverEmission.$1 - firstSettledWin.$1,
        greaterThanOrEqualTo(550),
      );
      expect(container.read(gameStateProvider).winner, 'p1');
    },
  );
}
