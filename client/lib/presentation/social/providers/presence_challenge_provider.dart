import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/config/env_config.dart';
import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/online_ws_service.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

class PresenceChallengeState {
  final Map<String, FriendPresenceStatus> statuses;
  final Map<String, DateTime> lastSeen;
  final ChallengeInvite? incomingChallenge;
  final OutgoingChallenge? outgoingChallenge;
  final String? noticeMessage;
  final int matchStartSignal;

  const PresenceChallengeState({
    this.statuses = const {},
    this.lastSeen = const {},
    this.incomingChallenge,
    this.outgoingChallenge,
    this.noticeMessage,
    this.matchStartSignal = 0,
  });

  FriendPresenceStatus statusFor(String userId) =>
      statuses[userId] ?? FriendPresenceStatus.offline;

  DateTime? lastSeenFor(String userId) => lastSeen[userId];

  PresenceChallengeState copyWith({
    Map<String, FriendPresenceStatus>? statuses,
    Map<String, DateTime>? lastSeen,
    ChallengeInvite? Function()? incomingChallenge,
    OutgoingChallenge? Function()? outgoingChallenge,
    String? Function()? noticeMessage,
    int? matchStartSignal,
  }) {
    return PresenceChallengeState(
      statuses: statuses ?? this.statuses,
      lastSeen: lastSeen ?? this.lastSeen,
      incomingChallenge: incomingChallenge != null
          ? incomingChallenge()
          : this.incomingChallenge,
      outgoingChallenge: outgoingChallenge != null
          ? outgoingChallenge()
          : this.outgoingChallenge,
      noticeMessage: noticeMessage != null
          ? noticeMessage()
          : this.noticeMessage,
      matchStartSignal: matchStartSignal ?? this.matchStartSignal,
    );
  }
}

/// Manages app-wide friend presence and casual friend duel challenges over the
/// single shared foreground Go WebSocket (`onlineWsServiceProvider`).
class PresenceChallengeNotifier extends Notifier<PresenceChallengeState> {
  late OnlineWsService _ws;
  StreamSubscription<OnlineWsEvent>? _eventSub;
  bool _isForeground = true;
  bool _connecting = false;
  bool _awaitingChallengeMatch = false;
  bool _sessionReplaced = false;

  @override
  PresenceChallengeState build() {
    _ws = ref.watch(onlineWsServiceProvider);
    _eventSub?.cancel();
    _eventSub = _ws.events.listen(_handleEvent);
    ref.onDispose(() => _eventSub?.cancel());

    // Re-subscribe whenever the signed-in user's accepted friends change.
    ref.listen<int>(
      socialProvider.select((s) => s.snapshot.friends.length),
      (_, _) {
        if (_ws.isConnected) {
          _ws.subscribePresence();
        }
      },
    );

    final user = ref.watch(currentUserProvider);
    if (user == null) {
      Future.microtask(() {
        if (ref.mounted && ref.read(currentUserProvider) == null) {
          _ws.disconnect();
        }
      });
      return const PresenceChallengeState();
    }

    Future.microtask(() {
      if (ref.mounted && _isForeground) {
        ensureConnected();
      }
    });

    return const PresenceChallengeState();
  }

  void setForeground(bool foreground) {
    _isForeground = foreground;
    if (!foreground) {
      _awaitingChallengeMatch = false;
      state = state.copyWith(
        statuses: const {},
        incomingChallenge: () => null,
        outgoingChallenge: () => null,
      );
      final phase = ref.read(onlineMatchProvider).phase;
      // Preserve live match socket briefly for OS transitions; otherwise drop
      // immediately so friends see us offline when backgrounded.
      if (phase != OnlineMatchPhase.playing) {
        _ws.disconnect();
      }
      return;
    }

    if (ref.read(currentUserProvider) != null) {
      ensureConnected();
    }
  }

