import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:client/application/ai/ai_engine.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/fast_board.dart';

FastBoard _emptyBoard({int rows = 6, int cols = 4}) {
  return FastBoard(
    rows: rows,
    cols: cols,
    grid: Int32List(rows * cols),
    turnCount: 0,
    currentPlayerIndex: 1,
  );
}

void main() {
  group('AiEngine.computeBestMove', () {
    test('returns a legal move on an empty board for all difficulties', () {
      for (final difficulty in AiDifficulty.values) {
        final board = _emptyBoard();
        final move = AiEngine.computeBestMove(board, difficulty, 1);

        expect(move, inInclusiveRange(0, board.rows * board.cols - 1));
        expect(board.isValidMove(move ~/ board.cols, move % board.cols, 1), isTrue);
      }
    });

    test('never selects an opponent-owned cell', () {
      final board = _emptyBoard(rows: 3, cols: 3);
      for (int i = 0; i < board.grid.length - 1; i++) {
        board.grid[i] = FastBoard.createCell(2, 1);
      }
      // Only cell (2,2) index 8 is empty.
      board.turnCount = 4;

      for (final difficulty in AiDifficulty.values) {
        final move = AiEngine.computeBestMove(board, difficulty, 1);
        expect(move, 8, reason: 'Failed for $difficulty');
      }
    });

    test('returns -1 when no legal moves remain', () {
      final board = _emptyBoard(rows: 2, cols: 2);
      for (int i = 0; i < board.grid.length; i++) {
        board.grid[i] = FastBoard.createCell(2, 1);
      }

      expect(AiEngine.computeBestMove(board, AiDifficulty.easy, 1), -1);
      expect(AiEngine.computeBestMove(board, AiDifficulty.medium, 1), -1);
    });
  });
}
