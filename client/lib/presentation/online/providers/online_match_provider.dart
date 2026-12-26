import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'package:client/core/config/env_config.dart';
import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/services/backend_api_client.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/data/services/online_ws_service.dart';

enum OnlineMatchPhase { idle, connecting, queued, playing, finished }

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
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }

  bool get isViewingHistory =>
      viewIndex != null && history.isNotEmpty && viewIndex! < history.length;

  int get effectiveViewIndex =>
      isViewingHistory ? viewIndex! : (history.isEmpty ? 0 : history.length - 1);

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

final onlineWsServiceProvider = Provider<OnlineWsService>((ref) {
  final service = OnlineWsService();
  ref.onDispose(service.dispose);
  return service;
});

final onlineMatchProvider =
    StateNotifierProvider<OnlineMatchNotifier, OnlineMatchState>((ref) {
      return OnlineMatchNotifier(ref, ref.watch(onlineWsServiceProvider));
    });

class OnlineMatchNotifier extends StateNotifier<OnlineMatchState> {
  final Ref _ref;
  final OnlineWsService _ws;
  StreamSubscription<OnlineWsEvent>? _eventSub;
  final List<List<GameState>> _frameQueue = [];
  bool _drainingFrames = false;
  OnlineMatchResult? _pendingResult;
  OnlineMatchSnapshot? _pendingFinalSnapshot;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 12;

  OnlineMatchNotifier(this._ref, this._ws) : super(const OnlineMatchState()) {
    _eventSub = _ws.events.listen(_handleEvent);
  }

  String? _currentAccessToken() {
    try {
      return _ref.read(supabaseClientProvider).auth.currentSession?.accessToken;
    } catch (e) {
      AppLogger.warn('OnlineMatchNotifier', 'Failed to read access token', error: e);
      return null;
    }
  }

  String? _currentUserId() {
    try {
      return _ref.read(supabaseClientProvider).auth.currentSession?.user.id;
    } catch (e) {
      AppLogger.warn('OnlineMatchNotifier', 'Failed to read user id', error: e);
      return null;
    }
  }

  Future<void> _connectSocket(String token) {
    return _ws.connect(
      wsBaseUrl: EnvConfig.backendWsUrl,
      accessToken: token,
      onError: (err) {
        if (!mounted) return;
        if (state.phase != OnlineMatchPhase.playing) {
          state = state.copyWith(errorMessage: () => 'Connection error: $err');
        }
      },
      onDone: () {
        if (!mounted) return;
        if (state.phase == OnlineMatchPhase.playing) {
          _scheduleReconnect();
        } else if (state.phase == OnlineMatchPhase.queued ||
            state.phase == OnlineMatchPhase.connecting) {
          state = state.copyWith(
            phase: OnlineMatchPhase.idle,
            errorMessage: () => 'Disconnected from matchmaking server.',
          );
        }
      },
    );
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempts = 0;
  }

  void _scheduleReconnect() {
    if (!mounted || state.phase != OnlineMatchPhase.playing) return;
    if (_reconnectTimer != null) return;
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      state = state.copyWith(
        isReconnecting: false,
        errorMessage: () => 'Unable to reconnect to match server.',
      );
      return;
    }

    _reconnectAttempts++;
    final delaySec = (_reconnectAttempts <= 3)
        ? (1 << (_reconnectAttempts - 1))
        : 6;
    state = state.copyWith(isReconnecting: true);