  Future<void> ensureConnected() async {
    if (_connecting || !ref.mounted || !_isForeground) return;
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    if (_ws.isConnected) {
      _ws.subscribePresence();
      return;
    }

    String? token;
    try {
      token = ref.read(supabaseClientProvider).auth.currentSession?.accessToken;
    } catch (e) {
      AppLogger.warn(
        'PresenceChallengeNotifier',
        'Could not read access token for presence socket',
        error: e,
      );
      return;
    }
    if (token == null || token.isEmpty) return;

    _connecting = true;
    _sessionReplaced = false;
    try {
      await _ws.connect(
        wsBaseUrl: EnvConfig.backendWsUrl,
        accessToken: token,
        onError: (err) {
          AppLogger.warn(
            'PresenceChallengeNotifier',
            'Presence WS error',
            error: err,
          );
        },
        onDone: () {
          if (!ref.mounted) return;
          final replacedOrDeleted =
              _ws.wasReplacedByAnotherSession || _ws.wasAccountDeleted;
          final shouldNotify =
              !_sessionReplaced &&
              replacedOrDeleted &&
              ref.read(onlineMatchProvider).phase == OnlineMatchPhase.idle;
          if (replacedOrDeleted) {
            _sessionReplaced = true;
          }
          final msg = _ws.wasAccountDeleted
              ? 'Your account has been deleted.'
              : 'Your account was connected from another device.';
          state = state.copyWith(
            statuses: const {},
            incomingChallenge: () => null,
            outgoingChallenge: () => null,
            noticeMessage: shouldNotify ? () => msg : null,
          );
        },
      );
      if (ref.mounted && _ws.isConnected) {
        _ws.subscribePresence();
      }
    } catch (e, st) {
      AppLogger.warn(
        'PresenceChallengeNotifier',
        'Failed to connect presence WebSocket',
        error: e,
        stackTrace: st,
      );
    } finally {
      _connecting = false;
    }
  }

  Future<void> sendChallenge({
    required String targetUserId,
    required int rows,
    required int cols,
    required int turnSeconds,
  }) async {
    // Ensure OnlineMatchNotifier is mounted before match.found can arrive.
    ref.read(onlineMatchProvider);
    await ensureConnected();
    if (!_ws.isConnected) {
      state = state.copyWith(
        noticeMessage: () => 'Could not connect to game server.',
      );
      return;
    }
    _ws.sendChallenge(
      targetUserId: targetUserId,
      rows: rows,
      cols: cols,
      turnSeconds: turnSeconds,
    );
  }

  void respondIncoming({required bool accept}) {
    final invite = state.incomingChallenge;
    if (invite == null) return;
    if (accept) {
      // Ensure OnlineMatchNotifier is listening before match.found arrives.
      _awaitingChallengeMatch = true;
      ref.read(onlineMatchProvider);
    }
    _ws.respondChallenge(challengeId: invite.challengeId, accept: accept);
    state = state.copyWith(incomingChallenge: () => null);
  }

  void cancelOutgoing() {
    final ch = state.outgoingChallenge;
    if (ch == null) return;
    _awaitingChallengeMatch = false;
    _ws.cancelChallenge(ch.challengeId);
    state = state.copyWith(outgoingChallenge: () => null);
  }

  void clearNotice() {
    if (state.noticeMessage != null) {
      state = state.copyWith(noticeMessage: () => null);
    }
  }

