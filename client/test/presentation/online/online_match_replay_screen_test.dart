import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/domain/models/game_state.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/domain/models/online_history_models.dart';
import 'package:client/presentation/online/providers/online_history_provider.dart';
import 'package:client/presentation/online/screens/online_match_replay_screen.dart';
import 'package:client/data/services/online_history_service.dart';

OnlineHistoryMatch _replayMatch() {
  return OnlineHistoryMatch(
    id: 'replay-1',
    mode: 'ranked',
    rows: 6,
    cols: 4,
    turnSeconds: 30,
    status: 'finished',
    winnerId: 'u1',
    endReason: 'elimination',
    turnCount: 3,
    startedAt: DateTime.utc(2026, 12, 25, 10, 0),
    endedAt: DateTime.utc(2026, 12, 25, 10, 3),
    players: const [
      OnlineHistoryPlayer(
        userId: 'u1',
        username: 'Hero',
        seatIndex: 0,
        colorValue: 0xFFD4A44C,
        ratingBefore: 1200,
        ratingAfter: 1214,
        ratingDelta: 14,
        result: 'win',
      ),
      OnlineHistoryPlayer(
        userId: 'u2',
        username: 'Rival',
        seatIndex: 1,
        colorValue: 0xFFF5F0E8,
        ratingBefore: 1200,
        ratingAfter: 1186,
        ratingDelta: -14,
        result: 'loss',
      ),
    ],
  );
}

List<GameState> _threeMoveHistory(OnlineHistoryMatch match) {
  return OnlineHistoryService.reconstructHistory(
    match,
    [
      OnlineHistoryMove(
        turnNumber: 1,
        userId: 'u1',
        row: 0,
        col: 0,
        causedExplosion: false,
        playedAt: DateTime.utc(2026, 12, 25, 10, 0, 10),
      ),
      OnlineHistoryMove(
        turnNumber: 2,
        userId: 'u2',
        row: 5,
        col: 3,
        causedExplosion: false,
        playedAt: DateTime.utc(2026, 12, 25, 10, 0, 20),
      ),
      OnlineHistoryMove(
        turnNumber: 3,
        userId: 'u1',
        row: 0,
        col: 0,
        causedExplosion: true,
        playedAt: DateTime.utc(2026, 12, 25, 10, 0, 30),
      ),
    ],
  );
}

void main() {
  testWidgets('steps through replay moves and opens MatchReplaySheet', (
    tester,
  ) async {
    final match = _replayMatch();
    final history = _threeMoveHistory(match);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          onlineMatchReplayProvider(match).overrideWith((_) async => history),
        ],
        child: MaterialApp(home: OnlineMatchReplayScreen(match: match)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('FINAL POSITION'), findsOneWidget);
    expect(find.text('Move 3 · R1 · C1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.navigate_before_rounded));
    await tester.pump();
    expect(find.text('VIEWING REPLAY'), findsOneWidget);
    expect(find.text('Move 2 · R6 · C4'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.skip_previous_rounded));
    await tester.pump();
    expect(find.text('Start'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.history_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('MATCH REPLAY'), findsOneWidget);
    expect(find.text('BLAST'), findsOneWidget);

    await tester.tap(find.text('Placed at R1 · C1 · Corner').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('FINAL POSITION'), findsOneWidget);
    expect(find.text('Move 3 · R1 · C1'), findsOneWidget);
  });

  testWidgets('handles 0-move match gracefully', (tester) async {
    final match = _replayMatch();
    final emptyHistory = OnlineHistoryService.reconstructHistory(
      match,
      const [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          onlineMatchReplayProvider(match)
              .overrideWith((_) async => emptyHistory),
        ],
        child: MaterialApp(home: OnlineMatchReplayScreen(match: match)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('No moves were recorded for this match.'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('renders 3-player custom room header and elimination scrubber', (
    tester,
  ) async {
    final roomMatch = OnlineHistoryMatch(
      id: 'room-replay-1',
      mode: 'casual',
      roomCode: '48291',
      rows: 9,
      cols: 6,
      turnSeconds: 30,
      status: 'finished',
      winnerId: 'u3',
      endReason: 'timeout',
      turnCount: 3,
      startedAt: DateTime.utc(2026, 12, 27, 10, 0),
      endedAt: DateTime.utc(2026, 12, 27, 10, 2),
      players: const [
        OnlineHistoryPlayer(
          userId: 'u1',
          username: 'Hero',
          seatIndex: 0,
          colorValue: 0xFFD4A44C,
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
          result: 'loss',
        ),
        OnlineHistoryPlayer(
          userId: 'u2',
          username: 'Beta',
          seatIndex: 1,
          colorValue: 0xFFF5F0E8,
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
          result: 'loss',
        ),
        OnlineHistoryPlayer(
          userId: 'u3',
          username: 'Gamma',
          seatIndex: 2,
          colorValue: 0xFF14B8A6,
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
          result: 'win',
        ),
      ],
      eliminations: const [
        OnlineHistoryElimination(
          userId: 'u2',
          afterTurn: 2,
          reason: 'timeout',
        ),
        OnlineHistoryElimination(
          userId: 'u1',
          afterTurn: 3,
          reason: 'resign',
        ),
      ],
    );
    final history = OnlineHistoryService.reconstructHistory(
      roomMatch,
      [
        OnlineHistoryMove(
          turnNumber: 1,
          userId: 'u1',
          row: 0,
          col: 0,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 27, 10, 0, 5),
        ),
        OnlineHistoryMove(
          turnNumber: 2,
          userId: 'u2',
          row: 4,
          col: 2,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 27, 10, 0, 10),
        ),
        OnlineHistoryMove(
          turnNumber: 3,
          userId: 'u3',
          row: 8,
          col: 5,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 27, 10, 0, 45),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          onlineMatchReplayProvider(roomMatch)
              .overrideWith((_) async => history),
        ],
        child: MaterialApp(home: OnlineMatchReplayScreen(match: roomMatch)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('ROOM REPLAY'), findsOneWidget);
    expect(find.text('Timeout · Room 48291'), findsOneWidget);
    expect(find.text('Hero'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Gamma'), findsOneWidget);
    expect(find.text('Player out'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides Add Friend button for deleted opponent', (tester) async {
    final match = OnlineHistoryMatch(
      id: 'replay-deleted',
      mode: 'casual',
      rows: 6,
      cols: 4,
      turnSeconds: 30,
      status: 'finished',
      winnerId: 'deleted-seat-0',
      endReason: 'elimination',
      turnCount: 0,
      startedAt: DateTime.utc(2026, 12, 25, 10, 0),
      endedAt: DateTime.utc(2026, 12, 25, 10, 3),
      players: const [
        OnlineHistoryPlayer(
          userId: 'deleted-seat-0',
          username: 'Deleted Player',
          seatIndex: 0,
          colorValue: 0xFFD4A44C,
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
          result: 'win',
          isDeleted: true,
        ),
        OnlineHistoryPlayer(
          userId: 'u2',
          username: 'Hero',
          seatIndex: 1,
          colorValue: 0xFFF5F0E8,
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
          result: 'loss',
        ),
      ],
    );
    final history = OnlineHistoryService.reconstructHistory(match, const []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(
            const User(
              id: 'u2',
              appMetadata: {},
              userMetadata: {},
              aud: 'authenticated',
              createdAt: '2026-12-01T00:00:00.000Z',
            ),
          ),
          onlineMatchReplayProvider(match).overrideWith((_) async => history),
        ],
        child: MaterialApp(home: OnlineMatchReplayScreen(match: match)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Deleted Player'), findsOneWidget);
    expect(find.text('Add Friend'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