    _reconnectTimer = Timer(Duration(seconds: delaySec), () async {
      _reconnectTimer = null;
      if (!mounted || state.phase != OnlineMatchPhase.playing) return;
      final token = _currentAccessToken();
      if (token == null) {
        state = state.copyWith(isReconnecting: false);
        return;
      }
      try {
        await _connectSocket(token);
      } catch (e, st) {
        AppLogger.warn(
          'OnlineMatchNotifier',
          'Reconnect attempt $_reconnectAttempts failed',
          error: e,
          stackTrace: st,
        );
        _scheduleReconnect();
      }
    });
  }

  /// Checks if the signed-in user has an active online match on the server
  /// (e.g., after an unexpected close/relaunch) and reconnects to resume it.
  Future<bool> rejoinActiveMatch() async {
    if (state.phase == OnlineMatchPhase.playing ||
        state.phase == OnlineMatchPhase.queued ||
        state.phase == OnlineMatchPhase.connecting) {
      return false;
    }

    final token = _currentAccessToken();
    final userId = _currentUserId();
    if (token == null || userId == null) return false;

    try {
      final raw = await _ref.read(backendApiClientProvider).fetchActiveMatch();
      if (raw == null || !mounted) return false;

      final snap = OnlineMatchSnapshot.fromJson(raw);
      _cancelReconnect();
      _frameQueue.clear();
      _pendingResult = null;
      _pendingFinalSnapshot = null;

      state = state.copyWith(
        phase: OnlineMatchPhase.playing,
        myUserId: userId,
        snapshot: () => snap,
        displayState: () => snap.state,
        result: () => null,
        opponentDisconnected: false,
        opponentDisconnectDeadlineMs: 0,
        isReconnecting: false,
        history: [snap.state],
        viewIndex: () => null,
        errorMessage: () => null,
      );

      await _connectSocket(token);
      return true;
    } catch (e, st) {
      AppLogger.warn(
        'OnlineMatchNotifier',
        'Failed to rejoin active match',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  Future<void> startQueue({
    required OnlineMode mode,
    required OnlineGridOption grid,
    required OnlineTimeControl timeControl,
  }) async {
    final token = _currentAccessToken();
    final userId = _currentUserId();

    if (token == null || userId == null) {
      state = state.copyWith(
        phase: OnlineMatchPhase.idle,
        errorMessage: () => 'Sign in to play online.',
      );
      return;
    }

    _cancelReconnect();
    state = state.copyWith(
      phase: OnlineMatchPhase.connecting,
      myUserId: userId,
      errorMessage: () => null,
      result: () => null,
      opponentDisconnected: false,
      opponentDisconnectDeadlineMs: 0,
      isReconnecting: false,
    );

    try {
      if (!_ws.isConnected) {
        await _connectSocket(token);
      }

      if (!mounted || state.phase != OnlineMatchPhase.connecting) {
        return;
      }

      _ws.joinQueue(
        mode: mode.apiValue,
        rows: grid.rows,
        cols: grid.cols,
        turnSeconds: timeControl.seconds,
      );
    } catch (e) {
      state = state.copyWith(
        phase: OnlineMatchPhase.idle,
        errorMessage: () => 'Could not connect to server: $e',
      );
    }
  }

  void cancelQueue() {
    _ws.cancelQueue();
    state = state.copyWith(
      phase: OnlineMatchPhase.idle,
      queueSize: 0,
      errorMessage: () => null,
    );
  }

  void submitMove(int row, int col) {
    final snap = state.snapshot;
    if (snap == null || !state.isMyTurn || state.isAnimating) return;

    _ws.sendMove(
      matchId: snap.matchId,
      row: row,
      col: col,
      turnNumber: snap.state.turnCount,
    );
  }

  void resign() {
    final snap = state.snapshot;
    if (snap == null || state.phase != OnlineMatchPhase.playing) return;
    _ws.resign(snap.matchId);
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: () => null);
    }
  }

  void setViewIndex(int? index) {
    if (index == null || state.history.isEmpty) {
      state = state.copyWith(viewIndex: () => null);
      return;
    }
    final clamped = index.clamp(0, state.history.length - 1);
    if (clamped >= state.history.length - 1) {
      state = state.copyWith(viewIndex: () => null);
    } else {
      state = state.copyWith(viewIndex: () => clamped);
    }
  }

  void jumpToStart() => setViewIndex(0);

  void stepBackward() {
    if (state.history.isEmpty) return;
    final current = state.effectiveViewIndex;
    if (current > 0) setViewIndex(current - 1);
  }

  void stepForward() {
    if (state.history.isEmpty) return;
    final current = state.effectiveViewIndex;
    if (current < state.history.length - 1) {
      setViewIndex(current + 1);
    } else {
      jumpToLive();
    }
  }

  void jumpToLive() => setViewIndex(null);

  void leaveMatch() {
    _cancelReconnect();
    _frameQueue.clear();
    _pendingResult = null;
    _pendingFinalSnapshot = null;
    state = OnlineMatchState(myUserId: state.myUserId);
  }

  void _handleEvent(OnlineWsEvent event) {
    if (!mounted) return;
    final payload = event.payload;

    switch (event.type) {
      case 'queue.status':
        final status = payload['status'] as String? ?? 'idle';
        final queueSize = payload['queue_size'] as int? ?? 0;
        if (state.phase == OnlineMatchPhase.playing ||
            state.phase == OnlineMatchPhase.finished) {
          return;
        }
        // Ignore the server's initial on-connect "idle" greeting while
        // startQueue() is connecting to immediately send queue.join.
        if (status == 'idle' && state.phase == OnlineMatchPhase.connecting) {
          state = state.copyWith(queueSize: queueSize);
          return;
        }
        state = state.copyWith(
          phase: status == 'queued'
              ? OnlineMatchPhase.queued
              : OnlineMatchPhase.idle,
          queueSize: queueSize,
        );
        break;

      case 'match.found':
      case 'match.state':
        final snap = OnlineMatchSnapshot.fromJson(
          payload['snapshot'] as Map<String, dynamic>,
        );
        _cancelReconnect();
        _frameQueue.clear();
        _pendingResult = null;
        _pendingFinalSnapshot = null;
        state = state.copyWith(
          phase: OnlineMatchPhase.playing,
          snapshot: () => snap,
          displayState: () => snap.state,
          result: () => null,
          opponentDisconnected: false,
          opponentDisconnectDeadlineMs: 0,
          isReconnecting: false,
          history: [snap.state],
          viewIndex: () => null,
          errorMessage: () => null,
        );
        break;

      case 'match.move_applied':
        final snap = OnlineMatchSnapshot.fromJson(
          payload['snapshot'] as Map<String, dynamic>,
        );
        final rawFrames = payload['frames'] as List<dynamic>? ?? const [];
        final frames = rawFrames
            .map((f) => parseServerGameState(f as Map<String, dynamic>))
            .toList();
        final nextHistory = List<GameState>.from(state.history);
        if (nextHistory.isEmpty ||
            nextHistory.last.turnCount != snap.state.turnCount) {
          nextHistory.add(snap.state);
        }
        state = state.copyWith(snapshot: () => snap, history: nextHistory);
        if (frames.isNotEmpty) {
          _frameQueue.add(frames);
          _drainFrames();
        } else {
          state = state.copyWith(displayState: () => snap.state);
        }
        break;

      case 'match.opponent_disconnected':
        final graceSeconds = payload['grace_seconds'] as int? ?? 45;
        state = state.copyWith(
          opponentDisconnected: true,
          disconnectGraceSeconds: graceSeconds,
          opponentDisconnectDeadlineMs:
              DateTime.now().millisecondsSinceEpoch + (graceSeconds * 1000),
        );
        break;

      case 'match.opponent_reconnected':
        state = state.copyWith(
          opponentDisconnected: false,
          opponentDisconnectDeadlineMs: 0,
        );
        break;

      case 'match.over':
        final res = OnlineMatchResult.fromJson(
          payload['result'] as Map<String, dynamic>,
        );
        final snap = payload['snapshot'] is Map<String, dynamic>
            ? OnlineMatchSnapshot.fromJson(
                payload['snapshot'] as Map<String, dynamic>,
              )
            : state.snapshot;
        _ref.invalidate(userProfileProvider);

        // Let any in-flight chain reaction finish before showing the result overlay.
        if (_drainingFrames || _frameQueue.isNotEmpty || state.isAnimating) {
          _pendingResult = res;
          _pendingFinalSnapshot = snap;
          return;
        }

        _applyMatchOver(res, snap);
        break;

      case 'error':
        final msg = payload['message'] as String? ?? 'Server error';
        state = state.copyWith(
          phase: state.phase == OnlineMatchPhase.connecting
              ? OnlineMatchPhase.idle
              : state.phase,
          errorMessage: () => msg,
        );
        break;
    }
  }

  void _applyMatchOver(OnlineMatchResult res, OnlineMatchSnapshot? snap) {
    _cancelReconnect();
    _pendingResult = null;
    _pendingFinalSnapshot = null;
    state = state.copyWith(
      phase: OnlineMatchPhase.finished,
      snapshot: () => snap,
      displayState: () => snap?.state ?? state.displayState,
      result: () => res,
      opponentDisconnected: false,
      opponentDisconnectDeadlineMs: 0,
      isReconnecting: false,
      isAnimating: false,
    );
  }

  Future<void> _drainFrames() async {
    if (_drainingFrames) return;
    _drainingFrames = true;
    state = state.copyWith(isAnimating: true);

    while (_frameQueue.isNotEmpty && mounted) {
      final frames = _frameQueue.removeAt(0);
      for (int i = 0; i < frames.length; i++) {
        if (!mounted) break;
        state = state.copyWith(displayState: () => frames[i]);
        if (i == 0) {
          await Future.delayed(const Duration(milliseconds: 100));
        } else if (i.isOdd) {
          await Future.delayed(const Duration(milliseconds: 350));
        } else {
          await Future.delayed(const Duration(milliseconds: 100));
        }
      }
    }

    _drainingFrames = false;
    if (!mounted) return;

    final pendingResult = _pendingResult;
    if (pendingResult != null) {
      // Brief pause on the settled winning board before showing the BP overlay.
      await Future.delayed(const Duration(milliseconds: 550));
      if (!mounted || _pendingResult == null) return;
      _applyMatchOver(pendingResult, _pendingFinalSnapshot ?? state.snapshot);
      return;
    }

    state = state.copyWith(isAnimating: false);
  }

  @override
  void dispose() {
    _cancelReconnect();
    _eventSub?.cancel();
    super.dispose();
  }
}
