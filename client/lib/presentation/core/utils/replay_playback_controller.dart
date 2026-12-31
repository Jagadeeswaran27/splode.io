import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/game_state.dart';

/// Drives deterministic frame-by-frame move animation and sequential Auto Replay
/// for settled [GameState] history lists without storing intermediate frames.
class ReplayPlaybackController extends ChangeNotifier {
  int _token = 0;
  bool _isAutoPlaying = false;
  bool _isAnimating = false;
  GameState? _displayState;

  bool get isAutoPlaying => _isAutoPlaying;
  bool get isAnimating => _isAnimating;
  GameState? get displayState => _displayState;

  /// Cancels any active move animation or auto-play loop immediately.
  void cancel({bool notify = true}) {
    _token++;
    final changed = _isAutoPlaying || _isAnimating || _displayState != null;
    _isAutoPlaying = false;
    _isAnimating = false;
    _displayState = null;
    if (notify && changed) {
      notifyListeners();
    }
  }

  /// Steps forward one turn, playing the move's placement and chain-reaction
  /// frames in sequence instead of snapping directly to the settled board.
  Future<void> stepForward({
    required List<GameState> history,
    required int currentIndex,
    required ValueChanged<int> onIndexChanged,
    required Duration Function(Duration base) scaleDuration,
    bool deferFinalGameOver = false,
  }) async {
    cancel(notify: false);
    if (currentIndex >= history.length - 1) {
      notifyListeners();
      return;
    }

    final token = _token;
    _isAnimating = true;
    notifyListeners();

    await _playTransition(
      token: token,
      history: history,
      fromIndex: currentIndex,
      onIndexChanged: onIndexChanged,
      scaleDuration: scaleDuration,
      deferFinalGameOver: deferFinalGameOver,
    );

    if (token != _token) return;
    _isAnimating = false;
    _displayState = null;
    notifyListeners();
  }

  /// Toggles sequential Auto Replay across [history]. Tapping Play while at
  /// the final position automatically rewinds to Start first.
  Future<void> toggleAutoPlay({
    required List<GameState> history,
    required int currentIndex,
    required ValueChanged<int> onIndexChanged,
    required Duration Function(Duration base) scaleDuration,
    bool deferFinalGameOver = false,
  }) async {
    if (_isAutoPlaying) {
      cancel();
      return;
    }
    if (history.length <= 1) return;

    final token = ++_token;
    _isAutoPlaying = true;
    _isAnimating = true;
    _displayState = null;
    var index = currentIndex;

    if (index >= history.length - 1) {
      index = 0;
      onIndexChanged(0);
    }
    notifyListeners();

    if (index == 0) {
      await Future.delayed(scaleDuration(const Duration(milliseconds: 350)));
      if (token != _token) return;
    }

    while (index < history.length - 1 && token == _token) {
      final causedExplosion = await _playTransition(
        token: token,
        history: history,
        fromIndex: index,
        onIndexChanged: onIndexChanged,
        scaleDuration: scaleDuration,
        deferFinalGameOver: deferFinalGameOver,
      );
      if (token != _token) return;

      index++;
      if (index < history.length - 1) {
        final pauseMs = causedExplosion ? 250 : 380;
        await Future.delayed(scaleDuration(Duration(milliseconds: pauseMs)));
      }
    }

    if (token != _token) return;
    _isAutoPlaying = false;
    _isAnimating = false;
    _displayState = null;
    notifyListeners();
  }

  Future<bool> _playTransition({
    required int token,
    required List<GameState> history,
    required int fromIndex,
    required ValueChanged<int> onIndexChanged,
    required Duration Function(Duration base) scaleDuration,
    required bool deferFinalGameOver,
  }) async {
    final prev = history[fromIndex];
    final nextIndex = fromIndex + 1;
    final next = history[nextIndex];
    final move = next.lastMove;

    if (move == null) {
      _displayState = null;
      onIndexChanged(nextIndex);
      notifyListeners();
      if (_isAutoPlaying) {
        await Future.delayed(scaleDuration(const Duration(milliseconds: 450)));
      }
      return false;
    }

    final steps = GameEngine.processMove(prev, move.row, move.col, move.playerId);
    if (steps.isEmpty) {
      _displayState = null;
      onIndexChanged(nextIndex);
      notifyListeners();
      return false;
    }

    final deferIndex = deferFinalGameOver && next.isGameOver;
    if (!deferIndex) {
      onIndexChanged(nextIndex);
    }

    for (int i = 0; i < steps.length; i++) {
      if (token != _token) return false;
      final isDeferredFinal = deferIndex && i == steps.length - 1;
      _displayState = isDeferredFinal
          ? steps[i].copyWith(isGameOver: false, winner: () => null)
          : steps[i];
      notifyListeners();

      final baseDelay = i == 0
          ? const Duration(milliseconds: 100)
          : (i.isOdd
                ? const Duration(milliseconds: 350)
                : const Duration(milliseconds: 100));
      await Future.delayed(scaleDuration(baseDelay));
    }

    if (token != _token) return false;
    if (deferIndex) {
      await Future.delayed(scaleDuration(const Duration(milliseconds: 550)));
      if (token != _token) return false;
      _displayState = null;
      onIndexChanged(nextIndex);
      notifyListeners();
    } else {
      _displayState = null;
      notifyListeners();
    }

    return move.causedExplosion;
  }

  @override
  void dispose() {
    _token++;
    super.dispose();
  }
}
