import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/online_history_service.dart';
import 'package:client/domain/models/archive_filters.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/online_history_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';

const int onlineHistoryPageSize = 20;

final onlineHistoryServiceProvider = Provider<OnlineHistoryService>(
  (ref) => OnlineHistoryService(
    clientProvider: () => ref.read(supabaseClientProvider),
  ),
);

/// Paginated & filterable state for the authenticated player's online archive.
class OnlineHistoryListState {
  final List<OnlineHistoryMatch> matches;
  final OnlineHistoryFilter filter;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? error;
  final bool isOffline;

  const OnlineHistoryListState({
    this.matches = const [],
    this.filter = const OnlineHistoryFilter(),
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.error,
    this.isOffline = false,
  });

  OnlineHistoryListState copyWith({
    List<OnlineHistoryMatch>? matches,
    OnlineHistoryFilter? filter,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? Function()? error,
    bool? isOffline,
  }) {
    return OnlineHistoryListState(
      matches: matches ?? this.matches,
      filter: filter ?? this.filter,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: error != null ? error() : this.error,
      isOffline: isOffline ?? this.isOffline,
    );
  }
}

/// Riverpod 3 [Notifier] managing cursor-paginated, searchable online history.
class OnlineHistoryNotifier extends Notifier<OnlineHistoryListState> {
  int _generation = 0;
  DateTime? _cursorEndedAt;
  String? _cursorId;

  @override
  OnlineHistoryListState build() {
    final buildGen = ++_generation;
    _cursorEndedAt = null;
    _cursorId = null;
    final user = ref.watch(currentUserProvider);
    final isOnline =
        ref.watch(connectivityProvider.select((async) => async.value)) ?? true;

    if (user == null) {
      return const OnlineHistoryListState();
    }
    if (!isOnline) {
      return const OnlineHistoryListState(
        isOffline: true,
        error: 'Offline — connect to view online match history.',
      );
    }

    Future.microtask(() {
      if (ref.mounted && buildGen == _generation) {
        loadInitial();
      }
    });
    return const OnlineHistoryListState(isLoading: true);
  }

  void setFilter(OnlineHistoryFilter next) {
    if (next == state.filter) return;
    _cursorEndedAt = null;
    _cursorId = null;
    state = OnlineHistoryListState(filter: next, isLoading: true);
    loadInitial();
  }

  void clearFilters() => setFilter(const OnlineHistoryFilter());

  void _updateCursor(List<OnlineHistoryMatch> page) {
    if (page.isEmpty) return;
    final last = page.last;
    if (last.endedAt != null) {
      _cursorEndedAt = last.endedAt;
      _cursorId = last.id;
    } else {
      _cursorEndedAt = null;
      _cursorId = null;
    }
  }

  Future<void> loadInitial() async {
    if (!ref.mounted) return;
    final user = ref.read(currentUserProvider);
    final isOnline = ref.read(connectivityProvider).value ?? true;
    final activeFilter = state.filter;

    if (user == null) {
      state = OnlineHistoryListState(filter: activeFilter);
      return;
    }

    if (!isOnline) {
      state = OnlineHistoryListState(
        filter: activeFilter,
        isOffline: true,
        error: 'Offline — connect to view online match history.',
      );
      return;
    }

    final gen = ++_generation;
    _cursorEndedAt = null;
    _cursorId = null;
    state = state.copyWith(
      matches: const [],
      isLoading: true,
      isLoadingMore: false,
      isOffline: false,
      hasMore: false,
      error: () => null,
    );

    try {
      final page = await ref
          .read(onlineHistoryServiceProvider)
          .fetchMatches(
            userId: user.id,
            limit: onlineHistoryPageSize,
            offset: 0,
            filter: activeFilter,
          );
      if (!ref.mounted || gen != _generation) return;

      _updateCursor(page);
      state = OnlineHistoryListState(
        matches: page,
        filter: activeFilter,
        hasMore: page.length == onlineHistoryPageSize,
      );
    } catch (e, st) {
      AppLogger.error(
        'OnlineHistoryNotifier',
        'loadInitial failed',
        error: e,
        stackTrace: st,
      );
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        isLoading: false,
        error: () => 'Failed to load online match history.',
      );
    }
  }

  Future<void> refresh() => loadInitial();

  Future<void> loadMore() async {
    if (!ref.mounted ||
        state.isLoading ||
        state.isLoadingMore ||
        !state.hasMore) {
      return;
    }

    final user = ref.read(currentUserProvider);
    final isOnline = ref.read(connectivityProvider).value ?? true;
    if (user == null || !isOnline) return;

    final gen = _generation;
    final activeFilter = state.filter;
    final useCursor = _cursorEndedAt != null && _cursorId != null;
    state = state.copyWith(isLoadingMore: true, error: () => null);

    try {
      final page = await ref
          .read(onlineHistoryServiceProvider)
          .fetchMatches(
            userId: user.id,
            limit: onlineHistoryPageSize,
            offset: useCursor ? 0 : state.matches.length,
            filter: activeFilter,
            cursorEndedAt: useCursor ? _cursorEndedAt : null,
            cursorId: useCursor ? _cursorId : null,
          );
      if (!ref.mounted || gen != _generation) return;

      final existingIds = state.matches.map((m) => m.id).toSet();
      final uniqueNew = page.where((m) => !existingIds.contains(m.id)).toList();

      _updateCursor(page);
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
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: () => 'Failed to load more matches.',
      );
    }
  }
}

final onlineHistoryProvider =
    NotifierProvider.autoDispose<OnlineHistoryNotifier, OnlineHistoryListState>(
      OnlineHistoryNotifier.new,
    );

/// Loads persisted moves for an archived match and reconstructs all settled
/// board states deterministically with [GameEngine].
final onlineMatchReplayProvider = FutureProvider.autoDispose
    .family<List<GameState>, OnlineHistoryMatch>((ref, match) async {
      final moves = await ref
          .read(onlineHistoryServiceProvider)
          .fetchMatchMoves(match.id, players: match.players);
      return OnlineHistoryService.reconstructHistory(match, moves);
    });
