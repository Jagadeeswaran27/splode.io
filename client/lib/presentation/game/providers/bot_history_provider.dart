import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/archive_filters.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';

const int botHistoryPageSize = 20;

typedef BotHistoryRemoteFetcher = Future<List<BotMatchRecord>> Function({
  required String userId,
  required int limit,
  required int offset,
  BotHistoryFilter filter,
});

final botHistoryServiceProvider = Provider((ref) => BotHistoryService());

/// Injectable remote page fetcher for `bot_match_history` (summary columns only;
/// `moves` is lazy-loaded when a specific match replay is opened).
final botHistoryRemoteFetcherProvider = Provider<BotHistoryRemoteFetcher>((ref) {
  return ({
    required String userId,
    required int limit,
    required int offset,
    BotHistoryFilter filter = const BotHistoryFilter(),
  }) async {
    var query = ref
        .read(supabaseClientProvider)
        .from('bot_match_history')
        .select(
          'id, difficulty, result, played_at, rows, cols, is_ranked, bp_delta, turn_count',
        )
        .eq('user_id', userId);

    if (filter.difficulty != null) {
      query = query.eq('difficulty', filter.difficulty!);
    }
    if (filter.result.value != null) {
      query = query.eq('result', filter.result.value!);
    }
    if (filter.mode.isRanked != null) {
      query = query.eq('is_ranked', filter.mode.isRanked!);
    }
    final range = filter.resolveDateRange();
    if (range.from != null) {
      query = query.gte('played_at', range.from!.toIso8601String());
    }
    if (range.to != null) {
      query = query.lte('played_at', range.to!.toIso8601String());
    }

    final response = await query
        .order('played_at', ascending: false)
        .range(offset, offset + limit - 1);

    return (response as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(BotMatchRecord.fromJson)
        .toList();
  };
});

typedef BotMatchMovesFetcher = Future<List<BotMatchMove>> Function(
  String recordId,
);

/// Lazy-loads `moves` for a single `bot_match_history` row when replay opens.
final botMatchMovesFetcherProvider = Provider<BotMatchMovesFetcher>((ref) {
  return (String recordId) async {
    final response = await ref
        .read(supabaseClientProvider)
        .from('bot_match_history')
        .select('moves')
        .eq('id', recordId)
        .single();

    final rawMoves = response['moves'];
    if (rawMoves is! List) return const <BotMatchMove>[];
    return rawMoves
        .whereType<Map>()
        .map((m) => BotMatchMove.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  };
});

/// Reconstructs board states for a specific [BotMatchRecord], lazy-fetching
/// `moves` from Supabase when not already in memory (e.g. unsynced offline games).
final botMatchReplayProvider = FutureProvider.autoDispose
    .family<List<GameState>, BotMatchRecord>((ref, record) async {
      if (record.moves.isNotEmpty) {
        return record.reconstructHistory();
      }
      final id = record.id;
      if (id == null || id.isEmpty) {
        return const [];
      }
      final moves = await ref.read(botMatchMovesFetcherProvider)(id);
      return record.copyWith(moves: moves).reconstructHistory();
    });

final botHistorySyncProvider = Provider<void>((ref) {
  ref.listen<AsyncValue<bool>>(connectivityProvider, (previous, next) {
    if (next.value == true) {
      _syncOfflineMatches(ref);
    }
  });
});

Future<void> _syncOfflineMatches(Ref ref) async {
  final user = ref.read(currentUserProvider);
  if (user == null) return;

  final botHistoryService = ref.read(botHistoryServiceProvider);
  final records = await botHistoryService.getUnsyncedMatches();
  if (records.isEmpty) return;

  try {
    final payload = records
        .map(
          (r) => {
            'user_id': user.id,
            'difficulty': r.difficulty,
            'result': r.result,
            'played_at': r.playedAt.toIso8601String(),
            'rows': r.rows,
            'cols': r.cols,
            'is_ranked': r.isRanked,
            'turn_count': r.turnCount,
            'moves': r.moves.map((m) => m.toJson()).toList(),
          },
        )
        .toList();

    await ref
        .read(supabaseClientProvider)
        .from('bot_match_history')
        .insert(payload);

    await botHistoryService.clearSyncedMatches();
  } catch (e, st) {
    AppLogger.warn(
      'BotHistorySync',
      'Failed to sync offline bot matches; retaining locally',
      error: e,
      stackTrace: st,
    );
  }
}

class BotHistoryManager {
  final Ref ref;

  BotHistoryManager(this.ref);

  Future<int> recordMatch(
    String difficulty,
    String result, {
    bool isRanked = false,
    int? rows,
    int? cols,
    int turnCount = 0,
    List<BotMatchMove> moves = const [],
  }) async {
    final record = BotMatchRecord(
      difficulty: difficulty,
      result: result,
      playedAt: DateTime.now().toUtc(),
      rows: rows,
      cols: cols,
      isRanked: isRanked,
      turnCount: turnCount,
      moves: moves,
    );

    final isOnline = ref.read(connectivityProvider).value ?? false;
    final user = ref.read(currentUserProvider);

    if (isOnline && user != null) {
      try {
        final rawDelta = await ref
            .read(supabaseClientProvider)
            .rpc(
              'record_bot_match',
              params: {
                'p_difficulty': record.difficulty,
                'p_result': record.result,
                'p_is_ranked': isRanked,
                'p_played_at': record.playedAt.toIso8601String(),
                'p_rows': record.rows,
                'p_cols': record.cols,
                'p_turn_count': record.turnCount,
                'p_moves': record.moves.map((m) => m.toJson()).toList(),
              },
            );
        final bpChange = (rawDelta as num?)?.toInt() ?? 0;

        if (bpChange != 0) {
          ref.invalidate(userProfileProvider);
        }

        return bpChange;
      } catch (e, st) {
        AppLogger.warn(
          'BotHistoryManager',
          'Failed to record bot match remotely; saving offline',
          error: e,
          stackTrace: st,
        );
      }
    }

    await ref.read(botHistoryServiceProvider).saveOfflineMatch(record);
    return 0;
  }
}

final botHistoryManagerProvider = Provider((ref) => BotHistoryManager(ref));

/// Paginated & filterable state for VS Bot match history.
class BotHistoryListState {
  final List<BotMatchRecord> records;
  final BotHistoryFilter filter;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? error;

  const BotHistoryListState({
    this.records = const [],
    this.filter = const BotHistoryFilter(),
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.error,
  });

  BotHistoryListState copyWith({
    List<BotMatchRecord>? records,
    BotHistoryFilter? filter,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? Function()? error,
  }) {
    return BotHistoryListState(
      records: records ?? this.records,
      filter: filter ?? this.filter,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: error != null ? error() : this.error,
    );
  }
}

String _botRecordKey(BotMatchRecord r) =>
    r.id ?? '${r.playedAt.toIso8601String()}|${r.difficulty}|${r.result}';

/// Riverpod 3 [Notifier] managing paginated VS Bot history with separate
/// tracking for remote offset vs. local unsynced records.
class BotHistoryNotifier extends Notifier<BotHistoryListState> {
  int _generation = 0;
  int _remoteOffset = 0;

  @override
  BotHistoryListState build() {
    final buildGen = ++_generation;
    _remoteOffset = 0;
    ref.watch(currentUserProvider);
    ref.watch(connectivityProvider.select((async) => async.value));
    Future.microtask(() {
      if (ref.mounted && buildGen == _generation) {
        loadInitial();
      }
    });
    return const BotHistoryListState(isLoading: true);
  }

  void setFilter(BotHistoryFilter next) {
    if (next == state.filter) return;
    _remoteOffset = 0;
    state = BotHistoryListState(filter: next, isLoading: true);
    loadInitial();
  }

  void clearFilters() => setFilter(const BotHistoryFilter());

  Future<void> loadInitial() async {
    if (!ref.mounted) return;
    final gen = ++_generation;
    final activeFilter = state.filter;
    _remoteOffset = 0;
    state = state.copyWith(
      records: const [],
      isLoading: true,
      isLoadingMore: false,
      hasMore: false,
      error: () => null,
    );

    final botHistoryService = ref.read(botHistoryServiceProvider);
    final rawLocal = await botHistoryService.getUnsyncedMatches();
    if (!ref.mounted || gen != _generation) return;

    final localRecords = rawLocal
        .where(
          (r) => activeFilter.matchesFields(
            difficulty: r.difficulty,
            result: r.result,
            isRanked: r.isRanked,
            playedAt: r.playedAt,
          ),
        )
        .toList();

    final user = ref.read(currentUserProvider);
    final isOnline = ref.read(connectivityProvider).value ?? false;

    if (!isOnline || user == null) {
      localRecords.sort((a, b) => b.playedAt.compareTo(a.playedAt));
      state = BotHistoryListState(
        records: localRecords,
        filter: activeFilter,
        hasMore: false,
      );
      return;
    }

    try {
      final remoteRecords = await ref
          .read(botHistoryRemoteFetcherProvider)(
            userId: user.id,
            limit: botHistoryPageSize,
            offset: 0,
            filter: activeFilter,
          );
      if (!ref.mounted || gen != _generation) return;

      _remoteOffset = remoteRecords.length;

      final combined = [...remoteRecords, ...localRecords]
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));

      state = BotHistoryListState(
        records: combined,
        filter: activeFilter,
        hasMore: remoteRecords.length == botHistoryPageSize,
      );
    } catch (e, st) {
      AppLogger.error(
        'BotHistoryNotifier',
        'loadInitial failed',
        error: e,
        stackTrace: st,
      );
      if (!ref.mounted || gen != _generation) return;
      localRecords.sort((a, b) => b.playedAt.compareTo(a.playedAt));
      state = BotHistoryListState(
        records: localRecords,
        filter: activeFilter,
        hasMore: false,
        error: localRecords.isEmpty
            ? 'Failed to load bot match history.'
            : null,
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
    final isOnline = ref.read(connectivityProvider).value ?? false;
    if (!isOnline || user == null) return;

    final gen = _generation;
    final activeFilter = state.filter;
    final offset = _remoteOffset;
    state = state.copyWith(isLoadingMore: true, error: () => null);

    try {
      final remoteRecords = await ref
          .read(botHistoryRemoteFetcherProvider)(
            userId: user.id,
            limit: botHistoryPageSize,
            offset: offset,
            filter: activeFilter,
          );
      if (!ref.mounted || gen != _generation) return;

      _remoteOffset += remoteRecords.length;

      final existingKeys = state.records.map(_botRecordKey).toSet();
      final uniqueNew = remoteRecords
          .where((r) => !existingKeys.contains(_botRecordKey(r)))
          .toList();

      final combined = [...state.records, ...uniqueNew]
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));

      state = state.copyWith(
        records: combined,
        isLoadingMore: false,
        hasMore: remoteRecords.length == botHistoryPageSize,
      );
    } catch (e, st) {
      AppLogger.error(
        'BotHistoryNotifier',
        'loadMore failed',
        error: e,
        stackTrace: st,
      );
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: () => 'Failed to load more bot matches.',
      );
    }
  }
}

final botMatchHistoryProvider =
    NotifierProvider.autoDispose<BotHistoryNotifier, BotHistoryListState>(
      BotHistoryNotifier.new,
    );
