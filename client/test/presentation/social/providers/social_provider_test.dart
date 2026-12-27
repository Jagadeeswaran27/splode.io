import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/data/services/social_service.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

class _FakeSocialService extends SocialService {
  SocialSnapshot nextSnapshot = const SocialSnapshot();
  List<PlayerSearchResult> nextSearchResults = const [];
  FriendH2hStats nextH2hStats = const FriendH2hStats();
  List<FriendLeaderboardEntry> nextLeaderboard = const [];
  String sendReturnStatus = 'pending';
  final List<String> calls = [];
  void Function()? _onChange;
  void Function(String? deletedFriendshipId)? _onDelete;
  int unsubscribedCount = 0;

  void emitChange() => _onChange?.call();
  void emitDelete(String? id) => _onDelete?.call(id);

  @override
  void Function()? subscribeToFriendships({
    required String userId,
    required void Function() onChange,
    required void Function(String? deletedFriendshipId) onDelete,
  }) {
    _onChange = onChange;
    _onDelete = onDelete;
    return () => unsubscribedCount++;
  }

  _FakeSocialService()
    : super(clientProvider: () => throw UnimplementedError());

  @override
  Future<SocialSnapshot> fetchSnapshot() async {
    calls.add('fetchSnapshot');
    return nextSnapshot;
  }

  @override
  Future<List<PlayerSearchResult>> searchPlayers(String query) async {
    calls.add('search:$query');
    return nextSearchResults;
  }

  @override
  Future<String> sendFriendRequest(String targetUserId) async {
    calls.add('send:$targetUserId');
    return sendReturnStatus;
  }

  @override
  Future<String> respondFriendRequest({
    required String friendshipId,
    required bool accept,
  }) async {
    calls.add('respond:$friendshipId:$accept');
    return accept ? 'accepted' : 'declined';
  }

  @override
  Future<void> cancelFriendRequest(String friendshipId) async {
    calls.add('cancel:$friendshipId');
  }

  @override
  Future<void> removeFriend(String friendUserId) async {
    calls.add('remove:$friendUserId');
  }

  @override
  Future<void> blockUser(String targetUserId) async {
    calls.add('block:$targetUserId');
  }

  @override
  Future<void> unblockUser(String targetUserId) async {
    calls.add('unblock:$targetUserId');
  }

  @override
  Future<FriendH2hStats> fetchFriendH2hStats(String friendUserId) async {
    calls.add('h2h:$friendUserId');
    return nextH2hStats;
  }

  @override
  Future<List<FriendLeaderboardEntry>> fetchFriendsLeaderboard() async {
    calls.add('leaderboard');
    return nextLeaderboard;
  }
}

User _makeUser(String id) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-12-27T00:00:00.000Z',
);

