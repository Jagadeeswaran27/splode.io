import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/social_service.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';

final socialServiceProvider = Provider<SocialService>((ref) {
  SupabaseClient? cachedClient;
  return SocialService(
    clientProvider: () {
      final existing = cachedClient;
      if (existing != null) return existing;
      final client = ref.read(supabaseClientProvider);
      cachedClient = client;
      return client;
    },
  );
});

/// Extracts a readable error message from Supabase RPC exceptions.
String _friendlySocialError(Object error, String fallback) {
  if (error is PostgrestException && error.message.trim().isNotEmpty) {
    return error.message.trim();
  }
  return fallback;
}

class SocialState {
  final SocialSnapshot snapshot;
  final bool hasLoaded;
  final bool isLoading;
  final String? errorMessage;
  final Set<String> busyIds;
  final String searchQuery;
  final List<PlayerSearchResult> searchResults;
  final bool isSearching;
  final String? searchError;

  const SocialState({
    this.snapshot = const SocialSnapshot(),
    this.hasLoaded = false,
    this.isLoading = false,
    this.errorMessage,
    this.busyIds = const {},
    this.searchQuery = '',
    this.searchResults = const [],
    this.isSearching = false,
    this.searchError,
  });

  int get incomingCount => snapshot.incomingRequests.length;

  SocialState copyWith({
    SocialSnapshot? snapshot,
    bool? hasLoaded,
    bool? isLoading,
    String? Function()? errorMessage,
    Set<String>? busyIds,
    String? searchQuery,
    List<PlayerSearchResult>? searchResults,
    bool? isSearching,
    String? Function()? searchError,
  }) {
    return SocialState(
      snapshot: snapshot ?? this.snapshot,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      busyIds: busyIds ?? this.busyIds,
      searchQuery: searchQuery ?? this.searchQuery,
      searchResults: searchResults ?? this.searchResults,
      isSearching: isSearching ?? this.isSearching,
      searchError: searchError != null ? searchError() : this.searchError,
    );
  }
}

/// Riverpod 3 [Notifier] managing friends, pending requests, blocks, and search.
class SocialNotifier extends Notifier<SocialState> {
  late SocialService _service;
  int _generation = 0;
  int _searchGeneration = 0;
  void Function()? _unsubscribeRealtime;
  Timer? _realtimeDebounce;

  @override
  SocialState build() {
    _service = ref.watch(socialServiceProvider);
    final buildGen = ++_generation;

    _disposeRealtime();
    ref.onDispose(_disposeRealtime);

    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const SocialState();
    }

    _attachRealtime(user.id);

    Future.microtask(() {
      if (ref.mounted && buildGen == _generation) {
        refresh();
      }
    });

