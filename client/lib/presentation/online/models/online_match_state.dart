import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_emote.dart';
import 'package:client/presentation/online/models/online_match_models.dart';

enum OnlineMatchPhase { idle, connecting, queued, playing, finished }

/// Immutable UI & replay state for real-time online multiplayer matches.
class OnlineMatchState {
  final OnlineMatchPhase phase;
  final String? myUserId;
  final OnlineMatchSnapshot? snapshot;
  final GameState? displayState;
  final OnlineMatchResult? result;
  final int queueSize;
  final bool opponentDisconnected;
  final int disconnectGraceSeconds;
  final int opponentDisconnectDeadlineMs;
  final bool isReconnecting;
  final bool isAnimating;
  final List<GameState> history;
  final int? viewIndex;
  final ActiveEmoteEvent? activeEmote;
  final String? errorMessage;

  const OnlineMatchState({
    this.phase = OnlineMatchPhase.idle,
    this.myUserId,
    this.snapshot,
    this.displayState,
    this.result,
    this.queueSize = 0,
    this.opponentDisconnected = false,
    this.disconnectGraceSeconds = 45,
    this.opponentDisconnectDeadlineMs = 0,
    this.isReconnecting = false,
    this.isAnimating = false,
    this.history = const [],
    this.viewIndex,
    this.activeEmote,
    this.errorMessage,
  });

  OnlineMatchState copyWith({
    OnlineMatchPhase? phase,
    String? myUserId,
    OnlineMatchSnapshot? Function()? snapshot,
    GameState? Function()? displayState,
    OnlineMatchResult? Function()? result,
    int? queueSize,
    bool? opponentDisconnected,
    int? disconnectGraceSeconds,
    int? opponentDisconnectDeadlineMs,
    bool? isReconnecting,
    bool? isAnimating,
    List<GameState>? history,
    int? Function()? viewIndex,
    ActiveEmoteEvent? Function()? activeEmote,
    String? Function()? errorMessage,
  }) {
    return OnlineMatchState(
      phase: phase ?? this.phase,
      myUserId: myUserId ?? this.myUserId,
      snapshot: snapshot != null ? snapshot() : this.snapshot,
      displayState: displayState != null ? displayState() : this.displayState,
      result: result != null ? result() : this.result,
      queueSize: queueSize ?? this.queueSize,
      opponentDisconnected: opponentDisconnected ?? this.opponentDisconnected,
      disconnectGraceSeconds:
          disconnectGraceSeconds ?? this.disconnectGraceSeconds,
      opponentDisconnectDeadlineMs:
          opponentDisconnectDeadlineMs ?? this.opponentDisconnectDeadlineMs,
      isReconnecting: isReconnecting ?? this.isReconnecting,
      isAnimating: isAnimating ?? this.isAnimating,
      history: history ?? this.history,
      viewIndex: viewIndex != null ? viewIndex() : this.viewIndex,
      activeEmote: activeEmote != null ? activeEmote() : this.activeEmote,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }

  bool get isViewingHistory =>
      viewIndex != null && history.isNotEmpty && viewIndex! < history.length;

  int get effectiveViewIndex => isViewingHistory
      ? viewIndex!
      : (history.isEmpty ? 0 : history.length - 1);

  GameState? get effectiveBoardState {
    if (isViewingHistory) {
      return history[viewIndex!.clamp(0, history.length - 1)];
    }
    return displayState ?? snapshot?.state;
  }

  bool get isMyTurn {
    final s = snapshot;
    final myId = myUserId;
    if (s == null ||
        myId == null ||
        phase != OnlineMatchPhase.playing ||
        isViewingHistory) {
      return false;
    }
    return s.state.currentPlayer == myId;
  }
}
