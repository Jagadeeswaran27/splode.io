import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/config/env_config.dart';
import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/services/backend_api_client.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/online_ws_service.dart';
import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_emote.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/models/online_match_state.dart';
import 'package:client/presentation/online/models/online_queue_options.dart';
import 'package:client/presentation/settings/providers/settings_provider.dart';

export 'package:client/presentation/online/models/online_match_state.dart';

final onlineWsServiceProvider = Provider<OnlineWsService>((ref) {
  final service = OnlineWsService();
  ref.onDispose(service.dispose);
  return service;
});

final onlineMatchProvider =
    NotifierProvider<OnlineMatchNotifier, OnlineMatchState>(
      OnlineMatchNotifier.new,
    );

class OnlineMatchNotifier extends Notifier<OnlineMatchState> {
  late OnlineWsService _ws;
  StreamSubscription<OnlineWsEvent>? _eventSub;
  final List<List<GameState>> _frameQueue = [];
  bool _drainingFrames = false;
  OnlineMatchResult? _pendingResult;
  OnlineMatchSnapshot? _pendingFinalSnapshot;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 12;
  static const Duration _emoteCooldown = Duration(milliseconds: 1500);
  static const String _sessionReplacedMessage =
      'Your account was connected from another device.';
  static const String _matchmakingReplacedMessage =
      'Search canceled — account active on another device.';
  DateTime? _lastEmoteSentAt;
  bool _sessionReplaced = false;
  final Map<int, Timer> _emoteClearTimers = {};
  int _emoteSeq = 0;

  void _clearAllEmoteTimers() {
    for (final timer in _emoteClearTimers.values) {
      timer.cancel();
    }
    _emoteClearTimers.clear();
  }

  @override
  OnlineMatchState build() {
    _ws = ref.watch(onlineWsServiceProvider);
    _eventSub?.cancel();
    _eventSub = _ws.events.listen(_handleEvent);
    ref.listen<bool>(
      settingsProvider.select((s) => s.emotesEnabled),
      (_, enabled) {
        if (!enabled && state.activeEmotes.isNotEmpty) {
          _clearAllEmoteTimers();
          state = state.copyWith(activeEmotes: const []);
        }
      },
    );
    ref.listen<AsyncValue<bool>>(connectivityProvider, (prev, next) {
      if (next.value != false || prev?.value == false) return;
      if (state.phase == OnlineMatchPhase.connecting ||
          state.phase == OnlineMatchPhase.queued) {
        _ws.cancelQueue();
        state = state.copyWith(
          phase: OnlineMatchPhase.idle,
          queueSize: 0,
          errorMessage: () => 'Internet disconnected. Search canceled.',
        );
      }
    });
    ref.onDispose(() {
      _cancelReconnect();
      _clearAllEmoteTimers();
      _eventSub?.cancel();
    });
    return const OnlineMatchState();
  }

  String? _currentAccessToken() {
    try {
      return ref.read(supabaseClientProvider).auth.currentSession?.accessToken;
    } catch (e) {
      AppLogger.warn(
        'OnlineMatchNotifier',
        'Failed to read access token',
        error: e,
      );
      return null;
    }
  }

