import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/data/services/bot_history_service.dart';
import 'package:client/domain/models/archive_filters.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/providers/connectivity_provider.dart';
import 'package:client/presentation/game/providers/bot_history_provider.dart';

User _fakeUser() => const User(
  id: 'u1',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-12-01T00:00:00.000Z',
);

class _MemoryBotHistoryService extends BotHistoryService {
  final List<BotMatchRecord> local;

  _MemoryBotHistoryService(this.local);

  @override
  Future<List<BotMatchRecord>> getUnsyncedMatches() async =>
      List<BotMatchRecord>.from(local);
}

BotMatchRecord _rec(
  int minute, {
  String? id,
  String difficulty = 'hard',
  String result = 'win',
  bool isRanked = false,
}) {
  return BotMatchRecord(
    id: id,
    difficulty: difficulty,
    result: result,
    isRanked: isRanked,
    playedAt: DateTime.utc(2026, 12, 25, 10, minute),
  );
}

void main() {
  test('loadMore uses remote offset unskewed by local unsynced records and deduplicates', () async {
    final requestedOffsets = <int>[];
    final localUnsynced = [
      _rec(59, difficulty: 'easy'),
      _rec(58, difficulty: 'medium'),
    ];
    final remotePage1 = List.generate(
      botHistoryPageSize,
      (i) => _rec(50 - i, id: 'r-$i'),
    );
    // Include duplicate 'r-19' to simulate offset drift from a new insert.
    final remotePage2 = [
      _rec(31, id: 'r-19'),
      _rec(10, id: 'r-20', result: 'loss'),
    ];

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_fakeUser()),
        connectivityProvider.overrideWith((_) => Stream.value(true)),
        botHistoryServiceProvider.overrideWithValue(
          _MemoryBotHistoryService(localUnsynced),
        ),
        botHistoryRemoteFetcherProvider.overrideWithValue(({
          required String userId,
          required int limit,
          required int offset,
          BotHistoryFilter filter = const BotHistoryFilter(),
        }) async {
          requestedOffsets.add(offset);
          return offset == 0 ? remotePage1 : remotePage2;
        }),
      ],
    );
    addTearDown(container.dispose);

    final connSub = container.listen(connectivityProvider, (_, _) {});
    final sub = container.listen(botMatchHistoryProvider, (_, _) {});
    addTearDown(connSub.close);
    addTearDown(sub.close);
    await container.read(connectivityProvider.future);
    await container.read(botMatchHistoryProvider.notifier).loadInitial();

    final firstState = container.read(botMatchHistoryProvider);
    expect(firstState.records, hasLength(botHistoryPageSize + 2));
    expect(firstState.hasMore, isTrue);

    await container.read(botMatchHistoryProvider.notifier).loadMore();

    final secondState = container.read(botMatchHistoryProvider);
    expect(requestedOffsets.last, botHistoryPageSize);
    expect(secondState.records, hasLength(botHistoryPageSize + 3));
    expect(secondState.hasMore, isFalse);
  });

  test('applies filters to remote fetcher and offline local records', () async {
    BotHistoryFilter? capturedFilter;
    final now = DateTime.now().toUtc();

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_fakeUser()),
        connectivityProvider.overrideWith((_) => Stream.value(true)),
        botHistoryServiceProvider.overrideWithValue(
          _MemoryBotHistoryService([
            BotMatchRecord(
              difficulty: 'expert',
              result: 'win',
              isRanked: true,
              playedAt: now.subtract(const Duration(minutes: 10)),
            ),
            BotMatchRecord(
              difficulty: 'expert',
              result: 'win',
              isRanked: true,
              playedAt: now.subtract(const Duration(days: 15)),
            ),
            _rec(35, difficulty: 'easy', result: 'loss', isRanked: false),
          ]),
        ),
        botHistoryRemoteFetcherProvider.overrideWithValue(({
          required String userId,
          required int limit,
          required int offset,
          BotHistoryFilter filter = const BotHistoryFilter(),
        }) async {
          capturedFilter = filter;
          return const [];
        }),
      ],
    );
    addTearDown(container.dispose);

    final connSub = container.listen(connectivityProvider, (_, _) {});
    final sub = container.listen(botMatchHistoryProvider, (_, _) {});
    addTearDown(connSub.close);
    addTearDown(sub.close);
    await container.read(connectivityProvider.future);

    container.read(botMatchHistoryProvider.notifier).setFilter(
      const BotHistoryFilter(
        difficulty: 'expert',
        result: ArchiveResultFilter.win,
        mode: BotModeFilter.ranked,
        datePreset: ArchiveDatePreset.last7Days,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(capturedFilter?.difficulty, 'expert');
    expect(capturedFilter?.result, ArchiveResultFilter.win);
    expect(capturedFilter?.mode, BotModeFilter.ranked);
    expect(capturedFilter?.datePreset, ArchiveDatePreset.last7Days);
    final state = container.read(botMatchHistoryProvider);
    expect(state.records, hasLength(1));
    expect(state.records.first.difficulty, 'expert');
  });

  test('falls back to sorted local records when offline', () async {
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_fakeUser()),
        connectivityProvider.overrideWith((_) => Stream.value(false)),
        botHistoryServiceProvider.overrideWithValue(
          _MemoryBotHistoryService([
            _rec(10, difficulty: 'easy'),
            _rec(30, difficulty: 'expert'),
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);

    final connSub = container.listen(connectivityProvider, (_, _) {});
    final sub = container.listen(botMatchHistoryProvider, (_, _) {});
    addTearDown(connSub.close);
    addTearDown(sub.close);
    await container.read(connectivityProvider.future);
    await container.read(botMatchHistoryProvider.notifier).loadInitial();

    final state = container.read(botMatchHistoryProvider);
    expect(state.hasMore, isFalse);
    expect(state.records.map((r) => r.difficulty).toList(), ['expert', 'easy']);
  });
}
