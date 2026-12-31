import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/application/ai/ai_isolate_worker.dart';
import 'package:client/data/services/bot_history_service.dart';
import 'package:client/data/services/game_persistence_service.dart';
import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/bot_bp_rules.dart';
import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/fast_board.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';

class MatchConfigNotifier extends Notifier<MatchConfig> {
  @override
  MatchConfig build() => const MatchConfig(
    rows: 9,
    cols: 6,
    players: [
      PlayerConfig(id: 'p1', name: 'Player 1', colorValue: 0xFFD4A44C),
      PlayerConfig(id: 'p2', name: 'Player 2', colorValue: 0xFFF5F0E8),
    ],
  );

  void set(MatchConfig config) => state = config;
}

class BpChangeNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void set(int? value) => state = value;
}

class GameHistoryNotifier extends Notifier<List<GameState>> {
  @override
  List<GameState> build() => const [];

  void set(List<GameState> history) => state = history;
}

const int rankedBotTurnSeconds = 30;

class RankedTurnDeadlineNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void set(DateTime? deadline) => state = deadline;
}

class ViewIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void set(int index) => state = index;
}

final matchConfigProvider =
    NotifierProvider<MatchConfigNotifier, MatchConfig>(MatchConfigNotifier.new);

final bpChangeProvider = NotifierProvider<BpChangeNotifier, int?>(
  BpChangeNotifier.new,
);

final rankedTurnDeadlineProvider =
    NotifierProvider<RankedTurnDeadlineNotifier, DateTime?>(
      RankedTurnDeadlineNotifier.new,
    );

final gameHistoryProvider =
    NotifierProvider<GameHistoryNotifier, List<GameState>>(
      GameHistoryNotifier.new,
    );

final viewIndexProvider = NotifierProvider<ViewIndexNotifier, int>(
  ViewIndexNotifier.new,
);

final viewedGameStateProvider = Provider<GameState>((ref) {
  final history = ref.watch(gameHistoryProvider);
  final viewIndex = ref.watch(viewIndexProvider);
  final liveState = ref.watch(gameStateProvider);

  if (history.isEmpty || viewIndex >= history.length - 1) {
    return liveState;
  }
  return history[viewIndex];
});

final gameStateProvider = NotifierProvider<GameStateNotifier, GameState>(
  GameStateNotifier.new,
);

class GameStateNotifier extends Notifier<GameState> {
  bool _isProcessing = false;
  int _sessionToken = 0;
  Timer? _rankedTurnTimer;

  @override
  GameState build() {
    ref.onDispose(_cancelRankedTurnTimer);
    return GameEngine.createInitialState(9, 6, ['p1', 'p2']);
  }

  void _cancelRankedTurnTimer() {
    _rankedTurnTimer?.cancel();
    _rankedTurnTimer = null;
  }

  void _clearRankedTurnDeadline() {
    _cancelRankedTurnTimer();
    if (ref.mounted) {
      ref.read(rankedTurnDeadlineProvider.notifier).set(null);
    }
  }

  void _startRankedTurnTimerIfNeeded() {
    _cancelRankedTurnTimer();
    if (!ref.mounted || state.isGameOver) {
      if (ref.mounted) {
        ref.read(rankedTurnDeadlineProvider.notifier).set(null);
      }
      return;
    }
    final config = ref.read(matchConfigProvider);
    if (!config.isRanked || config.isTutorial) {
      ref.read(rankedTurnDeadlineProvider.notifier).set(null);
      return;
    }
    final currentPlayerConfig = config.players[state.currentPlayerIndex];
    if (currentPlayerConfig.isAi) {
      ref.read(rankedTurnDeadlineProvider.notifier).set(null);
      return;
    }

    final deadline = DateTime.now().add(
      const Duration(seconds: rankedBotTurnSeconds),
    );
    ref.read(rankedTurnDeadlineProvider.notifier).set(deadline);
    _rankedTurnTimer = Timer(
      const Duration(seconds: rankedBotTurnSeconds),
      checkRankedTurnTimeout,
    );
  }

