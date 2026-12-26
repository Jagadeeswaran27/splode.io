import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'package:client/core/providers/supabase_provider.dart';
import 'package:client/core/utils/app_logger.dart';
import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/bot_bp_rules.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/auth/providers/profile_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';

const int botHistoryPageSize = 20;

final botHistoryServiceProvider = Provider((ref) => BotHistoryService());

final botHistorySyncProvider = Provider<void>((ref) {
  // Listen to connectivity changes to trigger sync
  ref.listen<AsyncValue<bool>>(connectivityProvider, (previous, next) {
    if (next.value == true) {
      _syncOfflineMatches(ref);
    }
  });
});

Future<void> _syncOfflineMatches(Ref ref) async {
  final user = ref.read(currentUserProvider);
  if (user == null) {
    return; // Only sync for logged-in users (including guests)
  }

  final botHistoryService = ref.read(botHistoryServiceProvider);
  final records = await botHistoryService.getUnsyncedMatches();

  if (records.isEmpty) {
    return;
  }

  try {
    final List<Map<String, dynamic>> payload = records
        .map(
          (r) => {
            'user_id': user.id,
            'difficulty': r.difficulty,
            'result': r.result,
            'played_at': r.playedAt.toIso8601String(),
          },
        )
        .toList();

    await ref.read(supabaseClientProvider).from('bot_match_history').insert(payload);

    // Clear local storage after successful sync
    await botHistoryService.clearSyncedMatches();
  } catch (e) {
    // Keep records locally if sync fails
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
      } catch (e) {
        // Fallback to local save if network drops mid-request
      }
    }

    // Save offline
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

class BotHistoryNotifier extends StateNotifier<BotHistoryListState> {
  final Ref _ref;
  int _generation = 0;
  int _remoteOffset = 0;

  BotHistoryNotifier(this._ref) : super(const BotHistoryListState()) {
    loadInitial();
  }

  Future<void> loadInitial() async {
    final gen = ++_generation;
    _remoteOffset = 0;
    state = state.copyWith(
      isLoading: true,
      isLoadingMore: false,
      error: () => null,
    );

    final botHistoryService = _ref.read(botHistoryServiceProvider);
    final localRecords = await botHistoryService.getUnsyncedMatches();
    if (gen != _generation) return;

    final user = _ref.read(currentUserProvider);
    final isOnline = _ref.read(connectivityProvider).value ?? false;

    if (!isOnline || user == null) {
      localRecords.sort((a, b) => b.playedAt.compareTo(a.playedAt));
      state = BotHistoryListState(records: localRecords, hasMore: false);
      return;
    }

    try {
      final response = await _ref
          .read(supabaseClientProvider)
          .from('bot_match_history')
          .select()
          .eq('user_id', user.id)
          .order('played_at', ascending: false)
          .range(0, botHistoryPageSize - 1);
      if (gen != _generation) return;

      final remoteRecords = (response as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(BotMatchRecord.fromJson)
          .toList();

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
      if (gen != _generation) return;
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
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;

    final user = _ref.read(currentUserProvider);
    final isOnline = _ref.read(connectivityProvider).value ?? false;
    if (!isOnline || user == null) return;

    final gen = _generation;
    final offset = _remoteOffset;
    state = state.copyWith(isLoadingMore: true, error: () => null);

    try {
      final response = await _ref
          .read(supabaseClientProvider)
          .from('bot_match_history')
          .select()
          .eq('user_id', user.id)
          .order('played_at', ascending: false)
          .range(offset, offset + botHistoryPageSize - 1);
      if (gen != _generation) return;

      final remoteRecords = (response as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(BotMatchRecord.fromJson)
          .toList();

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
      if (gen != _generation) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: () => 'Failed to load more bot matches.',
      );
    }
  }
}

final botMatchHistoryProvider =
    StateNotifierProvider.autoDispose<BotHistoryNotifier, BotHistoryListState>(
      (ref) {
        ref.watch(currentUserProvider);
        ref.watch(connectivityProvider.select((async) => async.value));
        return BotHistoryNotifier(ref);
      },
    );
