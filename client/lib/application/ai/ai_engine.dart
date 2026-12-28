import 'dart:math';

import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/fast_board.dart';

typedef _ScoredMove = ({int move, double score});

class _SearchBudget {
  final int maxNodes;
  int nodesVisited = 0;

  _SearchBudget(this.maxNodes);

  bool get exhausted => nodesVisited >= maxNodes;

  bool consume() {
    nodesVisited++;
    return nodesVisited > maxNodes;
  }
}

class AiEngine {
  static final _random = Random();

  static const double mediumSlipChance = 0.45;
  static const double hardSlipChance = 0.25;
  static const double hardRankedSlipChance = 0.17;
  static const double expertSlipChance = 0.15;
  static const double expertRankedSlipChance = 0.10;

  /// Fixed node budgets for Expert iterative deepening so difficulty stays
  /// identical across fast and slow devices.
  static const int expertNodeBudget = 15000;
  static const int expertRankedNodeBudget = 25000;
  static const int expertMaxDepth = 10;

  /// Entry point for AI computation.
  ///
  /// Pass an explicit [random] instance in tests for deterministic results.
  static int computeBestMove(
    FastBoard board,
    AiDifficulty difficulty,
    int aiPlayerIndex, {
    Random? random,
    bool isRanked = false,
  }) {
    final rng = random ?? _random;
    switch (difficulty) {
      case AiDifficulty.easy:
        return _computeEasy(board, aiPlayerIndex, rng);
      case AiDifficulty.medium:
        return _computeMedium(board, aiPlayerIndex, rng);
      case AiDifficulty.hard:
        return _computeHard(board, aiPlayerIndex, rng, isRanked: isRanked);
      case AiDifficulty.expert:
        return _computeExpert(board, aiPlayerIndex, rng, isRanked: isRanked);
    }
  }

  /// EASY: Random move, mostly. Slight bias to empty cells if available.
  static int _computeEasy(FastBoard board, int aiPlayerIndex, Random rng) {
    final validMoves = board.getValidMoves(aiPlayerIndex);
    if (validMoves.isEmpty) return -1;

    final emptyMoves = validMoves
        .where((idx) => FastBoard.getOwner(board.grid[idx]) == 0)
        .toList();
    if (emptyMoves.isNotEmpty && rng.nextDouble() > 0.3) {
      return emptyMoves[rng.nextInt(emptyMoves.length)];
    }

    return validMoves[rng.nextInt(validMoves.length)];
  }

  /// MEDIUM: 1-ply greedy with randomized tie-breaking and human-like mistakes.
  ///
  /// On slip turns (~45%), ignores bomb-vulnerability awareness and picks from
  /// ranks #2–#12 so newer players can bait traps and win fairly.
  static int _computeMedium(FastBoard board, int aiPlayerIndex, Random rng) {
    final validMoves = board.getValidMoves(aiPlayerIndex)..shuffle(rng);
    if (validMoves.isEmpty) return -1;
    if (validMoves.length == 1) return validMoves[0];

    final winningMove = _findImmediateWin(board, validMoves, aiPlayerIndex);
    if (winningMove != null) return winningMove;

    final isSlip = rng.nextDouble() < mediumSlipChance;
    final scored = <_ScoredMove>[];
    for (final move in validMoves) {
      final simBoard = board.clone();
      simBoard.executeMove(move ~/ board.cols, move % board.cols, aiPlayerIndex);
      scored.add((
        move: move,
        score: simBoard.evaluateScore(
          aiPlayerIndex,
          includeVulnerability: !isSlip,
        ),
      ));
    }

    return _selectScoredMove(
      scored,
      rng,
      slip: isSlip,
      minSlipRank: 2,
      maxSlipRank: 12,
    );
  }

  /// HARD: Minimax with Alpha-Beta Pruning (depth 2), randomized tie-breaking,
  /// and imperfect slips (casual: 25% #3–#6; ranked: 17% #2–#4).
  static int _computeHard(
    FastBoard board,
    int aiPlayerIndex,
    Random rng, {
    required bool isRanked,
  }) {
    final validMoves = board.getValidMoves(aiPlayerIndex)..shuffle(rng);
    if (validMoves.isEmpty) return -1;
    if (validMoves.length == 1) return validMoves[0];

    final winningMove = _findImmediateWin(board, validMoves, aiPlayerIndex);
    if (winningMove != null) return winningMove;

    const int maxDepth = 2;
    final scored = <_ScoredMove>[];

    for (final move in validMoves) {
      final simBoard = board.clone();
      simBoard.executeMove(move ~/ board.cols, move % board.cols, aiPlayerIndex);

      final score = _minimax(
        simBoard,
        maxDepth - 1,
        false, // Next turn is enemy
        -double.infinity,
        double.infinity,
        aiPlayerIndex,
      );
      scored.add((move: move, score: score));
    }

    final slipChance = isRanked ? hardRankedSlipChance : hardSlipChance;
    final isSlip = rng.nextDouble() < slipChance;
    return _selectScoredMove(
      scored,
      rng,
      slip: isSlip,
      minSlipRank: isRanked ? 2 : 3,
      maxSlipRank: isRanked ? 4 : 6,
    );
  }