  /// Forfeits a ranked VS Bot match if the wall-clock 30s turn deadline has passed.
  void checkRankedTurnTimeout() {
    if (!ref.mounted || state.isGameOver || _isProcessing) return;
    final deadline = ref.read(rankedTurnDeadlineProvider);
    if (deadline == null || DateTime.now().isBefore(deadline)) return;

    final config = ref.read(matchConfigProvider);
    if (!config.isRanked || config.isTutorial) {
      _clearRankedTurnDeadline();
      return;
    }
    final bots = config.players.where((p) => p.isAi).toList();
    if (bots.isEmpty) {
      _clearRankedTurnDeadline();
      return;
    }

    final bot = bots.first;
    final difficulty = bot.aiDifficulty?.name ?? 'easy';
    _sessionToken++;
    _isProcessing = false;
    _clearRankedTurnDeadline();
    ref.read(gamePersistenceServiceProvider).clearSavedGame();

    final bpChange = calculateBotBpDelta(
      difficulty: difficulty,
      result: 'loss',
      isRanked: true,
    );
    ref.read(bpChangeProvider.notifier).set(bpChange);

    final moves = botMatchMovesFromHistory(
      ref.read(gameHistoryProvider),
      config,
    );
    ref
        .read(botHistoryManagerProvider)
        .recordMatch(
          difficulty,
          'loss',
          isRanked: true,
          rows: config.rows,
          cols: config.cols,
          turnCount: state.turnCount,
          moves: moves,
        );

    state = state.copyWith(isGameOver: true, winner: () => bot.id);
  }

  void initialize(MatchConfig config) {
    final session = ++_sessionToken;
    _isProcessing = false;
    _clearRankedTurnDeadline();
    ref.read(bpChangeProvider.notifier).set(null);
    final initialState = GameEngine.createInitialState(
      config.rows,
      config.cols,
      config.players.map((p) => p.id).toList(),
    ).copyWith(isTutorial: config.isTutorial);
    state = initialState;
    ref.read(gameHistoryProvider.notifier).set([initialState]);
    ref.read(viewIndexProvider.notifier).set(0);
    if (!config.isTutorial) {
      _saveState(session);
    }
    _checkAiTurn();
    _startRankedTurnTimerIfNeeded();
  }

  void restoreState(GameState savedState) {
    _sessionToken++;
    _isProcessing = false;
    _clearRankedTurnDeadline();
    ref.read(bpChangeProvider.notifier).set(null);
    state = savedState;
    ref.read(gameHistoryProvider.notifier).set([savedState]);
    ref.read(viewIndexProvider.notifier).set(0);
    _checkAiTurn();
    _startRankedTurnTimerIfNeeded();
  }

  /// Replaces the live board for scripted flows (e.g., Academy tutorials)
  /// without allowing external notifiers to mutate `state` directly.
  void applyPresetBoard(
    List<List<Cell>> board, {
    bool resetMeta = false,
  }) {
    final next = resetMeta
        ? state.copyWith(
            board: board,
            currentPlayerIndex: 0,
            isGameOver: false,
            winner: () => null,
            turnCount: 0,
            lastMove: () => null,
          )
        : state.copyWith(board: board);
    state = next;
  }

  void stepBackward() {
    final idx = ref.read(viewIndexProvider);
    if (idx > 0) {
      ref.read(viewIndexProvider.notifier).set(idx - 1);
    }
  }

  void stepForward() {
    final idx = ref.read(viewIndexProvider);
    final history = ref.read(gameHistoryProvider);
    if (idx < history.length - 1) {
      ref.read(viewIndexProvider.notifier).set(idx + 1);
    }
  }

  void jumpToLatest() {
    final history = ref.read(gameHistoryProvider);
    if (history.isNotEmpty) {
      ref.read(viewIndexProvider.notifier).set(history.length - 1);
    }
  }

  void jumpToStart() {
    ref.read(viewIndexProvider.notifier).set(0);
  }

  Future<void> _saveState(int session) async {
    if (!ref.mounted || session != _sessionToken) return;
    final config = ref.read(matchConfigProvider);
    if (config.isTutorial) return;
    await ref.read(gamePersistenceServiceProvider).saveGame(state, config);
  }

  void quitGame() {
    _sessionToken++;
    _isProcessing = false;
    _clearRankedTurnDeadline();
    ref.read(bpChangeProvider.notifier).set(null);
    ref.read(gamePersistenceServiceProvider).clearSavedGame();

    if (!state.isGameOver && state.turnCount > 0) {
      final config = ref.read(matchConfigProvider);
      final bots = config.players.where((p) => p.isAi).toList();
      if (bots.isNotEmpty && config.isRanked) {
        final difficulty = bots.first.aiDifficulty?.name ?? 'easy';
        final moves = botMatchMovesFromHistory(
          ref.read(gameHistoryProvider),
          config,
        );
        ref
            .read(botHistoryManagerProvider)
            .recordMatch(
              difficulty,
              'loss',
              isRanked: true,
              rows: config.rows,
              cols: config.cols,
              turnCount: state.turnCount,
              moves: moves,
            );
      }
    }
  }