void main() {
  test('returns empty idle state when signed out', () async {
    final fake = _FakeSocialService();
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        socialServiceProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(container.dispose);

    final state = container.read(socialProvider);
    await pumpEventQueue();

    expect(state.hasLoaded, isFalse);
    expect(state.snapshot.friends, isEmpty);
    expect(fake.calls, isEmpty);
  });

  test('loads snapshot and refreshes after send, respond, remove, block',
      () async {
    final fake = _FakeSocialService()
      ..nextSnapshot = SocialSnapshot(
        myFriendCode: 'K7M9P2',
        friends: [
          FriendEntry(
            friendshipId: 'f-1',
            userId: 'u-2',
            username: 'Maya',
            blastPoints: 1300,
            totalWins: 5,
            totalLosses: 2,
            isGuest: false,
            since: DateTime.utc(2026, 12, 27),
          ),
        ],
      );

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_makeUser('u-1')),
        socialServiceProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(container.dispose);

    container.read(socialProvider);
    await pumpEventQueue();

    expect(container.read(socialProvider).snapshot.displayFriendCode, 'SPL-K7M9P2');
    expect(container.read(socialProvider).snapshot.friends, hasLength(1));

    final notifier = container.read(socialProvider.notifier);
    fake.sendReturnStatus = 'accepted';
    final sendRes = await notifier.sendRequest('u-3');
    expect(sendRes.status, 'accepted');
    expect(sendRes.error, isNull);

    await notifier.respondRequest(
      friendshipId: 'f-2',
      userId: 'u-4',
      accept: true,
    );
    await notifier.cancelRequest(friendshipId: 'f-3', userId: 'u-5');
    await notifier.removeFriend('u-2');
    await notifier.blockUser('u-6');
    await notifier.unblockUser('u-6');

    expect(
      fake.calls,
      containsAll([
        'send:u-3',
        'respond:f-2:true',
        'cancel:f-3',
        'remove:u-2',
        'block:u-6',
        'unblock:u-6',
      ]),
    );
    expect(container.read(socialProvider).busyIds, isEmpty);
  });

  test('skips RPC for queries shorter than 2 chars and searches valid queries',
      () async {
    final fake = _FakeSocialService()
      ..nextSearchResults = const [
        PlayerSearchResult(
          userId: 'u-9',
          username: 'Ravi',
          blastPoints: 1240,
          isGuest: false,
          relation: FriendRelation.none,
        ),
      ];

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_makeUser('u-1')),
        socialServiceProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(container.dispose);

    container.read(socialProvider);
    await pumpEventQueue();
    final notifier = container.read(socialProvider.notifier);

    await notifier.searchPlayers('r');
    expect(container.read(socialProvider).searchResults, isEmpty);
    expect(fake.calls.where((c) => c.startsWith('search:')), isEmpty);

    await notifier.searchPlayers('ra');
    expect(container.read(socialProvider).searchResults, hasLength(1));
    expect(container.read(socialProvider).searchResults.first.username, 'Ravi');
  });

  test('realtime callbacks refresh on change and matching delete only',
      () async {
    final fake = _FakeSocialService()
      ..nextSnapshot = SocialSnapshot(
        myFriendCode: 'K7M9P2',
        friends: [
          FriendEntry(
            friendshipId: 'f-known',
            userId: 'u-2',
            username: 'Maya',
            blastPoints: 1300,
            totalWins: 5,
            totalLosses: 2,
            isGuest: false,
            since: DateTime.utc(2026, 12, 27),
          ),
        ],
      );

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_makeUser('u-1')),
        socialServiceProvider.overrideWithValue(fake),
      ],
    );

    container.read(socialProvider);
    await pumpEventQueue();
    final initialFetches = fake.calls.where((c) => c == 'fetchSnapshot').length;

    // Unrelated delete ID must not trigger a refresh.
    fake.emitDelete('f-other');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(
      fake.calls.where((c) => c == 'fetchSnapshot').length,
      initialFetches,
    );

    // Matching delete triggers a debounced refresh.
    fake.emitDelete('f-known');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(
      fake.calls.where((c) => c == 'fetchSnapshot').length,
      initialFetches + 1,
    );

    // Insert/update change triggers a debounced refresh.
    fake.emitChange();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(
      fake.calls.where((c) => c == 'fetchSnapshot').length,
      initialFetches + 2,
    );

    container.dispose();
    expect(fake.unsubscribedCount, greaterThanOrEqualTo(1));
  });

  test('loads H2H stats and friends leaderboard providers', () async {
    final fake = _FakeSocialService()
      ..nextH2hStats = const FriendH2hStats(
        wins: 4,
        losses: 2,
        draws: 0,
        totalMatches: 6,
        rankedWins: 3,
        rankedLosses: 1,
      )
      ..nextLeaderboard = const [
        FriendLeaderboardEntry(
          rank: 1,
          userId: 'u-1',
          username: 'Hero',
          blastPoints: 1400,
          totalWins: 12,
          totalLosses: 4,
          isGuest: false,
          isMe: true,
        ),
        FriendLeaderboardEntry(
          rank: 2,
          userId: 'u-2',
          username: 'Maya',
          blastPoints: 1320,
          totalWins: 8,
          totalLosses: 5,
          isGuest: false,
          isMe: false,
          h2hWins: 4,
          h2hLosses: 2,
        ),
      ];

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(_makeUser('u-1')),
        socialServiceProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(container.dispose);

    final h2h = await container.read(friendH2hStatsProvider('u-2').future);
    final board = await container.read(friendsLeaderboardProvider.future);

    expect(h2h.wins, 4);
    expect(h2h.losses, 2);
    expect(board, hasLength(2));
    expect(board.first.isMe, isTrue);
    expect(board.last.h2hLabel, '4–2');
  });
}
