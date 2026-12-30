import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/data/services/online_ws_service.dart';
import 'package:client/data/services/social_service.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/screens/friends_screen.dart';
import 'package:client/presentation/social/widgets/friend_player_row.dart';

class _StubSocialService extends SocialService {
  final SocialSnapshot snapshot;

  _StubSocialService(this.snapshot)
    : super(clientProvider: () => throw UnimplementedError());

  @override
  Future<SocialSnapshot> fetchSnapshot() async => snapshot;

  @override
  Future<List<PlayerSearchResult>> searchPlayers(String query) async => [
    const PlayerSearchResult(
      userId: 'u-found',
      username: 'Priya',
      blastPoints: 1410,
      isGuest: false,
      relation: FriendRelation.none,
    ),
  ];

  @override
  Future<List<FriendLeaderboardEntry>> fetchFriendsLeaderboard() async => const [
    FriendLeaderboardEntry(
      rank: 1,
      userId: 'u-2',
      username: 'Maya',
      blastPoints: 1320,
      totalWins: 8,
      totalLosses: 3,
      isGuest: false,
      isMe: false,
      h2hWins: 2,
      h2hLosses: 1,
    ),
    FriendLeaderboardEntry(
      rank: 2,
      userId: 'u-1',
      username: 'Hero',
      blastPoints: 1250,
      totalWins: 5,
      totalLosses: 4,
      isGuest: false,
      isMe: true,
    ),
  ];

  @override
  Future<FriendH2hStats> fetchFriendH2hStats(String friendUserId) async =>
      FriendH2hStats(
        wins: 2,
        losses: 1,
        draws: 0,
        totalMatches: 3,
        rankedWins: 1,
        rankedLosses: 1,
        lastPlayedAt: DateTime.utc(2026, 12, 27),
        lastResult: 'win',
      );

  @override
  void Function()? subscribeToFriendships({
    required String userId,
    required void Function() onChange,
    required void Function(String? deletedFriendshipId) onDelete,
  }) => null;
}

User _makeUser(String id) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-12-27T00:00:00.000Z',
);

void main() {
  testWidgets(
    'switches between FRIENDS, REQUESTS, and ADD tabs without overflow on 320px',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final snapshot = SocialSnapshot(
        myFriendCode: 'K7M9P2',
        friends: [
          FriendEntry(
            friendshipId: 'f-1',
            userId: 'u-2',
            username: 'Maya',
            blastPoints: 1320,
            totalWins: 8,
            totalLosses: 3,
            isGuest: false,
            since: DateTime.utc(2026, 12, 27),
            lastSeenAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
        ],
        incomingRequests: [
          FriendRequestEntry(
            friendshipId: 'f-2',
            userId: 'u-3',
            username: 'Guest_98765',
            blastPoints: 1200,
            isGuest: true,
            createdAt: DateTime.utc(2026, 12, 27),
          ),
        ],
        outgoingRequests: const [],
        blockedUsers: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWithValue(_makeUser('u-1')),
            onlineWsServiceProvider.overrideWith((ref) {
              final ws = OnlineWsService();
              ref.onDispose(ws.dispose);
              return ws;
            }),
            socialServiceProvider.overrideWithValue(
              _StubSocialService(snapshot),
            ),
          ],
          child: const MaterialApp(home: FriendsScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('SPL-K7M9P2'), findsOneWidget);
      expect(find.text('Maya'), findsOneWidget);
      expect(find.textContaining('Last seen 5m ago'), findsOneWidget);
      expect(find.text('REQUESTS (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tap friend row to open head-to-head sheet.
      await tester.tap(find.text('Maya'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('HEAD-TO-HEAD'), findsOneWidget);
      expect(find.text('67% win rate · 3 matches'), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.text('HEAD-TO-HEAD'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Switch to Ranks (Leaderboard) tab.
      await tester.tap(find.text('RANKS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text('#1'), findsOneWidget);
      expect(find.text('YOU'), findsOneWidget);
      expect(find.text('8W 3L · H2H 2–1'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Requests tab via swipe left.
      await tester.drag(find.byType(PageView), const Offset(-280, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text('Guest_98765'), findsOneWidget);
      expect(find.text('GUEST'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Add tab via tap.
      await tester.tap(find.text('ADD'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text('Find Friends'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Search players and confirm result renders.
      await tester.enterText(find.byType(TextField), 'Priya');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(FriendPlayerRow),
          matching: find.text('Priya'),
        ),
        findsOneWidget,
      );
      expect(find.text('1410 BP'), findsOneWidget);
      expect(find.text('ADD'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
