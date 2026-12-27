import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/widgets/online_match_over_overlay.dart';
import 'package:client/presentation/online/widgets/online_match_over_standings.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

class _StubSocialNotifier extends SocialNotifier {
  @override
  SocialState build() => const SocialState(
    snapshot: SocialSnapshot(),
  );
}

User _fakeUser(String id) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-12-01T00:00:00.000Z',
);

void main() {
  const players = [
    OnlinePlayer(
      userId: 'u1',
      username: 'Host',
      seatIndex: 0,
      color: Color(0xFFD4A44C),
      rating: 1200,
    ),
    OnlinePlayer(
      userId: 'u2',
      username: 'Second',
      seatIndex: 1,
      color: Color(0xFFF5F0E8),
      rating: 1200,
    ),
    OnlinePlayer(
      userId: 'u3',
      username: 'Third',
      seatIndex: 2,
      color: Color(0xFF14B8A6),
      rating: 1200,
    ),
  ];

  test('computeMatchStandings ranks winner #1 and reverses eliminations', () {
    final standings = computeMatchStandings(
      players: players,
      winnerId: 'u2',
      eliminatedPlayers: const ['u1', 'u3'], // u1 out first -> #3, u3 lasted longer -> #2
    );

    expect(standings.map((s) => s.rank).toList(), [1, 2, 3]);
    expect(standings.map((s) => s.player.userId).toList(), ['u2', 'u3', 'u1']);
    expect(standings.first.isWinner, isTrue);
  });

  testWidgets('renders 3p standings with #1/#2/#3 and + add friend buttons', (
    tester,
  ) async {
    final result = OnlineMatchResult(
      matchId: 'm-room',
      mode: 'casual',
      winnerId: 'u2',
      endReason: 'elimination',
      turnCount: 12,
      players: const [
        OnlinePlayerResult(
          userId: 'u1',
          result: 'loss',
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
        ),
        OnlinePlayerResult(
          userId: 'u2',
          result: 'win',
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
        ),
        OnlinePlayerResult(
          userId: 'u3',
          result: 'loss',
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(_fakeUser('u1')),
          socialProvider.overrideWith(_StubSocialNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                OnlineMatchOverOverlay(
                  result: result,
                  myUserId: 'u1',
                  players: players,
                  eliminatedPlayers: const ['u1', 'u3'],
                  onDone: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('DEFEAT'), findsOneWidget);
    expect(find.text('STANDINGS'), findsOneWidget);
    expect(find.text('Tap + to add'), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
    expect(find.text('#2'), findsOneWidget);
    expect(find.text('#3'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('Third'), findsOneWidget);
    expect(find.text('Host (You)'), findsOneWidget);
    // Two non-me players get inline + add-friend pills.
    expect(find.byIcon(Icons.add_rounded), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
