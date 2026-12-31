import 'package:flutter_test/flutter_test.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/core/utils/replay_playback_controller.dart';

Duration _instant(Duration _) => const Duration(milliseconds: 1);

List<GameState> _buildExplodingHistory() {
  var s0 = GameEngine.createInitialState(3, 3, ['p1', 'p2']).copyWith(
    turnCount: 4,
    currentPlayerIndex: 0,
  );
  final b0 = s0.cloneBoard();
  b0[0][0] = const Cell(ownerId: 'p1', orbCount: 1);
  b0[0][1] = const Cell(ownerId: 'p2', orbCount: 1);
  s0 = s0.copyWith(board: b0);

  // Move 1: p1 plays (0,0) -> corner explodes, captures (0,1), wins.
  final s1 = GameEngine.processMove(s0, 0, 0, 'p1').last;
  return [s0, s1];
}

void main() {
  group('ReplayPlaybackController', () {
    test('stepForward plays placement, in-flight, and landed frames in order', () async {
      final history = _buildExplodingHistory();
      final controller = ReplayPlaybackController();
      addTearDown(controller.dispose);

      final seenStates = <GameState>[];
      final seenIndices = <int>[];
      controller.addListener(() {
        final ds = controller.displayState;
        if (ds != null) seenStates.add(ds);
      });

      await controller.stepForward(
        history: history,
        currentIndex: 0,
        onIndexChanged: seenIndices.add,
        scaleDuration: _instant,
      );

      expect(seenIndices, [1]);
      // Expected 3 frames: placement (2 orbs at 0,0), in-flight (0 at 0,0), landed (2 at 0,1).
      expect(seenStates, hasLength(3));
      expect(seenStates[0].board[0][0].orbCount, 2);
      expect(seenStates[1].board[0][0].orbCount, 0);
      expect(seenStates[1].board[0][1].ownerId, 'p2');
      expect(seenStates[2].board[0][1].ownerId, 'p1');
      expect(controller.displayState, isNull);
      expect(controller.isAnimating, isFalse);
    });

    test('deferFinalGameOver holds back final index and isGameOver flag', () async {
      final history = _buildExplodingHistory();
      final controller = ReplayPlaybackController();
      addTearDown(controller.dispose);

      final frameGameOverFlags = <bool>[];
      final seenIndices = <int>[];
      controller.addListener(() {
        final ds = controller.displayState;
        if (ds != null) {
          frameGameOverFlags.add(ds.isGameOver);
        }
      });

      await controller.stepForward(
        history: history,
        currentIndex: 0,
        onIndexChanged: seenIndices.add,
        scaleDuration: _instant,
        deferFinalGameOver: true,
      );

      expect(frameGameOverFlags, everyElement(isFalse));
      expect(seenIndices, [1]);
    });

    test('toggleAutoPlay rewinds from final position and plays to completion', () async {
      final s0 = GameEngine.createInitialState(3, 3, ['p1', 'p2']);
      final s1 = GameEngine.processMove(s0, 0, 0, 'p1').last;
      final s2 = GameEngine.processMove(s1, 2, 2, 'p2').last;
      final history = [s0, s1, s2];

      final controller = ReplayPlaybackController();
      addTearDown(controller.dispose);

      final indices = <int>[];
      await controller.toggleAutoPlay(
        history: history,
        currentIndex: history.length - 1,
        onIndexChanged: indices.add,
        scaleDuration: _instant,
      );

      expect(indices, [0, 1, 2]);
      expect(controller.isAutoPlaying, isFalse);
      expect(controller.isAnimating, isFalse);
      expect(controller.displayState, isNull);
    });

    test('cancel stops active auto-play immediately', () async {
      final s0 = GameEngine.createInitialState(3, 3, ['p1', 'p2']);
      final s1 = GameEngine.processMove(s0, 0, 0, 'p1').last;
      final s2 = GameEngine.processMove(s1, 2, 2, 'p2').last;
      final history = [s0, s1, s2];

      final controller = ReplayPlaybackController();
      addTearDown(controller.dispose);

      final indices = <int>[];
      final future = controller.toggleAutoPlay(
        history: history,
        currentIndex: 0,
        onIndexChanged: indices.add,
        scaleDuration: (_) => const Duration(milliseconds: 200),
      );
      expect(controller.isAutoPlaying, isTrue);

      controller.cancel();
      await future;

      expect(controller.isAutoPlaying, isFalse);
      expect(indices, isEmpty);
    });

    test('handles elimination-only entry with null lastMove cleanly', () async {
      final s0 = GameEngine.createInitialState(3, 3, ['p1', 'p2']);
      final s1 = s0.copyWith(eliminatedPlayers: const ['p2'], lastMove: () => null);

      final controller = ReplayPlaybackController();
      addTearDown(controller.dispose);

      final indices = <int>[];
      await controller.stepForward(
        history: [s0, s1],
        currentIndex: 0,
        onIndexChanged: indices.add,
        scaleDuration: _instant,
      );

      expect(indices, [1]);
      expect(controller.displayState, isNull);
    });
  });
}
