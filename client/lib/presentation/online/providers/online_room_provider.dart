import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/services/backend_api_client.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/online_ws_service.dart';
import 'package:client/presentation/online/models/online_lobby_models.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';

export 'package:client/presentation/online/models/online_lobby_models.dart';

final onlineRoomProvider =
    NotifierProvider<OnlineRoomNotifier, OnlineLobbyState>(
      OnlineRoomNotifier.new,
    );

/// Manages unranked custom room creation, 5-digit code joining, and lobby sync.
class OnlineRoomNotifier extends Notifier<OnlineLobbyState> {
  late OnlineWsService _ws;
  StreamSubscription<OnlineWsEvent>? _eventSub;

  @override
  OnlineLobbyState build() {
    _ws = ref.watch(onlineWsServiceProvider);
    _eventSub?.cancel();
    _eventSub = _ws.events.listen(_handleEvent);
    ref.onDispose(() {
      _eventSub?.cancel();
    });
    return const OnlineLobbyState();
  }

  String? _currentUserId() {
    try {
      return ref.read(supabaseClientProvider).auth.currentSession?.user.id;
    } catch (e) {
      AppLogger.warn('OnlineRoomNotifier', 'Failed to read user id', error: e);
      return null;
    }
  }

  Future<void> createRoom({
    required int maxPlayers,
    required int rows,
    required int cols,
    required int turnSeconds,
  }) async {
    final userId = _currentUserId();
    if (userId == null) {
      state = state.copyWith(errorMessage: () => 'Sign in to create a room.');
      return;
    }

    state = state.copyWith(
      phase: OnlineLobbyPhase.connecting,
      myUserId: userId,
      errorMessage: () => null,
      closedReason: () => null,
    );

    try {
      final connected =
          await ref.read(onlineMatchProvider.notifier).ensureConnected();
      if (!connected || !ref.mounted) {
        state = state.copyWith(
          phase: OnlineLobbyPhase.idle,
          errorMessage: () => 'Could not connect to server.',
        );
        return;
      }
      _ws.createRoom(
        maxPlayers: maxPlayers,
        rows: rows,
        cols: cols,
        turnSeconds: turnSeconds,
      );
    } catch (e) {
      state = state.copyWith(
        phase: OnlineLobbyPhase.idle,
        errorMessage: () => 'Failed to create room: $e',
      );
    }
  }

  Future<void> joinRoom(String rawCode) async {
    final code = rawCode.trim();
    if (!RegExp(r'^\d{5}$').hasMatch(code)) {
      state = state.copyWith(
        errorMessage: () => 'Enter a valid 5-digit room code.',
      );
      return;
    }

    final userId = _currentUserId();
    if (userId == null) {
      state = state.copyWith(errorMessage: () => 'Sign in to join a room.');
      return;
    }

    state = state.copyWith(
      phase: OnlineLobbyPhase.connecting,
      myUserId: userId,
      errorMessage: () => null,
      closedReason: () => null,
    );

    try {
      final connected =
          await ref.read(onlineMatchProvider.notifier).ensureConnected();
      if (!connected || !ref.mounted) {
        state = state.copyWith(
          phase: OnlineLobbyPhase.idle,
          errorMessage: () => 'Could not connect to server.',
        );
        return;
      }
      _ws.joinRoom(code);
    } catch (e) {
      state = state.copyWith(
        phase: OnlineLobbyPhase.idle,
        errorMessage: () => 'Failed to join room: $e',
      );
    }
  }

  void leaveRoom() {
    _ws.leaveRoom();
    state = OnlineLobbyState(myUserId: state.myUserId);
  }

  void startRoom() {
    final lobby = state.lobby;
    if (lobby == null || !state.isHost || !lobby.canStart) return;
    _ws.startRoom(lobby.code);
  }

  Future<bool> rejoinActiveRoom() async {
    if (state.phase == OnlineLobbyPhase.inLobby && state.lobby != null) {
      return true;
    }
    final userId = _currentUserId();
    if (userId == null) return false;
    try {
      final raw = await ref.read(backendApiClientProvider).fetchActiveRoom();
      if (raw == null || !ref.mounted) return false;
      final snap = OnlineLobbySnapshot.fromJson(raw);
      if (state.phase == OnlineLobbyPhase.inLobby &&
          state.lobby?.code == snap.code) {
        return true;
      }
      state = state.copyWith(
        phase: OnlineLobbyPhase.inLobby,
        myUserId: userId,
        lobby: () => snap,
        errorMessage: () => null,
      );
      await ref.read(onlineMatchProvider.notifier).ensureConnected();
      return true;
    } catch (e, st) {
      AppLogger.warn(
        'OnlineRoomNotifier',
        'Failed to rejoin active room',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: () => null);
    }
  }

  void clearClosedReason() {
    if (state.closedReason != null) {
      state = state.copyWith(closedReason: () => null);
    }
  }

  void _handleEvent(OnlineWsEvent event) {
    if (!ref.mounted) return;
    final payload = event.payload;

    switch (event.type) {
      case 'room.updated':
        final rawLobby = payload['lobby'] as Map<String, dynamic>?;
        if (rawLobby == null) return;
        final snap = OnlineLobbySnapshot.fromJson(rawLobby);
        state = state.copyWith(
          phase: OnlineLobbyPhase.inLobby,
          myUserId: _currentUserId() ?? state.myUserId,
          lobby: () => snap,
          errorMessage: () => null,
        );
        break;

      case 'room.left':
        state = OnlineLobbyState(myUserId: state.myUserId);
        break;

      case 'room.closed':
        final reason = payload['reason'] as String? ?? 'expired';
        state = OnlineLobbyState(
          myUserId: state.myUserId,
          closedReason: reason == 'expired'
              ? 'Room expired due to inactivity.'
              : 'Room was closed.',
        );
        break;

      case 'match.found':
      case 'match.state':
        // Match started — clear waiting lobby state.
        if (state.phase != OnlineLobbyPhase.idle) {
          state = OnlineLobbyState(myUserId: state.myUserId);
        }
        break;

      case 'error':
        final code = payload['code'] as String? ?? '';
        if (code == 'already_in_room') {
          state = state.copyWith(
            phase: state.phase == OnlineLobbyPhase.connecting
                ? OnlineLobbyPhase.idle
                : state.phase,
            errorMessage: () => null,
          );
          unawaited(rejoinActiveRoom());
          break;
        }
        final isRoomError = code.contains('room') ||
            code == 'not_host' ||
            code == 'not_enough_players' ||
            code == 'ranked_not_allowed' ||
            code == 'profile_unavailable';
        if (isRoomError || state.phase == OnlineLobbyPhase.connecting) {
          state = state.copyWith(
            phase: state.phase == OnlineLobbyPhase.connecting
                ? OnlineLobbyPhase.idle
                : state.phase,
            errorMessage: () => payload['message'] as String? ?? 'Room error',
          );
        }
        break;
    }
  }
}