  String? _currentUserId() {
    try {
      return ref.read(supabaseClientProvider).auth.currentSession?.user.id;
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
        if (!ref.mounted || _sessionReplaced) return;
        if (state.phase == OnlineMatchPhase.connecting ||
            state.phase == OnlineMatchPhase.queued) {
          state = state.copyWith(errorMessage: () => 'Connection error: $err');
        }
      },
      onDone: () {
        if (!ref.mounted) return;
        if (_ws.wasAccountDeleted) {
          _handleSessionReplaced('Your account has been deleted.');
          return;
        }
        if (_sessionReplaced || _ws.wasReplacedByAnotherSession) {
          _handleSessionReplaced();
          return;
        }
        if (state.phase == OnlineMatchPhase.playing) {
          _scheduleReconnect();
        } else if (state.phase == OnlineMatchPhase.queued ||
            state.phase == OnlineMatchPhase.connecting) {
          state = state.copyWith(
            phase: OnlineMatchPhase.idle,
            queueSize: 0,
            errorMessage: () => 'Disconnected from matchmaking server.',
          );
        }
      },
    );
  }

  void _handleSessionReplaced([String? message]) {
    _sessionReplaced = true;
    _cancelReconnect();
    final text = message?.trim().isNotEmpty == true
        ? message!.trim()
        : _sessionReplacedMessage;

    if (state.phase == OnlineMatchPhase.connecting ||
        state.phase == OnlineMatchPhase.queued) {
      state = state.copyWith(
        phase: OnlineMatchPhase.idle,
        queueSize: 0,
        isReconnecting: false,
        errorMessage: () => _matchmakingReplacedMessage,
      );
    } else if (state.phase == OnlineMatchPhase.playing) {
      state = state.copyWith(
        isReconnecting: false,
        errorMessage: () => text,
      );
    }
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempts = 0;
  }

  void _scheduleReconnect() {
    if (!ref.mounted || state.phase != OnlineMatchPhase.playing) return;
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
      if (!ref.mounted || state.phase != OnlineMatchPhase.playing) return;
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
      final raw = await ref.read(backendApiClientProvider).fetchActiveMatch();
      if (raw == null || !ref.mounted) return false;

      final snap = OnlineMatchSnapshot.fromJson(raw);
      _cancelReconnect();
      _frameQueue.clear();
      _pendingResult = null;
      _pendingFinalSnapshot = null;

      _cancelReconnect();
      _sessionReplaced = false;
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
    _sessionReplaced = false;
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
      if (!_ws.isConnected) await _connectSocket(token);
      if (!ref.mounted || state.phase != OnlineMatchPhase.connecting) return;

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
    final myUserId = state.myUserId;
    if (snap == null || myUserId == null || !state.isMyTurn || state.isAnimating) {
      return;
    }
    if (!GameEngine.isValidMove(snap.state, row, col, myUserId)) {
      return;
    }

    _ws.sendMove(
      matchId: snap.matchId,
      row: row,
      col: col,
      turnNumber: snap.state.turnCount,
    );
  }

  void resign() {
    final snap = state.snapshot;
    if (snap == null ||
        state.phase != OnlineMatchPhase.playing ||
        state.isSpectating) {
      return;
    }
    _ws.resign(snap.matchId);
  }

  /// Ensures the shared WebSocket connection is open for custom room flows.
  Future<bool> ensureConnected() async {
    final token = _currentAccessToken();
    final userId = _currentUserId();
    if (token == null || userId == null) {
      state = state.copyWith(errorMessage: () => 'Sign in to play online.');
      return false;
    }
    if (state.myUserId != userId) {
      state = state.copyWith(myUserId: userId);
    }
    if (_ws.isConnected) return true;
    await _connectSocket(token);
    return _ws.isConnected;
  }

  void clearNotice() {
    if (state.noticeMessage != null) {
      state = state.copyWith(noticeMessage: () => null);
    }
  }

  /// Sends a quick emote over the active match socket (throttled to 1 / 1.5s).
  bool sendEmote(MatchEmote emote) {
    if (!ref.read(settingsProvider).emotesEnabled) return false;
    final snap = state.snapshot;
    if (snap == null || state.phase != OnlineMatchPhase.playing) return false;
    final now = DateTime.now();
    final last = _lastEmoteSentAt;
    if (last != null && now.difference(last) < _emoteCooldown) {
      return false;
    }
    _lastEmoteSentAt = now;
    _ws.sendEmote(matchId: snap.matchId, emoteId: emote.id);
    return true;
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
    state = state.copyWith(
      viewIndex: () => clamped >= state.history.length - 1 ? null : clamped,
    );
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
    _clearAllEmoteTimers();
    _frameQueue.clear();
    _pendingResult = null;
    _pendingFinalSnapshot = null;
    state = OnlineMatchState(myUserId: state.myUserId);
  }

  void _handleEvent(OnlineWsEvent event) {
    if (!ref.mounted) return;
    final payload = event.payload;

    switch (event.type) {
      case 'queue.status':
        final status = payload['status'] as String? ?? 'idle';
        final queueSize = payload['queue_size'] as int? ?? 0;
        if (state.phase == OnlineMatchPhase.playing ||
            state.phase == OnlineMatchPhase.finished) {
          return;
        }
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
          myUserId: _currentUserId() ?? state.myUserId,
          snapshot: () => snap,
          displayState: () => snap.state,
          result: () => null,
          opponentDisconnected: false,
          opponentDisconnectDeadlineMs: 0,
          disconnectedDeadlinesMs: snap.disconnectedDeadlinesMs,
          isReconnecting: false,
          history: [snap.state],
          viewIndex: () => null,
          errorMessage: () => null,
          noticeMessage: () => null,
        );
        break;

      case 'match.move_applied':
        final snap = OnlineMatchSnapshot.fromJson(
          payload['snapshot'] as Map<String, dynamic>,
        );
        if (state.snapshot != null && snap.matchId != state.snapshot!.matchId) {
          return;
        }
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

      case 'match.player_eliminated':
        final elimUserId = payload['user_id'] as String?;
        final reason = payload['reason'] as String? ?? 'timeout';
        final snap = OnlineMatchSnapshot.fromJson(
          payload['snapshot'] as Map<String, dynamic>,
        );
        if (state.snapshot != null && snap.matchId != state.snapshot!.matchId) {
          return;
        }
        final nextHistory = List<GameState>.from(state.history);
        if (nextHistory.isEmpty ||
            nextHistory.last != snap.state) {
          nextHistory.add(snap.state);
        }
        String name = 'A player';
        for (final p in snap.players) {
          if (p.userId == elimUserId) {
            name = elimUserId == state.myUserId ? 'You' : p.username;
            break;
          }
        }
        final reasonText = switch (reason) {
          'timeout' => 'ran out of time',
          'abandon' => 'failed to reconnect',
          'resign' => 'resigned',
          _ => 'was eliminated',
        };
        final nextDeadlines = Map<String, int>.from(state.disconnectedDeadlinesMs);
        if (elimUserId != null) {
          nextDeadlines.remove(elimUserId);
        }
        state = state.copyWith(
          snapshot: () => snap,
          displayState: () => snap.state,
          history: nextHistory,
          disconnectedDeadlinesMs: nextDeadlines,
          opponentDisconnected: nextDeadlines.isNotEmpty,
          noticeMessage: () => '$name $reasonText.',
        );
        break;

      case 'match.opponent_disconnected':
        final eventMatchId = payload['match_id'] as String?;
        if (eventMatchId != null &&
            state.snapshot != null &&
            eventMatchId != state.snapshot!.matchId) {
          return;
        }
        final graceSeconds = payload['grace_seconds'] as int? ?? 45;
        final droppedUserId = payload['user_id'] as String?;
        final rawDeadline = payload['deadline_ms'] as int?;
        final deadline = rawDeadline ??
            DateTime.now().millisecondsSinceEpoch + (graceSeconds * 1000);
        final nextDeadlines = Map<String, int>.from(state.disconnectedDeadlinesMs);
        if (droppedUserId != null) {
          nextDeadlines[droppedUserId] = deadline;
        }
        state = state.copyWith(
          opponentDisconnected: true,
          disconnectGraceSeconds: graceSeconds,
          opponentDisconnectDeadlineMs: deadline,
          disconnectedDeadlinesMs: nextDeadlines,
        );
        break;

      case 'match.opponent_reconnected':
        final eventMatchId = payload['match_id'] as String?;
        if (eventMatchId != null &&
            state.snapshot != null &&
            eventMatchId != state.snapshot!.matchId) {
          return;
        }
        final returnedUserId = payload['user_id'] as String?;
        final nextDeadlines = Map<String, int>.from(state.disconnectedDeadlinesMs);
        if (returnedUserId != null) {
          nextDeadlines.remove(returnedUserId);
        } else {
          nextDeadlines.clear();
        }
        state = state.copyWith(
          opponentDisconnected: nextDeadlines.isNotEmpty,
          opponentDisconnectDeadlineMs:
              nextDeadlines.isEmpty ? 0 : state.opponentDisconnectDeadlineMs,
          disconnectedDeadlinesMs: nextDeadlines,
        );
        break;

      case 'match.over':
        final res = OnlineMatchResult.fromJson(
          payload['result'] as Map<String, dynamic>,
        );
        if (state.snapshot != null && res.matchId != state.snapshot!.matchId) {
          return;
        }
        final snap = payload['snapshot'] is Map<String, dynamic>
            ? OnlineMatchSnapshot.fromJson(
                payload['snapshot'] as Map<String, dynamic>,
              )
            : state.snapshot;
        ref.invalidate(userProfileProvider);

        if (_drainingFrames || _frameQueue.isNotEmpty || state.isAnimating) {
          _pendingResult = res;
          _pendingFinalSnapshot = snap;
          return;
        }
        _applyMatchOver(res, snap);
        break;

      case 'match.emote':
        if (!ref.read(settingsProvider).emotesEnabled) return;
        final matchId = payload['match_id'] as String?;
        final userId = payload['user_id'] as String?;
        final emote = MatchEmote.fromId(payload['emote_id'] as String?);
        final snap = state.snapshot;
        if (snap == null ||
            matchId != snap.matchId ||
            userId == null ||
            emote == null) {
          return;
        }
        final event = ActiveEmoteEvent(
          seq: ++_emoteSeq,
          matchId: matchId!,
          userId: userId,
          emote: emote,
        );
        final next = List<ActiveEmoteEvent>.from(state.activeEmotes);
        // Replace an active bubble from the same sender so one player can't fill both slots.
        final existingIdx = next.indexWhere((e) => e.userId == userId);
        if (existingIdx >= 0) {
          _emoteClearTimers.remove(next[existingIdx].seq)?.cancel();
          next[existingIdx] = event;
        } else {
          next.add(event);
          while (next.length > 2) {
            final evicted = next.removeAt(0);
            _emoteClearTimers.remove(evicted.seq)?.cancel();
          }
        }
        state = state.copyWith(activeEmotes: next);
        _emoteClearTimers[event.seq] = Timer(
          const Duration(milliseconds: 2400),
          () {
            _emoteClearTimers.remove(event.seq);
            if (!ref.mounted) return;
            final remaining = state.activeEmotes
                .where((e) => e.seq != event.seq)
                .toList(growable: false);
            if (remaining.length != state.activeEmotes.length) {
              state = state.copyWith(activeEmotes: remaining);
            }
          },
        );
        break;

      case 'session.replaced':
        _handleSessionReplaced(payload['message'] as String?);
        break;

      case 'account.deleted':
        _handleSessionReplaced(
          payload['message'] as String? ?? 'Your account has been deleted.',
        );
        break;

      case 'error':
        final code = payload['code'] as String? ?? '';
        if (code == 'invalid_move') {
          break;
        }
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

    while (_frameQueue.isNotEmpty && ref.mounted) {
      final frames = _frameQueue.removeAt(0);
      final appSettings = ref.read(settingsProvider);
      for (int i = 0; i < frames.length; i++) {
        if (!ref.mounted) break;
        state = state.copyWith(displayState: () => frames[i]);
        final baseDelay = i == 0
            ? const Duration(milliseconds: 100)
            : (i.isOdd
                  ? const Duration(milliseconds: 350)
                  : const Duration(milliseconds: 100));
        await Future.delayed(appSettings.scaleDuration(baseDelay));
      }
    }

    _drainingFrames = false;
    if (!ref.mounted) return;

    final pendingResult = _pendingResult;
    if (pendingResult != null) {
      await Future.delayed(
        ref.read(settingsProvider).scaleDuration(
          const Duration(milliseconds: 550),
        ),
      );
      if (!ref.mounted || _pendingResult == null) return;
      _applyMatchOver(pendingResult, _pendingFinalSnapshot ?? state.snapshot);
      return;
    }

    state = state.copyWith(isAnimating: false);
  }
}
