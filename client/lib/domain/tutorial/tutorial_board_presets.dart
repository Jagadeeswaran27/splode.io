import 'package:client/domain/models/cell.dart';

/// Pure-Dart pre-configured boards used by Academy tutorial modules.
abstract final class TutorialBoardPresets {
  static List<List<Cell>> _emptyBoard() =>
      List.generate(9, (_) => List.generate(6, (_) => const Cell()));

  static List<List<Cell>> capturing(List<List<Cell>> base) {
    final board = base.map((r) => List<Cell>.from(r)).toList();
    board[4][1] = const Cell(ownerId: 'p1', orbCount: 2);
    board[4][2] = const Cell(ownerId: 'p2', orbCount: 1);
    board[4][3] = const Cell(ownerId: 'p2', orbCount: 2);
    board[4][4] = const Cell(ownerId: 'p2', orbCount: 1);
    board[3][4] = const Cell(ownerId: 'p2', orbCount: 3);
    board[5][4] = const Cell(ownerId: 'p2', orbCount: 3);
    return board;
  }

  static List<List<Cell>> chainReaction(List<List<Cell>> base) {
    final board = base.map((r) => List<Cell>.from(r)).toList();
    board[7][1] = const Cell(ownerId: 'p1', orbCount: 2);
    board[6][1] = const Cell(ownerId: 'p2', orbCount: 1);
    board[5][1] = const Cell(ownerId: 'p2', orbCount: 1);

    for (final r in [4, 3, 2, 1]) {
      board[r][1] = const Cell(ownerId: 'p2', orbCount: 3);
    }
    for (final c in [1, 2, 3]) {
      board[0][c] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    for (final r in [1, 2, 3, 4, 5, 6, 7]) {
      board[r][3] = const Cell(ownerId: 'p2', orbCount: 3);
    }
    board[8][3] = const Cell(ownerId: 'p2', orbCount: 2);
    board[8][4] = const Cell(ownerId: 'p2', orbCount: 2);
    board[8][5] = const Cell(ownerId: 'p2', orbCount: 1);
    for (final r in [7, 6, 5, 4, 3, 2, 1]) {
      board[r][5] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    return board;
  }

  static List<List<Cell>> whirlpool() {
    final board = _emptyBoard();
    board[8][2] = const Cell(ownerId: 'p1', orbCount: 2);
    board[8][1] = const Cell(ownerId: 'p2', orbCount: 1);

    board[8][0] = const Cell(ownerId: 'p2', orbCount: 1);
    for (final r in [7, 6, 5, 4, 3, 2, 1]) {
      board[r][0] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    board[0][0] = const Cell(ownerId: 'p2', orbCount: 1);
    for (final c in [1, 2, 3, 4]) {
      board[0][c] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    board[0][5] = const Cell(ownerId: 'p2', orbCount: 1);
    for (final r in [1, 2, 3, 4, 5, 6, 7]) {
      board[r][5] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    board[8][5] = const Cell(ownerId: 'p2', orbCount: 1);
    board[8][4] = const Cell(ownerId: 'p2', orbCount: 2);

    for (final r in [7, 6, 5, 4, 3, 2]) {
      board[r][4] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    board[2][3] = const Cell(ownerId: 'p2', orbCount: 3);
    board[2][2] = const Cell(ownerId: 'p2', orbCount: 3);
    for (final r in [2, 3, 4, 5, 6]) {
      board[r][1] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    board[6][2] = const Cell(ownerId: 'p2', orbCount: 3);
    for (final r in [6, 5, 4]) {
      board[r][3] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    board[4][2] = const Cell(ownerId: 'p2', orbCount: 1);
    return board;
  }

  static List<List<Cell>> edgesAndCorners() {
    final board = _emptyBoard();
    board[0][0] = const Cell(ownerId: 'p1', orbCount: 1);
    board[0][1] = const Cell(ownerId: 'p2', orbCount: 2);
    board[1][1] = const Cell(ownerId: 'p2', orbCount: 1);
    board[1][2] = const Cell(ownerId: 'p2', orbCount: 1);
    board[2][2] = const Cell(ownerId: 'p2', orbCount: 1);
    return board;
  }

  static List<List<Cell>> perimeterSweep() {
    final board = _emptyBoard();
    board[0][0] = const Cell(ownerId: 'p1', orbCount: 1);
    board[0][1] = const Cell(ownerId: 'p1', orbCount: 1);
    board[0][2] = const Cell(ownerId: 'p1', orbCount: 2);
    board[0][3] = const Cell(ownerId: 'p1', orbCount: 2);
    board[0][4] = const Cell(ownerId: 'p1', orbCount: 1);

    board[0][5] = const Cell(ownerId: 'p2', orbCount: 1);
    for (final r in [1, 2, 3, 4]) {
      board[r][5] = const Cell(ownerId: 'p2', orbCount: 2);
    }
    board[1][2] = const Cell(ownerId: 'p2', orbCount: 1);
    board[1][3] = const Cell(ownerId: 'p2', orbCount: 1);
    board[2][2] = const Cell(ownerId: 'p2', orbCount: 1);
    board[2][3] = const Cell(ownerId: 'p2', orbCount: 1);
    return board;
  }

  /// Scripted opponent response coordinates for deterministic tutorial steps.
  static (int, int)? scriptedBotMove(String moduleId, int stepIdx) {
    return switch ((moduleId, stepIdx)) {
      ('chain_reactions', 1) => (6, 1),
      ('chain_reactions', 2) => (5, 1),
      ('chain_reactions', 3) => (0, 5),
      ('chain_reactions', 5) => (4, 2),
      ('chain_reactions', 6) => (3, 2),
      ('edges_and_corners', 1) => (1, 2),
      ('edges_and_corners', 2) => (2, 2),
      ('edges_and_corners', 4) => (2, 2),
      ('edges_and_corners', 5) => (2, 3),
      ('capturing', 1) => (3, 5),
      ('capturing', 2) => (3, 5),
      ('capturing', 3) => (5, 5),
      ('capturing', 4) => (5, 5),
      ('capturing', 5) => (2, 4),
      ('capturing', 6) => (6, 4),
      _ => null,
    };
  }
}
