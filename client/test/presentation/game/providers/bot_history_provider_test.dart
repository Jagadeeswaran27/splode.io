import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/data/services/bot_history_service.dart';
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

BotMatchRecord _rec(int minute, {String difficulty = 'hard', String result = 'win'}) {
  return BotMatchRecord(
    difficulty: difficulty,
    result: result,
    playedAt: DateTime.utc(2026, 12, 25, 10, minute),
  );
}

void main() {
  test('loadMore uses remote offset unskewed by local unsynced records', () async {
    final requestedOffsets = <int>[];
    final localUnsynced = [
      _rec(59, difficulty: 'easy'),
      _rec(58, difficulty: 'medium'),
    ];
    final remotePage1 = List.generate(
      botHistoryPageSize,
      (i) => _rec(50 - i),
    );
    final remotePage2 = [_rec(10, result: 'loss')];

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
        }) async {
          requestedOffsets.add(offset);
          return offset == 0 ? remotePage1 : remotePage2;
        }),
      ],
    );
    addTearDown(container.dispose);

    // Keep connectivity & notifier alive for the duration of the test.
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
    // Offset MUST be 20 (remote count), NOT 22 (remote + 2 local unsynced).
    expect(requestedOffsets.last, botHistoryPageSize);
    expect(secondState.records, hasLength(botHistoryPageSize + 3));
    expect(secondState.hasMore, isFalse);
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
