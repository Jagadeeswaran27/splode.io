import 'dart:math';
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

    test('randomized tie-breaking avoids always picking corner (0,0)', () {
      final picks = <int>{};
      for (int seed = 0; seed < 25; seed++) {
        final board = _emptyBoard();
        picks.add(
          AiEngine.computeBestMove(
            board,
            AiDifficulty.medium,
            1,
            random: Random(seed),
          ),
        );
      }

      expect(picks.length, greaterThan(1));
    });

    test('never skips an immediate winning move even on a slip roll', () {
      // Corner (0,0) has 1 player-1 orb; enemy has 1 orb at (0,1).
      // Playing (0,0) triggers explosion and eliminates enemy immediately.
      final board = _emptyBoard(rows: 3, cols: 3);
      board.grid[0] = FastBoard.createCell(1, 1);
      board.grid[1] = FastBoard.createCell(2, 1);
      board.turnCount = 4;

      for (final difficulty in [
        AiDifficulty.medium,
        AiDifficulty.hard,
        AiDifficulty.expert,
      ]) {
        final move = AiEngine.computeBestMove(
          board,
          difficulty,
          1,
          random: Random(0),
        );
        expect(move, 0, reason: '$difficulty missed immediate win');
      }
    });

    test('Medium and Hard occasionally make suboptimal moves across seeds', () {
      final board = _emptyBoard(rows: 4, cols: 4);
      // Give player 2 a near-critical cell and player 1 a safe corner + spread.
      board.grid[0] = FastBoard.createCell(1, 1);
      board.grid[5] = FastBoard.createCell(2, 3); // (1,1) about to pop
      board.turnCount = 4;

      final mediumMoves = <int>{};
      final hardMoves = <int>{};
      for (int seed = 0; seed < 40; seed++) {
        mediumMoves.add(
          AiEngine.computeBestMove(
            board,
            AiDifficulty.medium,
            1,
            random: Random(seed),
          ),
        );
        hardMoves.add(
          AiEngine.computeBestMove(
            board,
            AiDifficulty.hard,
            1,
            random: Random(seed + 100),
          ),
        );
      }

      expect(mediumMoves.length, greaterThan(1));
      expect(hardMoves.length, greaterThan(1));
    });

    test('FastBoard.evaluateScore respects includeVulnerability flag', () {
      final board = _emptyBoard(rows: 3, cols: 3);
      // Player 1 orb at (0,0) next to unstable enemy corner (0,1)? Enemy at edge (0,1) with 2 orbs.
      board.grid[0] = FastBoard.createCell(1, 1);
      board.grid[1] = FastBoard.createCell(2, 2); // critical mass 3 -> unstable
      board.turnCount = 4;

      final aware = board.evaluateScore(1, includeVulnerability: true);
      final blind = board.evaluateScore(1, includeVulnerability: false);

      expect(blind, greaterThan(aware));
    });

    test('Expert uses deterministic fixed node budget for identical seeds', () {
      final board = _emptyBoard(rows: 9, cols: 6);
      board.grid[0] = FastBoard.createCell(1, 1);
      board.grid[10] = FastBoard.createCell(2, 1);
      board.turnCount = 4;

      final first = AiEngine.computeBestMove(
        board,
        AiDifficulty.expert,
        1,
        random: Random(42),
      );
      final second = AiEngine.computeBestMove(
        board,
        AiDifficulty.expert,
        1,
        random: Random(42),
      );

      expect(first, second);
      expect(board.isValidMove(first ~/ board.cols, first % board.cols, 1), isTrue);
    });

    test('exposes the softened difficulty constants', () {
      expect(AiEngine.mediumSlipChance, 0.45);
      expect(AiEngine.hardSlipChance, 0.25);
      expect(AiEngine.hardRankedSlipChance, 0.17);
      expect(AiEngine.expertSlipChance, 0.15);
      expect(AiEngine.expertRankedSlipChance, 0.10);
      expect(AiEngine.expertNodeBudget, 15000);
      expect(AiEngine.expertRankedNodeBudget, 25000);
    });

    test('ranked Hard and Expert still return legal moves and take wins', () {
      final winBoard = _emptyBoard(rows: 3, cols: 3);
      winBoard.grid[0] = FastBoard.createCell(1, 1);
      winBoard.grid[1] = FastBoard.createCell(2, 1);
      winBoard.turnCount = 4;

      for (final diff in [AiDifficulty.hard, AiDifficulty.expert]) {
        expect(
          AiEngine.computeBestMove(
            winBoard,
            diff,
            1,
            random: Random(0),
            isRanked: true,
          ),
          0,
        );
      }
    });
  });
}