    return const SocialState(isLoading: true);
  }

  void _attachRealtime(String userId) {
    try {
      _unsubscribeRealtime = _service.subscribeToFriendships(
        userId: userId,
        onChange: _scheduleRealtimeRefresh,
        onDelete: (deletedId) {
          if (deletedId != null &&
              state.snapshot.containsFriendshipId(deletedId)) {
            _scheduleRealtimeRefresh();
          }
        },
      );
    } catch (e, st) {
      AppLogger.warn(
        'SocialNotifier',
        'Failed to subscribe to friendship updates',
        error: e,
        stackTrace: st,
      );
    }
  }

  void _scheduleRealtimeRefresh() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!ref.mounted) return;
      _reloadAfterMutation();
    });
  }

  void _disposeRealtime() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = null;
    _unsubscribeRealtime?.call();
    _unsubscribeRealtime = null;
  }

  Future<void> refresh() async {
    final user = ref.read(currentUserProvider);
    if (user == null || !ref.mounted) return;

    final gen = ++_generation;
    state = state.copyWith(isLoading: true, errorMessage: () => null);

    try {
      final snapshot = await _service.fetchSnapshot();
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        snapshot: snapshot,
        hasLoaded: true,
        isLoading: false,
        errorMessage: () => null,
      );
    } catch (e, st) {
      AppLogger.warn(
        'SocialNotifier',
        'Failed to load social snapshot',
        error: e,
        stackTrace: st,
      );
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        hasLoaded: true,
        isLoading: false,
        errorMessage: () =>
            _friendlySocialError(e, 'Could not load friends right now.'),
      );
    }
  }

  Future<void> searchPlayers(String query) async {
    final trimmed = query.trim();
    final gen = ++_searchGeneration;

    if (trimmed.length < 2) {
      state = state.copyWith(
        searchQuery: trimmed,
        searchResults: const [],
        isSearching: false,
        searchError: () => null,
      );
      return;
    }

    state = state.copyWith(
      searchQuery: trimmed,
      isSearching: true,
      searchError: () => null,
    );

    try {
      final results = await _service.searchPlayers(trimmed);
      if (!ref.mounted || gen != _searchGeneration) return;
      state = state.copyWith(
        searchResults: results,
        isSearching: false,
        searchError: () => null,
      );
    } catch (e, st) {
      AppLogger.warn(
        'SocialNotifier',
        'Failed to search players',
        error: e,
        stackTrace: st,
      );
      if (!ref.mounted || gen != _searchGeneration) return;
      state = state.copyWith(
        isSearching: false,
        searchError: () => _friendlySocialError(e, 'Search failed. Try again.'),
      );
    }
  }

  void clearSearch() {
    _searchGeneration++;
    state = state.copyWith(
      searchQuery: '',
      searchResults: const [],
      isSearching: false,
      searchError: () => null,
    );
  }

  Future<({String? status, String? error})> sendRequest(
    String targetUserId,
  ) async {
    return _runBusy(targetUserId, () async {
      final status = await _service.sendFriendRequest(targetUserId);
      await _reloadAfterMutation();
      return status;
    }, 'Could not send friend request.');
  }

  Future<({String? status, String? error})> respondRequest({
    required String friendshipId,
    required String userId,
    required bool accept,
  }) async {
    return _runBusy(userId, () async {
      final status = await _service.respondFriendRequest(
        friendshipId: friendshipId,
        accept: accept,
      );
      await _reloadAfterMutation();
      return status;
    }, 'Could not update friend request.');
  }

  Future<({String? status, String? error})> cancelRequest({
    required String friendshipId,
    required String userId,
  }) async {
    return _runBusy(userId, () async {
      await _service.cancelFriendRequest(friendshipId);
      await _reloadAfterMutation();
      return 'cancelled';
    }, 'Could not cancel request.');
  }

  Future<({String? status, String? error})> removeFriend(
    String friendUserId,
  ) async {
    return _runBusy(friendUserId, () async {
      await _service.removeFriend(friendUserId);
      await _reloadAfterMutation();
      return 'removed';
    }, 'Could not remove friend.');
  }

  Future<({String? status, String? error})> blockUser(
    String targetUserId,
  ) async {
    return _runBusy(targetUserId, () async {
      await _service.blockUser(targetUserId);
      await _reloadAfterMutation();
      return 'blocked';
    }, 'Could not block player.');
  }

  Future<({String? status, String? error})> unblockUser(
    String targetUserId,
  ) async {
    return _runBusy(targetUserId, () async {
      await _service.unblockUser(targetUserId);
      await _reloadAfterMutation();
      return 'unblocked';
    }, 'Could not unblock player.');
  }

  Future<({String? status, String? error})> _runBusy(
    String id,
    Future<String> Function() action,
    String fallbackError,
  ) async {
    if (state.busyIds.contains(id)) return (status: null, error: null);
    state = state.copyWith(busyIds: {...state.busyIds, id});
    try {
      final status = await action();
      return (status: status, error: null);
    } catch (e, st) {
      AppLogger.warn('SocialNotifier', fallbackError, error: e, stackTrace: st);
      return (status: null, error: _friendlySocialError(e, fallbackError));
    } finally {
      if (ref.mounted) {
        final next = {...state.busyIds}..remove(id);
        state = state.copyWith(busyIds: next);
      }
    }
  }

  Future<void> _reloadAfterMutation() async {
    await refresh();
    if (state.searchQuery.length >= 2 && ref.mounted) {
      await searchPlayers(state.searchQuery);
    }
  }
}

final socialProvider = NotifierProvider<SocialNotifier, SocialState>(
  SocialNotifier.new,
);

/// Head-to-head online match record against an accepted friend.
final friendH2hStatsProvider = FutureProvider.autoDispose
    .family<FriendH2hStats, String>((ref, friendUserId) async {
      final user = ref.watch(currentUserProvider);
      if (user == null) return const FriendH2hStats();
      return ref.watch(socialServiceProvider).fetchFriendH2hStats(friendUserId);
    });

/// Friends Leaderboard (self + accepted friends, sorted by BP).
/// Auto-refreshes whenever the friend count changes.
final friendsLeaderboardProvider =
    FutureProvider.autoDispose<List<FriendLeaderboardEntry>>((ref) async {
      final user = ref.watch(currentUserProvider);
      if (user == null) return const [];
      ref.watch(socialProvider.select((s) => s.snapshot.friends.length));
      return ref.watch(socialServiceProvider).fetchFriendsLeaderboard();
    });