  Future<bool> processMove(int row, int col) async {
    if (_isProcessing || state.isGameOver) return false;
    if (!GameEngine.isValidMove(state, row, col, state.currentPlayer)) {
      return false;
    }

    final session = _sessionToken;
    _isProcessing = true;
    _clearRankedTurnDeadline();
    final appSettings = ref.read(settingsProvider);
    final steps = GameEngine.processMove(state, row, col, state.currentPlayer);
    if (steps.isEmpty) {
      _isProcessing = false;
      return false;
    }
    final finalStep = steps.last;
    final endsGame = finalStep.isGameOver;

    for (int i = 0; i < steps.length; i++) {
      if (!ref.mounted || session != _sessionToken) return false;
      // Hold back isGameOver until the final wave settles so the result modal
      // never slams over orbs that are still in flight.
      final isDeferredFinal = endsGame && i == steps.length - 1;
      state = isDeferredFinal
          ? steps[i].copyWith(isGameOver: false, winner: () => null)
          : steps[i];

      final baseDelay = i == 0
          ? const Duration(milliseconds: 100)
          : (i % 2 == 1
                ? const Duration(milliseconds: 350)
                : const Duration(milliseconds: 100));
      await Future.delayed(appSettings.scaleDuration(baseDelay));
      if (!ref.mounted || session != _sessionToken) return false;
      if (!isDeferredFinal) {
        _saveState(session);
      }
    }

    if (endsGame) {
      await Future.delayed(
        appSettings.scaleDuration(const Duration(milliseconds: 550)),
      );
      if (!ref.mounted || session != _sessionToken) return false;
      state = finalStep;
      _saveState(session);
    }

    _isProcessing = false;

    final currentHistory = ref.read(gameHistoryProvider);
    ref.read(gameHistoryProvider.notifier).set([...currentHistory, state]);
    ref.read(viewIndexProvider.notifier).set(currentHistory.length);

    if (state.isGameOver) {
      _handleGameOver();
    } else {
      _checkAiTurn();
      _startRankedTurnTimerIfNeeded();
    }
    return true;
  }

  Future<void> _handleGameOver() async {
    _clearRankedTurnDeadline();
    final config = ref.read(matchConfigProvider);
    final bots = config.players.where((p) => p.isAi).toList();
    if (bots.isEmpty) return;

    final bot = bots.first;
    final result = (state.winner == bot.id) ? 'loss' : 'win';
    final difficulty = bot.aiDifficulty?.name ?? 'easy';

    final bpChange = calculateBotBpDelta(
      difficulty: difficulty,
      result: result,
      isRanked: config.isRanked,
    );
    ref.read(bpChangeProvider.notifier).set(bpChange);

    final moves = botMatchMovesFromHistory(
      ref.read(gameHistoryProvider),
      config,
    );
    ref
        .read(botHistoryManagerProvider)
        .recordMatch(
          difficulty,
          result,
          isRanked: config.isRanked,
          rows: config.rows,
          cols: config.cols,
          turnCount: state.turnCount,
          moves: moves,
        );
  }

  void _checkAiTurn() async {
    if (_isProcessing || state.isGameOver) return;

    final config = ref.read(matchConfigProvider);
    if (config.isTutorial) return;
    final currentPlayerConfig = config.players[state.currentPlayerIndex];
    if (!currentPlayerConfig.isAi) return;

    final session = _sessionToken;
    _isProcessing = true;
    final minimumThinkingTime = Future.delayed(
      const Duration(milliseconds: 600),
    );

    final gridData = Int32List(config.rows * config.cols);
    for (int r = 0; r < config.rows; r++) {
      for (int c = 0; c < config.cols; c++) {
        final cell = state.board[r][c];
        final ownerIndex = cell.ownerId != null
            ? config.players.indexWhere((p) => p.id == cell.ownerId) + 1
            : 0;
        gridData[r * config.cols + c] = FastBoard.createCell(
          ownerIndex,
          cell.orbCount,
        );
      }
    }

    final payload = AiWorkerPayload(
      rows: config.rows,
      cols: config.cols,
      gridData: gridData,
      turnCount: state.turnCount,
      aiPlayerIndex: state.currentPlayerIndex + 1,
      difficulty: currentPlayerConfig.aiDifficulty ?? AiDifficulty.easy,
      isRanked: config.isRanked,
    );

    final result = await Isolate.run(() => computeMoveInIsolate(payload));
    await minimumThinkingTime;

    if (!ref.mounted || session != _sessionToken || state.isGameOver) return;
    _isProcessing = false;
    processMove(result.row, result.col);
  }
}