  void _handleEvent(OnlineWsEvent event) {
    if (!ref.mounted) return;
    final payload = event.payload;

    switch (event.type) {
      case 'presence.snapshot':
        final raw = payload['statuses'];
        final next = <String, FriendPresenceStatus>{};
        if (raw is Map) {
          for (final entry in raw.entries) {
            final status = FriendPresenceStatus.fromApi(
              entry.value as String?,
            );
            if (status != FriendPresenceStatus.offline) {
              next['${entry.key}'] = status;
            }
          }
        }
        state = state.copyWith(statuses: next);
        break;

      case 'presence.update':
        final userId = payload['user_id'] as String?;
        if (userId == null || userId.isEmpty) return;
        final status = FriendPresenceStatus.fromApi(
          payload['status'] as String?,
        );
        final next = Map<String, FriendPresenceStatus>.from(state.statuses);
        final nextLastSeen = Map<String, DateTime>.from(state.lastSeen);
        if (status == FriendPresenceStatus.offline) {
          next.remove(userId);
          final rawMs = payload['last_seen_ms'];
          if (rawMs is num && rawMs > 0) {
            nextLastSeen[userId] = DateTime.fromMillisecondsSinceEpoch(
              rawMs.toInt(),
              isUtc: true,
            );
          }
        } else {
          next[userId] = status;
          nextLastSeen.remove(userId);
        }
        state = state.copyWith(statuses: next, lastSeen: nextLastSeen);
        break;

      case 'challenge.incoming':
        state = state.copyWith(
          incomingChallenge: () => ChallengeInvite.fromJson(payload),
        );
        break;

      case 'challenge.sent':
        _awaitingChallengeMatch = true;
        state = state.copyWith(
          outgoingChallenge: () => OutgoingChallenge.fromJson(payload),
        );
        break;

      case 'challenge.declined':
        final challengeId = payload['challenge_id'] as String?;
        final reason = payload['reason'] as String? ?? 'declined';
        final matchesIncoming =
            state.incomingChallenge?.challengeId == challengeId;
        final matchesOutgoing =
            state.outgoingChallenge?.challengeId == challengeId;
        if (!matchesIncoming && !matchesOutgoing) return;
        if (matchesOutgoing) _awaitingChallengeMatch = false;

        final notice = switch (reason) {
          'expired' => 'Friend duel challenge expired.',
          'cancelled' => matchesIncoming
              ? 'Challenge was cancelled.'
              : 'Challenge cancelled.',
          _ => 'Friend declined the duel challenge.',
        };

        state = state.copyWith(
          incomingChallenge: matchesIncoming ? () => null : null,
          outgoingChallenge: matchesOutgoing ? () => null : null,
          noticeMessage: () => notice,
        );
        break;

      case 'match.found':
        final hadChallenge = _awaitingChallengeMatch ||
            state.incomingChallenge != null ||
            state.outgoingChallenge != null;
        _awaitingChallengeMatch = false;
        if (hadChallenge) {
          state = state.copyWith(
            incomingChallenge: () => null,
            outgoingChallenge: () => null,
            matchStartSignal: state.matchStartSignal + 1,
          );
        }
        break;

      case 'session.replaced':
      case 'account.deleted':
        final shouldNotify =
            !_sessionReplaced &&
            ref.read(onlineMatchProvider).phase == OnlineMatchPhase.idle;
        _sessionReplaced = true;
        final fallback = event.type == 'account.deleted'
            ? 'Your account has been deleted.'
            : 'Your account was connected from another device.';
        final msg = payload['message'] as String?;
        state = state.copyWith(
          statuses: const {},
          incomingChallenge: () => null,
          outgoingChallenge: () => null,
          noticeMessage: shouldNotify
              ? () => (msg != null && msg.trim().isNotEmpty)
                    ? msg.trim()
                    : fallback
              : null,
        );
        break;

      case 'error':
        final code = payload['code'] as String? ?? '';
        if (code == 'not_friends' ||
            code == 'target_offline' ||
            code == 'target_busy' ||
            code == 'already_in_match' ||
            code == 'challenge_not_found' ||
            code == 'opponent_busy') {
          _awaitingChallengeMatch = false;
          state = state.copyWith(
            noticeMessage: () =>
                payload['message'] as String? ?? 'Challenge failed.',
            incomingChallenge: () => null,
            outgoingChallenge: () => null,
          );
        }
        break;
    }
  }
}

final presenceChallengeProvider =
    NotifierProvider<PresenceChallengeNotifier, PresenceChallengeState>(
      PresenceChallengeNotifier.new,
    );