  /// EXPERT: Iterative Deepening with a fixed node budget (device-independent).
  /// Casual uses 15k nodes / 15% slip; ranked uses 25k nodes / 10% slip (#2–#3).
  static int _computeExpert(
    FastBoard board,
    int aiPlayerIndex,
    Random rng, {
    required bool isRanked,
  }) {
    final validMoves = board.getValidMoves(aiPlayerIndex)..shuffle(rng);
    if (validMoves.isEmpty) return -1;
    if (validMoves.length == 1) return validMoves[0];

    final winningMove = _findImmediateWin(board, validMoves, aiPlayerIndex);
    if (winningMove != null) return winningMove;

    List<_ScoredMove> lastCompleted = [
      for (final move in validMoves) (move: move, score: 0.0),
    ];
    final budget = _SearchBudget(
      isRanked ? expertRankedNodeBudget : expertNodeBudget,
    );

    int currentDepth = 1;
    while (!budget.exhausted && currentDepth <= expertMaxDepth) {
      final currentScored = <_ScoredMove>[];

      for (final move in validMoves) {
        if (budget.consume()) break;

        final simBoard = board.clone();
        simBoard.executeMove(
          move ~/ board.cols,
          move % board.cols,
          aiPlayerIndex,
        );

        final score = _minimax(
          simBoard,
          currentDepth - 1,
          false,
          -double.infinity,
          double.infinity,
          aiPlayerIndex,
          budget,
        );

        if (budget.exhausted) break;
        currentScored.add((move: move, score: score));
      }

      if (!budget.exhausted && currentScored.isNotEmpty) {
        lastCompleted = currentScored;
      }

      currentDepth++;
    }

    final slipChance = isRanked ? expertRankedSlipChance : expertSlipChance;
    final isSlip = rng.nextDouble() < slipChance;
    return _selectScoredMove(lastCompleted, rng, slip: isSlip, maxSlipRank: 3);
  }

  /// Returns the first immediate winning move in [validMoves], or `null`.
  static int? _findImmediateWin(
    FastBoard board,
    List<int> validMoves,
    int aiPlayerIndex,
  ) {
    for (final move in validMoves) {
      final simBoard = board.clone();
      simBoard.executeMove(move ~/ board.cols, move % board.cols, aiPlayerIndex);
      if (simBoard.checkWinCondition() &&
          simBoard.evaluateScore(aiPlayerIndex) >= 10000.0) {
        return move;
      }
    }
    return null;
  }

  /// Picks #1 normally, or a random candidate from ranks #[minSlipRank]..[maxSlipRank] on a slip.
  static int _selectScoredMove(
    List<_ScoredMove> scored,
    Random rng, {
    required bool slip,
    int minSlipRank = 2,
    required int maxSlipRank,
  }) {
    if (scored.isEmpty) return -1;
    scored.sort((a, b) => b.score.compareTo(a.score));

    if (slip && scored.length > 1) {
      final upperExclusive = min(maxSlipRank, scored.length);
      final lowerInclusive = min(minSlipRank - 1, upperExclusive - 1);
      final span = upperExclusive - lowerInclusive;
      final slipIndex = span > 1
          ? lowerInclusive + rng.nextInt(span)
          : lowerInclusive;
      return scored[slipIndex].move;
    }

    return scored.first.move;
  }

  static double _minimax(
    FastBoard board,
    int depth,
    bool isMaximizing,
    double alpha,
    double beta,
    int aiPlayerIndex, [
    _SearchBudget? budget,
  ]) {
    if (budget != null && budget.consume()) {
      return 0.0;
    }

    if (depth == 0 || board.checkWinCondition()) {
      return board.evaluateScore(aiPlayerIndex);
    }

    final currentPlayerIndex = isMaximizing
        ? aiPlayerIndex
        : (aiPlayerIndex == 1 ? 2 : 1);
    final validMoves = board.getValidMoves(currentPlayerIndex);

    if (validMoves.isEmpty) {
      return board.evaluateScore(aiPlayerIndex);
    }

    if (isMaximizing) {
      double maxEval = -double.infinity;
      for (final move in validMoves) {
        final simBoard = board.clone();
        simBoard.executeMove(
          move ~/ board.cols,
          move % board.cols,
          currentPlayerIndex,
        );
        final eval = _minimax(
          simBoard,
          depth - 1,
          false,
          alpha,
          beta,
          aiPlayerIndex,
          budget,
        );
        if (budget != null && budget.exhausted) return 0.0;

        maxEval = max(maxEval, eval);
        alpha = max(alpha, eval);
        if (beta <= alpha) break; // Beta cutoff
      }
      return maxEval;
    } else {
      double minEval = double.infinity;
      for (final move in validMoves) {
        final simBoard = board.clone();
        simBoard.executeMove(
          move ~/ board.cols,
          move % board.cols,
          currentPlayerIndex,
        );
        final eval = _minimax(
          simBoard,
          depth - 1,
          true,
          alpha,
          beta,
          aiPlayerIndex,
          budget,
        );
        if (budget != null && budget.exhausted) return 0.0;

        minEval = min(minEval, eval);
        beta = min(beta, eval);
        if (beta <= alpha) break; // Alpha cutoff
      }
      return minEval;
    }
  }
}
