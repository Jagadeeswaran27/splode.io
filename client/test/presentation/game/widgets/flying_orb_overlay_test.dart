import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/presentation/game/widgets/flying_orb_overlay.dart';

void main() {
  const config = MatchConfig(
    rows: 6,
    cols: 6,
    players: [
      PlayerConfig(id: 'p1', name: 'Player 1', colorValue: 0xFFD4A44C),
      PlayerConfig(id: 'p2', name: 'Player 2', colorValue: 0xFFF5F0E8),
    ],
  );

  Widget buildOverlay(GameState state, {double speedMultiplier = 1.0}) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: FlyingOrbOverlay(
          gameState: state,
          matchConfig: config,
          cellSize: 40,
          boardWidth: 240,
          boardHeight: 240,
          speedMultiplier: speedMultiplier,
        ),
      ),
    );
  }

  testWidgets('large simultaneous wave finishes inside the 350ms Phase 1 window', (
    tester,
  ) async {
    var prev = GameEngine.createInitialState(6, 6, ['p1', 'p2']).copyWith(
      turnCount: 10,
    );
    final prevBoard = prev.cloneBoard();
    final nextBoard = prev.cloneBoard();

    // 10 interior cells explode simultaneously (~40 flying orbs).
    for (int r = 1; r <= 2; r++) {
      for (int c = 1; c <= 5 && r * 5 + c <= 10 + 5; c++) {
        prevBoard[r][c] = const Cell(ownerId: 'p1', orbCount: 4);
        nextBoard[r][c] = const Cell();
      }
    }
    prev = prev.copyWith(board: prevBoard);
    final next = prev.copyWith(board: nextBoard);

    await tester.pumpWidget(buildOverlay(prev));
    await tester.pumpWidget(buildOverlay(next));
    await tester.pump();

    // Active wave spawns flying orb and burst Positioned widgets immediately.
    expect(find.byType(Positioned), findsWidgets);

    // Every orb in the entire wave completes by 330ms (< 350ms Phase 1 delay).
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byType(Positioned), findsNothing);
  });

  testWidgets('player elimination wipe does not spawn explosion animations', (
    tester,
  ) async {
    final prevBoard = GameEngine.createInitialState(6, 6, ['p1', 'p2']).cloneBoard();
    prevBoard[0][0] = const Cell(ownerId: 'p2', orbCount: 2);
    prevBoard[1][1] = const Cell(ownerId: 'p2', orbCount: 3);
    prevBoard[5][5] = const Cell(ownerId: 'p1', orbCount: 1);

    final nextBoard = GameEngine.createInitialState(6, 6, ['p1', 'p2']).cloneBoard();
    nextBoard[5][5] = const Cell(ownerId: 'p1', orbCount: 1);

    final prev = GameState(
      board: prevBoard,
      rows: 6,
      cols: 6,
      players: const ['p1', 'p2'],
      currentPlayerIndex: 0,
      turnCount: 6,
    );
    final next = prev.copyWith(
      board: nextBoard,
      eliminatedPlayers: const ['p2'],
    );

    await tester.pumpWidget(buildOverlay(prev));
    await tester.pumpWidget(buildOverlay(next));
    await tester.pump();

    expect(find.byType(Positioned), findsNothing);
  });

  testWidgets('multi-turn jump does not spawn explosion animations', (
    tester,
  ) async {
    final prevBoard = GameEngine.createInitialState(6, 6, ['p1', 'p2']).cloneBoard();
    prevBoard[2][2] = const Cell(ownerId: 'p1', orbCount: 3);
    final nextBoard = GameEngine.createInitialState(6, 6, ['p1', 'p2']).cloneBoard();

    final prev = GameState(
      board: prevBoard,
      rows: 6,
      cols: 6,
      players: const ['p1', 'p2'],
      currentPlayerIndex: 0,
      turnCount: 4,
    );
    final next = prev.copyWith(board: nextBoard, turnCount: 9);

    await tester.pumpWidget(buildOverlay(prev));
    await tester.pumpWidget(buildOverlay(next));
    await tester.pump();

    expect(find.byType(Positioned), findsNothing);
  });
}
