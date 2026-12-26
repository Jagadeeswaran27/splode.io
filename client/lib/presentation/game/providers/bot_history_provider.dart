import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/bot_bp_rules.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';

const int botHistoryPageSize = 20;

typedef BotHistoryRemoteFetcher = Future<List<BotMatchRecord>> Function({
  required String userId,
  required int limit,
  required int offset,
});

final botHistoryServiceProvider = Provider((ref) => BotHistoryService());

/// Injectable remote page fetcher for `bot_match_history` (easy to stub in tests).
final botHistoryRemoteFetcherProvider = Provider<BotHistoryRemoteFetcher>((ref) {
  return ({
    required String userId,
    required int limit,
    required int offset,
  }) async {
    final response = await ref
        .read(supabaseClientProvider)
        .from('bot_match_history')
        .select()
        .eq('user_id', userId)
        .order('played_at', ascending: false)
        .range(offset, offset + limit - 1);

    return (response as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(BotMatchRecord.fromJson)
        .toList();
  };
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
  }) async {
    final record = BotMatchRecord(
      difficulty: difficulty,
      result: result,
      playedAt: DateTime.now().toUtc(),
    );

    final isOnline = ref.read(connectivityProvider).value ?? false;
    final user = ref.read(currentUserProvider);
    int bpChange = 0;

    if (isOnline && user != null) {
      try {
        final supabase = ref.read(supabaseClientProvider);
        await supabase.from('bot_match_history').insert({
          'user_id': user.id,
          'difficulty': record.difficulty,
          'result': record.result,
          'played_at': record.playedAt.toIso8601String(),
        });

        bpChange = calculateBotBpDelta(
          difficulty: difficulty,
          result: result,
          isRanked: isRanked,
        );

        if (bpChange != 0) {
          final profileResponse = await supabase
              .from('profiles')
              .select('blast_points')
              .eq('id', user.id)
              .single();
          final currentBp = profileResponse['blast_points'] as int? ?? 1200;
          final newBp = (currentBp + bpChange).clamp(0, 99999);

          await supabase
              .from('profiles')
              .update({'blast_points': newBp})
              .eq('id', user.id);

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

/// Paginated state for VS Bot match history (local unsynced + remote pages).
class BotHistoryListState {
  final List<BotMatchRecord> records;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? error;

  const BotHistoryListState({
    this.records = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.error,
  });

  BotHistoryListState copyWith({
    List<BotMatchRecord>? records,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? Function()? error,
  }) {
    return BotHistoryListState(
      records: records ?? this.records,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: error != null ? error() : this.error,
    );
  }
}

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

  Future<void> loadInitial() async {
    if (!ref.mounted) return;
    final gen = ++_generation;
    _remoteOffset = 0;
    state = state.copyWith(
      isLoading: true,
      isLoadingMore: false,
      error: () => null,
    );

    final botHistoryService = ref.read(botHistoryServiceProvider);
    final localRecords = await botHistoryService.getUnsyncedMatches();
    if (!ref.mounted || gen != _generation) return;

    final user = ref.read(currentUserProvider);
    final isOnline = ref.read(connectivityProvider).value ?? false;

    if (!isOnline || user == null) {
      localRecords.sort((a, b) => b.playedAt.compareTo(a.playedAt));
      state = BotHistoryListState(records: localRecords, hasMore: false);
      return;
    }

    try {
      final remoteRecords = await ref
          .read(botHistoryRemoteFetcherProvider)(
            userId: user.id,
            limit: botHistoryPageSize,
            offset: 0,
          );
      if (!ref.mounted || gen != _generation) return;

      _remoteOffset = remoteRecords.length;

      final combined = [...remoteRecords, ...localRecords]
        ..sort((a, b) => b.playedAt.compareTo(a.playedAt));

      state = BotHistoryListState(
        records: combined,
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
    final offset = _remoteOffset;
    state = state.copyWith(isLoadingMore: true, error: () => null);

    try {
      final remoteRecords = await ref
          .read(botHistoryRemoteFetcherProvider)(
            userId: user.id,
            limit: botHistoryPageSize,
            offset: offset,
          );
      if (!ref.mounted || gen != _generation) return;

      _remoteOffset += remoteRecords.length;

      final combined = [...state.records, ...remoteRecords]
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
