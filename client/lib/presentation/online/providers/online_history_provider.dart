import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/online_history_service.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/online/models/online_history_models.dart';

const int onlineHistoryPageSize = 20;

final onlineHistoryServiceProvider = Provider<OnlineHistoryService>(
  (ref) => OnlineHistoryService(
    clientProvider: () => ref.read(supabaseClientProvider),
  ),
);

/// Paginated state for the authenticated player's online match archive.
class OnlineHistoryListState {
  final List<OnlineHistoryMatch> matches;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? error;
  final bool isOffline;

  const OnlineHistoryListState({
    this.matches = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.error,
    this.isOffline = false,
  });

  OnlineHistoryListState copyWith({
    List<OnlineHistoryMatch>? matches,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? Function()? error,
    bool? isOffline,
  }) {
    return OnlineHistoryListState(
      matches: matches ?? this.matches,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: error != null ? error() : this.error,
      isOffline: isOffline ?? this.isOffline,
    );
  }
}

class OnlineHistoryNotifier extends StateNotifier<OnlineHistoryListState> {
  final Ref _ref;
  int _generation = 0;

  OnlineHistoryNotifier(this._ref) : super(const OnlineHistoryListState()) {
    loadInitial();
  }

  Future<void> loadInitial() async {
    final user = _ref.read(currentUserProvider);
    final isOnline = _ref.read(connectivityProvider).value ?? true;

    if (user == null) {
      state = const OnlineHistoryListState();
      return;
    }

    if (!isOnline) {
      state = const OnlineHistoryListState(
        isOffline: true,
        error: 'Offline — connect to view online match history.',
      );
      return;
    }

    final gen = ++_generation;
    state = state.copyWith(
      isLoading: true,
      isLoadingMore: false,
      isOffline: false,
      error: () => null,
    );

    try {
      final page = await _ref
          .read(onlineHistoryServiceProvider)
          .fetchMatches(
            userId: user.id,
            limit: onlineHistoryPageSize,
            offset: 0,
          );
      if (gen != _generation) return;

      state = OnlineHistoryListState(
        matches: page,
        hasMore: page.length == onlineHistoryPageSize,
      );
    } catch (e, st) {
      AppLogger.error(
        'OnlineHistoryNotifier',
        'loadInitial failed',
        error: e,
        stackTrace: st,
      );
      if (gen != _generation) return;
      state = state.copyWith(
        isLoading: false,
        error: () => 'Failed to load online match history.',
      );
    }
  }

  Future<void> refresh() => loadInitial();

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;

    final user = _ref.read(currentUserProvider);
    final isOnline = _ref.read(connectivityProvider).value ?? true;
    if (user == null || !isOnline) return;

    final gen = _generation;
    final offset = state.matches.length;
    state = state.copyWith(isLoadingMore: true, error: () => null);

    try {
      final page = await _ref
          .read(onlineHistoryServiceProvider)
          .fetchMatches(
            userId: user.id,
            limit: onlineHistoryPageSize,
            offset: offset,
          );
      if (gen != _generation) return;

      final existingIds = state.matches.map((m) => m.id).toSet();
      final uniqueNew = page.where((m) => !existingIds.contains(m.id)).toList();

      state = state.copyWith(
        matches: [...state.matches, ...uniqueNew],
        isLoadingMore: false,
        hasMore: page.length == onlineHistoryPageSize,
      );
    } catch (e, st) {
      AppLogger.error(
        'OnlineHistoryNotifier',
        'loadMore failed',
        error: e,
        stackTrace: st,
      );
      if (gen != _generation) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: () => 'Failed to load more matches.',
      );
    }
  }
}

final onlineHistoryProvider =
    StateNotifierProvider.autoDispose<
      OnlineHistoryNotifier,
      OnlineHistoryListState
    >((ref) {
      ref.watch(currentUserProvider);
      ref.watch(connectivityProvider.select((async) => async.value));
      return OnlineHistoryNotifier(ref);
    });

/// Loads persisted moves for an archived match and reconstructs all settled
/// board states deterministically with [GameEngine].
final onlineMatchReplayProvider = FutureProvider.autoDispose
    .family<List<GameState>, OnlineHistoryMatch>((ref, match) async {
      final moves = await ref
          .read(onlineHistoryServiceProvider)
          .fetchMatchMoves(match.id);
      return OnlineHistoryService.reconstructHistory(match, moves);
    });
